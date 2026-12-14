plugins {
    id("com.android.application")
    id("kotlin-android")
    id("dev.flutter.flutter-gradle-plugin")
}
val mapboxPublicToken = providers.gradleProperty("MAPBOX_PUBLIC_TOKEN").orNull
    ?: System.getenv("MAPBOX_PUBLIC_TOKEN")
    ?: ""
android {
    namespace = "com.libane.drivenav"
    compileSdk = 36
    ndkVersion = flutter.ndkVersion
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }
    defaultConfig {
        applicationId = "com.libane.drivenav"
        minSdk = 21
        targetSdk = 36
        versionCode = 1
        versionName = "0.1.0"
        resValue("string", "mapbox_access_token", mapboxPublicToken)
    }
}
flutter {
    source = "../.."
}
