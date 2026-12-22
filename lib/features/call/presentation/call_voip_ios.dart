import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Một thao tác người dùng bấm trên màn hình cuộc gọi của hệ thống (CallKit) khi app ở nền / đã tắt hẳn.
class CallVoipAction {
  const CallVoipAction({
    required this.callId,
    required this.action,
    this.caller = '',
    this.expiresAtMs = 0,
    this.conversationId = '',
    this.video = false,
    this.atMs = 0,
  });

  /// Giờ người dùng bấm trên màn CallKit (native ghi, ms epoch); 0 = không rõ. Dùng cho đo đạc (bấm Nghe → có tiếng).
  final int atMs;

  final String callId;

  /// `accept` (Nghe), `decline` (Từ chối khi chưa nghe), `end` (Kết thúc sau khi đã nghe), `mute` / `unmute` (nút tắt tiếng
  /// của CallKit), `callback` (bấm một cuộc của app trong Nhật ký cuộc gọi của iPhone → gọi lại hội thoại [conversationId]).
  final String action;
  final String caller;
  final int expiresAtMs;

  /// Hội thoại để gọi lại (chỉ với `callback`).
  final String conversationId;

  /// Gọi lại bằng video (chỉ với `callback`).
  final bool video;

  static const Set<String> _callActions = {'accept', 'decline', 'end', 'mute', 'unmute'};

  static CallVoipAction? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final callId = raw['callId']?.toString() ?? '';
    final action = raw['action']?.toString() ?? '';
    final conversationId = raw['conversationId']?.toString() ?? '';
    if (action == 'callback') {
      if (conversationId.isEmpty) return null;
    } else if (callId.isEmpty || !_callActions.contains(action)) {
      return null;
    }
    final expires = raw['expiresAtMs'];
    final at = raw['atMs'];
    return CallVoipAction(
      callId: callId,
      action: action,
      caller: raw['caller']?.toString() ?? '',
      expiresAtMs: expires is num ? expires.toInt() : int.tryParse('$expires') ?? 0,
      conversationId: conversationId,
      video: raw['video'] == true || raw['video']?.toString() == 'true',
      atMs: at is num ? at.toInt() : int.tryParse('${at ?? ''}') ?? 0,
    );
  }

  /// Giờ bấm (máy) nếu native có ghi và hợp lý (không ở tương lai, không quá 10 phút trước [now]).
  DateTime? tappedAt(DateTime now) {
    if (atMs <= 0) return null;
    final at = DateTime.fromMillisecondsSinceEpoch(atMs);
    if (at.isAfter(now.add(const Duration(seconds: 5))) || now.difference(at) > const Duration(minutes: 10)) return null;
    return at;
  }
}

/// Cầu nối tới phần PushKit + CallKit của iOS (`EpVoipCall` trong `ios/Runner/AppDelegate.swift`, kênh `ep_call/voip`).
///
/// iPhone tắt hẳn app (vuốt khỏi đa nhiệm) chỉ đổ chuông được bằng push VoIP: app đăng ký `voipToken` lên máy chủ cùng token
/// FCM; máy chủ gửi `call.incoming` qua APNs VoIP và iOS hiện màn hình cuộc gọi của hệ thống. Nghe / Từ chối / Kết thúc bấm ở
/// đó được native xếp hàng rồi giao cho [CallService] qua [takePending]. Mọi lỗi kênh đều nuốt: máy không phải iOS hay bản
/// app chưa có phần native thì coi như không có VoIP (máy chủ tự rơi về thông báo FCM thường).
class CallVoipIos {
  CallVoipIos._();

  static const MethodChannel _channel = MethodChannel('ep_call/voip');

  static bool get supported => !kIsWeb && Platform.isIOS;

  static String? _token;
  static bool _initialized = false;

  /// Token PushKit (hex) mới nhất; `null` khi chưa có / không hỗ trợ.
  static String? get token => _token;

  static String? _apnsEnvironment;

  /// Token VoIP thuộc máy chủ APNs sandbox (báo cho máy chủ khi đăng ký thiết bị). Lấy theo hồ sơ ký của bản đang cài (native), không
  /// theo Debug/Release: cài thẳng từ Xcode bằng hồ sơ development thì token là sandbox kể cả bản Release.
  static bool get apnsSandbox => apnsSandboxFor(_apnsEnvironment, debugBuild: kDebugMode);

  /// Đã có token VoIP: máy chủ đổ chuông bằng CallKit, app ở nền không cần tự hiện thông báo cuộc gọi nữa.
  static bool get ringsViaCallKit => supported && (_token?.isNotEmpty ?? false);

  /// Gọi khi token VoIP đổi (để đăng ký lại thiết bị với máy chủ).
  static void Function()? onTokenChanged;

  /// Gọi khi có thao tác mới trên màn hình CallKit (người nghe gọi [takePending] để lấy).
  static void Function()? onPending;

  /// Gói VoIP vừa đến khi Dart đang chạy: [callKit] = `false` → app ĐANG MỞ (native không hiện CallKit, màn trong app lo) — nhặt
  /// cuộc đang đổ chuông NGAY phòng khi socket đang đứt (không để cuộc gọi đến "mất tích"); `true` → app ở nền, CallKit đang đổ
  /// chuông — nhặt cuộc để khởi động trước trong lúc đổ chuông và hỏi máy chủ (gói đến muộn của cuộc đã kết thúc thì tắt chuông).
  static void Function(String callId, bool callKit)? onIncomingPush;

  static Future<void> init() async {
    if (!supported || _initialized) return;
    _initialized = true;
    _channel.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'onToken':
          final args = call.arguments;
          final value = args is Map ? args['token']?.toString() ?? '' : '';
          _token = value.isEmpty ? null : value;
          onTokenChanged?.call();
        case 'onPending':
          onPending?.call();
        case 'onIncomingPush':
          final args = call.arguments;
          final callId = args is Map ? args['callId']?.toString() ?? '' : '';
          final callKit = args is Map && (args['callKit'] == true || args['callKit']?.toString() == 'true');
          if (callId.isNotEmpty) onIncomingPush?.call(callId, callKit);
      }
      return null;
    });
    try {
      final value = await _channel.invokeMethod<String>('getToken');
      _token = (value == null || value.isEmpty) ? null : value;
    } catch (e) {
      debugPrint('[CallVoip] getToken failed: $e');
    }
    try {
      _apnsEnvironment = await _channel.invokeMethod<String>('apnsEnvironment');
    } catch (e) {
      debugPrint('[CallVoip] apnsEnvironment failed: $e');
    }
  }

  /// Màn CallKit của [callId] còn và đã được bấm Nghe (chưa kết thúc). Bản native cũ / lỗi kênh → `false` (vào phòng với phiên
  /// âm thanh app tự quản, an toàn hơn chờ một phiên CallKit không còn).
  static Future<bool> isAnswered(String callId) async {
    if (!supported || callId.isEmpty) return false;
    try {
      return await _channel.invokeMethod<bool>('isAnswered', {'callId': callId}) ?? false;
    } catch (e) {
      debugPrint('[CallVoip] isAnswered failed: $e');
      return false;
    }
  }

  /// Các cuộc CallKit đang ĐỔ CHUÔNG (chưa bấm Nghe) trên máy này — để Dart hỏi máy chủ và tắt chuông "ma" của cuộc đã kết thúc
  /// (gói huỷ chuông bị lỡ khi app đang tắt). Bản native cũ / lỗi → rỗng.
  static Future<List<String>> ringingCalls() async {
    if (!supported) return const [];
    try {
      final raw = await _channel.invokeMethod<List<Object?>>('ringingCalls');
      return [for (final item in raw ?? const <Object?>[]) if (item is String && item.isNotEmpty) item];
    } catch (e) {
      debugPrint('[CallVoip] ringingCalls failed: $e');
      return const [];
    }
  }

  /// Cuộc máy này đang ở trong (`null` = rảnh): gói VoIP của cuộc KHÁC đến lúc này được báo cho CallKit rồi kết thúc ngay (máy bận),
  /// không đổ chuông chồng lên cuộc đang gọi. Native giữ trong bộ nhớ (app khởi động lại thì rảnh).
  static Future<void> setActiveCall(String? callId) async {
    if (!supported) return;
    try {
      await _channel.invokeMethod<void>('setActiveCall', {'callId': callId ?? ''});
    } catch (e) {
      debugPrint('[CallVoip] setActiveCall failed: $e');
    }
  }

  /// Lấy và xoá các thao tác đang chờ (cũ nhất trước).
  static Future<List<CallVoipAction>> takePending() async {
    if (!supported) return const [];
    try {
      final raw = await _channel.invokeMethod<List<Object?>>('takePending');
      return [for (final item in raw ?? const <Object?>[]) ?CallVoipAction.tryParse(item)];
    } catch (e) {
      debugPrint('[CallVoip] takePending failed: $e');
      return const [];
    }
  }

  /// Màn cuộc gọi đến trong app đang đổ chuông cho [callId]: tắt màn CallKit của cuộc đó, nhưng chỉ khi app thật sự đang mở
  /// (engine chạy ngầm lúc app ở nền thì để CallKit đổ chuông).
  static Future<void> ringingInApp(String callId) async {
    if (!supported || callId.isEmpty) return;
    try {
      await _channel.invokeMethod<void>('ringingInApp', {'callId': callId});
    } catch (e) {
      debugPrint('[CallVoip] ringingInApp failed: $e');
    }
  }

  /// App đang ở phía trước (theo iOS, không theo Flutter: engine có thể chạy khi chưa có màn hình). Ngoài iOS / lỗi: `true`.
  static Future<bool> appActive() async {
    if (!supported) return true;
    try {
      return await _channel.invokeMethod<bool>('appActive') ?? true;
    } catch (_) {
      return true;
    }
  }

  /// Cuộc [callId] đã kết thúc / bị huỷ / được nhận hay từ chối ở nơi khác: tắt màn hình CallKit của cuộc đó (nếu có) và nhớ
  /// lại để gói VoIP đến muộn không đổ chuông nữa.
  /// [reason]: `missed` (người gọi huỷ / hết giờ → Nhật ký cuộc gọi của iPhone ghi "nhỡ"), `ended` (cuộc đã kết thúc thật),
  /// `null` (máy này rời cuộc) — tắt cả cuộc đã bấm Nghe. `answered_elsewhere` (cuộc đã được nhận / đang diễn ra trên thiết bị
  /// khác của mình) — tắt cả cuộc máy này đã bấm Nghe, lý do "trả lời ở nơi khác". `cancel` (gói push "tắt chuông") và `elsewhere`
  /// (đã nhận / từ chối ở máy khác hoặc màn trong app đổ chuông) CHỈ tắt chuông: cuộc máy này đã bấm Nghe trên CallKit được giữ
  /// nguyên.
  static Future<void> endCall(String callId, {String? reason}) async {
    if (!supported || callId.isEmpty) return;
    try {
      await _channel.invokeMethod<void>('endCall', {'callId': callId, 'reason': ?reason});
    } catch (e) {
      debugPrint('[CallVoip] endCall failed: $e');
    }
  }
}

/// `aps-environment` của hồ sơ ký → token VoIP là sandbox? Không đọc được (bản native cũ) thì đoán theo Debug như trước.
@visibleForTesting
bool apnsSandboxFor(String? environment, {required bool debugBuild}) {
  final value = environment?.trim().toLowerCase();
  if (value == 'development') return true;
  if (value == 'production') return false;
  return debugBuild;
}
