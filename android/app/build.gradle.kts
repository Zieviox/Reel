plugins {
    id("com.android.application")
}

android {
    namespace = "dev.zieviox.reel"
    compileSdk {
        version = release(37) { minorApiLevel = 2 }
    }
    defaultConfig {
        applicationId = "dev.zieviox.reel"
        // 29: native thread-locals in a loaded library (Odin uses them).
        minSdk = 29
        // 34: Android 15 does not put the app under the status and
        // navigation bars (35+ does; Reel does not read the safe area yet).
        targetSdk = 34
        versionCode = ((findProperty("versionCode") as String?) ?: "1").toInt()
        versionName = (findProperty("versionName") as String?) ?: "0.1.0"
        ndk { abiFilters += listOf("arm64-v8a") }
    }
    sourceSets {
        // Fonts and layouts: SDL reads relative paths from the APK's assets.
        getByName("main").assets.directories.add("../../assets")
    }
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    packaging {
        jniLibs.useLegacyPackaging = true
    }
}

dependencies {
    // SDL's Java side (org.libsdl.app), from SDL's Android release.
    implementation(files("libs/sdl3.jar"))
}
