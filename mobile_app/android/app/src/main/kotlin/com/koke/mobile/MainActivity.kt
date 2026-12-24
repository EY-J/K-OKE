package com.koke.mobile

import android.content.pm.PackageManager
import android.os.Build
import android.content.Intent
import android.net.Uri
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.security.MessageDigest

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        registerInvitationSharing(this, flutterEngine.dartExecutor.binaryMessenger)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.koke.mobile/onboarding")
            .setMethodCallHandler { call, result ->
                val preferences = getSharedPreferences("koke_onboarding", MODE_PRIVATE)
                try {
                    when (call.method) {
                        "claimFirstLaunch" -> {
                            if (preferences.contains("state") || preferences.contains("pending")) {
                                result.success(false)
                            } else {
                                @Suppress("DEPRECATION")
                                val app = packageManager.getPackageInfo(packageName, 0)
                                val hasPriorAgreement = getSharedPreferences("koke_legal", MODE_PRIVATE)
                                    .contains("accepted_version")
                                val fresh = app.firstInstallTime == app.lastUpdateTime && !hasPriorAgreement
                                // Claim the launch before consent so a restart cannot reopen the tour.
                                check(preferences.edit().putString("state", "launched").commit())
                                result.success(fresh)
                            }
                        }
                        "complete" -> {
                            val outcome = call.arguments as? String
                            if (outcome == "completed" || outcome == "skipped") {
                                check(preferences.edit().putString("state", outcome).commit())
                                result.success(null)
                            } else {
                                result.error("ONBOARDING_STORE", "Invalid tutorial result.", null)
                            }
                        }
                        else -> result.notImplemented()
                    }
                } catch (_: Exception) {
                    result.error("ONBOARDING_STORE", "Could not read or save the tutorial preference.", null)
                }
            }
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
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.koke.mobile/legal")
            .setMethodCallHandler { call, result ->
                val preferences = getSharedPreferences("koke_legal", MODE_PRIVATE)
                when (call.method) {
                    "readVersion" -> result.success(preferences.getString("accepted_version", null))
                    "acceptVersion" -> {
                        val version = call.arguments as? String
                        if (version == "2026-12-17" &&
                            preferences.edit().putString("accepted_version", version).commit()) {
                            result.success(null)
                        } else result.error("LEGAL_STORE", "Could not save agreement", null)
                    }
                    "openLink" -> {
                        val url = call.arguments as? String
                        if (url !in setOf("https://www.youtube.com/t/terms",
                                "https://www.google.com/policies/privacy",
                                "mailto:ajleal27@gmail.com")) {
                            result.error("LEGAL_LINK", "Unsupported link", null)
                        } else {
                            try {
                                startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url)))
                                result.success(null)
                            } catch (_: Exception) {
                                result.error("LEGAL_LINK", "No app can open this link", null)
                            }
                        }
                    }
                    else -> result.notImplemented()
                }
            }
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
