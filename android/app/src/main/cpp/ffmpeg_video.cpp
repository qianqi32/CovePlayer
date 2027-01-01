#include <jni.h>
#include <android/native_window_jni.h>
#include <algorithm>
#include <cmath>
#include <cstring>
#include <memory>

extern "C" {
#include <libavcodec/avcodec.h>
#include <libswscale/swscale.h>
}

#define VIDEO_JNI(type, name) extern "C" JNIEXPORT type JNICALL Java_com_coveplayer_app_CoveVideoNative_##name

namespace {
struct Decoder {
    AVCodecContext* ctx = nullptr;
    AVPacket* packet = av_packet_alloc();
    AVFrame* frame = av_frame_alloc();
    SwsContext* scaler = nullptr;
    SwsContext* down = nullptr;
    SwsContext* up = nullptr;
    uint8_t* scratch = nullptr;
    int capacity = 0;
    bool resize(int pixels) {
        if (capacity >= pixels) return true;
        auto* buffer = static_cast<uint8_t*>(av_realloc(scratch, pixels * 4 + AV_INPUT_BUFFER_PADDING_SIZE));
        if (!buffer) return false;
        scratch = buffer;
        capacity = pixels;
        return true;
    }
    ~Decoder() {
        sws_freeContext(scaler);
        sws_freeContext(down);
        sws_freeContext(up);
        av_free(scratch);
        av_frame_free(&frame);
        av_packet_free(&packet);
        avcodec_free_context(&ctx);
    }
};

const AVCodec* lookup(JNIEnv* env, jstring name) {
    const char* id = env->GetStringUTFChars(name, nullptr);
    if (!id) return nullptr;
    auto codec = avcodec_find_decoder_by_name(id);
    env->ReleaseStringUTFChars(name, id);
    return codec;
}

bool valid(int width, int height) {
    return width > 0 && height > 0 && width <= 4096 && height <= 4096 && width * height <= 4096 * 2160;
}

uint8_t* bytes(JNIEnv* env, jobject buffer, int size) {
    if (!buffer || size < 0 || env->GetDirectBufferCapacity(buffer) < size) return nullptr;
    return static_cast<uint8_t*>(env->GetDirectBufferAddress(buffer));
}
}

VIDEO_JNI(jboolean, supports)(JNIEnv* env, jclass, jstring name) {
    return (avcodec_version() >> 16) == LIBAVCODEC_VERSION_MAJOR &&
           (avutil_version() >> 16) == LIBAVUTIL_VERSION_MAJOR &&
           (swscale_version() >> 16) == LIBSWSCALE_VERSION_MAJOR && lookup(env, name);
}

VIDEO_JNI(jlong, open)(JNIEnv* env, jclass, jstring name, jbyteArray extra, jint w, jint h, jint threads) {
    auto codec = lookup(env, name);
    if (!codec) return 0;
    std::unique_ptr<Decoder> d(new Decoder());
    auto* ctx = d->ctx = avcodec_alloc_context3(codec);
    if (!ctx || !d->frame || !d->packet) return 0;
    ctx->thread_count = std::clamp<int>(threads, 1, 4);
    ctx->pkt_timebase = AVRational{1, 1000000};
    ctx->max_pixels = 4096 * 2304;
    if (valid(w, h)) { ctx->width = w; ctx->height = h; }
    const int len = env->GetArrayLength(extra);
    if (len > 0) {
        ctx->extradata = static_cast<uint8_t*>(av_mallocz(size_t(len) + AV_INPUT_BUFFER_PADDING_SIZE));
        if (!ctx->extradata) return 0;
        ctx->extradata_size = len;
        env->GetByteArrayRegion(extra, 0, len, reinterpret_cast<jbyte*>(ctx->extradata));
    }
    if (avcodec_open2(ctx, codec, nullptr) < 0) return 0;
    return reinterpret_cast<jlong>(d.release());
}

VIDEO_JNI(void, close)(JNIEnv*, jclass, jlong handle) { delete reinterpret_cast<Decoder*>(handle); }

VIDEO_JNI(void, flush)(JNIEnv*, jclass, jlong handle) {
    auto* d = reinterpret_cast<Decoder*>(handle);
    avcodec_flush_buffers(d->ctx);
    av_frame_unref(d->frame);
}

// 每次送包后先取尽可用帧，再送下一包。空包只用于排出重排队列。
VIDEO_JNI(jint, send)(JNIEnv* env, jclass, jlong handle, jobject input, jlong pts, jboolean key) {
    auto* d = reinterpret_cast<Decoder*>(handle);
    if (!input) return avcodec_send_packet(d->ctx, nullptr);
    const jlong size = env->GetDirectBufferCapacity(input);
    if (size <= 0 || size > INT_MAX) return AVERROR(EINVAL);
    auto* src = bytes(env, input, size);
    if (!src || av_new_packet(d->packet, size) < 0) return AVERROR(ENOMEM);
    std::memcpy(d->packet->data, src, size);
    d->packet->pts = pts;
    if (key) d->packet->flags |= AV_PKT_FLAG_KEY;
    const int status = avcodec_send_packet(d->ctx, d->packet);
    av_packet_unref(d->packet);
    return status;
}

VIDEO_JNI(jint, receive)(JNIEnv* env, jclass, jlong handle, jlongArray info) {
    auto* d = reinterpret_cast<Decoder*>(handle);
    auto* frame = d->frame;
    const int status = avcodec_receive_frame(d->ctx, frame);
    if (status == AVERROR(EAGAIN)) return 0;
    if (status == AVERROR_EOF) return 2;
    if (status < 0) return status;
    if (!valid(frame->width, frame->height) || frame->color_trc == AVCOL_TRC_SMPTE2084 ||
        frame->color_trc == AVCOL_TRC_ARIB_STD_B67 || frame->best_effort_timestamp == AV_NOPTS_VALUE)
        return AVERROR_INVALIDDATA;
    const jlong values[] = {frame->best_effort_timestamp, frame->width, frame->height};
    env->SetLongArrayRegion(info, 0, 3, values);
    return 1;
}

VIDEO_JNI(jboolean, rgba)(JNIEnv* env, jclass, jlong handle, jobject output, jint defaultSpace, jboolean full) {
    auto* d = reinterpret_cast<Decoder*>(handle);
    const auto* f = d->frame;
    const int w = f->width, h = f->height;
    uint8_t* dest[] = {bytes(env, output, w * h * 4), nullptr, nullptr, nullptr};
    if (!dest[0]) return false;
    d->scaler = sws_getCachedContext(d->scaler, w, h, static_cast<AVPixelFormat>(f->format), w, h,
                                    AV_PIX_FMT_RGBA, SWS_BILINEAR, nullptr, nullptr, nullptr);
    if (!d->scaler) return false;
    int space = f->colorspace == AVCOL_SPC_UNSPECIFIED ? defaultSpace : static_cast<int>(f->colorspace);
    const auto* matrix = sws_getCoefficients(space);
    const int range = f->color_range == AVCOL_RANGE_UNSPECIFIED ? full : f->color_range == AVCOL_RANGE_JPEG;
    if (sws_setColorspaceDetails(d->scaler, matrix, range, matrix, 1, 0, 65536, 65536) < 0) return false;
    const int strides[] = {w * 4, 0, 0, 0};
    return sws_scale(d->scaler, f->data, f->linesize, 0, h, dest, strides) == h;
}

VIDEO_JNI(jboolean, draw)(JNIEnv* env, jclass, jobject surface, jobject buffer, jint w, jint h) {
    if (!valid(w, h)) return false;
    auto* src = bytes(env, buffer, w * h * 4);
    if (!src) return false;
    std::unique_ptr<ANativeWindow, decltype(&ANativeWindow_release)> window(
        ANativeWindow_fromSurface(env, surface), ANativeWindow_release);
    if (!window) return false;
    auto* target = window.get();
    if (ANativeWindow_getWidth(target) != w || ANativeWindow_getHeight(target) != h ||
        ANativeWindow_getFormat(target) != WINDOW_FORMAT_RGBA_8888) {
        if (ANativeWindow_setBuffersGeometry(target, w, h, WINDOW_FORMAT_RGBA_8888) != 0) return false;
    }
    ANativeWindow_Buffer out{};
    if (ANativeWindow_lock(target, &out, nullptr) != 0) return false;
    const bool ok = out.width == w && out.height == h && out.stride >= w && out.format == WINDOW_FORMAT_RGBA_8888;
    if (ok) {
        auto* dst = static_cast<uint8_t*>(out.bits);
        for (int y = 0; y < h; ++y) std::memcpy(dst + y * out.stride * 4, src + y * w * 4, w * 4);
    }
    return ANativeWindow_unlockAndPost(target) == 0 && ok;
}

// ONNX 使用连续的 NCHW RGB float32。缩放和像素转换保留在解码线程，复用缓冲区。
VIDEO_JNI(jboolean, inputTensor)(JNIEnv* env, jclass, jlong handle, jobject pixels, jint w, jint h,
                                jobject tensor, jint offset, jint tw, jint th) {
    if (!valid(w, h) || !valid(tw, th) || offset < 0 || offset > 3 * tw * th) return false;
    auto* d = reinterpret_cast<Decoder*>(handle);
    const int plane = tw * th;
    auto* input = bytes(env, pixels, w * h * 4);
    auto* floats = reinterpret_cast<float*>(bytes(env, tensor, (offset + plane * 3) * sizeof(float)));
    if (!input || !floats) return false;
    d->down = sws_getCachedContext(d->down, w, h, AV_PIX_FMT_RGBA, tw, th, AV_PIX_FMT_RGBA,
                                   SWS_AREA, nullptr, nullptr, nullptr);
    if (!d->down || !d->resize(plane)) return false;
    const uint8_t* src[] = {input, nullptr, nullptr, nullptr};
    uint8_t* dst[] = {d->scratch, nullptr, nullptr, nullptr};
    const int from[] = {w * 4, 0, 0, 0}, to[] = {tw * 4, 0, 0, 0};
    if (sws_scale(d->down, src, from, 0, h, dst, to) != th) return false;
    for (int i = 0; i < plane; ++i) {
        for (int c = 0; c < 3; ++c) floats[offset + c * plane + i] = d->scratch[4 * i + c] / 255.0f;
    }
    return true;
}

VIDEO_JNI(jboolean, outputTensor)(JNIEnv* env, jclass, jlong handle, jobject tensor, jint tw, jint th,
                                 jobject pixels, jint w, jint h) {
    if (!valid(w, h) || !valid(tw, th)) return false;
    auto* d = reinterpret_cast<Decoder*>(handle);
    const int plane = tw * th;
    auto* floats = reinterpret_cast<float*>(bytes(env, tensor, plane * 3 * sizeof(float)));
    auto* output = bytes(env, pixels, w * h * 4);
    if (!output || !floats || !d->resize(plane)) return false;
    for (int i = 0; i < plane; ++i) {
        for (int c = 0; c < 3; ++c) {
            const float v = floats[c * plane + i];
            if (!std::isfinite(v)) return false;
            d->scratch[4 * i + c] = static_cast<uint8_t>(std::clamp(v, 0.0f, 1.0f) * 255.0f + 0.5f);
        }
        d->scratch[4 * i + 3] = 255;
    }
    d->up = sws_getCachedContext(d->up, tw, th, AV_PIX_FMT_RGBA, w, h, AV_PIX_FMT_RGBA,
                                 SWS_BILINEAR, nullptr, nullptr, nullptr);
    if (!d->up) return false;
    const uint8_t* src[] = {d->scratch, nullptr, nullptr, nullptr};
    uint8_t* dst[] = {output, nullptr, nullptr, nullptr};
    const int from[] = {tw * 4, 0, 0, 0}, to[] = {w * 4, 0, 0, 0};
    return sws_scale(d->up, src, from, 0, th, dst, to) == h;
}
