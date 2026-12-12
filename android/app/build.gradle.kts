plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "cc.skysparkle.matewave"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "cc.skysparkle.matewave"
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

    // AGP 9 forbids android:extractNativeLibs in the manifest; this
    // is its replacement. It keeps the bundled Stockfish binary
    // extracted on install so the app can execute it.
    packaging {
        jniLibs {
            useLegacyPackaging = true
        }
    }

    // Stable release signing: the same key every build, so a new
    // APK installs over the old one. CI decodes the keystore from
    // the KEYSTORE_BASE64 secret into android/app/release.jks.
    signingConfigs {
        create("release") {
            val keystore = file("release.jks")
            if (keystore.exists()) {
                storeFile = keystore
                storePassword = System.getenv("KEYSTORE_PASSWORD") ?: "chesskhalid2026"
                keyAlias = "chesskhalid"
                keyPassword = System.getenv("KEYSTORE_PASSWORD") ?: "chesskhalid2026"
            }
        }
    }

    buildTypes {
        release {
            signingConfig =
                if (file("release.jks").exists()) {
                    signingConfigs.getByName("release")
                } else {
                    signingConfigs.getByName("debug")
                }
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

