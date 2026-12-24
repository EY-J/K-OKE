package com.koke.tv

import android.content.Context
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.util.Log
import org.json.JSONObject
import java.net.Inet4Address
import java.net.NetworkInterface
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit

/** V2-only TV coordinator. No plaintext listener or V1 session exists here. */
internal class PairingServer(
    context: Context,
    private val listenerStarted: () -> Unit,
    private val listenerFailed: () -> Unit,
    private val v2PlaybackDriver: TvPlaybackDriver,
    private val v2Credentials: V2CredentialProvider? = null,
) {
    private val appContext = context.applicationContext
    private val main = Handler(Looper.getMainLooper())
    private val tvId = TvIdentityStore(context).loadOrCreate()
    private val memberStore = SecureV2MemberStore(context)
    private val sessionAuthority = TvSessionAuthority(AndroidSecureAuthorityPersistence(context))
    private val tlsIdentity = runCatching { TvTlsIdentity() }
        .onFailure { Log.e("KokePairingServer", "V2 TLS identity unavailable: ${it.javaClass.simpleName}") }
        .getOrNull()
    private val videoVerifier = TvYouTubeAvailabilityVerifier(context)
    private val eligibility = runCatching {
        TvKaraokeRegistry(AndroidSecureEligibilityPersistence(context),
            availability = videoVerifier)
    }.getOrNull()
    private val v2Authority = V2JoinAuthority(tvId, memberStore).also { authority ->
        if (memberStore.isUsable() && !sessionAuthority.isBlocked()) {
            if (authority.shouldExpire(playing = false)) {
                authority.expireAndOpenFreshSession()
            }
            else if (tlsIdentity != null && eligibility?.isUsable() == true &&
                videoVerifier.isConfigured() && sessionAuthority.allowsV1Mutation())
                authority.openFreshSession()
            memberStore.expiredSessionIds().forEach { id ->
                runCatching { AndroidAtomicQueuePersistence.deleteExpiredSession(context, id) }
                    .onFailure { Log.w("KokePairingServer", "Expired queue cleanup pending") }
                runCatching { AndroidTvPlaybackHistoryPersistence.deleteExpiredSession(context, id) }
                    .onFailure { Log.w("KokePairingServer", "Expired history cleanup pending") }
            }
        }
    }
    private val sharedQueue = runCatching {
        TvSharedQueue(v2Authority.sessionId,
            AndroidAtomicQueuePersistence(context, v2Authority.sessionId),
            eligibility ?: TvKaraokeEligibility { null }, openKaraoke = true,
            requireIndependentVerification = true,
            isRevoked = { id -> eligibility?.isRevokedOrUnavailable(id) != false })
    }.getOrNull()
    private val sharedPlayback = sharedQueue?.let { TvSharedPlayback(it, v2PlaybackDriver) }
    private val sharedHistory = runCatching {
        TvPlaybackHistory(v2Authority.sessionId,
            AndroidTvPlaybackHistoryPersistence(context, v2Authority.sessionId), videoVerifier)
    }.getOrNull()
    @Volatile private var activeQueue = sharedQueue
    @Volatile private var activeHistory = sharedHistory
    private val v2WriteInfrastructureReady = tlsIdentity != null && eligibility?.isUsable() == true &&
        sharedPlayback != null &&
        videoVerifier.isConfigured()
    private val debugV2Writes = TvV2DebugWriteGate.enabled(
        BuildConfig.DEBUG, BuildConfig.V2_TEST_WRITES_REQUESTED,
        sessionAuthority.allowsV1Mutation(), tlsIdentity != null,
        eligibility?.isUsable() == true && sharedPlayback != null,
        BuildConfig.YOUTUBE_TV_API_KEY.isNotBlank())
    private var advertiser = TvNsdAdvertiser(context, tvId, v2Authority.sessionId)
    private val outbound = V2OutboundGuard()
    @Volatile private var sessionTransitionBlocked = false
    @Volatile private var actualPlaying = false
    private val v2 = V2SessionHub(tvId, v2Credentials ?: v2Authority,
        send = outbound::send,
        close = { socket, code, reason -> socket.close(code, reason) },
        joining = if (v2Credentials == null) v2Authority else null,
        queue = sharedQueue, playback = sharedPlayback, history = sharedHistory,
        openVideoVerifier = videoVerifier,
        queueWritesEnabled = v2WriteInfrastructureReady,
        playbackWritesEnabled = v2WriteInfrastructureReady,
        allowCodeJoin = false,
        authorityAllowsWrites = { !sessionTransitionBlocked &&
            (debugV2Writes || sessionAuthority.allowsV2Mutation()) &&
            v2Authority.isOpen() && !v2Authority.shouldExpire(actualPlaying) &&
            v2WriteInfrastructureReady && secureV2Ready },
        onMeaningfulActivity = { v2Authority.noteMeaningfulActivity(actualPlaying) },
        shareInvitation = ::invitationForSharing)
    @Volatile private var secureV2Ready = false
    private val secureV2 = tlsIdentity?.let { identity ->
        V2SecureServer(identity.sslContext, v2,
            ready = {
                secureV2Ready = true
                if (v2Authority.isOpen()) advertiser.start()
                if (activateReadySession()) sessionTransitionBlocked = false
                main.post(listenerStarted)
            },
            failed = { error ->
                secureV2Ready = false
                advertiser.stop()
                Log.e("KokePairingServer", "V2 WSS listener unavailable: ${error.javaClass.simpleName}")
                main.post(listenerFailed)
            }, outbound = outbound)
    }
    private val sweep = Executors.newSingleThreadScheduledExecutor { task ->
        Thread(task, "koke-v2-heartbeat").apply { isDaemon = true }
    }
    private val metadataSweep = Executors.newSingleThreadScheduledExecutor { task ->
        Thread(task, "koke-metadata-maintenance").apply { isDaemon = true }
    }
    private val bridge = Build.FINGERPRINT.contains("generic", ignoreCase = true) ||
        Build.MODEL.contains("sdk", ignoreCase = true)

    init {
        sweep.scheduleAtFixedRate({ runCatching {
            expireSessionIfIdle()
            v2.expireIdle()
        } }, 5, 5, TimeUnit.SECONDS)
        metadataSweep.scheduleWithFixedDelay({ runCatching {
            eligibility?.maintainAssociations()
            activeQueue?.maintainMetadata()
            activeHistory?.maintainMetadata()
        }.onFailure { Log.w("KokePairingServer", "Metadata maintenance pending") } },
            0, 60, TimeUnit.MINUTES)
    }

    fun startV2Only() {
        try {
            val server = secureV2 ?: throw IllegalStateException("TLS identity unavailable")
            server.start()
        } catch (error: Exception) {
            Log.e("KokePairingServer", "V2 WSS startup failed: ${error.javaClass.simpleName}")
            main.post(listenerFailed)
        }
    }

    fun isV2ListenerReady(): Boolean = secureV2Ready

    /** Recheck immediately before an IFrame load, including restored queue entries. */
    fun verifyVideoForEmbed(videoId: String): Boolean = videoVerifier.check(videoId) != null

    fun shutdownV2() {
        sweep.shutdownNow()
        metadataSweep.shutdownNow()
        secureV2Ready = false
        advertiser.stop()
        runCatching { secureV2?.stop(1000) }
    }

    private fun activateReadySession(): Boolean {
        val activated = sessionAuthority.activateV2(TvCutoverReadiness(
            sessionOpen = v2Authority.isOpen(),
            pinnedWssReady = secureV2Ready && tlsIdentity != null,
            tvApiKeyConfigured = BuildConfig.YOUTUBE_TV_API_KEY.isNotBlank(),
            independentVideoVerifierReady = videoVerifier.isConfigured() &&
                eligibility?.isUsable() == true && sharedPlayback != null,
            v1ControllerDisconnected = true,
        ))
        if (activated) runCatching { v2.publishAuthorityState(v2Authority.sessionId) }
            .onFailure { Log.w("KokePairingServer", "V2 authority update not delivered") }
        return activated
    }

    /** The retired V1 port 8765 is never bound. */
    fun v2Invitation(): String {
        if (!secureV2Ready || tlsIdentity == null || !v2Authority.isOpen() ||
            sessionTransitionBlocked) return ""
        val endpoint = invitationEndpoint() ?: return ""
        return completeInvitation(v2Authority.invitation(), endpoint).toString()
    }

    private fun invitationEndpoint(): String? =
        if (bridge) "wss://10.0.2.2:18766" else localIp()?.let { "wss://$it:8766" }

    private fun completeInvitation(invitation: JSONObject, endpoint: String): JSONObject =
        invitation.put("endpoint", endpoint).put("cert_sha256", checkNotNull(tlsIdentity).fingerprint)
            .put("bridge", bridge)

    private fun invitationForSharing(session: String): Pair<JSONObject, String>? {
        if (!isV2PlaybackAuthority() || v2Authority.shouldExpire(actualPlaying)) return null
        val endpoint = invitationEndpoint() ?: return null
        val (invitation, pin) = v2Authority.invitationForSharing(session) ?: return null
        return completeInvitation(invitation, endpoint) to pin
    }

    fun v2ManualCode(): String = v2Authority.sharedPin()
    fun v2SessionOpen(): Boolean = v2Authority.isOpen()
    fun v2ParticipantCount(): Int = v2.participantCount()
    fun v2ConnectedParticipantIds(): List<String> = v2.connectedParticipantIds()
    fun isV2PlaybackAuthority(): Boolean =
        !sessionTransitionBlocked && (debugV2Writes || sessionAuthority.allowsV2Mutation()) &&
            v2Authority.isOpen() && v2WriteInfrastructureReady && secureV2Ready
    internal fun v2UpcomingSongs(): List<TvQueueEntry> =
        if (isV2PlaybackAuthority()) v2.queueSnapshot()?.entries.orEmpty()
        else emptyList()
    fun v2PlaybackSnapshot(): TvPlaybackSnapshot? =
        if (isV2PlaybackAuthority()) v2.playbackSnapshot() else null
    internal fun v2PlaybackHistorySnapshot(): Pair<Long, List<TvPlayedSong>> =
        v2.playbackHistorySnapshot()
    fun observeV2Playback(id: String, state: String, position: Long, duration: Long): Boolean {
        if (!isV2PlaybackAuthority() || !v2.observePlayback(id, state, position, duration)) return false
        val playing = state == "playing"
        if (playing != actualPlaying)
            v2Authority.noteMeaningfulActivity(playing || actualPlaying)
        actualPlaying = playing
        return true
    }

    fun playbackNoLongerActive() {
        if (actualPlaying) {
            actualPlaying = false
            v2Authority.noteMeaningfulActivity(playing = true)
        }
    }
    fun skipV2PermanentVideoError(id: String): Boolean =
        isV2PlaybackAuthority() && v2.skipPermanentVideoError(id)
    fun recoverFailedV2Playback(id: String, revision: Long, retry: Boolean): Boolean =
        isV2PlaybackAuthority() && v2.recoverFailedPlayback(id, revision, retry)

    /** On restart, a recovered song is cued without autoplay. */
    fun prepareRestoredV2(): Boolean {
        val snapshot = v2PlaybackSnapshot() ?: return false
        val video = snapshot.current?.videoId ?: return false
        val id = snapshot.playbackId ?: return false
        if (snapshot.status != "interrupted") return false
        v2PlaybackDriver.dispatch("cue", video, id, snapshot.positionMs)
        return true
    }

    fun v2Members(): List<V2Member> = v2Authority.members()
    /** TV-local administration only; no participant command invokes this path. */
    fun revokeV2Member(participantId: String): Boolean =
        v2SessionOpen() && v2.revoke(v2Authority.sessionId, participantId)
    fun rotateV2Invitation(): Boolean = secureV2Ready &&
        v2Authority.rotateInvitationAndPin()

    /** TV-owned idle expiry; heartbeats, QR rotation and socket presence never call this clock. */
    private fun expireSessionIfIdle() {
        if (actualPlaying && v2.playbackSnapshot()?.status != "playing")
            playbackNoLongerActive()
        if (!memberStore.isUsable() || sessionAuthority.isBlocked() || sessionTransitionBlocked ||
            !v2Authority.shouldExpire(actualPlaying)) return
        sessionTransitionBlocked = true
        val expiredId = v2Authority.sessionId
        if (!v2Authority.expireAndOpenFreshSession()) {
            if (v2Authority.isOpen()) sessionTransitionBlocked = false
            return
        }
        v2.endSession(expiredId, expired = true)
        v2PlaybackDriver.dispatch("stop", null, null, null)
        runCatching { AndroidAtomicQueuePersistence.deleteExpiredSession(appContext, expiredId) }
            .onFailure { Log.w("KokePairingServer", "Expired queue cleanup pending") }
        runCatching { AndroidTvPlaybackHistoryPersistence.deleteExpiredSession(appContext, expiredId) }
            .onFailure { Log.w("KokePairingServer", "Expired history cleanup pending") }
        val nextQueue = runCatching { TvSharedQueue(v2Authority.sessionId,
            AndroidAtomicQueuePersistence(appContext, v2Authority.sessionId),
            eligibility ?: TvKaraokeEligibility { null }, openKaraoke = true,
            requireIndependentVerification = true,
            isRevoked = { id -> eligibility?.isRevokedOrUnavailable(id) != false }) }.getOrNull()
        val nextHistory = runCatching { TvPlaybackHistory(v2Authority.sessionId,
            AndroidTvPlaybackHistoryPersistence(appContext, v2Authority.sessionId),
            videoVerifier) }.getOrNull()
        if (nextQueue == null || nextHistory == null) {
            v2Authority.closeSession() // Keep failure closed; never reuse expired members.
            return
        }
        v2.newSessionFoundation(nextQueue, TvSharedPlayback(nextQueue, v2PlaybackDriver),
            nextHistory)
        activeQueue = nextQueue
        activeHistory = nextHistory
        advertiser.stop()
        advertiser = TvNsdAdvertiser(appContext, tvId, v2Authority.sessionId)
        if (secureV2Ready) advertiser.start()
        if (secureV2Ready && activateReadySession()) sessionTransitionBlocked = false
    }
    /** Only a healthy, explicitly closed session can be reopened from this TV UI. */
    fun canReopenClosedSession(): Boolean = memberStore.isUsable() &&
        memberStore.access()?.active == false &&
        !sessionAuthority.isBlocked() && !sessionTransitionBlocked &&
        secureV2Ready && v2WriteInfrastructureReady

    fun v2ActivationState(): String = when {
        sessionAuthority.isBlocked() -> "blocked"
        sessionAuthority.allowsV2Mutation() -> "active"
        else -> "not_ready"
    }

    fun reopenClosedSessionOnTv(): Boolean {
        if (!canReopenClosedSession()) return false
        sessionTransitionBlocked = true
        return runCatching {
            if (!v2Authority.reopenClosedSession()) return@runCatching false
            val nextQueue = runCatching { TvSharedQueue(v2Authority.sessionId,
                AndroidAtomicQueuePersistence(appContext, v2Authority.sessionId),
                eligibility ?: TvKaraokeEligibility { null }, openKaraoke = true,
                requireIndependentVerification = true,
                isRevoked = { id -> eligibility?.isRevokedOrUnavailable(id) != false }) }.getOrNull()
            val nextHistory = runCatching { TvPlaybackHistory(v2Authority.sessionId,
                AndroidTvPlaybackHistoryPersistence(appContext, v2Authority.sessionId),
                videoVerifier) }.getOrNull()
            if (nextQueue == null || nextHistory == null) {
                if (v2Authority.closeSession()) sessionTransitionBlocked = false
                return@runCatching false
            }
            v2.newSessionFoundation(nextQueue, TvSharedPlayback(nextQueue, v2PlaybackDriver),
                nextHistory)
            activeQueue = nextQueue
            activeHistory = nextHistory
            advertiser.stop()
            advertiser = TvNsdAdvertiser(appContext, tvId, v2Authority.sessionId)
            if (secureV2Ready) advertiser.start()
            if (!activateReadySession()) {
                advertiser.stop()
                val closed = v2Authority.closeSession()
                v2.endSession(v2Authority.sessionId)
                if (closed) sessionTransitionBlocked = false
                false
            } else {
                sessionTransitionBlocked = false
                true
            }
        }.getOrElse {
            advertiser.stop()
            val closed = v2Authority.closeSession()
            v2.endSession(v2Authority.sessionId)
            if (closed) sessionTransitionBlocked = false
            false
        }
    }

    /** Advertise an address on the active Wi-Fi/Ethernet network, never a VPN or loopback IP. */
    private fun localIp(): String? {
        val connectivity = appContext.getSystemService(Context.CONNECTIVITY_SERVICE)
            as? ConnectivityManager ?: return null
        val active = connectivity.activeNetwork
        val networks = listOfNotNull(active) + connectivity.allNetworks.filter { it != active }
        for (network in networks) {
            val capabilities = connectivity.getNetworkCapabilities(network) ?: continue
            if (!capabilities.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) &&
                !capabilities.hasTransport(NetworkCapabilities.TRANSPORT_ETHERNET)) continue
            val address = connectivity.getLinkProperties(network)?.linkAddresses
                ?.map { it.address }
                ?.filterIsInstance<Inet4Address>()
                ?.firstOrNull { !it.isLoopbackAddress && !it.isLinkLocalAddress }
            if (address != null) return address.hostAddress
        }
        return null
    }
}
