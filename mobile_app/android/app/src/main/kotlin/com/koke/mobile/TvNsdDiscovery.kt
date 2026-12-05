package com.koke.mobile

import android.content.Context
import android.net.nsd.NsdManager
import android.net.nsd.NsdServiceInfo
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.MethodChannel

/** Short Android NSD browse. The code proof authenticates the discovered endpoint. */
internal class TvNsdDiscovery(context: Context) {
    private val manager = context.getSystemService(Context.NSD_SERVICE) as NsdManager
    private val main = Handler(Looper.getMainLooper())

    fun discover(result: MethodChannel.Result) {
        val found = LinkedHashMap<String, Map<String, String>>()
        var finished = false
        var started = false
        lateinit var listener: NsdManager.DiscoveryListener
        fun finish() {
            if (finished) return
            finished = true
            if (started) runCatching { manager.stopServiceDiscovery(listener) }
            result.success(found.values.toList())
        }
        listener = object : NsdManager.DiscoveryListener {
            override fun onDiscoveryStarted(serviceType: String) { started = true }
            override fun onStartDiscoveryFailed(serviceType: String, errorCode: Int) = finish()
            override fun onStopDiscoveryFailed(serviceType: String, errorCode: Int) = Unit
            override fun onDiscoveryStopped(serviceType: String) = Unit
            override fun onServiceLost(info: NsdServiceInfo) = Unit
            override fun onServiceFound(info: NsdServiceInfo) {
                if (!info.serviceType.startsWith("_koke._tcp")) return
                runCatching { manager.resolveService(info, object : NsdManager.ResolveListener {
                    override fun onResolveFailed(service: NsdServiceInfo, errorCode: Int) = Unit
                    override fun onServiceResolved(service: NsdServiceInfo) {
                        if (finished) return
                        val tv = service.attributes["tv"]?.toString(Charsets.UTF_8) ?: return
                        val session = service.attributes["session"]?.toString(Charsets.UTF_8) ?: return
                        val host = service.host?.hostAddress ?: return
                        val address = if (host.contains(':')) "[$host]" else host
                        found["$tv:$session"] = mapOf("tvId" to tv, "sessionId" to session,
                            "name" to service.serviceName,
                            "endpoint" to "wss://$address:${service.port}")
                    }
                }) }
            }
        }
        main.postDelayed(::finish, 5000)
        try { manager.discoverServices("_koke._tcp.", NsdManager.PROTOCOL_DNS_SD, listener) }
        catch (_: Exception) { finish() }
    }
}
