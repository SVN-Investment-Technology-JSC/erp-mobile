import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../domain/call_models.dart';
import '../domain/call_push_coordinator.dart';
import '../domain/call_push_logic.dart';
import 'call_ring_native.dart';

/// Thông báo cục bộ của cuộc gọi (dùng `flutter_local_notifications` đã có, plugin đã được `PushNotificationService` khởi tạo):
///
/// - **Cuộc gọi đến khi app ở nền hoặc đã tắt hẳn** (cả isolate FCM nền): Android dùng plugin nội bộ `ep_call_ring`
///   ([CallRingNative]: `CallStyle` nút Trả lời/Từ chối lớn, kênh mới `ep_call_ring_v2`); plugin lỗi thì dùng đường cũ dưới đây.
///   Đường cũ: thông báo "X đang gọi" kêu nhạc chuông hệ thống,
///   rung, lặp tới khi tắt (cờ INSISTENT), toàn màn hình khi máy khoá (`fullScreenIntent`, Android 14+ cần người dùng cấp
///   quyền, chưa cấp thì tự rơi về thông báo nổi), có nút **Nhận** (mở app) / **Từ chối** (xử lý ở isolate nền, không mở
///   app). Bấm vào thân thông báo mở app vào màn nhận cuộc gọi.
/// - **Đang trong cuộc gọi** (Android): thông báo thường trực kèm dịch vụ nền loại micro để cuộc gọi không bị hệ điều
///   hành cắt tiếng khi người dùng chuyển sang app khác; bấm để quay lại màn cuộc gọi.
class CallNotifications {
  CallNotifications([FlutterLocalNotificationsPlugin? plugin]) : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  static const int incomingId = 73010;
  static const int ongoingId = 73011;
  static const String payloadType = CallNotificationPayload.type;
  static const String actionAccept = kCallActionAccept;
  static const String actionDecline = kCallActionDecline;

  static const AndroidNotificationChannel incomingChannel = AndroidNotificationChannel(
    'ep_call_incoming_v1',
    'Cuộc gọi đến',
    description: 'Đổ chuông khi có cuộc gọi thoại/video trong chat nội bộ',
    importance: Importance.max,
    playSound: true,
    sound: UriAndroidNotificationSound('content://settings/system/ringtone'),
    enableVibration: true,
    audioAttributesUsage: AudioAttributesUsage.notificationRingtone,
  );

  static const AndroidNotificationChannel ongoingChannel = AndroidNotificationChannel(
    'ep_call_ongoing_v1',
    'Cuộc gọi đang diễn ra',
    description: 'Giữ cuộc gọi khi bạn chuyển sang ứng dụng khác',
    importance: Importance.low,
    playSound: false,
    enableVibration: false,
  );

  final FlutterLocalNotificationsPlugin _plugin;
  bool _channelsReady = false;
  bool _ongoingChannelReady = false;
  bool _foregroundService = false;

  bool get _android => !kIsWeb && Platform.isAndroid;

  AndroidFlutterLocalNotificationsPlugin? get _androidPlugin =>
      _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();

  /// Kênh cũ `ep_call_incoming_v1` chỉ tạo khi phải dùng đường dự phòng (plugin `ep_call_ring` lỗi); bình thường thông báo cuộc
  /// gọi đến đi kênh mới `ep_call_ring_v2` do plugin tạo.
  Future<void> _ensureChannels() async {
    if (_channelsReady || !_android) return;
    _channelsReady = true;
    try {
      await _androidPlugin?.createNotificationChannel(incomingChannel);
    } catch (e) {
      debugPrint('[Call] create channels failed: $e');
    }
    await _ensureOngoingChannel();
  }

  Future<void> _ensureOngoingChannel() async {
    if (_ongoingChannelReady || !_android) return;
    _ongoingChannelReady = true;
    try {
      await _androidPlugin?.createNotificationChannel(ongoingChannel);
    } catch (e) {
      debugPrint('[Call] create ongoing channel failed: $e');
    }
  }

  /// Payload của thông báo cuộc gọi, đọc lại khi người dùng bấm.
  static String payloadFor(String kind, String callId) => CallNotificationPayload(kind: kind, callId: callId).encode();

  /// Đọc payload; `null` nếu không phải thông báo cuộc gọi.
  static ({String kind, String callId})? parsePayload(String? payload) {
    final parsed = CallNotificationPayload.tryParse(payload);
    return parsed == null ? null : (kind: parsed.kind, callId: parsed.callId);
  }

  /// Hiện thông báo cuộc gọi đến (dùng cho cuộc gọi báo qua socket khi app ở nền).
  Future<void> showIncoming({
    required String callId,
    required String caller,
    required bool video,
    required Duration ringFor,
    String conversationId = '',
    DateTime? expiresAt,
    String? meetingTitle,
    String tenantCode = '',
  }) =>
      _showIncoming(
        callId: callId,
        title: meetingTitle != null ? '$caller mời bạn vào cuộc họp' : '$caller đang gọi',
        body: meetingTitle ?? (video ? 'Cuộc gọi video đến' : 'Cuộc gọi thoại đến'),
        ringFor: ringFor,
        payload: CallNotificationPayload(
          kind: 'incoming',
          callId: callId,
          caller: caller,
          media: video ? CallMedia.video : CallMedia.audio,
          expiresAtMs: (expiresAt ?? DateTime.now().add(ringFor)).millisecondsSinceEpoch,
          conversationId: conversationId,
          tenantCode: tenantCode,
        ),
      );

  /// Hiện thông báo cuộc gọi đến từ gói push FCM (isolate nền, app có thể đã tắt hẳn).
  Future<void> showIncomingPush(CallPushIncoming incoming, Duration ringFor) => _showIncoming(
        callId: incoming.callId,
        title: incoming.title,
        body: incoming.body,
        ringFor: ringFor,
        payload: CallNotificationPayload(
          kind: 'incoming',
          callId: incoming.callId,
          caller: incoming.callerLabel,
          media: incoming.media,
          expiresAtMs: incoming.expiresAt.millisecondsSinceEpoch,
          conversationId: incoming.conversationId,
          tenantCode: incoming.connect ? incoming.tenantCode : '',
        ),
      );

  Future<void> _showIncoming({
    required String callId,
    required String title,
    required String body,
    required Duration ringFor,
    required CallNotificationPayload payload,
  }) async {
    if (ringFor <= Duration.zero) return;
    // Android: thông báo cuộc gọi kiểu điện thoại (CallStyle, chuông hệ thống lặp, toàn màn hình) qua plugin nội bộ.
    if (_android &&
        await CallRingNative.showIncoming(
          payload: payload.encode(),
          title: title,
          body: body,
          caller: payload.caller.isNotEmpty ? payload.caller : title,
          video: payload.media == CallMedia.video,
          ringFor: ringFor,
        )) {
      return;
    }
    await _ensureChannels();
    try {
      await _plugin.show(
        id: incomingId,
        title: title,
        body: body,
        payload: payload.encode(),
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            incomingChannel.id,
            incomingChannel.name,
            channelDescription: incomingChannel.description,
            importance: Importance.max,
            priority: Priority.max,
            category: AndroidNotificationCategory.call,
            visibility: NotificationVisibility.public,
            sound: incomingChannel.sound,
            audioAttributesUsage: AudioAttributesUsage.notificationRingtone,
            ongoing: true,
            autoCancel: false,
            // Máy khoá / tắt màn hình: mở thẳng app như cuộc gọi đến (Android 14+ cần quyền "Thông báo toàn màn hình";
            // chưa cấp thì hệ điều hành tự hạ xuống thông báo nổi, chuông vẫn kêu).
            fullScreenIntent: true,
            timeoutAfter: ringFor.inMilliseconds,
            // FLAG_INSISTENT (4): chuông và rung lặp lại tới khi thông báo bị huỷ.
            additionalFlags: Int32List.fromList(const [4]),
            actions: const [
              // Từ chối: chạy ở isolate nền, không mở app (mở app thì lộ giao diện trên màn hình khoá).
              AndroidNotificationAction(actionDecline, 'Từ chối', showsUserInterface: false, cancelNotification: true),
              AndroidNotificationAction(actionAccept, 'Nhận', showsUserInterface: true, cancelNotification: true),
            ],
          ),
          iOS: const DarwinNotificationDetails(presentAlert: true, presentSound: true, presentBanner: true, presentList: true),
        ),
      );
    } catch (e) {
      debugPrint('[Call] show incoming notification failed: $e');
    }
  }

  Future<void> cancelIncoming() async {
    try {
      await _plugin.cancel(id: incomingId);
    } catch (_) {}
    // Cùng id với thông báo của plugin `ep_call_ring`; huỷ thêm bằng plugin cho chắc (isolate nào cũng gọi được).
    await CallRingNative.cancelIncoming();
  }

  /// Bật thông báo "đang trong cuộc gọi". [withMicService]: chạy kèm dịch vụ nền loại micro (Android) — CHỈ gọi khi app
  /// đang ở trước và micro đã được cấp quyền (Android 14 bắt buộc, sai thì hệ điều hành dừng app).
  Future<void> showOngoing({required String callId, required String title, required bool withMicService}) async {
    if (!_android) return;
    await _ensureOngoingChannel();
    final details = AndroidNotificationDetails(
      ongoingChannel.id,
      ongoingChannel.name,
      channelDescription: ongoingChannel.description,
      importance: Importance.low,
      priority: Priority.low,
      category: AndroidNotificationCategory.call,
      ongoing: true,
      autoCancel: false,
      onlyAlertOnce: true,
      playSound: false,
      enableVibration: false,
    );
    try {
      if (withMicService && !_foregroundService) {
        await _androidPlugin?.startForegroundService(
          id: ongoingId,
          title: 'Đang trong cuộc gọi',
          body: title,
          notificationDetails: details,
          payload: payloadFor('ongoing', callId),
          startType: AndroidServiceStartType.startNotSticky,
          foregroundServiceTypes: {AndroidServiceForegroundType.foregroundServiceTypeMicrophone},
        );
        _foregroundService = true;
      } else if (!_foregroundService) {
        await _plugin.show(
          id: ongoingId,
          title: 'Đang trong cuộc gọi',
          body: title,
          payload: payloadFor('ongoing', callId),
          notificationDetails: NotificationDetails(android: details),
        );
      }
    } catch (e) {
      debugPrint('[Call] ongoing notification failed: $e');
    }
  }

  bool get hasMicService => _foregroundService;

  Future<void> cancelOngoing() async {
    try {
      if (_foregroundService) {
        _foregroundService = false;
        await _androidPlugin?.stopForegroundService();
      }
      await _plugin.cancel(id: ongoingId);
    } catch (_) {}
  }
}

/// Cài thật của [CallRingPresenter] trên `flutter_local_notifications` (chạy được ở cả isolate nền).
class CallNotificationPresenter implements CallRingPresenter {
  CallNotificationPresenter(this._notifications);

  final CallNotifications _notifications;

  @override
  Future<void> show(CallPushIncoming incoming, Duration ringFor) => _notifications.showIncomingPush(incoming, ringFor);

  @override
  Future<void> dismiss(String callId) => _notifications.cancelIncoming();
}
