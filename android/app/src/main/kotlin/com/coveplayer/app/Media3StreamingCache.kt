package com.coveplayer.app

import android.content.Context
import android.os.SystemClock
import androidx.media3.common.util.UnstableApi
import androidx.media3.database.StandaloneDatabaseProvider
import androidx.media3.datasource.DataSource
import androidx.media3.datasource.DataSpec
import androidx.media3.datasource.cache.Cache
import androidx.media3.datasource.cache.LeastRecentlyUsedCacheEvictor
import androidx.media3.datasource.cache.SimpleCache
import java.io.File
import java.io.IOException

internal fun detachCacheDirectory(directory: File): File? {
    if (!directory.exists()) return null
    val trash = File(directory.parentFile, "trash_${System.nanoTime()}")
    if (!directory.renameTo(trash)) throw IOException("Cache rename failed")
    return trash
}

/** Keeps ordinary streaming data separate from the durable offline-download cache. */
@UnstableApi
internal class Media3StreamingCache {
    @Volatile private var cache: SimpleCache? = null
    @Volatile private var initialized: SimpleCache? = null
    private val worker = java.util.concurrent.Executors.newSingleThreadExecutor()

    fun ready(limit: Long): Cache? = initialized?.takeIf { it === cache && limit == maximumBytes }

    fun warm(context: Context, limit: Long) {
        if (limit <= 0 || ready(limit) != null) return
        val generation = sourceGeneration
        worker.execute {
            synchronized(this) {
                if (generation != sourceGeneration) return@synchronized
                try {
                    get(context.applicationContext, limit)
                } catch (e: Exception) {
                    android.util.Log.w("Media3Cache", "缓存初始化失败", e)
                    closeIfIdle()
                }
            }
        }
    }
    private var maximumBytes = 0L
    private var databaseProvider: StandaloneDatabaseProvider? = null
    private val usageLock = Object()
    private var activeSources = 0
    @Volatile private var sourceGeneration = 0L

    fun track(
        factory: DataSource.Factory,
        onClosed: (() -> Unit)? = null,
        isClearing: () -> Boolean,
    ): DataSource.Factory {
        val generation = synchronized(usageLock) { sourceGeneration }
        return DataSource.Factory {
            val delegate = factory.createDataSource()
            object : DataSource by delegate {
                private var registered = false

                override fun open(dataSpec: DataSpec): Long {
                    synchronized(usageLock) {
                        if (isClearing() || generation != sourceGeneration) {
                            throw IOException("Streaming cache is being cleared")
                        }
                        check(!registered) { "Data source is already open" }
                        registered = true
                        activeSources++
                    }
                    try {
                        return delegate.open(dataSpec)
                    } catch (error: Throwable) {
                        try {
                            delegate.close()
                        } catch (closeError: Throwable) {
                            error.addSuppressed(closeError)
                        } finally {
                            releaseRegistration()
                        }
                        throw error
                    }
                }

                override fun close() {
                    try {
                        delegate.close()
                        if (registered) onClosed?.invoke()
                    } finally {
                        releaseRegistration()
                    }
                }

                private fun releaseRegistration() {
                    synchronized(usageLock) {
                        if (registered) {
                            registered = false
                            activeSources--
                            usageLock.notifyAll()
                        }
                    }
                }
            }
        }
    }

    fun invalidateSources() {
        synchronized(usageLock) { sourceGeneration++ }
    }

    private fun awaitIdle() {
        synchronized(usageLock) {
            val deadline = SystemClock.elapsedRealtime() + 10_000L
            while (activeSources > 0) {
                val remaining = deadline - SystemClock.elapsedRealtime()
                if (remaining <= 0) throw IOException("Streaming cache is still in use")
                try {
                    usageLock.wait(remaining)
                } catch (error: InterruptedException) {
                    Thread.currentThread().interrupt()
                    throw IOException("Streaming cache cleanup was interrupted", error)
                }
            }
        }
    }

    @Synchronized
    fun get(context: Context, requestedMaximumBytes: Long): Cache? {
        val maximum = requestedMaximumBytes.coerceAtLeast(0L)
        if (maximum == 0L) {
            closeIfIdle()
            return null
        }
        if (cache != null && maximumBytes == maximum) return cache

        if (!closeIfIdle()) return null
        val directory = File(context.cacheDir, "media3-streaming")
        val provider = StandaloneDatabaseProvider(context.applicationContext)
        databaseProvider = provider
        cache = SimpleCache(
            directory,
            LeastRecentlyUsedCacheEvictor(maximum),
            provider,
        )
        maximumBytes = maximum
        cache?.checkInitialization()
        initialized = cache
        return cache
    }

    private var lastHead: Pair<String, Long>? = null

    @Synchronized
    fun takeHead(key: String): Long? {
        val head = lastHead ?: return null
        lastHead = null
        return head.second.takeIf { key == head.first }
    }

    // 与播放器共用 SimpleCache。已有读写者占用分段时直接让行。
    @Synchronized
    fun detailHead(context: Context, limit: Long, key: String, offset: Long, bytes: ByteArray?): Boolean {
        val shared = get(context, limit) ?: error("cache unavailable")
        val block = 1024L * 1024
        if (bytes == null) {
            val cached = shared.getCachedLength(key, 0, 4 * block)
            if (cached > 0) lastHead = key to cached
            return cached > 0
        }
        require(offset in 0 until 4 * block && offset % block == 0L && bytes.size in 1..block.toInt())
        val span = shared.startReadWriteNonBlocking(key, offset, bytes.size.toLong()) ?: error("cache busy")
        if (!span.isCached) {
            try {
                check(span.isOpenEnded || span.length >= bytes.size)
                val file = shared.startFile(key, offset, bytes.size.toLong())
                try {
                    file.writeBytes(bytes)
                    shared.commitFile(file, bytes.size.toLong())
                } catch (failure: Exception) {
                    file.delete()
                    throw failure
                }
            } finally {
                shared.releaseHoleSpan(span)
            }
        }
        lastHead = key to (offset + bytes.size)
        return true
    }

    @Synchronized
    fun current(): Cache? = cache

    @Synchronized
    fun clear(context: Context) {
        lastHead = null
        awaitIdle()
        val directory = File(context.cacheDir, "media3-streaming")
        if (!closeIfIdle()) throw IOException("Streaming cache still active")
        val trash = detachCacheDirectory(directory) ?: return
        worker.execute {
            if (!trash.deleteRecursively()) android.util.Log.w("Media3Cache", "缓存清理未完成")
        }
    }

    private fun closeIfIdle(): Boolean = synchronized(usageLock) {
        sourceGeneration++
        if (activeSources > 0) return@synchronized false
        initialized = null
        cache?.release()
        cache = null
        databaseProvider = null
        maximumBytes = 0L
        true
    }
}
