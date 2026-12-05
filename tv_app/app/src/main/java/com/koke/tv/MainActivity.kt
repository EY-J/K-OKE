package com.koke.tv

import android.graphics.Bitmap
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.activity.compose.setContent
import androidx.compose.foundation.BorderStroke
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideOutHorizontally
import androidx.compose.animation.core.CubicBezierEasing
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
import androidx.compose.foundation.text.BasicTextField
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
import androidx.compose.ui.platform.LocalDensity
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
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.foundation.text.KeyboardOptions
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
private enum class OwnerAction { ENROLL, OPEN, REVOKE, END }

private fun availableOwnerAction(enrollment: String, sessionOpen: Boolean): OwnerAction? = when {
    enrollment == "not_enrolled" -> OwnerAction.ENROLL
    enrollment != "enrolled" -> null
    !sessionOpen -> OwnerAction.OPEN
    else -> null
}

private fun OwnerAction.label(): String = when (this) {
    OwnerAction.ENROLL -> "Set up owner PIN"
    OwnerAction.OPEN -> "Open shared session"
    OwnerAction.REVOKE -> "Revoke phone access"
    OwnerAction.END -> "End shared session"
}

@Composable
private fun OwnerPinPrompt(action: OwnerAction, busy: Boolean, message: String,
    onDismiss: () -> Unit, onSubmit: (String, String?) -> Unit) {
    var pin by remember(action) { mutableStateOf("") }
    var confirmation by remember(action) { mutableStateOf("") }
    var inputMessage by remember(action) { mutableStateOf("") }
    val pinFocus = remember { FocusRequester() }
    val cancelFocus = remember { FocusRequester() }
    val submitFocus = remember { FocusRequester() }
    Dialog(onDismissRequest = { if (!busy) onDismiss() }) {
        LaunchedEffect(action) { pinFocus.requestFocus() }
        BoxWithConstraints {
        Column(Modifier.width(minOf(390.dp, maxWidth))
            .heightIn(max = (maxHeight - 24.dp).coerceAtLeast(1.dp))
            .clip(RoundedCornerShape(16.dp))
            .background(Color(0xFF142A49))
            .border(1.dp, Color(0xFF345273), RoundedCornerShape(16.dp))
            .verticalScroll(rememberScrollState())
            .padding(20.dp)) {
            Label(action.label().uppercase(Locale.US), 20, Color.White, FontWeight.Bold)
            Spacer(Modifier.height(7.dp))
            Label(if (action == OwnerAction.ENROLL) "Create a private 8–12 digit owner PIN on this TV."
                else "Enter your private TV owner PIN to continue.", 13, Muted)
            Spacer(Modifier.height(14.dp))
            OwnerPinField("OWNER PIN", pin, pinFocus) {
                pin = it; inputMessage = ""
            }
            if (action == OwnerAction.ENROLL) {
                Spacer(Modifier.height(10.dp))
                OwnerPinField("CONFIRM OWNER PIN", confirmation, remember { FocusRequester() }) {
                    confirmation = it; inputMessage = ""
                }
            }
            val visibleMessage = if (inputMessage.isNotEmpty()) inputMessage else message
            if (visibleMessage.isNotEmpty()) {
                Spacer(Modifier.height(9.dp))
                Label(visibleMessage, 12, Destructive)
            }
            Spacer(Modifier.height(16.dp))
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                TvJoinAction("CANCEL", false, Modifier.weight(1f).height(42.dp),
                    cancelFocus, {}) { if (!busy) onDismiss() }
                TvJoinAction(if (busy) "CHECKING..." else "CONTINUE", true,
                    Modifier.weight(1f).height(42.dp), submitFocus, {}) {
                    if (!busy) {
                        when {
                            pin.length !in 8..12 -> inputMessage = "Enter an 8–12 digit owner PIN."
                            action == OwnerAction.ENROLL && confirmation != pin ->
                                inputMessage = "The owner PINs do not match."
                            else -> {
                                val entered = pin
                                val confirmed = if (action == OwnerAction.ENROLL) confirmation else null
                                pin = ""
                                confirmation = ""
                                onSubmit(entered, confirmed)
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
private fun OwnerPinField(label: String, value: String, focusRequester: FocusRequester,
    onChange: (String) -> Unit) {
    Label(label, 11, Muted, FontWeight.Bold)
    Spacer(Modifier.height(4.dp))
    BasicTextField(value = value, onValueChange = { candidate ->
        if (candidate.length <= 12 && candidate.all(Char::isDigit)) onChange(candidate)
    }, modifier = Modifier.fillMaxWidth().height(45.dp)
        .focusRequester(focusRequester)
        .clip(RoundedCornerShape(9.dp)).background(Panel)
        .border(1.dp, Color(0xFF405A79), RoundedCornerShape(9.dp))
        .padding(horizontal = 12.dp, vertical = 9.dp),
        singleLine = true, visualTransformation = PasswordVisualTransformation(),
        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.NumberPassword),
        textStyle = TextStyle(color = Color.White, fontSize = 18.sp))
}
private fun formatSeconds(milliseconds: Long): String =
    String.format(Locale.US, "%.1f s", milliseconds / 1000.0)

class MainActivity : ComponentActivity() {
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
    private val ownerWorker = Executors.newSingleThreadExecutor { job ->
        Thread(job, "koke-tv-owner").apply { isDaemon = true }
    }
    var ownerEnrollmentState by mutableStateOf("unavailable")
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
                ownerEnrollmentState = server.ownerEnrollmentState()
                v2ActivationState = server.v2ActivationState()
                v2MemberIds = server.v2Members().filter { !it.revoked && it.expiresAtMs > System.currentTimeMillis() }
                    .map { it.participantId }
            }
            handler.postDelayed(this, 1000)
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        youtubePlayer = YouTubeWebPlayer(this, ::onYouTubeEvent)
        startPairingServer()
        setContent { TvHome(this) }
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
        super.onStop()
    }

    private fun startPairingServer() {
        if (::server.isInitialized) runCatching { server.shutdownV2() }
        lateinit var created: PairingServer
        created = PairingServer(
            context = this,
            v2PlaybackDriver = TvYouTubePlaybackDriver(
                postToPlayerThread = { task -> handler.post { if (!isDestroyed) task() }; Unit },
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
        ownerEnrollmentState = server.ownerEnrollmentState()
        v2ActivationState = server.v2ActivationState()
        v2QrOffer = server.v2Invitation()
        v2Code = server.v2ManualCode()
        v2SessionOpen = server.v2SessionOpen()
        server.startV2Only()
        server.prepareRestoredV2()
        v2StageSnapshot = server.v2PlaybackSnapshot()
    }

    fun rotateV2Invitation() {
        server.rotateV2Invitation()
        v2QrOffer = server.v2Invitation()
        v2Code = server.v2ManualCode()
    }

    fun revokeV2Member(id: String, pin: String, done: (Boolean) -> Unit) {
        val chars = pin.toCharArray()
        val localServer = server
        ownerWorker.execute {
            val revoked = try { localServer.revokeV2Participant(id, chars) }
                finally { chars.fill('\u0000') }
            handler.post {
                if (!isDestroyed) {
                    v2Participants = localServer.v2ParticipantCount()
                    v2ConnectedIds = localServer.v2ConnectedParticipantIds()
                    v2MemberIds = localServer.v2Members()
                        .filter { !it.revoked && it.expiresAtMs > System.currentTimeMillis() }
                        .map { it.participantId }
                    done(revoked)
                }
            }
        }
    }

    fun enrollOwner(pin: String, confirmation: String, done: (Boolean) -> Unit) {
        val first = pin.toCharArray()
        val second = confirmation.toCharArray()
        val localServer = server
        ownerWorker.execute {
            val result = try { localServer.enrollOwnerOnTv(first, second) }
                finally { first.fill('\u0000'); second.fill('\u0000') }
            handler.post {
                if (!isDestroyed) {
                    ownerEnrollmentState = localServer.ownerEnrollmentState()
                    done(result)
                }
            }
        }
    }

    fun manageSharedSession(pin: String, open: Boolean, done: (Boolean) -> Unit) {
        val chars = pin.toCharArray()
        val localServer = server
        ownerWorker.execute {
            val result = try {
                runCatching {
                    if (open) localServer.openSharedSessionOnTv(chars)
                    else localServer.endSharedSessionOnTv(chars)
                }.getOrDefault(false)
            } finally { chars.fill('\u0000') }
            handler.post {
                if (!isDestroyed) {
                    v2SessionOpen = localServer.v2SessionOpen()
                    v2QrOffer = localServer.v2Invitation()
                    v2Code = localServer.v2ManualCode()
                    v2Participants = localServer.v2ParticipantCount()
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
            }
        }
        if (::server.isInitialized && server.isV2PlaybackAuthority()) {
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
        ownerWorker.shutdownNow()
        handler.removeCallbacks(statusTick)
        cancelYouTubeLoadTimeout()
        cancelAutomaticRetry()
        serverRetry.dispose()
        if (::server.isInitialized) runCatching { server.shutdownV2() }
        youtubePlayer.destroy()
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
    var ownerAction by remember { mutableStateOf<OwnerAction?>(null) }
    var phonesPanel by remember { mutableStateOf(false) }
    var queuePanel by remember { mutableStateOf(false) }
    var pendingRevokeId by remember { mutableStateOf<String?>(null) }
    var pendingEndConfirmation by remember { mutableStateOf(false) }
    var ownerBusy by remember { mutableStateOf(false) }
    var ownerMessage by remember { mutableStateOf("") }
    val phonesFocus = remember { FocusRequester() }
    val focusers = remember { List(14) { FocusRequester() } }
    var focusedIndex by remember { mutableIntStateOf(0) }
    val availableAction = availableOwnerAction(activity.ownerEnrollmentState,
        activity.v2SessionOpen)
    val openOwnerAction: () -> Unit = {
        ownerAction = availableAction
        ownerMessage = ""
    }
    BackHandler(enabled = ownerAction != null || phonesPanel || queuePanel || notice != null) {
        if (ownerAction != null) {
            if (!ownerBusy) {
                if (ownerAction == OwnerAction.END || ownerAction == OwnerAction.REVOKE) phonesPanel = true
                ownerAction = null
                ownerMessage = ""
            }
        } else if (queuePanel) queuePanel = false
        else if (phonesPanel) {
            when {
                pendingRevokeId != null -> pendingRevokeId = null
                pendingEndConfirmation -> pendingEndConfirmation = false
                else -> phonesPanel = false
            }
        } else notice = null
    }
    LaunchedEffect(activity.youtubeVideoId) {
        if (activity.youtubeVideoId == null) focusers[10].requestFocus()
        else activity.focusYouTube()
    }
    Box(Modifier.fillMaxSize().onPreviewKeyEvent {
        if (it.type == KeyEventType.KeyDown && it.key == Key.Menu &&
            ownerAction == null && !phonesPanel && !queuePanel) {
            queuePanel = true
            true
        } else if (activity.youtubeVideoId == null && ownerAction == null && !phonesPanel && !queuePanel &&
            it.type == KeyEventType.KeyDown && it.key == Key.Tab) {
            val order = listOfNotNull(10, 12, 13, if (availableAction != null) 11 else null)
            val next = order[(order.indexOf(focusedIndex) + 1).mod(order.size)]
            focusers[next].requestFocus()
            true
        } else false
    }.background(Navy)) {
        if (activity.youtubeVideoId == null) {
            JoinSharedSessionContent(activity, focusers, { focusedIndex = it },
                ownerAction = availableAction,
                onOwnerAction = openOwnerAction,
                onConnectedPhones = { pendingRevokeId = null; phonesPanel = true },
                onQueueInfo = { queuePanel = true })
        } else {
            TvStageMode(activity)
        }
        notice?.let {
            Box(Modifier.align(Alignment.BottomCenter).padding(bottom = 18.dp)
                .clip(RoundedCornerShape(12.dp)).background(Color(0xFF284469))
                .padding(horizontal = 22.dp, vertical = 12.dp)) {
                Label("$it  •  Press Back to dismiss", 14, Color.White)
            }
        }
        ownerAction?.let { action ->
            OwnerPinPrompt(action, ownerBusy, ownerMessage,
                onDismiss = { if (!ownerBusy) {
                    if (action == OwnerAction.END || action == OwnerAction.REVOKE) phonesPanel = true
                    ownerAction = null
                    ownerMessage = ""
                } },
                onSubmit = { pin, confirmation ->
                    if (!ownerBusy) {
                        ownerBusy = true
                        ownerMessage = ""
                        when (action) {
                            OwnerAction.ENROLL -> activity.enrollOwner(pin, confirmation ?: "") { success ->
                                ownerBusy = false
                                if (success) { notice = "TV owner enrolled"; ownerAction = null }
                                else ownerMessage = "Enrollment denied. Check the PIN confirmation or owner storage."
                            }
                            OwnerAction.OPEN -> activity.manageSharedSession(pin, true) { success ->
                                ownerBusy = false
                                if (success) { notice = "Shared session opened"; ownerAction = null }
                                else ownerMessage = "Session opening denied. Check the owner PIN."
                            }
                            OwnerAction.REVOKE -> {
                                val id = pendingRevokeId
                                if (id == null) {
                                    ownerBusy = false
                                    ownerAction = null
                                } else activity.revokeV2Member(id, pin) { success ->
                                    ownerBusy = false
                                    if (success) {
                                        notice = "Phone access revoked"
                                        ownerAction = null
                                        pendingRevokeId = null
                                        phonesPanel = true
                                    } else ownerMessage = "Revocation denied. Check the owner PIN."
                                }
                            }
                            OwnerAction.END -> activity.manageSharedSession(pin, false) { success ->
                                ownerBusy = false
                                if (success) {
                                    notice = "Shared session ended"
                                    ownerAction = null
                                    phonesPanel = false
                                    pendingEndConfirmation = false
                                } else ownerMessage = "Session ending denied. Check the owner PIN."
                            }
                        }
                    }
                })
        }
        if (queuePanel) {
            TvQueueWaitingDialog(activity, onDismiss = { queuePanel = false })
        }
        if (phonesPanel) {
            val phones = tvManagePhonesPresentation(activity.v2MemberIds, activity.v2ConnectedIds)
            val confirming = phones.devices.firstOrNull { it.id == pendingRevokeId }
            Dialog(onDismissRequest = {
                when {
                    pendingRevokeId != null -> pendingRevokeId = null
                    pendingEndConfirmation -> pendingEndConfirmation = false
                    else -> phonesPanel = false
                }
            }) {
                val closeFocus = remember { FocusRequester() }
                val confirmFocus = remember { FocusRequester() }
                LaunchedEffect(pendingRevokeId, pendingEndConfirmation, activity.v2MemberIds) { phonesFocus.requestFocus() }
                BoxWithConstraints {
                Column(Modifier.width(minOf(500.dp, maxWidth))
                    .heightIn(max = minOf(410.dp, (maxHeight - 24.dp).coerceAtLeast(1.dp)))
                    .clip(RoundedCornerShape(16.dp)).background(Color(0xFF142A49))
                    .border(1.dp, Color(0xFF345273), RoundedCornerShape(16.dp))
                    .padding(20.dp)) {
                    Label("MANAGE PHONES", 20, Color.White, FontWeight.Bold)
                    Spacer(Modifier.height(10.dp))
                    Box(Modifier.fillMaxWidth().height(1.dp).background(Color(0xFF30455E)))
                    Spacer(Modifier.height(12.dp))
                    Label("CONNECTED DEVICES", 12, Cyan, FontWeight.Bold)
                    Spacer(Modifier.height(8.dp))
                    if (pendingEndConfirmation) {
                        Column(Modifier.fillMaxWidth().weight(1f, fill = false)) {
                            Label("End the shared session?", 16, Color.White, FontWeight.Bold)
                            Spacer(Modifier.height(6.dp))
                            Label("Connected phones will leave this session. Owner PIN is required.", 12, Muted)
                            Spacer(Modifier.height(14.dp))
                            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                TvJoinAction("CANCEL", false, Modifier.weight(1f).height(40.dp),
                                    phonesFocus, {}) { pendingEndConfirmation = false }
                                TvJoinAction("CONTINUE", false, Modifier.weight(1f).height(40.dp),
                                    confirmFocus, {}, destructive = true) {
                                    pendingEndConfirmation = false
                                    phonesPanel = false
                                    ownerMessage = ""
                                    ownerAction = OwnerAction.END
                                }
                            }
                        }
                    } else if (confirming != null) {
                        Column(Modifier.fillMaxWidth().weight(1f, fill = false)) {
                            Label("Revoke access for ${confirming.name}?", 16, Color.White, FontWeight.Bold)
                            Spacer(Modifier.height(6.dp))
                            Label("This phone will need to join the TV again.", 12, Muted)
                            Spacer(Modifier.height(14.dp))
                            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                TvJoinAction("CANCEL", false, Modifier.weight(1f).height(40.dp),
                                    phonesFocus, {}) { pendingRevokeId = null }
                                TvJoinAction("REVOKE ACCESS", false, Modifier.weight(1f).height(40.dp),
                                    confirmFocus, {}) {
                                    if (pendingRevokeId == confirming.id) {
                                        phonesPanel = false
                                        ownerMessage = ""
                                        ownerAction = OwnerAction.REVOKE
                                    }
                                }
                            }
                        }
                    } else {
                        Column(Modifier.fillMaxWidth().weight(1f, fill = false)
                            .verticalScroll(rememberScrollState()),
                            verticalArrangement = Arrangement.spacedBy(2.dp)) {
                            if (phones.devices.isEmpty()) {
                                Label("No phones have joined this session yet.", 13, Muted)
                            }
                            phones.devices.forEachIndexed { index, phone ->
                                val rowFocus = if (index == 0) phonesFocus else remember(phone.id) { FocusRequester() }
                                Row(Modifier.fillMaxWidth().height(47.dp)
                                    .padding(horizontal = 4.dp),
                                    verticalAlignment = Alignment.CenterVertically) {
                                    Column(Modifier.weight(1f)) {
                                        Label(phone.name, 15, Color.White, FontWeight.Bold)
                                        if (!phone.connected) Label("Offline", 11, Muted)
                                    }
                                    TvJoinAction("Revoke", false, Modifier.width(84.dp).height(34.dp),
                                        rowFocus, {}) { pendingRevokeId = phone.id }
                                }
                                if (index < phones.devices.lastIndex) {
                                    Box(Modifier.fillMaxWidth().height(1.dp)
                                        .background(Color(0xFF30455E)))
                                }
                            }
                        }
                    }
                    Spacer(Modifier.height(12.dp))
                    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp),
                        verticalAlignment = Alignment.CenterVertically) {
                        if (activity.v2SessionOpen && !pendingEndConfirmation && confirming == null) {
                            TvJoinAction("END SHARED SESSION", false, Modifier.weight(1f).height(40.dp),
                                if (phones.devices.isEmpty()) phonesFocus else confirmFocus, {},
                                destructive = true) { pendingEndConfirmation = true }
                        }
                        TvJoinAction("CLOSE", false, Modifier.weight(1f).height(40.dp),
                            if (phones.devices.isEmpty() && !activity.v2SessionOpen) phonesFocus else closeFocus, {}) {
                            phonesPanel = false
                            pendingRevokeId = null
                            pendingEndConfirmation = false
                        }
                    }
                }
                }
            }
        }
    }
}

@Composable
private fun TvQueueWaitingDialog(activity: MainActivity, onDismiss: () -> Unit) {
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
                                row.artist?.let { Label(it, 11, Muted) }
                                row.singer?.let { Label("Singing: $it", 11, Muted) }
                            }
                            Spacer(Modifier.width(8.dp))
                            BasicText(row.waitLabel, modifier = Modifier.width(126.dp), maxLines = 2,
                                style = TextStyle(color = Cyan, fontSize = 11.sp))
                        }
                    }
                }
                Spacer(Modifier.height(12.dp))
                TvJoinAction("CLOSE", false, Modifier.fillMaxWidth().height(40.dp),
                    closeFocus, {}, onClick = onDismiss)
            }
        }
    }
}

@Composable
private fun TvStageMode(activity: MainActivity) {
    val upcoming = activity.v2UpcomingSongs
    val playback = activity.v2StageSnapshot
    val singerLabel = stageSingerLabel(playback)
    val recoveryAvailable = stageRecoveryAvailable(playback)
    val retryFocus = remember { FocusRequester() }
    LaunchedEffect(recoveryAvailable, activity.automaticRetryPending) {
        if (recoveryAvailable && !activity.automaticRetryPending) retryFocus.requestFocus()
    }
    val queueRows = stageQueueRows(upcoming)
    val queueChange = stageQueueChangeKey(activity.currentPlaybackId, upcoming)
    var showQueue by remember { mutableStateOf(false) }
    LaunchedEffect(queueChange) {
        showQueue = queueRows.isNotEmpty()
        if (showQueue) {
            delay(6_000)
            showQueue = false
        }
    }
    val slidePastEdge = with(LocalDensity.current) { 24.dp.roundToPx() }
    val enterEasing = CubicBezierEasing(.165f, .84f, .44f, 1f)
    val exitEasing = CubicBezierEasing(.55f, .055f, .675f, .19f)
    BoxWithConstraints(Modifier.fillMaxSize().background(Navy), contentAlignment = Alignment.Center) {
        val frame = fittedStageFrame(maxWidth.value, maxHeight.value)
        Box(Modifier.width(frame.width.dp).height(frame.height.dp)) {
            AndroidView(factory = { activity.youtubeView() }, modifier = Modifier.fillMaxSize())
            if (singerLabel != null) {
                Box(Modifier.align(Alignment.TopStart).padding(start = 18.dp, top = 18.dp)
                    .clip(RoundedCornerShape(9.dp)).background(Panel.copy(alpha = .76f))
                    .padding(horizontal = 12.dp, vertical = 8.dp)) {
                    Label(singerLabel, 12, Cyan, FontWeight.SemiBold)
                }
            }
            if (recoveryAvailable) {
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
            if (queueRows.isNotEmpty()) {
                AnimatedVisibility(
                    visible = showQueue,
                    modifier = Modifier.align(Alignment.TopEnd).padding(top = 18.dp, end = 18.dp),
                    enter = slideInHorizontally(
                        animationSpec = tween(700, easing = enterEasing),
                        initialOffsetX = { it + slidePastEdge }),
                    exit = slideOutHorizontally(
                        animationSpec = tween(550, easing = exitEasing),
                        targetOffsetX = { it + slidePastEdge }),
                ) {
                Column(Modifier
                    .width(minOf(290f, frame.width * .42f).dp)
                    .clip(RoundedCornerShape(14.dp))
                    .background(Panel.copy(alpha = .50f))
                    .border(1.dp, Cyan.copy(alpha = .18f), RoundedCornerShape(14.dp))
                    .padding(horizontal = 16.dp, vertical = 14.dp)) {
                    Label("UP NEXT", 12, Cyan, FontWeight.Bold)
                    Spacer(Modifier.height(12.dp))
                    queueRows.forEachIndexed { index, song ->
                        if (index > 0) Spacer(Modifier.height(14.dp))
                        Row(verticalAlignment = Alignment.Top) {
                            Box(Modifier.width(38.dp)) {
                                Label(if (index == 0) "NEXT" else "%02d".format(index + 1),
                                    10, if (index == 0) Cyan.copy(alpha = .80f) else Muted, FontWeight.Bold)
                            }
                            Spacer(Modifier.width(8.dp))
                            Column(Modifier.weight(1f)) {
                                BasicText(song.title, maxLines = 3, overflow = TextOverflow.Ellipsis,
                                    style = TextStyle(color = Color.White, fontSize = 12.sp,
                                        lineHeight = 17.sp, fontWeight = FontWeight.SemiBold))
                                if (song.artist != null) {
                                    Spacer(Modifier.height(4.dp))
                                    BasicText(song.artist, maxLines = 1,
                                        overflow = TextOverflow.Ellipsis,
                                        style = TextStyle(color = Muted, fontSize = 10.sp))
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
private fun JoinSharedSessionContent(
    activity: MainActivity, focusers: List<FocusRequester>, onFocused: (Int) -> Unit,
    ownerAction: OwnerAction?, onOwnerAction: () -> Unit, onConnectedPhones: () -> Unit,
    onQueueInfo: () -> Unit,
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
                            activity.rotateV2Invitation()
                        }
                        TvJoinAction("MANAGE PHONES", false, Modifier.weight(1f).height(46.dp),
                            focusers[12], { onFocused(12) }, textSize = layout.actionTextSp) {
                            onConnectedPhones()
                        }
                    }
                    if (ownerAction != null) {
                        TvJoinAction(ownerAction.label().uppercase(Locale.US), false,
                            Modifier.fillMaxWidth().height(42.dp),
                            focusers[11], { onFocused(11) }) { onOwnerAction() }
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
