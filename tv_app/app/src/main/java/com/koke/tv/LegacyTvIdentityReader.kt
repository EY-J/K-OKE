package com.koke.tv

import android.content.Context
import android.util.AtomicFile
import org.json.JSONObject
import java.io.File
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/** Read-only migration of the former TV ID. V1 session material is never returned. */
internal class LegacyTvIdentityReader(context: Context) {
    private val file = AtomicFile(File(context.noBackupFilesDir, "koke-tv-pairing-v1.bin"))

    fun read(): String? = runCatching {
        val bytes = file.openRead().use { it.readBytes() }
        require(bytes.size > 28)
        val store = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        val key = store.getKey("koke.tv.pairing.v1", null) as? SecretKey
            ?: return null
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.DECRYPT_MODE, key, GCMParameterSpec(128, bytes.copyOfRange(0, 12)))
        val json = JSONObject(String(cipher.doFinal(bytes.copyOfRange(12, bytes.size)), Charsets.UTF_8))
        json.getString("tv_id").takeIf { Regex("^[A-Za-z0-9_-]{16,80}$").matches(it) }
    }.getOrNull()
}
