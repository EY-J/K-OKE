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
import java.util.Base64
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/** Separate from the v1 pairing file; all v2 member secrets are Keystore-encrypted. */
internal class SecureV2MemberStore(context: Context) : V2MemberRepository {
    private val file = AtomicFile(File(context.noBackupFilesDir, "koke-tv-members-v2.bin"))
    private val alias = "koke.tv.members.v2"
    private var id: String? = null
    private val records = LinkedHashMap<String, V2Member>()
    private var sharedAccess: V2SharedAccess? = null
    private val expiredIds = LinkedHashSet<String>()
    private var freshInstall = false
    private var blocked = false

    init { load() }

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

    @Synchronized override fun sessionId(): String? = id
    @Synchronized override fun isFreshInstall(): Boolean = freshInstall && !blocked
    @Synchronized fun isUsable(): Boolean = !blocked
    @Synchronized override fun members(): List<V2Member> = records.values.toList()
    @Synchronized override fun access(): V2SharedAccess? = sharedAccess
    @Synchronized override fun expiredSessionIds(): Set<String> = expiredIds.toSet()

    @Synchronized override fun saveSession(id: String) {
        require(this.id == null && id.length >= 24)
        persist(id, records, null)
        this.id = id
    }

    @Synchronized override fun replaceSession(access: V2SharedAccess) {
        check(!blocked)
        require(access.sessionId.length >= 24)
        try { persist(access.sessionId, emptyMap(), access) }
        catch (error: Exception) { blocked = true; freshInstall = false; throw error }
        id = access.sessionId
        records.clear()
        sharedAccess = access
        freshInstall = false
    }

    @Synchronized override fun rotateExpiredSession(access: V2SharedAccess, expiredId: String) {
        check(!blocked && id == expiredId && sharedAccess?.active == true)
        require(access.sessionId.length >= 24 && access.lastActivityMs > 0)
        val nextExpired = LinkedHashSet(expiredIds).apply { add(expiredId) }
        try { persist(access.sessionId, emptyMap(), access, nextExpired) }
        catch (error: Exception) { blocked = true; freshInstall = false; throw error }
        id = access.sessionId
        records.clear()
        sharedAccess = access
        expiredIds.clear()
        expiredIds.addAll(nextExpired)
        freshInstall = false
    }

    @Synchronized override fun updateAccess(access: V2SharedAccess) {
        require(access.sessionId == id && sharedAccess != null)
        persist(id, records, access)
        sharedAccess = access
    }

    @Synchronized override fun saveMember(member: V2Member) {
        require(member.sessionId == id && member.secret.size == 32)
        require(records.containsKey(member.participantId) || records.size < 32)
        val next = LinkedHashMap(records).apply { put(member.participantId, member) }
        persist(id, next, sharedAccess)
        records[member.participantId] = member
    }

    private fun load() {
        val bytes = try { file.openRead().use { it.readBytes() } }
            catch (_: FileNotFoundException) {
                freshInstall = runCatching {
                    !KeyStore.getInstance("AndroidKeyStore").apply { load(null) }.containsAlias(alias)
                }.getOrDefault(false)
                blocked = !freshInstall
                return
            }
            catch (_: Exception) { blocked = true; return }
        try {
            require(bytes.size > 28)
            val cipher = Cipher.getInstance("AES/GCM/NoPadding")
            cipher.init(Cipher.DECRYPT_MODE, key(), GCMParameterSpec(128, bytes.copyOfRange(0, 12)))
            val json = JSONObject(String(cipher.doFinal(bytes.copyOfRange(12, bytes.size)), Charsets.UTF_8))
            val loadedId = json.getString("session_id")
            require(loadedId.length >= 24)
            val access = json.optJSONObject("access")?.let { raw ->
                V2SharedAccess(loadedId, raw.getBoolean("active"), raw.getString("pin"),
                    Base64.getUrlDecoder().decode(raw.getString("salt")),
                    Base64.getUrlDecoder().decode(raw.getString("verifier")),
                    raw.getInt("attempts"), raw.getLong("locked_until_ms"),
                    raw.optLong("last_activity_ms", 0)).also { value ->
                    require(value.attempts in 0..5 && value.lockedUntilMs >= 0 &&
                        value.lastActivityMs >= 0)
                    if (value.active) require(Regex("^[0-9]{6}$").matches(value.pin) &&
                        value.salt.size == 32 && value.verifier.size == 32)
                    else require(value.pin.isEmpty() && value.salt.isEmpty() && value.verifier.isEmpty())
                }
            }
            val expired = json.optJSONArray("expired_session_ids") ?: JSONArray()
            require(expired.length() <= 100_000)
            for (i in 0 until expired.length()) {
                val expiredId = expired.getString(i)
                require(expiredId.length >= 24 && expiredId != loadedId && expiredIds.add(expiredId))
            }
            val members = json.getJSONArray("members")
            require(members.length() <= 32)
            val loaded = LinkedHashMap<String, V2Member>()
            for (i in 0 until members.length()) {
                val entry = members.getJSONObject(i)
                val secret = Base64.getUrlDecoder().decode(entry.getString("secret"))
                val member = V2Member(entry.getString("session_id"), entry.getString("participant_id"),
                    secret, entry.getLong("created_at_ms"), entry.getLong("last_seen_ms"),
                    entry.getLong("expires_at_ms"), entry.getBoolean("revoked"),
                    entry.optString("nickname"))
                require(member.sessionId == loadedId && secret.size == 32 &&
                    loaded.put(member.participantId, member) == null)
            }
            id = loadedId
            sharedAccess = access
            records.putAll(loaded)
        } catch (_: Exception) {
            id = null
            sharedAccess = null
            records.clear()
            expiredIds.clear()
            blocked = true // Retain unreadable evidence; never reinterpret it as a fresh install.
        }
    }

    private fun persist(nextId: String?, nextMembers: Map<String, V2Member>,
                        nextAccess: V2SharedAccess?,
                        nextExpired: Set<String> = expiredIds) {
        val members = JSONArray()
        nextMembers.values.forEach { member ->
            members.put(JSONObject().put("session_id", member.sessionId)
                .put("participant_id", member.participantId)
                .put("secret", Base64.getUrlEncoder().withoutPadding().encodeToString(member.secret))
                .put("created_at_ms", member.createdAtMs)
                .put("last_seen_ms", member.lastSeenMs)
                .put("expires_at_ms", member.expiresAtMs).put("revoked", member.revoked)
                .put("nickname", member.nickname))
        }
        val access = nextAccess?.let { value -> JSONObject()
            .put("active", value.active).put("pin", value.pin)
            .put("salt", Base64.getUrlEncoder().withoutPadding().encodeToString(value.salt))
            .put("verifier", Base64.getUrlEncoder().withoutPadding().encodeToString(value.verifier))
            .put("attempts", value.attempts).put("locked_until_ms", value.lockedUntilMs)
            .put("last_activity_ms", value.lastActivityMs) }
        val plain = JSONObject().put("session_id", nextId).put("members", members)
            .put("access", access ?: JSONObject.NULL)
            .put("expired_session_ids", JSONArray().also { array ->
                nextExpired.forEach { array.put(it) }
            })
            .toString().toByteArray(Charsets.UTF_8)
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE, key())
        val bytes = cipher.iv + cipher.doFinal(plain)
        val output = file.startWrite()
        try {
            output.write(bytes)
            file.finishWrite(output)
        } catch (error: Exception) {
            file.failWrite(output)
            throw error
        }
    }
}
