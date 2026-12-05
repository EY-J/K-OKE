package com.koke.tv

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.AtomicFile
import org.json.JSONObject
import java.io.File
import java.io.FileNotFoundException
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

internal interface TvAuthorityPersistence {
    fun read(): ByteArray?
    fun write(bytes: ByteArray)
    fun hasActivationMarker(): Boolean = false
}

internal class AndroidSecureAuthorityPersistence(context: Context) : TvAuthorityPersistence {
    private val file = AtomicFile(File(context.noBackupFilesDir, "koke-tv-authority-v2.bin"))
    private val alias = "koke.tv.authority.v2"
    private fun store() = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
    override fun hasActivationMarker(): Boolean = store().containsAlias(alias)
    private fun key(): SecretKey {
        (store().getKey(alias, null) as? SecretKey)?.let { return it }
        return KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore").apply {
            init(KeyGenParameterSpec.Builder(alias,
                KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setKeySize(256).build())
        }.generateKey()
    }
    override fun read(): ByteArray? {
        val bytes = try { file.openRead().use { it.readBytes() } }
            catch (_: FileNotFoundException) { return null }
        require(bytes.size > 28)
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.DECRYPT_MODE, key(), GCMParameterSpec(128, bytes.copyOfRange(0, 12)))
        return cipher.doFinal(bytes.copyOfRange(12, bytes.size))
    }
    override fun write(bytes: ByteArray) {
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE, key())
        val output = file.startWrite()
        try { output.write(cipher.iv + cipher.doFinal(bytes)); file.finishWrite(output) }
        catch (error: Exception) { file.failWrite(output); throw error }
    }
}

/** Automatic TV-local cutover still requires a ready, independently validating session. */
internal data class TvCutoverReadiness(
    val sessionOpen: Boolean,
    val pinnedWssReady: Boolean,
    val tvApiKeyConfigured: Boolean,
    val independentVideoVerifierReady: Boolean,
    val v1ControllerDisconnected: Boolean,
) {
    fun isReady(): Boolean = sessionOpen && pinnedWssReady && tvApiKeyConfigured &&
        independentVideoVerifierReady && v1ControllerDisconnected
}

/** Persistent, one-way V1 to V2 authority latch. Corrupt storage blocks both modes. */
internal class TvSessionAuthority(private val persistence: TvAuthorityPersistence) {
    private enum class Mode { V1, V2, BLOCKED }
    private var mode = try {
        val bytes = persistence.read()
        if (bytes == null) {
            if (persistence.hasActivationMarker()) Mode.BLOCKED else Mode.V1
        } else {
            require(bytes.size in 2..1024)
            val json = JSONObject(String(bytes, Charsets.UTF_8))
            require(json.getInt("schema") == 1 && json.getString("mode") == "v2")
            Mode.V2
        }
    } catch (_: Exception) { Mode.BLOCKED }

    @Synchronized fun allowsV1Mutation(): Boolean = mode == Mode.V1
    @Synchronized fun allowsV2Mutation(): Boolean = mode == Mode.V2
    @Synchronized fun isBlocked(): Boolean = mode == Mode.BLOCKED

    /** Only the TV-local startup coordinator may call this; no network message reaches it. */
    @Synchronized fun activateV2(readiness: TvCutoverReadiness): Boolean {
        if (mode == Mode.V2) return true
        if (mode != Mode.V1 || !readiness.isReady()) return false
        return try {
            persistence.write(JSONObject().put("schema", 1).put("mode", "v2")
                .toString().toByteArray(Charsets.UTF_8))
            mode = Mode.V2
            true
        } catch (_: Exception) {
            // A Keystore marker may have been created before the file write failed.
            mode = if (runCatching { persistence.hasActivationMarker() }.getOrDefault(true))
                Mode.BLOCKED else Mode.V1
            false
        }
    }
}
