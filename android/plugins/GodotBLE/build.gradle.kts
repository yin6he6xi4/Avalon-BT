plugins {
    id("com.android.library")
    id("org.jetbrains.kotlin.android")
}

android {
    namespace   = "com.avalon.ble"
    compileSdk  = 34

    defaultConfig {
        minSdk = 23
    }

    buildTypes {
        release {
            isMinifyEnabled = false
        }
    }
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    kotlinOptions {
        jvmTarget = "17"
    }
}

repositories {
    google()
    mavenCentral()
}

dependencies {
    compileOnly("org.godotengine:godot:4.2.0.stable")
}

// After build, copy output .aar to the plugin folder:
//   cp build/outputs/aar/GodotBLE-release.aar ../GodotBLEPlugin.aar
