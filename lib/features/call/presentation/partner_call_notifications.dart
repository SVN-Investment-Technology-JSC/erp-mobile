import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../domain/partner_call_notice.dart';

/// Thông báo THƯỜNG cho cuộc gọi phía khách của doanh nghiệp khác ([PartnerCallNotice]): kênh thông báo chung của app (không phải kênh chuông
/// cuộc gọi), không full-screen, không chuông lặp, không nút Nghe/Từ chối. Chạy được ở isolate nền (app đã tắt) lẫn khi app đang mở.
class PartnerCallNotifications implements PartnerCallPresenter {
  PartnerCallNotifications([FlutterLocalNotificationsPlugin? plugin]) : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;

  /// Cùng kênh thông báo chung của `PushNotificationService` (tạo lại ở isolate nền nếu chưa có; tạo kênh là thao tác lặp lại an toàn).
  static const AndroidNotificationChannel channel = AndroidNotificationChannel(
    'svn_erp_high_importance_channel',
    'SVN ERP Notifications',
    description: 'Kênh nhận thông báo quan trọng từ hệ thống SVN ERP',
    importance: Importance.max,
    playSound: true,
    enableVibration: true,
    showBadge: true,
  );

  @override
  Future<void> show(PartnerCallNotice notice) async {
    try {
      await _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()?.createNotificationChannel(channel);
      await _plugin.show(
        id: notice.id,
        title: notice.title,
        body: notice.body,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            channel.id,
            channel.name,
            channelDescription: channel.description,
            icon: '@drawable/ic_stat_notification',
            importance: Importance.high,
            priority: Priority.high,
            category: AndroidNotificationCategory.message,
            visibility: NotificationVisibility.public,
            autoCancel: true,
          ),
          iOS: const DarwinNotificationDetails(presentAlert: true, presentSound: true),
        ),
        payload: jsonEncode(notice.payload),
      );
    } catch (e) {
      debugPrint('[PartnerCall] show failed: $e');
    }
  }

  @override
  Future<void> cancel(String callId) async {
    try {
      await _plugin.cancel(id: partnerCallNotificationId(callId));
    } catch (e) {
      debugPrint('[PartnerCall] cancel failed: $e');
    }
  }
}
