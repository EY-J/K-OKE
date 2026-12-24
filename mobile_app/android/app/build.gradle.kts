import java.io.File
import java.security.KeyStore
import java.security.PrivateKey

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Release credentials are supplied only by the local shell or CI secret store.
val releaseStorePath = providers.environmentVariable("KOKE_MOBILE_RELEASE_STORE_FILE").orNull
val releaseStorePassword = providers.environmentVariable("KOKE_MOBILE_RELEASE_STORE_PASSWORD").orNull
val releaseKeyAlias = providers.environmentVariable("KOKE_MOBILE_RELEASE_KEY_ALIAS").orNull
val releaseKeyPassword = providers.environmentVariable("KOKE_MOBILE_RELEASE_KEY_PASSWORD").orNull
val releaseSigningComplete = listOf(releaseStorePath, releaseStorePassword,
    releaseKeyAlias, releaseKeyPassword).all { !it.isNullOrBlank() }
val releaseStore = releaseStorePath?.takeIf { it.isNotBlank() }?.let(::File)

android {
    namespace = "com.koke.mobile"
    // API 37 is already installed locally and supported by AGP 9.3.
    compileSdk = 37
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.koke.mobile"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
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
        release {
            signingConfig = signingConfigs.getByName("release")
        }
    }
}

val verifyReleaseSigning = tasks.register("verifyReleaseSigning") {
    doLast {
        check(releaseSigningComplete) {
            "Mobile release signing is incomplete. Set all KOKE_MOBILE_RELEASE_* environment variables."
        }
        check(releaseStore!!.isAbsolute && releaseStore.isFile) {
            "Mobile release keystore must be an existing absolute file."
        }
        check(!releaseStore.canonicalFile.toPath().startsWith(
            rootProject.rootDir.parentFile.parentFile.canonicalFile.toPath())) {
            "Mobile release keystore must be outside the repository."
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
            "Mobile release keystore, alias, or passwords are invalid."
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

flutter {
    source = "../.."
}

dependencies {
    implementation("com.google.zxing:core:3.5.4")
}
