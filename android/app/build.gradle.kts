import java.util.Properties
import java.io.FileInputStream

plugins {
    id("com.android.application")
    id("com.google.gms.google-services")
    id("com.google.firebase.crashlytics")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Release signing: create android/key.properties (git-ignored) with
//   storePassword=...  keyPassword=...  keyAlias=upload  storeFile=/abs/path/upload-keystore.jks
// See https://docs.flutter.dev/deployment/android#signing-the-app
val keystorePropertiesFile = rootProject.file("key.properties")
val keystoreProperties = Properties()
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}

android {
    namespace = "com.jodolibrary.app"
    compileSdk = 37
    ndkVersion = flutter.ndkVersion

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.jodolibrary.app"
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

    signingConfigs {
        if (keystorePropertiesFile.exists()) {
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
            // Uses the real upload key when android/key.properties exists;
            // falls back to debug keys so local `flutter run --release` still works.
            // Never upload a debug-signed build to the Play Store.
            signingConfig = if (keystorePropertiesFile.exists()) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
            isMinifyEnabled = true
            isShrinkResources = true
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

// Automatically mirror release AAB to local Play Store release folder when present
afterEvaluate {
    tasks.named("bundleRelease").configure {
        doLast {
            val playStoreAabDir = file("E:/1. Jodo_library/playstore setup/.aab file")
            if (playStoreAabDir.exists() && playStoreAabDir.isDirectory) {
                val sourceAab = layout.buildDirectory.file("outputs/bundle/release/app-release.aab").get().asFile
                if (sourceAab.exists()) {
                    val vName = android.defaultConfig.versionName ?: "1.0.0"
                    val vCode = android.defaultConfig.versionCode ?: 1
                    val dest = File(playStoreAabDir, "jodolibrary-v${vName}+${vCode}.aab")
                    sourceAab.copyTo(dest, overwrite = true)
                    println("Copied release AAB to: ${dest.absolutePath}")
                }
            }
        }
    }
}
