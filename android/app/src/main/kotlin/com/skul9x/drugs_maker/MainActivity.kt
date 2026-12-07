package com.skul9x.drugs_maker

import android.content.ContentValues
import android.media.MediaScannerConnection
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.IOException
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    companion object {
        private const val MEDIA_STORE_CHANNEL = "com.skul9x.drugs_maker/media_store"
        private const val METHOD_SAVE_JPEG = "saveJpegToGallery"
        private const val DEFAULT_SUBFOLDER = "DrugsMaker"
        private const val DEFAULT_FILE_NAME = "Danh_sach_thuoc.jpg"
    }

    private val ioExecutor: ExecutorService = Executors.newSingleThreadExecutor()
    private val mainHandler: Handler = Handler(Looper.getMainLooper())

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            MEDIA_STORE_CHANNEL
        ).setMethodCallHandler { call, result ->
            if (call.method != METHOD_SAVE_JPEG) {
                result.notImplemented()
                return@setMethodCallHandler
            }

            val bytes = call.argument<ByteArray>("bytes")
            val rawFileName = call.argument<String>("fileName") ?: DEFAULT_FILE_NAME
            val rawSubFolder = call.argument<String>("subFolder") ?: DEFAULT_SUBFOLDER

            if (bytes == null || bytes.isEmpty()) {
                result.error("INVALID_ARGS", "JPEG bytes cannot be null or empty", null)
                return@setMethodCallHandler
            }

            val normalizedFileName = normalizeJpgFileName(rawFileName)
            val subFolder = rawSubFolder.trim().ifEmpty { DEFAULT_SUBFOLDER }

            ioExecutor.execute {
                try {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                        val savedUri = saveJpegScopedStorage(bytes, normalizedFileName, subFolder)
                        mainHandler.post { result.success(savedUri) }
                    } else {
                        saveJpegLegacy(bytes, normalizedFileName, subFolder) { savedLocation ->
                            mainHandler.post { result.success(savedLocation) }
                        }
                    }
                } catch (t: Throwable) {
                    mainHandler.post {
                        result.error(
                            "MEDIASTORE_ERROR",
                            t.message ?: "Failed to save JPEG to gallery",
                            null
                        )
                    }
                }
            }
        }
    }

    private fun normalizeJpgFileName(rawName: String): String {
        val trimmed = rawName.trim().ifEmpty { DEFAULT_FILE_NAME }
        val lower = trimmed.lowercase()
        return when {
            lower.endsWith(".jpg") -> trimmed
            lower.endsWith(".jpeg") -> "${trimmed.substring(0, trimmed.length - 5)}.jpg"
            else -> "$trimmed.jpg"
        }
    }

    private fun saveJpegScopedStorage(
        bytes: ByteArray,
        fileName: String,
        subFolder: String
    ): String {
        val resolver = applicationContext.contentResolver
        val collection = MediaStore.Images.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
        val contentValues = ContentValues().apply {
            put(MediaStore.Images.Media.DISPLAY_NAME, fileName)
            put(MediaStore.Images.Media.MIME_TYPE, "image/jpeg")
            put(
                MediaStore.Images.Media.RELATIVE_PATH,
                "${Environment.DIRECTORY_PICTURES}/$subFolder"
            )
            put(MediaStore.Images.Media.IS_PENDING, 1)
        }

        val itemUri = resolver.insert(collection, contentValues)
            ?: throw IOException("Failed to insert MediaStore image entry")

        try {
            val outputStream = resolver.openOutputStream(itemUri, "w")
                ?: throw IOException("Failed to open output stream for $itemUri")
            outputStream.use { stream ->
                stream.write(bytes)
                stream.flush()
            }

            val publishValues = ContentValues().apply {
                put(MediaStore.Images.Media.IS_PENDING, 0)
            }
            resolver.update(itemUri, publishValues, null, null)
            return itemUri.toString()
        } catch (t: Throwable) {
            try {
                resolver.delete(itemUri, null, null)
            } catch (_: Throwable) {
                // Best-effort cleanup of orphan MediaStore row.
            }
            throw t
        }
    }

    @Suppress("DEPRECATION")
    private fun saveJpegLegacy(
        bytes: ByteArray,
        fileName: String,
        subFolder: String,
        onComplete: (String) -> Unit
    ) {
        val picturesDir =
            Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_PICTURES)
        val targetDir = File(picturesDir, subFolder)
        if (!targetDir.exists() && !targetDir.mkdirs()) {
            throw IOException("Failed to create target directory: ${targetDir.absolutePath}")
        }

        val outFile = File(targetDir, fileName)
        outFile.outputStream().use { stream ->
            stream.write(bytes)
            stream.flush()
        }

        MediaScannerConnection.scanFile(
            applicationContext,
            arrayOf(outFile.absolutePath),
            arrayOf("image/jpeg")
        ) { _, uri ->
            onComplete(uri?.toString() ?: outFile.absolutePath)
        }
    }

    override fun onDestroy() {
        ioExecutor.shutdown()
        super.onDestroy()
    }
}
