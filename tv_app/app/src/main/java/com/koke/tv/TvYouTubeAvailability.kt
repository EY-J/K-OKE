package com.koke.tv

import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import android.util.Log
import org.json.JSONObject
import org.json.JSONArray
import java.net.URL
import java.security.MessageDigest
import javax.net.ssl.HttpsURLConnection

/** Parse only the fields returned by public videos.list; processingDetails is owner-only. */
internal object TvYouTubeAvailabilityParser {
    fun parse(body: String, videoId: String, region: String, checkedAtMs: Long): TvAvailabilityCheck? {
        val items = JSONObject(body).optJSONArray("items") ?: return null
        if (items.length() != 1) return null
        val item = items.optJSONObject(0) ?: return null
        if (item.optString("id") != videoId) return null
        val status = item.optJSONObject("status") ?: return null
        val details = item.optJSONObject("contentDetails") ?: return null
        // Do not embed a video unless YouTube explicitly designates it non-Made-for-Kids.
        // This player has no status-specific tracking controls, so unknown is denied too.
        if (status.opt("madeForKids") != false) return null
        if (status.optString("privacyStatus") != "public" ||
            status.optString("uploadStatus") != "processed" ||
            !status.optBoolean("embeddable", false)) return null
        val restriction = details.optJSONObject("regionRestriction")
        if (restriction != null) {
            if (!Regex("^[A-Z]{2}$").matches(region)) return null
            val allowed = restriction.optJSONArray("allowed")
            val blocked = restriction.optJSONArray("blocked")
            if ((allowed == null) == (blocked == null)) return null
            if (allowed != null && (0 until allowed.length()).none { allowed.optString(it) == region }) return null
            if (blocked != null && (0 until blocked.length()).any { blocked.optString(it) == region }) return null
        }
        return TvAvailabilityCheck(videoId, checkedAtMs, true, true)
    }

    fun parseOpenVideo(body: String, videoId: String, checkedAtMs: Long): TvEligibleVideo? {
        if (parse(body, videoId, "", checkedAtMs) == null) return null
        val snippet = JSONObject(body).getJSONArray("items").getJSONObject(0)
            .optJSONObject("snippet") ?: return null
        val title = snippet.optString("title").trim()
        val channel = snippet.optString("channelTitle").trim()
        if (!TvOpenKaraokeMetadata.isEligible(title, channel)) return null
        return TvEligibleVideo(videoId, title, "", channel)
    }
}

/** Safe, bounded diagnostic category; never return a URL, credential or raw error body. */
internal object TvYouTubeApiError {
    fun reason(body: String): String {
        val error = runCatching { JSONObject(body).optJSONObject("error") }.getOrNull()
            ?: return "unknown"
        val structured = error.optJSONArray("details")
        val legacy = error.optJSONArray("errors")
        val value = (0 until (structured?.length() ?: 0)).asSequence()
            .mapNotNull { structured?.optJSONObject(it)?.optString("reason") }
            .firstOrNull { it.isNotBlank() }
            ?: (0 until (legacy?.length() ?: 0)).asSequence()
                .mapNotNull { legacy?.optJSONObject(it)?.optString("reason") }
                .firstOrNull { it.isNotBlank() }
            ?: error.optString("status")
        return value.takeIf { Regex("^[A-Za-z0-9_]{1,64}$").matches(it) } ?: "unknown"
    }
}

/** Independent TV check. Missing configuration, API errors and ambiguous responses deny eligibility. */
internal class TvYouTubeAvailabilityVerifier(
    private val context: Context,
    private val key: String = BuildConfig.YOUTUBE_TV_API_KEY,
    private val now: () -> Long = System::currentTimeMillis,
) : TvAvailabilityVerifier, TvKaraokeEligibility {
    override fun isConfigured(): Boolean = key.isNotBlank()

    override fun check(videoId: String): TvAvailabilityCheck? {
        val body = fetch(videoId) ?: return null
        return runCatching { TvYouTubeAvailabilityParser.parse(body, videoId, "", now()) }.getOrNull()
    }

    override fun checkBatch(videoIds: List<String>): Map<String, TvAvailabilityCheck>? {
        if (videoIds.isEmpty()) return emptyMap()
        if (videoIds.size > 50 || videoIds.any {
            !Regex("^[A-Za-z0-9_-]{11}$").matches(it)
        }) return null
        val body = fetchIds(videoIds) ?: return null
        return runCatching {
            val items = JSONObject(body).getJSONArray("items")
            require(items.length() <= videoIds.size)
            val checkedAt = now()
            val result = mutableMapOf<String, TvAvailabilityCheck>()
            for (index in 0 until items.length()) {
                val item = items.getJSONObject(index)
                val id = item.optString("id")
                if (id !in videoIds || id in result) continue
                val one = JSONObject().put("items", JSONArray().put(item))
                TvYouTubeAvailabilityParser.parse(one.toString(), id, "", checkedAt)?.let {
                    result[id] = it
                }
            }
            result
        }.getOrNull()
    }

    override fun metadataBatch(videoIds: List<String>): Map<String, TvEligibleVideo>? {
        if (videoIds.isEmpty()) return emptyMap()
        if (videoIds.size > 50 || videoIds.any {
            !Regex("^[A-Za-z0-9_-]{11}$").matches(it)
        }) return null
        val body = fetchIds(videoIds) ?: return null
        return runCatching {
            val items = JSONObject(body).getJSONArray("items")
            require(items.length() <= videoIds.size)
            val result = mutableMapOf<String, TvEligibleVideo>()
            for (index in 0 until items.length()) {
                val item = items.getJSONObject(index)
                val id = item.optString("id")
                if (id !in videoIds || id in result) continue
                val one = JSONObject().put("items", JSONArray().put(item))
                TvYouTubeAvailabilityParser.parseOpenVideo(one.toString(), id, now())?.let {
                    result[id] = it
                }
            }
            result
        }.getOrNull()
    }

    override fun resolve(videoId: String): TvEligibleVideo? {
        val body = fetch(videoId) ?: return null
        return runCatching { TvYouTubeAvailabilityParser.parseOpenVideo(body, videoId, now()) }.getOrNull()
    }

    private fun fetch(videoId: String): String? = fetchIds(listOf(videoId))

    private fun fetchIds(videoIds: List<String>): String? {
        if (videoIds.isEmpty() || videoIds.size > 50 ||
            videoIds.any { !Regex("^[A-Za-z0-9_-]{11}$").matches(it) } ||
            key.isBlank()) return null
        return runCatching {
            val certificate = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                context.packageManager.getPackageInfo(context.packageName,
                    PackageManager.GET_SIGNING_CERTIFICATES).signingInfo?.apkContentsSigners?.firstOrNull()
            } else {
                @Suppress("DEPRECATION")
                context.packageManager.getPackageInfo(context.packageName,
                    PackageManager.GET_SIGNATURES).signatures?.firstOrNull()
            } ?: return null
            val certSha1 = MessageDigest.getInstance("SHA-1")
                .digest(certificate.toByteArray())
                .joinToString("") { "%02X".format(it.toInt() and 0xff) }
            val url = URL("https://www.googleapis.com/youtube/v3/videos" +
                "?part=status%2CcontentDetails%2Csnippet&id=${videoIds.joinToString(",")}&key=$key")
            val connection = url.openConnection() as HttpsURLConnection
            try {
                connection.instanceFollowRedirects = false
                connection.connectTimeout = 4000
                connection.readTimeout = 4000
                connection.setRequestProperty("X-Android-Package", context.packageName)
                connection.setRequestProperty("X-Android-Cert", certSha1)
                connection.setRequestProperty("Accept", "application/json")
                val responseCode = connection.responseCode
                if (responseCode != 200) {
                    val errorBody = runCatching {
                        connection.errorStream?.bufferedReader()?.use { reader ->
                            val chars = CharArray(8_193)
                            var total = 0
                            while (total < chars.size) {
                                val count = reader.read(chars, total, chars.size - total)
                                if (count < 0) break
                                total += count
                            }
                            String(chars, 0, total)
                        }
                    }.getOrNull().orEmpty()
                    Log.w("KokeTvYouTubeApi", "http=$responseCode google_reason=${TvYouTubeApiError.reason(errorBody)}")
                    return null
                }
                if (connection.contentLengthLong > 65_536L) return null
                val body = connection.inputStream.bufferedReader().use { reader ->
                    val chars = CharArray(65_537)
                    var total = 0
                    while (total < chars.size) {
                        val count = reader.read(chars, total, chars.size - total)
                        if (count < 0) break
                        total += count
                    }
                    if (total > 65_536) return null
                    String(chars, 0, total)
                }
                // Device locale does not establish the TV's actual network region.
                // A region-restricted response is denied until a trusted region source exists.
                body
            } finally { connection.disconnect() }
        }.onFailure { Log.w("KokeTvYouTubeApi", "network_or_tls_failure") }.getOrNull()
    }
}
