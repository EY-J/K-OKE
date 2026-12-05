package com.koke.mobile

import android.content.pm.PackageManager
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.security.MessageDigest

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.koke.mobile/api_identity")
            .setMethodCallHandler { call, result ->
                if (call.method != "getIdentity") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                try {
                    val signature = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                        packageManager.getPackageInfo(packageName, PackageManager.GET_SIGNING_CERTIFICATES)
                            .signingInfo?.apkContentsSigners?.firstOrNull()
                    } else {
                        @Suppress("DEPRECATION")
                        packageManager.getPackageInfo(packageName, PackageManager.GET_SIGNATURES)
                            .signatures?.firstOrNull()
                    } ?: throw IllegalStateException("No app signing certificate")
                    val sha1 = MessageDigest.getInstance("SHA-1")
                        .digest(signature.toByteArray())
                        .joinToString("") { "%02X".format(it.toInt() and 0xFF) }
                    result.success(mapOf("packageName" to packageName, "certificateSha1" to sha1))
                } catch (_: Exception) {
                    result.error("IDENTITY_UNAVAILABLE", "Could not read app signing identity", null)
                }
            }
        val shared = SecureV2Storage(this)
        val discovery = TvNsdDiscovery(this)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.koke.mobile/v2_secure")
            .setMethodCallHandler { call, result ->
                if (call.method == "discover") {
                    discovery.discover(result)
                    return@setMethodCallHandler
                }
                try {
                    when (call.method) {
                        "read" -> result.success(shared.read())
                        "write" -> { shared.write(call.arguments as String); result.success(null) }
                        "delete" -> { shared.delete(); result.success(null) }
                        "decryptJoin" -> {
                            val input = call.arguments as Map<*, *>
                            result.success(shared.decryptJoin(input["secret"] as String,
                                input["transcript"] as String, input["sealed"] as String))
                        }
                        else -> result.notImplemented()
                    }
                } catch (_: Exception) {
                    result.error("V2_SECURITY", "Shared session operation failed", null)
                }
            }
    }
}
