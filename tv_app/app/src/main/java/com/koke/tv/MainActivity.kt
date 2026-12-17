package com.koke.tv

import android.graphics.Bitmap
import android.os.Bundle
import android.content.Intent
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.activity.compose.setContent
import androidx.compose.foundation.BorderStroke
import androidx.compose.animation.core.tween
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.focusable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.foundation.rememberScrollState
import androidx.compose.runtime.setValue
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.FilterQuality
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onKeyEvent
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.compose.ui.window.Dialog
import java.util.Locale
import java.util.concurrent.Executors
import kotlinx.coroutines.delay

private val Navy = Color(0xFF111D30)
private val Panel = Color(0xFF1B2B43)
private val Cyan = Color(0xFF67B9D8)
private val Destructive = Color(0xFFFF707A)

private val Muted = Color(0xFFAABBD0)
private fun formatSeconds(milliseconds: Long): String =
    String.format(Locale.US, "%.1f s", milliseconds / 1000.0)

class MainActivity : ComponentActivity() {
    var legalAccepted by mutableStateOf(false)
        private set
    private lateinit var server: PairingServer
    private lateinit var youtubePlayer: YouTubeWebPlayer
    private val handler = Handler(Looper.getMainLooper())
    private val serverRetry = TvServerRetryCoordinator(
        postDelayed = { task, delay -> handler.postDelayed(task, delay); Unit },
        remove = handler::removeCallbacks,
        retryStart = { if (!isDestroyed) startPairingServer() },
    )
    private var youtubeLoadTimeout: Runnable? = null
    private var automaticRetry: Runnable? = null
    private var automaticRetryUsedFor: String? = null
    var automaticRetryPending by mutableStateOf(false)
        private set
    var recoveryBusy by mutableStateOf(false)
        private set
    internal var stagePanel by mutableStateOf(TvStageSurface.PLAYER)
        private set
    internal var stageMenuRequested by mutableStateOf(false)
        private set
    private var resumeAfterStagePanel = false
    private var stagePanelPlaybackId: String? = null
    private val sessionWorker = Executors.newSingleThreadExecutor { job ->
        Thread(job, "koke-tv-session").apply { isDaemon = true }
    }
    var v2ActivationState by mutableStateOf("not_ready")
        private set

    private fun cancelYouTubeLoadTimeout() {
        youtubeLoadTimeout?.let(handler::removeCallbacks)
        youtubeLoadTimeout = null
    }

    private fun watchYouTubeLoad(videoId: String, playbackId: String?) {
        cancelYouTubeLoadTimeout()
        val timeout = Runnable {
            youtubeLoadTimeout = null
            if (activeSource == "youtube" && youtubeVideoId == videoId &&
                currentPlaybackId == playbackId && playbackState in setOf("loading", "buffering", "cued")) {
                playbackState = "error"
                playbackError = "YouTube video did not start within 45 seconds. Check network or availability."
                sourceStatus = "YouTube playback timed out"
                closeStagePanel(resume = false)
                youtubePlayer.stop()
                publishV2PlayerEvent("error")
                scheduleAutomaticRetry(playbackId)
            }
        }
        youtubeLoadTimeout = timeout
        handler.postDelayed(timeout, 45_000)
    }
    var playbackState by mutableStateOf("idle")
        private set
    var playbackError by mutableStateOf<String?>(null)
        private set
    var positionMs by mutableLongStateOf(0L)
        private set
    var durationMs by mutableLongStateOf(0L)
        private set
    var v2QrOffer by mutableStateOf("")
        private set
    var v2Code by mutableStateOf("")
        private set
    var v2SessionOpen by mutableStateOf(false)
        private set
    var v2CanReopen by mutableStateOf(false)
        private set
    var v2Participants by mutableIntStateOf(0)
        private set
    var v2ConnectedIds by mutableStateOf<List<String>>(emptyList())
        private set
    var v2MemberIds by mutableStateOf<List<String>>(emptyList())
        private set
    var activeSource by mutableStateOf("no media")
        private set
    var sourceStatus by mutableStateOf("")
        private set
    var youtubeVideoId by mutableStateOf<String?>(null)
        private set
    var currentPlaybackId by mutableStateOf<String?>(null)
        private set
    internal var v2UpcomingSongs by mutableStateOf<List<TvQueueEntry>>(emptyList())
        private set
    var currentSessionTitle by mutableStateOf<String?>(null)
        private set
    internal var v2StageSnapshot by mutableStateOf<TvPlaybackSnapshot?>(null)
        private set
    internal var v2History by mutableStateOf<List<TvPlayedSong>>(emptyList())
        private set
    var foreground by mutableStateOf(false)
        private set
    var youtubeViewportCss by mutableStateOf("")
        private set
    private val statusTick = object : Runnable {
        override fun run() {
            if (::server.isInitialized) {
                v2QrOffer = server.v2Invitation()
                v2Code = server.v2ManualCode()
                v2SessionOpen = server.v2SessionOpen()
                v2Participants = server.v2ParticipantCount()
                v2ConnectedIds = server.v2ConnectedParticipantIds()
                v2UpcomingSongs = server.v2UpcomingSongs()
                v2StageSnapshot = server.v2PlaybackSnapshot()
                val history = server.v2PlaybackHistorySnapshot().second
                if (v2History != history) v2History = history
                v2CanReopen = server.canReopenClosedSession()
                v2ActivationState = server.v2ActivationState()
                v2MemberIds = server.v2Members().filter { !it.revoked && it.expiresAtMs > System.currentTimeMillis() }
                    .map { it.participantId }
            }
            handler.postDelayed(this, 1000)
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        legalAccepted = runCatching {
            getSharedPreferences("koke_legal", MODE_PRIVATE)
                .getString("accepted_version", null).let(::tvLegalAcceptedVersion)
        }.getOrDefault(false)
        if (legalAccepted) startKaraokeRuntime()
        setContent {
            if (legalAccepted) TvHome(this)
            else TvLegalScreen(this, consentRequired = true, onClose = {})
        }
    }

    private fun startKaraokeRuntime() {
        youtubePlayer = YouTubeWebPlayer(this, ::onYouTubeEvent)
        startPairingServer()
    }

    fun acceptLegal(): Boolean {
        if (legalAccepted) return true
        if (!getSharedPreferences("koke_legal", MODE_PRIVATE).edit()
                .putString("accepted_version", TV_LEGAL_VERSION).commit()) return false
        startKaraokeRuntime()
        legalAccepted = true
        return true
    }

    fun openLegalUrl(url: String): Boolean {
        if (url !in setOf("https://www.youtube.com/t/terms",
                "https://www.google.com/policies/privacy",
                "mailto:$TV_LEGAL_CONTACT")) return false
        return runCatching {
            startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url)))
            true
        }.getOrDefault(false)
    }

    override fun onStart() {
        super.onStart()
        foreground = true
        // The one-second poll only feeds visible Compose UI; V2 remains live
        // while the Activity is stopped, and the UI refreshes immediately here.
        handler.removeCallbacks(statusTick)
        handler.post(statusTick)
        if (::server.isInitialized && !server.isV2ListenerReady())
            serverRetry.foregroundRecovery()
    }

    override fun onStop() {
        foreground = false
        handler.removeCallbacks(statusTick)
        if (::server.isInitialized) server.playbackNoLongerActive()
        super.onStop()
    }

    private fun startPairingServer() {
        if (::server.isInitialized) runCatching { server.shutdownV2() }
        lateinit var created: PairingServer
        created = PairingServer(
            context = this,
            v2PlaybackDriver = TvYouTubePlaybackDriver(
                postToPlayerThread = { task -> handler.post { if (!isDestroyed) task() }; Unit },
                verifyOnWorker = { task -> sessionWorker.execute(task) },
                verifyBeforeEmbed = { videoId -> server.verifyVideoForEmbed(videoId) },
                execute = ::executeV2PlayerAction,
                failed = ::onV2DriverFailure,
            ),
            listenerStarted = {
                if (server === created) {
                    serverRetry.started()
                }
            },
            listenerFailed = {
                if (server === created && !isDestroyed) serverRetry.failed()
            },
        )
        server = created
        v2CanReopen = server.canReopenClosedSession()
        v2ActivationState = server.v2ActivationState()
        v2QrOffer = server.v2Invitation()
        v2Code = server.v2ManualCode()
        v2SessionOpen = server.v2SessionOpen()
        server.startV2Only()
        server.prepareRestoredV2()
        v2StageSnapshot = server.v2PlaybackSnapshot()
    }

    fun rotateV2Invitation(done: (Boolean) -> Unit) {
        val localServer = server
        sessionWorker.execute {
            val rotated = localServer.rotateV2Invitation()
            handler.post {
                if (!isDestroyed && server === localServer) {
                    v2QrOffer = localServer.v2Invitation()
                    v2Code = localServer.v2ManualCode()
                    done(rotated)
                }
            }
        }
    }

    fun revokeV2Member(participantId: String, done: (Boolean) -> Unit) {
        val localServer = server
        sessionWorker.execute {
            val revoked = runCatching { localServer.revokeV2Member(participantId) }
                .getOrDefault(false)
            handler.post {
                if (!isDestroyed && server === localServer) {
                    v2MemberIds = localServer.v2Members()
                        .filter { !it.revoked && it.expiresAtMs > System.currentTimeMillis() }
                        .map { it.participantId }
                    v2ConnectedIds = localServer.v2ConnectedParticipantIds()
                    done(revoked)
                }
            }
        }
    }

    fun reopenClosedSession(done: (Boolean) -> Unit) {
        val localServer = server
        sessionWorker.execute {
            val result = localServer.reopenClosedSessionOnTv()
            handler.post {
                if (!isDestroyed) {
                    v2SessionOpen = localServer.v2SessionOpen()
                    v2QrOffer = localServer.v2Invitation()
                    v2Code = localServer.v2ManualCode()
                    v2ActivationState = localServer.v2ActivationState()
                    v2CanReopen = localServer.canReopenClosedSession()
                    done(result)
                }
            }
        }
    }
    private fun controlPlayback(action: String, position: Long?, playbackId: String? = null): Pair<Boolean, String> {
        if (playbackId == null || activeSource != "youtube" || playbackId != currentPlaybackId)
            return false to "stale_playback"
        if (youtubeVideoId == null || !youtubePlayer.isReady) return false to "player_loading"
        return when (action) {
            "play" -> { youtubePlayer.play(); true to "accepted" }
            "pause" -> { youtubePlayer.pause(); true to "accepted" }
            "replay" -> { youtubePlayer.seek(0); youtubePlayer.play(); true to "accepted" }
            "seek" -> {
                if (position == null || position < 0 || (durationMs > 0 && position > durationMs))
                    false to "invalid_position"
                else { youtubePlayer.seek(position); true to "accepted" }
            }
            else -> false to "unknown_action"
        }
    }

    private fun stopPlayback(): Pair<Boolean, String> {
        cancelYouTubeLoadTimeout()
        cancelAutomaticRetry()
        if (activeSource == "youtube") youtubePlayer.stop()
        youtubeVideoId = null
        currentPlaybackId = null
        currentSessionTitle = null
        activeSource = "no media"
        playbackState = "idle"
        playbackError = null
        sourceStatus = "No active session playback"
        positionMs = 0
        durationMs = 0
        return true to "stopped"
    }

    /** Wait for the IFrame's paused event before replacing it with the TV queue. */
    fun openStageQueue() {
        if (stagePanel != TvStageSurface.PLAYER || stageMenuRequested) return
        stagePanelPlaybackId = currentPlaybackId
        resumeAfterStagePanel = playbackState in setOf("playing", "buffering", "loading")
        if (resumeAfterStagePanel) {
            stageMenuRequested = true
            youtubePlayer.pause()
        } else {
            youtubePlayer.pause()
            youtubePlayer.onPause()
            stagePanel = TvStageSurface.QUEUE
        }
    }

    fun showStageLegal() {
        if (stagePanel == TvStageSurface.QUEUE) stagePanel = TvStageSurface.LEGAL
    }

    fun closeStagePanel(resume: Boolean = true) {
        val shouldResume = resume && resumeAfterStagePanel &&
            stagePanelPlaybackId == currentPlaybackId &&
            (stageMenuRequested ||
                (stagePanel != TvStageSurface.PLAYER && playbackState == "paused"))
        if (stagePanel != TvStageSurface.PLAYER) youtubePlayer.onResume()
        stageMenuRequested = false
        stagePanel = TvStageSurface.PLAYER
        stagePanelPlaybackId = null
        resumeAfterStagePanel = false
        if (shouldResume) youtubePlayer.play()
    }

    fun stopPlayerForRecovery() { youtubePlayer.stop() }

    private fun loadYouTube(videoId: String, playbackId: String?,
                            force: Boolean = false): Pair<Boolean, String> {
        if (!Regex("^[A-Za-z0-9_-]{11}$").matches(videoId)) return false to "invalid_video_id"
        if (playbackId != null && !Regex("^[A-Za-z0-9_-]{8,80}$").matches(playbackId))
            return false to "invalid_playback_id"
        if (!force && playbackId != null && playbackId == currentPlaybackId &&
            videoId == youtubeVideoId && activeSource == "youtube") return true to "already_loaded"
        val restartUnreadyPage = playbackState == "error" && activeSource == "youtube" &&
            playbackId == currentPlaybackId && videoId == youtubeVideoId && !youtubePlayer.isReady
        activeSource = "youtube"
        youtubeVideoId = videoId
        currentPlaybackId = playbackId
        playbackState = "loading"
        playbackError = null
        sourceStatus = "Loading official YouTube player"
        positionMs = 0
        durationMs = 0
        youtubePlayer.load(videoId)
        if (restartUnreadyPage) youtubePlayer.reloadUnreadyPage()
        watchYouTubeLoad(videoId, playbackId)
        return true to "accepted"
    }

    /** Only the TV-owned V2 driver uses this path; all calls run on the Activity thread. */
    private fun executeV2PlayerAction(action: String, videoId: String?,
                                       playbackId: String?, position: Long?): Pair<Boolean, String> {
        if (!::server.isInitialized || !server.isV2PlaybackAuthority())
            return false to "v2_not_authoritative"
        val active = server.v2PlaybackSnapshot()
        if (action == "stop") {
            if (active?.current != null) return false to "stale_player_command"
        } else if (playbackId == null || active?.playbackId != playbackId ||
            active?.current?.videoId != videoId) {
            return false to "stale_player_command"
        }
        if (action in setOf("load", "cue", "play", "pause", "seek", "replay", "stop"))
            closeStagePanel(resume = false)
        val result = when (action) {
            "load" -> {
                if (videoId == null || playbackId == null) false to "missing_playback_identity"
                else {
                    val result = loadYouTube(videoId, playbackId, force = true)
                    if (result.first) {
                        v2UpcomingSongs = server.v2UpcomingSongs()
                        currentSessionTitle = server.v2PlaybackSnapshot()?.current?.title
                        if (position != null && position > 0) youtubePlayer.queueResumePosition(position)
                    }
                    result
                }
            }
            "cue" -> {
                if (videoId == null || playbackId == null) false to "missing_playback_identity"
                else cueRestoredV2Video(videoId, playbackId, position ?: 0)
            }
            "replay" -> {
                val result = controlPlayback(action, position, playbackId)
                if (result.first && videoId != null) {
                    playbackState = "loading"
                    playbackError = null
                    watchYouTubeLoad(videoId, playbackId)
                }
                result
            }
            "play", "pause", "seek" ->
                controlPlayback(action, position, playbackId)
            "stop" -> stopPlayback()
            else -> false to "unknown_action"
        }
        v2StageSnapshot = server.v2PlaybackSnapshot()
        return result
    }

    private fun cueRestoredV2Video(videoId: String, playbackId: String,
                                    savedPosition: Long): Pair<Boolean, String> {
        if (!Regex("^[A-Za-z0-9_-]{11}$").matches(videoId) ||
            !Regex("^[A-Za-z0-9_-]{8,80}$").matches(playbackId))
            return false to "invalid_playback_identity"
        val snapshot = server.v2PlaybackSnapshot()
        if (snapshot?.playbackId != playbackId || snapshot.current?.videoId != videoId ||
            snapshot.status != "interrupted") return false to "stale_restored_song"
        cancelYouTubeLoadTimeout()
        activeSource = "youtube"
        youtubeVideoId = videoId
        currentPlaybackId = playbackId
        currentSessionTitle = snapshot.current.title
        playbackState = "interrupted"
        playbackError = null
        sourceStatus = "Recovered video; press Play to resume"
        positionMs = savedPosition.coerceAtLeast(0)
        durationMs = snapshot.durationMs
        youtubePlayer.cue(videoId)
        return true to "cued_without_autoplay"
    }

    private fun onV2DriverFailure(playbackId: String?, reason: String) {
        if (!::server.isInitialized || !server.isV2PlaybackAuthority()) return
        val snapshot = server.v2PlaybackSnapshot()
        if (playbackId != null && snapshot?.playbackId != playbackId) return
        youtubePlayer.stop()
        closeStagePanel(resume = false)
        if (reason == "video_not_eligible_on_tv") {
            cancelYouTubeLoadTimeout()
            cancelAutomaticRetry()
            youtubeVideoId = null
        }
        if (playbackId != null) currentPlaybackId = playbackId
        playbackState = "error"
        playbackError = "TV player action failed: ${reason.take(80)}"
        sourceStatus = "V2 player action failed"
        if (playbackId != null && snapshot != null)
            server.observeV2Playback(playbackId, "error", snapshot.positionMs, snapshot.durationMs)
        v2StageSnapshot = server.v2PlaybackSnapshot()
    }

    /** Publish only measured IFrame state for the currently selected V2 playback ID. */
    private fun publishV2PlayerEvent(state: String) {
        if (!::server.isInitialized || !server.isV2PlaybackAuthority() ||
            activeSource != "youtube") return
        val id = currentPlaybackId ?: return
        val snapshot = server.v2PlaybackSnapshot() ?: return
        if (snapshot.playbackId != id || snapshot.current?.videoId != youtubeVideoId) return
        if (snapshot.status == "interrupted") return
        val accepted = server.observeV2Playback(id, state, positionMs, durationMs)
        v2StageSnapshot = server.v2PlaybackSnapshot()
        if (!accepted && state == "ended" && server.v2PlaybackSnapshot()?.playbackId == id) {
            playbackState = "error"
            playbackError = "TV could not save song completion; the queue was kept."
            sourceStatus = "V2 completion not saved"
        }
    }

    private fun cancelAutomaticRetry() {
        automaticRetry?.let(handler::removeCallbacks)
        automaticRetry = null
        automaticRetryPending = false
    }

    /** One delayed retry per playback ID; a newer command or song makes it stale. */
    private fun scheduleAutomaticRetry(id: String?) {
        if (id == null || automaticRetryUsedFor == id || !::server.isInitialized ||
            server.v2PlaybackSnapshot()?.let { it.playbackId == id && it.status == "error" } != true)
            return
        automaticRetryUsedFor = id
        cancelAutomaticRetry()
        automaticRetryPending = true
        val retry = Runnable {
            automaticRetry = null
            automaticRetryPending = false
            if (!isDestroyed) recoverFailedPlayback(retry = true, expectedId = id)
        }
        automaticRetry = retry
        handler.postDelayed(retry, 2_000)
    }

    fun recoverFailedPlayback(retry: Boolean, expectedId: String? = v2StageSnapshot?.playbackId): Boolean {
        if (recoveryBusy || expectedId == null || !::server.isInitialized) return false
        val snapshot = server.v2PlaybackSnapshot() ?: return false
        if (!stageRecoveryAvailable(snapshot) || snapshot.playbackId != expectedId) return false
        cancelAutomaticRetry()
        recoveryBusy = true
        return try {
            val accepted = server.recoverFailedV2Playback(expectedId, snapshot.revision, retry)
            v2StageSnapshot = server.v2PlaybackSnapshot()
            accepted
        } finally { recoveryBusy = false }
    }

    private fun onYouTubeEvent(event: YouTubeEvent) {
        if (activeSource != "youtube") return
        val parts = event.value.split(',')
        when (event.type) {
            "ready" -> sourceStatus = "YouTube player ready; opening video"
            "state" -> {
                if (parts.size != 2 || parts[1] != youtubeVideoId) return
                if (playbackState == "error") return
                playbackState = when (parts[0].toIntOrNull()) {
                    -1 -> "loading"
                    0 -> "ended"
                    1 -> "playing"
                    2 -> "paused"
                    3 -> "buffering"
                    5 -> "cued"
                    else -> playbackState
                }
                if (playbackState == "playing") playbackError = null
                if (playbackState == "playing") cancelAutomaticRetry()
                if (playbackState == "playing" || playbackState == "paused" || playbackState == "ended")
                    cancelYouTubeLoadTimeout()
                sourceStatus = "YouTube: $playbackState"
                if (::server.isInitialized && server.isV2PlaybackAuthority() &&
                    server.v2PlaybackSnapshot()?.status == "interrupted") {
                    if (playbackState == "playing") youtubePlayer.pause()
                    playbackState = "interrupted"
                    sourceStatus = "Recovered video cued; press Play to resume"
                }
                if (stageMenuRequested) {
                    when (playbackState) {
                        "playing" -> youtubePlayer.pause()
                        "paused" -> {
                            stageMenuRequested = false
                            youtubePlayer.onPause()
                            stagePanel = TvStageSurface.QUEUE
                        }
                        "error", "ended" -> closeStagePanel(resume = false)
                    }
                } else if (stagePanel != TvStageSurface.PLAYER && playbackState == "playing") {
                    // A Phone or native player action must never keep playing behind a panel.
                    closeStagePanel(resume = false)
                }
            }
            "time" -> {
                if (parts.size != 3 || parts[2] != youtubeVideoId) return
                positionMs = parts[0].toLongOrNull()?.coerceAtLeast(0) ?: positionMs
                durationMs = parts[1].toLongOrNull()?.coerceAtLeast(0) ?: durationMs
                // Keep the existing authoritative timing snapshot fresh without
                // broadcasting on every IFrame time callback.
                if (durationMs > 0 && playbackState in setOf("playing", "paused") &&
                    ::server.isInitialized && server.isV2PlaybackAuthority()) {
                    val stored = server.v2PlaybackSnapshot()
                    if (shouldPublishQueueTiming(stored, currentPlaybackId,
                            positionMs, durationMs)) {
                        publishV2PlayerEvent(playbackState)
                    }
                }
            }
            "viewport" -> {
                if (parts.size == 2 && parts.all { value -> value.toIntOrNull()?.let { it in 1..5000 } == true }) {
                    youtubeViewportCss = "${parts[0]} × ${parts[1]} CSS px"
                }
            }
            "autoplay_blocked" -> {
                if (event.value != youtubeVideoId) return
                cancelYouTubeLoadTimeout()
                playbackState = "autoplay_blocked"
                playbackError = "Autoplay blocked. Use the visible YouTube player controls."
            }
            "error" -> {
                if (parts.size == 2 && parts[1] != youtubeVideoId) return
                if (parts.size !in 1..2) return
                cancelYouTubeLoadTimeout()
                playbackState = "error"
                playbackError = when (parts[0]) {
                    "101", "150" -> "Video owner does not allow embedding (${parts[0]})."
                    "100" -> "Video is unavailable or private (100)."
                    "2" -> "YouTube rejected the video ID (2)."
                    "5" -> "YouTube HTML5 playback failed (5)."
                    "api_timeout" -> "YouTube player did not become ready. Check network/WebView."
                    "api_unavailable" -> "YouTube IFrame API could not load. Check network."
                    else -> "YouTube player error: ${parts[0]}"
                }
                youtubePlayer.stop()
            }
        }
        if (::server.isInitialized && server.isV2PlaybackAuthority()) {
            if (playbackState == "error") closeStagePanel(resume = false)
            val measured = TvV2YouTubeEventMapper.status(event, youtubeVideoId, playbackState)
            if (measured != null) publishV2PlayerEvent(measured)
            // Only YouTube's explicit video-specific codes may consume the next song.
            // API/network/player failures remain on the current entry for manual recovery.
            if (TvV2YouTubeEventMapper.isPermanentVideoError(event, youtubeVideoId)) {
                currentPlaybackId?.let(server::skipV2PermanentVideoError)
                v2StageSnapshot = server.v2PlaybackSnapshot()
            } else if (TvV2YouTubeEventMapper.isTransientStartupError(event)) {
                scheduleAutomaticRetry(currentPlaybackId)
            }
        }
    }
    fun focusYouTube() = youtubePlayer.focus()
    fun youtubeView() = youtubePlayer.view()

    override fun onDestroy() {
        sessionWorker.shutdownNow()
        handler.removeCallbacks(statusTick)
        cancelYouTubeLoadTimeout()
        cancelAutomaticRetry()
        serverRetry.dispose()
        if (::server.isInitialized) runCatching { server.shutdownV2() }
        if (::youtubePlayer.isInitialized) youtubePlayer.destroy()
        super.onDestroy()
    }

    override fun onPause() {
        if (::youtubePlayer.isInitialized) {
            youtubePlayer.pause()
            youtubePlayer.onPause()
        }
        super.onPause()
    }

    override fun onResume() {
        super.onResume()
        if (::youtubePlayer.isInitialized) youtubePlayer.onResume()
    }
}

@Composable
private fun TvHome(activity: MainActivity) {
    var notice by remember { mutableStateOf<String?>(null) }
    var phonesPanel by remember { mutableStateOf(false) }
    var revokeTarget by remember { mutableStateOf<TvManagedPhone?>(null) }
    var revokeBusy by remember { mutableStateOf(false) }
    var queuePanel by remember { mutableStateOf(false) }
    var legalPanel by remember { mutableStateOf(false) }
    var sessionBusy by remember { mutableStateOf(false) }
    val phonesFocus = remember { FocusRequester() }
    val focusers = remember { List(15) { FocusRequester() } }
    var focusedIndex by remember { mutableIntStateOf(0) }
    val onStage = activity.youtubeVideoId != null ||
        stageRecoveryAvailable(activity.v2StageSnapshot)
    BackHandler(enabled = legalPanel || phonesPanel || queuePanel || activity.stageMenuRequested ||
        activity.stagePanel != TvStageSurface.PLAYER || revokeTarget != null || notice != null) {
        when {
            legalPanel -> legalPanel = false
            activity.stageMenuRequested || activity.stagePanel != TvStageSurface.PLAYER ->
                activity.closeStagePanel()
            queuePanel -> queuePanel = false
            revokeTarget != null -> { if (!revokeBusy) revokeTarget = null }
            phonesPanel -> phonesPanel = false
            else -> notice = null
        }
    }
    LaunchedEffect(onStage, legalPanel) {
        if (onStage) {
            // Dialogs and notices from Join must never cover an active player.
            legalPanel = false
            notice = null
            phonesPanel = false
            revokeTarget = null
            queuePanel = false
            if (activity.stagePanel == TvStageSurface.PLAYER &&
                !stageRecoveryAvailable(activity.v2StageSnapshot)) activity.focusYouTube()
        } else {
            activity.closeStagePanel(resume = false)
            if (!legalPanel) focusers[10].requestFocus()
        }
    }
    Box(Modifier.fillMaxSize().onPreviewKeyEvent {
        if (it.type == KeyEventType.KeyDown && it.key == Key.Menu &&
            !phonesPanel && !queuePanel && !legalPanel) {
            if (onStage) activity.openStageQueue() else queuePanel = true
            true
        } else if (activity.youtubeVideoId == null && !phonesPanel && !queuePanel &&
            it.type == KeyEventType.KeyDown && it.key == Key.Tab) {
            val order = listOfNotNull(10, 12, 13, 14, if (activity.v2CanReopen) 11 else null)
            val next = order[(order.indexOf(focusedIndex) + 1).mod(order.size)]
            focusers[next].requestFocus()
            true
        } else false
    }.background(if (onStage) Color.Black else Navy)) {
        if (legalPanel) {
            TvLegalScreen(activity, consentRequired = false, onClose = { legalPanel = false })
        } else if (!onStage) {
            JoinSharedSessionContent(activity, focusers, { focusedIndex = it },
                canReopen = activity.v2CanReopen && !sessionBusy,
                onReopen = {
                    if (!sessionBusy) {
                        sessionBusy = true
                        activity.reopenClosedSession { success ->
                            sessionBusy = false
                            notice = if (success) "Shared session opened"
                                else "Unable to open shared session"
                        }
                    }
                },
                onNewInvitation = {
                    if (!sessionBusy) {
                        sessionBusy = true
                        activity.rotateV2Invitation { success ->
                            sessionBusy = false
                            if (!success) notice = "Unable to update invitation"
                        }
                    }
                },
                onConnectedPhones = { phonesPanel = true },
                onQueueInfo = { queuePanel = true },
                onLegalInfo = { legalPanel = true })
        } else {
            when (tvStageSurface(activity.stagePanel, activity.v2StageSnapshot)) {
                TvStageSurface.PLAYER, TvStageSurface.RECOVERY -> TvStageMode(activity)
                TvStageSurface.QUEUE -> {
                    Box(Modifier.fillMaxSize().background(Color.Black))
                    TvQueueWaitingDialog(activity, onDismiss = { activity.closeStagePanel() },
                        onLegal = { activity.showStageLegal() })
                }
                TvStageSurface.LEGAL -> TvLegalScreen(activity, consentRequired = false,
                    onClose = { activity.closeStagePanel() })
            }
        }
        if (!onStage) notice?.let {
            Box(Modifier.align(Alignment.BottomCenter).padding(bottom = 18.dp)
                .clip(RoundedCornerShape(12.dp)).background(Color(0xFF284469))
                .padding(horizontal = 22.dp, vertical = 12.dp)) {
                Label("$it  •  Press Back to dismiss", 14, Color.White)
            }
        }
        if (queuePanel && !legalPanel && !onStage) {
            TvQueueWaitingDialog(activity, onDismiss = { queuePanel = false },
                onLegal = { queuePanel = false; legalPanel = true })
        }
        if (!onStage && phonesPanel) {
            val phones = tvManagePhonesPresentation(activity.v2MemberIds, activity.v2ConnectedIds)
            Dialog(onDismissRequest = { if (!revokeBusy && revokeTarget == null) phonesPanel = false }) {
                LaunchedEffect(Unit) { phonesFocus.requestFocus() }
                BoxWithConstraints {
                    Column(Modifier.width(minOf(500.dp, maxWidth))
                        .heightIn(max = minOf(410.dp, (maxHeight - 24.dp).coerceAtLeast(1.dp)))
                        .clip(RoundedCornerShape(16.dp)).background(Color(0xFF142A49))
                        .border(1.dp, Color(0xFF345273), RoundedCornerShape(16.dp))
                        .padding(20.dp)) {
                        Label("MANAGE PHONES", 20, Color.White, FontWeight.Bold)
                        Label("${phones.pairedCount} registered phone${if (phones.pairedCount == 1) "" else "s"}",
                            12, Muted)
                        Spacer(Modifier.height(10.dp))
                        Box(Modifier.fillMaxWidth().height(1.dp).background(Color(0xFF30455E)))
                        Spacer(Modifier.height(12.dp))
                        Label("CONNECTED DEVICES", 12, Cyan, FontWeight.Bold)
                        Spacer(Modifier.height(8.dp))
                        Column(Modifier.fillMaxWidth().weight(1f, fill = false)
                            .verticalScroll(rememberScrollState()),
                            verticalArrangement = Arrangement.spacedBy(2.dp)) {
                            if (phones.devices.isEmpty()) {
                                Label("No phones have joined this session yet.", 13, Muted)
                            }
                            phones.devices.forEachIndexed { index, phone ->
                                val revokeFocus = remember(phone.id) { FocusRequester() }
                                Row(Modifier.fillMaxWidth().height(47.dp).padding(horizontal = 4.dp),
                                    verticalAlignment = Alignment.CenterVertically) {
                                    Label(phone.name, 15, Color.White, FontWeight.Bold)
                                    Spacer(Modifier.weight(1f))
                                    Label(if (phone.connected) "Online" else "Offline", 11, Muted)
                                    Spacer(Modifier.width(12.dp))
                                    TvJoinAction("REVOKE", false, Modifier.width(92.dp).height(34.dp),
                                        revokeFocus, {}, destructive = true, textSize = 11) {
                                        if (!revokeBusy) revokeTarget = phone
                                    }
                                }
                                if (index < phones.devices.lastIndex) {
                                    Box(Modifier.fillMaxWidth().height(1.dp)
                                        .background(Color(0xFF30455E)))
                                }
                            }
                        }
                        Spacer(Modifier.height(12.dp))
                        TvJoinAction("CLOSE", false, Modifier.fillMaxWidth().height(40.dp),
                            phonesFocus, {}) { if (!revokeBusy) phonesPanel = false }
                    }
                }
            }
            revokeTarget?.let { phone ->
                Dialog(onDismissRequest = { if (!revokeBusy) revokeTarget = null }) {
                    val cancelFocus = remember(phone.id) { FocusRequester() }
                    val confirmFocus = remember(phone.id) { FocusRequester() }
                    LaunchedEffect(phone.id) { cancelFocus.requestFocus() }
                    Column(Modifier.width(440.dp).clip(RoundedCornerShape(16.dp))
                        .background(Color(0xFF142A49))
                        .border(1.dp, Color(0xFF345273), RoundedCornerShape(16.dp))
                        .padding(20.dp)) {
                        Label("Remove ${phone.name}?", 20, Color.White, FontWeight.Bold)
                        Spacer(Modifier.height(12.dp))
                        Label("This phone will lose access to the current karaoke session and must scan the TV QR code again to reconnect.",
                            14, Muted)
                        Spacer(Modifier.height(20.dp))
                        Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                            TvJoinAction("CANCEL", false, Modifier.weight(1f).height(42.dp),
                                cancelFocus, {}) { if (!revokeBusy) revokeTarget = null }
                            TvJoinAction("REVOKE", false, Modifier.weight(1f).height(42.dp),
                                confirmFocus, {}, destructive = true) {
                                if (!revokeBusy) {
                                    revokeBusy = true
                                    activity.revokeV2Member(phone.id) { success ->
                                        revokeBusy = false
                                        revokeTarget = null
                                        if (!success) notice = "Unable to remove phone"
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
@Composable
private fun TvQueueWaitingDialog(activity: MainActivity, onDismiss: () -> Unit,
    onLegal: () -> Unit) {
    val rows = tvQueueWaitingRows(activity.v2UpcomingSongs, activity.v2StageSnapshot,
        activity.v2History)
    val current = activity.v2StageSnapshot
    Dialog(onDismissRequest = onDismiss) {
        val closeFocus = remember { FocusRequester() }
        LaunchedEffect(Unit) { closeFocus.requestFocus() }
        BoxWithConstraints {
            Column(Modifier.width(minOf(550.dp, maxWidth))
                .heightIn(max = minOf(520.dp, (maxHeight - 24.dp).coerceAtLeast(1.dp)))
                .clip(RoundedCornerShape(16.dp)).background(Color(0xFF142A49))
                .border(1.dp, Color(0xFF345273), RoundedCornerShape(16.dp))
                .padding(20.dp)) {
                Label("UPCOMING SONGS", 20, Color.White, FontWeight.Bold)
                Spacer(Modifier.height(7.dp))
                Label(if (current?.current == null) "Nothing is playing"
                    else "${current.status.uppercase(Locale.US)} · ${stageSongDisplay(
                        current.current.title, current.current.artist, current.current.channel).first}",
                    12, Muted)
                Spacer(Modifier.height(13.dp))
                Box(Modifier.fillMaxWidth().height(1.dp).background(Color(0xFF30455E)))
                Spacer(Modifier.height(10.dp))
                Column(Modifier.weight(1f, fill = false).verticalScroll(rememberScrollState()),
                    verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    if (rows.isEmpty()) Label("No upcoming songs", 14, Muted)
                    rows.forEachIndexed { index, row ->
                        var focused by remember(row.id) { mutableStateOf(false) }
                        Row(Modifier.fillMaxWidth()
                            .onFocusChanged { focused = it.isFocused }.focusable()
                            .clip(RoundedCornerShape(9.dp))
                            .background(if (focused) Color(0xFF203B59) else Color.Transparent)
                            .border(1.dp, if (focused) Cyan else Color.Transparent,
                                RoundedCornerShape(9.dp))
                            .padding(horizontal = 9.dp, vertical = 7.dp),
                            verticalAlignment = Alignment.CenterVertically) {
                            Label(String.format(Locale.US, "%02d", index + 1), 13, Cyan,
                                FontWeight.Bold)
                            Spacer(Modifier.width(12.dp))
                            Column(Modifier.weight(1f)) {
                                BasicText(row.title, maxLines = 2,
                                    overflow = TextOverflow.Ellipsis,
                                    style = TextStyle(color = Color.White, fontSize = 15.sp,
                                        fontWeight = FontWeight.SemiBold))
                                (row.artist ?: row.singer)?.let { Label(it, 11, Muted) }
                            }
                            Spacer(Modifier.width(8.dp))
                            BasicText(row.waitLabel, modifier = Modifier.width(126.dp), maxLines = 2,
                                style = TextStyle(color = Cyan, fontSize = 11.sp))
                        }
                    }
                }
                Spacer(Modifier.height(12.dp))
                TvJoinAction("PRIVACY & LEGAL", false, Modifier.fillMaxWidth().height(40.dp),
                    remember { FocusRequester() }, {}, onClick = onLegal)
                Spacer(Modifier.height(8.dp))
                TvJoinAction("CLOSE", false, Modifier.fillMaxWidth().height(40.dp),
                    closeFocus, {}, onClick = onDismiss)
            }
        }
    }
}

@Composable
private fun TvStageMode(activity: MainActivity) {
    val playback = activity.v2StageSnapshot
    val recoveryAvailable = stageRecoveryAvailable(playback)
    val retryFocus = remember { FocusRequester() }
    LaunchedEffect(recoveryAvailable, activity.automaticRetryPending) {
        if (recoveryAvailable) {
            activity.stopPlayerForRecovery()
            if (!activity.automaticRetryPending) retryFocus.requestFocus()
        }
    }
    BoxWithConstraints(Modifier.fillMaxSize().background(Color.Black),
        contentAlignment = Alignment.Center) {
        val frame = fittedStageFrame(maxWidth.value, maxHeight.value)
        Box(Modifier.width(frame.width.dp).height(frame.height.dp)) {
            if (!recoveryAvailable) {
                AndroidView(factory = { activity.youtubeView() }, modifier = Modifier.fillMaxSize())
            } else {
                Column(Modifier.align(Alignment.Center)
                    .width(minOf(360f, frame.width * .58f).dp)
                    .clip(RoundedCornerShape(14.dp)).background(Navy.copy(alpha = .94f))
                    .border(1.dp, Cyan.copy(alpha = .35f), RoundedCornerShape(14.dp))
                    .padding(20.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                    Label("UNABLE TO PLAY THIS SONG", 18, Color.White, FontWeight.Bold)
                    Spacer(Modifier.height(7.dp))
                    Label(if (activity.automaticRetryPending) "Trying again…"
                        else "This video cannot be played.", 13, Muted)
                    if (!activity.automaticRetryPending) {
                        Spacer(Modifier.height(17.dp))
                        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                            TvJoinAction("RETRY", false, Modifier.weight(1f).height(44.dp),
                                retryFocus, {}) {
                                if (!activity.recoveryBusy) activity.recoverFailedPlayback(true, playback?.playbackId)
                            }
                            TvJoinAction("SKIP", false, Modifier.weight(1f).height(44.dp),
                                remember { FocusRequester() }, {}) {
                                if (!activity.recoveryBusy) activity.recoverFailedPlayback(false, playback?.playbackId)
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun JoinSharedSessionContent(
    activity: MainActivity, focusers: List<FocusRequester>, onFocused: (Int) -> Unit,
    canReopen: Boolean, onReopen: () -> Unit, onNewInvitation: () -> Unit,
    onConnectedPhones: () -> Unit,
    onQueueInfo: () -> Unit,
    onLegalInfo: () -> Unit,
) {
    var nowMs by remember { mutableLongStateOf(System.currentTimeMillis()) }
    LaunchedEffect(activity.v2QrOffer) {
        while (true) { nowMs = System.currentTimeMillis(); delay(1_000) }
    }
    val ui = tvJoinUiPresentation(activity.v2QrOffer, activity.v2Code,
        activity.v2SessionOpen, activity.v2ConnectedIds, activity.activeSource,
        activity.playbackState, activity.v2UpcomingSongs.size, nowMs)
    BoxWithConstraints(Modifier.fillMaxSize().background(Color(0xFF111D30)),
        contentAlignment = Alignment.Center) {
        val layout = tvJoinLayout(maxWidth.value, maxHeight.value)
        val compact = layout.compact
        val qrSize = layout.qrSizeDp.dp
        Column(Modifier.width(layout.widthDp.dp).height(layout.heightDp.dp)
            .padding(horizontal = if (compact) 24.dp else 40.dp,
            vertical = if (compact) 17.dp else 27.dp)) {
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                Column {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Label("K-OKE", 27, Color(0xFFF1F5FA), FontWeight.Black)
                        Spacer(Modifier.width(9.dp))
                        IdleBrandAccent(activity)
                    }
                    Label("YOUR KARAOKE EXPERIENCE STARTS HERE", 10, Color(0xFFAABBD0))
                }
                Spacer(Modifier.weight(1f))
                Label(if (activity.v2SessionOpen) "SESSION OPEN" else "SESSION CLOSED",
                    12, if (activity.v2SessionOpen) Color(0xFF48C6A5) else Color(0xFFAABBD0),
                    FontWeight.Bold)
            }
            Spacer(Modifier.height(if (compact) 14.dp else 22.dp))
            Row(Modifier.weight(1f), horizontalArrangement = Arrangement.spacedBy(20.dp)) {
                Column(Modifier.weight(1.6f).fillMaxHeight()
                    .clip(RoundedCornerShape(18.dp)).background(Color(0xFF1B2B43))
                    .border(1.dp, Color(0xFF34465E), RoundedCornerShape(18.dp))
                    .padding(if (compact) 16.dp else 24.dp)) {
                    Label("CONNECT YOUR PHONE", 25, Color(0xFFF1F5FA), FontWeight.Bold)
                    Spacer(Modifier.height(5.dp))
                    Label("Scan the QR code to connect your phone to K-OKE.", 14, Color(0xFFAABBD0))
                    Spacer(Modifier.weight(1f))
                    Row(verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(20.dp)) {
                        Box(Modifier.clip(RoundedCornerShape(12.dp))
                            .background(Color.White).padding(5.dp)) { QrImage(ui.qrPayload, qrSize) }
                        Column(Modifier.weight(1f)) {
                            Label("SHARED PIN", 13, Color(0xFFAABBD0), FontWeight.Bold)
                            Spacer(Modifier.height(8.dp))
                            Label(ui.pinLabel, if (compact) 29 else 38, Color(0xFF67B9D8), FontWeight.Bold)
                            Spacer(Modifier.height(12.dp))
                            Label(ui.expiryLabel, 13, Color(0xFFAABBD0))
                        }
                    }
                    Spacer(Modifier.weight(1f))
                }
                Column(Modifier.weight(.9f).fillMaxHeight()
                    .verticalScroll(rememberScrollState()),
                    verticalArrangement = Arrangement.spacedBy(if (compact) 8.dp else 12.dp)) {
                    Row(Modifier.fillMaxWidth().height(if (compact) 84.dp else 94.dp)
                        .clip(RoundedCornerShape(12.dp)).background(Color(0xFF1B2B43))
                        .border(1.dp, Color(0xFF34465E), RoundedCornerShape(12.dp))
                        .padding(horizontal = 16.dp),
                        verticalAlignment = Alignment.CenterVertically) {
                        WaitingPhoneIcon()
                        Spacer(Modifier.width(12.dp))
                        Label(String.format(Locale.US, "%02d", ui.connectedCount),
                            if (compact) 32 else 36, Color(0xFF67B9D8), FontWeight.Bold)
                        Spacer(Modifier.width(14.dp))
                        Column(Modifier.weight(1f)) {
                            Label(if (ui.connectedCount == 1) "PHONE CONNECTED" else "PHONES CONNECTED",
                                12, Color(0xFFF1F5FA), FontWeight.Bold)
                            Spacer(Modifier.height(3.dp))
                            Label(if (ui.connectedCount == 0) "Waiting for a phone to join"
                                else "Ready to sing together", 11,
                                if (ui.connectedCount == 0) Muted else Color(0xFF48C6A5))
                        }
                    }
                    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        TvJoinAction("NEW INVITATION", false, Modifier.weight(1f).height(46.dp),
                            focusers[10], { onFocused(10) }, textSize = layout.actionTextSp) {
                            onNewInvitation()
                        }
                        TvJoinAction("MANAGE PHONES", false, Modifier.weight(1f).height(46.dp),
                            focusers[12], { onFocused(12) }, textSize = layout.actionTextSp) {
                            onConnectedPhones()
                        }
                    }
                    if (canReopen) {
                        TvJoinAction("OPEN SHARED SESSION", false,
                            Modifier.fillMaxWidth().height(42.dp),
                            focusers[11], { onFocused(11) }) { onReopen() }
                    }
                    QuickConnectionGuide(compact,
                        Modifier.height(if (compact) 136.dp else 170.dp))
                }
            }
            Spacer(Modifier.height(if (compact) 11.dp else 16.dp))
            Box(Modifier.fillMaxWidth().height(1.dp).background(Color(0xFF34465E)))
            Spacer(Modifier.height(10.dp))
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                Label(ui.playbackLabel, 13, Color(0xFFF1F5FA), FontWeight.Bold)
                if (activity.durationMs > 0L) {
                    Spacer(Modifier.width(13.dp))
                    Label("${formatSeconds(activity.positionMs)} / ${formatSeconds(activity.durationMs)}",
                        13, Color(0xFFAABBD0))
                }
                Spacer(Modifier.weight(1f))
                TvQueueInfoTrigger("PRIVACY & LEGAL", focusers[14],
                    { onFocused(14) }, onLegalInfo)
                Spacer(Modifier.width(12.dp))
                TvQueueInfoTrigger("UP NEXT · ${ui.upNextCount}", focusers[13],
                    { onFocused(13) }, onQueueInfo)
            }
        }
    }
}

@Composable
private fun IdleBrandAccent(activity: MainActivity) {
    val motionEnabled = remember(activity) {
        runCatching { Settings.Global.getFloat(activity.contentResolver,
            Settings.Global.ANIMATOR_DURATION_SCALE, 1f) > 0f }.getOrDefault(true)
    }
    val alpha = if (motionEnabled && activity.foreground) {
        val transition = rememberInfiniteTransition(label = "idle_brand_accent")
        val animated by transition.animateFloat(initialValue = .28f, targetValue = .68f,
            animationSpec = infiniteRepeatable(tween(3800), RepeatMode.Reverse),
            label = "idle_brand_alpha")
        animated
    } else .45f
    Box(Modifier.size(7.dp).clip(RoundedCornerShape(50)).background(Cyan.copy(alpha = alpha)))
}

@Composable
private fun TvQueueInfoTrigger(title: String, requester: FocusRequester,
    onFocused: () -> Unit, onClick: () -> Unit) {
    var focused by remember { mutableStateOf(false) }
    val shape = RoundedCornerShape(8.dp)
    Box(Modifier.focusRequester(requester)
        .onFocusChanged { focused = it.isFocused; if (it.isFocused) onFocused() }
        .onKeyEvent {
            if (it.type == KeyEventType.KeyUp &&
                (it.key == Key.DirectionCenter || it.key == Key.Enter || it.key == Key.NumPadEnter)) {
                onClick(); true
            } else false
        }.focusable().clip(shape)
        .border(if (focused) 2.dp else 0.dp, Cyan, shape)
        .clickable(onClick = onClick).padding(horizontal = 7.dp, vertical = 5.dp)) {
        Label(title, 14, Color(0xFF67B9D8), FontWeight.Bold)
    }
}

@Composable
private fun QuickConnectionGuide(compact: Boolean, modifier: Modifier = Modifier) {
    Column(modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp))
        .background(Color(0xFF17263C))
        .border(1.dp, Color(0xFF30455E), RoundedCornerShape(12.dp))
        .padding(horizontal = if (compact) 12.dp else 16.dp,
            vertical = if (compact) 10.dp else 14.dp)) {
        Label("QUICK CONNECTION GUIDE", 12, Muted, FontWeight.Bold)
        Spacer(Modifier.height(if (compact) 5.dp else 9.dp))
        listOf("Open K-OKE on your phone", "Tap Connection", "Scan the TV QR code")
            .forEachIndexed { index, instruction ->
                if (index > 0) {
                    Box(Modifier.fillMaxWidth().height(1.dp)
                        .background(Color(0xFF30455E).copy(alpha = .55f)))
                }
                Row(Modifier.fillMaxWidth().weight(1f),
                    verticalAlignment = Alignment.CenterVertically) {
                    Box(Modifier.size(if (compact) 27.dp else 31.dp)
                        .clip(RoundedCornerShape(7.dp))
                        .background(Color(0xFF203754)), contentAlignment = Alignment.Center) {
                        Label("0${index + 1}", 11, Cyan.copy(alpha = .82f), FontWeight.Bold)
                    }
                    Spacer(Modifier.width(10.dp))
                    BasicText(instruction, style = TextStyle(
                        color = Muted.copy(alpha = .92f),
                        fontSize = (if (compact) 11 else 12).sp,
                        lineHeight = (if (compact) 13 else 15).sp,
                        fontStyle = FontStyle.Italic))
                }
            }
    }
}

@Composable
private fun TvJoinAction(title: String, primary: Boolean, modifier: Modifier,
    focusRequester: FocusRequester, onFocused: () -> Unit,
    destructive: Boolean = false, textSize: Int = 14, onClick: () -> Unit) {
    var focused by remember { mutableStateOf(false) }
    val shape = RoundedCornerShape(12.dp)
    Box(modifier.focusRequester(focusRequester)
        .onFocusChanged { focused = it.isFocused; if (it.isFocused) onFocused() }
        .onKeyEvent {
            if (it.type == KeyEventType.KeyUp &&
                (it.key == Key.DirectionCenter || it.key == Key.Enter || it.key == Key.NumPadEnter)) {
                onClick(); true
            } else false
        }.focusable().clip(shape)
        .background(if (primary && !focused) Color(0xFF67B9D8) else Color(0xFF29405C))
        .border(if (focused) 3.dp else 1.dp,
            if (focused) Cyan else Color(0xFF34465E), shape)
        .clickable(onClick = onClick), contentAlignment = Alignment.Center) {
        Label(title, textSize, if (destructive) Destructive else if (primary && !focused) Navy
            else Color(0xFFF1F5FA), FontWeight.Bold)
    }
}
@Composable
private fun WaitingPhoneIcon() {
    Canvas(Modifier.size(28.dp, 39.dp)) {
        drawRoundRect(Color(0xFFAFC0D5), cornerRadius = CornerRadius(5.dp.toPx()),
            style = Stroke(width = 2.dp.toPx()))
        drawLine(Color(0xFFAFC0D5), Offset(size.width * 0.35f, 5.dp.toPx()),
            Offset(size.width * 0.65f, 5.dp.toPx()), strokeWidth = 1.5.dp.toPx())
        drawCircle(Color(0xFFAFC0D5), radius = 1.5.dp.toPx(),
            center = Offset(size.width / 2f, size.height - 5.dp.toPx()))
    }
}

@Composable
private fun QrImage(value: String, size: Dp = 230.dp) {
    val bitmap = remember(value) {
        tvJoinQrMatrix(value)?.let { matrix ->
            val pixels = IntArray(matrix.width * matrix.height) { index ->
                if (matrix[index % matrix.width, index / matrix.width])
                    android.graphics.Color.BLACK else android.graphics.Color.WHITE
            }
            Bitmap.createBitmap(matrix.width, matrix.height, Bitmap.Config.ARGB_8888).apply {
                setPixels(pixels, 0, matrix.width, 0, 0, matrix.width, matrix.height)
            }.asImageBitmap()
        }
    }
    if (bitmap != null) {
        Image(bitmap = bitmap, contentDescription = "Short-lived TV pairing QR code",
            modifier = Modifier.size(size).background(Color.White).padding(6.dp),
            filterQuality = FilterQuality.None)
    } else {
        Box(Modifier.size(size).clip(RoundedCornerShape(10.dp))
            .background(Color(0xFF142A49)).border(1.dp, Color(0xFF345273), RoundedCornerShape(10.dp))
            .padding(18.dp), contentAlignment = Alignment.Center) {
            Label("QR unavailable · secure TV connection starting", 13, Color(0xFFAFC0D5))
        }
    }
}

@Composable
private fun Tile(title: String, subtitle: String, accent: Color, modifier: Modifier = Modifier,
    focusRequester: FocusRequester? = null, onFocused: () -> Unit = {}, onClick: () -> Unit) {
    var focused by remember { mutableStateOf(false) }
    val shape = RoundedCornerShape(16.dp)
    Box(modifier.then(if (focusRequester != null) Modifier.focusRequester(focusRequester) else Modifier)
        .onFocusChanged { focused = it.isFocused; if (it.isFocused) onFocused() }
        .onKeyEvent {
            if (it.type == KeyEventType.KeyUp &&
                (it.key == Key.DirectionCenter || it.key == Key.Enter || it.key == Key.NumPadEnter)) {
                onClick(); true
            } else false
        }.focusable().clip(shape).background(if (focused) Color(0xFF234A75) else Panel)
        .border(BorderStroke(if (focused) 3.dp else 1.dp,
            if (focused) Cyan else Color(0xFF315174)), shape)
        .clickable(onClick = onClick).padding(horizontal = 17.dp, vertical = 9.dp)) {
        Column {
            Label(title, 17, if (focused) Color.White else accent, FontWeight.Bold)
            Spacer(Modifier.height(3.dp))
            Label(subtitle, 11, Muted)
        }
    }
}

@Composable
private fun Label(value: String, size: Int, color: Color, weight: FontWeight = FontWeight.Normal) {
    BasicText(value, style = TextStyle(color = color, fontSize = size.sp, fontWeight = weight))
}

@Composable
private fun TvLegalScreen(activity: MainActivity, consentRequired: Boolean, onClose: () -> Unit) {
    val privacy = remember(activity) { runCatching {
        activity.assets.open("privacy.md").bufferedReader().use { it.readText() }
    }.getOrNull() }
    val terms = remember(activity) { runCatching {
        activity.assets.open("terms.md").bufferedReader().use { it.readText() }
    }.getOrNull() }
    var showTerms by remember { mutableStateOf(false) }
    var agreed by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf<String?>(null) }
    var documentFocused by remember { mutableStateOf(false) }
    val policyFocus = remember { FocusRequester() }
    LaunchedEffect(Unit) { policyFocus.requestFocus() }
    fun readable(value: String): String = value
        .replace(Regex("\\[([^]]+)]\\([^)]+\\)"), "$1")
        .replace(Regex("(?m)^#+\\s*"), "")
        .replace("**", "")

    Box(Modifier.fillMaxSize().background(Navy).padding(26.dp)) {
        Column(Modifier.fillMaxSize()) {
            Label(if (consentRequired) "BEFORE USING K-OKE" else "PRIVACY & LEGAL",
                26, Color.White, FontWeight.Bold)
            Spacer(Modifier.height(8.dp))
            Label("Read the policies below. Version $TV_LEGAL_VERSION", 15, Muted)
            Spacer(Modifier.height(14.dp))
            Row(Modifier.fillMaxWidth().weight(1f),
                horizontalArrangement = Arrangement.spacedBy(18.dp)) {
                Column(Modifier.width(270.dp).verticalScroll(rememberScrollState()),
                    verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    TvJoinAction("PRIVACY POLICY", false, Modifier.fillMaxWidth().height(43.dp),
                        policyFocus, {}) { showTerms = false }
                    TvJoinAction("TERMS OF USE", false, Modifier.fillMaxWidth().height(43.dp),
                        remember { FocusRequester() }, {}) { showTerms = true }
                    TvJoinAction("YOUTUBE TERMS", false, Modifier.fillMaxWidth().height(43.dp),
                        remember { FocusRequester() }, {}) {
                        if (!activity.openLegalUrl("https://www.youtube.com/t/terms"))
                            error = "No browser is available on this TV."
                    }
                    TvJoinAction("GOOGLE PRIVACY POLICY", false,
                        Modifier.fillMaxWidth().height(43.dp), remember { FocusRequester() }, {}) {
                        if (!activity.openLegalUrl("https://www.google.com/policies/privacy"))
                            error = "No browser is available on this TV."
                    }
                    TvJoinAction("EMAIL K-OKE", false,
                        Modifier.fillMaxWidth().height(43.dp), remember { FocusRequester() }, {}) {
                        if (!activity.openLegalUrl("mailto:$TV_LEGAL_CONTACT"))
                            error = "No email app is available. Use $TV_LEGAL_CONTACT on your phone."
                    }
                    if (consentRequired) {
                        TvJoinAction(if (agreed) "☑ I AGREE" else "☐ I AGREE", false,
                            Modifier.fillMaxWidth().height(43.dp), remember { FocusRequester() }, {}) {
                            agreed = !agreed
                        }
                        TvJoinAction("AGREE & CONTINUE", false,
                            Modifier.fillMaxWidth().height(43.dp), remember { FocusRequester() }, {}) {
                            if (tvLegalCanContinue(agreed, privacy != null, terms != null) &&
                                !activity.acceptLegal())
                                error = "Unable to save agreement. Try again."
                        }
                        TvJoinAction("DECLINE & EXIT", false,
                            Modifier.fillMaxWidth().height(43.dp), remember { FocusRequester() }, {}) {
                            activity.finish()
                        }
                    } else {
                        TvJoinAction("CLOSE", false, Modifier.fillMaxWidth().height(43.dp),
                            remember { FocusRequester() }, {}, onClick = onClose)
                    }
                }
                Column(Modifier.weight(1f).fillMaxHeight()
                    .clip(RoundedCornerShape(12.dp)).background(Panel)
                    .border(if (documentFocused) 3.dp else 1.dp,
                        if (documentFocused) Cyan else Color(0xFF345273), RoundedCornerShape(12.dp))
                    .onFocusChanged { documentFocused = it.isFocused }
                    .focusable()
                    .verticalScroll(rememberScrollState()).padding(18.dp)) {
                    val text = if (showTerms) terms else privacy
                    Label(if (showTerms) "TERMS OF USE" else "PRIVACY POLICY",
                        19, Cyan, FontWeight.Bold)
                    Spacer(Modifier.height(12.dp))
                    BasicText(if (text == null) "Policy text is unavailable. Agreement is blocked."
                        else readable(text),
                        style = TextStyle(color = Color.White, fontSize = 14.sp,
                            lineHeight = 20.sp))
                }
            }
            Spacer(Modifier.height(10.dp))
            Label("Privacy, support and data deletion: $TV_LEGAL_CONTACT", 13, Muted)
            Label("Data deletion: use Manage Phones to revoke a phone. TV queue/history may remain; an offline TV cannot confirm remote deletion. Removing K-OKE data does not delete YouTube data.",
                12, Muted)
            error?.let { Spacer(Modifier.height(6.dp)); Label(it, 13, Destructive) }
        }
    }
}
