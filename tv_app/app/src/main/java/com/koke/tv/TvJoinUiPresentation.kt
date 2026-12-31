package com.koke.tv

import org.json.JSONObject
import java.util.Locale

/** Bounds the Join composition in dp; the QR must leave room for its heading and PIN. */
internal data class TvJoinLayout(
    val widthDp: Float,
    val heightDp: Float,
    val compact: Boolean,
    val shortHeight: Boolean,
    val qrSizeDp: Float,
    val actionTextSp: Int,
)

internal fun tvJoinLayout(viewWidthDp: Float, viewHeightDp: Float): TvJoinLayout {
    require(viewWidthDp > 0f && viewHeightDp > 0f)
    val width = minOf(viewWidthDp, 1440f)
    val height = minOf(viewHeightDp, 900f)
    val compact = height < 500f
    val outerPadding = if (compact) 24f else 40f
    val panelPadding = if (compact) 16f else 24f
    val leftWidth = (width - outerPadding * 2f - 20f).coerceAtLeast(0f) * 1.6f / 2.5f
    val qrWidthLimit = leftWidth - panelPadding * 2f - 20f - 10f - 100f
    val qrHeightLimit = if (compact) minOf(190f, height - 230f)
        else minOf(238f, height - 250f)
    return TvJoinLayout(width, height, compact, height < 430f,
        minOf(qrWidthLimit, qrHeightLimit).coerceAtLeast(96f),
        if (width < 600f) 10 else if (compact) 11 else 14)
}

internal data class TvJoinGuideLayout(
    val phonesHeightDp: Float,
    val actionHeightDp: Float,
    val gapDp: Float,
    val inlineReopen: Boolean,
)

internal fun tvJoinGuideLayout(columnHeightDp: Float, compact: Boolean, canReopen: Boolean): TvJoinGuideLayout {
    val phonesHeight = if (compact) 84f else 94f
    val gap = if (compact) 8f else 12f
    val reopenHeight = if (canReopen) 42f + gap else 0f
    val guideHeight = columnHeightDp - phonesHeight - 46f - 2f * gap - reopenHeight
    // The compact guide needs room for four text groups and its edge padding.
    return if (guideHeight >= 112f) TvJoinGuideLayout(phonesHeight, 46f, gap, false)
        else TvJoinGuideLayout(48f, 42f, 4f, canReopen)
}

/** Read-only projection of existing V2 state for the Join Shared Session screen. */
internal data class TvJoinUiPresentation(
    val qrPayload: String,
    val pinLabel: String,
    val expiryLabel: String,
    val connectedCount: Int,
    val playbackLabel: String,
    val upNextCount: Int,
    val showSkeleton: Boolean,
)

internal fun tvJoinUiPresentation(
    invitation: String,
    sharedPin: String,
    sessionOpen: Boolean,
    connectedIds: List<String>,
    activeSource: String,
    playbackState: String,
    upNextCount: Int,
    nowMs: Long,
    initializing: Boolean = false,
): TvJoinUiPresentation {
    val qr = if (sessionOpen) invitation else ""
    val expiry = if (qr.isEmpty()) 0L else
        runCatching { JSONObject(qr).optLong("expires_at_ms", 0L) }.getOrDefault(0L)
    val remainingMs = (expiry - nowMs).coerceAtLeast(0L)
    val remainingSeconds = (remainingMs + 999L) / 1_000L
    val expiryLabel = when {
        !sessionOpen -> "Open a shared session to show a QR"
        expiry <= 0L -> "QR unavailable · check secure TV connection"
        remainingSeconds == 0L -> "QR expired · select New invitation"
        else -> String.format(Locale.US, "QR expires in %d:%02d",
            remainingSeconds / 60L, remainingSeconds % 60L)
    }
    val pinLabel = when {
        !sessionOpen -> "Session closed"
        qr.isNotEmpty() && Regex("^[0-9]{6}$").matches(sharedPin) -> sharedPin
        else -> "PIN unavailable"
    }
    val playbackLabel = "${activeSource.uppercase(Locale.US)} · ${playbackState.uppercase(Locale.US)}"
    return TvJoinUiPresentation(qr, pinLabel, expiryLabel,
        connectedIds.distinct().size, playbackLabel, upNextCount.coerceAtLeast(0),
        initializing && sessionOpen && qr.isEmpty())
}

internal data class TvManagedPhone(val id: String, val name: String, val connected: Boolean)
internal data class TvManagePhonesPresentation(
    val connectedCount: Int, val pairedCount: Int, val devices: List<TvManagedPhone>,
)

/** Member IDs stay internal; no device names are stored by the current join protocol. */
internal fun tvManagePhonesPresentation(
    pairedIds: List<String>, connectedIds: List<String>,
): TvManagePhonesPresentation {
    val connected = connectedIds.toSet()
    val paired = pairedIds.distinct()
    return TvManagePhonesPresentation(connected.size, paired.size,
        paired.mapIndexed { index, id -> TvManagedPhone(id, "Phone ${index + 1}", id in connected) })
}
