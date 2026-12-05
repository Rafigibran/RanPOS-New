import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    id("kotlin-android")
    // Reads android/app/google-services.json (the Firebase project
    // for this package) into the native Firebase config. The Dart
    // options passed at initializeApp still win when build
    // defines are present; this plugin is the fallback when they
    // are not, so the APK works from the committed file alone.
    id("com.google.gms.google-services")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Release signing uses one fixed key, never the debug key.
// The keystore and its passwords are never committed: they live
// in android/key.properties (ignored by git), written by CI from
// GitHub Secrets. When key.properties is missing or incomplete,
// local builds keep the old debug-signed behaviour so a plain
// `flutter run --release` still works. An update installs over
// an older build only when both were signed with the same key,
// so CI must always sign with the same release keystore; see
// docs/signing-setup.md.
val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    FileInputStream(keystorePropertiesFile).use { stream ->
        keystoreProperties.load(stream)
    }
}
val hasReleaseKey = listOf(
    "storeFile",
    "storePassword",
    "keyAlias",
    "keyPassword",
).all { name -> !(keystoreProperties[name] as String?).isNullOrBlank() }

android {
    namespace = "com.rafdevplay.ranpos"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    // Kotlin 2.4 removed the String form of kotlinOptions.jvmTarget;
    // the compilerOptions DSL is required.
    kotlin {
        compilerOptions {
            jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
        }
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.rafdevplay.ranpos"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (hasReleaseKey) {
            create("release") {
                storeFile = file(keystoreProperties["storeFile"] as String)
                storePassword = keystoreProperties["storePassword"] as String
                keyAlias = keystoreProperties["keyAlias"] as String
                keyPassword = keystoreProperties["keyPassword"] as String
            }
        }
    }

    buildTypes {
        release {
            signingConfig = if (hasReleaseKey) {
                signingConfigs.getByName("release")
            } else {
                // No release key configured: local debug signing, as before.
                signingConfigs.getByName("debug")
            }
        }
    }
}

flutter {
    source = "../.."
}
