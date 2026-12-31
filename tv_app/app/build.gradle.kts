import java.io.File
import java.security.KeyStore
import java.security.PrivateKey

plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    id("org.jetbrains.kotlin.plugin.compose")
}

// TV release signing is independent of the phone signing identity.
val releaseStorePath = providers.environmentVariable("KOKE_TV_RELEASE_STORE_FILE").orNull
val releaseStorePassword = providers.environmentVariable("KOKE_TV_RELEASE_STORE_PASSWORD").orNull
val releaseKeyAlias = providers.environmentVariable("KOKE_TV_RELEASE_KEY_ALIAS").orNull
val releaseKeyPassword = providers.environmentVariable("KOKE_TV_RELEASE_KEY_PASSWORD").orNull
val releaseSigningComplete = listOf(releaseStorePath, releaseStorePassword,
    releaseKeyAlias, releaseKeyPassword).all { !it.isNullOrBlank() }
val releaseStore = releaseStorePath?.takeIf { it.isNotBlank() }?.let(::File)

android {
    namespace = "com.koke.tv"
    compileSdk = 37

    defaultConfig {
        applicationId = "com.koke.tv"
        minSdk = 23
        targetSdk = 36
        versionCode = 10
        versionName = "0.5.9"
        val youtubeTvKey = System.getenv("YOUTUBE_TV_API_KEY")?.trim().orEmpty()
        require(youtubeTvKey.isEmpty() || Regex("^[A-Za-z0-9_-]{30,60}$").matches(youtubeTvKey)) {
            "YOUTUBE_TV_API_KEY has an invalid format"
        }
        buildConfigField("String", "YOUTUBE_TV_API_KEY", "\"$youtubeTvKey\"")
    }

    buildFeatures {
        compose = true
        buildConfig = true
    }

    signingConfigs {
        create("release") {
            if (releaseSigningComplete) {
                storeFile = releaseStore
                storePassword = releaseStorePassword
                keyAlias = releaseKeyAlias
                keyPassword = releaseKeyPassword
            }
        }
    }

    buildTypes {
        getByName("debug") {
            val requested = providers.gradleProperty("koke.v2DebugSharedWrites").orNull
            require(requested == null || requested == "true" || requested == "false") {
                "koke.v2DebugSharedWrites must be true or false"
            }
            buildConfigField("boolean", "V2_TEST_WRITES_REQUESTED", (requested == "true").toString())
        }
        getByName("release") {
            // A release build cannot enable the development shared-write path.
            buildConfigField("boolean", "V2_TEST_WRITES_REQUESTED", "false")
            signingConfig = signingConfigs.getByName("release")
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
}

val verifyReleaseSigning = tasks.register("verifyReleaseSigning") {
    doLast {
        check(releaseSigningComplete) {
            "TV release signing is incomplete. Set all KOKE_TV_RELEASE_* environment variables."
        }
        check(releaseStore!!.isAbsolute && releaseStore.isFile) {
            "TV release keystore must be an existing absolute file."
        }
        check(!releaseStore.canonicalFile.toPath().startsWith(
            rootProject.rootDir.parentFile.canonicalFile.toPath())) {
            "TV release keystore must be outside the repository."
        }
        val signingKeyValid = try {
            val keyStore = KeyStore.getInstance("JKS")
            releaseStore.inputStream().use { keyStore.load(it, releaseStorePassword!!.toCharArray()) }
            keyStore.isKeyEntry(releaseKeyAlias!!) &&
                keyStore.getKey(releaseKeyAlias, releaseKeyPassword!!.toCharArray()) is PrivateKey
        } catch (_: Exception) {
            false
        }
        check(signingKeyValid) {
            "TV release keystore, alias, or passwords are invalid."
        }
    }
}
tasks.matching { it.name in setOf("preReleaseBuild", "assembleRelease", "bundleRelease") }
    .configureEach { dependsOn(verifyReleaseSigning) }

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

dependencies {
    implementation(platform("androidx.compose:compose-bom:2026.09.00"))
    implementation("androidx.compose.foundation:foundation")
    implementation("androidx.compose.ui:ui")
    implementation("androidx.activity:activity-compose:1.13.0")
    implementation("org.java-websocket:Java-WebSocket:1.6.0")
    implementation("com.google.zxing:core:3.5.4")
    testImplementation("junit:junit:4.13.2")
    testImplementation("org.json:json:20240303")
}
