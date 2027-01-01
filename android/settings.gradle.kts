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
    id("com.android.application") version "9.3.1" apply false
    // Pinned below 2.5.0: CodeQL's Kotlin extractor rejects 2.5.0
    // ("supports versions below 2.4.30"), which breaks the CodeQL build.
    // Bump once CodeQL supports it; Dependabot PR for 2.5.0 stays open.
    id("org.jetbrains.kotlin.android") version "2.4.20" apply false
    id("com.google.devtools.ksp") version "2.3.16" apply false
}

include(":app")
