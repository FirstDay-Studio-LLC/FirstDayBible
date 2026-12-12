import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "app.firstdaystudio.bible"
    // flutter_local_notifications (daily reminder) needs compile SDK 37.
    compileSdk = maxOf(flutter.compileSdkVersion, 37)
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        // Needed by flutter_local_notifications for scheduled reminders.
        isCoreLibraryDesugaringEnabled = true
    }

    defaultConfig {
        applicationId = "app.firstdaystudio.bible"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        val driveRedirectScheme = (project.findProperty("googleDriveRedirectScheme") as String?)
            ?.takeIf { it.isNotBlank() }
            ?: "app.firstdaystudio.bible"
        manifestPlaceholders["googleDriveRedirectScheme"] = driveRedirectScheme
    }

    signingConfigs {
        val keyProperties = Properties().apply {
            val f = rootProject.file("key.properties")
            if (f.exists()) FileInputStream(f).use { load(it) }
        }
        fun releaseKeyValue(property: String, env: String): String? =
            (keyProperties.getProperty(property) ?: providers.environmentVariable(env).orNull)
                ?.takeIf { it.isNotBlank() }

        val releaseStoreFile = releaseKeyValue("storeFile", "FIRSTDAY_BIBLE_ANDROID_KEYSTORE_FILE")
        val releaseStorePassword = releaseKeyValue("storePassword", "FIRSTDAY_BIBLE_ANDROID_KEYSTORE_PASSWORD")
        val releaseKeyAlias = releaseKeyValue("keyAlias", "FIRSTDAY_BIBLE_ANDROID_KEY_ALIAS")
        val releaseKeyPassword = releaseKeyValue("keyPassword", "FIRSTDAY_BIBLE_ANDROID_KEY_PASSWORD")

        if (releaseStoreFile != null &&
            (releaseStorePassword == null || releaseKeyAlias == null || releaseKeyPassword == null)
        ) {
            throw GradleException(
                "Release signing: a keystore is given but its password, key alias or key password is missing.",
            )
        }

        if (releaseStoreFile != null) {
            create("release") {
                storeFile = file(releaseStoreFile)
                storePassword = releaseStorePassword
                keyAlias = releaseKeyAlias
                keyPassword = releaseKeyPassword
            }
        }
    }

    buildTypes {
        release {
            val hasReleaseSigning = signingConfigs.findByName("release") != null
            signingConfig = signingConfigs.getByName(if (hasReleaseSigning) "release" else "debug")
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
