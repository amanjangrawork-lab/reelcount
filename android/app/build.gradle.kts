import java.util.Base64

// Side-load signing identity.
//
// Release builds share the committed development key from the v1 repo, so a v2
// release installs over a v1 release (same app id, same signature) and keeps
// its counts and settings. The key is stored as base64 text because *.jks is
// git-ignored. It is a DEVELOPMENT key: use a private release keystore before
// any Play Store distribution.
val devKeystoreFile = file("reelcount-dev.jks")
val devKeystoreBase64 = file("reelcount-dev.jks.base64")
if (!devKeystoreFile.exists() && devKeystoreBase64.exists()) {
    devKeystoreFile.writeBytes(Base64.getDecoder().decode(devKeystoreBase64.readText().trim()))
}

plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    id("com.google.devtools.ksp")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.reelcount"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.reelcount"
        // The accessibility service and Room need Android 10 or newer, as in the
        // React Native app.
        minSdk = 29
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        create("release") {
            storeFile = devKeystoreFile
            storePassword = "reelcountdev"
            keyAlias = "reelcount"
            keyPassword = "reelcountdev"
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("release")
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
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
    // Kotlin + AndroidX basics.
    implementation("androidx.core:core-ktx:1.17.0")
    implementation("androidx.appcompat:appcompat:1.7.1")

    // Coroutines for database work off the main thread.
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.10.2")

    // Room persistence.
    implementation("androidx.room:room-runtime:2.8.5")
    implementation("androidx.room:room-ktx:2.8.5")
    ksp("androidx.room:room-compiler:2.8.5")

    // Unit tests run on the JVM. org.json is stubbed in android.jar, so the real
    // implementation is supplied for tests that cover the per-app JSON encoding.
    testImplementation("junit:junit:4.13.2")
    testImplementation("org.json:json:20240303")
}

// Room schema export: committed under android/app/schemas so migrations can be
// written and tested against the real schema instead of guessing.
ksp {
    arg("room.schemaLocation", "$projectDir/schemas")
}
