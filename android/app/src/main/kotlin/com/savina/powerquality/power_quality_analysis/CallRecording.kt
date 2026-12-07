package com.savina.powerquality.power_quality_analysis

import android.app.Activity
import android.content.Intent
import android.media.AudioFormat
import android.media.MediaCodec
import android.media.MediaCodecInfo
import android.media.MediaFormat
import android.media.MediaMuxer
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.provider.DocumentsContract
import android.util.Log
import com.cloudwebrtc.webrtc.FlutterWebRTCPlugin
import com.cloudwebrtc.webrtc.MethodCallHandlerImpl
import com.cloudwebrtc.webrtc.audio.PlaybackSamplesReadyCallbackAdapter
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.webrtc.audio.JavaAudioDeviceModule
import java.io.File
import java.io.FileInputStream
import java.nio.ByteOrder
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.Executors

/**
 * Ghi âm cuộc gọi/cuộc họp về máy người ghi (kênh `ep_call/recording`, phía Dart: `call_recording_native.dart`).
 *
 * Cách ghi: móc vào bộ âm thanh WebRTC mà `flutter_webrtc` (thư viện dưới `livekit_client`) đã dựng sẵn:
 *  - mẫu PCM của mic (`JavaAudioDeviceModule.SamplesReadyCallback`, qua `recordSamplesReadyCallbackAdapter`);
 *  - mẫu PCM đang phát ra loa (`PlaybackSamplesReadyCallback`, qua `playbackSamplesReadyCallbackAdapter`) = tiếng của mọi
 *    người khác đã được WebRTC trộn sẵn (người vào sau / ra giữa chừng tự có hoặc tự mất).
 * Hai luồng được đưa về 48 kHz mono, trộn theo đồng hồ thật (thiếu mẫu thì chèn im lặng), mã hoá AAC-LC bằng `MediaCodec`, đóng
 * gói `.m4a` bằng `MediaMuxer`. Không cần quyền mới (micro đã có cho cuộc gọi), không dùng `MediaProjection`/chiếu màn hình.
 *
 * Lưu: `ACTION_CREATE_DOCUMENT` (hộp "Lưu dưới dạng" của hệ thống: chọn thư mục + tên tệp), chép tệp tạm vào nơi đã chọn.
 */
class CallRecording(private val activity: Activity, messenger: BinaryMessenger) : MethodChannel.MethodCallHandler {
    companion object {
        private const val TAG = "EpCallRecording"
        const val REQUEST_SAVE = 0x4570
    }

    private val channel = MethodChannel(messenger, "ep_call/recording")
    private val main = Handler(Looper.getMainLooper())
    private val io = Executors.newSingleThreadExecutor()
    private var recorder: CallAudioRecorder? = null
    private var pendingSave: Pair<File, MethodChannel.Result>? = null

    init {
        channel.setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "capability" -> result.success(WebRtcAudioTap.capability())
            "start" -> start(call, result)
            "setMic" -> {
                recorder?.micEnabled = call.argument<Boolean>("on") ?: false
                result.success(null)
            }
            "stop" -> stop(result)
            "saveAs" -> saveAs(call, result)
            else -> result.notImplemented()
        }
    }

    private fun start(call: MethodCall, result: MethodChannel.Result) {
        if (recorder != null) {
            result.error("busy", "đang ghi một bản khác.", null)
            return
        }
        val path = call.argument<String>("path")
        if (path.isNullOrEmpty()) {
            result.error("bad_args", "thiếu đường dẫn tệp.", null)
            return
        }
        if (WebRtcAudioTap.capability() == "none") {
            result.error("unsupported", "chưa móc được vào âm thanh cuộc gọi.", null)
            return
        }
        try {
            val r = CallAudioRecorder(File(path), call.argument<Boolean>("micOn") ?: true)
            r.start()
            recorder = r
            result.success(null)
        } catch (e: Exception) {
            Log.e(TAG, "start failed", e)
            result.error("start_failed", "không mở được bộ mã hoá âm thanh (${e.message}).", null)
        }
    }

    private fun stop(result: MethodChannel.Result) {
        val r = recorder
        recorder = null
        if (r == null) {
            result.success(null)
            return
        }
        io.execute {
            val info = try {
                r.stop()
            } catch (e: Exception) {
                Log.e(TAG, "stop failed", e)
                null
            }
            main.post {
                if (info == null) {
                    result.error("stop_failed", "không đóng được tệp ghi âm.", null)
                } else {
                    result.success(
                        mapOf("path" to info.path, "bytes" to info.bytes, "durationMs" to info.durationMs),
                    )
                }
            }
        }
    }

    private fun saveAs(call: MethodCall, result: MethodChannel.Result) {
        if (pendingSave != null) {
            result.error("busy", "hộp lưu đang mở.", null)
            return
        }
        val path = call.argument<String>("path")
        val file = if (path.isNullOrEmpty()) null else File(path)
        if (file == null || !file.exists()) {
            result.error("missing", "không còn tệp ghi âm.", null)
            return
        }
        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = call.argument<String>("mime") ?: "audio/mp4"
            putExtra(Intent.EXTRA_TITLE, call.argument<String>("name") ?: file.name)
        }
        try {
            pendingSave = file to result
            activity.startActivityForResult(intent, REQUEST_SAVE)
        } catch (e: Exception) {
            pendingSave = null
            Log.e(TAG, "no document picker", e)
            result.error("no_picker", "máy không có hộp chọn nơi lưu tệp.", null)
        }
    }

    /** Gọi từ `MainActivity.onActivityResult`. Trả `true` nếu là kết quả của hộp lưu bản ghi. */
    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != REQUEST_SAVE) return false
        val (file, result) = pendingSave ?: return true
        pendingSave = null
        val uri: Uri? = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            result.success("cancelled")
            return true
        }
        io.execute {
            val ok = try {
                activity.contentResolver.openOutputStream(uri, "w")?.use { out ->
                    FileInputStream(file).use { input -> input.copyTo(out, 64 * 1024) }
                    true
                } ?: false
            } catch (e: Exception) {
                Log.e(TAG, "copy failed", e)
                false
            }
            if (!ok) {
                // Đã tạo tệp rỗng ở nơi chọn: xoá đi cho khỏi nhầm.
                try {
                    DocumentsContract.deleteDocument(activity.contentResolver, uri)
                } catch (_: Exception) {
                }
            }
            main.post {
                if (ok) result.success("saved") else result.error("copy_failed", "không ghi được vào nơi đã chọn.", null)
            }
        }
        return true
    }

    /** Engine Flutter bị gỡ (app đóng): dừng ghi, bỏ tệp dở. */
    fun dispose() {
        channel.setMethodCallHandler(null)
        val r = recorder
        recorder = null
        if (r != null) {
            io.execute {
                try {
                    r.stop()
                } catch (_: Exception) {
                }
            }
        }
        pendingSave?.second?.let { res -> main.post { res.success("cancelled") } }
        pendingSave = null
    }
}

/**
 * Cầu nối tới hai bộ chuyển callback âm thanh của `flutter_webrtc` (`MethodCallHandlerImpl.recordSamplesReadyCallbackAdapter` /
 * `playbackSamplesReadyCallbackAdapter`, công khai nhưng `methodCallHandler` của plugin là riêng tư nên phải lấy bằng phản chiếu;
 * proguard của plugin giữ nguyên tên). Callback của mình được gắn MỘT lần cho mỗi bộ chuyển và không bao giờ gỡ; nó chỉ chuyển
 * mẫu tới [sink] khi đang ghi. Danh sách callback phát ra loa của plugin không có khoá khi duyệt, nên trước khi thêm, đổi nó
 * thành `CopyOnWriteArrayList` để luồng phát không bao giờ gặp `ConcurrentModificationException`.
 */
internal object WebRtcAudioTap {
    private const val TAG = "EpCallRecording"

    interface Sink {
        fun onMic(samples: JavaAudioDeviceModule.AudioSamples)
        fun onPlayback(samples: JavaAudioDeviceModule.AudioSamples)
    }

    @Volatile
    var sink: Sink? = null

    private var hookedRecord: Any? = null
    private var hookedPlayback: Any? = null

    private val recordCallback = JavaAudioDeviceModule.SamplesReadyCallback { samples ->
        try {
            sink?.onMic(samples)
        } catch (_: Throwable) {
        }
    }

    private val playbackCallback = JavaAudioDeviceModule.PlaybackSamplesReadyCallback { samples ->
        try {
            sink?.onPlayback(samples)
        } catch (_: Throwable) {
        }
    }

    private fun handler(): MethodCallHandlerImpl? {
        val plugin = FlutterWebRTCPlugin.sharedSingleton ?: return null
        return try {
            val field = FlutterWebRTCPlugin::class.java.getDeclaredField("methodCallHandler")
            field.isAccessible = true
            field.get(plugin) as? MethodCallHandlerImpl
        } catch (e: Throwable) {
            Log.w(TAG, "flutter_webrtc handler not reachable", e)
            null
        }
    }

    private fun makeCopyOnWrite(adapter: PlaybackSamplesReadyCallbackAdapter): Boolean {
        return try {
            val field = PlaybackSamplesReadyCallbackAdapter::class.java.getDeclaredField("callbacks")
            field.isAccessible = true
            val current = field.get(adapter) as? List<*> ?: return false
            if (current !is CopyOnWriteArrayList<*>) field.set(adapter, CopyOnWriteArrayList(current))
            true
        } catch (e: Throwable) {
            Log.w(TAG, "cannot make playback callbacks thread-safe", e)
            false
        }
    }

    /** Gắn callback (nếu chưa) và trả khả năng ghi: `both`, `mic` hoặc `none`. */
    @Synchronized
    fun capability(): String {
        val h = handler() ?: return "none"
        val record = h.recordSamplesReadyCallbackAdapter ?: return "none"
        if (hookedRecord !== record) {
            record.addCallback(recordCallback)
            hookedRecord = record
        }
        val playback = h.playbackSamplesReadyCallbackAdapter
        if (playback != null && hookedPlayback !== playback && makeCopyOnWrite(playback)) {
            playback.addCallback(playbackCallback)
            hookedPlayback = playback
        }
        return if (playback != null && hookedPlayback === playback) "both" else "mic"
    }
}

/** Hàng đợi PCM 16-bit mono 48 kHz có bộ đổi tần số lấy mẫu tuyến tính (giữ trạng thái giữa các mẩu). */
internal class PcmQueue(private val outRate: Int, capacity: Int, private val maxLatency: Int, private val trimTo: Int) {
    private val buf = ShortArray(capacity)
    private var head = 0
    private var size = 0
    private var inRate = 0
    private var pos = 0.0
    private var prev = 0f

    @Synchronized
    fun push(samples: JavaAudioDeviceModule.AudioSamples) {
        if (samples.audioFormat != AudioFormat.ENCODING_PCM_16BIT) return
        val channels = samples.channelCount.coerceAtLeast(1)
        val rate = samples.sampleRate
        val data = samples.data
        val frames = data.size / (2 * channels)
        if (frames <= 0 || rate <= 0) return
        if (rate != inRate) {
            inRate = rate
            pos = 0.0
            prev = 0f
        }
        fun mono(i: Int): Float {
            var sum = 0
            val base = i * channels * 2
            for (c in 0 until channels) {
                val o = base + c * 2
                sum += (data[o].toInt() and 0xff) or (data[o + 1].toInt() shl 8)
            }
            return sum.toFloat() / channels
        }
        if (rate == outRate) {
            for (i in 0 until frames) add(mono(i))
            return
        }
        val step = rate.toDouble() / outRate
        while (pos < frames - 1) {
            val i0 = Math.floor(pos).toInt()
            val frac = (pos - i0).toFloat()
            val s0 = if (i0 < 0) prev else mono(i0)
            val s1 = mono(i0 + 1)
            add(s0 + (s1 - s0) * frac)
            pos += step
        }
        pos -= frames
        prev = mono(frames - 1)
    }

    private fun add(value: Float) {
        val v = value.toInt().coerceIn(Short.MIN_VALUE.toInt(), Short.MAX_VALUE.toInt()).toShort()
        if (size == buf.size) {
            head = (head + 1) % buf.size
            size--
        }
        buf[(head + size) % buf.size] = v
        size++
        if (size > maxLatency) {
            // Nguồn chạy nhanh hơn đồng hồ (lệch đồng hồ thiết bị): bỏ phần cũ để giữ độ trễ nhỏ.
            val drop = size - trimTo
            head = (head + drop) % buf.size
            size -= drop
        }
    }

    /** Lấy đúng `out.size` mẫu, thiếu thì điền im lặng. */
    @Synchronized
    fun pop(out: ShortArray) {
        val n = minOf(size, out.size)
        for (i in 0 until n) out[i] = buf[(head + i) % buf.size]
        for (i in n until out.size) out[i] = 0
        head = (head + n) % buf.size
        size -= n
    }

    @Synchronized
    fun available(): Int = size
}

/** Bộ ghi: trộn mic + tiếng phát ra loa, mã hoá AAC vào `.m4a`. */
internal class CallAudioRecorder(private val file: File, micOn: Boolean) : WebRtcAudioTap.Sink {
    data class Info(val path: String, val bytes: Long, val durationMs: Long)

    companion object {
        private const val TAG = "EpCallRecording"
        private const val RATE = 48000
        private const val FRAME = 960 // 20 ms
        private const val LEAD_US = 150_000L // trễ cố định để hai nguồn kịp đổ mẫu vào hàng đợi
        private const val BITRATE = 64_000
    }

    @Volatile
    var micEnabled: Boolean = micOn

    @Volatile
    private var running = false

    private val mic = PcmQueue(RATE, RATE * 2, RATE / 2, RATE * 15 / 100)
    private val playback = PcmQueue(RATE, RATE * 2, RATE / 2, RATE * 15 / 100)
    private lateinit var codec: MediaCodec
    private lateinit var muxer: MediaMuxer
    private var track = -1
    private var muxerStarted = false
    private var framesWritten = 0L
    private var startNanos = 0L
    private var thread: Thread? = null

    override fun onMic(samples: JavaAudioDeviceModule.AudioSamples) {
        if (running && micEnabled) mic.push(samples)
    }

    override fun onPlayback(samples: JavaAudioDeviceModule.AudioSamples) {
        if (running) playback.push(samples)
    }

    fun start() {
        file.parentFile?.mkdirs()
        val format = MediaFormat.createAudioFormat(MediaFormat.MIMETYPE_AUDIO_AAC, RATE, 1).apply {
            setInteger(MediaFormat.KEY_AAC_PROFILE, MediaCodecInfo.CodecProfileLevel.AACObjectLC)
            setInteger(MediaFormat.KEY_BIT_RATE, BITRATE)
            setInteger(MediaFormat.KEY_MAX_INPUT_SIZE, FRAME * 2 * 4)
        }
        val c = MediaCodec.createEncoderByType(MediaFormat.MIMETYPE_AUDIO_AAC)
        try {
            c.configure(format, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
            c.start()
            muxer = MediaMuxer(file.path, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
        } catch (e: Exception) {
            try {
                c.release()
            } catch (_: Exception) {
            }
            throw e
        }
        codec = c
        startNanos = System.nanoTime()
        running = true
        WebRtcAudioTap.sink = this
        thread = Thread({ loop() }, "EpCallRecorder").apply { start() }
    }

    /** Dừng, đóng tệp (chặn tối đa vài giây; gọi ngoài luồng chính). */
    fun stop(): Info {
        running = false
        if (WebRtcAudioTap.sink === this) WebRtcAudioTap.sink = null
        thread?.join(5000)
        val bytes = if (file.exists()) file.length() else 0L
        return Info(file.path, if (muxerStarted) bytes else 0L, framesWritten * 1000 / RATE)
    }

    private fun loop() {
        val a = ShortArray(FRAME)
        val b = ShortArray(FRAME)
        val mixed = ShortArray(FRAME)
        try {
            while (running) {
                val elapsedUs = (System.nanoTime() - startNanos) / 1000 - LEAD_US
                val due = elapsedUs * RATE / 1_000_000
                while (running && framesWritten + FRAME <= due) {
                    mixFrame(a, b, mixed)
                    queue(mixed, false)
                }
                drain(false)
                Thread.sleep(10)
            }
            // Phần còn trong hàng đợi (độ trễ cố định) cũng ghi nốt.
            var left = (LEAD_US * RATE / 1_000_000 / FRAME).toInt() + 1
            while (left-- > 0 && (mic.available() > 0 || playback.available() > 0)) {
                mixFrame(a, b, mixed)
                queue(mixed, false)
            }
            queue(mixed, true)
            drain(true)
        } catch (e: Exception) {
            Log.e(TAG, "recorder loop failed", e)
        } finally {
            // Vòng lặp thoát (kể cả do lỗi): ngừng nhận mẫu để bộ đệm không bị đẩy mãi.
            running = false
            if (WebRtcAudioTap.sink === this) WebRtcAudioTap.sink = null
            try {
                codec.stop()
            } catch (_: Exception) {
            }
            try {
                codec.release()
            } catch (_: Exception) {
            }
            try {
                if (muxerStarted) muxer.stop()
            } catch (e: Exception) {
                Log.e(TAG, "muxer stop failed", e)
                muxerStarted = false
            }
            try {
                muxer.release()
            } catch (_: Exception) {
            }
        }
    }

    private fun mixFrame(a: ShortArray, b: ShortArray, out: ShortArray) {
        mic.pop(a)
        playback.pop(b)
        for (i in 0 until FRAME) {
            out[i] = (a[i].toInt() + b[i].toInt()).coerceIn(Short.MIN_VALUE.toInt(), Short.MAX_VALUE.toInt()).toShort()
        }
    }

    private fun queue(pcm: ShortArray, endOfStream: Boolean) {
        var spins = 0
        while (true) {
            val index = codec.dequeueInputBuffer(10_000)
            if (index >= 0) {
                val input = codec.getInputBuffer(index) ?: return
                input.clear()
                val pts = framesWritten * 1_000_000L / RATE
                if (endOfStream) {
                    codec.queueInputBuffer(index, 0, 0, pts, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                } else {
                    input.order(ByteOrder.LITTLE_ENDIAN).asShortBuffer().put(pcm)
                    codec.queueInputBuffer(index, 0, pcm.size * 2, pts, 0)
                    framesWritten += pcm.size
                }
                return
            }
            drain(false)
            if (++spins > 200) throw IllegalStateException("encoder input stalled")
        }
    }

    private fun drain(endOfStream: Boolean) {
        val info = MediaCodec.BufferInfo()
        var idle = 0
        while (true) {
            val index = codec.dequeueOutputBuffer(info, if (endOfStream) 10_000 else 0)
            when {
                index == MediaCodec.INFO_TRY_AGAIN_LATER -> {
                    if (!endOfStream || ++idle > 100) return
                }
                index == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED -> {
                    if (!muxerStarted) {
                        track = muxer.addTrack(codec.outputFormat)
                        muxer.start()
                        muxerStarted = true
                    }
                }
                index >= 0 -> {
                    val output = codec.getOutputBuffer(index)
                    if (info.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG != 0) info.size = 0
                    if (output != null && info.size > 0 && muxerStarted) {
                        output.position(info.offset)
                        output.limit(info.offset + info.size)
                        muxer.writeSampleData(track, output, info)
                    }
                    codec.releaseOutputBuffer(index, false)
                    if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) return
                }
            }
        }
    }
}
