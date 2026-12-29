import '../../../chat/domain/chat_sticker_logic.dart' show chatStickerSafeText;
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:dio/dio.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../../firebase_options.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../../core/network/api_client_helper.dart';
import '../../../../core/app_update/app_update_logic.dart';
import '../../../../core/app_update/app_update_service.dart';
import '../../../call/data/call_push_background.dart';
import '../../../connect/data/connect_inbox_access.dart';
import '../../../connect/data/connect_push_registrar.dart';
import '../../../connect/data/connect_partner_push.dart';
import '../../../call/domain/call_launch_inbox.dart';
import '../../../call/domain/call_push_logic.dart';
import '../../../call/presentation/call_voip_ios.dart';
import '../../domain/chat_push_logic.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  // Cuộc gọi đến / huỷ cuộc gọi (data-only, ưu tiên cao): hiện hoặc tắt thông báo cuộc gọi ngay, không chờ khởi tạo Firebase.
  try {
    if (await handleCallPushInBackground(message)) return;
  } catch (e) {
    debugPrint('[PushNotificationService] Call push background error: $e');
  }
  // Gói im lặng "đã đọc cuộc này ở máy khác": gỡ thông báo chat cùng thẻ ngay (Android: gói data-only chạy được ở đây khi app ở nền/đã tắt).
  try {
    if (await handleChatReadInBackground(message)) return;
  } catch (e) {
    debugPrint('[PushNotificationService] Chat read background error: $e');
  }
  try {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
    debugPrint('[PushNotificationService] Handling background message: ${message.messageId}');
  } catch (e) {
    debugPrint('[PushNotificationService] Background handler error: $e');
  }
}

/// Gỡ thông báo chat khi nhận gói "đã đọc ở máy khác" lúc app ở nền. Trả `true` nếu đã xử lý (không cần làm gì thêm).
/// Thông báo do hệ thống (FCM) hiện trên Android mang thẻ `tag` và mã 0; thông báo do app tự hiện dùng mã băm của thẻ: gỡ cả hai.
@pragma('vm:entry-point')
Future<bool> handleChatReadInBackground(RemoteMessage message) async {
  final data = Map<String, dynamic>.from(message.data);
  if (!isChatReadCancel(data)) return false;
  final tag = chatReadCancelTag(data);
  if (tag.isEmpty) return true;
  await PushNotificationService.cancelAnyByTag(FlutterLocalNotificationsPlugin(), tag);
  return true;
}

class PushNotificationService {
  PushNotificationService._() {
    _dio = Dio(BaseOptions(
      baseUrl: AuthProvider.authBaseUrl,
      connectTimeout: const Duration(seconds: 8),
      receiveTimeout: const Duration(seconds: 15),
    ));
    ApiClientHelper.configureDio(_dio);
  }

  static final PushNotificationService instance = PushNotificationService._();

  late final Dio _dio;
  FirebaseMessaging get _fcm => FirebaseMessaging.instance;
  final FlutterLocalNotificationsPlugin _localNotifications = FlutterLocalNotificationsPlugin();

  String? _fcmToken;
  String? get fcmToken => _fcmToken;
  bool _initialized = false;

  /// Android Notification Channel for Heads-up notifications
  static const AndroidNotificationChannel _androidChannel = AndroidNotificationChannel(
    'svn_erp_high_importance_channel',
    'SVN ERP Notifications',
    description: 'Kênh nhận thông báo quan trọng từ hệ thống SVN ERP',
    importance: Importance.max,
    playSound: true,
    enableVibration: true,
    showBadge: true,
  );

  /// Callback when a notification is tapped by the user
  void Function(Map<String, dynamic> data)? onNotificationTapped;

  /// Bộ xử lý riêng cho thông báo cục bộ (vd. cuộc gọi đến: nút Nhận/Từ chối). Trả `true` nếu đã xử lý xong,
  /// khi đó thông báo không đi tiếp vào bộ điều hướng thông báo chung.
  static bool Function(NotificationResponse response)? localResponseHandler;

  /// Gói FCM `call.incoming` / `call.cancelled` đến khi app đang MỞ (foreground). Do `CallService` đặt khi đã đăng nhập.
  /// Không đặt (chưa đăng nhập) thì bỏ qua gói, không hiện thông báo chung.
  static Future<void> Function(Map<String, dynamic> data, DateTime? sentAt)? callPushForegroundHandler;

  /// Gói FCM `call.missed` (cuộc gọi nhỡ, có khối hiển thị) đến khi app đang MỞ. Trả `true` nếu app đã tự báo cuộc nhỡ này
  /// (toast "Cuộc gọi ... nhỡ" của `CallController`) nên KHÔNG hiện thêm thông báo hệ thống. Bấm thông báo mở hội thoại
  /// theo `deepLink` qua bộ điều hướng chung.
  static bool Function(Map<String, dynamic> data)? callMissedForegroundHandler;

  /// Callback when a foreground push indicates notification bell items were withdrawn/updated
  void Function()? onNotificationListInvalidated;

  Future<void> init({void Function(Map<String, dynamic> data)? onNotificationTapped}) async {
    if (_initialized) return;
    _initialized = true;
    this.onNotificationTapped = onNotificationTapped;

    try {
      // 1. Initialize Firebase Core
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );

      // 2. Set Background Message Handler
      FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
    } catch (e, stack) {
      debugPrint('[PushNotificationService] Firebase Core init error: $e\n$stack');
    }

    // 3. Run permissions, local notifications and token setup in background (Never block UI rendering)
    unawaited(_setupAsync());
  }

  Future<void> _setupAsync() async {
    try {
      // Setup Local Notifications (for Foreground banner)
      await _setupLocalNotifications();

      // Nghe sự kiện bấm thông báo NGAY (trước xin quyền/lấy token: iOS có thể chờ APNs tới 8 giây), để bấm thông báo
      // lúc app đang tắt mở đúng đích không bị trễ.
      try {
        _setupMessageListeners();
      } catch (e) {
        debugPrint('[PushNotificationService] Message listeners error: $e');
      }

      // iOS: token PushKit để đổ chuông cuộc gọi bằng CallKit khi app tắt hẳn. Token đổi thì đăng ký lại thiết bị.
      CallVoipIos.onTokenChanged = () => unawaited(registerDeviceToken());
      await CallVoipIos.init();

      // Request user notification permissions
      await _requestPermissions();

      // Retrieve FCM / APNs Token
      await _retrieveToken();

      // Listen for Token updates
      // ignore: deprecated_member_use
      _fcm.onTokenRefresh.listen((newToken) {
        _fcmToken = newToken;
        debugPrint('[PushNotificationService] Token refreshed: $newToken');
        registerDeviceToken(token: newToken);
      });

      // Auto register token if user is already logged in
      registerDeviceToken();
    } catch (e, stack) {
      debugPrint('[PushNotificationService] Setup async error: $e\n$stack');
    }
  }

  Future<void> _requestPermissions() async {
    try {
      final settings = await _fcm.requestPermission(
        alert: true,
        announcement: false,
        badge: true,
        carPlay: false,
        criticalAlert: false,
        provisional: false,
        sound: true,
      );

      debugPrint('[PushNotificationService] Permission status: ${settings.authorizationStatus}');

      // For iOS foreground notifications presentation
      await _fcm.setForegroundNotificationPresentationOptions(
        alert: true,
        badge: true,
        sound: true,
      );
    } catch (e) {
      debugPrint('[PushNotificationService] Request permission error: $e');
    }
  }

  Future<void> _setupLocalNotifications() async {
    try {
      const androidSettings = AndroidInitializationSettings('@drawable/ic_stat_notification');
      const darwinSettings = DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      );

      const initSettings = InitializationSettings(
        android: androidSettings,
        iOS: darwinSettings,
      );

      await _localNotifications.initialize(
        settings: initSettings,
        onDidReceiveNotificationResponse: (response) {
          if (localResponseHandler?.call(response) ?? false) return;
          // Thông báo cuộc gọi bấm khi chưa có bộ điều khiển cuộc gọi (chưa đăng nhập xong): giữ ý định, CallService mở sau.
          final callIntent = CallLaunchIntent.fromNotification(response.payload, response.actionId);
          if (callIntent != null) {
            CallLaunchInbox.put(callIntent);
            return;
          }
          final payload = response.payload;
          if (payload != null && payload.isNotEmpty) {
            try {
              final dynamic decoded = jsonDecode(payload);
              if (decoded is Map<String, dynamic>) {
                _handleNotificationPayload(decoded);
                return;
              }
            } catch (_) {}
            _handleNotificationPayload({'payload': payload});
          }
        },
        // Nút không mở app của thông báo cuộc gọi (Từ chối): chạy ở isolate nền, kể cả khi app đã tắt.
        onDidReceiveBackgroundNotificationResponse: callNotificationBackgroundResponse,
      );

      // App đang tắt mà người dùng bấm thông báo cục bộ (hiện lúc app còn mở): plugin không gọi
      // `onDidReceiveNotificationResponse`, phải đọc chi tiết lần khởi chạy để mở đúng đích.
      try {
        final launch = await _localNotifications.getNotificationAppLaunchDetails();
        final launchPayload = launch?.notificationResponse?.payload;
        if (launch?.didNotificationLaunchApp == true && launchPayload != null && launchPayload.isNotEmpty) {
          // Thông báo cuộc gọi đến (bấm Nhận, bấm thân, hoặc màn toàn màn hình tự mở app): mở màn nhận cuộc gọi sau đăng nhập.
          final callIntent = CallLaunchIntent.fromNotification(launchPayload, launch?.notificationResponse?.actionId);
          if (callIntent != null) {
            CallLaunchInbox.put(callIntent);
          } else {
            final dynamic decoded = jsonDecode(launchPayload);
            if (decoded is Map) _handleNotificationPayload(Map<String, dynamic>.from(decoded));
          }
        }
      } catch (e) {
        debugPrint('[PushNotificationService] Launch details error: $e');
      }

      // Create Android Channel
      if (!kIsWeb && Platform.isAndroid) {
        final androidImplementation = _localNotifications
            .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
        if (androidImplementation != null) {
          await androidImplementation.createNotificationChannel(_androidChannel);
          await androidImplementation.requestNotificationsPermission();
        }
      }
    } catch (e) {
      debugPrint('[PushNotificationService] Setup local notifications error: $e');
    }
  }

  Future<String?> _retrieveToken() async {
    try {
      if (!kIsWeb && Platform.isIOS) {
        String? apnsToken;
        // Trên thiết bị iPhone thật, APNs token có thể mất 3-6 giây để đăng ký với Apple
        for (int i = 0; i < 8; i++) {
          try {
            apnsToken = await _fcm.getAPNSToken();
            if (apnsToken != null) break;
          } catch (_) {}
          await Future.delayed(const Duration(seconds: 1));
        }

        debugPrint('[PushNotificationService] APNs Token: $apnsToken');
        if (apnsToken == null) {
          debugPrint('[PushNotificationService] APNs token is null (iOS Simulator hoặc đang chờ APNs).');
        }
      }

      // ignore: deprecated_member_use
      _fcmToken = await _fcm.getToken();
      debugPrint('====================================================');
      debugPrint('[FCM TOKEN] -> $_fcmToken');
      debugPrint('====================================================');
      if (_fcmToken != null) {
        registerDeviceToken(token: _fcmToken);
      }
      return _fcmToken;
    } catch (e) {
      debugPrint('[PushNotificationService] Get token error: $e');
      return null;
    }
  }

  /// Persistent Device Identifier for matching backend records
  Future<String> _getDeviceId() async {
    final prefs = await SharedPreferences.getInstance();
    String? id = prefs.getString('push_device_id');
    if (id == null || id.isEmpty) {
      final random = DateTime.now().millisecondsSinceEpoch.toString();
      final platform = Platform.isIOS ? 'ios' : 'android';
      id = 'svn-$platform-$random';
      await prefs.setString('push_device_id', id);
    }
    return id;
  }

  /// 2.1. Đăng ký / Cập nhật FCM Token thiết bị lên Backend
  /// Endpoint: POST /api/platform/v1/push/devices
  Future<bool> registerDeviceToken({String? token}) async {
    final targetToken = token ?? _fcmToken;
    if (targetToken == null || targetToken.trim().isEmpty) return false;
    // Phiên khách: đăng ký push đi qua kênh khách (ConnectPushRegistrar), không đăng ký push ERP.
    if (AuthProvider.instance?.isCustomerSession == true) {
      unawaited(ConnectPushRegistrar.instance.register(targetToken));
      return false;
    }

    final cookies = await AuthProvider.getStoredCookies();
    if (cookies == null || cookies.isEmpty) {
      debugPrint('[PushNotificationService] Skip registration: user not logged in yet');
      return false;
    }

    try {
      final deviceId = await _getDeviceId();
      final platform = Platform.isIOS ? 'ios' : 'android';
      final appBuild = await AppUpdateService.instance.controller.loadCurrent();

      debugPrint('[PushNotificationService] Registering device token to server (Platform: $platform, Device: $deviceId)...');
      final response = await _dio.post(
        '/platform/v1/push/devices',
        data: {
          'token': targetToken.trim(),
          'platform': platform,
          'deviceId': deviceId,
          // Máy chủ gửi cuộc gọi đến qua APNs VoIP cho máy có token này; cài từ Xcode (hồ sơ development) thì token thuộc APNs sandbox.
          if (CallVoipIos.token != null) 'voipToken': CallVoipIos.token,
          if (CallVoipIos.token != null) 'apnsSandbox': CallVoipIos.apnsSandbox,
          // Máy chủ chỉ đẩy "có bản mới" cho máy còn bản cũ hơn.
          if (appBuild != null && appBuild.isValid) 'appVersion': appBuild.version,
          if (appBuild?.build != null) 'appBuild': appBuild!.build,
        },
      );

      if (response.statusCode == 200 || response.statusCode == 204) {
        debugPrint('[PushNotificationService] FCM token registered to server successfully ✓');
        // Doanh nghiệp khác mà mình là khách bằng tài khoản ERP: đăng ký cùng token với từng doanh nghiệp (cầu nối Connect).
        unawaited(ConnectPartnerPush.instance.registerAll(targetToken.trim()));
        return true;
      }
    } catch (e) {
      debugPrint('[PushNotificationService] registerDeviceToken error: $e');
    }
    return false;
  }

  /// 2.2. Huỷ đăng ký FCM Token (khi đăng xuất hoặc tắt thông báo)
  /// Endpoint: DELETE /api/platform/v1/push/devices
  Future<bool> unregisterDeviceToken({String? token}) async {
    final targetToken = token ?? _fcmToken;
    try {
      final deviceId = await _getDeviceId();
      debugPrint('[PushNotificationService] Unregistering device token from server...');
      final response = await _dio.delete(
        '/platform/v1/push/devices',
        data: {
          if (targetToken != null && targetToken.isNotEmpty) 'token': targetToken.trim(),
          'deviceId': deviceId,
        },
      );

      if (response.statusCode == 200 || response.statusCode == 204) {
        debugPrint('[PushNotificationService] FCM token unregistered from server successfully ✓');
        return true;
      }
    } catch (e) {
      debugPrint('[PushNotificationService] unregisterDeviceToken error: $e');
    }
    return false;
  }

  /// 2.3. Kiểm tra trạng thái cấu hình FCM của tài khoản trên Server
  /// Endpoint: GET /api/platform/v1/push/status
  Future<Map<String, dynamic>?> checkStatus() async {
    try {
      final response = await _dio.get('/platform/v1/push/status');
      if (response.statusCode == 200 && response.data != null) {
        final data = response.data is Map ? Map<String, dynamic>.from(response.data) : null;
        debugPrint('[PushNotificationService] Server push status: $data');
        return data;
      }
    } catch (e) {
      debugPrint('[PushNotificationService] checkStatus error: $e');
    }
    return null;
  }

  static String _chatNotificationTag(String messageId) => 'ep-chat:$messageId';
  static String _workspaceChatNotificationTag(String messageId) => 'ep-ws-chat:$messageId';
  static String _procedureCommentNotificationTag(String commentId) => 'ep-proc-comment:$commentId';

  static int _notificationIdForTag(String tag) {
    var hash = 0;
    for (var i = 0; i < tag.length; i++) {
      hash = ((hash * 31) + tag.codeUnitAt(i)) & 0x7fffffff;
    }
    return hash == 0 ? 1 : hash;
  }

  /// Đóng thông báo đẩy cục bộ đã hiển thị trên máy theo thẻ (tag) gắn mã tin/bình luận (Mục 6).
  Future<void> cancelByTag(String tag) => cancelAnyByTag(_localNotifications, tag);

  /// Gỡ thông báo theo thẻ bằng [plugin] (dùng được cả ở tiến trình nền). Android: thông báo app tự hiện (mã = băm của thẻ) và thông báo do
  /// FCM hiện sẵn (mã 0, cùng thẻ). iOS: chỉ gỡ được thông báo do app tự hiện; thông báo FCM của iOS cần mã native (xem ghi chú ở docs).
  static Future<void> cancelAnyByTag(FlutterLocalNotificationsPlugin plugin, String tag) async {
    if (tag.isEmpty) return;
    final id = _notificationIdForTag(tag);
    try {
      if (!kIsWeb && Platform.isAndroid) {
        await plugin.cancel(id: id, tag: tag);
        await plugin.cancel(id: 0, tag: tag);
      } else {
        await plugin.cancel(id: id);
      }
    } catch (e) {
      debugPrint('[PushNotificationService] Failed to cancel notification $tag: $e');
    }
  }

  /// Người dùng mở / đóng một cuộc chat (đăng ký qua [ChatActiveConversation.onChanged]): mở thì gỡ thông báo đang chờ của cuộc đó. iOS hiện
  /// banner hệ thống cho mọi gói khi app ở trước: lúc đang trong một cuộc thì tắt banner hệ thống, gói của cuộc KHÁC tự hiện bằng thông báo
  /// cục bộ trong [_setupMessageListeners].
  Future<void> _onActiveChatChanged(String? conversationId) async {
    if (conversationId != null) {
      // Cùng màn chat cho chat nội bộ và chat với khách: gỡ cả thẻ tin khách (`ep-chat-x:connect:<id>`), không thì thông báo tin khách còn treo.
      for (final tag in chatActiveConversationTags(conversationId)) {
        await cancelByTag(tag);
      }
    }
    if (kIsWeb || !Platform.isIOS) return;
    try {
      final quiet = conversationId != null;
      await _fcm.setForegroundNotificationPresentationOptions(alert: !quiet, badge: true, sound: !quiet);
    } catch (e) {
      debugPrint('[PushNotificationService] Foreground presentation options error: $e');
    }
  }

  /// Helper tiện dụng đóng thông báo đẩy theo mã tin nhắn chat lõi / chat công việc / bình luận quy trình.
  Future<void> cancelMessageNotification({String? chatMessageId, String? workspaceMessageId, String? procedureCommentId}) async {
    if (chatMessageId != null && chatMessageId.isNotEmpty) {
      await cancelByTag(_chatNotificationTag(chatMessageId));
    }
    if (workspaceMessageId != null && workspaceMessageId.isNotEmpty) {
      await cancelByTag(_workspaceChatNotificationTag(workspaceMessageId));
    }
    if (procedureCommentId != null && procedureCommentId.isNotEmpty) {
      await cancelByTag(_procedureCommentNotificationTag(procedureCommentId));
    }
  }

  void _setupMessageListeners() {
    // 1. Foreground message: Show local notification or cancel recalled/deleted message notification
    ChatActiveConversation.onChanged = (id) => unawaited(_onActiveChatChanged(id));
    FirebaseMessaging.onMessage.listen((RemoteMessage message) async {
      debugPrint('[PushNotificationService] Foreground message received: ${message.messageId}');
      if (classifyCallPush(Map<String, dynamic>.from(message.data)) != CallPushKind.other) {
        // Cuộc gọi: do CallService xử lý (chống trùng với socket), không qua thông báo chung bên dưới.
        try {
          await callPushForegroundHandler?.call(Map<String, dynamic>.from(message.data), message.sentTime);
        } catch (e) {
          debugPrint('[PushNotificationService] Call push foreground error: $e');
        }
        return;
      }
      if (message.data['type']?.toString() == 'call.missed') {
        var suppress = false;
        try {
          suppress = callMissedForegroundHandler?.call(Map<String, dynamic>.from(message.data)) ?? false;
        } catch (e) {
          debugPrint('[PushNotificationService] Call missed foreground error: $e');
        }
        if (suppress) return;
      }
      // "Đã có SVN ERP x.y.z" khi app đang mở: hiện ngay thẻ cập nhật trong app (không thêm thông báo cục bộ).
      if (AppUpdatePush.isUpdatePush(Map<String, dynamic>.from(message.data))) {
        unawaited(AppUpdateService.instance.handlePush(Map<String, dynamic>.from(message.data), tapped: false));
        return;
      }
      // Đã đọc cuộc này ở máy khác: gỡ thông báo cùng thẻ trên máy này, không hiện gì.
      if (isChatReadCancel(Map<String, dynamic>.from(message.data))) {
        await cancelByTag(chatReadCancelTag(Map<String, dynamic>.from(message.data)));
        onNotificationListInvalidated?.call();
        return;
      }
      // Tin khách / chuông kênh khách: làm mới ngay số chưa đọc của khách (huy hiệu chat, tab, mục Khách hàng) khi app đang mở.
      // Tin của doanh nghiệp mình là khách bằng tài khoản ERP (`connect.message`/`connect.notice`): danh sách khách tải lại như vậy.
      if (isConnectStaffPush(Map<String, dynamic>.from(message.data)) ||
          (AuthProvider.instance?.isCustomerSession != true && isConnectMessagePush(Map<String, dynamic>.from(message.data)))) {
        ConnectInboxAccess.requestRefresh();
      }
      // Đang MỞ đúng cuộc chat này: tin hiện ngay trước mắt, không báo (cuộc khác vẫn báo).
      if (shouldSuppressChatNotice(Map<String, dynamic>.from(message.data), ChatActiveConversation.current)) {
        onNotificationListInvalidated?.call();
        return;
      }
      final dataType = (message.data['type'] ?? message.data['eventType'] ?? '').toString();
      final action = (message.data['action'] ?? '').toString().toLowerCase();
      final chatMessageId =
          message.data['messageId']?.toString() ?? message.data['message_id']?.toString() ?? '';
      final commentId =
          message.data['commentId']?.toString() ?? message.data['comment_id']?.toString() ?? '';
      final explicitTag = message.data['tag']?.toString() ?? '';

      // Mục 6: Khi tin nhắn/bình luận bị thu hồi hoặc xoá, đóng thông báo đẩy theo thẻ (tag) & làm mới chuông.
      final isWithdrawal = dataType == 'chat.recalled' ||
          dataType == 'workspace.chat.deleted' ||
          dataType == 'procedure.comment.deleted' ||
          dataType == 'notification.withdrawn' ||
          action == 'cancel' ||
          message.data['recalled']?.toString() == 'true';
      if (isWithdrawal) {
        if (explicitTag.isNotEmpty) {
          await cancelByTag(explicitTag);
        }
        final targetId = message.data['targetId']?.toString() ?? message.data['sourceId']?.toString() ?? '';
        if (dataType == 'workspace.chat.deleted') {
          await cancelMessageNotification(workspaceMessageId: chatMessageId.isNotEmpty ? chatMessageId : targetId);
        } else if (dataType == 'procedure.comment.deleted') {
          await cancelMessageNotification(procedureCommentId: commentId.isNotEmpty ? commentId : targetId);
        } else {
          await cancelMessageNotification(chatMessageId: chatMessageId.isNotEmpty ? chatMessageId : targetId);
        }
        onNotificationListInvalidated?.call();
        return;
      }

      // Làm mới danh sách chuông khi có thông báo mới đến
      onNotificationListInvalidated?.call();

      // iOS đã tự hiện banner nhờ `setForegroundNotificationPresentationOptions(alert: true)`; hiện thêm thông báo
      // cục bộ sẽ thành hai banner. Bấm banner của hệ thống đi qua `onMessageOpenedApp` như khi app ở nền.
      // Riêng lúc đang trong một cuộc chat, banner hệ thống của iOS đã tắt (xem `_onActiveChatChanged`): gói của cuộc khác tự hiện ở dưới.
      if (!kIsWeb && Platform.isIOS && message.notification != null && ChatActiveConversation.current == null) return;
      final notification = message.notification;
      final android = message.notification?.android;

      final title = notification?.title ?? message.data['title']?.toString() ?? 'SVN ERP';
      // Tin nhãn dán: máy chủ gửi chữ dự phòng `[Nhãn dán]`; hiện gọn "Nhãn dán", không bao giờ lộ mã.
      final body = chatStickerSafeText(notification?.body ?? message.data['body']?.toString() ?? '');

      final payloadData = Map<String, dynamic>.from(message.data);
      if (notification != null) {
        payloadData.putIfAbsent('title', () => notification.title);
        payloadData.putIfAbsent('body', () => notification.body);
      }

      final module = (message.data['module'] ?? '').toString().toLowerCase();
      String? notifTag;
      // Tin chat: thẻ THEO CUỘC (`data.tag` của máy chủ, hoặc tự dựng khi máy chủ cũ không gửi) để một người nhắn nhiều tin vẫn một dòng.
      final chatTag = chatPushTag(Map<String, dynamic>.from(message.data));
      if (chatTag != null) {
        notifTag = chatTag;
      } else if (explicitTag.isNotEmpty) {
        notifTag = explicitTag;
      } else if ((module == 'chat' || dataType.startsWith('chat.')) && chatMessageId.isNotEmpty) {
        notifTag = _chatNotificationTag(chatMessageId);
      } else if (module == 'workspace' && chatMessageId.isNotEmpty) {
        notifTag = _workspaceChatNotificationTag(chatMessageId);
      } else if (module == 'procedure' && commentId.isNotEmpty) {
        notifTag = _procedureCommentNotificationTag(commentId);
      }
      final notifId = notifTag != null ? _notificationIdForTag(notifTag) : message.hashCode;

      await _localNotifications.show(
        id: notifId,
        title: title,
        body: body,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            _androidChannel.id,
            _androidChannel.name,
            channelDescription: _androidChannel.description,
            tag: notifTag,
            icon: android?.smallIcon ?? '@drawable/ic_stat_notification',
            color: WebPalette.primary600Xeab308,
            importance: Importance.max,
            priority: Priority.max,
            visibility: NotificationVisibility.public,
            playSound: true,
            enableVibration: true,
          ),
          iOS: DarwinNotificationDetails(
            presentAlert: true,
            presentBadge: true,
            presentSound: true,
            threadIdentifier: notifTag,
            interruptionLevel: InterruptionLevel.timeSensitive,
          ),
        ),
        payload: jsonEncode(payloadData),
      );
    });

    // 2. App opened from background by tapping notification
    FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
      debugPrint('[PushNotificationService] App opened from background notification: ${message.data}');
      final combinedData = Map<String, dynamic>.from(message.data);
      if (message.notification != null) {
        combinedData.putIfAbsent('title', () => message.notification!.title);
        combinedData.putIfAbsent('body', () => message.notification!.body);
      }
      _handleNotificationPayload(combinedData);
    });

    // 3. App opened from terminated state by tapping notification
    _fcm.getInitialMessage().then((RemoteMessage? message) {
      if (message != null) {
        debugPrint('[PushNotificationService] App launched from terminated state: ${message.data}');
        final combinedData = Map<String, dynamic>.from(message.data);
        if (message.notification != null) {
          combinedData.putIfAbsent('title', () => message.notification!.title);
          combinedData.putIfAbsent('body', () => message.notification!.body);
        }
        _handleNotificationPayload(combinedData);
      }
    });
  }

  void _handleNotificationPayload(Map<String, dynamic> data) {
    if (onNotificationTapped != null) {
      onNotificationTapped!(data);
    }
  }
}
