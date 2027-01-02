import java.util.Properties

// Release signing comes from a private keystore outside the repository.
// Put storeFile, storePassword, keyAlias and keyPassword in
// android/keystore.properties (git-ignored), or set the same names as
// environment variables. Without them, release builds fall back to the debug
// signing key so local builds still work.
val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("keystore.properties")
if (keystorePropertiesFile.exists()) {
    keystorePropertiesFile.inputStream().use { keystoreProperties.load(it) }
}

fun signingValue(name: String): String? =
    keystoreProperties.getProperty(name) ?: System.getenv(name)

val releaseStoreFile = signingValue("storeFile")?.let { rootProject.file(it) }
val hasReleaseKey = releaseStoreFile != null && releaseStoreFile.exists()

plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    id("com.google.devtools.ksp")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.reelcount"
    // androidx.core 1.20 requires compileSdk 37+. Keep targetSdk at Flutter's
    // default so runtime behaviour does not change with this bump.
    compileSdk = 37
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
        if (hasReleaseKey) {
            create("release") {
                storeFile = releaseStoreFile
                storePassword = signingValue("storePassword")
                keyAlias = signingValue("keyAlias")
                keyPassword = signingValue("keyPassword")
            }
        }
    }

    testOptions {
        unitTests.isIncludeAndroidResources = true
    }

    buildTypes {
        release {
            signingConfig =
                if (hasReleaseKey) {
                    signingConfigs.getByName("release")
                } else {
                    signingConfigs.getByName("debug")
                }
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
    implementation("androidx.core:core-ktx:1.20.0")
    implementation("androidx.appcompat:appcompat:1.8.0")

    // Coroutines for database work off the main thread.
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.11.0")

    // Room persistence.
    implementation("androidx.room:room-runtime:2.8.5")
    implementation("androidx.room:room-ktx:2.8.5")
    ksp("androidx.room:room-compiler:2.8.5")

    // Unit tests run on the JVM. org.json is stubbed in android.jar, so the real
    // implementation is supplied for tests that cover the per-app JSON encoding.
    testImplementation("junit:junit:4.13.2")
    testImplementation("org.json:json:20261213")

    // Room DAO tests run on the JVM with Robolectric, so no device is needed.
    testImplementation("androidx.room:room-testing:2.8.5")
    testImplementation("androidx.test:core:1.7.0")
    testImplementation("org.robolectric:robolectric:4.18.1")
}

// Room schema export: committed under android/app/schemas so migrations can be
// written and tested against the real schema instead of guessing.
ksp {
    arg("room.schemaLocation", "$projectDir/schemas")
}
