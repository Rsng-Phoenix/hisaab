import java.util.Properties
import java.io.FileInputStream

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Release key lives outside the repo (path in HISAAB_KEY_PROPS). NEVER change it:
// a different key forces an uninstall on the phone, which wipes the app's data.
val keyPropsPath = System.getenv("HISAAB_KEY_PROPS") ?: "key.properties"
val keyProps = Properties().apply {
    val f = file(keyPropsPath)
    if (f.exists()) load(FileInputStream(f))
}

// Flutter's --target-platform names -> Android chip folders.
val flutterChips = mapOf("android-arm64" to "arm64-v8a", "android-arm" to "armeabi-v7a", "android-x64" to "x86_64")

android {
    namespace = "com.blackwolf.hisaab"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        // Needed by flutter_local_notifications (scheduled reminders).
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        applicationId = "com.blackwolf.hisaab"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = 28 // Android 9+: avoids the fingerprint prompt's Android 8 theme crash
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        create("release") {
            if (keyProps.isNotEmpty()) {
                storeFile = file(keyProps["storeFile"] as String)
                storePassword = keyProps["storePassword"] as String
                keyAlias = keyProps["keyAlias"] as String
                keyPassword = keyProps["keyPassword"] as String
            }
        }
    }

    buildTypes {
        release {
            if (keyProps.isEmpty()) throw GradleException("Release key not found at " + keyPropsPath)
            signingConfig = signingConfigs.getByName("release")
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
            // Plugins with native code (the ML Kit text reader) ship a copy per chip type, and Flutter's
            // plugin keeps three. When Flutter builds for chosen chips (--target-platform), keep only
            // those; a plain build or --split-per-abi is left as Flutter sets it.
            val chips = (project.findProperty("target-platform") as String?)
                ?.split(",")
                ?.mapNotNull { flutterChips[it.trim()] }
                .orEmpty()
            if (chips.isNotEmpty() && project.findProperty("split-per-abi") != "true") {
                ndk.abiFilters.clear()
                ndk.abiFilters += chips
            }
        }
        debug {
            // Same key for debug so a debug build can update a release install without wiping data.
            if (keyProps.isNotEmpty()) signingConfig = signingConfigs.getByName("release")
        }
    }
}

flutter {
    source = "../.."
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}
