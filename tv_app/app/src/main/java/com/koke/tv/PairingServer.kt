package com.koke.tv

import android.content.Context
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.util.Log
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
    private val ownerPin = runCatching { TvOwnerPin(AndroidOwnerPinPersistence(context)) }.getOrNull()
    private val videoVerifier = TvYouTubeAvailabilityVerifier(context)
    private val eligibility = runCatching {
        TvKaraokeRegistry(AndroidSecureEligibilityPersistence(context),
            reviewers = ownerPin ?: TvReviewerAuthority { false },
            availability = videoVerifier)
    }.getOrNull()
    private val v2Authority = V2JoinAuthority(tvId, memberStore).also { authority ->
        if (tlsIdentity != null && eligibility?.isUsable() == true &&
            ownerPin?.enrollmentState() in setOf("not_enrolled", "enrolled", "locked") &&
            videoVerifier.isConfigured() && sessionAuthority.allowsV1Mutation())
            authority.openFreshSession()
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
            AndroidTvPlaybackHistoryPersistence(context, v2Authority.sessionId))
    }.getOrNull()
    private val v2WriteInfrastructureReady = tlsIdentity != null && eligibility?.isUsable() == true &&
        sharedPlayback != null &&
        ownerPin?.enrollmentState() in setOf("not_enrolled", "enrolled", "locked") &&
        videoVerifier.isConfigured()
    private val debugV2Writes = TvV2DebugWriteGate.enabled(
        BuildConfig.DEBUG, BuildConfig.V2_TEST_WRITES_REQUESTED,
        sessionAuthority.allowsV1Mutation(), tlsIdentity != null,
        eligibility?.isUsable() == true && sharedPlayback != null &&
            ownerPin?.enrollmentState() in setOf("enrolled", "locked"),
        BuildConfig.YOUTUBE_TV_API_KEY.isNotBlank())
    private var advertiser = TvNsdAdvertiser(context, tvId, v2Authority.sessionId)
    private val outbound = V2OutboundGuard()
    private val v2 = V2SessionHub(tvId, v2Credentials ?: v2Authority,
        send = outbound::send,
        close = { socket, code, reason -> socket.close(code, reason) },
        joining = if (v2Credentials == null) v2Authority else null,
        queue = sharedQueue, playback = sharedPlayback, history = sharedHistory,
        openVideoVerifier = videoVerifier,
        queueWritesEnabled = v2WriteInfrastructureReady,
        playbackWritesEnabled = v2WriteInfrastructureReady,
        allowCodeJoin = false,
        authorityAllowsWrites = { (debugV2Writes || sessionAuthority.allowsV2Mutation()) &&
            v2Authority.isOpen() && v2WriteInfrastructureReady && secureV2Ready })
    @Volatile private var secureV2Ready = false
    private val secureV2 = tlsIdentity?.let { identity ->
        V2SecureServer(identity.sslContext, v2,
            ready = {
                secureV2Ready = true
                if (v2Authority.isOpen()) advertiser.start()
                activateReadySession()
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
    private val bridge = Build.FINGERPRINT.contains("generic", ignoreCase = true) ||
        Build.MODEL.contains("sdk", ignoreCase = true)

    init {
        sweep.scheduleAtFixedRate({ runCatching { v2.expireIdle() } }, 5, 5, TimeUnit.SECONDS)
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

    fun shutdownV2() {
        sweep.shutdownNow()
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
                eligibility?.isUsable() == true && sharedPlayback != null &&
                ownerPin?.enrollmentState() in setOf("not_enrolled", "enrolled", "locked"),
            v1ControllerDisconnected = true,
        ))
        if (activated) runCatching { v2.publishAuthorityState(v2Authority.sessionId) }
            .onFailure { Log.w("KokePairingServer", "V2 authority update not delivered") }
        return activated
    }

    /** The retired V1 port 8765 is never bound. */
    fun v2Invitation(): String {
        if (!secureV2Ready || tlsIdentity == null || !v2Authority.isOpen()) return ""
        val endpoint = if (bridge) "wss://10.0.2.2:18766" else
            "wss://${localIp() ?: return ""}:8766"
        return v2Authority.invitation().apply {
            put("endpoint", endpoint)
            put("cert_sha256", tlsIdentity.fingerprint)
            put("bridge", bridge)
        }.toString()
    }

    fun v2ManualCode(): String = v2Authority.sharedPin()
    fun v2SessionOpen(): Boolean = v2Authority.isOpen()
    fun v2ParticipantCount(): Int = v2.participantCount()
    fun v2ConnectedParticipantIds(): List<String> = v2.connectedParticipantIds()
    fun isV2PlaybackAuthority(): Boolean =
        (debugV2Writes || sessionAuthority.allowsV2Mutation()) &&
            v2Authority.isOpen() && v2WriteInfrastructureReady && secureV2Ready
    internal fun v2UpcomingSongs(): List<TvQueueEntry> =
        if (isV2PlaybackAuthority()) v2.queueSnapshot()?.entries.orEmpty()
        else emptyList()
    fun v2PlaybackSnapshot(): TvPlaybackSnapshot? =
        if (isV2PlaybackAuthority()) v2.playbackSnapshot() else null
    internal fun v2PlaybackHistorySnapshot(): Pair<Long, List<TvPlayedSong>> =
        v2.playbackHistorySnapshot()
    fun observeV2Playback(id: String, state: String, position: Long, duration: Long): Boolean =
        isV2PlaybackAuthority() && v2.observePlayback(id, state, position, duration)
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
    fun rotateV2Invitation() { if (v2Authority.isOpen()) v2Authority.rotate() }
    fun revokeV2Participant(id: String, pin: CharArray): Boolean = try {
        runCatching { ownerPin?.withPin(pin) { v2.revoke(v2Authority.sessionId, id) } == true }
            .getOrDefault(false)
    } finally { pin.fill('\u0000') }

    fun ownerEnrollmentState(): String = ownerPin?.enrollmentState() ?: "unavailable"
    fun enrollOwnerOnTv(pin: CharArray, confirmation: CharArray): Boolean = try {
        ownerPin?.enroll(pin, confirmation) == true
    } finally { pin.fill('\u0000'); confirmation.fill('\u0000') }

    fun v2ActivationState(): String = when {
        sessionAuthority.isBlocked() -> "blocked"
        sessionAuthority.allowsV2Mutation() -> "active"
        else -> "not_ready"
    }

    fun openSharedSessionOnTv(pin: CharArray): Boolean = try {
        val opened = runCatching { ownerPin?.withPin(pin) { v2Authority.openSession() } == true }
            .getOrDefault(false)
        if (opened) {
            val nextQueue = runCatching { TvSharedQueue(v2Authority.sessionId,
                AndroidAtomicQueuePersistence(appContext, v2Authority.sessionId),
                eligibility ?: TvKaraokeEligibility { null }, openKaraoke = true,
                requireIndependentVerification = true,
                isRevoked = { id -> eligibility?.isRevokedOrUnavailable(id) != false }) }.getOrNull()
            val nextHistory = runCatching { TvPlaybackHistory(v2Authority.sessionId,
                AndroidTvPlaybackHistoryPersistence(appContext, v2Authority.sessionId)) }.getOrNull()
            v2.newSessionFoundation(nextQueue,
                nextQueue?.let { TvSharedPlayback(it, v2PlaybackDriver) }, nextHistory)
            advertiser.stop()
            advertiser = TvNsdAdvertiser(appContext, tvId, v2Authority.sessionId)
            if (secureV2Ready) advertiser.start()
            if (secureV2Ready) activateReadySession()
        }
        opened
    } finally { pin.fill('\u0000') }

    fun endSharedSessionOnTv(pin: CharArray): Boolean = try {
        val oldSession = v2Authority.sessionId
        val ended = runCatching { ownerPin?.withPin(pin) { v2Authority.closeSession() } == true }
            .getOrDefault(false)
        if (ended) {
            advertiser.stop()
            v2.endSession(oldSession)
        }
        ended
    } finally { pin.fill('\u0000') }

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
