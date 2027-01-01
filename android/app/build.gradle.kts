import java.net.URI
import java.util.zip.ZipEntry
import java.util.zip.ZipFile
import java.util.zip.ZipOutputStream

plugins {
    id("com.android.application")
    id("dev.flutter.flutter-gradle-plugin")
}

// 保留 MediaKit 的 Flutter/JNI 适配层，使用带 DV 路由和 gpu-next 的 Android 构建。
val mpvRevision = "046978adf55a"
val mpvSizes = mapOf("arm64-v8a" to 34462053L, "armeabi-v7a" to 38122227L,
    "x86" to 31596070L, "x86_64" to 35257785L)
val mpvArchives = layout.buildDirectory.dir("cove-mpv/$mpvRevision")
val mpvJni = layout.buildDirectory.dir("generated/mpv/$mpvRevision")
val offlineBuild = gradle.startParameter.isOffline
val prepareCoveMpv by tasks.registering {
    inputs.property("revision", mpvRevision)
    inputs.property("sizes", mpvSizes)
    outputs.dir(mpvJni)
    doLast {
        for ((abi, size) in mpvSizes) {
            val name = "libmpv-android-$mpvRevision-$abi.tar.gz"
            val archive = mpvArchives.get().file(name).asFile
            if (archive.length() != size) {
                check(!offlineBuild) { "离线构建缺少 $name" }
                archive.parentFile.mkdirs()
                val temp = File(archive.parentFile, "$name.part")
                val url = URI("https://github.com/edde746/mpv-build/releases/download/binaries-android/$name")
                url.toURL().openStream().use { input -> temp.outputStream().use { input.copyTo(it) } }
                check(temp.length() == size) { "下载不完整 $name" }
                temp.copyTo(archive, overwrite = true)
                temp.delete()
            }
            val target = mpvJni.get().dir(abi).asFile.apply { mkdirs() }
            providers.exec {
                commandLine("tar", "-xzf", archive.absolutePath, "-C", target.absolutePath, "--strip-components=1", "lib")
            }.result.get().assertNormalExitValue()
            check(File(target, "libmpv.so").isFile) { "缺少 $abi/libmpv.so" }
        }
    }
}

android {
    sourceSets.getByName("main").jniLibs.srcDir(mpvJni.get().asFile)
    // 直发 APK 压缩原生库，安装时由 Android 解压。
    packaging.jniLibs.useLegacyPackaging = true
    packaging.jniLibs.pickFirsts.addAll(listOf("lib/*/libmpv.so", "lib/*/libc++_shared.so"))
    namespace = "com.coveplayer.app"
    compileSdk = 37
    ndkVersion = flutter.ndkVersion

    externalNativeBuild {
        cmake {
            path = file("src/main/cpp/CMakeLists.txt")
            version = "3.22.1"
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    buildFeatures { buildConfig = true }
    defaultConfig {
        buildConfigField("String", "MPV_REVISION", "\"$mpvRevision\"")
        applicationId = "com.coveplayer.app"
        minSdk = 26
        externalNativeBuild.cmake.arguments.add("-DCOVE_FFMPEG_DIR=${mpvJni.get().asFile.invariantSeparatorsPath}")
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    val releaseKeystorePath = System.getenv("COVE_KEYSTORE_PATH")
    val releaseKeystorePassword = System.getenv("COVE_KEYSTORE_PASSWORD")
    val releaseKeyAlias = System.getenv("COVE_KEY_ALIAS")
    val releaseKeyPassword = System.getenv("COVE_KEY_PASSWORD")
    val hasReleaseSigning = listOf(
        releaseKeystorePath,
        releaseKeystorePassword,
        releaseKeyAlias,
        releaseKeyPassword,
    ).all { !it.isNullOrBlank() }

    signingConfigs {
        create("coveRelease") {
            if (hasReleaseSigning) {
                storeFile = file(releaseKeystorePath!!)
                storePassword = releaseKeystorePassword
                keyAlias = releaseKeyAlias
                keyPassword = releaseKeyPassword
            }
        }
    }

    buildTypes {
        release {
            proguardFiles("proguard-rules.pro")
            signingConfig = if (hasReleaseSigning) {
                signingConfigs.getByName("coveRelease")
            } else {
                signingConfigs.getByName("debug")
            }
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

tasks.configureEach {
    if (name == "preBuild" || name.startsWith("buildCMake")) dependsOn(prepareCoveMpv)
}

val libassAndroidArchive by configurations.creating {
    isCanBeConsumed = false
    isTransitive = false
}

// MDK 也使用 libass.so；隔离 Media3 的版本，避免两个播放器互相替换原生库。
val isolatedLibassAndroid by tasks.registering {
    val output = layout.buildDirectory.file("generated/libass/ass-kt-isolated.aar")
    inputs.files(libassAndroidArchive)
    outputs.file(output)
    doLast {
        val originalName = "libass.so\u0000".toByteArray(Charsets.US_ASCII)
        val isolatedName = "libcas.so\u0000".toByteArray(Charsets.US_ASCII)
        val destination = output.get().asFile
        destination.parentFile.mkdirs()
        ZipFile(libassAndroidArchive.singleFile).use { source ->
            ZipOutputStream(destination.outputStream().buffered()).use { result ->
                source.entries().asSequence().forEach { entry ->
                    if (entry.name.startsWith("jni/") && entry.name.endsWith("/libc++_shared.so")) {
                        return@forEach
                    }
                    val isLibass = entry.name.startsWith("jni/") && entry.name.endsWith("/libass.so")
                    val isBinding = entry.name.startsWith("jni/") && entry.name.endsWith("/libasskt.so")
                    val name = if (isLibass) entry.name.removeSuffix("libass.so") + "libcas.so" else entry.name
                    result.putNextEntry(ZipEntry(name))
                    if (!entry.isDirectory) {
                        val bytes = source.getInputStream(entry).use { it.readBytes() }
                        if (isLibass || isBinding) {
                            var matches = 0
                            for (index in 0..bytes.size - originalName.size) {
                                if (bytes[index] == originalName[0] &&
                                    originalName.indices.all { bytes[index + it] == originalName[it] }) {
                                    isolatedName.copyInto(bytes, index)
                                    matches++
                                }
                            }
                            check(matches == 1) { "Unexpected libass reference in ${entry.name}" }
                        }
                        result.write(bytes)
                    }
                    result.closeEntry()
                }
            }
        }
    }
}

dependencies {
    testImplementation("junit:junit:4.13.2")
    implementation("com.google.android.gms:play-services-cast-framework:22.3.1")
    implementation("androidx.media3:media3-exoplayer:1.11.1")
    implementation("androidx.media3:media3-exoplayer-dash:1.11.1")
    implementation("androidx.media3:media3-exoplayer-hls:1.11.1")
    implementation("androidx.media3:media3-ui:1.11.1")
    implementation("androidx.media3:media3-session:1.11.1")
    implementation("androidx.media3:media3-database:1.11.1")
    implementation("androidx.media3:media3-datasource:1.11.1")
    implementation("androidx.media3:media3-datasource-okhttp:1.11.1")
    implementation("androidx.media3:media3-extractor:1.11.1")
    implementation("io.put:media3-ffmpeg-decoder:1.11.1+1")
    implementation("com.microsoft.onnxruntime:onnxruntime-android:1.22.0")
    add(libassAndroidArchive.name, "io.github.peerless2012:ass-kt:0.6.0-beta01@aar")
    implementation("io.github.peerless2012:ass-media:0.6.0-beta01") {
        exclude(group = "io.github.peerless2012", module = "ass-kt")
    }
    implementation(files(isolatedLibassAndroid))
}

flutter {
    source = "../.."
}
