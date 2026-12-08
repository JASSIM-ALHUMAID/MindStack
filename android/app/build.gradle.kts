import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Release signing. android/key.properties and the keystore are never
// committed (see .gitignore); docs/phase4/release.md explains how to create
// them. Without the file the release build is signed with the debug key, so
// CI and classmates can still build an installable APK.
val keystorePropertiesFile = rootProject.file("key.properties")
val keystoreProperties = Properties().apply {
    if (keystorePropertiesFile.exists()) {
        FileInputStream(keystorePropertiesFile).use { load(it) }
    }
}
val hasReleaseKey = keystorePropertiesFile.exists()

android {
    namespace = "com.example.mindstack"
    // flutter_local_notifications 23 compiles against API 37; the app still
    // targets flutter.targetSdkVersion and runs from minSdk below.
    compileSdk = 37
    ndkVersion = flutter.ndkVersion

    compileOptions {
        // Required by flutter_local_notifications for scheduled notifications
        // on older Android versions.
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.example.mindstack"
        // Android 7.0. ML Kit text recognition needs API 21; 24 is Flutter's
        // own default (flutter.minSdkVersion), fixed here so a Flutter
        // upgrade cannot change which phones can install the app.
        minSdk = 24
        targetSdk = flutter.targetSdkVersion
        // From the version in pubspec.yaml (version: name+code).
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (hasReleaseKey) {
            create("release") {
                keyAlias = keystoreProperties["keyAlias"] as String
                keyPassword = keystoreProperties["keyPassword"] as String
                storeFile = file(keystoreProperties["storeFile"] as String)
                storePassword = keystoreProperties["storePassword"] as String
            }
        }
    }

    buildTypes {
        release {
            signingConfig = if (hasReleaseKey) {
                signingConfigs.getByName("release")
            } else {
                logger.warn(
                    "android/key.properties not found: signing the release " +
                        "build with the debug key (fine for testing, not for a store).",
                )
                signingConfigs.getByName("debug")
            }
            // R8 stays off. With shrinking on, ML Kit's recogniser registrars
            // were removed and image OCR failed on the release APK (see the
            // Phase 4 report, sections 5 and 7). proguard-rules.pro holds the
            // rules needed if shrinking is turned on again; test OCR on a
            // release build before doing so.
            isMinifyEnabled = false
            isShrinkResources = false
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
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
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}
