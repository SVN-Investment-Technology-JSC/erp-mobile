package com.savina.powerquality.power_quality_analysis

import android.util.Log
import com.google.firebase.messaging.RemoteMessage
import com.savina.epcall.EpCallPushHandler
import io.flutter.plugins.firebase.messaging.FlutterFirebaseMessagingService

/**
 * Nhận mọi tin FCM của app (thay `FlutterFirebaseMessagingService` của firebase_messaging, xem AndroidManifest.xml). Cuộc gọi đến
 * (`call.incoming`) và huỷ chuông (`call.cancelled`) được dựng/tắt ngay ở tầng native ([EpCallPushHandler]) khi tiến trình vừa được
 * hệ thống dựng lại sau khi vuốt tắt app khỏi đa nhiệm, không chờ engine Flutter. Mọi tin khác đi tiếp đúng như cũ (lớp cha:
 * token mới, đăng ký FID; việc chuyển tin cho Dart do `FlutterFirebaseMessagingReceiver` của plugin lo, không đổi).
 *
 * Isolate nền của firebase_messaging vẫn nhận cùng gói và chạy `handleCallPushInBackground`, nhưng thấy `callId` đã được native
 * ghi nhận trong bộ nhớ chung nên bỏ qua (không đổ chuông lần hai).
 */
class CallAwareMessagingService : FlutterFirebaseMessagingService() {
    override fun onMessageReceived(remoteMessage: RemoteMessage) {
        try {
            val outcome = EpCallPushHandler.handle(applicationContext, remoteMessage.data, remoteMessage.sentTime)
            Log.i("CallAwareMessaging", "call push -> $outcome")
        } catch (e: Throwable) {
            Log.w("CallAwareMessaging", "call push native failed", e)
        }
        super.onMessageReceived(remoteMessage)
    }
}
