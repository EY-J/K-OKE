package com.koke.tv

import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import java.math.BigInteger
import java.net.Socket
import java.security.KeyPairGenerator
import java.security.KeyStore
import java.security.MessageDigest
import java.security.PrivateKey
import java.security.SecureRandom
import java.security.cert.X509Certificate
import java.security.spec.ECGenParameterSpec
import java.util.Base64
import java.util.Date
import javax.net.ssl.SSLEngine
import javax.net.ssl.SSLContext
import javax.net.ssl.X509ExtendedKeyManager
import javax.security.auth.x500.X500Principal

/** Persistent, non-exportable TV TLS identity. Invalid or expired identities fail closed. */
internal class TvTlsIdentity {
    private val alias = "koke.tv.v2.tls.ec1"
    private val store = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
    private val random = SecureRandom()

    init {
        if (!store.containsAlias(alias)) {
            val now = System.currentTimeMillis()
            KeyPairGenerator.getInstance(KeyProperties.KEY_ALGORITHM_EC, "AndroidKeyStore").apply {
                initialize(KeyGenParameterSpec.Builder(alias,
                    KeyProperties.PURPOSE_SIGN or KeyProperties.PURPOSE_VERIFY)
                    .setAlgorithmParameterSpec(ECGenParameterSpec("secp256r1"))
                    .setDigests(KeyProperties.DIGEST_SHA256, KeyProperties.DIGEST_NONE)
                    .setCertificateSubject(X500Principal("CN=K-OKE TV"))
                    .setCertificateSerialNumber(BigInteger(120, random).max(BigInteger.ONE))
                    .setCertificateNotBefore(Date(now - 86_400_000L))
                    .setCertificateNotAfter(Date(now + 10L * 365 * 86_400_000L))
                    .setUserAuthenticationRequired(false)
                    .build())
                generateKeyPair()
            }
        }
    }

    private val certificate: X509Certificate = (store.getCertificate(alias) as? X509Certificate)
        ?: error("V2 TLS certificate unavailable")
    private val privateKey: PrivateKey = (store.getKey(alias, null) as? PrivateKey)
        ?: error("V2 TLS private key unavailable")

    val fingerprint: String
    val sslContext: SSLContext

    init {
        certificate.checkValidity()
        certificate.verify(certificate.publicKey)
        require(certificate.publicKey.algorithm == "EC" && privateKey.algorithm == "EC")
        fingerprint = Base64.getUrlEncoder().withoutPadding().encodeToString(
            MessageDigest.getInstance("SHA-256").digest(certificate.encoded))
        val manager = object : X509ExtendedKeyManager() {
            override fun getClientAliases(keyType: String?, issuers: Array<java.security.Principal>?) = null
            override fun chooseClientAlias(keyTypes: Array<out String>?, issuers: Array<java.security.Principal>?, socket: Socket?) = null
            override fun getServerAliases(keyType: String?, issuers: Array<java.security.Principal>?) =
                if (keyType?.startsWith("EC") == true) arrayOf(alias) else null
            override fun chooseServerAlias(keyType: String?, issuers: Array<java.security.Principal>?, socket: Socket?) =
                if (keyType?.startsWith("EC") == true) alias else null
            override fun chooseEngineServerAlias(keyType: String?, issuers: Array<java.security.Principal>?, engine: SSLEngine?) =
                if (keyType?.startsWith("EC") == true) alias else null
            override fun getCertificateChain(requested: String?) =
                if (requested == alias) arrayOf(certificate) else null
            override fun getPrivateKey(requested: String?) = if (requested == alias) privateKey else null
        }
        sslContext = SSLContext.getInstance("TLS").apply { init(arrayOf(manager), null, random) }
    }
}
