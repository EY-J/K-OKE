package com.koke.tv

import android.content.Context
import android.net.nsd.NsdManager
import android.net.nsd.NsdServiceInfo

/** Advertises only public TV/session identifiers; invitations are never in mDNS. */
internal class TvNsdAdvertiser(context: Context, private val tvId: String,
                               private val sessionId: String) {
    private val manager = context.getSystemService(Context.NSD_SERVICE) as NsdManager
    private var started = false
    private val listener = object : NsdManager.RegistrationListener {
        override fun onServiceRegistered(info: NsdServiceInfo) = Unit
        override fun onRegistrationFailed(info: NsdServiceInfo, errorCode: Int) { started = false }
        override fun onServiceUnregistered(info: NsdServiceInfo) = Unit
        override fun onUnregistrationFailed(info: NsdServiceInfo, errorCode: Int) = Unit
    }

    @Synchronized fun start() {
        if (started) return
        val info = NsdServiceInfo().apply {
            serviceName = "K-OKE TV"
            serviceType = "_koke._tcp."
            port = 8766
            setAttribute("tv", tvId)
            setAttribute("session", sessionId)
        }
        runCatching {
            manager.registerService(info, NsdManager.PROTOCOL_DNS_SD, listener)
            started = true
        }
    }

    @Synchronized fun stop() {
        if (!started) return
        runCatching { manager.unregisterService(listener) }
        started = false
    }
}
