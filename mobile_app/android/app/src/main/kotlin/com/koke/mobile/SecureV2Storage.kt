package com.koke.mobile

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.AtomicFile
import java.io.File
import java.io.FileNotFoundException
import java.security.KeyStore
import java.util.Base64
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.Mac
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec
import javax.crypto.spec.SecretKeySpec

/** Separate encrypted no-backup file for the V2 participant credential. */
internal class SecureV2Storage(context: Context) {
    private val file = AtomicFile(File(context.noBackupFilesDir, "koke-phone-member-v2.bin"))
    private val alias = "koke.phone.member.v2"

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

    fun read(): String? {
        val bytes = try { file.openRead().use { it.readBytes() } }
            catch (_: FileNotFoundException) { return null }
            catch (_: Exception) { throw IllegalStateException("Saved TV pairing is unreadable") }
        return try {
            require(bytes.size > 28)
            val cipher = Cipher.getInstance("AES/GCM/NoPadding")
            cipher.init(Cipher.DECRYPT_MODE, key(), GCMParameterSpec(128, bytes.copyOfRange(0, 12)))
            String(cipher.doFinal(bytes.copyOfRange(12, bytes.size)), Charsets.UTF_8)
        } catch (_: Exception) { throw IllegalStateException("Saved TV pairing is unreadable") }
    }

    fun write(value: String) {
        require(value.length in 80..4096)
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE, key())
        val bytes = cipher.iv + cipher.doFinal(value.toByteArray(Charsets.UTF_8))
        val output = file.startWrite()
        try { output.write(bytes); file.finishWrite(output) }
        catch (error: Exception) { file.failWrite(output); throw error }
    }

    fun delete() = file.delete()

    fun decryptJoin(secret: String, transcript: String, sealed: String): String {
        require(transcript.startsWith("koke-v2-join|") && transcript.length < 512)
        val rawSecret = Base64.getUrlDecoder().decode(secret)
        require(rawSecret.size >= 20)
        val mac = Mac.getInstance("HmacSHA256")
        mac.init(SecretKeySpec(rawSecret, "HmacSHA256"))
        val keyBytes = mac.doFinal("$transcript|credential-key".toByteArray(Charsets.UTF_8))
        val bytes = Base64.getUrlDecoder().decode(sealed)
        require(bytes.size in 29..4096)
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.DECRYPT_MODE, SecretKeySpec(keyBytes, "AES"),
            GCMParameterSpec(128, bytes.copyOfRange(0, 12)))
        cipher.updateAAD(transcript.toByteArray(Charsets.UTF_8))
        return String(cipher.doFinal(bytes.copyOfRange(12, bytes.size)), Charsets.UTF_8)
    }
}
