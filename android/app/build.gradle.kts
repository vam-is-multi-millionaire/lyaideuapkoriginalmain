import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Release signing is read from android/key.properties, which is kept out of
// version control. Without that file the release build falls back to debug
// keys, so `flutter run --release` and CI smoke builds keep working.
val keystorePropertiesFile = rootProject.file("key.properties")
val keystoreProperties = Properties().apply {
    if (keystorePropertiesFile.exists()) {
        load(FileInputStream(keystorePropertiesFile))
    }
}

// R8 shrinking and resource shrinking are switched on by the Flutter Gradle
// plugin for the release build type, which also picks up the default
// ProGuard file, Flutter's own rules and app/proguard-rules.pro.
android {
    namespace = "com.lyaideu.app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        // flutter_local_notifications uses java.time and java.util.function on
        // the notification code paths. Those are API 26 and API 24 APIs, and
        // this app supports API 24, so they have to be desugared down. Without
        // this the app builds and then throws NoClassDefFoundError the first
        // time a notification is posted.
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.lyaideu.app"
        // webview_flutter requires API 24 or newer.
        minSdk = 24
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (keystorePropertiesFile.exists()) {
            create("release") {
                keyAlias = keystoreProperties["keyAlias"] as String
                keyPassword = keystoreProperties["keyPassword"] as String
                storeFile = keystoreProperties["storeFile"]?.let { file(it) }
                storePassword = keystoreProperties["storePassword"] as String
            }
        }
    }

    buildTypes {
        debug {
            // Sign debug builds with the release key whenever it exists, so a
            // phone holding a release APK and a `flutter run` debug APK stop
            // refusing to replace each other. Android ties an install to its
            // signing key: a debug-signed `flutter run` over a release-signed
            // install fails with INSTALL_FAILED_UPDATE_INCOMPATIBLE, the run
            // dies, and the phone is left running a stale install — whose
            // splash screen predates whatever code was just written, which
            // reads exactly like "the animation doesn't show". Sharing the key
            // makes every install replace every other install, in both
            // directions. It also unifies the SHA-1 the app reports, so Google
            // sign-in behaves the same under `flutter run` as in release.
            //
            // Without android/key.properties there is no release key to share
            // and this keeps Flutter's default debug keys, exactly as before.
            if (keystorePropertiesFile.exists()) {
                signingConfig = signingConfigs.getByName("release")
            }
        }
        release {
            signingConfig = signingConfigs.getByName(
                if (keystorePropertiesFile.exists()) "release" else "debug"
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
    // The desugared java.time and java.util.function the notification plugin
    // needs. The version is pinned to the one the plugin itself compiles
    // against, so the two halves cannot disagree.
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}