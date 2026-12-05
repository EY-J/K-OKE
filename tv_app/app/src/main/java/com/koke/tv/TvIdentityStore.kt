package com.koke.tv

import android.content.Context
import android.util.AtomicFile
import java.io.File
import java.io.FileNotFoundException
import java.security.SecureRandom
import java.util.Base64

/** Stable public TV identifier; existing V2 credentials depend on its exact value. */
internal class TvIdentityStore(private val context: Context) {
    private val file = AtomicFile(File(context.noBackupFilesDir, "koke-tv-id-v2.txt"))

    fun loadOrCreate(): String {
        val existing = try { file.openRead().use { String(it.readBytes(), Charsets.UTF_8) } }
            catch (_: FileNotFoundException) { null }
        if (existing != null) {
            require(VALID.matches(existing)) { "Invalid persisted TV identity" }
            return existing
        }
        // The former V1 store also held the identifier used in every V2 invitation.
        // Read it once; never convert or reuse the former session credential.
        val legacyFile = File(context.noBackupFilesDir, "koke-tv-pairing-v1.bin")
        val migrated = if (legacyFile.exists()) {
            LegacyTvIdentityReader(context).read()
                ?: error("Existing TV identity cannot be read")
        } else {
            check(!File(context.noBackupFilesDir, "koke-tv-members-v2.bin").exists()) {
                "Saved V2 members exist without their TV identity"
            }
            null
        }
        val id = migrated ?: ByteArray(16).also(SecureRandom()::nextBytes).let {
            Base64.getUrlEncoder().withoutPadding().encodeToString(it)
        }
        require(VALID.matches(id))
        val output = file.startWrite()
        try {
            output.write(id.toByteArray(Charsets.UTF_8))
            file.finishWrite(output)
        } catch (error: Exception) {
            file.failWrite(output)
            throw error
        }
        return id
    }

    private companion object {
        val VALID = Regex("^[A-Za-z0-9_-]{16,80}$")
    }
}
