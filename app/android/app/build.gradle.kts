plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val mobileHostPin = System.getenv("ALABER_MOBILE_HOST_MANIFEST_SHA256") ?: ""
require(mobileHostPin.isEmpty() || mobileHostPin.matches(Regex("[a-f0-9]{64}"))) { "Invalid mobile host pin" }

val productionRelease = System.getenv("ALABER_PRODUCTION_RELEASE") == "true"
val offlineReviewBuild = System.getenv("ALABER_OFFLINE_REVIEW") == "true"
val ownerCandidateSigning = System.getenv("ALABER_OWNER_CANDIDATE_SIGNING") == "true"
require(!ownerCandidateSigning || (offlineReviewBuild && !productionRelease)) {
    "Owner candidate signing is for explicit non-production offline candidates only"
}
val ownerSigning = productionRelease || ownerCandidateSigning
require(!(productionRelease && mobileHostPin.isNotEmpty())) {
    "Mobile host authority is quarantined; production native-host release is not approved"
}
require(!(productionRelease && offlineReviewBuild)) {
    "Offline review builds cannot be production releases"
}
fun requiredSigningValue(name: String): String = System.getenv(name)?.takeIf(String::isNotBlank)
    ?: error("$name is required for production release")

android {
    namespace = "com.alaber.app"
    compileSdk = 37 // Required by the locked local-notifications plugin.
    ndkVersion = flutter.ndkVersion

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    buildFeatures { buildConfig = true }

    if (mobileHostPin.isNotEmpty()) {
        externalNativeBuild { cmake { path = file("CMakeLists.txt"); version = "3.22.1" } }
        packaging { jniLibs { useLegacyPackaging = true; keepDebugSymbols.add("**/libnode.so") } }
    }

    defaultConfig {
        buildConfigField("String", "MOBILE_HOST_PIN", "\"$mobileHostPin\"")
        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
        if (mobileHostPin.isNotEmpty()) {
            externalNativeBuild { cmake { arguments += "-DANDROID_STL=c++_shared" } }
            // Flutter owns split-APK filters; Gradle rejects ndk filters alongside splits.
            if (project.findProperty("split-per-abi")?.toString() != "true") {
                ndk {
                    abiFilters.clear()
                    abiFilters.addAll(file("libnode/bin").listFiles()?.filter { it.isDirectory && File(it, "libnode.so").isFile }?.map { it.name } ?: emptyList())
                }
            }
        }
        applicationId = "com.alaber.app"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = if (mobileHostPin.isNotEmpty()) maxOf(24, flutter.minSdkVersion) else flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    if (ownerSigning) {
        signingConfigs {
            create("alaberProduction") {
                val keystorePath = requiredSigningValue("ALABER_ANDROID_KEYSTORE_FILE")
                require(file(keystorePath).isFile) { "Production Android keystore file does not exist" }
                storeFile = file(keystorePath)
                storePassword = requiredSigningValue("ALABER_ANDROID_KEYSTORE_PASSWORD")
                keyAlias = requiredSigningValue("ALABER_ANDROID_KEY_ALIAS")
                keyPassword = requiredSigningValue("ALABER_ANDROID_KEY_PASSWORD")
            }
        }
    }

    buildTypes {
        debug {
            if (mobileHostPin.isNotEmpty() && offlineReviewBuild && !productionRelease) {
                applicationIdSuffix = ".hostprobe"
            }
        }
        release {
            // Lab-only: customer Lite build installs side-by-side with the official app.
            // Active only when ALABER_OFFLINE_REVIEW=true and production signing is off.
            if (offlineReviewBuild && !productionRelease) {
                applicationIdSuffix = ".lite"
            }
            isMinifyEnabled = false
            isShrinkResources = false
            // Debug signing is retained only for local/preview release builds; production mode fails closed.
            signingConfig = signingConfigs.getByName(if (ownerSigning) "alaberProduction" else "debug")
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
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.5")
    androidTestImplementation("androidx.test:runner:1.6.2")
    androidTestImplementation("androidx.test:rules:1.6.1")
    androidTestImplementation("androidx.test.ext:junit:1.2.1")
}
