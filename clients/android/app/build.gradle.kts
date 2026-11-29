import org.jetbrains.kotlin.gradle.dsl.JvmTarget

plugins {
    alias(libs.plugins.android.application)
    alias(libs.plugins.kotlin.android)
}

// The live web app; override with `-PappUrl=https://...` (or in gradle.properties).
val defaultAppUrl = "https://jumpstartproplus-production.up.railway.app"
val appUrl: String = providers.gradleProperty("appUrl").getOrElse(defaultAppUrl)

android {
    namespace = "dev.jumpstartproplus.android"
    compileSdk = 35

    defaultConfig {
        applicationId = "dev.jumpstartproplus.android"
        minSdk = 28
        targetSdk = 35
        versionCode = 1
        versionName = "0.1.0"

        buildConfigField("String", "APP_URL", "\"$appUrl\"")
        buildConfigField("String", "DEFAULT_APP_URL", "\"$defaultAppUrl\"")
    }

    buildTypes {
        release {
            isMinifyEnabled = false
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
        }
    }

    buildFeatures {
        buildConfig = true
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    lint {
        abortOnError = true
        warningsAsErrors = false
        checkReleaseBuilds = false
    }
}

kotlin {
    compilerOptions {
        jvmTarget.set(JvmTarget.JVM_17)
    }
}

dependencies {
    implementation(libs.hotwire.core)
    implementation(libs.hotwire.navigation.fragments)
    implementation(libs.androidx.appcompat)
    implementation(libs.material)
    implementation(libs.androidx.browser)

    testImplementation(libs.junit)
}
