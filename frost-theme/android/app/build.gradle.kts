plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "tech.frostbyte.frosttheme"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        // Desugaring untuk flutter_local_notifications (SEC-OPS)
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_11
        targetCompatibility = JavaVersion.VERSION_11
    }

    // Lint vital crash di plugin google_sign_in_android (CommentDetector /
    // List.removeLast) saat build release di CI. Nonaktifkan lint release
    // agar APK bisa dibangun; tidak mengubah perilaku aplikasi.
    lint {
        checkReleaseBuilds = false
    }

    defaultConfig {
        applicationId = "tech.frostbyte.frosttheme"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        ndk {
            // proot binary hanya arm64 untuk saat ini
            abiFilters += listOf("arm64-v8a")
        }
    }

    // Wajib agar .so di jniLibs diekstrak dan bisa dieksekusi
    packaging {
        jniLibs {
            useLegacyPackaging = true
        }
        resources {
            excludes += "META-INF/versions/9/OSGI-INF/MANIFEST.MF"
        }
    }

    buildTypes {
        release {
            // TODO: Add your own signing config for the release build.
            signingConfig = signingConfigs.getByName("debug")
            // Aturan keep untuk Shizuku (dipakai lewat refleksi di ShellRunner).
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_11
    }
}

flutter {
    source = "../.."
}

dependencies {
    // Shizuku for elevated permissions without full root
    implementation("dev.rikka.shizuku:api:13.1.5")
    implementation("dev.rikka.shizuku:provider:13.1.5")
    // NotificationCompat untuk sesi latar (TerminalService) dan Termux:API
    implementation("androidx.core:core-ktx:1.13.1")
    // Klien ADB di dalam app (aktivasi lewat Debugging nirkabel); Conscrypt untuk TLS pairing.
    implementation("com.github.MuntashirAkon:libadb-android:3.1.1")
    implementation("org.conscrypt:conscrypt-android:2.5.3")
    // Desugaring (Android 12+ APIs di library notifikasi)
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.0.4")
}
