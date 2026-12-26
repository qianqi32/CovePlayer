# MKV 解压层和 libass 通过字段名接入 Media3 的提取器输出。
-keepclassmembers class androidx.media3.extractor.mkv.MatroskaExtractor {
    *** extractorOutput;
    *** subtitleSample;
}
