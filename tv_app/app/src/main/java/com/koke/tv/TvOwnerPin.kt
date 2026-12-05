package com.koke.tv

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.AtomicFile
import org.json.JSONObject
import java.io.File
import java.io.FileNotFoundException
import java.security.KeyStore
import java.security.MessageDigest
import java.security.SecureRandom
import java.util.Base64
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.SecretKeyFactory
import javax.crypto.spec.GCMParameterSpec
import javax.crypto.spec.PBEKeySpec

internal interface TvOwnerPinPersistence {
    fun hasKey(): Boolean
    fun read(): ByteArray?
    fun write(bytes: ByteArray)
}

/** A missing file with an existing key is not a fresh enrollment opportunity. */
internal class AndroidOwnerPinPersistence(context: Context) : TvOwnerPinPersistence {
    private val file = AtomicFile(File(context.noBackupFilesDir, "koke-tv-owner-pin-v1.bin"))
    private val alias = "koke.tv.owner.pin.v1"
    private fun store() = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
    override fun hasKey(): Boolean = store().containsAlias(alias)

    private fun key(): SecretKey {
        val store = store()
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
        require(encrypted.size > 28 && hasKey())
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

/** Local-only reviewer capability. The PIN is never a V1 or V2 protocol credential. */
internal class TvOwnerPin(
    private val persistence: TvOwnerPinPersistence,
    private val now: () -> Long = System::currentTimeMillis,
    private val random: SecureRandom = SecureRandom(),
) : TvReviewerAuthority {
    private data class State(
        val salt: ByteArray, val verifier: ByteArray, val attempts: Int,
        val lockouts: Int, val lockedUntilMs: Long, val lastAttemptMs: Long,
    )
    private sealed interface Loaded {
        data object Empty : Loaded
        data object Unavailable : Loaded
        data class Ready(val value: State) : Loaded
    }
    private var loaded: Loaded = try {
        val bytes = persistence.read()
        when {
            bytes != null -> Loaded.Ready(decode(bytes))
            persistence.hasKey() -> Loaded.Unavailable
            else -> Loaded.Empty
        }
    } catch (_: Exception) { Loaded.Unavailable }
    private val localGrant = ThreadLocal<Boolean>()

    @Synchronized fun enrollmentState(): String = when (val current = loaded) {
        Loaded.Empty -> "not_enrolled"
        Loaded.Unavailable -> "unavailable"
        is Loaded.Ready -> if (now() < current.value.lockedUntilMs) "locked" else "enrolled"
    }

    @Synchronized fun enroll(pin: CharArray, confirmation: CharArray): Boolean {
        if (loaded != Loaded.Empty || !valid(pin) || !pin.contentEquals(confirmation)) return false
        return try {
            // Recheck on disk and in Keystore immediately before provisioning.
            if (persistence.read() != null || persistence.hasKey()) {
                loaded = Loaded.Unavailable
                return false
            }
            val salt = ByteArray(32).also(random::nextBytes)
            val value = State(salt, derive(pin, salt), 0, 0, 0, 0)
            persistence.write(encode(value))
            loaded = Loaded.Ready(value)
            true
        } catch (_: Exception) {
            loaded = Loaded.Unavailable
            false
        }
    }

    /** Authentication grants authority only to this synchronous local call on its own thread. */
    @Synchronized fun <T> withPin(pin: CharArray, action: () -> T): T? {
        val current = (loaded as? Loaded.Ready)?.value ?: return null
        val at = now()
        if (at < current.lastAttemptMs || at < current.lockedUntilMs || !valid(pin)) return null
        val resumed = if (current.lockedUntilMs > 0 && at >= current.lockedUntilMs)
            current.copy(attempts = 0, lockedUntilMs = 0) else current
        val attempts = resumed.attempts + 1
        val lockouts = if (attempts >= 5) (resumed.lockouts + 1).coerceAtMost(4) else resumed.lockouts
        val waitMs = when (lockouts) { 1 -> 300_000L; 2 -> 900_000L; 3 -> 3_600_000L; 4 -> 86_400_000L; else -> 0L }
        val attempted = resumed.copy(attempts = attempts, lockouts = lockouts,
            lockedUntilMs = if (attempts >= 5) at + waitMs else 0, lastAttemptMs = at)
        if (!save(attempted)) return null
        if (attempts >= 5) return null
        val derived = try { derive(pin, current.salt) } catch (_: Exception) { return null }
        val matches = MessageDigest.isEqual(current.verifier, derived)
        derived.fill(0)
        if (!matches) return null
        if (!save(attempted.copy(attempts = 0, lockouts = 0, lockedUntilMs = 0))) return null
        localGrant.set(true)
        return try { action() } finally { localGrant.remove() }
    }

    override fun isAuthorized(reviewerId: String): Boolean =
        reviewerId == "tv-owner" && localGrant.get() == true

    private fun save(value: State): Boolean = try {
        persistence.write(encode(value))
        loaded = Loaded.Ready(value)
        true
    } catch (_: Exception) { loaded = Loaded.Unavailable; false }

    private fun valid(pin: CharArray): Boolean = pin.size in 8..12 &&
        pin.all { it in '0'..'9' } && pin.toSet().size >= 4 &&
        !(1 until pin.size).all { pin[it].code == pin[it - 1].code + 1 } &&
        !(1 until pin.size).all { pin[it].code == pin[it - 1].code - 1 }

    private fun derive(pin: CharArray, salt: ByteArray): ByteArray {
        val spec = PBEKeySpec(pin, salt, 210_000, 256)
        return try { SecretKeyFactory.getInstance("PBKDF2WithHmacSHA256")
            .generateSecret(spec).encoded } finally { spec.clearPassword() }
    }

    private fun encode(value: State) = JSONObject()
        .put("schema", 1)
        .put("salt", Base64.getEncoder().encodeToString(value.salt))
        .put("verifier", Base64.getEncoder().encodeToString(value.verifier))
        .put("attempts", value.attempts).put("lockouts", value.lockouts)
        .put("locked_until_ms", value.lockedUntilMs)
        .put("last_attempt_ms", value.lastAttemptMs)
        .toString().toByteArray(Charsets.UTF_8)

    private fun decode(bytes: ByteArray): State {
        require(bytes.size in 20..4096)
        val json = JSONObject(String(bytes, Charsets.UTF_8))
        require(json.getInt("schema") == 1)
        val value = State(Base64.getDecoder().decode(json.getString("salt")),
            Base64.getDecoder().decode(json.getString("verifier")),
            json.getInt("attempts"), json.getInt("lockouts"),
            json.getLong("locked_until_ms"), json.getLong("last_attempt_ms"))
        require(value.salt.size == 32 && value.verifier.size == 32 &&
            value.attempts in 0..5 && value.lockouts in 0..4 &&
            value.lockedUntilMs >= 0 && value.lastAttemptMs >= 0)
        return value
    }
}
