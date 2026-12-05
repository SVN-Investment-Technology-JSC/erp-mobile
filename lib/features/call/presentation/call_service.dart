import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/realtime/realtime_service.dart';
import '../../../core/utils/app_toast.dart';
import '../../chat/data/models/chat_models.dart';
import '../../chat/presentation/providers/chat_provider.dart';
import '../../chat/presentation/thread/chat_thread_parts.dart' show chatSenderName;
import '../../notifications/data/services/push_notification_service.dart';
import '../data/call_api_client.dart';
import '../data/livekit_call_room.dart';
import '../domain/call_controller.dart';
import '../domain/call_models.dart';
import 'call_notifications.dart';
import 'call_ringer.dart';
import 'screens/call_screen.dart';

/// Điều phối cuộc gọi của cả app (một người chỉ ở một cuộc gọi): giữ [CallController] của người đang đăng nhập, nghe
/// `call.incoming` / `call.state` trên socket realtime dùng chung, đổ chuông (trong app: hộp Nhận/Từ chối + nhạc chuông + rung;
/// ở nền: thông báo cục bộ có nút Nhận/Từ chối), mở màn cuộc gọi, thu nhỏ thành thanh nổi, giữ socket khi đang gọi.
///
/// Cuộc gọi đến khi app ĐÃ TẮT HẲN chưa có: máy chủ chưa gửi push FCM cho `call.incoming` (xem báo cáo).
class CallService with WidgetsBindingObserver {
  CallService._();

  static final CallService instance = CallService._();

  static const String _prefsKey = 'ep_call_prefs_v1';

  /// Bộ điều khiển của người đang đăng nhập (`null` khi chưa đăng nhập).
  final ValueNotifier<CallController?> controller = ValueNotifier<CallController?>(null);

  /// Cuộc gọi đang thu nhỏ thành thanh nổi (màn cuộc gọi đã đóng nhưng vẫn đang gọi).
  final ValueNotifier<bool> minimized = ValueNotifier<bool>(false);

  GlobalKey<NavigatorState>? _navigatorKey;
  ChatProvider? _chat;
  String? _sessionKey;
  final List<VoidCallback> _subscriptions = [];
  VoidCallback? _releaseSocket;
  final CallRinger _ringer = CallRinger();
  final CallNotifications _notifications = CallNotifications();
  String? _ringingCallId;
  String? _ongoingCallId;
  bool _ongoingWithMic = false;
  bool _routeOpen = false;
  bool _observing = false;
  AppLifecycleState _lifecycle = AppLifecycleState.resumed;
  CallPhase _lastPhase = CallPhase.idle;
  String? _lastError;
  String? _lastNotice;
  Timer? _endedTimer;
  DateTime? _configLoadedAt;

  /// Tiêu đề hội thoại theo id (người gọi bấm từ đầu hội thoại) để hiện ở màn cuộc gọi.
  final Map<String, String> _titles = {};

  bool get isRouteOpen => _routeOpen;

  /// Gắn với phiên đăng nhập hiện tại. Gọi lại mỗi khi trạng thái đăng nhập đổi; cùng phiên thì không làm gì.
  void attach({
    required bool loggedIn,
    required String? userId,
    required String? tenant,
    required GlobalKey<NavigatorState> navigatorKey,
    required ChatProvider chat,
  }) {
    _navigatorKey = navigatorKey;
    _chat = chat;
    final key = loggedIn && userId != null && userId.isNotEmpty ? '$userId|${tenant ?? ''}' : null;
    if (key == _sessionKey) return;
    _sessionKey = key;
    _stop();
    if (key != null) _start(userId!);
  }

  void _start(String userId) {
    if (!_observing) {
      _observing = true;
      WidgetsBinding.instance.addObserver(this);
      _lifecycle = WidgetsBinding.instance.lifecycleState ?? AppLifecycleState.resumed;
    }
    PushNotificationService.localResponseHandler = _onNotificationResponse;
    final c = CallController(
      me: userId,
      api: CallApiClient(),
      createRoom: LiveKitCallRoom.new,
      nameOf: _nameOf,
      savePrefs: _savePrefs,
    );
    c.addListener(_onControllerChanged);
    controller.value = c;
    _lastPhase = CallPhase.idle;
    unawaited(_loadPrefs(c));
    final realtime = RealtimeService.instance;
    _subscriptions
      ..add(realtime.listen(kCallIncomingEvent, (data) {
        final incoming = CallIncoming.tryParse(data);
        if (incoming != null) {
          // Điện thoại không phải "web": luôn đổ chuông, kể cả khi máy chủ báo `ringOn: desktop`.
          _chat?.loadPeople();
          controller.value?.onIncoming(incoming);
        }
      }, onReconnected: () => unawaited(refreshConfig(force: true))))
      ..add(realtime.listen(kCallStateEvent, (data) {
        final state = CallState.tryParse(data);
        if (state != null) controller.value?.onState(state);
      }));
    unawaited(refreshConfig(force: true));
  }

  void _stop() {
    for (final off in _subscriptions) {
      off();
    }
    _subscriptions.clear();
    final c = controller.value;
    controller.value = null;
    if (c != null) {
      if (c.call != null && (c.phase == CallPhase.inCall || c.phase == CallPhase.joining)) unawaited(c.hangup());
      c.removeListener(_onControllerChanged);
      c.dispose();
    }
    _endedTimer?.cancel();
    minimized.value = false;
    _releaseSocket?.call();
    _releaseSocket = null;
    _ringingCallId = null;
    unawaited(_ringer.stop());
    unawaited(_notifications.cancelIncoming());
    _cancelOngoing();
    if (_routeOpen) _navigatorKey?.currentState?.popUntil((route) => route.settings.name != CallScreen.routeName);
    _routeOpen = false;
  }

  /// Hỏi máy chủ cấu hình gọi (bật/tắt, số người tối đa). Lỗi thì ẩn nút gọi (giống web).
  Future<void> refreshConfig({bool force = false}) async {
    final c = controller.value;
    if (c == null) return;
    final last = _configLoadedAt;
    if (!force && last != null && DateTime.now().difference(last) < const Duration(minutes: 5)) return;
    _configLoadedAt = DateTime.now();
    final config = await CallApiClient().config();
    if (controller.value == c) c.setConfig(config);
  }

  String _nameOf(String userId) {
    final chat = _chat;
    if (chat == null) return 'Người dùng';
    return chatSenderName(userId, chat.people);
  }

  Future<void> _loadPrefs(CallController c) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getStringList(_prefsKey);
      if (raw == null || raw.length < 3 || controller.value != c || c.phase != CallPhase.idle) return;
      c.setPrefs(c.prefs.copyWith(micOn: raw[0] == '1', cameraOn: raw[1] == '1', frontCamera: raw[2] == '1'));
    } catch (_) {}
  }

  void _savePrefs(CallPrefs p) {
    unawaited(SharedPreferences.getInstance().then(
      (prefs) => prefs.setStringList(_prefsKey, [p.micOn ? '1' : '0', p.cameraOn ? '1' : '0', p.frontCamera ? '1' : '0']),
    ).catchError((_) => false));
  }

  /// Tiêu đề hiện ở màn cuộc gọi: tên hội thoại (gọi đi) hoặc tên người gọi / "Cuộc gọi nhóm".
  String titleFor(CallController c) {
    final preview = c.preview;
    if (preview != null && !preview.isAccept && preview.title.isNotEmpty) return preview.title;
    final call = c.call ?? preview?.call;
    if (call == null) return 'Cuộc gọi';
    final saved = _titles[call.conversationId];
    if (saved != null && saved.isNotEmpty) return saved;
    final others = call.participants.where((p) => p.userId.toLowerCase() != c.me.toLowerCase()).toList();
    if (others.length == 1) return c.nameOf(others.first.userId);
    if (call.initiatorId.toLowerCase() != c.me.toLowerCase()) {
      return '${c.nameOf(call.initiatorId)} và ${others.length - 1} người khác';
    }
    return 'Cuộc gọi nhóm';
  }

  /* ------------------------------------------------------------ hành động từ giao diện */

  /// Bấm nút gọi ở đầu hội thoại.
  void startCall(ChatConversation conversation, CallMedia media, String title) {
    final c = controller.value;
    if (c == null) return;
    _titles[conversation.id] = title;
    c.beginStart(conversation.id, media, title);
  }

  /// Mở lại màn cuộc gọi (bấm thanh nổi hoặc thông báo "đang trong cuộc gọi").
  void openCallScreen() {
    final c = controller.value;
    if (c == null || c.phase == CallPhase.idle) return;
    minimized.value = false;
    _pushRoute();
  }

  /// Thu nhỏ: đóng màn cuộc gọi, cuộc gọi vẫn tiếp tục, hiện thanh nổi.
  void minimize() {
    final c = controller.value;
    if (c == null || (c.phase != CallPhase.inCall && c.phase != CallPhase.joining)) return;
    minimized.value = true;
    if (_routeOpen) _navigatorKey?.currentState?.popUntil((route) => route.settings.name != CallScreen.routeName);
  }

  /// Màn cuộc gọi báo đã đóng (pop).
  void onRouteClosed() {
    _routeOpen = false;
    final c = controller.value;
    if (c == null) return;
    if (c.phase == CallPhase.inCall || c.phase == CallPhase.joining) {
      minimized.value = true;
    } else if (c.phase == CallPhase.ended) {
      c.dismissEnded();
    }
  }

  void _pushRoute() {
    if (_routeOpen) return;
    final nav = _navigatorKey?.currentState;
    if (nav == null) return;
    _routeOpen = true;
    unawaited(nav.push(MaterialPageRoute<void>(
      settings: const RouteSettings(name: CallScreen.routeName),
      builder: (_) => const CallScreen(),
    )).whenComplete(onRouteClosed));
  }

  /* ------------------------------------------------------------ phản ứng theo trạng thái */

  void _onControllerChanged() {
    final c = controller.value;
    if (c == null) return;
    _syncRinging(c);
    final phase = c.phase;
    if (phase != _lastPhase) {
      final previous = _lastPhase;
      _lastPhase = phase;
      _onPhaseChanged(c, previous, phase);
    }
    _syncOngoing(c);
    _surfaceMessages(c);
  }

  void _onPhaseChanged(CallController c, CallPhase previous, CallPhase phase) {
    if (phase == CallPhase.preview || phase == CallPhase.joining) {
      if (!minimized.value) _pushRoute();
    }
    if (phase == CallPhase.joining || phase == CallPhase.inCall) {
      _releaseSocket ??= RealtimeService.instance.holdInBackground();
    } else {
      _releaseSocket?.call();
      _releaseSocket = null;
    }
    if (phase == CallPhase.ended) {
      _cancelOngoing();
      _endedTimer?.cancel();
      if (!_routeOpen) {
        // Đang thu nhỏ: báo kết thúc bằng toast rồi dọn.
        minimized.value = false;
        final text = c.ended?.text;
        if (text != null) _toast(text);
        c.dismissEnded();
      } else {
        _endedTimer = Timer(const Duration(seconds: 4), () {
          if (controller.value == c && c.phase == CallPhase.ended) {
            _navigatorKey?.currentState?.popUntil((route) => route.settings.name != CallScreen.routeName);
          }
        });
      }
    }
    if (phase == CallPhase.idle) {
      minimized.value = false;
      _cancelOngoing();
      if (_routeOpen) {
        _navigatorKey?.currentState?.popUntil((route) => route.settings.name != CallScreen.routeName);
        // Màn đã đóng: lỗi báo ngay sau đó (vd. mời thất bại) phải hiện bằng toast.
        _routeOpen = false;
      }
    }
  }

  void _syncOngoing(CallController c) {
    final call = c.call;
    if (c.phase != CallPhase.inCall || call == null) return;
    // Dịch vụ nền loại micro chỉ khi micro đã bật (đã có quyền) và app đang ở trước (luật Android 14).
    final withMic = c.micOn && _lifecycle == AppLifecycleState.resumed;
    if (_ongoingCallId == call.callId && (_ongoingWithMic || !withMic)) return;
    _ongoingCallId = call.callId;
    _ongoingWithMic = withMic;
    unawaited(_notifications.showOngoing(callId: call.callId, title: titleFor(c), withMicService: withMic));
  }

  void _cancelOngoing() {
    _ongoingCallId = null;
    _ongoingWithMic = false;
    unawaited(_notifications.cancelOngoing());
  }

  void _syncRinging(CallController c) {
    final incoming = c.incoming;
    final id = incoming?.call.callId;
    if (id == _ringingCallId) return;
    _ringingCallId = id;
    if (incoming == null) {
      unawaited(_ringer.stop());
      unawaited(_notifications.cancelIncoming());
      return;
    }
    _ring(c, incoming);
  }

  void _ring(CallController c, CallIncomingView incoming) {
    final left = incoming.ringTimeout - DateTime.now().difference(incoming.receivedAt);
    if (_lifecycle == AppLifecycleState.resumed) {
      unawaited(_notifications.cancelIncoming());
      unawaited(_ringer.start());
    } else {
      unawaited(_ringer.stop());
      unawaited(_notifications.showIncoming(
        callId: incoming.call.callId,
        caller: c.nameOf(incoming.call.initiatorId),
        video: incoming.call.media == CallMedia.video,
        ringFor: left.isNegative ? Duration.zero : left,
      ));
    }
  }

  void _surfaceMessages(CallController c) {
    final error = c.error;
    if (error != null && error != _lastError) {
      // Màn cuộc gọi đang mở thì nó tự hiện lỗi; còn lại hiện toast.
      if (!_routeOpen) {
        _toast(error, isError: true);
        c.dismissError();
      }
    }
    _lastError = c.error;
    final notice = c.notice;
    if (notice != null && notice != _lastNotice && !_routeOpen) _toast(notice);
    _lastNotice = notice;
  }

  void _toast(String message, {bool isError = false}) {
    final context = _navigatorKey?.currentState?.overlay?.context;
    if (context == null) return;
    AppToast.show(context, message, isError: isError, duration: const Duration(seconds: 4));
  }

  bool _onNotificationResponse(NotificationResponse response) {
    final parsed = CallNotifications.parsePayload(response.payload);
    if (parsed == null) return false;
    final c = controller.value;
    if (c == null) return true;
    if (parsed.kind == 'incoming') {
      final ringing = c.incoming?.call.callId == parsed.callId;
      if (ringing && response.actionId == CallNotifications.actionAccept) {
        unawaited(c.beginAccept());
      } else if (ringing && response.actionId == CallNotifications.actionDecline) {
        unawaited(c.decline());
      }
      // Bấm vào thân thông báo: app mở lên, hộp Nhận/Từ chối đang hiện sẵn.
    } else if (parsed.kind == 'ongoing') {
      openCallScreen();
    }
    return true;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _lifecycle = state;
    final c = controller.value;
    if (c == null) return;
    final incoming = c.incoming;
    if (incoming != null && (state == AppLifecycleState.resumed || state == AppLifecycleState.paused)) {
      _ring(c, incoming);
    }
    if (state == AppLifecycleState.resumed) _syncOngoing(c);
  }
}
