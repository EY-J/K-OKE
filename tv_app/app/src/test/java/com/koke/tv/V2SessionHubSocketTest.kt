package com.koke.tv

import org.java_websocket.WebSocket
import org.java_websocket.WebSocketImpl
import org.java_websocket.client.WebSocketClient
import org.java_websocket.drafts.Draft_6455
import org.java_websocket.handshake.ClientHandshake
import org.java_websocket.handshake.ServerHandshake
import org.java_websocket.server.WebSocketServer
import org.json.JSONObject
import org.junit.After
import org.junit.Assert.*
import org.junit.Assume.assumeTrue
import org.junit.Before
import org.junit.Test
import java.net.InetSocketAddress
import java.net.ServerSocket
import java.net.URI
import java.nio.ByteBuffer
import java.nio.channels.SelectionKey
import java.util.Base64
import java.util.UUID
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.CountDownLatch
import java.util.concurrent.LinkedBlockingQueue
import java.util.concurrent.TimeUnit
import javax.crypto.Mac
import javax.crypto.spec.SecretKeySpec
import javax.net.ssl.SSLContext

/** Loopback socket integration tests for the V2 hub used by the TV server. */
class V2SessionHubSocketTest {
    private val tvId = "test-tv-identity"
    private var session = "test-session"
    private val secrets = mutableMapOf<String, V2ParticipantCredential>()
    private val clients = mutableListOf<Client>()
    private lateinit var server: Server
    @Volatile private var clock = 1_000_000L
    @Volatile private var meaningfulActivities = 0

    @Before fun start() {
        val port = ServerSocket(0).use { it.localPort }
        server = Server(port, V2CredentialProvider { s, p -> secrets[p]?.takeIf { it.sessionId == s } },
            onMeaningfulActivity = { meaningfulActivities++; true })
        server.start()
        assertTrue(server.started.await(5, TimeUnit.SECONDS))
    }

    @After fun stop() {
        clients.forEach { runCatching { it.closeBlocking() } }
        runCatching { server.stop(1000) }
    }

    private inner class Server(port: Int, provider: V2CredentialProvider,
                               joining: V2JoinAuthority? = null,
                               queue: TvSharedQueue? = null,
                               queueWritesEnabled: Boolean = false,
                               playback: TvSharedPlayback? = null,
                               playbackWritesEnabled: Boolean = false,
                               openVideoVerifier: TvKaraokeEligibility? = null,
                               authorityAllowsWrites: () -> Boolean = { true },
                               onMeaningfulActivity: () -> Boolean = { true },
                               shareInvitation: ((String) -> Pair<JSONObject, String>?)? = null) :
        WebSocketServer(InetSocketAddress("127.0.0.1", port)) {
        val started = CountDownLatch(1)
        val connections = CopyOnWriteArrayList<WebSocket>()
        val outbound = V2OutboundGuard()
        val queueAddArrivalsNs = ConcurrentHashMap<String, Long>()
        val hub = V2SessionHub(tvId, provider,
            send = outbound::send,
            close = { socket, code, reason -> socket.close(code, reason) }, now = { clock },
            joining = joining, queue = queue, queueWritesEnabled = queueWritesEnabled,
            playback = playback, playbackWritesEnabled = playbackWritesEnabled,
            authorityAllowsWrites = authorityAllowsWrites,
            openVideoVerifier = openVideoVerifier,
            onMeaningfulActivity = onMeaningfulActivity, shareInvitation = shareInvitation)
        override fun onOpen(conn: WebSocket, handshake: ClientHandshake) {
            connections.add(conn)
            hub.opened(conn)
        }
        override fun onClose(conn: WebSocket, code: Int, reason: String, remote: Boolean) = hub.closed(conn)
        override fun onMessage(conn: WebSocket, message: String) {
            val data = runCatching { JSONObject(message) }.getOrNull() ?: return
            if (data.optString("type") == V2MessageType.QUEUE_ADD.name)
                queueAddArrivalsNs[data.optString("message_id")] = System.nanoTime()
            if (data.optInt("protocol_version", -1) != 2) {
                conn.send(v2Message(V2MessageType.PROTOCOL_REJECTED, UUID.randomUUID().toString(),
                    payload = JSONObject().put("reason", "unsupported_version")).toString())
            } else hub.receive(conn, data)
        }
        override fun onError(conn: WebSocket?, ex: Exception) = Unit
        override fun onStart() = started.countDown()
    }

    private inner class Client : WebSocketClient(URI("ws://127.0.0.1:${server.port}")) {
        val messages = LinkedBlockingQueue<JSONObject>()
        val received = CopyOnWriteArrayList<Pair<Long, JSONObject>>()
        @Volatile var receiveDelayMs = 0L
        override fun onOpen(handshake: ServerHandshake) = Unit
        override fun onMessage(message: String) {
            if (receiveDelayMs > 0) Thread.sleep(receiveDelayMs)
            val parsed = JSONObject(message)
            received.add(System.nanoTime() to parsed)
            messages.add(parsed)
        }
        override fun onClose(code: Int, reason: String, remote: Boolean) = Unit
        override fun onError(ex: Exception) = Unit
        fun expect(type: V2MessageType): JSONObject {
            val deadline = System.nanoTime() + TimeUnit.SECONDS.toNanos(4)
            while (System.nanoTime() < deadline) {
                val next = messages.poll(200, TimeUnit.MILLISECONDS) ?: continue
                if (next.optString("type") == type.name) return next
            }
            fail("No $type response")
            error("unreachable")
        }
        fun command(type: V2MessageType, participant: String, sequence: Long,
                    id: String = UUID.randomUUID().toString()): String {
            send(v2Message(type, id, session, participant, sequence, 0).toString())
            return id
        }
    }

    private fun client(): Client = Client().also { clients += it; assertTrue(it.connectBlocking(5, TimeUnit.SECONDS)) }

    @Test fun onlyAuthenticatedUserActivityResetsTheSharedSessionClock() {
        val first = credential("phone-a")
        val second = credential("phone-b")
        val a = client(); authenticate(a, "phone-a", first.secret)
        val b = client(); authenticate(b, "phone-b", second.secret)
        a.command(V2MessageType.HEARTBEAT, "phone-a", 1)
        a.expect(V2MessageType.HEARTBEAT_ACK)
        a.command(V2MessageType.SNAPSHOT_REQUEST, "phone-a", 2)
        a.expect(V2MessageType.SESSION_SNAPSHOT)
        assertEquals(0, meaningfulActivities)
        val anonymous = client()
        anonymous.command(V2MessageType.USER_ACTIVITY, "phone-a", 1)
        anonymous.expect(V2MessageType.JOIN_REJECTED)
        assertEquals(0, meaningfulActivities)
        a.command(V2MessageType.USER_ACTIVITY, "phone-a", 3)
        assertTrue(a.expect(V2MessageType.COMMAND_ACK).getJSONObject("payload")
            .getBoolean("accepted"))
        b.command(V2MessageType.USER_ACTIVITY, "phone-b", 1)
        b.expect(V2MessageType.COMMAND_ACK)
        assertEquals(2, meaningfulActivities)
    }
    private fun credential(participant: String, expires: Long = clock + 60_000,
                           revoked: Boolean = false): V2ParticipantCredential =
        V2ParticipantCredential(session, participant,
            ByteArray(32) { index -> (index + participant.length).toByte() }, expires, revoked)
            .also { secrets[participant] = it }

    private fun authenticate(client: Client, participant: String, secret: ByteArray): JSONObject {
        client.send(v2Message(V2MessageType.AUTH_RESUME, UUID.randomUUID().toString(),
            session, participant).toString())
        val challenge = client.expect(V2MessageType.AUTH_CHALLENGE)
        val nonce = challenge.getJSONObject("payload").getString("nonce")
        val mac = Mac.getInstance("HmacSHA256")
        mac.init(SecretKeySpec(secret, "HmacSHA256"))
        val input = "koke-v2-resume|$tvId|$session|$participant|$nonce"
        val proof = Base64.getUrlEncoder().withoutPadding().encodeToString(
            mac.doFinal(input.toByteArray(Charsets.UTF_8)))
        client.send(v2Message(V2MessageType.AUTH_PROOF, UUID.randomUUID().toString(),
            session, participant, payload = JSONObject().put("proof", proof)).toString())
        val accepted = client.expect(V2MessageType.AUTH_ACCEPTED)
        client.expect(V2MessageType.SESSION_SNAPSHOT)
        return accepted
    }

    private fun join(client: Client, method: String,
                     invitationId: String, secret: ByteArray, pin: String): String {
        val clientNonce = UUID.randomUUID().toString().replace("-", "")
        client.send(v2Message(V2MessageType.JOIN_SESSION, UUID.randomUUID().toString(), session,
            payload = JSONObject().put("method", method).put("invitation_id", invitationId)
                .put("client_nonce", clientNonce)).toString())
        val challenge = client.expect(V2MessageType.JOIN_CHALLENGE)
        val serverNonce = challenge.getJSONObject("payload").getString("server_nonce")
        val transcript = "koke-v2-join|$tvId|$session|$method|$invitationId|$clientNonce|$serverNonce"
        fun mac(suffix: String): String {
            val mac = Mac.getInstance("HmacSHA256")
            mac.init(SecretKeySpec(secret, "HmacSHA256"))
            return Base64.getUrlEncoder().withoutPadding().encodeToString(
                mac.doFinal("$transcript|$suffix".toByteArray(Charsets.UTF_8)))
        }
        assertEquals(mac("server"), challenge.getJSONObject("payload").getString("server_proof"))
        client.send(v2Message(V2MessageType.JOIN_PROOF, UUID.randomUUID().toString(), session,
            payload = JSONObject().put("proof", mac("client")).put("pin", pin)).toString())
        val accepted = client.expect(V2MessageType.JOIN_ACCEPTED)
        client.expect(V2MessageType.SESSION_SNAPSHOT)
        assertTrue(accepted.getJSONObject("payload").getString("sealed_credential").isNotEmpty())
        return accepted.getString("participant_id")
    }

    private class CapacityMembers : V2MemberRepository {
        val records = LinkedHashMap<String, V2Member>()
        val expired = LinkedHashSet<String>()
        var id: String? = null
        var access: V2SharedAccess? = null
        override fun sessionId() = id
        override fun saveSession(id: String) { this.id = id }
        override fun members() = records.values.toList()
        override fun saveMember(member: V2Member) { records[member.participantId] = member }
        override fun access() = access
        override fun replaceSession(access: V2SharedAccess) {
            id = access.sessionId
            this.access = access
            records.clear()
        }
        override fun updateAccess(access: V2SharedAccess) { this.access = access }
        override fun expiredSessionIds(): Set<String> = expired.toSet()
        override fun rotateExpiredSession(access: V2SharedAccess, expiredId: String) {
            require(id == expiredId)
            expired.add(expiredId)
            replaceSession(access)
        }
    }

    private data class CapacityFixture(
        val authority: V2JoinAuthority,
        val members: CapacityMembers,
        val queue: TvSharedQueue,
    )

    private fun capacityFixture(openVideoVerifier: TvKaraokeEligibility? = null,
                                allowInvites: Boolean = false,
                                driver: TvPlaybackDriver? = null): CapacityFixture {
        server.stop(1000)
        val members = CapacityMembers()
        val authority = V2JoinAuthority(tvId, members) { clock }
        assertTrue(authority.openSession())
        session = authority.sessionId
        val storage = object : TvQueuePersistence {
            var bytes: ByteArray? = null
            override fun read() = bytes?.copyOf()
            override fun write(bytes: ByteArray) { this.bytes = bytes.copyOf() }
        }
        val queue = TvSharedQueue(session, storage, openKaraoke = true,
            requireIndependentVerification = openVideoVerifier != null, now = { clock })
        val port = ServerSocket(0).use { it.localPort }
        server = Server(port, authority, authority, queue, true,
            if (driver == null) TvSharedPlayback(queue) else TvSharedPlayback(queue, driver),
            true, openVideoVerifier,
            shareInvitation = if (allowInvites) authority::invitationForSharing else null)
        server.start()
        assertTrue(server.started.await(5, TimeUnit.SECONDS))
        return CapacityFixture(authority, members, queue)
    }

    private fun joinCapacityPhones(fixture: CapacityFixture, count: Int): Pair<List<Client>, List<String>> {
        val invitation = fixture.authority.invitation()
        val secret = Base64.getUrlDecoder().decode(invitation.getString("token"))
        val invitationId = invitation.getString("invitation_id")
        val pin = fixture.authority.sharedPin()
        val phones = ArrayList<Client>()
        val ids = ArrayList<String>()
        val names = listOf("Alex", "Jamie", "Sam", "Chris", "Taylor", "Jordan",
            "Morgan", "Casey", "Riley", "AJ")
        repeat(count) { index ->
            val phone = client()
            val id = join(phone, "qr", invitationId, secret, pin)
            phones += phone
            ids += id
            phone.send(v2Message(V2MessageType.PROFILE_UPDATE, UUID.randomUUID().toString(),
                session, id, 1, 0, JSONObject().put("nickname", names[index])).toString())
            assertTrue(phone.expect(V2MessageType.COMMAND_ACK)
                .getJSONObject("payload").getBoolean("accepted"))
        }
        assertEquals(count, ids.toSet().size)
        assertEquals(count, server.hub.participantCount())
        assertEquals(names.take(count), fixture.members.members().map { it.nickname })
        return phones to ids
    }

    @Test fun connectedAndOfflinePhonesReceiveExpiredSessionConfirmation() {
        val fixture = capacityFixture()
        val (phones, ids) = joinCapacityPhones(fixture, 2)
        val expiredId = session
        clock += V2JoinAuthority.SESSION_IDLE_LIMIT_MS
        assertTrue(fixture.authority.expireAndOpenFreshSession())
        server.hub.endSession(expiredId, expired = true)
        phones.forEach { phone ->
            val event = phone.expect(V2MessageType.SESSION_EXPIRED)
            assertEquals(expiredId, event.getString("session_id"))
            assertEquals(tvId, event.getJSONObject("payload").getString("tv_id"))
        }
        assertEquals(0, server.hub.participantCount())
        assertNull(fixture.authority.find(expiredId, ids.first()))
        val offline = client()
        offline.send(v2Message(V2MessageType.AUTH_RESUME, "old-resume", expiredId,
            ids.first()).toString())
        val reply = offline.expect(V2MessageType.SESSION_EXPIRED)
        assertEquals(expiredId, reply.getString("session_id"))
        assertEquals(tvId, reply.getJSONObject("payload").getString("tv_id"))
    }

    private fun awaitEvent(phone: Client, type: V2MessageType, startNs: Long,
                           predicate: (JSONObject) -> Boolean): Long {
        val deadline = System.nanoTime() + TimeUnit.SECONDS.toNanos(5)
        while (System.nanoTime() < deadline) {
            phone.received.firstOrNull { (time, message) ->
                time >= startNs && message.optString("type") == type.name && predicate(message)
            }?.let { return it.first }
            Thread.sleep(5)
        }
        fail("No $type event matching the current authoritative state")
        error("unreachable")
    }

    private fun exerciseCapacity(count: Int) {
        val fixture = capacityFixture()
        val (phones, ids) = joinCapacityPhones(fixture, count)
        phones.forEachIndexed { index, phone ->
            phone.command(V2MessageType.SNAPSHOT_REQUEST, ids[index], 2)
            val snapshot = phone.expect(V2MessageType.SESSION_SNAPSHOT).getJSONObject("payload")
            assertEquals(count, snapshot.getJSONArray("participants").length())
            assertEquals(count, snapshot.getJSONArray("participant_profiles").length())
            assertEquals(0, snapshot.getLong("queue_revision"))
            assertEquals(0, snapshot.getLong("playback_revision"))
        }
        phones.last().closeBlocking()
        val deadline = System.nanoTime() + TimeUnit.SECONDS.toNanos(5)
        while (server.hub.participantCount() != count - 1 && System.nanoTime() < deadline)
            Thread.sleep(5)
        assertEquals(count - 1, server.hub.participantCount())
        phones.dropLast(1).forEachIndexed { index, phone ->
            phone.command(V2MessageType.SNAPSHOT_REQUEST, ids[index], 3)
            assertEquals(count - 1, phone.expect(V2MessageType.SESSION_SNAPSHOT)
                .getJSONObject("payload").getJSONArray("participants").length())
        }
        println("KOKE_CAPACITY level=$count joined=$count failed=0 remaining=${count - 1}")
    }

    @Test fun capacityTwoQrJoinedPhones() = exerciseCapacity(2)

    @Test fun twoFreshGuestsUseTvVerifiedVideoAndRemoteWithoutOwnerActivation() {
        val allowedId = "ki6GPleDNPg"
        val fixture = capacityFixture(TvKaraokeEligibility { id ->
            if (id == allowedId) TvEligibleVideo(id, "Verified Karaoke Song", "", "TV Channel")
            else null
        })
        val (phones, ids) = joinCapacityPhones(fixture, 2)
        val first = phones[0]
        first.send(v2Message(V2MessageType.QUEUE_ADD, "verified-add", session, ids[0], 2, 0,
            JSONObject().put("video_id", allowedId).put("title", "Phone forgery Karaoke")
                .put("channel", "Phone Channel")).toString())
        assertTrue(first.expect(V2MessageType.COMMAND_ACK)
            .getJSONObject("payload").getBoolean("accepted"))
        assertEquals("Verified Karaoke Song", fixture.queue.playbackRecord().current?.title)
        val second = phones[1]
        second.send(v2Message(V2MessageType.QUEUE_ADD, "unverified-add", session, ids[1], 2,
            fixture.queue.snapshot().revision, JSONObject().put("video_id", "aS2mCY0o12k")
                .put("title", "Forged Karaoke").put("channel", "Fake Channel")).toString())
        assertEquals("video_not_eligible_on_tv", second.expect(V2MessageType.COMMAND_ACK)
            .getJSONObject("payload").getString("reason"))
        second.send(v2Message(V2MessageType.STOP, "guest-stop", session, ids[1], 3,
            fixture.queue.playbackRecord().revision, JSONObject().put("target_playback_id",
                fixture.queue.playbackRecord().playbackId)).toString())
        assertTrue(second.expect(V2MessageType.COMMAND_ACK)
            .getJSONObject("payload").getBoolean("accepted"))
    }

    @Test fun sharingAndRenewingAnInvitationDoesNotDispatchPlaybackCommands() {
        val playerActions = mutableListOf<String>()
        val fixture = capacityFixture(
            openVideoVerifier = TvKaraokeEligibility { id ->
                TvEligibleVideo(id, "Fixture Karaoke Song", "", "Fixture Channel")
            },
            allowInvites = true,
            driver = TvPlaybackDriver { action, _, _, _ -> playerActions.add(action); Unit },
        )
        val (phones, ids) = joinCapacityPhones(fixture, 2)
        val host = phones[0]
        val hostId = ids[0]
        val unauthorized = client()
        unauthorized.command(V2MessageType.INVITATION_REQUEST, hostId, 2)
        unauthorized.expect(V2MessageType.JOIN_REJECTED)
        host.send(v2Message(V2MessageType.QUEUE_ADD, "invite-playback", session, hostId, 2, 0,
            JSONObject().put("video_id", "AAAAAAAAAAA")).toString())
        assertTrue(host.expect(V2MessageType.COMMAND_ACK).getJSONObject("payload").getBoolean("accepted"))
        val playbackId = fixture.queue.playbackRecord().playbackId!!
        assertTrue(server.hub.observePlayback(playbackId, "playing", 12_000L, 180_000L))
        val second = phones[1]
        second.send(v2Message(V2MessageType.QUEUE_ADD, "invite-upcoming", session, ids[1], 2,
            fixture.queue.snapshot().revision, JSONObject().put("video_id", "BBBBBBBBBBB")).toString())
        assertTrue(second.expect(V2MessageType.COMMAND_ACK).getJSONObject("payload").getBoolean("accepted"))
        val playback = server.hub.playbackSnapshot()
        val queue = server.hub.queueSnapshot()

        host.command(V2MessageType.SNAPSHOT_REQUEST, hostId, 3)
        assertTrue(host.expect(V2MessageType.SESSION_SNAPSHOT).getJSONObject("payload").getBoolean("can_invite"))
        val request = host.command(V2MessageType.INVITATION_REQUEST, hostId, 4)
        val first = host.expect(V2MessageType.INVITATION_OFFER)
        assertEquals(hostId, first.getString("participant_id"))
        val payload = first.getJSONObject("payload")
        assertEquals(request, payload.getString("request_message_id"))
        assertTrue(payload.getBoolean("accepted"))
        val original = payload.getJSONObject("invitation")
        assertEquals(fixture.authority.invitation().getString("invitation_id"), original.getString("invitation_id"))
        assertFalse(phones[1].received.any { it.second.optString("type") == "INVITATION_OFFER" })

        clock = original.getLong("expires_at_ms")
        host.command(V2MessageType.INVITATION_REQUEST, hostId, 5)
        val renewed = host.expect(V2MessageType.INVITATION_OFFER).getJSONObject("payload")
        assertTrue(renewed.getBoolean("accepted"))
        val invitation = renewed.getJSONObject("invitation")
        assertNotEquals(original.getString("invitation_id"), invitation.getString("invitation_id"))
        assertEquals(payload.getString("pin"), renewed.getString("pin"))
        val guest = client()
        val guestId = join(guest, "qr", invitation.getString("invitation_id"),
            Base64.getUrlDecoder().decode(invitation.getString("token")), renewed.getString("pin"))
        guest.command(V2MessageType.SNAPSHOT_REQUEST, guestId, 1)
        val snapshot = guest.expect(V2MessageType.SESSION_SNAPSHOT).getJSONObject("payload")
        assertEquals(playbackId, snapshot.getString("playback_id"))
        assertEquals("playing", snapshot.getString("playback_state"))
        assertEquals(12_000L, snapshot.getLong("position_ms"))
        assertEquals("BBBBBBBBBBB", snapshot.getJSONArray("upcoming").getJSONObject(0).getString("video_id"))
        assertEquals(3, server.hub.participantCount())
        assertEquals(queue, server.hub.queueSnapshot())
        assertEquals(playback, server.hub.playbackSnapshot())
        assertEquals(listOf("load"), playerActions)
    }

    @Test fun pendingAddRetryKeepsOriginalRequestAndDoesNotBlockOtherPhoneSnapshot() {
        val started = CountDownLatch(1)
        val finish = CountDownLatch(1)
        val fixture = capacityFixture(TvKaraokeEligibility { id ->
            started.countDown()
            if (!finish.await(4, TimeUnit.SECONDS)) null
            else TvEligibleVideo(id, "Verified Karaoke Song", "", "TV Channel")
        })
        val (phones, ids) = joinCapacityPhones(fixture, 2)
        val add = v2Message(V2MessageType.QUEUE_ADD, "pending-add", session, ids[0], 2, 0,
            JSONObject().put("video_id", "ki6GPleDNPg"))
        try {
            phones[0].send(add.toString())
            assertTrue(started.await(2, TimeUnit.SECONDS))
            phones[0].send(add.toString())
            phones[1].command(V2MessageType.SNAPSHOT_REQUEST, ids[1], 2)
            phones[1].expect(V2MessageType.SESSION_SNAPSHOT)
        } finally { finish.countDown() }
        assertTrue(phones[0].expect(V2MessageType.COMMAND_ACK)
            .getJSONObject("payload").getBoolean("accepted"))
        assertEquals(2, fixture.queue.snapshot().revision)
    }

    @Test fun measuredSingleWorkerVerificationBursts() {
        fun percentile(values: List<Double>, fraction: Double): Double {
            val sorted = values.sorted()
            val index = (kotlin.math.ceil(sorted.size * fraction).toInt() - 1).coerceIn(0, sorted.lastIndex)
            return sorted[index]
        }
        fun stats(values: List<Double>): String = if (values.isEmpty()) "n=0" else
            "n=${values.size} median=${"%.1f".format(values.sorted().let {
                (it[(it.size - 1) / 2] + it[it.size / 2]) / 2.0
            })}" +
                " p95=${if (values.size >= 10) "%.1f".format(percentile(values, 0.95)) else "NA"}" +
                " max=${"%.1f".format(values.maxOrNull()!!)}"
        fun ackAt(phone: Client, requestId: String): Pair<Long, JSONObject> {
            val deadline = System.nanoTime() + TimeUnit.SECONDS.toNanos(18)
            while (System.nanoTime() < deadline) {
                phone.received.firstOrNull { (_, message) ->
                    message.optString("type") == V2MessageType.COMMAND_ACK.name &&
                        message.optJSONObject("payload")?.optString("request_message_id") == requestId
                }?.let { return it }
                Thread.sleep(5)
            }
            fail("No benchmark command acknowledgement")
            error("unreachable")
        }

        for (delayMs in listOf(100L, 300L, 1_000L)) {
            for (count in listOf(1, 2, 5, 10)) {
                val starts = ConcurrentHashMap<String, Long>()
                val ends = ConcurrentHashMap<String, Long>()
                val fixture = capacityFixture(TvKaraokeEligibility { videoId ->
                    starts[videoId] = System.nanoTime()
                    Thread.sleep(delayMs)
                    ends[videoId] = System.nanoTime()
                    TvEligibleVideo(videoId, "Measured Karaoke Song", "", "Fixture Channel")
                })
                val (phones, ids) = joinCapacityPhones(fixture, count)
                val sent = LinkedHashMap<String, Long>()
                val videoIds = LinkedHashMap<String, String>()
                phones.forEachIndexed { index, phone ->
                    val requestId = "measure-${delayMs}-${count}-${index}"
                    val videoId = "V%010d".format(index + 1)
                    videoIds[requestId] = videoId
                    sent[requestId] = System.nanoTime()
                    phone.send(v2Message(V2MessageType.QUEUE_ADD, requestId,
                        session, ids[index], 2, 0,
                        JSONObject().put("video_id", videoId)
                            .put("title", "Phone-provided Karaoke Title")
                            .put("channel", "Phone Channel")).toString())
                }
                val waits = ArrayList<Double>()
                val providers = ArrayList<Double>()
                val responses = ArrayList<Double>()
                var accepted = 0
                var stale = 0
                phones.forEachIndexed { index, phone ->
                    val requestId = "measure-${delayMs}-${count}-${index}"
                    val (ackNs, ack) = ackAt(phone, requestId)
                    val payload = ack.getJSONObject("payload")
                    if (payload.getBoolean("accepted")) accepted++
                    else if (payload.getString("reason") == "stale_revision") stale++
                    else fail("Unexpected benchmark rejection: ${payload.getString("reason")}")
                    responses += (ackNs - sent.getValue(requestId)) / 1_000_000.0
                    val videoId = videoIds.getValue(requestId)
                    val start = starts[videoId]
                    val end = ends[videoId]
                    if (start != null && end != null) {
                        waits += (start - server.queueAddArrivalsNs.getValue(requestId)) / 1_000_000.0
                        providers += (end - start) / 1_000_000.0
                    }
                }
                assertEquals(count, accepted + stale)
                assertTrue(accepted >= 1)
                val committed = fixture.queue.snapshot().revision
                phones.forEachIndexed { index, phone ->
                    phone.command(V2MessageType.SNAPSHOT_REQUEST, ids[index], 3)
                    val snapshot = phone.expect(V2MessageType.SESSION_SNAPSHOT).getJSONObject("payload")
                    assertEquals(committed, snapshot.getLong("queue_revision"))
                }
                println("KOKE_VERIFY_BENCH phones=$count delay_ms=$delayMs verified=${waits.size}" +
                    " accepted=$accepted stale=$stale worker_wait_proxy_ms=[${stats(waits)}]" +
                    " provider_ms=[${stats(providers)}] response_ms=[${stats(responses)}]")
            }
        }
    }

    @Test fun slowVerificationDoesNotBlockOtherAuthenticatedOperations() {
        val started = CountDownLatch(1)
        val fixture = capacityFixture(TvKaraokeEligibility { videoId ->
            started.countDown()
            Thread.sleep(1_000)
            TvEligibleVideo(videoId, "Verified Karaoke Song", "", "Fixture Channel")
        })
        val (phones, ids) = joinCapacityPhones(fixture, 2)
        val first = phones[0]
        val other = phones[1]
        first.send(v2Message(V2MessageType.QUEUE_ADD, "slow-add", session, ids[0], 2, 0,
            JSONObject().put("video_id", "V0000000001")).toString())
        assertTrue(started.await(2, TimeUnit.SECONDS))

        fun responseMs(type: V2MessageType, requestId: String, sequence: Long,
                       revision: Long, payload: JSONObject = JSONObject()): Double {
            val sentAt = System.nanoTime()
            other.send(v2Message(type, requestId, session, ids[1], sequence, revision,
                payload).toString())
            val receivedAt = awaitEvent(other,
                if (type == V2MessageType.SNAPSHOT_REQUEST) V2MessageType.SESSION_SNAPSHOT
                else V2MessageType.COMMAND_ACK, sentAt) {
                it.getJSONObject("payload").optString("request_message_id") == requestId
            }
            return (receivedAt - sentAt) / 1_000_000.0
        }

        val snapshotMs = responseMs(V2MessageType.SNAPSHOT_REQUEST, "during-snapshot", 2, 0)
        val playbackMs = responseMs(V2MessageType.PLAY, "during-play", 3, 0)
        val removeMs = responseMs(V2MessageType.QUEUE_REMOVE, "during-remove", 4, 0,
            JSONObject().put("queue_entry_id", "missing"))
        val reorderMs = responseMs(V2MessageType.QUEUE_REORDER, "during-reorder", 5, 0)
        val reconnectStart = System.nanoTime()
        val resumed = client()
        authenticate(resumed, ids[1], fixture.authority.find(session, ids[1])!!.secret)
        val reconnectMs = (System.nanoTime() - reconnectStart) / 1_000_000.0
        assertTrue(first.expect(V2MessageType.COMMAND_ACK).getJSONObject("payload")
            .getBoolean("accepted"))
        assertEquals(2, fixture.queue.snapshot().revision)
        assertTrue("Snapshot was delayed by verification", snapshotMs < 750)
        assertTrue("Playback command was delayed by verification", playbackMs < 750)
        assertTrue("Queue remove was delayed by verification", removeMs < 750)
        assertTrue("Queue reorder was delayed by verification", reorderMs < 750)
        assertTrue("Reconnect was delayed by verification", reconnectMs < 750)
        println(("KOKE_VERIFY_UNRELATED snapshot_ms=%.1f playback_ms=%.1f " +
            "remove_ms=%.1f reorder_ms=%.1f reconnect_ms=%.1f").format(
                snapshotMs, playbackMs, removeMs, reorderMs, reconnectMs))
    }

    @Test fun failedVerificationRejectsSafelyAndTheNextSubmissionCanRetry() {
        var checks = 0
        val fixture = capacityFixture(TvKaraokeEligibility { videoId ->
            checks++
            if (checks == 1) throw IllegalStateException("mock provider failure")
            TvEligibleVideo(videoId, "Verified Karaoke Song", "", "Fixture Channel")
        })
        val (phones, ids) = joinCapacityPhones(fixture, 1)
        val phone = phones.single()
        phone.send(v2Message(V2MessageType.QUEUE_ADD, "failed-add", session, ids[0], 2, 0,
            JSONObject().put("video_id", "V0000000001")).toString())
        val failure = phone.expect(V2MessageType.COMMAND_ACK).getJSONObject("payload")
        assertFalse(failure.getBoolean("accepted"))
        assertEquals("video_not_eligible_on_tv", failure.getString("reason"))
        assertEquals(0, fixture.queue.snapshot().revision)
        phone.send(v2Message(V2MessageType.QUEUE_ADD, "retry-add", session, ids[0], 3, 0,
            JSONObject().put("video_id", "V0000000001")).toString())
        assertTrue(phone.expect(V2MessageType.COMMAND_ACK).getJSONObject("payload")
            .getBoolean("accepted"))
        assertEquals(2, checks)
    }
    @Test fun capacityFiveQrJoinedPhones() = exerciseCapacity(5)
    @Test fun capacityEightQrJoinedPhones() = exerciseCapacity(8)
    @Test fun capacityTenQrJoinedPhones() = exerciseCapacity(10)

    @Test fun thirtyTwoRawSocketsRejectTheThirtyThirdAndRecoverAfterClose() {
        val open = (1..32).map { client() }
        assertTrue(open.all { it.isOpen })
        val excess = Client().also { clients += it; it.connectBlocking(5, TimeUnit.SECONDS) }
        val deadline = System.nanoTime() + TimeUnit.SECONDS.toNanos(5)
        while (!excess.isClosed && System.nanoTime() < deadline) Thread.sleep(5)
        assertTrue("The 33rd raw socket must be closed", excess.isClosed)
        open.first().closeBlocking()
        val replacement = client()
        Thread.sleep(100)
        assertTrue("A released slot must accept a new socket", replacement.isOpen)
    }

    @Test fun oneQrAllowsSixteenJoinsThenRequiresInvitationRotation() {
        val fixture = capacityFixture()
        val invitation = fixture.authority.invitation()
        val id = invitation.getString("invitation_id")
        val secret = Base64.getUrlDecoder().decode(invitation.getString("token"))
        val pin = fixture.authority.sharedPin()
        val participants = (1..16).map { join(client(), "qr", id, secret, pin) }
        assertEquals(16, participants.toSet().size)
        assertEquals(16, server.hub.participantCount())
        val denied = client()
        denied.send(v2Message(V2MessageType.JOIN_SESSION, UUID.randomUUID().toString(), session,
            payload = JSONObject().put("method", "qr").put("invitation_id", id)
                .put("client_nonce", UUID.randomUUID().toString().replace("-", ""))).toString())
        assertEquals("invalid_or_expired_invitation", denied.expect(V2MessageType.JOIN_REJECTED)
            .getJSONObject("payload").getString("reason"))
        assertEquals(16, server.hub.participantCount())
        fixture.authority.rotate()
        val fresh = fixture.authority.invitation()
        val next = join(client(), "qr", fresh.getString("invitation_id"),
            Base64.getUrlDecoder().decode(fresh.getString("token")), pin)
        assertFalse(next in participants)
        assertEquals(17, server.hub.participantCount())
    }

    @Test fun idleSweepClosesUnresponsiveSocketsWithoutRevokingSavedMember() {
        val member = credential("phone-a")
        val active = client()
        authenticate(active, "phone-a", member.secret)
        val unauthenticated = client()
        clock += 21_000
        server.hub.expireIdle()
        val deadline = System.nanoTime() + TimeUnit.SECONDS.toNanos(5)
        while ((!active.isClosed || !unauthenticated.isClosed) &&
            System.nanoTime() < deadline) Thread.sleep(5)
        assertTrue(active.isClosed)
        assertTrue(unauthenticated.isClosed)
        assertEquals(0, server.hub.participantCount())
        val resumed = client()
        authenticate(resumed, "phone-a", member.secret)
        assertEquals(1, server.hub.participantCount())
    }

    @Test fun malformedAndOversizedWireMessagesDoNotAffectAnotherPhone() {
        val member = credential("phone-a")
        val healthy = client()
        authenticate(healthy, "phone-a", member.secret)
        val malformed = client()
        val serverSide = server.connections.last()
        // Invoke the production wire handler without starting another listener or TLS identity.
        val wire = V2SecureServer(SSLContext.getDefault(), server.hub, {}, {})
        assertEquals(8192, (wire.draft.single() as Draft_6455).maxFrameSize)
        wire.onMessage(serverSide, "{invalid-json")
        malformed.expect(V2MessageType.PROTOCOL_REJECTED)
        wire.onMessage(serverSide, JSONObject().put("protocol_version", 2)
            .put("type", "UNKNOWN_COMMAND").put("message_id", "malformed-1").toString())
        malformed.expect(V2MessageType.JOIN_REJECTED)
        wire.onMessage(serverSide, "x".repeat(8193))
        val deadline = System.nanoTime() + TimeUnit.SECONDS.toNanos(5)
        while (!malformed.isClosed && System.nanoTime() < deadline) Thread.sleep(5)
        assertTrue(malformed.isClosed)
        assertEquals(1, server.hub.participantCount())
        healthy.command(V2MessageType.HEARTBEAT, "phone-a", 1)
        healthy.expect(V2MessageType.HEARTBEAT_ACK)
    }

    @Test fun slowTransportIsDisconnectedWhileNinePhonesKeepOrderedQueueUpdates() {
        val fixture = capacityFixture()
        val (phones, ids) = joinCapacityPhones(fixture, 10)
        val slowSocket = server.connections.last() as WebSocketImpl
        val settle = System.nanoTime() + TimeUnit.SECONDS.toNanos(5)
        while (slowSocket.outQueue.isNotEmpty() && System.nanoTime() < settle) Thread.sleep(5)
        assertTrue(slowSocket.outQueue.isEmpty())
        // Simulate a transport that has stopped draining its real library queue.
        slowSocket.selectionKey.interestOps(SelectionKey.OP_READ)
        slowSocket.outQueue.add(ByteBuffer.allocate((server.outbound.maxPendingBytes * 4).toInt()))
        server.outbound.send(slowSocket, v2Message(V2MessageType.SESSION_UPDATE,
            UUID.randomUUID().toString(), session, payload = JSONObject().put("mode", "active")))
        repeat(3) { song ->
            val revision = fixture.queue.snapshot().revision
            phones[0].send(v2Message(V2MessageType.QUEUE_ADD, UUID.randomUUID().toString(),
                session, ids[0], (song + 2).toLong(), revision,
                JSONObject().put("video_id", "B%010d".format(song))
                    .put("title", "Backpressure $song Karaoke")
                    .put("channel", "Test Karaoke")).toString())
            assertTrue(phones[0].expect(V2MessageType.COMMAND_ACK)
                .getJSONObject("payload").getBoolean("accepted"))
        }
        val deadline = System.nanoTime() + TimeUnit.SECONDS.toNanos(5)
        while (!phones[9].isClosed && System.nanoTime() < deadline) Thread.sleep(5)
        assertTrue(phones[9].isClosed)
        assertEquals(1, server.outbound.backpressureDisconnects)
        assertTrue(server.outbound.peakObservedPendingBytes >= server.outbound.maxPendingBytes)
        assertTrue(server.outbound.peakAdmittedFrameBytes <= server.outbound.maxPendingBytes)
        assertEquals(9, server.hub.participantCount())
        val finalRevision = fixture.queue.snapshot().revision
        phones.take(9).forEach { phone ->
            awaitEvent(phone, V2MessageType.QUEUE_UPDATED, 0) {
                it.getJSONObject("payload").getLong("queue_revision") == finalRevision
            }
            val revisions = phone.received.mapNotNull { (_, message) ->
                if (message.optString("type") == V2MessageType.QUEUE_UPDATED.name)
                    message.getJSONObject("payload").getLong("queue_revision") else null
            }
            val updates = revisions.takeLast(3)
            assertEquals(3, updates.size)
            assertEquals(updates[0] + 1, updates[1])
            assertEquals(updates[1] + 1, updates[2])
            assertEquals(fixture.queue.snapshot().revision, updates.last())
        }
        val recovered = client()
        val saved = fixture.authority.find(session, ids[9])!!
        authenticate(recovered, ids[9], saved.secret)
        recovered.command(V2MessageType.SNAPSHOT_REQUEST, ids[9], 2)
        val snapshot = recovered.expect(V2MessageType.SESSION_SNAPSHOT).getJSONObject("payload")
        assertEquals(fixture.queue.snapshot().revision, snapshot.getLong("queue_revision"))
        assertEquals(10, snapshot.getJSONArray("participants").length())
    }

    @Test fun pendingFrameCountIsBoundedAcrossRepeatedSlowClientResumes() {
        val member = credential("phone-a")
        var phone = client()
        authenticate(phone, "phone-a", member.secret)
        repeat(3) { round ->
            val socket = server.connections.last() as WebSocketImpl
            val settle = System.nanoTime() + TimeUnit.SECONDS.toNanos(5)
            while (socket.outQueue.isNotEmpty() && System.nanoTime() < settle) Thread.sleep(5)
            assertTrue(socket.outQueue.isEmpty())
            socket.selectionKey.interestOps(SelectionKey.OP_READ)
            repeat(server.outbound.maxPendingFrames) {
                socket.outQueue.add(ByteBuffer.allocate(1))
            }
            server.outbound.send(socket, v2Message(V2MessageType.SESSION_UPDATE,
                UUID.randomUUID().toString(), session,
                payload = JSONObject().put("mode", "active")))
            val deadline = System.nanoTime() + TimeUnit.SECONDS.toNanos(5)
            while ((!phone.isClosed || server.hub.participantCount() != 0) &&
                System.nanoTime() < deadline) Thread.sleep(5)
            assertTrue(phone.isClosed)
            assertEquals(0, server.hub.participantCount())
            assertEquals(round + 1, server.outbound.backpressureDisconnects)
            socket.outQueue.clear()
            phone = client()
            authenticate(phone, "phone-a", member.secret)
            assertEquals(1, server.hub.participantCount())
        }
    }

    /** Explicit opt-in: the normal focused suite must never wait ten minutes. */
    @Test fun tenMinuteTenPhoneLoopbackSoak() {
        assumeTrue(System.getenv("KOKE_SUSTAIN_TEN_MINUTES") == "1")
        val fixture = capacityFixture()
        val (joined, ids) = joinCapacityPhones(fixture, 10)
        val phones = joined.toMutableList()
        phones.last().receiveDelayMs = 250 // Slow application-side reader.
        var slowServerSocket = server.connections.last() as WebSocketImpl
        val sequences = LongArray(10) { 1 }
        val normalBroadcastMs = ArrayList<Double>()
        val slowBroadcastMs = ArrayList<Double>()
        val reconnectMs = ArrayList<Double>()
        val runtime = Runtime.getRuntime()
        val heapStart = runtime.totalMemory() - runtime.freeMemory()
        var heapPeak = heapStart
        var additions = 0
        var removals = 0
        var advances = 0
        var reconnections = 0
        var slowRecoveries = 0
        val started = System.nanoTime()
        fun sendQueue(index: Int, type: V2MessageType, payload: JSONObject): Long {
            val before = fixture.queue.snapshot().revision
            val startNs = System.nanoTime()
            phones[index].send(v2Message(type, UUID.randomUUID().toString(), session,
                ids[index], ++sequences[index], before, payload).toString())
            val ack = phones[index].expect(V2MessageType.COMMAND_ACK).getJSONObject("payload")
            assertTrue("$type: ${ack.getString("reason")}", ack.getBoolean("accepted"))
            assertTrue(fixture.queue.snapshot().revision > before)
            return startNs
        }
        var tick = 0
        while (System.nanoTime() - started < TimeUnit.MINUTES.toNanos(10)) {
            clock = 1_000_000L + TimeUnit.NANOSECONDS.toMillis(System.nanoTime() - started)
            phones.forEachIndexed { index, phone ->
                phone.command(V2MessageType.HEARTBEAT, ids[index], ++sequences[index])
            }
            phones.forEach { it.expect(V2MessageType.HEARTBEAT_ACK) }
            server.hub.expireIdle()
            assertEquals(10, server.hub.participantCount())
            if (tick % 3 == 0) {
                val owner = (tick / 3) % 9
                val song = tick + 1
                val sent = sendQueue(owner, V2MessageType.QUEUE_ADD,
                    JSONObject().put("video_id", "S%010d".format(song))
                        .put("title", "Soak $song Karaoke").put("channel", "Test Karaoke"))
                additions++
                val revision = fixture.queue.snapshot().revision
                phones.forEachIndexed { index, receiver ->
                    val arrived = awaitEvent(receiver, V2MessageType.QUEUE_UPDATED, sent) {
                        it.getJSONObject("payload").getLong("queue_revision") == revision
                    }
                    val elapsed = (arrived - sent) / 1_000_000.0
                    if (index == 9) slowBroadcastMs += elapsed else normalBroadcastMs += elapsed
                }
                val upcoming = fixture.queue.snapshot().entries
                if (upcoming.isNotEmpty() && tick % 12 == 0) {
                    val playbackId = server.hub.playbackSnapshot()!!.playbackId!!
                    assertTrue(server.hub.observePlayback(playbackId, "playing", 1000, 10000))
                    assertTrue(server.hub.observePlayback(playbackId, "ended", 10000, 10000))
                    assertFalse(server.hub.observePlayback(playbackId, "ended", 10000, 10000))
                    advances++
                } else if (upcoming.isNotEmpty()) {
                    sendQueue(owner, V2MessageType.QUEUE_REMOVE,
                        JSONObject().put("queue_entry_id", upcoming.last().id))
                    removals++
                }
            }
            if (tick > 0 && tick % 12 == 0) {
                val index = (tick / 12) % 9
                phones[index].closeBlocking()
                val closeDeadline = System.nanoTime() + TimeUnit.SECONDS.toNanos(5)
                while (server.hub.participantCount() != 9 && System.nanoTime() < closeDeadline)
                    Thread.sleep(5)
                assertEquals(9, server.hub.participantCount())
                val other = (index + 1) % 9
                val temporary = "T%010d".format(tick)
                sendQueue(other, V2MessageType.QUEUE_ADD,
                    JSONObject().put("video_id", temporary)
                        .put("title", "Temporary Karaoke").put("channel", "Test Karaoke"))
                val missedRevision = fixture.queue.snapshot().revision
                val credential = fixture.authority.find(session, ids[index])!!
                val resumeStart = System.nanoTime()
                val replacement = client()
                authenticate(replacement, ids[index], credential.secret)
                val arrived = awaitEvent(replacement, V2MessageType.SESSION_SNAPSHOT, resumeStart) {
                    it.getJSONObject("payload").getLong("queue_revision") == missedRevision
                }
                reconnectMs += (arrived - resumeStart) / 1_000_000.0
                phones[index] = replacement
                assertEquals(10, server.hub.participantCount())
                val temporaryEntry = fixture.queue.snapshot().entries.first { it.videoId == temporary }
                sendQueue(other, V2MessageType.QUEUE_REMOVE,
                    JSONObject().put("queue_entry_id", temporaryEntry.id))
                removals++
                reconnections++
            }
            if (tick == 60) {
                // Force one real transport-queue overload without changing the protocol.
                slowServerSocket.selectionKey.interestOps(SelectionKey.OP_READ)
                slowServerSocket.outQueue.add(ByteBuffer.allocate(
                    (server.outbound.maxPendingBytes * 4).toInt()))
                server.outbound.send(slowServerSocket, v2Message(V2MessageType.SESSION_UPDATE,
                    UUID.randomUUID().toString(), session,
                    payload = JSONObject().put("mode", "active")))
                val closeDeadline = System.nanoTime() + TimeUnit.SECONDS.toNanos(5)
                while ((!phones[9].isClosed || server.hub.participantCount() != 9) &&
                    System.nanoTime() < closeDeadline) Thread.sleep(5)
                assertTrue(phones[9].isClosed)
                assertEquals(9, server.hub.participantCount())
                slowServerSocket.outQueue.clear() // The test retains old sockets for teardown.
                val saved = fixture.authority.find(session, ids[9])!!
                val resumeStart = System.nanoTime()
                val replacement = client()
                authenticate(replacement, ids[9], saved.secret)
                val arrived = awaitEvent(replacement, V2MessageType.SESSION_SNAPSHOT, resumeStart) {
                    it.getJSONObject("payload").getLong("queue_revision") ==
                        fixture.queue.snapshot().revision
                }
                reconnectMs += (arrived - resumeStart) / 1_000_000.0
                replacement.receiveDelayMs = 250
                phones[9] = replacement
                slowServerSocket = server.connections.last() as WebSocketImpl
                slowRecoveries++
                assertEquals(10, server.hub.participantCount())
            }
            if (tick % 6 == 0) {
                val state = fixture.queue.snapshot()
                val current = fixture.queue.playbackRecord().current?.id
                phones.forEachIndexed { index, phone ->
                    phone.command(V2MessageType.SNAPSHOT_REQUEST, ids[index], ++sequences[index])
                    val payload = phone.expect(V2MessageType.SESSION_SNAPSHOT).getJSONObject("payload")
                    assertEquals(state.revision, payload.getLong("queue_revision"))
                    assertEquals(state.entries.size, payload.getJSONArray("upcoming").length())
                    assertEquals(current, payload.optJSONObject("current")?.optString("queue_entry_id"))
                    assertEquals(10, payload.getJSONArray("participants").length())
                }
            }
            heapPeak = maxOf(heapPeak, runtime.totalMemory() - runtime.freeMemory())
            phones.forEach { it.received.clear() }
            tick++
            val remaining = started + TimeUnit.SECONDS.toNanos(tick * 5L) - System.nanoTime()
            if (remaining > 0) Thread.sleep(TimeUnit.NANOSECONDS.toMillis(remaining))
        }
        fun percentile(values: List<Double>, fraction: Double): String {
            val ordered = values.sorted()
            return "%.2f".format(ordered[((ordered.size - 1) * fraction).toInt()])
        }
        val heapEnd = runtime.totalMemory() - runtime.freeMemory()
        println("KOKE_SOAK elapsed_s=${TimeUnit.NANOSECONDS.toSeconds(System.nanoTime() - started)} " +
            "phones=10 additions=$additions removals=$removals advances=$advances " +
            "reconnections=$reconnections slow_recoveries=$slowRecoveries " +
            "backpressure_disconnects=${server.outbound.backpressureDisconnects} " +
            "peak_admitted_frame_bytes=${server.outbound.peakAdmittedFrameBytes} " +
            "peak_pending_frames=${server.outbound.peakObservedPendingFrames} " +
            "queue_broadcast_normal_p50_ms=${percentile(normalBroadcastMs, 0.50)} " +
            "queue_broadcast_normal_p95_ms=${percentile(normalBroadcastMs, 0.95)} " +
            "queue_broadcast_slow_p95_ms=${percentile(slowBroadcastMs, 0.95)} " +
            "resume_p95_ms=${percentile(reconnectMs, 0.95)} " +
            "jvm_heap_start_bytes=$heapStart jvm_heap_peak_bytes=$heapPeak " +
            "jvm_heap_end_bytes=$heapEnd")
    }

    @Test fun tenPhonesConcurrentAddsConvergeAndRespectOwnershipAndCapacity() {
        val fixture = capacityFixture()
        val (phones, ids) = joinCapacityPhones(fixture, 10)
        val sequences = LongArray(10) { 1 }
        val syncMs = ArrayList<Double>()
        var accepted = 0
        var queueFull = 0
        var stale = 0
        fun add(index: Int, song: Int, revision: Long, startNs: Long): JSONObject {
            val requestId = UUID.randomUUID().toString()
            phones[index].send(v2Message(V2MessageType.QUEUE_ADD, requestId,
                session, ids[index], ++sequences[index], revision,
                JSONObject().put("video_id", "V%010d".format(song))
                    .put("title", "Song $song Karaoke").put("channel", "Test Karaoke"))
                .toString())
            val ack = phones[index].expect(V2MessageType.COMMAND_ACK).getJSONObject("payload")
            assertEquals(requestId, ack.getString("request_message_id"))
            if (ack.getBoolean("accepted")) {
                accepted++
                val committed = fixture.queue.snapshot().revision
                phones.forEach { receiver ->
                    val arrived = awaitEvent(receiver, V2MessageType.QUEUE_UPDATED, startNs) {
                        it.getJSONObject("payload").getLong("queue_revision") >= committed
                    }
                    syncMs += (arrived - startNs) / 1_000_000.0
                }
            } else when (ack.getString("reason")) {
                "queue_full" -> queueFull++
                "stale_revision" -> stale++
                else -> fail("Unexpected queue rejection: ${ack.getString("reason")}")
            }
            return ack
        }
        repeat(5) { round ->
            val revision = fixture.queue.snapshot().revision
            val gate = CountDownLatch(1)
            val startNs = System.nanoTime()
            val threads = phones.indices.map { index -> Thread {
                gate.await()
                val song = round * 10 + index
                val requestId = UUID.randomUUID().toString()
                phones[index].send(v2Message(V2MessageType.QUEUE_ADD, requestId,
                    session, ids[index], ++sequences[index], revision,
                    JSONObject().put("video_id", "V%010d".format(song))
                        .put("title", "Song $song Karaoke").put("channel", "Test Karaoke"))
                    .toString())
            }.also { it.start() } }
            gate.countDown()
            threads.forEach { it.join(5000); assertFalse(it.isAlive) }
            val retry = ArrayList<Int>()
            phones.forEachIndexed { index, phone ->
                val ack = phone.expect(V2MessageType.COMMAND_ACK).getJSONObject("payload")
                if (ack.getBoolean("accepted")) accepted++
                else when (ack.getString("reason")) {
                    "stale_revision" -> { stale++; retry += index }
                    "queue_full" -> queueFull++
                    else -> fail("Unexpected burst rejection: ${ack.getString("reason")}")
                }
            }
            if (fixture.queue.snapshot().revision != revision) {
                val burstRevision = fixture.queue.snapshot().revision
                phones.forEach { receiver ->
                    val arrived = awaitEvent(receiver, V2MessageType.QUEUE_UPDATED, startNs) {
                        it.getJSONObject("payload").getLong("queue_revision") == burstRevision
                    }
                    syncMs += (arrived - startNs) / 1_000_000.0
                }
            }
            retry.forEach { index ->
                val song = round * 10 + index
                add(index, song, fixture.queue.snapshot().revision, System.nanoTime())
            }
            val currentRevision = fixture.queue.snapshot().revision
            if (currentRevision != revision) {
                phones.forEach { phone ->
                    awaitEvent(phone, V2MessageType.QUEUE_UPDATED, startNs) {
                        it.getJSONObject("payload").getLong("queue_revision") == currentRevision
                    }
                }
            }
        }
        val snapshot = fixture.queue.snapshot()
        assertEquals(31, accepted) // One TV current song plus 30 upcoming songs.
        assertEquals(19, queueFull)
        assertTrue(stale > 0)
        assertEquals(30, snapshot.entries.size)
        assertNotNull(fixture.queue.playbackRecord().current)
        val all = listOf(fixture.queue.playbackRecord().current!!) + snapshot.entries
        assertEquals(31, all.map { it.videoId }.toSet().size)
        all.forEach { entry ->
            val owner = ids.indexOf(entry.addedById)
            assertTrue(owner >= 0)
            assertEquals(fixture.members.members()[owner].nickname, entry.singerName)
        }
        phones.forEachIndexed { index, phone ->
            phone.command(V2MessageType.SNAPSHOT_REQUEST, ids[index], ++sequences[index])
            val state = phone.expect(V2MessageType.SESSION_SNAPSHOT).getJSONObject("payload")
            assertEquals(snapshot.revision, state.getLong("queue_revision"))
            assertEquals(30, state.getJSONArray("upcoming").length())
            assertEquals(10, state.getJSONArray("participants").length())
        }
        val foreign = snapshot.entries.first { it.addedById != ids[0] }
        phones[0].send(v2Message(V2MessageType.QUEUE_REMOVE, UUID.randomUUID().toString(),
            session, ids[0], ++sequences[0], snapshot.revision,
            JSONObject().put("queue_entry_id", foreign.id)).toString())
        assertEquals("not_request_owner", phones[0].expect(V2MessageType.COMMAND_ACK)
            .getJSONObject("payload").getString("reason"))
        assertEquals(30, fixture.queue.snapshot().entries.size)
        val sorted = syncMs.sorted()
        fun percentile(p: Double) = sorted[((sorted.size - 1) * p).toInt()]
        println("KOKE_LOAD phones=10 logical_adds=50 accepted=$accepted queue_full=$queueFull " +
            "stale_attempts=$stale upcoming=30 duplicate_entries=0 " +
            "broadcast_ms_p50=${"%.2f".format(percentile(0.50))} " +
            "broadcast_ms_p95=${"%.2f".format(percentile(0.95))}")
    }

    @Test fun tenPhonesThreeReconnectionsRecoverMissedQueueAndRejectExpiredInvitation() {
        val fixture = capacityFixture()
        val (phones, ids) = joinCapacityPhones(fixture, 10)
        fun add(index: Int, sequence: Long) {
            val revision = fixture.queue.snapshot().revision
            phones[index].send(v2Message(V2MessageType.QUEUE_ADD, UUID.randomUUID().toString(),
                session, ids[index], sequence, revision,
                JSONObject().put("video_id", "R%010d".format(sequence + index * 100))
                    .put("title", "Recovery Karaoke").put("channel", "Test Karaoke"))
                .toString())
            assertTrue(phones[index].expect(V2MessageType.COMMAND_ACK)
                .getJSONObject("payload").getBoolean("accepted"))
        }
        add(1, 2)
        val offline = listOf(0, 4, 9)
        offline.map { phones[it] }.map { phone -> Thread { phone.closeBlocking() }.also { it.start() } }
            .forEach { it.join(5000); assertFalse(it.isAlive) }
        val deadline = System.nanoTime() + TimeUnit.SECONDS.toNanos(5)
        while (server.hub.participantCount() != 7 && System.nanoTime() < deadline)
            Thread.sleep(5)
        assertEquals(7, server.hub.participantCount())
        add(1, 3) // Queue update missed by the three disconnected phones.
        val revision = fixture.queue.snapshot().revision
        val reconnectMs = ArrayList<Double>()
        offline.forEach { index ->
            val member = fixture.authority.find(session, ids[index])!!
            val startNs = System.nanoTime()
            val replacement = client()
            authenticate(replacement, ids[index], member.secret)
            val arrived = awaitEvent(replacement, V2MessageType.SESSION_SNAPSHOT, startNs) {
                val payload = it.getJSONObject("payload")
                payload.getLong("queue_revision") == revision &&
                    payload.getJSONArray("upcoming").length() == 1
            }
            reconnectMs += (arrived - startNs) / 1_000_000.0
        }
        assertEquals(10, server.hub.participantCount())
        assertEquals(10, server.hub.connectedParticipantIds().toSet().size)
        val invitation = fixture.authority.invitation()
        clock += V2JoinAuthority.INVITATION_LIFETIME_MS + 1
        val stale = client()
        stale.send(v2Message(V2MessageType.JOIN_SESSION, UUID.randomUUID().toString(), session,
            payload = JSONObject().put("method", "qr")
                .put("invitation_id", invitation.getString("invitation_id"))
                .put("client_nonce", UUID.randomUUID().toString().replace("-", ""))).toString())
        stale.expect(V2MessageType.JOIN_REJECTED)
        assertEquals(10, server.hub.participantCount())
        val impersonator = client()
        impersonator.send(v2Message(V2MessageType.AUTH_RESUME, UUID.randomUUID().toString(),
            session, ids[0]).toString())
        impersonator.expect(V2MessageType.AUTH_CHALLENGE)
        impersonator.send(v2Message(V2MessageType.AUTH_PROOF, UUID.randomUUID().toString(),
            session, ids[0], payload = JSONObject().put("proof", "invalid-proof")).toString())
        impersonator.expect(V2MessageType.JOIN_REJECTED)
        assertEquals(10, server.hub.participantCount())
        println("KOKE_RECONNECT phones=10 offline=3 restored=3 missed_queue_recovered=true " +
            "reconnect_ms_min=${"%.2f".format(reconnectMs.min())} " +
            "reconnect_ms_max=${"%.2f".format(reconnectMs.max())} " +
            "expired_invitation=rejected impersonation=rejected")
    }

    @Test fun simultaneousAddReorderAndOwnRemoveSerializeWithoutLostUpdates() {
        val fixture = capacityFixture()
        val (phones, ids) = joinCapacityPhones(fixture, 5)
        val sequences = LongArray(5) { 1 }
        fun send(index: Int, type: V2MessageType, payload: JSONObject,
                 revision: Long = fixture.queue.snapshot().revision): JSONObject {
            phones[index].send(v2Message(type, UUID.randomUUID().toString(),
                session, ids[index], ++sequences[index], revision, payload).toString())
            return phones[index].expect(V2MessageType.COMMAND_ACK).getJSONObject("payload")
        }
        fun add(index: Int, song: Int) = send(index, V2MessageType.QUEUE_ADD,
            JSONObject().put("video_id", "C%010d".format(song))
                .put("title", "Song $song Karaoke").put("channel", "Test Karaoke"))
        assertTrue(add(0, 0).getBoolean("accepted")) // Becomes current.
        assertTrue(add(1, 1).getBoolean("accepted"))
        assertTrue(add(2, 2).getBoolean("accepted"))
        assertTrue(add(0, 3).getBoolean("accepted"))
        val owned = fixture.queue.snapshot().entries.first { it.addedById == ids[1] }.id
        val before = fixture.queue.snapshot()
        fun reorderPayload() = JSONObject().put("queue_entry_ids", org.json.JSONArray().also { array ->
            fixture.queue.snapshot().entries.reversed().forEach { array.put(it.id) }
        })
        val commands = listOf(
            Triple(3, V2MessageType.QUEUE_ADD,
                JSONObject().put("video_id", "C%010d".format(4))
                    .put("title", "Song 4 Karaoke").put("channel", "Test Karaoke")),
            Triple(4, V2MessageType.QUEUE_REORDER, reorderPayload()),
            Triple(1, V2MessageType.QUEUE_REMOVE, JSONObject().put("queue_entry_id", owned)),
        )
        val gate = CountDownLatch(1)
        val threads = commands.map { (index, type, payload) -> Thread {
            gate.await()
            phones[index].send(v2Message(type, UUID.randomUUID().toString(),
                session, ids[index], ++sequences[index], before.revision, payload).toString())
        }.also { it.start() } }
        gate.countDown()
        threads.forEach { it.join(5000); assertFalse(it.isAlive) }
        val initialAcks = commands.map { (index, _, _) ->
            phones[index].expect(V2MessageType.COMMAND_ACK).getJSONObject("payload")
        }
        assertEquals(1, initialAcks.count { it.getBoolean("accepted") })
        commands.forEachIndexed { offset, (index, type, payload) ->
            if (!initialAcks[offset].getBoolean("accepted")) {
                assertEquals("stale_revision", initialAcks[offset].getString("reason"))
                val freshPayload = if (type == V2MessageType.QUEUE_REORDER) reorderPayload() else payload
                assertTrue(send(index, type, freshPayload).getBoolean("accepted"))
            }
        }
        val after = fixture.queue.snapshot()
        assertEquals(before.revision + 3, after.revision)
        assertEquals(3, after.entries.size)
        assertFalse(after.entries.any { it.id == owned })
        assertTrue(after.entries.any { it.videoId == "C%010d".format(4) })
        assertEquals(3, after.entries.map { it.id }.toSet().size)
        phones.forEachIndexed { index, phone ->
            phone.command(V2MessageType.SNAPSHOT_REQUEST, ids[index], ++sequences[index])
            val payload = phone.expect(V2MessageType.SESSION_SNAPSHOT).getJSONObject("payload")
            assertEquals(after.revision, payload.getLong("queue_revision"))
            assertEquals(after.entries.map { it.id }, (0 until payload.getJSONArray("upcoming").length())
                .map { payload.getJSONArray("upcoming").getJSONObject(it).getString("queue_entry_id") })
        }
        println("KOKE_OVERLAP phones=5 operations=add,reorder,own_remove " +
            "initially_accepted=1 stale_retried=2 final_upcoming=3 converged=5")
    }

    @Test fun queueSingerComesFromAuthenticatedMemberAndLaterAddsUseUpdatedNickname() {
        runCatching { server.stop(1000) }
        val records = LinkedHashMap<String, V2Member>()
        val members = object : V2MemberRepository {
            var id: String? = null
            var access: V2SharedAccess? = null
            override fun sessionId() = id
            override fun saveSession(id: String) { this.id = id }
            override fun members() = records.values.toList()
            override fun saveMember(member: V2Member) { records[member.participantId] = member }
            override fun access() = access
            override fun replaceSession(access: V2SharedAccess) {
                id = access.sessionId
                this.access = access
                records.clear()
            }
            override fun updateAccess(access: V2SharedAccess) { this.access = access }
        }
        val authority = V2JoinAuthority(tvId, members) { clock }
        assertTrue(authority.openSession())
        session = authority.sessionId
        fun member(id: String): V2Member = V2Member(
            session, id, ByteArray(32) { (it + id.length).toByte() },
            clock, clock, clock + 60_000)
        val a = member("phone-a"); val b = member("phone-b")
        members.saveMember(a); members.saveMember(b)
        val persistence = object : TvQueuePersistence {
            var bytes: ByteArray? = null
            override fun read() = bytes?.copyOf()
            override fun write(bytes: ByteArray) { this.bytes = bytes.copyOf() }
        }
        val ids = listOf("ki6GPleDNPg", "aS2mCY0o12k", "gKQSNuRQZJ0")
        val queue = TvSharedQueue(session, persistence,
            TvKaraokeEligibility { id -> if (id in ids)
                TvEligibleVideo(id, "Karaoke $id", "Artist", "Channel") else null })
        val port = ServerSocket(0).use { it.localPort }
        server = Server(port, authority, authority, queue, true,
            TvSharedPlayback(queue), true)
        server.start()
        assertTrue(server.started.await(5, TimeUnit.SECONDS))
        val ca = client(); authenticate(ca, a.participantId, a.secret)
        val cb = client(); authenticate(cb, b.participantId, b.secret)
        ca.expect(V2MessageType.PARTICIPANT_CONNECTED)
        fun send(client: Client, type: V2MessageType, participant: String,
                 sequence: Long, revision: Long, payload: JSONObject): JSONObject {
            client.send(v2Message(type, UUID.randomUUID().toString(),
                session, participant, sequence, revision, payload).toString())
            return client.expect(V2MessageType.COMMAND_ACK).getJSONObject("payload")
        }
        assertEquals("nickname_required", send(ca, V2MessageType.QUEUE_ADD, a.participantId,
            1, 0, JSONObject().put("video_id", ids[0])).getString("reason"))
        assertTrue(queue.snapshot().entries.isEmpty())
        assertTrue(send(ca, V2MessageType.PROFILE_UPDATE, a.participantId,
            2, 0, JSONObject().put("nickname", "AJ")).getBoolean("accepted"))
        ca.expect(V2MessageType.SESSION_UPDATE); cb.expect(V2MessageType.SESSION_UPDATE)
        assertTrue(send(cb, V2MessageType.PROFILE_UPDATE, b.participantId,
            1, 0, JSONObject().put("nickname", "Jamie")).getBoolean("accepted"))
        ca.expect(V2MessageType.SESSION_UPDATE); cb.expect(V2MessageType.SESSION_UPDATE)
        assertTrue(send(ca, V2MessageType.QUEUE_ADD, a.participantId,
            3, 0, JSONObject().put("video_id", ids[0])
                .put("singer_name", "Fake singer")).getBoolean("accepted"))
        ca.expect(V2MessageType.QUEUE_UPDATED); cb.expect(V2MessageType.QUEUE_UPDATED)
        ca.expect(V2MessageType.PLAYBACK_STATE); cb.expect(V2MessageType.PLAYBACK_STATE)
        assertEquals("AJ", queue.playbackRecord().current!!.singerName)
        assertEquals(a.participantId, queue.playbackRecord().current!!.addedById)
        assertTrue(send(cb, V2MessageType.QUEUE_ADD, b.participantId,
            2, 2, JSONObject().put("video_id", ids[1])
                .put("singer_name", "AJ")).getBoolean("accepted"))
        ca.expect(V2MessageType.QUEUE_UPDATED); cb.expect(V2MessageType.QUEUE_UPDATED)
        assertEquals("Jamie", queue.snapshot().entries.single().singerName)
        assertTrue(send(ca, V2MessageType.PROFILE_UPDATE, a.participantId,
            4, 0, JSONObject().put("nickname", "Alex")).getBoolean("accepted"))
        ca.expect(V2MessageType.SESSION_UPDATE); cb.expect(V2MessageType.SESSION_UPDATE)
        assertTrue(send(ca, V2MessageType.QUEUE_ADD, a.participantId,
            5, 3, JSONObject().put("video_id", ids[2])).getBoolean("accepted"))
        ca.expect(V2MessageType.QUEUE_UPDATED); cb.expect(V2MessageType.QUEUE_UPDATED)
        assertEquals(listOf("Jamie", "Alex"), queue.snapshot().entries.map { it.singerName })
        assertEquals("AJ", queue.playbackRecord().current!!.singerName)
    }

    @Test fun threeIndependentlyJoinedParticipantsAndIndividualLeaveAndRevocation() {
        runCatching { server.stop(1000) }
        class MemoryMembers : V2MemberRepository {
            val records = LinkedHashMap<String, V2Member>()
            var id: String? = null
            var access: V2SharedAccess? = null
            override fun sessionId() = id
            override fun saveSession(id: String) { this.id = id }
            override fun members() = records.values.toList()
            override fun saveMember(member: V2Member) { records[member.participantId] = member }
            override fun access() = access
            override fun replaceSession(access: V2SharedAccess) {
                id = access.sessionId
                this.access = access
                records.clear()
            }
            override fun updateAccess(access: V2SharedAccess) { this.access = access }
        }
        val store = MemoryMembers()
        val authority = V2JoinAuthority(tvId, store) { clock }
        assertTrue(authority.openSession())
        session = authority.sessionId
        val port = ServerSocket(0).use { it.localPort }
        server = Server(port, authority, authority)
        server.start()
        assertTrue(server.started.await(5, TimeUnit.SECONDS))
        val invitation = authority.invitation()
        val qr = Base64.getUrlDecoder().decode(invitation.getString("token"))
        val pin = authority.sharedPin()
        val ca = client()
        val a = join(ca, "qr", invitation.getString("invitation_id"), qr, pin)
        val cb = client()
        val b = join(cb, "qr", invitation.getString("invitation_id"), qr, pin)
        assertEquals(b, ca.expect(V2MessageType.PARTICIPANT_CONNECTED)
            .getJSONObject("payload").getString("participant_id"))
        val cc = client()
        val c = join(cc, "qr", invitation.getString("invitation_id"), qr, pin)
        ca.expect(V2MessageType.PARTICIPANT_CONNECTED)
        cb.expect(V2MessageType.PARTICIPANT_CONNECTED)
        assertEquals(3, setOf(a, b, c).size)
        assertEquals(3, store.records.values.map { Base64.getEncoder().encodeToString(it.secret) }.toSet().size)
        assertEquals(3, server.hub.participantCount())
        assertEquals(listOf(a, b, c).sorted(), server.hub.connectedParticipantIds())
        ca.send(v2Message(V2MessageType.PROFILE_UPDATE, UUID.randomUUID().toString(),
            session, a, 1, 0, JSONObject().put("nickname", "Alex")).toString())
        assertTrue(ca.expect(V2MessageType.COMMAND_ACK).getJSONObject("payload").getBoolean("accepted"))
        val profileUpdate = cb.expect(V2MessageType.SESSION_UPDATE).getJSONObject("payload")
        assertEquals("Alex", profileUpdate.getJSONArray("participant_profiles")
            .getJSONObject(0).getString("nickname"))
        ca.expect(V2MessageType.SESSION_UPDATE)
        cc.expect(V2MessageType.SESSION_UPDATE)
        cb.send(v2Message(V2MessageType.PROFILE_UPDATE, UUID.randomUUID().toString(),
            session, b, 1, 0, JSONObject().put("nickname", "alex")).toString())
        assertEquals("nickname_in_use", cb.expect(V2MessageType.COMMAND_ACK)
            .getJSONObject("payload").getString("reason"))
        cb.command(V2MessageType.LEAVE_SESSION, b, 2)
        assertTrue(cb.expect(V2MessageType.COMMAND_ACK).getJSONObject("payload").getBoolean("accepted"))
        ca.expect(V2MessageType.PARTICIPANT_LEFT)
        cc.expect(V2MessageType.PARTICIPANT_LEFT)
        assertTrue(authority.find(session, b)!!.revoked)
        assertEquals(2, server.hub.participantCount())
        assertEquals(listOf(a, c).sorted(), server.hub.connectedParticipantIds())
        assertTrue(server.hub.revoke(session, c))
        val revokedOnline = cc.expect(V2MessageType.PARTICIPANT_REVOKED)
        assertEquals(tvId, revokedOnline.getJSONObject("payload").getString("tv_id"))
        assertEquals(c, revokedOnline.getString("participant_id"))
        ca.expect(V2MessageType.PARTICIPANT_REVOKED)
        assertFalse(server.hub.revoke(session, c)) // Double activation cannot revoke twice.
        val revokedOffline = client()
        revokedOffline.send(v2Message(V2MessageType.AUTH_RESUME, "revoked-resume",
            session, b).toString())
        val offlineReply = revokedOffline.expect(V2MessageType.PARTICIPANT_REVOKED)
        assertEquals(tvId, offlineReply.getJSONObject("payload").getString("tv_id"))
        assertEquals(b, offlineReply.getString("participant_id"))
        assertTrue(V2JoinAuthority(tvId, store) { clock }
            .find(session, b)!!.revoked)
        assertEquals(1, server.hub.participantCount())
        val anonymous = client()
        anonymous.send(v2Message(V2MessageType.PARTICIPANT_REVOKED,
            "forged-revoke", session, a).toString())
        anonymous.expect(V2MessageType.JOIN_REJECTED)
        assertFalse(authority.find(session, a)!!.revoked)
        ca.command(V2MessageType.HEARTBEAT, a, 2)
        ca.expect(V2MessageType.HEARTBEAT_ACK)
        assertTrue(authority.closeSession())
        server.hub.endSession(session)
        ca.expect(V2MessageType.SESSION_ENDED)
        val oldSession = session
        assertTrue(authority.openSession())
        assertNotEquals(oldSession, authority.sessionId)
        val stale = client()
        stale.send(v2Message(V2MessageType.AUTH_RESUME, UUID.randomUUID().toString(),
            oldSession, a).toString())
        assertEquals("invalid_credentials", stale.expect(V2MessageType.JOIN_REJECTED)
            .getJSONObject("payload").getString("reason"))
    }

    @Test fun twoAuthenticatedClientsReceiveTheSameCommittedQueueUpdate() {
        runCatching { server.stop(1000) }
        val memory = object : TvQueuePersistence {
            var bytes: ByteArray? = null
            override fun read() = bytes?.copyOf()
            override fun write(bytes: ByteArray) { this.bytes = bytes.copyOf() }
        }
        val eligible = TvKaraokeEligibility { id ->
            if (id in setOf("ki6GPleDNPg", "aS2mCY0o12k"))
                TvEligibleVideo(id, "Reviewed $id", "Artist", "Karaoke channel") else null
        }
        val queue = TvSharedQueue(session, memory, eligible) { clock }
        val actions = mutableListOf<String>()
        val port = ServerSocket(0).use { it.localPort }
        server = Server(port, V2CredentialProvider { s, p -> secrets[p]?.takeIf { it.sessionId == s } },
            queue = queue, queueWritesEnabled = true,
            playback = TvSharedPlayback(queue, TvPlaybackDriver { action, _, _, _ -> actions += action }),
            playbackWritesEnabled = true)
        server.start()
        assertTrue(server.started.await(5, TimeUnit.SECONDS))
        val a = credential("phone-a"); val b = credential("phone-b")
        val ca = client(); val auth = authenticate(ca, "phone-a", a.secret)
        assertEquals("tv_authoritative", auth.getJSONObject("payload").getString("mode"))
        val cb = client(); authenticate(cb, "phone-b", b.secret)
        ca.expect(V2MessageType.PARTICIPANT_CONNECTED)
        val firstId = UUID.randomUUID().toString()
        ca.send(v2Message(V2MessageType.QUEUE_ADD, firstId, session, "phone-a", 1, 0,
            JSONObject().put("video_id", "ki6GPleDNPg").put("approved", true)).toString())
        assertTrue(ca.expect(V2MessageType.COMMAND_ACK).getJSONObject("payload").getBoolean("accepted"))
        val firstA = ca.expect(V2MessageType.QUEUE_UPDATED).getJSONObject("payload")
        val firstB = cb.expect(V2MessageType.QUEUE_UPDATED).getJSONObject("payload")
        assertEquals(firstA.toString(), firstB.toString())
        assertEquals(2, firstA.getLong("queue_revision"))
        assertEquals(0, firstA.getJSONArray("upcoming").length())
        val playingA = ca.expect(V2MessageType.PLAYBACK_STATE).getJSONObject("payload")
        val playingB = cb.expect(V2MessageType.PLAYBACK_STATE).getJSONObject("payload")
        assertEquals(playingA.toString(), playingB.toString())
        assertEquals("loading", playingA.getString("status"))
        assertEquals("ki6GPleDNPg", playingA.getJSONObject("current").getString("video_id"))
        ca.send(v2Message(V2MessageType.QUEUE_ADD, firstId, session, "phone-a", 1, 0,
            JSONObject().put("video_id", "ki6GPleDNPg")).toString())
        assertEquals("duplicate_command", ca.expect(V2MessageType.COMMAND_ACK)
            .getJSONObject("payload").getString("reason"))
        cb.send(v2Message(V2MessageType.QUEUE_ADD, UUID.randomUUID().toString(), session,
            "phone-b", 1, 2, JSONObject().put("video_id", "aS2mCY0o12k")).toString())
        assertTrue(cb.expect(V2MessageType.COMMAND_ACK).getJSONObject("payload").getBoolean("accepted"))
        val secondA = ca.expect(V2MessageType.QUEUE_UPDATED).getJSONObject("payload")
        val secondB = cb.expect(V2MessageType.QUEUE_UPDATED).getJSONObject("payload")
        assertEquals(secondA.toString(), secondB.toString())
        assertEquals(1, secondA.getJSONArray("upcoming").length())
        assertEquals(3, queue.snapshot().revision)
        assertEquals(listOf("load"), actions)
        ca.send(v2Message(V2MessageType.QUEUE_ADD, UUID.randomUUID().toString(), session,
            "phone-a", 2, 3, JSONObject().put("video_id", "M7lc1UVf-VE")
                .put("approved", true)).toString())
        assertEquals("video_not_eligible_on_tv", ca.expect(V2MessageType.COMMAND_ACK)
            .getJSONObject("payload").getString("reason"))
        ca.send(v2Message(V2MessageType.QUEUE_CLEAR, UUID.randomUUID().toString(), session,
            "phone-a", 3, 0).toString())
        assertEquals("stale_revision", ca.expect(V2MessageType.COMMAND_ACK)
            .getJSONObject("payload").getString("reason"))
        assertEquals(3, queue.snapshot().revision)
        val unknown = client()
        unknown.send(v2Message(V2MessageType.QUEUE_CLEAR, UUID.randomUUID().toString(),
            session, "not-authenticated", 1, 3).toString())
        unknown.expect(V2MessageType.JOIN_REJECTED)
        assertEquals(3, queue.snapshot().revision)
    }

    @Test fun ownerActivationBroadcastsToExistingPhonesAndLateJoinReadsActiveSnapshot() {
        runCatching { server.stop(1000) }
        val memory = object : TvQueuePersistence {
            var bytes: ByteArray? = null
            override fun read() = bytes?.copyOf()
            override fun write(bytes: ByteArray) { this.bytes = bytes.copyOf() }
        }
        val eligible = TvKaraokeEligibility { id ->
            if (id in setOf("ki6GPleDNPg", "aS2mCY0o12k"))
                TvEligibleVideo(id, "Karaoke $id", "Artist", "Channel") else null
        }
        val queue = TvSharedQueue(session, memory, eligible) { clock }
        val marker = object : TvAuthorityPersistence {
            var bytes: ByteArray? = null
            override fun read() = bytes?.copyOf()
            override fun write(bytes: ByteArray) { this.bytes = bytes.copyOf() }
        }
        val authority = TvSessionAuthority(marker)
        // Queue and playback must share the same TV-owned store instance.
        val port = ServerSocket(0).use { it.localPort }
        server = Server(port,
            V2CredentialProvider { s, p -> secrets[p]?.takeIf { it.sessionId == s } },
            queue = queue, queueWritesEnabled = true,
            playback = TvSharedPlayback(queue), playbackWritesEnabled = true,
            authorityAllowsWrites = { authority.allowsV2Mutation() })
        server.start()
        assertTrue(server.started.await(5, TimeUnit.SECONDS))
        val a = credential("phone-a"); val b = credential("phone-b")
        val ca = client(); val beforeA = authenticate(ca, "phone-a", a.secret)
        val cb = client(); val beforeB = authenticate(cb, "phone-b", b.secret)
        assertEquals("foundation_read_only", beforeA.getJSONObject("payload").getString("mode"))
        assertEquals("foundation_read_only", beforeB.getJSONObject("payload").getString("mode"))
        ca.expect(V2MessageType.PARTICIPANT_CONNECTED)
        assertTrue(authority.activateV2(TvCutoverReadiness(true, true, true, true, true)))
        server.hub.publishAuthorityState(session)
        assertEquals("tv_authoritative", ca.expect(V2MessageType.SESSION_UPDATE)
            .getJSONObject("payload").getString("mode"))
        assertEquals("tv_authoritative", cb.expect(V2MessageType.SESSION_UPDATE)
            .getJSONObject("payload").getString("mode"))
        ca.send(v2Message(V2MessageType.QUEUE_ADD, UUID.randomUUID().toString(), session,
            "phone-a", 1, 0, JSONObject().put("video_id", "ki6GPleDNPg")).toString())
        assertTrue(ca.expect(V2MessageType.COMMAND_ACK).getJSONObject("payload").getBoolean("accepted"))
        ca.expect(V2MessageType.QUEUE_UPDATED)
        assertEquals(2, cb.expect(V2MessageType.QUEUE_UPDATED)
            .getJSONObject("payload").getLong("queue_revision"))
        val startedA = ca.expect(V2MessageType.PLAYBACK_STATE).getJSONObject("payload")
        val startedB = cb.expect(V2MessageType.PLAYBACK_STATE).getJSONObject("payload")
        assertEquals(startedA.toString(), startedB.toString())
        cb.send(v2Message(V2MessageType.QUEUE_ADD, UUID.randomUUID().toString(), session,
            "phone-b", 1, 2, JSONObject().put("video_id", "aS2mCY0o12k")).toString())
        assertTrue(cb.expect(V2MessageType.COMMAND_ACK).getJSONObject("payload").getBoolean("accepted"))
        assertEquals(1, ca.expect(V2MessageType.QUEUE_UPDATED)
            .getJSONObject("payload").getJSONArray("upcoming").length())
        cb.expect(V2MessageType.QUEUE_UPDATED)
        val c = credential("phone-c")
        val cc = client(); val joined = authenticate(cc, "phone-c", c.secret)
        assertEquals("tv_authoritative", joined.getJSONObject("payload").getString("mode"))
        cc.send(v2Message(V2MessageType.SNAPSHOT_REQUEST, UUID.randomUUID().toString(), session,
            "phone-c", 1).toString())
        val snapshot = cc.expect(V2MessageType.SESSION_SNAPSHOT).getJSONObject("payload")
        assertEquals("tv_authoritative", snapshot.getString("mode"))
        assertEquals(1, snapshot.getJSONArray("upcoming").length())
        assertEquals("ki6GPleDNPg", snapshot.getJSONObject("current").getString("video_id"))
        secrets["phone-c"] = c.copy(revoked = true)
        cc.send(v2Message(V2MessageType.QUEUE_CLEAR, UUID.randomUUID().toString(), session,
            "phone-c", 2, 3).toString())
        cc.expect(V2MessageType.JOIN_REJECTED)
        assertEquals(3, queue.snapshot().revision)
        // A TV process recreation reads the same durable authority and queue.
        server.stop(1000)
        val restoredAuthority = TvSessionAuthority(marker)
        assertTrue(restoredAuthority.allowsV2Mutation())
        val restoredQueue = TvSharedQueue(session, memory, eligible) { clock }
        val restartPort = ServerSocket(0).use { it.localPort }
        server = Server(restartPort,
            V2CredentialProvider { s, p -> secrets[p]?.takeIf { it.sessionId == s } },
            queue = restoredQueue, queueWritesEnabled = true,
            playback = TvSharedPlayback(restoredQueue), playbackWritesEnabled = true,
            authorityAllowsWrites = { restoredAuthority.allowsV2Mutation() })
        server.start()
        assertTrue(server.started.await(5, TimeUnit.SECONDS))
        val afterRestartA = client(); val resumedA = authenticate(afterRestartA, "phone-a", a.secret)
        val afterRestartB = client(); val resumedB = authenticate(afterRestartB, "phone-b", b.secret)
        assertEquals("tv_authoritative", resumedA.getJSONObject("payload").getString("mode"))
        assertEquals("tv_authoritative", resumedB.getJSONObject("payload").getString("mode"))
        afterRestartA.send(v2Message(V2MessageType.SNAPSHOT_REQUEST,
            UUID.randomUUID().toString(), session, "phone-a", 1).toString())
        val recovered = afterRestartA.expect(V2MessageType.SESSION_SNAPSHOT).getJSONObject("payload")
        assertEquals(1, recovered.getJSONArray("upcoming").length())
        assertEquals("ki6GPleDNPg", recovered.getJSONObject("current").getString("video_id"))
        assertEquals("interrupted", recovered.getString("playback_state"))
        // Ending the owner session informs both connected phones and closes their sockets.
        server.hub.endSession(session)
        afterRestartA.expect(V2MessageType.SESSION_ENDED)
        afterRestartB.expect(V2MessageType.SESSION_ENDED)
    }

    @Test fun v2WriteGateCannotBypassAuthorityLatch() {
        runCatching { server.stop(1000) }
        val file = object : TvQueuePersistence {
            var bytes: ByteArray? = null
            override fun read() = bytes?.copyOf()
            override fun write(bytes: ByteArray) { this.bytes = bytes.copyOf() }
        }
        val eligible = TvKaraokeEligibility { id -> TvEligibleVideo(id, "Reviewed", "Artist", "Channel") }
        val queue = TvSharedQueue(session, file, eligible) { clock }
        val port = ServerSocket(0).use { it.localPort }
        server = Server(port, V2CredentialProvider { s, p -> secrets[p]?.takeIf { it.sessionId == s } },
            queue = queue, queueWritesEnabled = true,
            playback = TvSharedPlayback(queue), playbackWritesEnabled = true,
            authorityAllowsWrites = { false })
        server.start()
        assertTrue(server.started.await(5, TimeUnit.SECONDS))
        val member = credential("phone-a")
        val phone = client(); authenticate(phone, "phone-a", member.secret)
        phone.send(v2Message(V2MessageType.QUEUE_ADD, UUID.randomUUID().toString(), session,
            "phone-a", 1, 0, JSONObject().put("video_id", "ki6GPleDNPg")).toString())
        assertFalse(phone.expect(V2MessageType.COMMAND_ACK).getJSONObject("payload").getBoolean("accepted"))
        assertEquals(0, queue.snapshot().revision)
        phone.send(v2Message(V2MessageType.NEXT, UUID.randomUUID().toString(), session,
            "phone-a", 2, 0, JSONObject()).toString())
        assertFalse(phone.expect(V2MessageType.COMMAND_ACK).getJSONObject("payload").getBoolean("accepted"))
        assertEquals(0, queue.snapshot().revision)
    }

    @Test fun sharedPlaybackCommandsBroadcastAndReconnectionGetsAuthoritativeSnapshot() {
        runCatching { server.stop(1000) }
        val memory = object : TvQueuePersistence {
            var bytes: ByteArray? = null
            override fun read() = bytes?.copyOf()
            override fun write(bytes: ByteArray) { this.bytes = bytes.copyOf() }
        }
        val queue = TvSharedQueue(session, memory, TvKaraokeEligibility { id ->
            TvEligibleVideo(id, "Reviewed karaoke", "Artist", "Karaoke channel")
        }) { clock }
        listOf("ki6GPleDNPg", "aS2mCY0o12k", "gKQSNuRQZJ0").forEachIndexed { index, id ->
            assertTrue(queue.mutate(V2MessageType.QUEUE_ADD, "seed-$index", session, "fixture",
                index.toLong() + 1, index.toLong(), JSONObject().put("video_id", id)).accepted)
        }
        val actions = mutableListOf<String>()
        val playback = TvSharedPlayback(queue, TvPlaybackDriver { action, _, _, _ -> actions += action })
        val port = ServerSocket(0).use { it.localPort }
        server = Server(port, V2CredentialProvider { s, p -> secrets[p]?.takeIf { it.sessionId == s } },
            queue = queue, playback = playback, playbackWritesEnabled = true)
        server.start()
        assertTrue(server.started.await(5, TimeUnit.SECONDS))
        val a = credential("phone-a"); val b = credential("phone-b")
        val ca = client(); authenticate(ca, "phone-a", a.secret)
        val cb = client(); authenticate(cb, "phone-b", b.secret)
        ca.expect(V2MessageType.PARTICIPANT_CONNECTED)
        val commandId = UUID.randomUUID().toString()
        ca.send(v2Message(V2MessageType.PLAY, commandId, session, "phone-a", 1, 0).toString())
        assertTrue(ca.expect(V2MessageType.COMMAND_ACK).getJSONObject("payload").getBoolean("accepted"))
        ca.expect(V2MessageType.QUEUE_UPDATED); cb.expect(V2MessageType.QUEUE_UPDATED)
        val stateA = ca.expect(V2MessageType.PLAYBACK_STATE).getJSONObject("payload")
        val stateB = cb.expect(V2MessageType.PLAYBACK_STATE).getJSONObject("payload")
        assertEquals(stateA.toString(), stateB.toString())
        assertEquals("loading", stateA.getString("status"))
        val playbackId = stateA.getString("playback_id")
        ca.send(v2Message(V2MessageType.PLAY, commandId, session, "phone-a", 1, 0).toString())
        assertEquals("duplicate_command", ca.expect(V2MessageType.COMMAND_ACK)
            .getJSONObject("payload").getString("reason"))
        assertTrue(server.hub.observePlayback(playbackId, "playing", 12_000, 180_000))
        assertEquals("playing", ca.expect(V2MessageType.PLAYBACK_STATE)
            .getJSONObject("payload").getString("status"))
        cb.expect(V2MessageType.PLAYBACK_STATE)
        assertTrue(server.hub.observePlayback(playbackId, "ended", 180_000, 180_000))
        val automaticA = ca.expect(V2MessageType.PLAYBACK_STATE).getJSONObject("payload")
        val automaticB = cb.expect(V2MessageType.PLAYBACK_STATE).getJSONObject("payload")
        assertEquals(automaticA.toString(), automaticB.toString())
        assertEquals("aS2mCY0o12k", automaticA.getJSONObject("current").getString("video_id"))
        assertEquals(1, automaticA.getJSONArray("upcoming").length())
        assertFalse(server.hub.observePlayback(playbackId, "ended", 180_000, 180_000))
        val unknown = client()
        unknown.send(v2Message(V2MessageType.PAUSE, UUID.randomUUID().toString(), session,
            "unknown", 1, 2, JSONObject().put("target_playback_id", automaticA.getString("playback_id"))).toString())
        unknown.expect(V2MessageType.JOIN_REJECTED)
        val nextPayload = JSONObject().put("target_playback_id", automaticA.getString("playback_id"))
        ca.send(v2Message(V2MessageType.NEXT, UUID.randomUUID().toString(), session,
            "phone-a", 2, 2, nextPayload).toString())
        cb.send(v2Message(V2MessageType.NEXT, UUID.randomUUID().toString(), session,
            "phone-b", 1, 2, nextPayload).toString())
        val results = listOf(ca.expect(V2MessageType.COMMAND_ACK), cb.expect(V2MessageType.COMMAND_ACK))
        assertEquals(1, results.count { it.getJSONObject("payload").getBoolean("accepted") })
        assertEquals("gKQSNuRQZJ0", playback.snapshot().current!!.videoId)
        assertEquals(0, queue.snapshot().entries.size)
        assertEquals(listOf("load", "load", "load"), actions)
        val replacement = client(); authenticate(replacement, "phone-a", a.secret)
        replacement.command(V2MessageType.SNAPSHOT_REQUEST, "phone-a", 3)
        val restored = replacement.expect(V2MessageType.SESSION_SNAPSHOT).getJSONObject("payload")
        assertEquals(3, restored.getLong("playback_revision"))
        assertEquals("gKQSNuRQZJ0", restored.getJSONObject("current").getString("video_id"))
        assertEquals(0, restored.getJSONArray("upcoming").length())
    }

    @Test fun threeClientsBroadcastAndOneCanDisconnect() {
        val a = credential("phone-a"); val b = credential("phone-b"); val c = credential("phone-c")
        val ca = client(); val first = authenticate(ca, "phone-a", a.secret)
        val cb = client(); val second = authenticate(cb, "phone-b", b.secret)
        assertEquals("phone-b", ca.expect(V2MessageType.PARTICIPANT_CONNECTED)
            .getJSONObject("payload").getString("participant_id"))
        val cc = client(); val third = authenticate(cc, "phone-c", c.secret)
        ca.expect(V2MessageType.PARTICIPANT_CONNECTED)
        cb.expect(V2MessageType.PARTICIPANT_CONNECTED)
        assertEquals(3, server.hub.participantCount())
        assertEquals(3, listOf(first, second, third).map {
            it.getJSONObject("payload").getString("connection_id") }.toSet().size)
        cb.closeBlocking()
        assertEquals("phone-b", ca.expect(V2MessageType.PARTICIPANT_DISCONNECTED)
            .getJSONObject("payload").getString("participant_id"))
        cc.expect(V2MessageType.PARTICIPANT_DISCONNECTED)
        assertEquals(2, server.hub.participantCount())
        ca.command(V2MessageType.HEARTBEAT, "phone-a", 1)
        ca.expect(V2MessageType.HEARTBEAT_ACK)
        cc.command(V2MessageType.SNAPSHOT_REQUEST, "phone-c", 1)
        assertEquals(2, cc.expect(V2MessageType.SESSION_SNAPSHOT)
            .getJSONObject("payload").getJSONArray("participants").length())
    }

    @Test fun reconnectAndDuplicateMessagesDoNotDuplicateEffects() {
        val a = credential("phone-a"); val b = credential("phone-b")
        val ca = client(); authenticate(ca, "phone-a", a.secret)
        val cb = client(); authenticate(cb, "phone-b", b.secret)
        ca.expect(V2MessageType.PARTICIPANT_CONNECTED)
        val id = ca.command(V2MessageType.SNAPSHOT_REQUEST, "phone-a", 1)
        val original = ca.expect(V2MessageType.SESSION_SNAPSHOT)
        ca.command(V2MessageType.SNAPSHOT_REQUEST, "phone-a", 1, id)
        assertEquals(original.toString(), ca.expect(V2MessageType.SESSION_SNAPSHOT).toString())
        ca.command(V2MessageType.SNAPSHOT_REQUEST, "phone-a", 1, "other-id")
        assertEquals("stale_sequence", ca.expect(V2MessageType.COMMAND_ACK)
            .getJSONObject("payload").getString("reason"))
        val replacement = client(); authenticate(replacement, "phone-a", a.secret)
        cb.expect(V2MessageType.PARTICIPANT_CONNECTED)
        assertEquals(2, server.hub.participantCount())
        replacement.command(V2MessageType.HEARTBEAT, "phone-a", 2)
        replacement.expect(V2MessageType.HEARTBEAT_ACK)
        cb.command(V2MessageType.HEARTBEAT, "phone-b", 1)
        cb.expect(V2MessageType.HEARTBEAT_ACK)
    }

    @Test fun invalidExpiredRevokedAndUnauthorizedRequestsFailClosed() {
        val valid = credential("valid")
        credential("expired", expires = clock - 1)
        credential("revoked", revoked = true)
        val unknown = client()
        unknown.send(v2Message(V2MessageType.AUTH_RESUME, "unknown-resume", session, "missing").toString())
        assertEquals("invalid_credentials", unknown.expect(V2MessageType.JOIN_REJECTED)
            .getJSONObject("payload").getString("reason"))
        for (participant in listOf("expired", "revoked")) {
            val socket = client()
            socket.send(v2Message(V2MessageType.AUTH_RESUME, "$participant-resume", session, participant).toString())
            assertEquals("invalid_credentials", socket.expect(V2MessageType.JOIN_REJECTED)
                .getJSONObject("payload").getString("reason"))
        }
        unknown.command(V2MessageType.QUEUE_ADD, "missing", 1)
        unknown.expect(V2MessageType.JOIN_REJECTED)
        val active = client(); authenticate(active, "valid", valid.secret)
        active.command(V2MessageType.QUEUE_ADD, "valid", 1)
        assertEquals("shared_queue_security_and_eligibility_gate_closed", active.expect(V2MessageType.COMMAND_ACK)
            .getJSONObject("payload").getString("reason"))
        credential("valid", revoked = true)
        active.command(V2MessageType.HEARTBEAT, "valid", 2)
        active.expect(V2MessageType.JOIN_REJECTED)
        assertEquals(0, server.hub.participantCount())
    }

    @Test fun invalidVersionJoinAndHeartbeatTimeoutAreRejected() {
        val a = credential("phone-a")
        val ca = client(); authenticate(ca, "phone-a", a.secret)
        val invalid = client()
        invalid.send(JSONObject().put("protocol_version", 1).put("type", "pair.request").toString())
        invalid.expect(V2MessageType.PROTOCOL_REJECTED)
        invalid.send(JSONObject().put("protocol_version", 99).put("type", "AUTH_RESUME").toString())
        invalid.expect(V2MessageType.PROTOCOL_REJECTED)
        invalid.send(v2Message(V2MessageType.JOIN_SESSION, "join-1", session).toString())
        assertEquals("join_not_available_until_8c", invalid.expect(V2MessageType.JOIN_REJECTED)
            .getJSONObject("payload").getString("reason"))
        clock += 21_000
        invalid.send(v2Message(V2MessageType.JOIN_SESSION, "join-again", session).toString())
        invalid.expect(V2MessageType.JOIN_REJECTED)
        server.hub.expireIdle()
        assertEquals(0, server.hub.participantCount())
        repeat(20) { if (!invalid.isClosed) Thread.sleep(20) }
        assertTrue("unauthenticated messages must not renew the socket", invalid.isClosed)
    }

    @Test fun authenticatedPhonesReceiveHistorySnapshotAndIncrementalEvent() {
        val file = object : TvPlaybackHistoryPersistence {
            var bytes: ByteArray? = null
            override fun read(): ByteArray? = bytes
            override fun write(bytes: ByteArray) { this.bytes = bytes.copyOf() }
        }
        val history = TvPlaybackHistory(session, file) { clock }
        val queueFile = object : TvQueuePersistence {
            var bytes: ByteArray? = null
            override fun read(): ByteArray? = bytes
            override fun write(bytes: ByteArray) { this.bytes = bytes.copyOf() }
        }
        val queue = TvSharedQueue(session, queueFile,
            TvKaraokeEligibility { id -> TvEligibleVideo(id, "Song", "Artist", "Channel") },
            now = { clock })
        assertTrue(queue.mutate(V2MessageType.QUEUE_ADD, "seed", session, "phone-a", 1, 0,
            JSONObject().put("video_id", "ki6GPleDNPg")).accepted)
        val playback = TvSharedPlayback(queue, TvPlaybackDriver { _, _, _, _ -> })
        server.hub.newSessionFoundation(queue, playback, history)
        val outsider = client()
        outsider.command(V2MessageType.HISTORY_REQUEST, "unpaired", 1)
        assertEquals("unauthorized", outsider.expect(V2MessageType.JOIN_REJECTED)
            .getJSONObject("payload").getString("reason"))
        val a = credential("phone-a")
        val b = credential("phone-b")
        val first = client(); authenticate(first, "phone-a", a.secret)
        val second = client(); authenticate(second, "phone-b", b.secret)
        for (phone in listOf(first, second)) {
            val snapshot = phone.expect(V2MessageType.HISTORY_SNAPSHOT).getJSONObject("payload")
            assertTrue(snapshot.getBoolean("available"))
            assertEquals(0, snapshot.getJSONArray("entries").length())
        }
        val started = playback.command(V2MessageType.PLAY, "start", "phone-a", 1, 0,
            JSONObject())
        assertTrue(started.accepted)
        val playbackId = started.snapshot.playbackId!!
        assertTrue(server.hub.observePlayback(playbackId, "playing", 0, 0))
        assertTrue(server.hub.observePlayback(playbackId, "playing", 250, 1000))
        assertEquals(1, history.snapshot().second.size)
        assertEquals(playbackId, first.expect(V2MessageType.HISTORY_ADDED)
            .getJSONObject("payload").getJSONObject("entry").getString("playback_id"))
        assertEquals(playbackId, second.expect(V2MessageType.HISTORY_ADDED)
            .getJSONObject("payload").getJSONObject("entry").getString("playback_id"))
        for (phone in listOf(first, second)) {
            val enriched = phone.expect(V2MessageType.HISTORY_SNAPSHOT).getJSONObject("payload")
            assertEquals(2, enriched.getLong("history_revision"))
            assertEquals(1000, enriched.getJSONArray("entries").getJSONObject(0)
                .getLong("duration_ms"))
        }
        val reconnected = client(); authenticate(reconnected, "phone-a", a.secret)
        val recovered = reconnected.expect(V2MessageType.HISTORY_SNAPSHOT)
            .getJSONObject("payload").getJSONArray("entries")
        assertEquals(1, recovered.length())
        assertEquals(playbackId, recovered.getJSONObject(0).getString("playback_id"))
        assertEquals(1000, recovered.getJSONObject(0).getLong("duration_ms"))
    }
}
