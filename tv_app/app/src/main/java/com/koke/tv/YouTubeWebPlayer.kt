package com.koke.tv

import android.annotation.SuppressLint
import android.content.Context
import android.content.Intent
import android.media.AudioManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.util.Log
import android.view.View
import android.webkit.ConsoleMessage
import android.webkit.JavascriptInterface
import android.webkit.WebResourceError
import android.webkit.WebResourceRequest
import android.webkit.WebResourceResponse
import android.webkit.WebView
import android.webkit.WebViewClient
import android.webkit.WebChromeClient
import android.webkit.WebSettings
import org.json.JSONObject
import java.security.SecureRandom
import java.util.Base64

data class YouTubeEvent(val type: String, val value: String)

class YouTubeWebPlayer(private val context: Context, private val onEvent: (YouTubeEvent) -> Unit) {
    private val logTag = "KokeYouTubeWebView"
    private val handler = Handler(Looper.getMainLooper())
    private val nonce = ByteArray(16).also(SecureRandom()::nextBytes).let {
        Base64.getUrlEncoder().withoutPadding().encodeToString(it)
    }
    private val origin = "https://${context.packageName}"
    private var webView: WebView? = null
    private var ready = false
    private var pendingVideoId: String? = null
    private var pendingAutoPlay = true
    private var pendingResumeMs = 0L
    private var videoCommandPending = false
    private var playWhenAttached = false
    val isReady: Boolean get() = ready

    private fun dispatchWhenAttached() {
        val view = webView ?: return
        if (!ready || !view.isAttachedToWindow) return
        if (videoCommandPending) {
            val id = pendingVideoId ?: return
            videoCommandPending = false
            val method = if (pendingAutoPlay) "kokeLoadVideo" else "kokeCueVideo"
            view.evaluateJavascript("window.$method(${JSONObject.quote(id)});", null)
            if (playWhenAttached) {
                val needsPlay = !pendingAutoPlay
                playWhenAttached = false
                if (needsPlay) view.evaluateJavascript("window.kokePlay();", null)
            }
        } else if (playWhenAttached) {
            playWhenAttached = false
            view.evaluateJavascript("window.kokePlay();", null)
        }
    }

    private inner class Events {
        @JavascriptInterface
        fun emit(suppliedNonce: String, type: String, value: String) {
            if (suppliedNonce != nonce || type !in setOf("ready", "state", "error", "autoplay_blocked", "time", "viewport", "audio")) return
            if (value.length > 80) return
            handler.post {
                if (webView == null) return@post
                if (type == "ready") {
                    ready = true
                    if (pendingVideoId != null) videoCommandPending = true
                    dispatchWhenAttached()
                }
                if (type == "state" && pendingResumeMs > 0L) {
                    val parts = value.split(',')
                    if (parts.size == 2 && parts[0] == "1" && parts[1] == pendingVideoId) {
                        seek(pendingResumeMs)
                        pendingResumeMs = 0L
                    }
                }
                if (type == "audio") {
                    val parts = value.split(',')
                    val iframeVolume = parts.getOrNull(0)?.toIntOrNull()
                    val iframeState = parts.getOrNull(2)?.toIntOrNull()
                    if (parts.size == 4 && iframeVolume != null && iframeVolume in 0..100 &&
                        parts[1] in setOf("true", "false") && iframeState != null && iframeState in -1..5 &&
                        parts[3] in setOf("visible", "hidden")) {
                        val audio = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
                        Log.i(logTag, "audio iframeVolume=${parts[0]} iframeMuted=${parts[1]} " +
                            "iframeState=${parts[2]} visibility=${parts[3]} " +
                            "musicStream=${audio.getStreamVolume(AudioManager.STREAM_MUSIC)}/" +
                            "${audio.getStreamMaxVolume(AudioManager.STREAM_MUSIC)} " +
                            "streamMuted=${audio.isStreamMute(AudioManager.STREAM_MUSIC)} " +
                            "musicActive=${audio.isMusicActive} " +
                            "gestureRequired=${webView?.settings?.mediaPlaybackRequiresUserGesture}")
                    }
                }
                if (type != "audio") onEvent(YouTubeEvent(type, value))
            }
        }
    }

    @SuppressLint("SetJavaScriptEnabled")
    fun view(): WebView {
        webView?.let { return it }
        val html = context.assets.open("youtube_player.html").bufferedReader().use { it.readText() }
            .replace("__BRIDGE_NONCE__", JSONObject.quote(nonce))
            .replace("__PLAYER_ORIGIN__", JSONObject.quote(origin))
        return WebView(context).also { view ->
            webView = view
            val webViewVersion = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                WebView.getCurrentWebViewPackage()?.versionName ?: "unknown"
            } else "unknown"
            Log.i(logTag, "WebView version=$webViewVersion baseOrigin=$origin")
            view.settings.javaScriptEnabled = true
            view.settings.domStorageEnabled = true
            view.settings.mediaPlaybackRequiresUserGesture = false
            view.settings.allowFileAccess = false
            view.settings.allowContentAccess = false
            view.settings.allowFileAccessFromFileURLs = false
            view.settings.allowUniversalAccessFromFileURLs = false
            view.settings.mixedContentMode = WebSettings.MIXED_CONTENT_NEVER_ALLOW
            view.isFocusable = true
            view.isFocusableInTouchMode = true
            view.addOnAttachStateChangeListener(object : View.OnAttachStateChangeListener {
                override fun onViewAttachedToWindow(attached: View) {
                    attached.post {
                        dispatchWhenAttached()
                        Log.i(logTag, "attached hardwareAccelerated=${attached.isHardwareAccelerated} " +
                            "layerType=${attached.layerType} size=${attached.width}x${attached.height}")
                    }
                }
                override fun onViewDetachedFromWindow(detached: View) = Unit
            })
            view.webChromeClient = object : WebChromeClient() {
                override fun onConsoleMessage(message: ConsoleMessage): Boolean {
                    val fromLocalPage = message.sourceId().startsWith(origin)
                    if (fromLocalPage || message.messageLevel() == ConsoleMessage.MessageLevel.ERROR ||
                        message.messageLevel() == ConsoleMessage.MessageLevel.WARNING) {
                        val safeMessage = message.message()
                            .replace(Regex("https?://\\S+"), "[URL]").take(240)
                        Log.i(logTag, "console ${message.messageLevel()} " +
                            "source=${if (fromLocalPage) "local" else "iframe"} line=${message.lineNumber()} $safeMessage")
                    }
                    return true
                }
            }
            view.webViewClient = object : WebViewClient() {
                override fun onPageFinished(view: WebView, url: String) {
                    Log.i(logTag, "page finished host=${android.net.Uri.parse(url).host ?: "local"}")
                }

                override fun onReceivedError(view: WebView, request: WebResourceRequest, error: WebResourceError) {
                    Log.w(logTag, "resource error host=${request.url.host} mainFrame=${request.isForMainFrame} " +
                        "code=${error.errorCode}")
                }

                override fun onReceivedHttpError(view: WebView, request: WebResourceRequest, response: WebResourceResponse) {
                    Log.w(logTag, "HTTP error host=${request.url.host} mainFrame=${request.isForMainFrame} " +
                        "status=${response.statusCode}")
                }

                override fun shouldOverrideUrlLoading(view: WebView, request: WebResourceRequest): Boolean {
                    if (!request.isForMainFrame || request.url.toString().startsWith("$origin/")) return false
                    val uri = request.url
                    if (uri.scheme == "https" && (uri.host == "youtube.com" || uri.host?.endsWith(".youtube.com") == true)) {
                        runCatching { context.startActivity(Intent(Intent.ACTION_VIEW, uri).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) }
                    }
                    return true
                }
            }
            view.addJavascriptInterface(Events(), "KokePlayerEvents")
            view.loadDataWithBaseURL("$origin/", html, "text/html", "UTF-8", "$origin/")
        }
    }

    fun load(videoId: String) {
        pendingVideoId = videoId
        pendingAutoPlay = true
        pendingResumeMs = 0L
        videoCommandPending = true
        playWhenAttached = false
        dispatchWhenAttached()
    }

    /** Retry the existing IFrame page if its API never became ready. */
    fun reloadUnreadyPage() {
        if (!ready) webView?.reload()
    }

    /** Prepare a recovered video without starting playback. */
    fun cue(videoId: String) {
        pendingVideoId = videoId
        pendingAutoPlay = false
        pendingResumeMs = 0L
        videoCommandPending = true
        playWhenAttached = false
        dispatchWhenAttached()
    }

    fun queueResumePosition(positionMs: Long) { pendingResumeMs = positionMs.coerceAtLeast(0L) }

    fun play() {
        playWhenAttached = true
        dispatchWhenAttached()
    }
    fun pause() { if (ready) webView?.evaluateJavascript("window.kokePause();", null) }
    fun stop() {
        pendingVideoId = null
        pendingResumeMs = 0L
        videoCommandPending = false
        playWhenAttached = false
        if (ready) webView?.evaluateJavascript("window.kokeStop();", null)
    }
    fun seek(positionMs: Long) {
        if (ready) webView?.evaluateJavascript("window.kokeSeek(${positionMs / 1000.0});", null)
    }
    fun focus() { webView?.requestFocus() }
    fun onPause() { webView?.onPause() }
    fun onResume() { webView?.onResume() }
    fun destroy() {
        ready = false
        pendingVideoId = null
        webView?.apply {
            stopLoading()
            removeJavascriptInterface("KokePlayerEvents")
            loadUrl("about:blank")
            destroy()
        }
        webView = null
    }
}
