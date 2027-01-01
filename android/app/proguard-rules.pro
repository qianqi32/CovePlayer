# MKV 解压层和 libass 通过字段名接入 Media3 的提取器输出。
-keepclassmembers class androidx.media3.extractor.mkv.MatroskaExtractor {
    *** extractorOutput;
    *** subtitleSample;
}

# 保留可选提取器栈帧名称，以便 Release 识别扩展故障并降级。
-keepnames class com.coveplayer.app.Media3Libass**
-keepnames class com.coveplayer.app.compat.**
-keepnames class androidx.media3.decoder.ffmpeg.**
-keepnames class **.AssSubtitle**
-keepnames class **.AssMatroska**
-keepnames class **.ZlibMatroska**

# ONNX Runtime 在 JNI 中按类名和方法名绑定张量、会话。
-keep class ai.onnxruntime.** { *; }
