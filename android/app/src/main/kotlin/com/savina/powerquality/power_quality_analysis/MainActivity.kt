package com.savina.powerquality.power_quality_analysis

import android.Manifest
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.PowerManager
import android.provider.Settings
import android.view.WindowManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Cuộc gọi đến khi app tắt/ở nền: thông báo toàn màn hình của `flutter_local_notifications` mở Activity này. Chỉ khi Activity
 * được mở từ một thông báo cuộc gọi ĐANG ĐỔ CHUÔNG (payload JSON có `"type":"ep.call"` và `"kind":"incoming"`) mới cho hiện
 * trên màn hình khoá và bật màn hình; mở app bình thường thì không đụng tới. Bấm "Nghe" trên màn hình khoá thì vào cuộc gọi
 * NGAY, KHÔNG đòi mở khoá (như Zalo / ứng dụng Điện thoại); màn hình khoá chỉ hiện màn cuộc gọi, còn lại của app vẫn khoá.
 * Cờ được giữ suốt cuộc gọi (Dart báo `setCallActive`), kể cả khi màn hình tắt giữa cuộc (áp tai, bấm nút nguồn); tháo khi
 * Activity dừng mà không còn cuộc gọi, hoặc khi Dart báo hết cuộc gọi (`releaseLockScreen`).
 * Kênh `ep_call/native`: quyền thông báo toàn màn hình (Android 14+) và tối ưu pin, để hướng dẫn người dùng bật.
 *
 * Kế thừa `FlutterFragmentActivity` (không phải `FlutterActivity`) vì `local_auth` (Face ID / vân tay của tài khoản khách SVN Connect)
 * cần `FragmentActivity` để hiện hộp `BiometricPrompt`.
 */
class MainActivity : FlutterFragmentActivity() {
    companion object {
        /** Id thông báo cuộc gọi đến (trùng `CallNotifications.incomingId` và plugin `ep_call_ring`). */
        private const val INCOMING_CALL_NOTIFICATION_ID = 73010
    }

    private var lockScreenOpened = false
    /** Đang trong / đang vào cuộc gọi (Dart báo qua `setCallActive`): không tháo cờ màn hình khoá khi Activity dừng. */
    private var callActive = false
    /** Tắt màn hình khi áp tai trong cuộc gọi thoại (cảm biến tiệm cận), xem `setProximity`. */
    private var proximityLock: PowerManager.WakeLock? = null
    /** Ghi âm cuộc gọi (kênh `ep_call/recording`, xem `CallRecording.kt`). */
    private var callRecording: CallRecording? = null
    /**
     * Nhận tệp / văn bản chia sẻ từ ứng dụng khác (kênh `ep_share/incoming`, xem `IncomingShareBridge.kt`). Bảng Chia sẻ mở
     * `ShareReceiverActivity` (không phải Activity này); nó chép tệp xong mới đánh thức Activity này bằng
     * `IncomingShareStore.ACTION_INCOMING`, nên không bao giờ có MainActivity/engine thứ hai.
     */
    private var incomingShareBridge: IncomingShareBridge? = null

    private fun shareBridge(): IncomingShareBridge =
        incomingShareBridge ?: IncomingShareBridge(applicationContext).also { incomingShareBridge = it }

    override fun onCreate(savedInstanceState: Bundle?) {
        applyCallLockScreen(intent)
        super.onCreate(savedInstanceState)
        shareBridge().onActivityCreated(intent, savedInstanceState)
    }

    override fun onNewIntent(intent: Intent) {
        applyCallLockScreen(intent)
        super.onNewIntent(intent)
        incomingShareBridge?.onNewIntent(intent)
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (callRecording?.onActivityResult(requestCode, resultCode, data) == true) return
        super.onActivityResult(requestCode, resultCode, data)
    }

    /** Bật/tắt khoá cảm biến tiệm cận: áp tai thì màn hình tắt, bỏ ra thì sáng lại (như ứng dụng Điện thoại). */
    private fun setProximity(on: Boolean) {
        try {
            if (on) {
                if (proximityLock?.isHeld == true) return
                val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
                if (!pm.isWakeLockLevelSupported(PowerManager.PROXIMITY_SCREEN_OFF_WAKE_LOCK)) return
                val lock = pm.newWakeLock(PowerManager.PROXIMITY_SCREEN_OFF_WAKE_LOCK, "svnerp:call-proximity")
                lock.setReferenceCounted(false)
                // Chốt an toàn: tối đa 4 giờ dù Dart quên tắt.
                lock.acquire(4 * 60 * 60 * 1000L)
                proximityLock = lock
            } else {
                proximityLock?.let { if (it.isHeld) it.release(PowerManager.RELEASE_FLAG_WAIT_FOR_NO_PROXIMITY) }
                proximityLock = null
            }
        } catch (_: Exception) {
        }
    }

    override fun onDestroy() {
        setProximity(false)
        super.onDestroy()
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        callRecording?.dispose()
        callRecording = null
        incomingShareBridge?.detach()
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onStop() {
        // Màn hình tắt giữa cuộc gọi (áp tai / nút nguồn) cũng làm Activity dừng: GIỮ cờ để bật lại là thấy màn cuộc gọi ngay.
        if (!callActive) releaseLockScreen()
        super.onStop()
    }

    private fun isIncomingCallIntent(intent: Intent?): Boolean {
        val payload = intent?.getStringExtra("payload") ?: return false
        return payload.contains("\"type\":\"ep.call\"") && payload.contains("\"kind\":\"incoming\"")
    }

    private fun applyCallLockScreen(intent: Intent?) {
        if (!isIncomingCallIntent(intent)) return
        lockScreenOpened = true
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            setShowWhenLocked(true)
            setTurnScreenOn(true)
        } else {
            @Suppress("DEPRECATION")
            window.addFlags(
                WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON,
            )
        }
        // Bấm "Nghe": vào cuộc gọi ngay trên màn hình khoá, KHÔNG đòi mở khoá (trước đây gọi `requestDismissKeyguard` nên phải
        // nhập vân tay/mã mới thấy cuộc gọi). Tắt chuông ngay (không chờ Flutter khởi động). Thân thông báo / màn toàn màn hình
        // (`ep_call_show`) thì để chuông kêu tiếp tới khi màn cuộc gọi đến trong app hiện ra.
        if (intent?.getStringExtra("actionId") == "ep_call_accept") {
            try {
                (getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager).cancel(INCOMING_CALL_NOTIFICATION_ID)
            } catch (_: Exception) {
            }
        }
    }

    private fun releaseLockScreen() {
        callActive = false
        if (!lockScreenOpened) return
        lockScreenOpened = false
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            setShowWhenLocked(false)
            setTurnScreenOn(false)
        } else {
            @Suppress("DEPRECATION")
            window.clearFlags(
                WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON,
            )
        }
    }

    private fun openSettings(primary: Intent, fallback: Intent) {
        try {
            startActivity(primary.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        } catch (_: Exception) {
            try {
                startActivity(fallback.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            } catch (_: Exception) {
            }
        }
    }

    private fun appDetailsIntent() =
        Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$packageName"))

    /**
     * Trang quyền riêng của hãng (Xiaomi: "Hiển thị trên màn hình khoá", "Hiển thị cửa sổ bật lên khi chạy nền", "Tự khởi
     * động"; Oppo/Realme/OnePlus, Vivo, Huawei/Honor: quản lý tự khởi động). Không mở được thì về trang thông tin app.
     */
    private fun oemCallSettingsIntent(): Intent? {
        val maker = (Build.MANUFACTURER ?: "").lowercase()
        return when {
            maker in setOf("xiaomi", "redmi", "poco") ->
                Intent("miui.intent.action.APP_PERM_EDITOR")
                    .setClassName("com.miui.securitycenter", "com.miui.permcenter.permissions.PermissionsEditorActivity")
                    .putExtra("extra_pkgname", packageName)
            maker in setOf("oppo", "realme", "oneplus") ->
                Intent().setClassName("com.coloros.safecenter", "com.coloros.safecenter.permission.startup.StartupAppListActivity")
            maker in setOf("vivo", "iqoo") ->
                Intent().setClassName("com.vivo.permissionmanager", "com.vivo.permissionmanager.activity.BgStartUpManagerActivity")
            maker == "samsung" ->
                Intent().setClassName("com.samsung.android.lool", "com.samsung.android.sm.ui.battery.BatteryActivity")
            maker in setOf("huawei", "honor") ->
                Intent().setClassName("com.huawei.systemmanager", "com.huawei.systemmanager.startupmgr.ui.StartupNormalAppListActivity")
            else -> null
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        callRecording?.dispose()
        callRecording = CallRecording(this, flutterEngine.dartExecutor.binaryMessenger)
        shareBridge().attach(flutterEngine.dartExecutor.binaryMessenger)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "ep_call/native").setMethodCallHandler { call, result ->
            when (call.method) {
                "setKeepScreenOn" -> {
                    val on = call.argument<Boolean>("on") ?: false
                    runOnUiThread {
                        if (on) window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        else window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                    }
                    result.success(null)
                }
                "setProximity" -> {
                    val on = call.argument<Boolean>("on") ?: false
                    runOnUiThread { setProximity(on) }
                    result.success(null)
                }
                // Mức API Android: Face ID / vân tay của khách chỉ bật từ Android 9 (API 28), xem `LocalAuthBiometricAuthenticator`.
                "sdkInt" -> result.success(Build.VERSION.SDK_INT)
                "hasMicPermission" -> {
                    result.success(checkSelfPermission(Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED)
                }
                "canUseFullScreenIntent" -> {
                    val ok = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                        (getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager).canUseFullScreenIntent()
                    } else {
                        true
                    }
                    result.success(ok)
                }
                "openFullScreenIntentSettings" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                        openSettings(
                            Intent(Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT, Uri.parse("package:$packageName")),
                            appDetailsIntent(),
                        )
                    } else {
                        openSettings(appDetailsIntent(), appDetailsIntent())
                    }
                    result.success(null)
                }
                "canDrawOverlays" -> {
                    result.success(Build.VERSION.SDK_INT < Build.VERSION_CODES.M || Settings.canDrawOverlays(this))
                }
                "openOverlaySettings" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                        openSettings(
                            Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION, Uri.parse("package:$packageName")),
                            appDetailsIntent(),
                        )
                    } else {
                        openSettings(appDetailsIntent(), appDetailsIntent())
                    }
                    result.success(null)
                }
                "isIgnoringBatteryOptimizations" -> {
                    val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
                    result.success(pm.isIgnoringBatteryOptimizations(packageName))
                }
                "openBatterySettings" -> {
                    openSettings(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS), appDetailsIntent())
                    result.success(null)
                }
                "openAppNotificationSettings" -> {
                    openSettings(
                        Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_APP_PACKAGE, packageName),
                        appDetailsIntent(),
                    )
                    result.success(null)
                }
                "openOemCallSettings" -> {
                    openSettings(oemCallSettingsIntent() ?: appDetailsIntent(), appDetailsIntent())
                    result.success(null)
                }
                "openAppDetails" -> {
                    openSettings(appDetailsIntent(), appDetailsIntent())
                    result.success(null)
                }
                "releaseLockScreen" -> {
                    runOnUiThread { releaseLockScreen() }
                    result.success(null)
                }
                "setCallActive" -> {
                    val on = call.argument<Boolean>("on") ?: false
                    runOnUiThread { callActive = on }
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }
}
