package com.coveplayer.app

import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.net.Uri
import android.provider.MediaStore
import java.io.ByteArrayOutputStream

internal object FrameGallery {
    fun saveImageBytes(context: Context, bytes: ByteArray, fileName: String, mimeType: String): Map<String, Any> {
        val resolver = context.contentResolver
        val values = ContentValues().apply {
            put(MediaStore.Images.Media.DISPLAY_NAME, fileName)
            put(MediaStore.Images.Media.MIME_TYPE, mimeType)
            put(MediaStore.Images.Media.RELATIVE_PATH, "Pictures/CovePlayer")
            put(MediaStore.Images.Media.IS_PENDING, 1)
        }
        val uri = checkNotNull(resolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, values))
        try {
            checkNotNull(resolver.openOutputStream(uri)).use { it.write(bytes) }
            values.clear()
            values.put(MediaStore.Images.Media.IS_PENDING, 0)
            check(resolver.update(uri, values, null, null) == 1)
            return mapOf("uri" to uri.toString())
        } catch (error: Exception) {
            resolver.delete(uri, null, null)
            throw error
        }
    }

    fun save(context: Context, bitmap: Bitmap): Map<String, Any> {
        val resolver = context.contentResolver
        val images = MediaStore.Images.Media.EXTERNAL_CONTENT_URI
        val values = ContentValues().apply {
            put(MediaStore.Images.Media.DISPLAY_NAME, "CovePlayer-${System.currentTimeMillis()}.png")
            put(MediaStore.Images.Media.MIME_TYPE, "image/png")
            put(MediaStore.Images.Media.RELATIVE_PATH, "Pictures/CovePlayer")
            put(MediaStore.Images.Media.IS_PENDING, 1)
        }
        val uri = checkNotNull(resolver.insert(images, values))
        try {
            checkNotNull(resolver.openOutputStream(uri)).use { check(bitmap.compress(Bitmap.CompressFormat.PNG, 100, it)) }
            val width = minOf(320, bitmap.width)
            val thumb = Bitmap.createScaledBitmap(bitmap, width, maxOf(1, bitmap.height * width / bitmap.width), true)
            val out = ByteArrayOutputStream()
            check(thumb.compress(Bitmap.CompressFormat.JPEG, 85, out))
            if (thumb !== bitmap) thumb.recycle()
            values.clear()
            values.put(MediaStore.Images.Media.IS_PENDING, 0)
            check(resolver.update(uri, values, null, null) == 1)
            return mapOf("uri" to uri.toString(), "preview" to out.toByteArray())
        } catch (error: Exception) {
            resolver.delete(uri, null, null)
            throw error
        }
    }

    fun open(context: Context, uri: Uri, share: Boolean) {
        require(uri.toString().startsWith(MediaStore.Images.Media.EXTERNAL_CONTENT_URI.toString() + "/"))
        val intent = if (share) Intent(Intent.ACTION_SEND).apply {
            type = "image/png"
            putExtra(Intent.EXTRA_STREAM, uri)
        } else Intent(Intent.ACTION_VIEW).setDataAndType(uri, "image/png")
        intent.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        context.startActivity(if (share) Intent.createChooser(intent, null) else intent)
    }
}
