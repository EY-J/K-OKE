package com.koke.tv

import android.util.Log
import org.java_websocket.WebSocket
import org.java_websocket.SSLSocketChannel2
import org.java_websocket.drafts.Draft_6455
import org.java_websocket.extensions.IExtension
import org.java_websocket.handshake.ClientHandshake
import org.java_websocket.server.DefaultSSLWebSocketServerFactory
import org.java_websocket.server.WebSocketServer
import org.json.JSONObject
import java.net.InetSocketAddress
import java.nio.channels.ByteChannel
import java.nio.channels.SelectionKey
import java.nio.channels.SocketChannel
import java.util.UUID
import javax.net.ssl.SSLContext

/** Sole phone-to-TV listener. Legacy plaintext port 8765 is never opened. */
internal class V2SecureServer(
    tls: SSLContext,
    private val hub: V2SessionHub,
    private val ready: () -> Unit,
    private val failed: (Exception) -> Unit,
    private val outbound: V2OutboundGuard = V2OutboundGuard(),
) : WebSocketServer(InetSocketAddress("0.0.0.0", 8766),
    listOf(Draft_6455(emptyList<IExtension>(), 8192))) {
    init {
        setReuseAddr(true)
        setWebSocketFactory(object : DefaultSSLWebSocketServerFactory(tls) {
            override fun wrapChannel(channel: SocketChannel, key: SelectionKey): ByteChannel {
                val engine = sslcontext.createSSLEngine()
                // The Android Keystore EC identity signs TLS handshakes without RSA decrypt.
                // Keep TLS 1.3 and forward-secret ECDHE_ECDSA suites only.
                val suites = engine.enabledCipherSuites.filter { suite ->
                    suite.startsWith("TLS_AES_") ||
                        suite.startsWith("TLS_CHACHA20_") ||
                        (suite.startsWith("TLS_ECDHE_ECDSA_WITH_") &&
                            (suite.contains("_GCM_") || suite.contains("_CHACHA20_")))
                }
                require(suites.isNotEmpty()) { "No compatible forward-secret TLS suites" }
                engine.enabledCipherSuites = suites.toTypedArray()
                engine.useClientMode = false
                return SSLSocketChannel2(channel, engine, exec, key)
            }
        })
    }

    override fun onOpen(conn: WebSocket, handshake: ClientHandshake) = hub.opened(conn)
    override fun onClose(conn: WebSocket, code: Int, reason: String, remote: Boolean) = hub.closed(conn)
    override fun onStart() = ready()
    override fun onError(conn: WebSocket?, ex: Exception) {
        if (conn == null) failed(ex)
        else Log.w("KokeV2SecureServer", "V2 WSS connection error: ${ex.javaClass.simpleName}")
    }
    override fun onMessage(conn: WebSocket, message: String) {
        if (message.length > 8192) { conn.close(1009, "Message too large"); return }
        val data = runCatching { JSONObject(message) }.getOrNull()
        if (data?.optInt("protocol_version", -1) != 2) {
            outbound.send(conn, v2Message(V2MessageType.PROTOCOL_REJECTED,
                UUID.randomUUID().toString(), payload = JSONObject()
                    .put("reason", "v2_tls_only")))
            return
        }
        hub.receive(conn, data)
    }
}
