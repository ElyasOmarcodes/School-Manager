plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "af.schoolmanager.school_manager_mobile"
    // خبرتیاوو او اجازو کتابتونونه نوی SDK غواړي؛ زاړه تلیفونونه نه اغېزمنېږي.
    compileSdk = 37
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        // flutter_local_notifications په زړو اندرویدونو کې نوي وختونه کاروي.
        isCoreLibraryDesugaringEnabled = true
    }

    defaultConfig {
        // دا نوم مه بدلوه: پر نصب شوو تلیفونونو نوې نسخه پرې پېژندل کېږي.
        applicationId = "af.schoolmanager.school_manager_mobile"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildTypes {
        release {
            // ریښتینی لاسلیک په CI کې کېږي (`.github/workflows/build.yml`).
            signingConfig = signingConfigs.getByName("debug")
            // بې له دې د QR لوستونکی د کمپیوټر (x86) کوډ هم راوړي: ۶ MB
            // بېځایه، او پر داسې وسیله به اپ نصب شي خو نه پرانیستل کېږي.
            ndk { abiFilters += listOf("armeabi-v7a", "arm64-v8a") }
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.5")
}

flutter {
    source = "../.."
}
