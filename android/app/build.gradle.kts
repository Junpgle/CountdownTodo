import java.util.Properties

plugins {
    id("com.android.application")
    id("dev.flutter.flutter-gradle-plugin")
}

// Keep Android's versionCode deterministic and aligned with pubspec.yaml.
// Encoded as major*100000 + minor*100 + patch, allowing two-digit minor versions.
// For example: 5.6.18 -> 500618 and 7.21.24 -> 702124.
// This keeps codes above legacy installs that used major*1000 (max ~78xx), so
// upgrades do not trigger INSTALL_FAILED_VERSION_DOWNGRADE on those devices.
fun versionCodeFromVersionName(versionName: String): Int {
    val parts = versionName.substringBefore("+").substringBefore("-").split(".")
    val major = parts.getOrNull(0)?.toIntOrNull()
    val minor = parts.getOrNull(1)?.toIntOrNull()
    val patch = parts.getOrNull(2)?.toIntOrNull()

    require(major != null && minor != null && patch != null) {
        "Invalid versionName '$versionName'; expected major.minor.patch"
    }
    require(major in 1..999 && minor in 0..99 && patch in 0..99) {
        "Version '$versionName' cannot be encoded as major*100000 + minor*100 + patch"
    }

    val versionCode = major * 100000 + minor * 100 + patch
    require(versionCode > 0) { "versionCode must be greater than 0" }
    return versionCode
}

// 1. 加载签名配置文件 (key.properties)
val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(keystorePropertiesFile.inputStream())
}

android {
    namespace = "com.math_quiz.junpgle.com.math_quiz_app"
    compileSdk = 37
    ndkVersion = flutter.ndkVersion

    signingConfigs {
        // 使用 create("release") 解决 "SigningConfig with name 'release' not found" 错误
        create("release") {
            if (keystoreProperties.containsKey("storeFile")) {
                storeFile = file(keystoreProperties.getProperty("storeFile"))
                storePassword = keystoreProperties.getProperty("storePassword")
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
            }
        }
    }

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.math_quiz.junpgle.com.math_quiz_app"
        val phoneAppId = providers.gradleProperty("cdtHuaweiPhoneAppId").orNull.orEmpty().trim()
        require(phoneAppId.all { it in '0'..'9' }) { "cdtHuaweiPhoneAppId must be a numeric Android APP ID" }
        manifestPlaceholders["cdtHuaweiPhoneAppId"] = phoneAppId
        buildConfigField("boolean", "HAS_HUAWEI_PHONE_APP_ID", phoneAppId.isNotEmpty().toString())
        val wearFingerprint = providers.gradleProperty("cdtWearFingerprint").orNull.orEmpty()
            .replace(":", "").uppercase()
        require(wearFingerprint.isEmpty() || wearFingerprint.matches(Regex("[0-9A-F]{64}")))
        buildConfigField("String", "WEAR_FINGERPRINT", "\"$wearFingerprint\"")
        minSdk = 26
        targetSdk = 37
        versionCode = versionCodeFromVersionName(flutter.versionName)
        versionName = flutter.versionName
    }

    buildTypes {
        getByName("debug") {
            // 🚀 测试版包名增加 .debug 后缀，实现生产/测试环境共存
            applicationIdSuffix = ".debug"

            // 调试模式引用正式签名 (仅当配置了正式签名时)
            if (keystoreProperties.containsKey("storeFile")) {
                signingConfig = signingConfigs.getByName("release")
            } else {
                signingConfig = signingConfigs.getByName("debug")
            }

            // 调试模式下关闭混淆和资源压缩以加快构建并解决冲突
            isMinifyEnabled = false
            isShrinkResources = false
        }
        getByName("profile") {
            // Profile 与正式版共用包名及签名，便于不清数据直接覆盖正式版进行性能测试
            if (keystoreProperties.containsKey("storeFile")) {
                signingConfig = signingConfigs.getByName("release")
            } else {
                signingConfig = signingConfigs.getByName("debug")
            }
        }
        getByName("release") {
            // 确保 release 使用正确的签名配置
            signingConfig = signingConfigs.getByName("release")

            // 如果需要开启资源压缩 (isShrinkResources)，则必须开启代码混淆 (isMinifyEnabled)
            isMinifyEnabled = true
            isShrinkResources = true

            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
        }
    }

    androidResources {
        localeFilters += listOf("zh", "en")
    }

    packaging {
        jniLibs {
            // Compress native .so libraries in direct-distribution APKs (~28 MB smaller).
            useLegacyPackaging = true
            // Exclude desktop-only native libraries (tray_manager/nativeapi & sqflite_common_ffi).
            excludes += setOf(
                "**/libcnativeapi.so",
                "**/libsqlite3.so",
            )
        }
        resources {
            excludes += setOf(
                "META-INF/*.kotlin_module",
                "DebugProbesKt.bin",
                "kotlin-tooling-metadata.json",
                "kotlin/**",
            )
        }
    }

    // 按 CPU 架构拆分 APK 以减小体积（仅 Release 启用，Debug 跳过以加快构建）
    splits {
        abi {
            val isReleaseBuild = gradle.startParameter.taskNames.any {
                it.contains("release", ignoreCase = true) || it.contains("bundle", ignoreCase = true)
            }
            isEnable = isReleaseBuild
            reset()
            include("armeabi-v7a", "arm64-v8a", "x86_64")
            isUniversalApk = true  // 同时生成包含所有架构的通用 APK
        }
    }
}

// 统一所有 CPU 架构（arm64-v8a、armeabi-v7a、x86_64 以及 Universal）的 versionCode，
// 取消 Flutter/Gradle 默认叠加的 ABI 架构偏移量（如 arm64 +2000、armv7 +1000），避免不同包之间版本冲突或降级拦截。
androidComponents {
    onVariants { variant ->
        val targetVersionCode = versionCodeFromVersionName(flutter.versionName)
        variant.outputs.forEach { output ->
            output.versionCode.set(targetVersionCode)
        }
    }
}

flutter {
    source = "../.."
}

dependencies {
    implementation("com.huawei.hms:wearengine:5.0.2.306")
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
    implementation("androidx.core:core-ktx:1.13.1")
    implementation("androidx.work:work-runtime-ktx:2.10.5")
    implementation("com.google.android.material:material:1.12.0")
    implementation("com.google.android.play:age-signals:0.0.4")
    implementation("io.github.d4viddf:hyperisland_kit:0.4.3")
    // uCrop 2.2.11 calls OkHttp but its published POM omits this dependency.
    implementation("com.squareup.okhttp3:okhttp:5.1.0")
    implementation("dev.rikka.shizuku:api:13.1.5")
    implementation("dev.rikka.shizuku:provider:13.1.5")
    testImplementation("junit:junit:4.13.2")

    // 加载 libs 目录下的本地依赖
    implementation(fileTree(mapOf("dir" to "libs", "include" to listOf("*.jar", "*.aar"))))
}

android {
    buildFeatures {
        buildConfig = true
    }
}
