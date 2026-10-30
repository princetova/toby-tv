package com.princetova.tobytv

import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.ContentValues
import android.content.ClipData
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.provider.MediaStore
import androidx.core.content.FileProvider
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.android.FlutterActivity
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                "toby_tv_notifications",
                "TOBY TV notifications",
                NotificationManager.IMPORTANCE_HIGH,
            ).apply {
                description = "New releases, messages and activity from TOBY TV"
                enableVibration(true)
            }
            val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            manager.createNotificationChannel(channel)
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "toby_tv/message_gallery",
        ).setMethodCallHandler { call, result ->
            if (call.method != "saveImage") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
                result.error("UNSUPPORTED_ANDROID_VERSION", "Saving requires Android 10 or newer.", null)
                return@setMethodCallHandler
            }
            val bytes = call.argument<ByteArray>("bytes")
            val mimeType = call.argument<String>("mimeType")
            if (bytes == null || bytes.isEmpty() || mimeType !in setOf("image/jpeg", "image/png", "image/webp")) {
                result.error("INVALID_IMAGE", "The selected message image is invalid.", null)
                return@setMethodCallHandler
            }
            var pendingUri: android.net.Uri? = null
            try {
                val extension = when (mimeType) {
                    "image/png" -> "png"
                    "image/webp" -> "webp"
                    else -> "jpg"
                }
                val values = ContentValues().apply {
                    put(MediaStore.Images.Media.DISPLAY_NAME, "TOBY-TV-${System.currentTimeMillis()}.$extension")
                    put(MediaStore.Images.Media.MIME_TYPE, mimeType)
                    put(MediaStore.Images.Media.RELATIVE_PATH, "Pictures/TOBY TV")
                    put(MediaStore.Images.Media.IS_PENDING, 1)
                }
                val uri = contentResolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, values)
                    ?: throw IllegalStateException("Unable to create gallery item")
                pendingUri = uri
                contentResolver.openOutputStream(uri)?.use { it.write(bytes) }
                    ?: throw IllegalStateException("Unable to open gallery item")
                values.clear()
                values.put(MediaStore.Images.Media.IS_PENDING, 0)
                contentResolver.update(uri, values, null, null)
                pendingUri = null
                result.success(null)
            } catch (_: Exception) {
                pendingUri?.let { contentResolver.delete(it, null, null) }
                result.error("SAVE_FAILED", "The photo could not be saved.", null)
            }
        }
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "toby_tv/share",
        ).setMethodCallHandler { call, result ->
            if (call.method != "shareImage") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            val path = call.argument<String>("path")
            val mimeType = call.argument<String>("mimeType")
            val text = call.argument<String>("text")
            if (path.isNullOrBlank() || mimeType != "image/png" || text.isNullOrBlank()) {
                result.error("INVALID_SHARE", "The share card is invalid.", null)
                return@setMethodCallHandler
            }
            try {
                val file = File(path).canonicalFile
                val cacheRoot = cacheDir.canonicalFile
                if (!file.exists() || !file.isFile || !file.path.startsWith(cacheRoot.path + File.separator)) {
                    result.error("INVALID_SHARE", "The share card is unavailable.", null)
                    return@setMethodCallHandler
                }
                val uri = FileProvider.getUriForFile(
                    this,
                    "$packageName.share-files",
                    file,
                )
                val intent = Intent(Intent.ACTION_SEND).apply {
                    type = mimeType
                    putExtra(Intent.EXTRA_STREAM, uri)
                    putExtra(Intent.EXTRA_TEXT, text)
                    clipData = ClipData.newUri(contentResolver, "TOBY TV share card", uri)
                    addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                }
                startActivity(Intent.createChooser(intent, "Share with"))
                result.success(null)
            } catch (_: Exception) {
                result.error("SHARE_FAILED", "The Android share sheet could not be opened.", null)
            }
        }
    }
}
