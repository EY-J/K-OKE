package com.koke.tv

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.AtomicFile
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.io.FileNotFoundException
import java.security.KeyStore
import java.util.UUID
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

internal data class TvReviewSubmission(
    val videoId: String, val title: String, val artist: String, val channel: String,
    val reviewerId: String, val reason: String,
    val backingConfirmed: Boolean, val pictureReviewed: Boolean, val lyricsReviewed: Boolean,
    val embedTested: Boolean,
)

internal data class TvAvailabilityCheck(
    val videoId: String, val checkedAtMs: Long, val isPublic: Boolean, val isEmbeddable: Boolean,
)

internal const val TV_AVAILABILITY_MAX_AGE_MS = 30L * 60L * 1000L

/** No production implementation grants this capability in Phase 8G. */
internal fun interface TvReviewerAuthority {
    fun isAuthorized(reviewerId: String): Boolean
}

/** A future TV-owned checker must obtain this independently of participant metadata. */
internal fun interface TvAvailabilityVerifier {
    fun check(videoId: String): TvAvailabilityCheck?
    fun metadataBatch(videoIds: List<String>): Map<String, TvEligibleVideo>? = null
    fun checkBatch(videoIds: List<String>): Map<String, TvAvailabilityCheck>? {
        val checks = videoIds.map { check(it) ?: return null }
        return checks.associateBy { it.videoId }
    }
    fun isConfigured(): Boolean = true
}

internal data class TvKaraokeRecord(
    val videoId: String, val title: String, val artist: String, val channel: String,
    val status: String, val reviewerId: String, val reviewedAtMs: Long,
    val approvalReason: String, val availabilityCheckedAtMs: Long,
    val revokedAtMs: Long?, val revokedBy: String?, val revocationReason: String?,
)

internal data class TvReviewEvent(
    val videoId: String, val action: String, val reviewerId: String,
    val atMs: Long, val reason: String,
    val id: String = UUID.randomUUID().toString(),
)

internal interface TvEligibilityPersistence {
    fun read(): ByteArray?
    fun write(bytes: ByteArray)
}

/** Atomic and authenticated local storage; a missing key or invalid tag fails closed. */
internal class AndroidSecureEligibilityPersistence(context: Context) : TvEligibilityPersistence {
    private val file = AtomicFile(File(context.noBackupFilesDir, "koke-tv-eligibility-v2.bin"))
    private val alias = "koke.tv.eligibility.v2"

    private fun key(): SecretKey {
        val store = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        (store.getKey(alias, null) as? SecretKey)?.let { return it }
        return KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore").apply {
            init(KeyGenParameterSpec.Builder(alias,
                KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setKeySize(256).build())
        }.generateKey()
    }

    override fun read(): ByteArray? {
        val encrypted = try { file.openRead().use { it.readBytes() } }
            catch (_: FileNotFoundException) { return null }
        require(encrypted.size > 28) { "Invalid eligibility store" }
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.DECRYPT_MODE, key(), GCMParameterSpec(128, encrypted.copyOfRange(0, 12)))
        return cipher.doFinal(encrypted.copyOfRange(12, encrypted.size))
    }

    override fun write(bytes: ByteArray) {
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE, key())
        val output = file.startWrite()
        try {
            output.write(cipher.iv + cipher.doFinal(bytes))
            file.finishWrite(output)
        } catch (error: Exception) {
            file.failWrite(output)
            throw error
        }
    }
}

/** TV-owned metadata and append-only review events. Network participants have no write route. */
internal class TvKaraokeRegistry(
    private val persistence: TvEligibilityPersistence,
    private val reviewers: TvReviewerAuthority = TvReviewerAuthority { false },
    private val availability: TvAvailabilityVerifier = TvAvailabilityVerifier { null },
    private val now: () -> Long = System::currentTimeMillis,
) : TvKaraokeEligibility {
    private val idPattern = Regex("^[A-Za-z0-9_-]{11}$")
    private val retentionMs = 30L * 24 * 60 * 60 * 1000
    private val refreshMs = 25L * 24 * 60 * 60 * 1000
    private val retryMs = 6L * 60 * 60 * 1000
    private val lastAttempt = mutableMapOf<String, Long>()
    private data class State(
        val records: Map<String, TvKaraokeRecord>, val events: List<TvReviewEvent>,
    )
    // An unreadable or tampered store is retained and never replaced with an empty allowlist.
    // Legacy schema is rewritten atomically before it can be used. Its free-text
    // reasons are omitted because their provenance cannot be established.
    private var state: State? = try {
        val bytes = persistence.read()
        if (bytes == null) State(emptyMap(), emptyList()) else {
            val decoded = decode(bytes)
            val legacy = JSONObject(String(bytes, Charsets.UTF_8)).getInt("schema") == 1
            val current = withoutExpired(if (legacy) decoded.copy(records = decoded.records.mapValues {
                val record = it.value
                if (record.availabilityCheckedAtMs > 0) record else record.copy(
                    title = "", artist = "", channel = "")
            }) else decoded)
            if (legacy || current != decoded)
                persistence.write(encode(current))
            current
        }
    } catch (_: Exception) { null }

    /** Refresh before the deadline. A failed check is not proof of deletion. */
    @Synchronized fun maintainAssociations(maxChecks: Int = 50) {
        expirePastDeadline()
        val before = state ?: return
        if (!availability.isConfigured()) {
            expirePastDeadline()
            return
        }
        val due = mutableListOf<TvKaraokeRecord>()
        for (record in before.records.values) {
            val current = state?.records?.get(record.videoId) ?: continue
            val age = now() - current.availabilityCheckedAtMs
            if (current.availabilityCheckedAtMs > 0 && age in 0 until refreshMs) continue
            if (due.size >= maxChecks) break
            if (now() - (lastAttempt[current.videoId] ?: 0L) < retryMs) continue
            lastAttempt[current.videoId] = now()
            due += current
        }
        if (due.isEmpty()) return
        val verified = availability.checkBatch(due.map { it.videoId })
        for (current in due) {
            val check = verified?.get(current.videoId)
            val at = now()
            if (check != null && check.videoId == current.videoId &&
                check.isPublic && check.isEmbeddable && check.checkedAtMs in 1..at &&
                at - check.checkedAtMs <= TV_AVAILABILITY_MAX_AGE_MS) {
                val active = state ?: return
                commit(active.copy(records = active.records +
                    (current.videoId to current.copy(availabilityCheckedAtMs = check.checkedAtMs))))
            } else if (verified != null || current.availabilityCheckedAtMs <= 0 ||
                at - current.availabilityCheckedAtMs >= retentionMs ||
                at < current.availabilityCheckedAtMs) {
                expire(current.videoId)
            }
        }
    }

    @Synchronized private fun expirePastDeadline() {
        state?.records?.values?.filter {
            it.availabilityCheckedAtMs > 0 &&
                (now() - it.availabilityCheckedAtMs >= retentionMs ||
                    now() < it.availabilityCheckedAtMs)
        }?.map { it.videoId }?.forEach(::expire)
    }

    private fun withoutExpired(before: State): State {
        val keep = before.records.filterValues {
            it.availabilityCheckedAtMs == 0L ||
                (now() >= it.availabilityCheckedAtMs &&
                    now() - it.availabilityCheckedAtMs < retentionMs)
        }
        if (keep.size == before.records.size) return before
        return before.copy(records = keep, events = before.events.map {
            if (it.videoId.isNotEmpty() && it.videoId !in keep) it.copy(videoId = "") else it
        })
    }

    private fun expire(videoId: String): Boolean {
        val before = state ?: return false
        if (videoId !in before.records) return true
        return commit(before.copy(records = before.records - videoId,
            events = before.events.map { if (it.videoId == videoId) it.copy(videoId = "") else it }))
    }

    @Synchronized override fun resolve(videoId: String): TvEligibleVideo? {
        if (!availability.isConfigured()) return null
        expirePastDeadline()
        var record = state?.records?.get(videoId) ?: return null
        if (record.status != "approved" || record.revokedAtMs != null) return null
        val age = now() - record.availabilityCheckedAtMs
        if (record.availabilityCheckedAtMs <= 0 || age !in 0L..TV_AVAILABILITY_MAX_AGE_MS) {
            val check = availability.check(videoId) ?: return null
            val at = now()
            if (check.videoId != videoId || !check.isPublic || !check.isEmbeddable ||
                check.checkedAtMs <= 0 || check.checkedAtMs > at ||
                at - check.checkedAtMs > TV_AVAILABILITY_MAX_AGE_MS) return null
            val before = state ?: return null
            record = record.copy(availabilityCheckedAtMs = check.checkedAtMs)
            if (!commit(before.copy(records = before.records + (videoId to record)))) return null
        }
        return TvEligibleVideo(record.videoId, record.title, record.artist, record.channel)
    }

    @Synchronized fun record(videoId: String): TvKaraokeRecord? {
        expirePastDeadline()
        return state?.records?.get(videoId)
    }
    @Synchronized fun isUsable(): Boolean = state != null
    @Synchronized fun isRevokedOrUnavailable(videoId: String): Boolean {
        expirePastDeadline()
        return state?.records?.get(videoId)?.status == "revoked" || state == null
    }
    /** Recheck at least one TV-owned approval before owner-initiated authority cutover. */
    @Synchronized fun hasCurrentApprovedVideo(): Boolean =
        state?.records?.values?.any { it.status == "approved" &&
            it.revokedAtMs == null && resolve(it.videoId) != null } == true
    @Synchronized fun events(videoId: String): List<TvReviewEvent> =
        state?.events?.filter { it.videoId == videoId } ?: emptyList()

    /** Permanent audit is independent of any retained YouTube association. */
    @Synchronized fun auditEvents(): List<TvReviewEvent> = state?.events?.toList() ?: emptyList()

    @Synchronized fun approve(review: TvReviewSubmission): Boolean {
        val before = state ?: return false
        if (!Regex("^[A-Za-z0-9_-]{3,80}$").matches(review.reviewerId) ||
            !reviewers.isAuthorized(review.reviewerId) ||
            !Regex("^[A-Za-z0-9_-]{11}$").matches(review.videoId) ||
            review.title.isBlank() || review.title.length > 160 ||
            review.artist.length > 120 || review.channel.length > 120 ||
            review.reason.isBlank() || review.reason.length > 500 ||
            !review.backingConfirmed || !review.pictureReviewed || !review.embedTested ||
            before.events.size >= 4096) return false
        val check = availability.check(review.videoId) ?: return false
        val at = now()
        if (check.videoId != review.videoId || !check.isPublic || !check.isEmbeddable ||
            check.checkedAtMs <= 0 || check.checkedAtMs > at ||
            at - check.checkedAtMs > TV_AVAILABILITY_MAX_AGE_MS) return false
        val updated = State(before.records + (review.videoId to TvKaraokeRecord(
            review.videoId, review.title, review.artist, review.channel, "approved",
            review.reviewerId, at, "", check.checkedAtMs,
            null, null, null,
        )), before.events + TvReviewEvent(review.videoId, "approved", review.reviewerId,
            at, ""))
        return commit(updated)
    }

    @Synchronized fun revoke(videoId: String, reviewerId: String, reason: String): Boolean {
        val before = state ?: return false
        val existing = before.records[videoId] ?: return false
        if (!Regex("^[A-Za-z0-9_-]{3,80}$").matches(reviewerId) ||
            !reviewers.isAuthorized(reviewerId) || existing.status != "approved" ||
            reason.isBlank() || reason.length > 500 || before.events.size >= 4096) return false
        val at = now()
        val updated = State(before.records + (videoId to existing.copy(
            status = "revoked", revokedAtMs = at, revokedBy = reviewerId,
            revocationReason = null,
        )), before.events + TvReviewEvent(videoId, "revoked", reviewerId, at, ""))
        return commit(updated)
    }

    private fun commit(updated: State): Boolean = try {
        persistence.write(encode(updated))
        state = updated
        true
    } catch (_: Exception) { false }

    private fun encode(value: State): ByteArray {
        val records = JSONArray()
        value.records.values.forEach { r -> records.put(JSONObject()
            .put("video_id", r.videoId).put("title", r.title).put("artist", r.artist)
            .put("channel", r.channel).put("status", r.status).put("reviewer_id", r.reviewerId)
            .put("reviewed_at_ms", r.reviewedAtMs)
            .put("availability_checked_at_ms", r.availabilityCheckedAtMs)
            .put("revoked_at_ms", r.revokedAtMs ?: JSONObject.NULL)
            .put("revoked_by", r.revokedBy ?: JSONObject.NULL)
            .put("event_ids", JSONArray().also { ids ->
                value.events.filter { it.videoId == r.videoId }.forEach { ids.put(it.id) }
            })) }
        val events = JSONArray()
        value.events.forEach { e -> events.put(JSONObject().put("id", e.id)
            .put("action", e.action).put("reviewer_id", e.reviewerId)
            .put("at_ms", e.atMs)) }
        return JSONObject().put("schema", 2).put("records", records).put("events", events)
            .toString().toByteArray(Charsets.UTF_8)
    }

    private fun decode(bytes: ByteArray): State {
        require(bytes.size in 2..2_097_152) { "Invalid eligibility size" }
        val json = JSONObject(String(bytes, Charsets.UTF_8))
        val schema = json.getInt("schema")
        require(schema == 1 || schema == 2)
        val rawRecords = json.getJSONArray("records")
        val rawEvents = json.getJSONArray("events")
        require(rawRecords.length() <= 4096 && rawEvents.length() <= 4096)
        val records = LinkedHashMap<String, TvKaraokeRecord>()
        val eventLinks = LinkedHashMap<String, String>()
        for (i in 0 until rawRecords.length()) {
            val r = rawRecords.getJSONObject(i)
            val id = r.getString("video_id")
            require(idPattern.matches(id) && !records.containsKey(id))
            val status = r.getString("status")
            val revokedAt = if (r.isNull("revoked_at_ms")) null else r.getLong("revoked_at_ms")
            require(status in setOf("approved", "revoked") && (status == "revoked") == (revokedAt != null))
            records[id] = TvKaraokeRecord(id, r.getString("title"), r.getString("artist"),
                r.getString("channel"), status, r.getString("reviewer_id"),
                r.getLong("reviewed_at_ms"), "",
                r.getLong("availability_checked_at_ms"), revokedAt,
                if (r.isNull("revoked_by")) null else r.getString("revoked_by"), null)
            if (schema == 2) {
                val ids = r.getJSONArray("event_ids")
                for (index in 0 until ids.length()) {
                    require(eventLinks.put(ids.getString(index), id) == null)
                }
            }
        }
        val events = (0 until rawEvents.length()).map { i ->
            val e = rawEvents.getJSONObject(i)
            val auditId = if (schema == 1) UUID.randomUUID().toString() else e.getString("id")
            TvReviewEvent(if (schema == 1) e.getString("video_id") else eventLinks[auditId].orEmpty(),
                e.getString("action"), e.getString("reviewer_id"), e.getLong("at_ms"), "", auditId)
        }
        require(events.map { it.id }.toSet().size == events.size)
        require(events.all { it.action in setOf("approved", "revoked") &&
            (it.videoId.isEmpty() || it.videoId in records) })
        if (schema == 2) require(eventLinks.keys == events.filter { it.videoId.isNotEmpty() }.map { it.id }.toSet())
        require(records.all { (id, record) ->
            events.lastOrNull { it.videoId == id }?.action == record.status
        })
        return State(records, events)
    }
}
