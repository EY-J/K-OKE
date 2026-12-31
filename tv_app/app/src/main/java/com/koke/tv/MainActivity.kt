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
import androidx.compose.foundation.gestures.scrollBy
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
import androidx.compose.runtime.State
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
import androidx.compose.ui.draw.drawBehind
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
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.compose.ui.window.Dialog
import androidx.compose.foundation.selection.toggleable
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.LinkAnnotation
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextLinkStyles
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.withLink
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.focus.FocusDirection
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.LineBreak
import androidx.compose.ui.text.style.LineHeightStyle
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.IntSize
import kotlin.math.ceil
import java.util.Locale
import java.util.concurrent.Executors
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

private val Navy = Color(0xFF111D30)
private val Panel = Color(0xFF1B2B43)
private val Cyan = Color(0xFF67B9D8)
private val Destructive = Color(0xFFFF707A)

private val Muted = Color(0xFFAABBD0)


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
    internal var joinInitializing by mutableStateOf(true)
        private set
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
    private fun refreshJoinPresentation() {
        v2QrOffer = server.v2Invitation()
        v2Code = server.v2ManualCode()
        v2SessionOpen = server.v2SessionOpen()
        v2Participants = server.v2ParticipantCount()
        v2ConnectedIds = server.v2ConnectedParticipantIds()
        v2CanReopen = server.canReopenClosedSession()
        v2ActivationState = server.v2ActivationState()
        v2MemberIds = server.v2Members().filter { !it.revoked && it.expiresAtMs > System.currentTimeMillis() }
            .map { it.participantId }
    }
    private val statusTick = object : Runnable {
        override fun run() {
            if (::server.isInitialized) {
                refreshJoinPresentation()
                v2UpcomingSongs = server.v2UpcomingSongs()
                v2StageSnapshot = server.v2PlaybackSnapshot()
                val history = server.v2PlaybackHistorySnapshot().second
                if (v2History != history) v2History = history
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
                    refreshJoinPresentation()
                    joinInitializing = false
                }
            },
            listenerFailed = {
                if (server === created && !isDestroyed) {
                    serverRetry.failed()
                    refreshJoinPresentation()
                    joinInitializing = false
                }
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
            val order = listOfNotNull(10, 12, 14, if (activity.v2CanReopen) 11 else null)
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
                        Label("CONNECTED DEVICES", 12, Cyan, FontWeight.SemiBold)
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
                                    Label(phone.name, 15, Color.White, FontWeight.Medium,
                                        modifier = Modifier.weight(1f), maxLines = 1)
                                    Spacer(Modifier.width(8.dp))
                                    Label(if (phone.connected) "Online" else "Offline", 11, Muted,
                                        FontWeight.Medium)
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
                    12, Muted, FontWeight.Medium, maxLines = 2)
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
                                FontWeight.Medium)
                            Spacer(Modifier.width(12.dp))
                            Column(Modifier.weight(1f)) {
                                Label(row.title, 15, Color.White, FontWeight.SemiBold, maxLines = 2)
                                (row.artist ?: row.singer)?.let {
                                    Label(it, 11, Muted, FontWeight.Medium, maxLines = 1)
                                }
                            }
                            Spacer(Modifier.width(8.dp))
                            Label(row.waitLabel, 11, Cyan, FontWeight.Medium,
                                modifier = Modifier.width(126.dp), maxLines = 2)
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
    onLegalInfo: () -> Unit,
) {
    var nowMs by remember { mutableLongStateOf(System.currentTimeMillis()) }
    LaunchedEffect(activity.v2QrOffer) {
        while (true) { nowMs = System.currentTimeMillis(); delay(1_000) }
    }
    val ui = tvJoinUiPresentation(activity.v2QrOffer, activity.v2Code,
        activity.v2SessionOpen, activity.v2ConnectedIds, activity.activeSource,
        activity.playbackState, activity.v2UpcomingSongs.size, nowMs,
        initializing = activity.joinInitializing && activity.v2ActivationState != "blocked")
    val motionEnabled = remember(activity, activity.foreground) {
        runCatching { Settings.Global.getFloat(activity.contentResolver,
            Settings.Global.ANIMATOR_DURATION_SCALE, 1f) > 0f }.getOrDefault(true)
    }
    val shimmer = if (ui.showSkeleton && activity.foreground && motionEnabled) {
        rememberInfiniteTransition(label = "join_skeleton").animateFloat(
            initialValue = 0f, targetValue = 1f,
            animationSpec = infiniteRepeatable(tween(1800), RepeatMode.Restart),
            label = "join_skeleton_phase")
    } else null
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
                        Label("K-OKE", 27, Color(0xFFF1F5FA), FontWeight.Bold)
                        Spacer(Modifier.width(9.dp))
                        IdleBrandAccent(activity)
                    }
                    Label("YOUR KARAOKE EXPERIENCE STARTS HERE", 10, Color(0xFFAABBD0), FontWeight.Medium)
                }
                Spacer(Modifier.weight(1f))
                if (ui.showSkeleton) {
                    TvJoinSkeletonBlock(Modifier.width(88.dp).height(14.dp), 5.dp, shimmer)
                } else {
                    Label(if (activity.v2SessionOpen) "SESSION OPEN" else "SESSION CLOSED",
                        12, if (activity.v2SessionOpen) Color(0xFF48C6A5) else Color(0xFFAABBD0),
                        FontWeight.Medium)
                }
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
                        if (ui.showSkeleton) {
                            TvJoinSkeletonBlock(Modifier.size(qrSize + 10.dp)
                                .semantics { contentDescription = "Loading session information" },
                                12.dp, shimmer)
                        } else {
                            Box(Modifier.clip(RoundedCornerShape(12.dp))
                                .background(Color.White).padding(5.dp)) { QrImage(ui.qrPayload, qrSize) }
                        }
                        Column(Modifier.weight(1f)) {
                            Label("SHARED PIN", 13, Color(0xFFAABBD0), FontWeight.Medium)
                            Spacer(Modifier.height(8.dp))
                            if (ui.showSkeleton) {
                                TvJoinSkeletonBlock(Modifier.fillMaxWidth(.85f)
                                    .height(if (compact) 35.dp else 45.dp), 7.dp, shimmer)
                                Spacer(Modifier.height(12.dp))
                                TvJoinSkeletonBlock(Modifier.fillMaxWidth(.9f).height(15.dp), 5.dp, shimmer)
                            } else {
                                Label(ui.pinLabel, if (compact) 29 else 38, Color(0xFF67B9D8), FontWeight.Bold)
                                Spacer(Modifier.height(12.dp))
                                Label(ui.expiryLabel, 13, Color(0xFFAABBD0), FontWeight.Medium)
                            }
                        }
                    }
                    Spacer(Modifier.weight(1f))
                }
                BoxWithConstraints(Modifier.weight(.9f).fillMaxHeight()) {
                    val guideLayout = tvJoinGuideLayout(maxHeight.value, compact, canReopen)
                    val actionHeight = guideLayout.actionHeightDp.dp
                    val actionTextSize = if (guideLayout.inlineReopen) 10 else layout.actionTextSp
                    Column(Modifier.fillMaxSize(),
                        verticalArrangement = Arrangement.spacedBy(guideLayout.gapDp.dp)) {
                        Row(Modifier.fillMaxWidth().height(guideLayout.phonesHeightDp.dp)
                            .clip(RoundedCornerShape(12.dp)).background(Color(0xFF1B2B43))
                            .border(1.dp, Color(0xFF34465E), RoundedCornerShape(12.dp))
                            .padding(horizontal = 16.dp),
                            verticalAlignment = Alignment.CenterVertically) {
                            WaitingPhoneIcon()
                            Spacer(Modifier.width(12.dp))
                            if (ui.showSkeleton) {
                                TvJoinSkeletonBlock(Modifier.width(39.dp).height(37.dp), 6.dp, shimmer)
                                Spacer(Modifier.width(14.dp))
                                Column(Modifier.weight(1f)) {
                                    TvJoinSkeletonBlock(Modifier.fillMaxWidth(.90f).height(14.dp), 5.dp, shimmer)
                                    Spacer(Modifier.height(5.dp))
                                    TvJoinSkeletonBlock(Modifier.fillMaxWidth(.70f).height(12.dp), 5.dp, shimmer)
                                }
                            } else {
                                Label(String.format(Locale.US, "%02d", ui.connectedCount),
                                    if (compact) 32 else 36, Color(0xFF67B9D8), FontWeight.Bold)
                                Spacer(Modifier.width(14.dp))
                                Column(Modifier.weight(1f)) {
                                    Label(if (ui.connectedCount == 1) "PHONE CONNECTED" else "PHONES CONNECTED",
                                        12, Color(0xFFF1F5FA), FontWeight.Medium)
                                    Spacer(Modifier.height(3.dp))
                                    Label(if (ui.connectedCount == 0) "Waiting for a phone to join"
                                        else "Ready to sing together", 11,
                                        if (ui.connectedCount == 0) Muted else Color(0xFF48C6A5), FontWeight.Medium)
                                }
                            }
                        }
                        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            TvJoinAction("NEW INVITATION", false, Modifier.weight(1f).height(actionHeight),
                                focusers[10], { onFocused(10) }, textSize = actionTextSize) {
                                onNewInvitation()
                            }
                            TvJoinAction("MANAGE PHONES", false, Modifier.weight(1f).height(actionHeight),
                                focusers[12], { onFocused(12) }, textSize = actionTextSize) {
                                onConnectedPhones()
                            }
                            if (guideLayout.inlineReopen) {
                                TvJoinAction("OPEN SHARED SESSION", false,
                                    Modifier.weight(1f).height(actionHeight),
                                    focusers[11], { onFocused(11) }, textSize = actionTextSize) { onReopen() }
                            }
                        }
                        if (canReopen && !guideLayout.inlineReopen) {
                            TvJoinAction("OPEN SHARED SESSION", false,
                                Modifier.fillMaxWidth().height(42.dp),
                                focusers[11], { onFocused(11) }) { onReopen() }
                        }
                        QuickConnectionGuide(Modifier.weight(1f))
                    }
                }
            }
            Spacer(Modifier.height(if (compact) 11.dp else 16.dp))
            Box(Modifier.fillMaxWidth().height(1.dp).background(Color(0xFF34465E)))
            Spacer(Modifier.height(10.dp))
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.End,
                verticalAlignment = Alignment.CenterVertically) {
                TvFooterTextAction("PRIVACY & LEGAL", focusers[14],
                    { onFocused(14) }, onLegalInfo)
            }
        }
    }
}

@Composable
private fun TvJoinSkeletonBlock(modifier: Modifier, radius: Dp, phase: State<Float>?) {
    val base = Color(0xFF29405C)
    val highlight = androidx.compose.ui.graphics.lerp(base, Muted, .12f)
    Box(modifier.clip(RoundedCornerShape(radius)).drawBehind {
        if (phase == null) {
            drawRect(base)
        } else {
            val center = size.width * (-1f + 3f * phase.value)
            drawRect(Brush.horizontalGradient(
                colors = listOf(base, highlight, base),
                startX = center - size.width / 2f,
                endX = center + size.width / 2f))
        }
    })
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
private fun TvFooterTextAction(title: String, requester: FocusRequester,
    onFocused: () -> Unit, onClick: () -> Unit) {
    var focused by remember { mutableStateOf(false) }
    Box(Modifier.focusRequester(requester)
        .onFocusChanged { focused = it.isFocused; if (it.isFocused) onFocused() }
        .clickable(role = Role.Button, onClick = onClick)
        .padding(horizontal = 7.dp, vertical = 5.dp)) {
        BasicText(title, style = TvTypography.style(14, Cyan, FontWeight.SemiBold).copy(
            textDecoration = if (focused) TextDecoration.Underline else TextDecoration.None,
        ))
    }
}

@Composable
private fun QuickConnectionGuide(modifier: Modifier) {
    val steps = listOf(
        Triple(GuideIcon.PHONE, "Open K-OKE", "Tap Connection on your phone"),
        Triple(GuideIcon.SCAN, "Scan the QR code", "Tap Scan TV QR"),
        Triple(GuideIcon.KEY, "Enter the PIN", "Use the six-digit PIN shown"),
    )
    val shape = RoundedCornerShape(12.dp)
    BoxWithConstraints(modifier.fillMaxWidth().clip(shape)
        .background(Color(0xFF17263C)).border(1.dp, Color(0xFF30455E), shape)) {
        val compact = maxHeight < 132.dp || maxWidth < 230.dp
        val lineHeightStyle = LineHeightStyle(LineHeightStyle.Alignment.Center, LineHeightStyle.Trim.None)
        val titleStyle = TvTypography.style(
            if (compact) 12 else 14, Color(0xFFF1F5FA), FontWeight.SemiBold,
            lineHeight = (if (compact) 13 else 16).sp,
        ).copy(lineHeightStyle = lineHeightStyle)
        val subtitleStyle = TvTypography.style(
            if (compact) 11 else 12, Muted,
            lineHeight = (if (compact) 12 else 15).sp,
            letterSpacing = if (compact) (-0.04f).em else TextUnit.Unspecified,
        ).copy(lineHeightStyle = lineHeightStyle)
        Column(Modifier.fillMaxSize()
            .padding(horizontal = 16.dp, vertical = if (maxHeight < 160.dp) 8.dp else 16.dp),
            verticalArrangement = Arrangement.SpaceBetween) {
            BasicText("Connect in 3 steps", style = titleStyle.copy(color = Muted))
            for ((icon, title, subtitle) in steps) {
                Row(Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(if (compact) 12.dp else 14.dp),
                    verticalAlignment = Alignment.CenterVertically) {
                    QuickGuideIcon(icon, if (compact) 20.dp else 28.dp)
                    Column(Modifier.weight(1f)) {
                        BasicText(title, style = titleStyle)
                        BasicText(subtitle, style = subtitleStyle)
                    }
                }
            }
        }
    }
}

private enum class GuideIcon { PHONE, SCAN, KEY }

@Composable
private fun QuickGuideIcon(icon: GuideIcon, iconSize: Dp) {
    Canvas(Modifier.size(iconSize)) {
        val w = size.width
        val h = size.height
        val stroke = Stroke(width = 1.8.dp.toPx(), cap = StrokeCap.Round)
        fun point(x: Float, y: Float) = Offset(w * x, h * y)

        when (icon) {
            GuideIcon.PHONE -> {
                drawRoundRect(Cyan, topLeft = point(.24f, .06f),
                    size = Size(w * .52f, h * .88f),
                    cornerRadius = CornerRadius(w * .09f), style = stroke)
                drawLine(Cyan, point(.43f, .16f), point(.57f, .16f),
                    strokeWidth = stroke.width, cap = StrokeCap.Round)
                drawLine(Cyan, point(.44f, .84f), point(.56f, .84f),
                    strokeWidth = stroke.width, cap = StrokeCap.Round)
            }
            GuideIcon.SCAN -> {
                val corners = Path().apply {
                    moveTo(w * .34f, h * .10f)
                    lineTo(w * .10f, h * .10f)
                    lineTo(w * .10f, h * .34f)
                    moveTo(w * .66f, h * .10f)
                    lineTo(w * .90f, h * .10f)
                    lineTo(w * .90f, h * .34f)
                    moveTo(w * .90f, h * .66f)
                    lineTo(w * .90f, h * .90f)
                    lineTo(w * .66f, h * .90f)
                    moveTo(w * .34f, h * .90f)
                    lineTo(w * .10f, h * .90f)
                    lineTo(w * .10f, h * .66f)
                }
                drawPath(corners, Cyan, style = stroke)
                for ((x, y) in listOf(.30f to .30f, .56f to .30f, .30f to .56f)) {
                    drawRoundRect(Cyan, topLeft = point(x, y),
                        size = Size(w * .14f, h * .14f),
                        cornerRadius = CornerRadius(w * .02f), style = stroke)
                }
                drawCircle(Cyan, radius = w * .035f, center = point(.64f, .64f))
            }
            GuideIcon.KEY -> {
                drawCircle(Cyan, radius = w * .21f, center = point(.29f, .42f), style = stroke)
                val shaft = Path().apply {
                    moveTo(w * .50f, h * .42f)
                    lineTo(w * .90f, h * .42f)
                    lineTo(w * .90f, h * .65f)
                    moveTo(w * .73f, h * .42f)
                    lineTo(w * .73f, h * .59f)
                }
                drawPath(shaft, Cyan, style = stroke)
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
            else Color(0xFFF1F5FA), FontWeight.SemiBold)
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
            Label("QR unavailable", 13, Color(0xFFAFC0D5))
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
            Label(title, 17, if (focused) Color.White else accent, FontWeight.SemiBold)
            Spacer(Modifier.height(3.dp))
            Label(subtitle, 11, Muted)
        }
    }
}

@Composable
private fun Label(
    value: String,
    size: Int,
    color: Color,
    weight: FontWeight = FontWeight.Normal,
    modifier: Modifier = Modifier,
    maxLines: Int = Int.MAX_VALUE,
) {
    BasicText(
        value,
        modifier = modifier,
        style = TvTypography.style(size, color, weight),
        maxLines = maxLines,
        overflow = if (maxLines == Int.MAX_VALUE) TextOverflow.Clip else TextOverflow.Ellipsis,
    )
}

private enum class TvLegalDocument(val title: String, val asset: String) {
    PRIVACY("Privacy Policy", "privacy.md"),
    TERMS("Terms of Use", "terms.md"),
}

private const val TV_YOUTUBE_TERMS = "https://www.youtube.com/t/terms"
private const val TV_GOOGLE_PRIVACY = "https://www.google.com/policies/privacy"

@Composable
private fun TvLegalScreen(activity: MainActivity, consentRequired: Boolean, onClose: () -> Unit) {
    val documents = remember(activity) {
        TvLegalDocument.entries.associateWith { document ->
            runCatching {
                activity.assets.open(document.asset).bufferedReader().use { it.readText() }
            }.getOrNull()?.takeIf { it.isNotBlank() }
        }
    }
    val privacyAvailable = documents[TvLegalDocument.PRIVACY] != null
    val termsAvailable = documents[TvLegalDocument.TERMS] != null
    var agreed by remember { mutableStateOf(false) }
    var document by remember { mutableStateOf<TvLegalDocument?>(null) }
    var showingSupport by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf<String?>(null) }
    val privacyFocus = remember { FocusRequester() }
    val termsFocus = remember { FocusRequester() }
    val supportFocus = remember { FocusRequester() }
    var returnFocus by remember { mutableStateOf(privacyFocus) }

    fun closePage() {
        document = null
        showingSupport = false
        error = null
    }
    fun openLink(url: String) {
        error = if (activity.openLegalUrl(url)) null
        else if (url.startsWith("mailto:")) "No email app is available. Email $TV_LEGAL_CONTACT from your phone."
        else "No browser is available on this TV."
    }

    BackHandler {
        when {
            document != null || showingSupport -> closePage()
            consentRequired -> activity.finish()
            else -> onClose()
        }
    }
    val selectedDocument = document
    if (selectedDocument != null) {
        TvLegalReader(selectedDocument, documents[selectedDocument], error,
            onBack = ::closePage, onLink = { url ->
                if (url == "KOKE-PRIVACY-POLICY.md") {
                    document = TvLegalDocument.PRIVACY
                    error = null
                } else openLink(url)
            })
        return
    }
    if (showingSupport) {
        TvLegalSupport(error, onBack = ::closePage, onLink = ::openLink)
        return
    }

    LaunchedEffect(Unit) { returnFocus.requestFocus() }
    BoxWithConstraints(Modifier.fillMaxSize().background(Navy)) {
        Image(
            painter = painterResource(R.drawable.tv_legal_background),
            contentDescription = null,
            modifier = Modifier.fillMaxSize(),
            contentScale = ContentScale.Crop,
        )
        // Keep the composition proportional to the 1280 x 720 reference viewport.
        val scale = minOf(maxWidth.value / 1280f, maxHeight.value / 720f)
        fun length(value: Int) = (value * scale).dp
        fun font(value: Int) = (value * scale).toInt().coerceAtLeast(1)
        val actionHeight = length(66)
        val canContinue = tvLegalCanContinue(agreed, privacyAvailable, termsAvailable)

        Column(Modifier.fillMaxSize().padding(horizontal = length(80), vertical = length(55))) {
            // The welcome content fits at standard font sizes. Larger text can scroll
            // within this area while the support link remains in the footer.
            Column(Modifier.weight(1f).width(length(600)).verticalScroll(rememberScrollState())) {
                Row(verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(length(14))) {
                    TvLegalBrandMark(length(38), length(32))
                    Label("K-OKE", font(27), Color.White, FontWeight.Bold)
                }
                Spacer(Modifier.height(length(40)))
                Label(if (consentRequired) "Before you sing" else "Privacy & Legal",
                    font(56), Color.White, FontWeight.Bold)
                Spacer(Modifier.height(length(14)))
                BasicText(
                    "K-OKE uses YouTube to find and play videos.\nOther singers can see your nickname and song choices.",
                    style = TvTypography.style(font(23), Muted, lineHeight = font(32).sp),
                )
                Spacer(Modifier.height(length(33)))
                Row(Modifier.height(IntrinsicSize.Min), horizontalArrangement = Arrangement.spacedBy(length(20))) {
                    TvLegalDocument.entries.forEach { choice ->
                        val requester = if (choice == TvLegalDocument.PRIVACY) privacyFocus else termsFocus
                        TvLegalAction(Modifier.weight(1f).heightIn(min = actionHeight).fillMaxHeight()
                            .focusRequester(requester), horizontalPadding = 20.dp, onClick = {
                                returnFocus = requester
                                document = choice
                                error = null
                            }) {
                            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(11.dp)) {
                                TvLegalIcon(choice, length(24))
                                Box(Modifier.weight(1f)) {
                                    BasicText(choice.title, style = TvTypography.style(
                                        font(21), Color.White, FontWeight.SemiBold,
                                        letterSpacing = if (scale < 0.55f) (-0.05f).em
                                            else TextUnit.Unspecified))
                                }
                                TvLegalChevron()
                            }
                        }
                    }
                }
                if (consentRequired) {
                    Spacer(Modifier.height(length(27)))
                    TvLegalAgreement(agreed, font(21), length(26), length(42)) { agreed = it }
                    Spacer(Modifier.height(length(19)))
                    Row(horizontalArrangement = Arrangement.spacedBy(length(20))) {
                        TvLegalAction(Modifier.weight(1f).heightIn(min = actionHeight),
                            enabled = canContinue, style = TvLegalActionStyle.PRIMARY, onClick = {
                                if (canContinue && !activity.acceptLegal()) {
                                    error = "Unable to save agreement. Try again."
                                }
                            }) {
                            Label("Continue", font(21), if (canContinue) Navy else Muted, FontWeight.SemiBold)
                        }
                        TvLegalAction(Modifier.weight(1f).heightIn(min = actionHeight),
                            style = TvLegalActionStyle.OUTLINED, onClick = { activity.finish() }) {
                            Label("Decline & Exit", font(21), Color.White, FontWeight.SemiBold)
                        }
                    }
                    if (!privacyAvailable || !termsAvailable) {
                        Spacer(Modifier.height(length(8)))
                        Label("Policy text is unavailable. Agreement is blocked.", font(16), Destructive)
                    }
                }
                error?.let {
                    Spacer(Modifier.height(length(8)))
                    Label(it, font(16), Destructive)
                }
            }
            Row(Modifier.fillMaxWidth().padding(top = length(8)),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically) {
                TvLegalAction(Modifier.focusRequester(supportFocus).heightIn(min = length(42))
                    .weight(1f, fill = false), style = TvLegalActionStyle.LINK, onClick = {
                        returnFocus = supportFocus
                        showingSupport = true
                        error = null
                    }) {
                    Row(verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(length(12))) {
                        Label("YouTube, Google & support", font(20), Muted, FontWeight.SemiBold)
                        TvLegalChevron()
                    }
                }
                Spacer(Modifier.width(length(16)))
                Label("Policy version $TV_LEGAL_VERSION", font(17), Muted, FontWeight.Medium)
            }
        }
    }
}

@Composable
private fun TvLegalSupport(error: String?, onBack: () -> Unit, onLink: (String) -> Unit) {
    val backFocus = remember { FocusRequester() }
    LaunchedEffect(Unit) { backFocus.requestFocus() }
    BoxWithConstraints(Modifier.fillMaxSize().background(Navy)) {
        val compact = maxHeight < 470.dp
        val margin = if (compact) 22.dp else 38.dp
        val width = (maxWidth - margin * 2).coerceIn(0.dp, 820.dp)
        val bodySize = if (compact) 15 else 18
        Column(Modifier.padding(margin).width(width).verticalScroll(rememberScrollState()),
            verticalArrangement = Arrangement.spacedBy(if (compact) 10.dp else 16.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(16.dp)) {
                TvLegalAction(Modifier.heightIn(min = 38.dp).focusRequester(backFocus), onClick = onBack) {
                    Label("Back", 15, Color.White, FontWeight.SemiBold)
                }
                Box(Modifier.weight(1f)) {
                    Label("YouTube, Google & support", if (compact) 22 else 30, Color.White, FontWeight.Bold)
                }
            }
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                TvLegalAction(Modifier.weight(1f).heightIn(min = 42.dp),
                    onClick = { onLink(TV_YOUTUBE_TERMS) }) {
                    Label("YouTube Terms", bodySize, Color.White, FontWeight.SemiBold)
                }
                TvLegalAction(Modifier.weight(1.3f).heightIn(min = 42.dp),
                    onClick = { onLink(TV_GOOGLE_PRIVACY) }) {
                    Label("Google Privacy Policy", bodySize, Color.White, FontWeight.SemiBold)
                }
                TvLegalAction(Modifier.weight(0.9f).heightIn(min = 42.dp),
                    onClick = { onLink("mailto:$TV_LEGAL_CONTACT") }) {
                    Label("Email K-OKE", bodySize, Color.White, FontWeight.SemiBold)
                }
            }
            Label("Privacy, support and data deletion: $TV_LEGAL_CONTACT", bodySize, Muted)
            Label("Manage Phones can revoke access. TV queue and history may remain. An offline TV cannot confirm remote deletion. Removing K-OKE data does not delete YouTube data.",
                bodySize, Muted)
            error?.let { Label(it, bodySize, Destructive) }
        }
    }
}

@Composable
private fun TvLegalBrandMark(width: Dp, height: Dp) {
    Canvas(Modifier.size(width, height)) {
        val stroke = size.width * 0.12f
        val bars = listOf(0.3f, 0.66f, 0.84f, 0.66f, 0.3f)
        bars.forEachIndexed { index, fraction ->
            val x = stroke / 2 + (size.width - stroke) * index / (bars.size - 1)
            val radius = size.height * fraction / 2
            drawLine(Cyan, Offset(x, center.y - radius), Offset(x, center.y + radius),
                stroke, StrokeCap.Round)
        }
    }
}

private enum class TvLegalActionStyle { FILLED, PRIMARY, OUTLINED, LINK }

@Composable
private fun TvLegalAction(
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    style: TvLegalActionStyle = TvLegalActionStyle.FILLED,
    horizontalPadding: Dp = if (style == TvLegalActionStyle.LINK) 5.dp else 10.dp,
    onClick: () -> Unit,
    content: @Composable () -> Unit,
) {
    var focused by remember { mutableStateOf(false) }
    val shape = RoundedCornerShape(10.dp)
    val link = style == TvLegalActionStyle.LINK
    val background = when {
        !enabled -> Panel.copy(alpha = 0.66f)
        style == TvLegalActionStyle.PRIMARY -> Cyan
        focused -> Color(0xFF234A75)
        link || style == TvLegalActionStyle.OUTLINED -> Color.Transparent
        else -> Panel.copy(alpha = 0.88f)
    }
    val border = when {
        focused -> Color(0xFFAAEAFF)
        link || !enabled || style == TvLegalActionStyle.PRIMARY -> Color.Transparent
        style == TvLegalActionStyle.OUTLINED -> Muted.copy(alpha = 0.55f)
        else -> Cyan.copy(alpha = 0.3f)
    }
    Box(
        modifier.onFocusChanged { focused = it.isFocused }
            .clip(shape).background(background)
            .border(if (focused) 3.dp else 1.dp, border, shape)
            .clickable(enabled = enabled, role = Role.Button, onClick = onClick)
            .padding(horizontal = horizontalPadding, vertical = 5.dp),
        contentAlignment = if (link) Alignment.CenterStart else Alignment.Center,
    ) { content() }
}

@Composable
private fun TvLegalAgreement(
    agreed: Boolean, textSize: Int, checkboxSize: Dp, minHeight: Dp, onChange: (Boolean) -> Unit,
) {
    var focused by remember { mutableStateOf(false) }
    val shape = RoundedCornerShape(8.dp)
    Row(
        Modifier.fillMaxWidth().heightIn(min = minHeight)
            .onFocusChanged { focused = it.isFocused }
            .clip(shape).background(if (focused) Color(0xFF193552) else Color.Transparent)
            .border(if (focused) 2.dp else 0.dp, if (focused) Cyan else Color.Transparent, shape)
            .toggleable(value = agreed, role = Role.Checkbox, onValueChange = onChange)
            .padding(horizontal = 4.dp, vertical = 4.dp),
        horizontalArrangement = Arrangement.spacedBy(11.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        val boxShape = RoundedCornerShape(4.dp)
        Box(Modifier.size(checkboxSize).clip(boxShape)
            .background(if (agreed) Cyan else Navy).border(1.5.dp, Cyan, boxShape)) {
            if (agreed) Canvas(Modifier.fillMaxSize()) {
                val mark = Path().apply {
                    moveTo(size.width * 0.23f, size.height * 0.52f)
                    lineTo(size.width * 0.44f, size.height * 0.72f)
                    lineTo(size.width * 0.77f, size.height * 0.33f)
                }
                drawPath(mark, Navy, style = Stroke(width = 2.dp.toPx(), cap = StrokeCap.Round))
            }
        }
        Label("I agree to the Privacy Policy and Terms of Use.", textSize, Color.White)
    }
}

@Composable
private fun TvLegalIcon(document: TvLegalDocument, iconSize: Dp) {
    Canvas(Modifier.size(iconSize)) {
        val w = size.width
        val h = size.height
        val outline = Path().apply {
            if (document == TvLegalDocument.PRIVACY) {
                moveTo(w * 0.5f, h * 0.09f)
                lineTo(w * 0.87f, h * 0.24f)
                lineTo(w * 0.87f, h * 0.52f)
                quadraticTo(w * 0.85f, h * 0.77f, w * 0.5f, h * 0.94f)
                quadraticTo(w * 0.15f, h * 0.77f, w * 0.13f, h * 0.52f)
                lineTo(w * 0.13f, h * 0.24f)
            } else {
                moveTo(w * 0.21f, h * 0.09f)
                lineTo(w * 0.63f, h * 0.09f)
                lineTo(w * 0.82f, h * 0.28f)
                lineTo(w * 0.82f, h * 0.91f)
                lineTo(w * 0.21f, h * 0.91f)
                moveTo(w * 0.63f, h * 0.10f)
                lineTo(w * 0.63f, h * 0.29f)
                lineTo(w * 0.81f, h * 0.29f)
                moveTo(w * 0.35f, h * 0.49f)
                lineTo(w * 0.67f, h * 0.49f)
                moveTo(w * 0.35f, h * 0.67f)
                lineTo(w * 0.67f, h * 0.67f)
                moveTo(w * 0.21f, h * 0.91f)
                lineTo(w * 0.21f, h * 0.09f)
            }
            if (document == TvLegalDocument.PRIVACY) close()
        }
        drawPath(outline, Cyan, style = Stroke(width = 1.5.dp.toPx(), cap = StrokeCap.Round))
    }
}

@Composable
private fun TvLegalChevron() {
    Canvas(Modifier.size(8.dp, 13.dp)) {
        val inset = 1.5.dp.toPx()
        val tip = Offset(size.width - inset, size.height / 2)
        drawLine(Cyan, Offset(inset, inset), tip, inset, StrokeCap.Round)
        drawLine(Cyan, tip, Offset(inset, size.height - inset), inset, StrokeCap.Round)
    }
}

@Composable
private fun TvLegalReader(
    document: TvLegalDocument, text: String?, error: String?, onBack: () -> Unit,
    onLink: (String) -> Unit,
) {
    val backFocus = remember { FocusRequester() }
    val focus = LocalFocusManager.current
    val followLink by rememberUpdatedState(onLink)
    val blocks = remember(text) {
        text?.lineSequence()?.filter { it.isNotBlank() && !it.startsWith("# ") }?.map { paragraph ->
            val heading = paragraph.startsWith("## ")
            // The same version is shown in the fixed header.
            val source = if (heading) paragraph.substringAfter(' ')
                else paragraph.removePrefix("**Version $TV_LEGAL_VERSION.** ")
            TvLegalReaderBlock(tvLegalAnnotatedText(source) { followLink(it) }, heading)
        }?.filter { it.text.isNotEmpty() }?.toList().orEmpty()
    }
    val measurer = rememberTextMeasurer()
    val fallbackScroll = rememberScrollState()
    val scope = rememberCoroutineScope()
    val density = LocalDensity.current
    val gap = 15.dp
    val gapPx = with(density) { gap.roundToPx() }
    var viewport by remember { mutableStateOf(IntSize.Zero) }
    var requestedPage by remember(document) { mutableIntStateOf(0) }
    LaunchedEffect(document) { backFocus.requestFocus() }

    BoxWithConstraints(Modifier.fillMaxSize().background(
        Brush.horizontalGradient(listOf(Color(0xFF071626), Color(0xFF0D263C))),
    )) {
        val compact = maxHeight < 470.dp
        val sideMargin = maxWidth * 0.06f
        val verticalMargin = if (compact) 20.dp else 30.dp
        val bodySize = if (compact) 18 else 19
        val layout = remember(blocks, measurer, viewport, gapPx, bodySize) {
            if (viewport.width <= 0 || viewport.height <= 0) return@remember null
            val measures = blocks.map { TvLegalPageBlock(it.text.length, it.heading) }
            // Standard TV sizes use the requested type. Only reduce it if an
            // extreme font scale would make a heading and one body line impossible.
            for (size in bodySize downTo 12) {
                val styles = blocks.map { tvLegalReaderTextStyle(it.heading, size) }
                val pages = tvLegalPages(measures, viewport.height, gapPx) { index, start, end ->
                    val result = measurer.measure(
                        blocks[index].text.subSequence(start, end),
                        style = styles[index],
                        constraints = Constraints.fixedWidth(viewport.width),
                    )
                    List(result.lineCount) { line ->
                        TvLegalPageLine(
                            end = start + result.getLineEnd(line),
                            bottomPx = if (line == result.lineCount - 1) result.size.height
                                else ceil(result.getLineBottom(line)).toInt(),
                        )
                    }
                }
                if (pages != null) return@remember TvLegalReaderLayout(pages, styles)
            }
            null
        }
        val count = layout?.pages?.size?.coerceAtLeast(1) ?: 1
        val page = requestedPage.coerceIn(0, count - 1)
        val useFallback = layout == null && blocks.isNotEmpty() && viewport.height > 0

        Column(Modifier.fillMaxSize().padding(horizontal = sideMargin, vertical = verticalMargin)
            .onPreviewKeyEvent { event ->
                if (event.type != KeyEventType.KeyDown) return@onPreviewKeyEvent false
                when (event.key) {
                    Key.DirectionUp, Key.DirectionDown -> {
                        val step = if (event.key == Key.DirectionUp) -1 else 1
                        if (useFallback) {
                            scope.launch { fallbackScroll.scrollBy(step * viewport.height * 0.7f) }
                        } else {
                            val next = (page + step).coerceIn(0, count - 1)
                            if (page != next) {
                                backFocus.requestFocus()
                                requestedPage = next
                            }
                        }
                        true
                    }
                    Key.DirectionLeft -> backFocus.requestFocus()
                    Key.DirectionRight -> focus.moveFocus(FocusDirection.Next)
                    else -> false
                }
            }) {
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically) {
                TvLegalAction(Modifier.heightIn(min = if (compact) 38.dp else 44.dp)
                    .focusRequester(backFocus), horizontalPadding = 16.dp, onClick = onBack) {
                    Row(verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                        TvLegalReaderArrow(18.dp)
                        Label("Back", if (compact) 15 else 17, Color.White, FontWeight.SemiBold)
                    }
                }
                Row(verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    TvLegalBrandMark(28.dp, 24.dp)
                    Label("K-OKE", if (compact) 18 else 21, Color.White, FontWeight.Bold)
                }
            }
            Spacer(Modifier.height(if (compact) 16.dp else 24.dp))
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.Bottom,
                horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                Box(Modifier.weight(1f)) {
                    Label(document.title, if (compact) 31 else 38, Color.White, FontWeight.Bold)
                }
                Label("Version $TV_LEGAL_VERSION", if (compact) 13 else 15, Muted, FontWeight.Medium)
            }
            Spacer(Modifier.height(if (compact) 14.dp else 24.dp))
            error?.let {
                Label(it, 14, Destructive)
                Spacer(Modifier.height(6.dp))
            }
            Box(Modifier.weight(1f).fillMaxWidth().onSizeChanged { viewport = it }) {
                val parts = layout?.pages?.getOrNull(page)
                if (parts != null) {
                    Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(gap)) {
                        parts.forEach { part ->
                            BasicText(blocks[part.blockIndex].text.subSequence(part.start, part.end),
                                Modifier.fillMaxWidth(), style = layout.styles[part.blockIndex])
                        }
                    }
                } else if (blocks.isEmpty()) {
                    Label("Policy text is unavailable.", 18, Destructive)
                } else if (useFallback) {
                    // A very short window can still expose the full text if it
                    // cannot physically fit even one measured reading unit.
                    Column(Modifier.fillMaxWidth().verticalScroll(fallbackScroll),
                        verticalArrangement = Arrangement.spacedBy(gap)) {
                        blocks.forEach { block ->
                            BasicText(block.text, Modifier.fillMaxWidth(),
                                style = tvLegalReaderTextStyle(block.heading, bodySize))
                        }
                    }
                }
            }
            Box(Modifier.fillMaxWidth().padding(top = 6.dp).height(1.dp)
                .background(Muted.copy(alpha = 0.25f)))
            Row(Modifier.fillMaxWidth().padding(top = if (compact) 8.dp else 13.dp),
                verticalAlignment = Alignment.CenterVertically) {
                Row(horizontalArrangement = Arrangement.spacedBy(5.dp),
                    verticalAlignment = Alignment.CenterVertically) {
                    val keyShape = RoundedCornerShape(6.dp)
                    listOf(90f, -90f).forEach { rotation ->
                        Box(Modifier.size(if (compact) 22.dp else 26.dp)
                            .background(Panel, keyShape).border(1.dp, Muted.copy(alpha = 0.35f), keyShape),
                            contentAlignment = Alignment.Center) {
                            TvLegalReaderArrow(15.dp, rotation)
                        }
                    }
                }
                Spacer(Modifier.width(9.dp))
                Label(if (useFallback) "Scroll" else "Change page", if (compact) 13 else 15, Muted, FontWeight.Medium)
                Spacer(Modifier.weight(1f))
                TvLegalPageProgress(page, count, Modifier.width(if (compact) 62.dp else 100.dp))
                Spacer(Modifier.width(12.dp))
                Label("Page ${page + 1} of $count", if (compact) 13 else 15, Muted, FontWeight.Medium)
            }
        }
    }
}

private data class TvLegalReaderBlock(val text: AnnotatedString, val heading: Boolean)
private data class TvLegalReaderLayout(val pages: List<List<TvLegalPagePart>>, val styles: List<TextStyle>)

private fun tvLegalReaderTextStyle(heading: Boolean, bodySize: Int) = TvTypography.style(
    size = if (heading) bodySize + 2 else bodySize,
    color = if (heading) Cyan else Color(0xFFE3EDF8),
    weight = if (heading) FontWeight.SemiBold else FontWeight.Normal,
    lineHeight = (bodySize + 8).sp,
).copy(lineBreak = LineBreak.Simple)

@Composable
private fun TvLegalReaderArrow(iconSize: Dp, rotation: Float = 0f) {
    Canvas(Modifier.size(iconSize).rotate(rotation)) {
        val stroke = 1.5.dp.toPx()
        val tip = Offset(stroke, center.y)
        val elbow = size.width * 0.48f
        drawLine(Cyan, tip, Offset(size.width - stroke, center.y), stroke, StrokeCap.Round)
        drawLine(Cyan, tip, Offset(elbow, size.height * 0.16f), stroke, StrokeCap.Round)
        drawLine(Cyan, tip, Offset(elbow, size.height * 0.84f), stroke, StrokeCap.Round)
    }
}

@Composable
private fun TvLegalPageProgress(page: Int, count: Int, modifier: Modifier) {
    Canvas(modifier.height(4.dp)) {
        val gap = (size.width / count * 0.28f).coerceAtMost(5.dp.toPx())
        val width = (size.width - gap * (count - 1)) / count
        repeat(count) { index ->
            val color = when {
                index == page -> Cyan
                index < page -> Cyan.copy(alpha = 0.56f)
                else -> Muted.copy(alpha = 0.24f)
            }
            drawRoundRect(color, topLeft = Offset(index * (width + gap), 0f),
                size = Size(width, size.height), cornerRadius = CornerRadius(size.height / 2))
        }
    }
}

private val tvLegalInlineMarkup = Regex("""\[([^]]+)]\(([^)]+)\)|\*\*""")

private fun tvLegalAnnotatedText(source: String, onLink: (String) -> Unit) = buildAnnotatedString {
    var cursor = 0
    var bold = false
    tvLegalInlineMarkup.findAll(source).forEach { match ->
        append(source.substring(cursor, match.range.first))
        val label = match.groups[1]?.value
        if (label != null) {
            val uri = match.groupValues[2]
            withLink(LinkAnnotation.Clickable(uri,
                styles = TextLinkStyles(
                    style = SpanStyle(color = Cyan, textDecoration = TextDecoration.Underline),
                    focusedStyle = SpanStyle(color = Navy, background = Cyan),
                ),
                linkInteractionListener = { onLink(uri) })) { append(label) }
        } else {
            if (bold) pop() else pushStyle(SpanStyle(fontWeight = FontWeight.SemiBold))
            bold = !bold
        }
        cursor = match.range.last + 1
    }
    append(source.substring(cursor))
}
