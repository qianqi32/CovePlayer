package com.coveplayer.app

import ai.onnxruntime.NodeInfo
import ai.onnxruntime.OnnxJavaType
import ai.onnxruntime.OnnxTensor
import ai.onnxruntime.OrtEnvironment
import ai.onnxruntime.OrtSession
import ai.onnxruntime.TensorInfo
import android.content.Context
import android.net.Uri
import java.io.File
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.nio.channels.FileChannel
import java.nio.file.Files
import java.nio.file.StandardCopyOption

// 仅接受包含权重的单文件。用内存映射打开，避免模型按路径加载外部权重。
internal class RifeModel private constructor(private val session: OrtSession) : AutoCloseable {
    companion object {
        private const val MAX_BYTES = 64L * 1024 * 1024
        private val environment by lazy { OrtEnvironment.getEnvironment() }
        fun file(context: Context) = File(context.noBackupFilesDir, "interpolation.onnx")

        fun install(context: Context, uri: Uri): String {
            val temp = File.createTempFile("rife-", ".part", context.noBackupFilesDir)
            try {
                requireNotNull(context.contentResolver.openInputStream(uri)).use { input ->
                    temp.outputStream().use { stream ->
                        val chunk = ByteArray(65536)
                        var length = 0L
                        while (true) {
                            val read = input.read(chunk)
                            if (read < 0) break
                            length += read
                            require(length <= MAX_BYTES) { "Model exceeds 64 MiB" }
                            stream.write(chunk, 0, read)
                        }
                    }
                }
                val description = open(temp).use { model ->
                    if (model.dynamic) "dynamic" else "${model.fixedWidth}x${model.fixedHeight}"
                }
                Files.move(temp.toPath(), file(context).toPath(), StandardCopyOption.ATOMIC_MOVE,
                    StandardCopyOption.REPLACE_EXISTING)
                return description
            } finally {
                Files.deleteIfExists(temp.toPath())
            }
        }

        fun open(file: File): RifeModel {
            val model = file.inputStream().channel.use { channel ->
                require(channel.size() in 1..MAX_BYTES)
                channel.map(FileChannel.MapMode.READ_ONLY, 0, channel.size())
            }
            val session = OrtSession.SessionOptions().use { options ->
                options.setIntraOpNumThreads(Runtime.getRuntime().availableProcessors().coerceIn(1, 4))
                options.setInterOpNumThreads(1)
                options.setMemoryPatternOptimization(false)
                environment.createSession(model, options)
            }
            try {
                return RifeModel(session)
            } catch (failure: Throwable) {
                session.close()
                throw failure
            }
        }

        private fun shape(node: NodeInfo): LongArray {
            val tensor = node.info as? TensorInfo ?: error("Tensor required")
            require(tensor.type == OnnxJavaType.FLOAT)
            return tensor.shape
        }
    }

    private val inputs = session.inputInfo.mapValues { shape(it.value) }
    private val images = inputs.filterValues { it.size == 4 && it[1] in listOf(3L, 6L, 7L) }
    private val time = inputs.filterKeys { it !in images }
    private val output = session.outputInfo.entries.single()
    private val fixedWidth: Int
    private val fixedHeight: Int
    val dynamic get() = fixedWidth < 0
    var width = 0
        private set
    var height = 0
        private set
    private val feeds = linkedMapOf<String, OnnxTensor>()
    private val results = linkedMapOf<String, OnnxTensor>()
    private val planes = ArrayList<ByteBuffer>()
    private lateinit var rgb: ByteBuffer

    init {
        val first = images.values.first()
        val out = shape(output.value)
        require((images.size == 2 && images.values.all { it[1] == 3L }) ||
            (images.size == 1 && first[1] in 6L..7L))
        require(out.size == 4 && out[1] == 3L && time.size <= 1 && !(first[1] == 7L && time.isNotEmpty()))
        val dimensions = images.values + listOf(out)
        require(dimensions.all { it[0] == 1L || it[0] == -1L })
        fun dimension(index: Int): Int {
            val sizes = dimensions.map { it[index] }.filter { it != -1L }.distinct()
            require(sizes.size <= 1 && sizes.all { it in 32L..1920L })
            return sizes.firstOrNull()?.toInt() ?: -1
        }
        fixedWidth = dimension(3)
        fixedHeight = dimension(2)
        require((fixedWidth < 0) == (fixedHeight < 0) && fixedWidth * fixedHeight <= 1280 * 720)
        time.values.firstOrNull()?.let { shape ->
            require(shape.size <= 4 && shape.withIndex().all { (i, v) ->
                v == 1L || v == -1L || (shape.size == 4 && i >= 2 && v == first[i])
            })
        }
    }

    fun configure(targetWidth: Int, targetHeight: Int, remainingBytes: Long): Boolean {
        clearTensors()
        width = if (dynamic) targetWidth else fixedWidth
        height = if (dynamic) targetHeight else fixedHeight
        // 至多七个输入平面、三个输出平面和一份原生 RGBA 暂存。
        if (width.toLong() * height * 11 * 4 > remainingBytes) return false
        fun tensor(name: String, shape: LongArray, table: MutableMap<String, OnnxTensor>, halfFrom: Int? = null): ByteBuffer {
            val count = shape.fold(1) { n, size -> n * size.toInt() }
            val data = ByteBuffer.allocateDirect(count * 4).order(ByteOrder.nativeOrder())
            val floats = data.asFloatBuffer()
            if (halfFrom != null) for (i in halfFrom until count) floats.put(i, 0.5f)
            table[name] = OnnxTensor.createTensor(environment, floats, shape)
            return data
        }
        fun imageShape(channels: Long) = longArrayOf(1, channels, height.toLong(), width.toLong())
        for ((name, shape) in images) {
            planes.add(tensor(name, imageShape(shape[1]), feeds, if (shape[1] == 7L) width * height * 6 else null))
        }
        for ((name, shape) in time) {
            val actual = LongArray(shape.size) { i ->
                when {
                    shape.size == 4 && i == 2 && shape[i] != 1L -> height.toLong()
                    shape.size == 4 && i == 3 && shape[i] != 1L -> width.toLong()
                    else -> 1L
                }
            }
            tensor(name, actual, feeds, 0)
        }
        rgb = tensor(output.key, imageShape(3), results)
        return true
    }

    fun midpoint(handle: Long, previous: ByteBuffer, current: ByteBuffer, dest: ByteBuffer, w: Int, h: Int) {
        check(CoveVideoNative.inputTensor(handle, previous, w, h, planes.first(), 0, width, height))
        val offset = if (planes.size == 1) 3 * width * height else 0
        check(CoveVideoNative.inputTensor(handle, current, w, h, planes.last(), offset, width, height))
        // 固定输出张量直接绑定到 native 缓冲区，避免每帧将 float 数组复制到 JVM。
        session.run(feeds, results).use {
            check(CoveVideoNative.outputTensor(handle, rgb, width, height, dest, w, h))
        }
    }

    private fun clearTensors() {
        feeds.values.forEach { it.close() }
        feeds.clear()
        results.values.forEach { it.close() }
        results.clear()
        planes.clear()
    }

    override fun close() {
        clearTensors()
        session.close()
    }
}
