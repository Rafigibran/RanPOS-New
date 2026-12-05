pluginManagement {
    val flutterSdkPath =
        run {
            val properties = java.util.Properties()
            file("local.properties").inputStream().use { properties.load(it) }
            val flutterSdkPath = properties.getProperty("flutter.sdk")
            require(flutterSdkPath != null) { "flutter.sdk not set in local.properties" }
            flutterSdkPath
        }

    includeBuild("$flutterSdkPath/packages/flutter_tools/gradle")

    repositories {
        google()
        mavenCentral()
        gradlePluginPortal()
    }
}

plugins {
    id("dev.flutter.flutter-plugin-loader") version "1.0.0"
    id("com.android.application") version "8.11.1" apply false
    id("com.google.gms.google-services") version "4.4.4" apply false
    // Kotlin 2.4.21: Firebase Android BoM 35 libraries (pulled in by
    // firebase_auth 7.x) are compiled with Kotlin 2.4 metadata, which
    // the 2.2.20 plugin cannot read ("was compiled with an
    // incompatible version of Kotlin").
    id("org.jetbrains.kotlin.android") version "2.4.21" apply false
}

include(":app")
