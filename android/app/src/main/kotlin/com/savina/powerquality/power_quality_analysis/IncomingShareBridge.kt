package com.savina.powerquality.power_quality_analysis

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.OpenableColumns
import android.webkit.MimeTypeMap
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream

/**
 * Nhận tệp / ảnh / văn bản được chia sẻ từ ứng dụng khác qua Android Share Sheet (`ACTION_SEND` / `ACTION_SEND_MULTIPLE`),
 * sao chép tệp `content://` vào bộ nhớ đệm riêng của app (tránh hết hạn quyền URI) và chuyển sang Flutter qua kênh `ep_share/incoming`.
 */
class IncomingShareBridge(private val context: Context) {
    private var channel: MethodChannel? = null
    private var pendingPayload: Map<String, Any>? = null

    fun attach(messenger: BinaryMessenger) {
        val ch = MethodChannel(messenger, "ep_share/incoming")
        ch.setMethodCallHandler { call, result ->
            when (call.method) {
                "consumeInitialShare" -> {
                    val payload = pendingPayload
                    pendingPayload = null
                    result.success(payload)
                }
                else -> result.notImplemented()
            }
        }
        channel = ch
    }

    fun detach() {
        channel?.setMethodCallHandler(null)
        channel = null
    }

    fun handleIntent(intent: Intent?, notifyFlutter: Boolean) {
        if (intent == null) return
        val action = intent.action ?: return
        if (action != Intent.ACTION_SEND && action != Intent.ACTION_SEND_MULTIPLE) return

        val uris = mutableListOf<Uri>()
        if (action == Intent.ACTION_SEND) {
            extractSingleUri(intent)?.let { uris.add(it) }
        } else if (action == Intent.ACTION_SEND_MULTIPLE) {
            uris.addAll(extractMultipleUris(intent))
        }

        val text = intent.getStringExtra(Intent.EXTRA_TEXT)?.trim().orEmpty()
        val subject = intent.getStringExtra(Intent.EXTRA_SUBJECT)?.trim().orEmpty()
        if (uris.isEmpty() && text.isEmpty()) return

        cleanupOldCacheFiles()
        val files = uris.mapNotNull { copyUriToCache(it) }
        if (files.isEmpty() && text.isEmpty()) return

        val payload = hashMapOf<String, Any>(
            "files" to files,
            "text" to text,
            "subject" to subject,
        )

        if (notifyFlutter && channel != null) {
            channel?.invokeMethod("onIncomingShare", payload)
        } else {
            pendingPayload = payload
        }
    }

    @Suppress("DEPRECATION")
    private fun extractSingleUri(intent: Intent): Uri? {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
        } else {
            intent.getParcelableExtra(Intent.EXTRA_STREAM)
        }
    }

    @Suppress("DEPRECATION")
    private fun extractMultipleUris(intent: Intent): List<Uri> {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            intent.getParcelableArrayListExtra(Intent.EXTRA_STREAM, Uri::class.java) ?: emptyList()
        } else {
            intent.getParcelableArrayListExtra<Uri>(Intent.EXTRA_STREAM) ?: emptyList()
        }
    }

    private fun copyUriToCache(uri: Uri): Map<String, Any>? {
        return try {
            val resolver = context.contentResolver
            val mimeType = resolver.getType(uri) ?: "application/octet-stream"
            val displayName = resolveDisplayName(uri, mimeType)
            val cacheDir = File(context.cacheDir, "incoming_share").apply { mkdirs() }
            val safeName = displayName.replace(Regex("[^A-Za-z0-9._\\-\\p{L} ]"), "_").trim().ifEmpty { "shared_file" }
            val destFile = File(cacheDir, "${System.currentTimeMillis()}_$safeName")

            resolver.openInputStream(uri)?.use { input ->
                FileOutputStream(destFile).use { output ->
                    input.copyTo(output)
                }
            } ?: return null

            hashMapOf(
                "path" to destFile.absolutePath,
                "name" to displayName,
                "mimeType" to mimeType,
                "sizeBytes" to destFile.length(),
            )
        } catch (_: Exception) {
            null
        }
    }

    private fun resolveDisplayName(uri: Uri, mimeType: String): String {
        try {
            context.contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { cursor ->
                if (cursor.moveToFirst()) {
                    val idx = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                    if (idx >= 0) {
                        val name = cursor.getString(idx)?.trim()
                        if (!name.isNullOrEmpty()) return name
                    }
                }
            }
        } catch (_: Exception) {
        }
        val segment = uri.lastPathSegment?.substringAfterLast('/')?.trim()
        if (!segment.isNullOrEmpty() && segment.contains('.')) return segment
        val ext = MimeTypeMap.getSingleton().getExtensionFromMimeType(mimeType)
        return if (!ext.isNullOrEmpty()) "shared_${System.currentTimeMillis()}.$ext" else "shared_${System.currentTimeMillis()}"
    }

    private fun cleanupOldCacheFiles() {
        try {
            val dir = File(context.cacheDir, "incoming_share")
            if (!dir.exists()) return
            val cutoff = System.currentTimeMillis() - 2 * 60 * 60 * 1000L
            dir.listFiles()?.forEach { file ->
                if (file.lastModified() < cutoff) file.delete()
            }
        } catch (_: Exception) {
        }
    }
}
