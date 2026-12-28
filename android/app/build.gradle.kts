import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// The key of the release packages. android/key.properties exists only on the
// machine that builds them; git ignores it (see key.properties.example). The
// key itself lies outside the repository.
val keyProperties = Properties().apply {
    val file = rootProject.file("key.properties")
    if (file.exists()) file.inputStream().use { load(it) }
}
val releaseKey: String? = keyProperties.getProperty("storeFile")?.trim()?.takeIf { it.isNotEmpty() }

android {
    namespace = "app.axtop.family"
    // flutter_local_notifications needs 37 and core library desugaring.
    compileSdk = 37
    ndkVersion = flutter.ndkVersion

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // Google Play ties the app to this for good; with another one it
        // would be another app.
        applicationId = "app.axtop.family"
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
        if (releaseKey != null) {
            create("release") {
                storeFile = file(releaseKey)
                storePassword = keyProperties.getProperty("storePassword")
                keyAlias = keyProperties.getProperty("keyAlias")
                keyPassword = keyProperties.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            // Without the key an APK for trying out still builds, signed with
            // the debug key. A bundle does not (see signReleaseBundle below).
            signingConfig = signingConfigs.getByName(if (releaseKey != null) "release" else "debug")
        }
    }
}

// Google Play takes no bundle with the debug key; say so before the upload.
tasks.matching { it.name == "signReleaseBundle" }.configureEach {
    doFirst {
        if (releaseKey == null) {
            throw GradleException(
                "Kein Signaturschlüssel: android/key.properties fehlt (Vorlage: key.properties.example).",
            )
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.5")
    // Reads the QR code of a pairing (ScanActivity). Neither needs the
    // services of Google.
    implementation("com.google.zxing:core:3.6.0")
    implementation("androidx.camera:camera-camera2:1.7.0")
    implementation("androidx.camera:camera-lifecycle:1.7.0")
    implementation("androidx.camera:camera-view:1.7.0")
}
