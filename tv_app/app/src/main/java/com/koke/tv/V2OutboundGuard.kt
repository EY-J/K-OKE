package com.koke.tv

import org.java_websocket.WebSocket
import org.java_websocket.WebSocketImpl
import org.json.JSONObject
import java.util.concurrent.atomic.AtomicInteger
import java.util.concurrent.atomic.AtomicLong

/** Bounds the library's actual per-socket outbound frame queue, without buffering elsewhere. */
internal class V2OutboundGuard(
    // Thirty bounded queue entries produce a snapshot far below this ceiling even with
    // multibyte metadata; the allowance absorbs a short burst without retaining it indefinitely.
    val maxPendingBytes: Long = 256L * 1024L,
    val maxPendingFrames: Int = 32,
) {
    init {
        require(maxPendingBytes > 0 && maxPendingFrames > 0)
    }

    private val peakBytes = AtomicLong()
    private val peakAdmittedBytes = AtomicLong()
    private val peakFrames = AtomicInteger()
    private val slowDisconnects = AtomicInteger()

    val peakObservedPendingBytes: Long get() = peakBytes.get()
    val peakAdmittedFrameBytes: Long get() = peakAdmittedBytes.get()
    val peakObservedPendingFrames: Int get() = peakFrames.get()
    val backpressureDisconnects: Int get() = slowDisconnects.get()

    fun pendingBytes(socket: WebSocket): Long =
        (socket as? WebSocketImpl)?.outQueue?.sumOf { it.remaining().toLong() } ?: 0L

    fun send(socket: WebSocket, data: JSONObject) {
        if (!socket.isOpen) return
        val serialized = data.toString()
        // A server text frame adds at most ten header bytes to its UTF-8 payload.
        val frameBytes = serialized.toByteArray(Charsets.UTF_8).size.toLong() + 10L
        synchronized(socket) {
            if (!socket.isOpen) return
            val transport = socket as? WebSocketImpl ?: run {
                socket.closeConnection(1008, "Unsupported transport")
                return
            }
            val queued = transport.outQueue
            val frames = queued.size
            val bytes = queued.sumOf { it.remaining().toLong() }
            peakBytes.accumulateAndGet(bytes) { current, observed -> maxOf(current, observed) }
            peakFrames.accumulateAndGet(frames) { current, observed -> maxOf(current, observed) }
            if (frames >= maxPendingFrames || bytes + frameBytes > maxPendingBytes) {
                slowDisconnects.incrementAndGet()
                // A graceful close would sit behind the stalled outbound queue.
                socket.closeConnection(1008, "Slow client")
                return
            }
            peakAdmittedBytes.accumulateAndGet(bytes + frameBytes) { current, admitted ->
                maxOf(current, admitted)
            }
            runCatching { socket.send(serialized) }
                .onFailure { socket.closeConnection(1011, "Outbound send failed") }
        }
    }
}
