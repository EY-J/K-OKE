package com.koke.mobile

import android.app.Activity
import android.content.ClipData
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Color
import androidx.core.content.FileProvider
import com.google.zxing.BarcodeFormat
import com.google.zxing.qrcode.QRCodeWriter
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File

class InvitationFileProvider : FileProvider()

internal fun registerInvitationSharing(activity: Activity, messenger: BinaryMessenger) {
    MethodChannel(messenger, "com.koke.mobile/invitation").setMethodCallHandler { call, result ->
        try {
            when (call.method) {
                "renderQr" -> {
                    val qr = call.arguments as? String
                    require(qr != null && qr.length in 1..2048)
                    result.success(renderQr(qr))
                }
                "shareQr" -> {
                    val png = call.arguments as? ByteArray
                    require(png != null && png.size in 1..131072)
                    shareQr(activity, png)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        } catch (_: Exception) {
            result.error("INVITATION_UNAVAILABLE", "Unable to prepare the invitation QR.", null)
        }
    }
}

private fun renderQr(qr: String): ByteArray {
    val side = 512
    val matrix = QRCodeWriter().encode(qr, BarcodeFormat.QR_CODE, side, side)
    val pixels = IntArray(side * side) { index ->
        if (matrix[index % side, index / side]) Color.BLACK else Color.WHITE
    }
    val bitmap = Bitmap.createBitmap(pixels, side, side, Bitmap.Config.ARGB_8888)
    return try {
        ByteArrayOutputStream().use { output ->
            check(bitmap.compress(Bitmap.CompressFormat.PNG, 100, output))
            output.toByteArray()
        }
    } finally {
        bitmap.recycle()
    }
}

private fun shareQr(activity: Activity, png: ByteArray) {
    val directory = File(activity.cacheDir, "shared-invitations")
    check(directory.isDirectory || directory.mkdirs())
    val now = System.currentTimeMillis()
    directory.listFiles { file -> file.name.startsWith("invitation-") && file.extension == "png" }
        ?.filter { now - it.lastModified() > 600_000 }?.forEach { it.delete() }
    val count = directory.listFiles()?.size ?: 0
    check(count < 32)
    val file = File.createTempFile("invitation-", ".png", directory)
    try {
        file.writeBytes(png)
        val uri = FileProvider.getUriForFile(activity, "${activity.packageName}.invitation", file)
        val share = Intent(Intent.ACTION_SEND).apply {
            type = "image/png"
            putExtra(Intent.EXTRA_STREAM, uri)
            clipData = ClipData.newUri(activity.contentResolver, "K-OKE invitation", uri)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        activity.startActivity(Intent.createChooser(share, "Share Invitation"))
    } catch (error: Exception) {
        file.delete()
        throw error
    }
}