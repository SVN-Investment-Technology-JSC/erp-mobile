package com.savina.powerquality.power_quality_analysis

import android.annotation.TargetApi
import android.app.Activity
import android.content.ContentResolver
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.ImageDecoder
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.Parcelable
import android.os.Process
import android.provider.OpenableColumns
import android.view.ContextThemeWrapper
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.webkit.MimeTypeMap
import android.widget.FrameLayout
import android.widget.ProgressBar
import android.widget.Toast
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.io.FileOutputStream
import java.io.InputStream
import java.io.InterruptedIOException
import java.io.OutputStream
import java.util.Locale
import java.util.UUID
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import kotlin.math.max
import kotlin.math.sqrt

/**
 * Đích của bảng Chia sẻ Android (`ACTION_SEND` / `ACTION_SEND_MULTIPLE`). Activity nhẹ, trong suốt, KHÔNG có Flutter: chép tệp
 * `content://` vào `cacheDir/incoming_share/<uuid>/` trên luồng nền (quyền đọc URI chỉ còn khi Activity này còn sống nên phải
 * chép xong mới đóng), ghi gói vào hàng đợi (`IncomingShareStore`) rồi đưa MainActivity ĐANG CHẠY lên trước bằng
 * `NEW_TASK | CLEAR_TOP | SINGLE_TOP` (MainActivity `singleTop`, `taskAffinity=""` → nhận `onNewIntent`, không bao giờ tạo
 * Activity/engine/Dart thứ hai, không đụng cuộc gọi đang diễn ra).
 */
class ShareReceiverActivity : Activity() {
    private val mainHandler = Handler(Looper.getMainLooper())
    private var executor: ExecutorService? = null
    private var progressView: View? = null

    /** Người dùng rời đi (Back/Home) khi đang chép: bỏ kết quả, không mở app. */
    @Volatile
    private var abandoned = false

    private val showProgress = Runnable { progressView?.visibility = View.VISIBLE }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val src: Intent? = intent
        val action = src?.action
        if (savedInstanceState != null || src == null ||
            (src.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY) != 0 ||
            (action != Intent.ACTION_SEND && action != Intent.ACTION_SEND_MULTIPLE)
        ) {
            finish()
            return
        }
        val uris = collectUris(src)
        val text = collectText(src)
        val subject = try {
            src.getCharSequenceExtra(Intent.EXTRA_SUBJECT)?.toString()?.trim().orEmpty()
        } catch (_: Exception) {
            ""
        }
        if (uris.isEmpty() && text.isEmpty()) {
            toast(MSG_NOTHING)
            finish()
            return
        }

        showProgressLater()
        val app = applicationContext
        val exec = Executors.newSingleThreadExecutor()
        executor = exec
        exec.execute {
            try {
                // Không tranh CPU với luồng âm thanh của cuộc gọi đang diễn ra.
                Process.setThreadPriority(Process.THREAD_PRIORITY_BACKGROUND)
            } catch (_: Exception) {
            }
            val result = try {
                ShareImporter(app) { abandoned }.importAll(uris, text, subject)
            } catch (_: Throwable) {
                null
            }
            mainHandler.post { onImportFinished(result) }
        }
    }

    override fun onDestroy() {
        mainHandler.removeCallbacks(showProgress)
        if (executor != null) abandoned = true
        super.onDestroy()
    }

    private fun onImportFinished(result: ShareImporter.Result?) {
        mainHandler.removeCallbacks(showProgress)
        executor?.shutdown()
        executor = null
        if (abandoned || isFinishing || isDestroyed) {
            result?.discard()
            return
        }
        if (result == null || !result.hasContent) {
            result?.discard()
            toast(if (result?.hasTooLarge == true) MSG_TOO_LARGE else MSG_NOTHING)
            finish()
            return
        }
        if (!IncomingShareStore.enqueue(applicationContext, result.toJson())) {
            result.discard()
            toast(MSG_NOTHING)
            finish()
            return
        }
        try {
            startActivity(
                Intent(this, MainActivity::class.java)
                    .setAction(IncomingShareStore.ACTION_INCOMING)
                    .addFlags(
                        Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP,
                    ),
            )
        } catch (_: Exception) {
        }
        finish()
    }

    /** Vòng xoay nhỏ, chỉ hiện nếu chép lâu hơn ~300 ms (tệp lớn / tệp trên mây). */
    private fun showProgressLater() {
        val bar = ProgressBar(ContextThemeWrapper(this, android.R.style.Theme_DeviceDefault))
        bar.isIndeterminate = true
        bar.visibility = View.INVISIBLE
        val root = FrameLayout(this)
        root.addView(
            bar,
            FrameLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT, Gravity.CENTER),
        )
        setContentView(root)
        progressView = bar
        mainHandler.postDelayed(showProgress, 300L)
    }

    private fun toast(message: String) {
        try {
            Toast.makeText(applicationContext, message, Toast.LENGTH_SHORT).show()
        } catch (_: Exception) {
        }
    }

    /** URI trong `EXTRA_STREAM` (một hoặc danh sách) và `ClipData`, bỏ trùng, chỉ nhận `content://` của app KHÁC. */
    @Suppress("DEPRECATION")
    private fun collectUris(intent: Intent): List<Uri> {
        val out = LinkedHashSet<Uri>()
        try {
            if (Build.VERSION.SDK_INT >= 34) {
                // API 33 có lỗi với bản có kiểu (IntentCompat cũng chỉ dùng từ 34).
                intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)?.let { out.add(it) }
                intent.getParcelableArrayListExtra(Intent.EXTRA_STREAM, Uri::class.java)?.forEach { u -> if (u != null) out.add(u) }
            } else {
                (intent.getParcelableExtra<Parcelable>(Intent.EXTRA_STREAM) as? Uri)?.let { out.add(it) }
                intent.getParcelableArrayListExtra<Parcelable>(Intent.EXTRA_STREAM)?.forEach { p -> (p as? Uri)?.let { out.add(it) } }
            }
        } catch (_: Exception) {
        }
        try {
            val clip = intent.clipData
            if (clip != null) {
                for (i in 0 until clip.itemCount) {
                    clip.getItemAt(i)?.uri?.let { out.add(it) }
                }
            }
        } catch (_: Exception) {
        }
        return out.filter { isAcceptableUri(it) }
    }

    /**
     * Chỉ nhận `content://` của nhà cung cấp KHÔNG thuộc app này: chặn `file://` và URI trỏ vào FileProvider của chính app
     * (app lạ có thể mượn tay ta đọc tệp riêng của ta rồi gửi đi).
     */
    private fun isAcceptableUri(uri: Uri): Boolean {
        if (uri.scheme != ContentResolver.SCHEME_CONTENT) return false
        val authority = uri.authority ?: return false
        return try {
            @Suppress("DEPRECATION")
            packageManager.resolveContentProvider(authority, 0)?.packageName != packageName
        } catch (_: Exception) {
            true
        }
    }

    /** `EXTRA_TEXT` (CharSequence, hoặc danh sách khi SEND_MULTIPLE); không có thì lấy chữ trong ClipData. */
    private fun collectText(intent: Intent): String {
        val parts = LinkedHashSet<String>()
        try {
            intent.getCharSequenceExtra(Intent.EXTRA_TEXT)?.toString()?.trim()?.takeIf { it.isNotEmpty() }?.let { parts.add(it) }
            if (parts.isEmpty()) {
                intent.getCharSequenceArrayListExtra(Intent.EXTRA_TEXT)?.forEach { cs ->
                    cs?.toString()?.trim()?.takeIf { it.isNotEmpty() }?.let { parts.add(it) }
                }
            }
            if (parts.isEmpty()) {
                val clip = intent.clipData
                if (clip != null) {
                    for (i in 0 until clip.itemCount) {
                        val item = clip.getItemAt(i) ?: continue
                        if (item.uri != null) continue
                        item.text?.toString()?.trim()?.takeIf { it.isNotEmpty() }?.let { parts.add(it) }
                    }
                }
            }
        } catch (_: Exception) {
        }
        return parts.joinToString("\n")
    }

    private companion object {
        const val MSG_NOTHING = "Không đọc được nội dung chia sẻ."
        const val MSG_TOO_LARGE = "Tệp quá lớn để gửi (tối đa 100 MB)."
    }
}

/** Chép (và đổi HEIC → JPEG) các URI vào một thư mục riêng của lần chia sẻ. Chạy trên luồng nền. */
private class ShareImporter(private val context: Context, private val isCancelled: () -> Boolean) {
    class Result(
        private val id: String,
        private val dir: File,
        private val files: List<JSONObject>,
        private val text: String,
        private val subject: String,
    ) {
        val hasContent: Boolean get() = text.isNotEmpty() || files.any { it.optString("path").isNotEmpty() }
        val hasTooLarge: Boolean get() = files.any { it.optString("error") == ERR_TOO_LARGE }

        fun discard() {
            try {
                dir.deleteRecursively()
            } catch (_: Exception) {
            }
        }

        fun toJson(): JSONObject {
            val arr = JSONArray()
            for (f in files) arr.put(f)
            return JSONObject()
                .put("id", id)
                .put("files", arr)
                .put("text", text)
                .put("subject", subject)
        }
    }

    fun importAll(uris: List<Uri>, text: String, subject: String): Result {
        IncomingShareStore.sweep(context)
        val id = UUID.randomUUID().toString()
        val dir = File(IncomingShareStore.rootDir(context), id)
        val files = ArrayList<JSONObject>()
        if (uris.isNotEmpty()) {
            dir.mkdirs()
            val used = HashSet<String>()
            for (uri in uris) {
                if (isCancelled()) break
                files.add(importOne(uri, dir, used))
            }
        }
        return Result(id, dir, files, text, subject)
    }

    private fun importOne(uri: Uri, dir: File, used: MutableSet<String>): JSONObject {
        val resolver = context.contentResolver
        val reportedMime = try {
            resolver.getType(uri)
        } catch (_: Exception) {
            null
        }
        val (displayName, knownSize) = queryMeta(uri)
        val baseName = sanitizeName(displayName ?: uri.lastPathSegment)
        val mime = normalizeMime(reportedMime, baseName)
        val name = ensureExtension(baseName, mime)
        if (knownSize != null && knownSize > IncomingShareStore.MAX_FILE_BYTES) {
            // Biết trước là quá trần: không chép.
            return errorEntry(name, mime, knownSize, ERR_TOO_LARGE)
        }

        val dest = uniqueFile(dir, name, used)
        val copied: Long = try {
            val input = resolver.openInputStream(uri)
            if (input == null) {
                -1L
            } else {
                input.use { inp -> FileOutputStream(dest).use { out -> copyCapped(inp, out) } }
            }
        } catch (_: SecurityException) {
            dest.delete()
            return errorEntry(name, mime, knownSize ?: 0L, ERR_UNREADABLE)
        } catch (_: Exception) {
            dest.delete()
            return errorEntry(name, mime, knownSize ?: 0L, if (isCancelled()) ERR_CANCELLED else ERR_COPY_FAILED)
        }
        if (copied < 0L) {
            dest.delete()
            return errorEntry(name, mime, knownSize ?: 0L, ERR_UNREADABLE)
        }
        if (copied > IncomingShareStore.MAX_FILE_BYTES) {
            dest.delete()
            // Không biết trước dung lượng: báo con số đã đọc được (≥ trần).
            return errorEntry(name, mime, max(copied, knownSize ?: 0L), ERR_TOO_LARGE)
        }
        if (copied == 0L) {
            dest.delete()
            return errorEntry(name, mime, 0L, ERR_EMPTY)
        }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P && isHeic(mime, dest.name)) {
            val jpg = uniqueFile(dir, dest.name.substringBeforeLast('.', dest.name) + ".jpg", used)
            if (convertHeicToJpeg(dest, jpg)) {
                dest.delete()
                return fileEntry(jpg, "image/jpeg")
            }
            // Đổi không được (máy thiếu bộ giải mã, ảnh lỗi, thiếu bộ nhớ...): giữ nguyên tệp gốc.
            jpg.delete()
        }
        return fileEntry(dest, mime)
    }

    /** Chép tối đa `MAX_FILE_BYTES + 1 khối`; trả số byte đã đọc (lớn hơn trần nghĩa là tệp quá lớn, phần đã chép bị bỏ). */
    private fun copyCapped(input: InputStream, output: OutputStream): Long {
        val buffer = ByteArray(64 * 1024)
        var total = 0L
        while (true) {
            if (isCancelled()) throw InterruptedIOException("cancelled")
            val n = input.read(buffer)
            if (n < 0) break
            total += n
            if (total > IncomingShareStore.MAX_FILE_BYTES) return total
            output.write(buffer, 0, n)
        }
        return total
    }

    /** HEIC/HEIF → JPEG 90 (Android 9+). ImageDecoder tự xoay theo EXIF; ảnh rất lớn thu về ~16 MP để không tràn bộ nhớ. */
    @TargetApi(Build.VERSION_CODES.P)
    private fun convertHeicToJpeg(src: File, dest: File): Boolean {
        var bitmap: Bitmap? = null
        return try {
            val decoded = ImageDecoder.decodeBitmap(ImageDecoder.createSource(src)) { decoder, info, _ ->
                decoder.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
                val w = info.size.width
                val h = info.size.height
                val pixels = w.toLong() * h.toLong()
                if (pixels > MAX_DECODE_PIXELS) {
                    val scale = sqrt(MAX_DECODE_PIXELS.toDouble() / pixels.toDouble())
                    decoder.setTargetSize(max(1, (w * scale).toInt()), max(1, (h * scale).toInt()))
                }
            }
            bitmap = decoded
            val ok = FileOutputStream(dest).use { out -> decoded.compress(Bitmap.CompressFormat.JPEG, 90, out) }
            ok && dest.length() > 0L
        } catch (_: Throwable) {
            false
        } finally {
            bitmap?.recycle()
        }
    }

    private fun queryMeta(uri: Uri): Pair<String?, Long?> {
        var name: String? = null
        var size: Long? = null
        try {
            context.contentResolver.query(uri, null, null, null, null)?.use { c ->
                if (c.moveToFirst()) {
                    val ni = c.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                    if (ni >= 0 && !c.isNull(ni)) name = c.getString(ni)?.trim()?.takeIf { it.isNotEmpty() }
                    val si = c.getColumnIndex(OpenableColumns.SIZE)
                    if (si >= 0 && !c.isNull(si)) size = c.getLong(si).takeIf { it > 0L }
                }
            }
        } catch (_: Exception) {
        }
        return Pair(name, size)
    }

    private fun normalizeMime(reported: String?, name: String): String {
        val r = reported?.trim()?.lowercase(Locale.ROOT)
        if (!r.isNullOrEmpty() && r != "application/octet-stream" && !r.contains('*')) return r
        val ext = name.substringAfterLast('.', "").lowercase(Locale.ROOT)
        val guess = if (ext.isNotEmpty()) MimeTypeMap.getSingleton().getMimeTypeFromExtension(ext) else null
        return guess ?: r?.takeIf { it.isNotEmpty() && !it.contains('*') } ?: "application/octet-stream"
    }

    private fun ensureExtension(name: String, mime: String): String {
        if (name.substringAfterLast('.', "").isNotEmpty()) return name
        val ext = MimeTypeMap.getSingleton().getExtensionFromMimeType(mime) ?: return name
        return limitBytes("$name.$ext")
    }

    private fun isHeic(mime: String, name: String): Boolean {
        val m = mime.lowercase(Locale.ROOT)
        if (m == "image/heic" || m == "image/heif" || m == "image/heic-sequence" || m == "image/heif-sequence") return true
        val ext = name.substringAfterLast('.', "").lowercase(Locale.ROOT)
        return ext == "heic" || ext == "heif"
    }

    /** Bỏ đường dẫn, ký tự điều khiển / cấm, dấu chấm đầu (`..`), giới hạn độ dài; giữ nguyên chữ có dấu. */
    private fun sanitizeName(raw: String?): String {
        var n = (raw ?: "").substringAfterLast('/').substringAfterLast('\\')
        n = n.replace(UNSAFE_CHARS, "_").trim().trimStart('.').trim()
        if (n.isEmpty()) n = "shared_${System.currentTimeMillis()}"
        return limitBytes(n)
    }

    private fun limitBytes(name: String): String {
        if (name.toByteArray(Charsets.UTF_8).size <= MAX_NAME_BYTES) return name
        val dot = name.lastIndexOf('.')
        val ext = if (dot > 0 && name.length - dot <= 12) name.substring(dot) else ""
        var base = if (ext.isEmpty()) name else name.substring(0, dot)
        while (base.isNotEmpty() && (base + ext).toByteArray(Charsets.UTF_8).size > MAX_NAME_BYTES) {
            base = base.dropLast(1)
        }
        if (base.isNotEmpty() && Character.isHighSurrogate(base.last())) base = base.dropLast(1)
        return base.ifEmpty { "shared" } + ext
    }

    /** Tên không trùng trong thư mục của lần chia sẻ: `a.jpg`, `a (2).jpg`, ... */
    private fun uniqueFile(dir: File, name: String, used: MutableSet<String>): File {
        var candidate = name
        var n = 2
        while (candidate.lowercase(Locale.ROOT) in used || File(dir, candidate).exists()) {
            val dot = name.lastIndexOf('.')
            candidate = if (dot > 0) "${name.substring(0, dot)} ($n)${name.substring(dot)}" else "$name ($n)"
            n++
        }
        used.add(candidate.lowercase(Locale.ROOT))
        return File(dir, candidate)
    }

    private fun fileEntry(file: File, mime: String): JSONObject = JSONObject()
        .put("path", file.absolutePath)
        .put("name", file.name)
        .put("mimeType", mime)
        .put("sizeBytes", file.length())

    private fun errorEntry(name: String, mime: String, size: Long, error: String): JSONObject = JSONObject()
        .put("path", "")
        .put("name", name)
        .put("mimeType", mime)
        .put("sizeBytes", size)
        .put("error", error)

    companion object {
        const val ERR_TOO_LARGE = "too_large"
        const val ERR_UNREADABLE = "unreadable"
        const val ERR_COPY_FAILED = "copy_failed"
        const val ERR_CANCELLED = "cancelled"
        const val ERR_EMPTY = "empty"
        private const val MAX_NAME_BYTES = 180
        private const val MAX_DECODE_PIXELS = 16_000_000L
        private val UNSAFE_CHARS = Regex("[\\u0000-\\u001F\\u007F/\\\\:*?\"<>|]")
    }
}
