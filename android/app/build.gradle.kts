import java.util.Properties
import java.io.FileInputStream

plugins {
    id("com.android.application")
    kotlin("android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
    id("com.google.gms.google-services")
}

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}

android {
    namespace = "com.savina.powerquality.power_quality_analysis"
    compileSdk = 36
    ndkVersion = flutter.ndkVersion

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.savina.enterprise.platform"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = 36
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        create("release") {
            keyAlias = keystoreProperties["keyAlias"] as String?
            keyPassword = keystoreProperties["keyPassword"] as String?
            storeFile = keystoreProperties["storeFile"]?.let { file(it) }
            storePassword = keystoreProperties["storePassword"] as String?
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("release")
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

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
    // Ghi âm cuộc gọi (CallRecording.kt) dùng kiểu `org.webrtc.audio.JavaAudioDeviceModule`: chỉ để biên dịch, lúc chạy dùng
    // đúng bản mà flutter_webrtc đã kéo vào (cùng phiên bản trong android/build.gradle của flutter_webrtc 1.6.3); không thêm gì vào APK.
    compileOnly("io.github.webrtc-sdk:android:150.7871.04")
    // CallAwareMessagingService kế thừa FlutterFirebaseMessagingService (firebase_messaging): chỉ để biên dịch (kiểu RemoteMessage /
    // FirebaseMessagingService), lúc chạy dùng đúng bản plugin đã kéo vào (cùng BoM 35.1.0 của firebase_core 5.1.0); không thêm gì vào APK.
    compileOnly(platform("com.google.firebase:firebase-bom:35.1.0"))
    compileOnly("com.google.firebase:firebase-messaging")
}

flutter {
    source = "../.."
}
