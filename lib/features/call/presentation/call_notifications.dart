import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// Thông báo cục bộ của cuộc gọi (dùng `flutter_local_notifications` đã có, plugin đã được `PushNotificationService` khởi tạo):
///
/// - **Cuộc gọi đến khi app ở nền**: thông báo "X đang gọi" kêu nhạc chuông hệ thống, rung, lặp tới khi tắt (cờ
///   INSISTENT), có nút **Nhận** / **Từ chối** (Android). Bấm vào thông báo mở app vào hộp nhận cuộc gọi.
/// - **Đang trong cuộc gọi** (Android): thông báo thường trực kèm dịch vụ nền loại micro để cuộc gọi không bị hệ điều
///   hành cắt tiếng khi người dùng chuyển sang app khác; bấm để quay lại màn cuộc gọi.
class CallNotifications {
  CallNotifications([FlutterLocalNotificationsPlugin? plugin]) : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  static const int incomingId = 73010;
  static const int ongoingId = 73011;
  static const String payloadType = 'ep.call';
  static const String actionAccept = 'ep_call_accept';
  static const String actionDecline = 'ep_call_decline';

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
  bool _foregroundService = false;

  bool get _android => !kIsWeb && Platform.isAndroid;

  AndroidFlutterLocalNotificationsPlugin? get _androidPlugin =>
      _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();

  Future<void> _ensureChannels() async {
    if (_channelsReady || !_android) return;
    _channelsReady = true;
    try {
      await _androidPlugin?.createNotificationChannel(incomingChannel);
      await _androidPlugin?.createNotificationChannel(ongoingChannel);
    } catch (e) {
      debugPrint('[Call] create channels failed: $e');
    }
  }

  /// Payload của thông báo cuộc gọi, đọc lại khi người dùng bấm.
  static String payloadFor(String kind, String callId) => jsonEncode({'type': payloadType, 'kind': kind, 'callId': callId});

  /// Đọc payload; `null` nếu không phải thông báo cuộc gọi.
  static ({String kind, String callId})? parsePayload(String? payload) {
    if (payload == null || payload.isEmpty) return null;
    try {
      final data = jsonDecode(payload);
      if (data is Map && data['type'] == payloadType) {
        return (kind: data['kind']?.toString() ?? '', callId: data['callId']?.toString() ?? '');
      }
    } catch (_) {}
    return null;
  }

  Future<void> showIncoming({required String callId, required String caller, required bool video, required Duration ringFor}) async {
    await _ensureChannels();
    try {
      await _plugin.show(
        id: incomingId,
        title: '$caller đang gọi',
        body: video ? 'Cuộc gọi video đến' : 'Cuộc gọi thoại đến',
        payload: payloadFor('incoming', callId),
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
            timeoutAfter: ringFor.inMilliseconds,
            // FLAG_INSISTENT (4): chuông và rung lặp lại tới khi thông báo bị huỷ.
            additionalFlags: Int32List.fromList(const [4]),
            actions: const [
              AndroidNotificationAction(actionDecline, 'Từ chối', showsUserInterface: true, cancelNotification: true),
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
  }

  /// Bật thông báo "đang trong cuộc gọi". [withMicService]: chạy kèm dịch vụ nền loại micro (Android) — CHỈ gọi khi app
  /// đang ở trước và micro đã được cấp quyền (Android 14 bắt buộc, sai thì hệ điều hành dừng app).
  Future<void> showOngoing({required String callId, required String title, required bool withMicService}) async {
    if (!_android) return;
    await _ensureChannels();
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
