import '../../../core/storage/session_vault.dart';
import 'dart:io';
import 'dart:ui' show DartPluginRegistrant;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:firebase_messaging/firebase_messaging.dart';

import '../../../core/realtime/realtime_service.dart';
import '../../auth/presentation/providers/auth_provider.dart';
import '../domain/call_models.dart';
import '../domain/call_push_coordinator.dart';
import '../domain/call_push_logic.dart';
import '../domain/partner_call_notice.dart';
import '../presentation/call_notifications.dart';
import '../presentation/call_voip_ios.dart';
import 'call_api_client.dart';
import 'call_push_store.dart';

/// Phần chạy ở **isolate nền** (app tắt hẳn hoặc ở nền) của cuộc gọi đến qua push FCM. Ghép logic thuần
/// ([CallPushCoordinator]) với thông báo cục bộ và bộ nhớ chung. Chỉ Android: iOS không có CallKit/PushKit nên đã được
/// hệ điều hành hiện thông báo alert thường kèm gói data.
///
/// Phương án lỗi: mọi lỗi đều bị nuốt (chỉ ghi log); thiếu quyền thông báo thì không có gì hiện ra, không làm app sập.
Future<bool> handleCallPushInBackground(RemoteMessage message) async {
  final data = Map<String, dynamic>.from(message.data);
  if (classifyCallPush(data) == CallPushKind.other) return false;
  if (!kIsWeb && Platform.isIOS) {
    // iOS: chuông do CallKit (push VoIP) hiện; người gọi huỷ thì tắt màn CallKit. Kênh native có thể không có ở isolate nền:
    // khi đó mốc hết giờ đổ chuông của native và sự kiện socket vẫn tắt nó.
    final cancel = classifyCallPush(data) == CallPushKind.cancelled ? CallPushCancel.tryParse(data) : null;
    // Gói "tắt chuông" đến cả máy VỪA NHẬN cuộc này (app ở nền sau khi bấm Nghe trên CallKit): `cancel` chỉ tắt chuông, native
    // không kết thúc cuộc đã nhận — kết thúc nó là cắt tiếng rồi iOS cho app ngủ giữa cuộc gọi.
    if (cancel != null) await CallVoipIos.endCall(cancel.callId, reason: 'cancel');
    return true;
  }
  if (kIsWeb || !Platform.isAndroid) return true;
  try {
    DartPluginRegistrant.ensureInitialized();
    final plugin = await _initializedPlugin();
    // Cuộc gọi phía khách của doanh nghiệp mình là khách bằng tài khoản ERP (tầng native EpCallPushHandler nhường gói này cho Dart): đổ chuông
    // toàn màn hình như cuộc gọi nội bộ; thông báo mang mã doanh nghiệp để Nghe / Từ chối đi nguồn cầu nối `connect-partner/<mã-dn>/calls`.
    final coordinator = CallPushCoordinator(
      store: SharedPrefsCallPushStore.instance,
      presenter: CallNotificationPresenter(CallNotifications(plugin)),
    );
    final outcome = await coordinator.onPushData(data, sentAt: message.sentTime);
    debugPrint('[CallPush] background ${data['type']} ${data['callId']} -> $outcome');
  } catch (e, stack) {
    debugPrint('[CallPush] background handler error: $e\n$stack');
  }
  return true;
}

Future<FlutterLocalNotificationsPlugin> _initializedPlugin() async {
  final plugin = FlutterLocalNotificationsPlugin();
  await plugin.initialize(
    settings: const InitializationSettings(android: AndroidInitializationSettings('@drawable/ic_stat_notification')),
  );
  return plugin;
}

/// Bấm nút của thông báo cuộc gọi mà KHÔNG mở app (hiện chỉ có **Từ chối**): chạy ở isolate nền.
/// Tắt chuông ngay, rồi gửi từ chối tới máy chủ bằng socket realtime với phiên đang lưu. Không gửi được (mất mạng, phiên
/// đã hết hạn — isolate nền không tự gia hạn phiên để khỏi tranh chấp mã làm mới với isolate chính) thì ghi lại, app gửi bù
/// khi mở lại nếu cuộc gọi còn hạn; cuộc gọi sẽ tự kết thúc "không ai bắt máy" ở phía người gọi.
@pragma('vm:entry-point')
Future<void> callNotificationBackgroundResponse(NotificationResponse response) async {
  final intent = CallLaunchIntent.fromNotification(response.payload, response.actionId);
  if (intent == null || intent.action != CallNotificationAction.decline) return;
  try {
    DartPluginRegistrant.ensureInitialized();
    WidgetsFlutterBinding.ensureInitialized();
    final plugin = await _initializedPlugin();
    final coordinator = CallPushCoordinator(
      store: SharedPrefsCallPushStore.instance,
      presenter: CallNotificationPresenter(CallNotifications(plugin)),
    );
    await coordinator.finishRinging(intent.callId);
    // Cuộc cầu nối (thông báo mang mã doanh nghiệp, phiên nhân viên): từ chối qua `connect-partner/<mã-dn>/calls/:id/decline`.
    final partner = intent.tenantCode.isNotEmpty && isPartnerCallTenant(intent.tenantCode, await PartnerCallTenantsStore.read(reload: true));
    final sent = partner ? await declinePartnerCallWithStoredSession(intent.tenantCode, intent.callId) : await declineCallWithStoredSession(intent.callId);
    if (!sent) {
      final until = DateTime.fromMillisecondsSinceEpoch(intent.expiresAtMs > 0 ? intent.expiresAtMs : DateTime.now().add(const Duration(seconds: 45)).millisecondsSinceEpoch)
          .add(kCallPushDeclineGrace);
      await SharedPrefsCallPushStore.instance.transact((s) => s.addPendingDecline(intent.callId, until));
    }
    debugPrint('[CallPush] background decline ${intent.callId} sent=$sent');
  } catch (e, stack) {
    debugPrint('[CallPush] background response error: $e\n$stack');
  }
}

/// Từ chối cuộc gọi phía khách của doanh nghiệp [tenantCode] (cầu nối tài khoản ERP) bằng cookie phiên ERP đã lưu: REST, không có socket dự phòng.
Future<bool> declinePartnerCallWithStoredSession(String tenantCode, String callId) async {
  try {
    final stored = await SessionVault.readCookies();
    if (stored == null || stored.isEmpty) return false;
    if (AuthProvider.isAccessTokenExpiringSoon(stored, leadMargin: Duration.zero)) return false;
    return await CallApiClient.declineWithCookies(callId, stored, base: connectPartnerCallRoot(tenantCode)) == true;
  } catch (_) {
    return false;
  }
}

/// Gửi `call.decline` bằng cookie phiên đã lưu (không gia hạn phiên). `true` nếu máy chủ đã trả lời (kể cả "cuộc gọi không
/// còn"); `false` nếu chưa gửi được (không phiên, phiên hết hạn, không nối được socket).
Future<bool> declineCallWithStoredSession(String callId) async {
  String cookies;
  try {
    final stored = await SessionVault.readCookies();
    if (stored == null || stored.isEmpty) return false;
    if (AuthProvider.isAccessTokenExpiringSoon(stored, leadMargin: Duration.zero)) return false;
    cookies = stored;
  } catch (_) {
    return false;
  }
  // REST trước: một request, không chờ bắt tay socket. Máy chủ cũ (404) / chưa gửi được thì thử socket như trước.
  final rest = await CallApiClient.declineWithCookies(callId, cookies);
  if (rest == true) return true;
  // Isolate nền không được làm mới phiên (xoay mã làm mới tranh chấp với isolate chính).
  RealtimeService.allowSessionRefresh = false;
  // Giữ socket mở trong lúc gửi (socket nối lười theo người nghe).
  final release = RealtimeService.instance.listen(kCallStateEvent, (_) {});
  try {
    final ack = CallAck.parse(await RealtimeService.instance.request(kCallDeclineEvent, {'callId': callId}));
    return ack.ok || ack.error != 'unavailable';
  } catch (e) {
    debugPrint('[CallPush] decline failed: $e');
    return false;
  } finally {
    release();
  }
}
