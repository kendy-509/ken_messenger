plugins {
    id("com.android.application")
    id("dev.flutter.flutter-gradle-plugin")
}

// Firebase: google-services.json Kendy mete nan android/app/.
// Si fichye a poko la, build la pase kanmenm (push la rete an atant).
if (file("google-services.json").exists()) {
    apply(plugin = "com.google.gms.google-services")
}
android {
    namespace = "com.kendy.ken_messenger"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        // flutter_local_notifications mande core library desugaring.
        isCoreLibraryDesugaringEnabled = true
    }
    defaultConfig {
        applicationId = "com.kendy.ken_messenger"
        minSdk = maxOf(flutter.minSdkVersion, 24)
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }
    buildTypes {
        release { signingConfig = signingConfigs.getByName("debug") }
    }
    lint {
        // Lint vital AGP krache (List.removeLast, Java 21) sou plugin yo
        // nan build release la; Analyze + tes yo rete verifikasyon an.
        checkReleaseBuilds = false
    }
}
dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}
kotlin { compilerOptions { jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17 } }
flutter { source = "../.." }
