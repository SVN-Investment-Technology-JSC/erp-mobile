package com.savina.powerquality.power_quality_analysis

import android.content.Context
import android.content.Intent
import android.os.Bundle
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject
import java.io.File
import java.util.UUID

/**
 * Hàng đợi gói chia sẻ trên đĩa, dùng chung giữa `ShareReceiverActivity` (ghi) và `IncomingShareBridge` trong `MainActivity`
 * (đọc rồi xoá). Mọi thứ nằm trong `cacheDir/incoming_share/`:
 *  - `<uuid>/<tên tệp>`: tệp đã chép của MỘT lần chia sẻ (thư mục riêng nên hai lần chia sẻ không đè tên nhau);
 *  - `queue/<thời điểm>_<uuid>.json`: mỗi lần chia sẻ một tệp JSON (chia sẻ hai lần liên tiếp không mất lần nào).
 * Gói: `{id, files: [{path, name, mimeType, sizeBytes, error?}], text, subject}`. Tệp bị bỏ qua (quá 100 MB, không đọc được...)
 * vẫn có mặt với `path` rỗng và `error` (vd `too_large`) để Dart báo cho người dùng; Dart cũ tự bỏ mục `path` rỗng.
 */
object IncomingShareStore {
    /** Action riêng để đánh thức MainActivity ĐANG CHẠY (onNewIntent). Không mang dữ liệu: dữ liệu nằm trong hàng đợi. */
    const val ACTION_INCOMING = "com.savina.share.INCOMING"

    /** Trần mỗi tệp, khớp `CHAT_MAX_ATTACHMENT_BYTES` của máy chủ (100 MB). */
    const val MAX_FILE_BYTES = 100L * 1024 * 1024

    private const val ROOT_DIR = "incoming_share"
    private const val QUEUE_DIR = "queue"
    private const val MAX_AGE_MS = 2 * 60 * 60 * 1000L

    fun rootDir(context: Context): File = File(context.cacheDir, ROOT_DIR)

    private fun queueDir(context: Context): File = File(rootDir(context), QUEUE_DIR)

    /** Xoá thư mục tệp và mục hàng đợi cũ hơn 2 giờ (cả tệp kiểu cũ nằm thẳng trong `incoming_share/`). */
    fun sweep(context: Context) {
        val cutoff = System.currentTimeMillis() - MAX_AGE_MS
        try {
            rootDir(context).listFiles()?.forEach { f ->
                if (f.isDirectory && f.name == QUEUE_DIR) {
                    f.listFiles()?.forEach { q -> if (q.lastModified() < cutoff) q.delete() }
                } else if (f.lastModified() < cutoff) {
                    f.deleteRecursively()
                }
            }
        } catch (_: Exception) {
        }
    }

    /** Ghi một gói vào hàng đợi (ghi tệp tạm rồi đổi tên: bên đọc không bao giờ thấy JSON dở dang). */
    fun enqueue(context: Context, payload: JSONObject): Boolean {
        return try {
            val dir = queueDir(context)
            if (!dir.isDirectory && !dir.mkdirs()) return false
            val id = payload.optString("id").ifEmpty { UUID.randomUUID().toString() }
            val tmp = File(dir, "$id.tmp")
            tmp.writeText(payload.toString(), Charsets.UTF_8)
            val dest = File(dir, "${System.currentTimeMillis()}_$id.json")
            if (tmp.renameTo(dest)) {
                true
            } else {
                tmp.delete()
                false
            }
        } catch (_: Exception) {
            false
        }
    }

    /** Lấy mọi gói trong hàng đợi (cũ trước), xoá khỏi đĩa và gộp thành MỘT gói; không có gì thì `null`. */
    fun drain(context: Context): HashMap<String, Any?>? {
        val entries = try {
            queueDir(context).listFiles()?.filter { it.isFile && it.name.endsWith(".json") }?.sortedBy { it.name }
        } catch (_: Exception) {
            null
        }
        if (entries.isNullOrEmpty()) return null
        val cutoff = System.currentTimeMillis() - MAX_AGE_MS
        val payloads = ArrayList<Map<String, Any?>?>()
        for (f in entries) {
            try {
                if (f.lastModified() >= cutoff) payloads.add(parse(JSONObject(f.readText(Charsets.UTF_8))))
            } catch (_: Exception) {
            } finally {
                f.delete()
            }
        }
        return merge(payloads)
    }

    private fun parse(obj: JSONObject): HashMap<String, Any?> {
        val files = ArrayList<Any?>()
        val arr = obj.optJSONArray("files")
        if (arr != null) {
            for (i in 0 until arr.length()) {
                val o = arr.optJSONObject(i) ?: continue
                var path = o.optString("path")
                var error = o.optString("error")
                if (path.isNotEmpty() && !File(path).isFile) {
                    path = ""
                    if (error.isEmpty()) error = "missing"
                }
                val entry = hashMapOf<String, Any?>(
                    "path" to path,
                    "name" to o.optString("name"),
                    "mimeType" to o.optString("mimeType").ifEmpty { "application/octet-stream" },
                    "sizeBytes" to o.optLong("sizeBytes", 0L),
                )
                if (error.isNotEmpty()) entry["error"] = error
                files.add(entry)
            }
        }
        return hashMapOf(
            "id" to obj.optString("id"),
            "files" to files,
            "text" to obj.optString("text").trim(),
            "subject" to obj.optString("subject").trim(),
        )
    }

    /**
     * Gộp nhiều gói thành một: Dart chỉ giữ MỘT gói chờ (`_pending`), gửi rời từng gói thì gói trước bị đè.
     * `id` của gói gộp là các id nối bằng dấu phẩy.
     */
    fun merge(payloads: List<Map<String, Any?>?>): HashMap<String, Any?>? {
        val files = ArrayList<Any?>()
        val texts = ArrayList<String>()
        val ids = ArrayList<String>()
        var subject = ""
        for (p in payloads) {
            if (p == null) continue
            (p["files"] as? List<*>)?.let { files.addAll(it) }
            val text = (p["text"] as? String)?.trim().orEmpty()
            if (text.isNotEmpty() && text !in texts) texts.add(text)
            if (subject.isEmpty()) subject = (p["subject"] as? String)?.trim().orEmpty()
            (p["id"] as? String)?.takeIf { it.isNotEmpty() }?.let { ids.add(it) }
        }
        if (files.isEmpty() && texts.isEmpty()) return null
        return hashMapOf(
            "id" to ids.joinToString(","),
            "files" to files,
            "text" to texts.joinToString("\n"),
            "subject" to subject,
        )
    }
}

/**
 * Cầu nối kênh `ep_share/incoming` trong MainActivity. Không tự đọc intent `ACTION_SEND` (việc đó của `ShareReceiverActivity`,
 * chạy trước, chép tệp vào hàng đợi rồi đánh thức MainActivity bằng `IncomingShareStore.ACTION_INCOMING`).
 *  - Mở mới (`onCreate`): lấy hàng đợi giữ sẵn cho `consumeInitialShare`.
 *  - App đang chạy (`onNewIntent`): Dart đã sẵn sàng thì đẩy `onIncomingShare`, chưa thì giữ cho `consumeInitialShare`.
 * Hàng đợi bị xoá ngay khi đọc nên một lần chia sẻ chỉ được giao một lần.
 */
class IncomingShareBridge(private val context: Context) {
    private var channel: MethodChannel? = null

    /** Dart đã gắn handler (đã gọi `consumeInitialShare`). Trước đó đẩy `onIncomingShare` sẽ rơi mất. */
    private var dartReady = false

    /** Gói chờ Dart lấy qua `consumeInitialShare`. */
    private var pending: HashMap<String, Any?>? = null

    fun attach(messenger: BinaryMessenger) {
        channel?.setMethodCallHandler(null)
        dartReady = false
        val ch = MethodChannel(messenger, CHANNEL)
        ch.setMethodCallHandler { call, result ->
            when (call.method) {
                "consumeInitialShare" -> {
                    dartReady = true
                    val payload = pending
                    pending = null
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
        dartReady = false
    }

    /** Gọi sau `super.onCreate`. Bỏ qua khi Activity được dựng lại (`savedInstanceState`) hoặc mở lại từ Gần đây. */
    fun onActivityCreated(intent: Intent?, savedInstanceState: Bundle?) {
        if (intent == null || intent.action != IncomingShareStore.ACTION_INCOMING) return
        if (savedInstanceState == null && !launchedFromHistory(intent)) {
            pending = IncomingShareStore.merge(listOf(pending, IncomingShareStore.drain(context)))
        }
        // Đã xử lý: gỡ action để intent khởi động không bị hiểu là một lần chia sẻ nữa.
        intent.action = null
    }

    fun onNewIntent(intent: Intent?) {
        if (intent == null || intent.action != IncomingShareStore.ACTION_INCOMING || launchedFromHistory(intent)) return
        val payload = IncomingShareStore.drain(context) ?: return
        val ch = channel
        if (ch == null || !dartReady) {
            pending = IncomingShareStore.merge(listOf(pending, payload))
            return
        }
        ch.invokeMethod(
            "onIncomingShare",
            payload,
            object : MethodChannel.Result {
                override fun success(result: Any?) {}

                override fun error(errorCode: String, errorMessage: String?, errorDetails: Any?) {}

                override fun notImplemented() {
                    // Dart vừa khởi động lại (hot restart) và chưa gắn handler: giữ cho `consumeInitialShare`.
                    pending = IncomingShareStore.merge(listOf(pending, payload))
                }
            },
        )
    }

    private fun launchedFromHistory(intent: Intent): Boolean =
        (intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY) != 0

    private companion object {
        const val CHANNEL = "ep_share/incoming"
    }
}
