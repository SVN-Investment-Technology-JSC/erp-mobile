import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/utils/app_toast.dart';
import '../../auth/presentation/providers/auth_provider.dart';
import '../../chat/data/models/chat_models.dart';
import '../../chat/presentation/providers/chat_provider.dart';
import '../../chat/presentation/thread/chat_thread_parts.dart' show chatSenderName;
import '../../notifications/data/services/push_notification_service.dart';
import '../data/call_api_client.dart';
import '../data/call_push_store.dart';
import '../data/call_warmup.dart';
import '../data/staff_call_binding.dart';
import '../data/meeting_api_client.dart';
import '../domain/meeting_api.dart';
import '../data/livekit_call_room.dart';
import '../domain/call_accept_logic.dart';
import '../domain/call_api.dart';
import '../domain/call_audio_logic.dart';
import '../domain/call_binding.dart';
import '../domain/call_connect_logic.dart';
import '../domain/call_controller.dart';
import '../domain/call_telemetry.dart';
import '../domain/call_keep_awake.dart';
import '../domain/call_incoming_logic.dart';
import '../domain/call_ringing_logic.dart';
import '../domain/call_session_key.dart';
import '../domain/call_state_merge.dart';
import '../domain/call_launch_inbox.dart';
import '../domain/call_models.dart';
import '../domain/call_push_coordinator.dart';
import '../domain/call_push_logic.dart';
import '../domain/call_source.dart';
import 'call_native.dart';
import 'widgets/call_push_guide.dart';
import 'call_notifications.dart';
import 'call_headset_watcher.dart';
import 'call_ringer.dart';
import 'call_voip_ios.dart';
import 'screens/call_screen.dart';

/// Điều phối cuộc gọi của cả app (một người chỉ ở một cuộc gọi): giữ [CallController] của người đang đăng nhập, nghe
/// `call.incoming` / `call.state` trên socket realtime dùng chung, đổ chuông (trong app: hộp Nhận/Từ chối + nhạc chuông + rung;
/// ở nền: thông báo cục bộ có nút Nhận/Từ chối), mở màn cuộc gọi, thu nhỏ thành thanh nổi, giữ socket khi đang gọi.
///
/// Cuộc gọi đến khi app ĐÃ TẮT HẲN / ở nền: máy chủ gửi push FCM data-only `call.incoming`; isolate FCM nền hiện thông báo
/// toàn màn hình có nút Nhận/Từ chối (xem `call_push_background.dart`). Ở đây lo phần isolate chính: nhận ý định mở từ thông
/// báo ([CallLaunchInbox]), nhận cuộc gọi chưa có `call.incoming` trên socket ([CallController.beginAcceptRemote]), gói push
/// khi app đang mở, và chống đổ chuông hai lần giữa socket với push ([CallPushCoordinator]).
class CallService with WidgetsBindingObserver {
  CallService._();

  static final CallService instance = CallService._();

  static const String _prefsKey = 'ep_call_prefs_v1';

  /// Tuỳ chọn "Đổ chuông khi có cuộc gọi đến" (Cài đặt › Cuộc gọi & họp online của khách ERP Connect): trả false thì cuộc gọi đến lúc
  /// app đang mở chỉ hiện màn gọi, không phát chuông/rung. Null = luôn đổ chuông.
  static bool Function()? ringInAppAllowed;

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
  final CallRingback _ringback = CallRingback();
  final CallNotifications _notifications = CallNotifications();
  late final CallPushCoordinator _coordinator =
      CallPushCoordinator(store: SharedPrefsCallPushStore.instance, presenter: CallNotificationPresenter(_notifications));
  String? _activeMarked;
  String? _lastLaunchCallId;
  DateTime? _lastLaunchAt;

  /// Tên người gọi lấy từ gói push (khi danh bạ chat chưa tải xong), theo userId.
  final Map<String, String> _pushNames = {};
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
  bool _pickupBusy = false;
  DateTime? _pickupAt;

  /// Cuộc nhỡ đã báo trong app (toast "Cuộc gọi ... nhỡ"): gói FCM `call.missed` của đúng cuộc này đến sau thì không hiện lại.
  final List<String> _missedShown = [];

  /// Tiêu đề hội thoại theo id (người gọi bấm từ đầu hội thoại) để hiện ở màn cuộc gọi.
  final Map<String, String> _titles = {};

  bool get isRouteOpen => _routeOpen;

  /// Navigator gốc của app (để hộp lưu bản ghi âm hiện được cả khi màn cuộc gọi đã đóng).
  GlobalKey<NavigatorState>? get navigatorKey => _navigatorKey;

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
    final key = staffCallSessionKey(loggedIn: loggedIn, userId: userId);
    if (key == _sessionKey) return;
    _sessionKey = key;
    _stop();
    if (key != null) _start(StaffCallBinding(userId!, key));
  }

  /// Gắn với phiên đăng nhập NGAY khi [auth] đổi, không chờ khung hình của giao diện. iOS đánh thức app đã tắt bằng push VoIP
  /// khi máy khoá: không có màn hình nên Flutter không vẽ khung hình, gắn từ widget ([CallOverlayHost]) sẽ không bao giờ chạy và
  /// cú bấm Nghe trên CallKit nằm chờ tới khi người dùng mở khoá vào app. Gọi từ `main.dart`; widget vẫn gắn như cũ (cùng phiên
  /// thì không làm gì).
  void bindAuth({
    required bool loggedIn,
    required String? userId,
    required String? tenant,
    required bool customer,
    required ChatProvider chat,
    required GlobalKey<NavigatorState> navigatorKey,
  }) {
    if (customer) {
      final binding = customerBindingFactory?.call();
      attachCustomer(binding, navigatorKey: navigatorKey);
      return;
    }
    attach(loggedIn: loggedIn, userId: userId, tenant: tenant, navigatorKey: navigatorKey, chat: chat);
  }

  /// Gắn với phiên KHÁCH (ERP Connect) của doanh nghiệp đang mở; [binding] null = không còn phiên khách. Cùng khoá thì không làm gì.
  /// Không gắn khi đang có phiên nhân viên.
  void attachCustomer(CallBinding? binding, {required GlobalKey<NavigatorState> navigatorKey}) {
    _navigatorKey = navigatorKey;
    _chat = null;
    final key = binding == null ? null : 'customer|${binding.key}';
    if (key == _sessionKey) {
      binding?.dispose();
      return;
    }
    // Đang gọi thì không đổi doanh nghiệp giữa chừng (đổi sau khi xong).
    final c = controller.value;
    if (key != null && _binding?.isCustomer == true && c != null && c.phase != CallPhase.idle && c.phase != CallPhase.ended) {
      binding?.dispose();
      return;
    }
    _sessionKey = key;
    _stop();
    if (binding != null) _start(binding);
  }

  /// Dựng phiên khách cho doanh nghiệp đang mở (gắn ở `main.dart`, tránh phân hệ call phụ thuộc phân hệ connect).
  static CallBinding? Function()? customerBindingFactory;

  /// Nguồn cuộc gọi THÊM của phiên nhân viên (cầu nối tài khoản ERP: mình là khách của doanh nghiệp khác), gắn ở `main.dart`.
  static CallExtraSources? Function()? extraSourcesFactory;

  CallBinding? _binding;
  CallExtraSources? _extra;

  /// Đổi khi nguồn thêm (doanh nghiệp mình là khách) hoặc cấu hình gọi của chúng đổi: nút gọi ở khung cầu nối vẽ lại.
  final ValueNotifier<int> sourcesRevision = ValueNotifier<int>(0);

  /// Cuộc đang hiển thị là cuộc phía KHÁCH (phiên khách, hoặc cuộc cầu nối của nhân viên): màn gọi / họp / cuộc gọi đến theo mẫu của khách.
  bool get isCustomer {
    final source = controller.value?.source;
    if (source != null && !source.isHome) return source.customer;
    return isCustomerSession;
  }

  /// Phiên đang gắn là phiên KHÁCH (không tính cuộc cầu nối của nhân viên).
  bool get isCustomerSession => _debugCustomer ?? (_binding?.isCustomer == true);

  /// Nguồn cuộc gọi theo id (null / không thấy = nguồn mặc định của phiên).
  CallSource? sourceById(String? id) {
    if (id == null || id.isEmpty || id == kCallHomeSourceId) return null;
    return _extra?.byId(id);
  }

  /// Nguồn cầu nối của doanh nghiệp [tenantCode] (null khi không phải doanh nghiệp mình là khách / chưa tải).
  CallSource? partnerSource(String tenantCode) => _extra?.byTenant(tenantCode);

  /// Như [partnerSource], chưa có thì tải lại danh sách doanh nghiệp một lần.
  Future<CallSource?> ensurePartnerSource(String tenantCode) async => _extra?.ensureTenant(tenantCode);

  /// Gọi được qua nguồn [sourceId] chưa (máy chủ của nguồn bật gọi).
  bool sourceEnabled(String? sourceId) {
    final c = controller.value;
    if (c == null) return false;
    final s = sourceById(sourceId);
    if (s == null) return c.source.isHome ? c.enabled : false;
    return s.config?.enabled ?? false;
  }

  /// Test: gắn sẵn nguồn thêm (không socket).
  @visibleForTesting
  void debugUseExtraSources(CallExtraSources? extra) {
    _extra = extra;
    sourcesRevision.value++;
  }

  /// Test: như bấm thông báo cuộc gọi ([CallLaunchInbox]).
  @visibleForTesting
  void debugLaunchIntent(CallLaunchIntent intent) => _onLaunchIntent(intent);

  /// Test: gói FCM cuộc gọi khi app đang mở.
  @visibleForTesting
  Future<void> debugForegroundPush(Map<String, dynamic> data, {DateTime? sentAt}) => _onForegroundPush(data, sentAt);

  /// Test: sự kiện của nguồn thêm (như `connect.partner.call` trên socket).
  @visibleForTesting
  void debugListenExtra() {
    final c = controller.value;
    final extra = _extra;
    if (c != null && extra != null) _listenExtra(c, extra);
  }

  bool? _debugCustomer;

  /// Test / ảnh chụp: gắn sẵn một bộ điều khiển (không socket, không push) cho phía khách hoặc nhân viên. `null` để gỡ.
  @visibleForTesting
  void debugUseController(CallController? c, {bool customer = false}) {
    controller.value = c;
    _debugCustomer = c == null ? null : customer;
  }

  CallApi get _api => _binding?.api ?? controller.value?.homeSource.api ?? CallApiClient();

  /// Ý định mở từ thông báo / CallKit của doanh nghiệp khác: giữ lại, làm sau khi phiên khách của doanh nghiệp đó sẵn sàng.
  CallLaunchIntent? _afterRebind;

  /// Giữ màn hình sáng suốt cuộc gọi/họp (đếm tham chiếu, an toàn khi đổi pha nhanh).
  final ScreenAwakeHolder _awake = ScreenAwakeHolder(CallNative.setKeepScreenOn);

  void _syncKeepAwake(CallController c) {
    if (callNeedsScreenOn(c.phase, hasIncoming: c.incoming != null)) {
      _awake.acquire(this);
    } else {
      _awake.release(this);
    }
  }

  void _start(CallBinding binding) {
    _binding = binding;
    final userId = binding.me;
    if (!_observing) {
      _observing = true;
      WidgetsBinding.instance.addObserver(this);
      // iOS: engine chạy từ lúc khởi động có thể chưa có màn hình (app được đánh thức ở nền bằng push VoIP) → chưa biết trạng
      // thái thì coi là ở nền, để khỏi đổ chuông trong app chồng lên CallKit.
      _lifecycle = WidgetsBinding.instance.lifecycleState ??
          (CallVoipIos.supported ? AppLifecycleState.hidden : AppLifecycleState.resumed);
    }
    PushNotificationService.localResponseHandler = _onNotificationResponse;
    PushNotificationService.callPushForegroundHandler = _onForegroundPush;
    PushNotificationService.callMissedForegroundHandler = _onMissedPush;
    CallVoipIos.onPending = () => unawaited(_drainVoip());
    CallVoipIos.onIncomingPush = (callId, callKit) {
      unawaited(pickupRinging(force: true));
      if (callKit) {
        unawaited(_verifyCallKitRinging().catchError((Object e) => debugPrint('[Call] verify CallKit ringing failed: $e')));
      }
    };
    final c = CallController(
      me: userId,
      api: binding.api,
      createRoom: LiveKitCallRoom.new,
      nameOf: _nameOf,
      savePrefs: _savePrefs,
      customer: binding.isCustomer,
      telemetry: binding.telemetry,
    );
    c.addListener(_onControllerChanged);
    c.onMissedCall = _onMissedCall;
    // Phiên nhân viên: các doanh nghiệp mình là khách bằng tài khoản ERP (cầu nối) là nguồn cuộc gọi thêm.
    final extra = binding.isCustomer ? null : extraSourcesFactory?.call();
    _extra = extra;
    // Mốc đo đạc về đúng nguồn của từng cuộc (nội bộ / khách / cầu nối).
    final sink = binding.telemetry;
    final routed = sink == null && extra == null ? null : CallSourceTelemetrySink(sink);
    final telemetry = routed == null ? null : CallTelemetry(sink: routed, context: _telemetryContext);
    _telemetry = telemetry;
    if (telemetry != null) {
      c.onTelemetry = (callId, stage, {detail, at}) {
        routed!.route(callId, c.lastSource.telemetry);
        telemetry.record(callId, stage, detail: detail, at: at);
      };
    }
    c.onIncomingShown = (call) => _warmUpForIncoming(c, call);
    // Trạng thái hỏi được trong lúc đổ chuông (máy chủ hiện không phát `call.state` cho thao tác REST): tắt màn CallKit với đúng lý
    // do (nhỡ / đã nhận ở thiết bị khác) như khi nhận qua socket.
    c.onServerState = (state) {
      _rememberConnectNames(state);
      _endCallKitIfSettled(state);
    };
    controller.value = c;
    _lastPhase = CallPhase.idle;
    unawaited(_loadPrefs(c));
    final realtime = binding;
    _subscriptions
      ..add(realtime.listen(kCallIncomingEvent, (data) {
        final incoming = CallIncoming.tryParse(data);
        if (incoming != null) {
          // Điện thoại không phải "web": luôn đổ chuông, kể cả khi máy chủ báo `ringOn: desktop`.
          _chat?.loadPeople();
          // Ghi nhớ đã xử lý để gói push của cùng cuộc gọi (đến sau) không đổ chuông lần hai.
          unawaited(_coordinator.markSeen(incoming.call.callId));
          _rememberConnectNames(incoming.call);
          controller.value?.onIncoming(incoming);
        }
      }, onReconnected: () {
        unawaited(refreshConfig(force: true));
        // Socket vừa nối lại: có thể đã lỡ `call.incoming` trong lúc đứt.
        unawaited(pickupRinging());
      }))
      ..add(realtime.listen(kCallStateEvent, (data) {
        final state = CallState.tryParse(data);
        if (state != null) _rememberConnectNames(state);
        if (state != null) controller.value?.onState(state);
        if (state != null) _endCallKitIfSettled(state);
        // Thẻ cuộc gọi do máy chủ ghi chậm một nhịp: làm mới danh sách hội thoại để dòng cuối hiện "Cuộc gọi nhỡ"/"Cuộc gọi video".
        if (state != null && state.isEnded) {
          Future<void>.delayed(const Duration(milliseconds: 1500), () => _chat?.loadConversations(silent: true));
          Future<void>.delayed(const Duration(milliseconds: 4000), () => _chat?.loadConversations(silent: true));
        }
      }));
    if (extra != null) _listenExtra(c, extra);
    // Socket vừa nối (lần đầu hoặc nối lại): nhặt cuộc đang đổ chuông NGAY, không chờ nhịp rải 0–2 giây của onReconnected.
    realtime.connection.addListener(_onSocketConnection);
    _subscriptions.add(() => realtime.connection.removeListener(_onSocketConnection));
    CallHeadsetWatcher.headset.addListener(_onHeadsetChanged);
    _subscriptions.add(() => CallHeadsetWatcher.headset.removeListener(_onHeadsetChanged));
    unawaited(refreshConfig(force: true));
    unawaited(_afterStart(c));
  }

  /// Sự kiện cuộc gọi của các nguồn cầu nối (`connect.partner.call` trên socket ERP): chuông / trạng thái đi vào cùng bộ điều khiển, kèm nguồn.
  void _listenExtra(CallController c, CallExtraSources extra) {
    void changed() => sourcesRevision.value++;
    extra.revision.addListener(changed);
    _subscriptions.add(() => extra.revision.removeListener(changed));
    _subscriptions.add(extra.listen(
      onIncoming: (source, incoming) {
        _sourceOfCall[incoming.call.callId] = source;
        unawaited(_coordinator.markSeen(incoming.call.callId));
        _rememberConnectNames(incoming.call);
        controller.value?.onIncoming(incoming, source: source);
      },
      onState: (source, state) {
        _sourceOfCall[state.callId] = source;
        _rememberConnectNames(state);
        controller.value?.onState(state, source: source);
        _endCallKitIfSettled(state);
      },
      onReconnected: () => unawaited(pickupRinging()),
    ));
    unawaited(extra.load().then((_) => changed(), onError: (Object e) => debugPrint('[Call] partner sources failed: $e')));
  }

  /// Nguồn của cuộc [callId] đã biết (sự kiện / push của cầu nối).
  final Map<String, CallSource> _sourceOfCall = {};

  /// Nguồn đã biết của [callId] (null = nguồn mặc định / chưa biết).
  CallSource? _knownSourceOf(String callId) => _sourceOfCall[callId];

  /// Nhịp tim [callId] ở nguồn đã biết; chưa biết thì nguồn mặc định trước, không thấy (`not_found`...) thì thử các nguồn cầu nối. Trả nguồn
  /// tìm thấy (null = mặc định) cùng câu trả lời.
  Future<({CallSource? source, CallAck ack})> _heartbeatAnySource(String callId) async {
    final known = _knownSourceOf(callId);
    if (known != null) return (source: known, ack: await known.api.heartbeat(callId));
    final home = await _api.heartbeat(callId);
    final extra = _extra;
    if (home.ok || home.error == 'unavailable' || extra == null || extra.sources.isEmpty) return (source: null, ack: home);
    for (final s in extra.sources) {
      final ack = await s.api.heartbeat(callId);
      if (ack.ok) {
        _sourceOfCall[callId] = s;
        return (source: s, ack: ack);
      }
    }
    return (source: null, ack: home);
  }

  void _onSocketConnection() {
    if (_binding?.connection.value != true) return;
    // Đang trong cuộc gọi: nhịp tim ngay để máy chủ gắn cuộc gọi vào socket mới (không thì sau 30 giây bị cho rời).
    unawaited(controller.value?.heartbeatNow());
    unawaited(pickupRinging());
  }

  void _onHeadsetChanged() {
    final c = controller.value;
    if (c != null) _syncProximity(c);
  }

  /* ------------------------------------------------------------ cảm biến tiệm cận */

  bool _proximityOn = false;

  /// Gọi thoại nghe bằng loa trong: áp tai thì tắt màn hình (không bấm nhầm bằng má), như điện thoại / Zalo.
  void _syncProximity(CallController c) {
    final want = callWantsProximity(
      inCall: c.phase == CallPhase.inCall,
      cameraOn: c.cameraOn,
      speakerOn: c.prefs.audioPick == CallAudioRoute.speaker || (c.prefs.audioPick == null && c.prefs.speakerOn),
      headset: CallHeadsetWatcher.headset.value != CallHeadsetKind.none ||
          c.prefs.audioPick == CallAudioRoute.bluetooth ||
          c.prefs.audioPick == CallAudioRoute.wiredHeadset,
      meeting: c.isMeeting,
      foreground: _lifecycle == AppLifecycleState.resumed,
    );
    if (want == _proximityOn) return;
    _proximityOn = want;
    unawaited(CallNative.setProximity(want));
  }

  /// Kéo socket nối lại ngay (bỏ nhịp lùi dần) khi người dùng thao tác với cuộc gọi đến từ thông báo / CallKit.
  void _kickRealtime() => _binding?.reconnectNow();

  /* ------------------------------------------------------------ đo đạc + nối sẵn khi đổ chuông */

  CallTelemetry? _telemetry;
  static String? _appVersion;

  Future<CallTelemetryContext> _telemetryContext() async {
    var version = _appVersion;
    if (version == null) {
      try {
        final info = await PackageInfo.fromPlatform();
        version = '${info.version}+${info.buildNumber}';
      } catch (_) {
        version = 'unknown';
      }
      _appVersion = version;
    }
    var network = 'unknown';
    try {
      final results = await Connectivity().checkConnectivity().timeout(const Duration(seconds: 1));
      network = callTelemetryNetwork(results.map((r) => r.name));
    } catch (_) {}
    final platform = Platform.isIOS ? 'ios' : (Platform.isAndroid ? 'android' : Platform.operatingSystem);
    return CallTelemetryContext(platform: platform, appVersion: version, network: network);
  }

  DateTime? _warmedAt;

  /// Có cuộc gọi đến (hộp Nhận/Từ chối vừa hiện): TRONG LÚC ĐỔ CHUÔNG làm trước những gì có thể để bấm Nghe là vào ngay —
  /// làm mới phiên đăng nhập nếu sắp hết hạn (khỏi chờ làm mới lúc nhận), hâm nóng kết nối REST (lần nhận dùng lại kết nối TLS
  /// đang mở), hâm nóng đường tới máy chủ cuộc gọi (DNS/TLS, đánh thức 4G), kéo socket nối lại. KHÔNG vào phòng (bên gọi coi
  /// "thấy người kia trong phòng" là đã nghe máy). Bắn rồi quên, lỗi nào cũng bỏ qua.
  void _warmUpForIncoming(CallController c, CallState call) {
    final now = DateTime.now();
    final last = _warmedAt;
    if (last != null && now.difference(last) < const Duration(seconds: 8)) return;
    _warmedAt = now;
    if (!isCustomerSession) unawaited(AuthProvider.refreshIfExpiringSoon().then((_) {}, onError: (Object _) {}));
    final source = c.lastSource;
    unawaited(source.api.config().then((config) {
      if (config == null || controller.value != c) return;
      if (source.isHome) {
        c.setConfig(config);
      } else {
        source.config = config;
      }
    }, onError: (Object _) {}));
    unawaited(CallWarmup.warmLiveKit());
    _kickRealtime();
  }

  /// iOS: tắt chuông CallKit "ma" — cuộc đang đổ chuông trên CallKit nhưng máy chủ báo đã kết thúc / đã xử lý ở máy khác (gói huỷ
  /// chuông bị lỡ lúc app đang tắt). Gọi khi khởi động và mỗi lần app trở lại phía trước.
  Future<void> _verifyCallKitRinging() async {
    if (!CallVoipIos.supported) return;
    final c = controller.value;
    if (c == null) return;
    for (final callId in await CallVoipIos.ringingCalls()) {
      if (controller.value != c) return;
      if (c.incoming?.call.callId == callId || c.activeCallId == callId) continue;
      final ack = await _api.heartbeat(callId);
      if (controller.value != c) return;
      final call = ack.ok ? ack.call : null;
      if (call != null) {
        final reason = callKitEndReasonFor(call, me: c.me, mine: false);
        if (reason != null) unawaited(CallVoipIos.endCall(callId, reason: reason));
      } else if (!ack.ok && (ack.error == 'not_found' || ack.error == 'ended')) {
        // Chỉ tắt khi máy chủ nói rõ cuộc không còn (lỗi mạng / quyền thì để nguyên — đổ chuông thêm còn hơn tắt nhầm cuộc thật).
        unawaited(CallVoipIos.endCall(callId, reason: 'missed'));
      }
    }
  }

  /// Màn "không kết nối được / mất kết nối": gọi lại đúng hội thoại (chuyển sang màn xem trước trên cùng màn hình). `false` nếu
  /// không gọi lại được.
  bool callBack() {
    final c = controller.value;
    final call = c?.call;
    if (c == null || call == null || c.phase != CallPhase.ended) return false;
    final target = callBackTarget(call, me: c.me);
    if (target == null) return false;
    final title = titleFor(c);
    _titles[target] = title;
    return c.restartAfterEnded(target, call.media, title, group: !callIsPair(call));
  }

  /// Việc sau khi có bộ điều khiển: dọn cờ cũ, gửi bù từ chối chưa gửi được, mở cuộc gọi từ thông báo đang chờ, nhặt cuộc gọi
  /// đang đổ chuông do push.
  Future<void> _afterStart(CallController c) async {
    String? resume;
    try {
      // Cuộc gọi máy này đang ở trong lúc lần chạy trước bị tắt / văng (cờ lưu trên máy): thử vào lại ở dưới.
      resume = await _coordinator.activeCall();
      // Tiến trình mới: chưa ở cuộc gọi nào (vào lại thì cờ được ghi lại theo bộ điều khiển).
      _activeMarked = null;
      await _coordinator.setActiveCall(null);
    } catch (e) {
      debugPrint('[Call] afterStart failed: $e');
    }
    // Gửi bù từ chối chạy nền: không bắt cú bấm Nghe đang chờ (CallKit / thông báo) phải đợi các request này.
    unawaited(_flushPendingDeclines().catchError((Object e) => debugPrint('[Call] flush declines failed: $e')));
    if (controller.value != c) return;
    unawaited(_promptFullScreenOnce());
    final redirected = _afterRebind;
    _afterRebind = null;
    if (redirected != null) CallLaunchInbox.put(redirected);
    CallLaunchInbox.listen(_onLaunchIntent);
    CallLaunchInbox.listenMeeting((code) => unawaited(openMeeting(code)));
    // Nghe / Từ chối bấm trên màn hình CallKit lúc app còn tắt hoặc chưa đăng nhập xong.
    await _drainVoip();
    if (controller.value != c) return;
    // Chuông CallKit của cuộc đã kết thúc trong lúc app tắt (lỡ gói huỷ chuông): tắt, không để đổ chuông "ma".
    unawaited(_verifyCallKitRinging().catchError((Object e) => debugPrint('[Call] verify CallKit ringing failed: $e')));
    final pendingMeeting = CallLaunchInbox.takeMeeting();
    if (pendingMeeting != null) {
      // Link họp bấm lúc app còn tắt / chưa đăng nhập: vào đúng cuộc họp sau khi đăng nhập.
      unawaited(openMeeting(pendingMeeting));
    }
    final pending = CallLaunchInbox.take();
    if (pending != null) {
      // Ý định quá cũ (đã hết hạn hơn 10 phút trước): bỏ. Còn lại cứ hỏi máy chủ để báo đúng "đã kết thúc / nhận ở nơi khác".
      if (!pending.isExpired(DateTime.now().subtract(const Duration(minutes: 10)))) _onLaunchIntent(pending);
    } else {
      final previous = resume;
      unawaited(() async {
        // App bị tắt / văng giữa cuộc gọi rồi mở lại: máy chủ còn giữ mình trong cuộc thì vào lại ngay.
        if (previous != null && previous != 'pending' && await c.resumeActive(previous)) return;
        // Vừa đăng nhập / khởi động: cuộc gọi có thể đang đổ chuông mà socket chưa kịp báo.
        await _adoptRingingFromPush();
        await pickupRinging();
      }());
    }
  }

  /// Hỏi máy chủ cuộc gọi nào đang đổ chuông cho mình (`calls/ringing`) và dựng hộp Nhận/Từ chối cho cuộc đó, như khi nhận
  /// `call.incoming`. Gọi khi: vừa đăng nhập/khởi động, app trở lại phía trước, socket nối lại. Chỉ khi đang rảnh; chống trùng
  /// với socket/FCM theo `callId` (hộp đang hiện, cuộc đã xử lý, từ chối đang chờ gửi bù). Máy chủ chưa có endpoint thì im lặng.
  ///
  /// [force]: có tín hiệu chắc chắn là vừa có cuộc gọi đến (gói VoIP đến lúc app đang mở) → hỏi ngay, bỏ khoảng cách tối thiểu;
  /// đang có lượt hỏi dở thì hỏi lại ngay sau lượt đó (lượt dở có thể đã bắt đầu trước khi máy chủ ghi cuộc gọi).
  Future<void> pickupRinging({bool force = false}) async {
    final c = controller.value;
    if (c == null) return;
    final now = DateTime.now();
    if (force && _pickupBusy) {
      _pickupAgain = true;
      return;
    }
    if (!shouldPollRinging(
      idle: c.phase == CallPhase.idle,
      hasIncoming: c.incoming != null,
      inFlight: _pickupBusy,
      now: now,
      lastAt: force ? null : _pickupAt,
    )) {
      return;
    }
    _pickupBusy = true;
    _pickupAt = now;
    try {
      final items = await _api.ringing();
      if (controller.value != c) return;
      if (items.isNotEmpty) {
        final state = await SharedPrefsCallPushStore.instance.transact((s) => s.prune(DateTime.now()));
        final skip = <String>{...state.pendingDeclines.keys, ...state.cancelled.keys};
        final picked = c.adoptRinging(items, skip: skip);
        if (picked != null) {
          _chat?.loadPeople();
          unawaited(_coordinator.markSeen(picked.call.callId));
          return;
        }
      }
      // Cầu nối: chuông của các doanh nghiệp mình là khách (`connect-partner/<mã-dn>/calls/ringing`).
      await _pickupExtraRinging(c);
    } catch (e) {
      debugPrint('[Call] pickupRinging failed: $e');
    } finally {
      _pickupBusy = false;
      if (_pickupAgain) {
        _pickupAgain = false;
        unawaited(pickupRinging(force: true));
      }
    }
  }

  bool _pickupAgain = false;

  Future<void> _pickupExtraRinging(CallController c) async {
    final extra = _extra;
    if (extra == null || extra.sources.isEmpty) return;
    final sources = List<CallSource>.of(extra.sources);
    final results = await Future.wait([for (final s in sources) s.api.ringing().catchError((Object _) => const <CallIncoming>[])]);
    if (controller.value != c || c.busy) return;
    final state = await SharedPrefsCallPushStore.instance.transact((s) => s.prune(DateTime.now()));
    final skip = <String>{...state.pendingDeclines.keys, ...state.cancelled.keys};
    for (var i = 0; i < sources.length; i++) {
      if (results[i].isEmpty) continue;
      final picked = c.adoptRinging(results[i], skip: skip, source: sources[i]);
      if (picked != null) {
        _sourceOfCall[picked.call.callId] = sources[i];
        _rememberConnectNames(picked.call);
        unawaited(_coordinator.markSeen(picked.call.callId));
        return;
      }
    }
  }

  void _onMissedCall(CallState call) {
    _missedShown.add(call.callId);
    if (_missedShown.length > 30) _missedShown.removeAt(0);
  }

  /// Gói FCM `call.missed` đến khi app đang MỞ. Trả `true` nếu KHÔNG cần hiện thông báo hệ thống nữa (app đã báo
  /// "Cuộc gọi ... nhỡ" bằng toast cho đúng cuộc này).
  bool _onMissedPush(Map<String, dynamic> data) {
    final missed = CallMissedPush.tryParse(data);
    if (missed == null || controller.value == null) return false;
    return _missedShown.contains(missed.callId);
  }

  /// Android 14+: nhắc một lần bật "Thông báo toàn màn hình" (sau khi vào app vài giây, không chặn thao tác).
  Future<void> _promptFullScreenOnce() async {
    await Future<void>.delayed(const Duration(seconds: 6));
    // Không bật hộp hướng dẫn đè lên cuộc gọi đang đổ chuông / đang nối / đang nói (app có thể vừa được mở BẰNG một cuộc gọi đến):
    // chờ rảnh rồi mới nhắc (tối đa ~5 phút, quá thì để lần mở app sau).
    for (var i = 0; i < 30; i++) {
      final c = controller.value;
      if (c == null) return;
      if (!c.busy) break;
      if (i == 29) return;
      await Future<void>.delayed(const Duration(seconds: 10));
    }
    final context = _navigatorKey?.currentState?.overlay?.context;
    if (context == null || !context.mounted || controller.value == null) return;
    await CallPushGuide.maybePromptFullScreen(context);
  }

  /// Từ chối bấm ở isolate nền nhưng chưa gửi được (mất mạng / phiên hết hạn): gửi bù nếu cuộc gọi còn hạn.
  Future<void> _flushPendingDeclines() async {
    final state = await SharedPrefsCallPushStore.instance.transact((s) => s.prune(DateTime.now()));
    for (final callId in state.duePendingDeclines(DateTime.now())) {
      final ack = await _declineAnySource(callId);
      if (ack.ok || ack.error != 'unavailable') {
        await SharedPrefsCallPushStore.instance.transact((s) => s.removePendingDecline(callId));
      }
    }
  }

  /// Từ chối [callId] ở nguồn của nó (chưa biết: nguồn mặc định; không thấy thì các nguồn cầu nối).
  Future<CallAck> _declineAnySource(String callId, {CallSource? source}) async {
    final known = source ?? _knownSourceOf(callId);
    if (known != null) return known.api.decline(callId);
    final home = await _api.decline(callId);
    final extra = _extra;
    if (home.ok || home.error == 'unavailable' || extra == null) return home;
    for (final s in extra.sources) {
      final ack = await s.api.decline(callId);
      if (ack.ok) return ack;
    }
    return home;
  }

  /// Mở app (bấm biểu tượng app, không bấm thông báo) đang lúc thông báo cuộc gọi do push còn đổ chuông: hiện hộp nhận cuộc gọi
  /// trong app theo trạng thái thật của máy chủ thay vì để thông báo kêu tiếp.
  Future<void> _adoptRingingFromPush() async {
    final c = controller.value;
    if (c == null || c.incoming != null || c.phase != CallPhase.idle) return;
    final state = await SharedPrefsCallPushStore.instance.transact((s) => s.prune(DateTime.now()));
    final callId = state.ringingCallId;
    if (callId == null || !state.isRinging(DateTime.now())) return;
    // Chuông có thể của cuộc cầu nối (thông báo do isolate nền hiện): hỏi đúng nguồn của cuộc.
    final found = await _heartbeatAnySource(callId);
    final ack = found.ack;
    final call = ack.call;
    if (controller.value != c || c.incoming != null || c.phase != CallPhase.idle) return;
    // Chưa hỏi được máy chủ (socket chưa nối): để nguyên thông báo, không đoán.
    if (!ack.ok && ack.error == 'unavailable') return;
    final left = Duration(milliseconds: state.ringingUntilMs - DateTime.now().millisecondsSinceEpoch);
    final me = found.source?.me ?? c.homeSource.me;
    if (!ack.ok || call == null || call.isEnded || call.statusOf(me) != 'invited' || left <= Duration.zero) {
      await _coordinator.finishRinging(callId, cancelled: call == null || call.isEnded);
      return;
    }
    if (found.source != null) _rememberConnectNames(call);
    c.onIncoming(CallIncoming(call: call, ringTimeout: left), source: found.source);
  }

  void _stop() {
    CallVoipIos.onPending = null;
    CallVoipIos.onIncomingPush = null;
    final telemetry = _telemetry;
    _telemetry = null;
    if (telemetry != null) unawaited(telemetry.close());
    if (_voipBusyWith != null) {
      _voipBusyWith = null;
      unawaited(CallVoipIos.setActiveCall(null));
    }
    // Khách đổi doanh nghiệp để nhận cuộc vừa bấm Nghe trên CallKit (`_afterRebind`): giữ dấu "nhận từ CallKit" cho phiên mới,
    // nếu không phiên mới vào phòng với phiên âm thanh app tự quản trong khi CallKit đang giữ phiên.
    if (_afterRebind == null) _voipTappedAt.clear();
    CallLaunchInbox.listen(null);
    CallLaunchInbox.listenMeeting(null);
    if (PushNotificationService.callPushForegroundHandler == _onForegroundPush) {
      PushNotificationService.callPushForegroundHandler = null;
    }
    if (PushNotificationService.callMissedForegroundHandler == _onMissedPush) {
      PushNotificationService.callMissedForegroundHandler = null;
    }
    _missedShown.clear();
    _awake.releaseAll();
    if (_proximityOn) {
      _proximityOn = false;
      unawaited(CallNative.setProximity(false));
    }
    if (_afterRebind == null) _acceptViaCallKit.clear();
    if (_activeMarked != null) {
      _activeMarked = null;
      unawaited(_coordinator.setActiveCall(null));
    }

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
    // Phiên đăng nhập đổi giữa cuộc gọi: cuộc đã rời → tắt màn CallKit của nó (bộ nghe đã gỡ nên _syncCallKit không chạy nữa).
    final leftover = _callKitActiveId;
    _callKitActiveId = null;
    _callKitIncomingId = null;
    if (leftover != null && _afterRebind == null) unawaited(CallVoipIos.endCall(leftover));
    _endedTimer?.cancel();
    minimized.value = false;
    _releaseSocket?.call();
    _releaseSocket = null;
    _binding?.dispose();
    _binding = null;
    final extra = _extra;
    _extra = null;
    extra?.dispose();
    _sourceOfCall.clear();
    if (extra != null) sourcesRevision.value++;
    _ringingCallId = null;
    unawaited(_ringer.stop());
    unawaited(_ringback.stop());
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
    final config = await _api.config();
    if (controller.value == c) c.setConfig(config);
  }

  String _nameOf(String userId) {
    final pushed = _pushNames[userId] ?? _binding?.nameOf(userId);
    final chat = _chat;
    final name = chat == null ? 'Người dùng' : chatSenderName(userId, chat.people);
    // Danh bạ chat chưa tải kịp (vừa mở app từ thông báo): dùng tên máy chủ gửi kèm gói push.
    return name == 'Người dùng' && pushed != null && pushed.isNotEmpty ? pushed : name;
  }

  /// Cuộc gọi khách ↔ nhân viên: khách không có trong danh bạ nhân viên, nhân viên không có trong "danh bạ" của khách: lấy tên
  /// từ khối `connect` của máy chủ.
  void _rememberConnectNames(CallState state) {
    // Phòng họp: khách (link khách / khách hàng Connect) mang tên tự đặt.
    state.guests.forEach((id, name) => _pushNames[id] = name);
    final info = state.connect;
    if (info == null) return;
    if (info.customerName.isNotEmpty) _pushNames[info.customerId] = info.customerName;
    // Cuộc gọi nhóm (đợt 23/12): máy chủ gửi tên từng người; 1-1 cũ chỉ có tên nhân viên.
    info.names.forEach((id, name) => _pushNames[id] = name);
    if (info.staffName.isNotEmpty && !info.group) {
      for (final p in state.participants) {
        if (!info.isCustomer(p.userId) && !info.names.containsKey(p.userId)) _pushNames[p.userId] = info.staffName;
      }
    }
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
    if (c.isMeeting) {
      final t = c.meetingTitle;
      return t.isNotEmpty ? t : 'Cuộc họp';
    }
    final preview = c.preview;
    if (preview != null && !preview.isAccept && preview.title.isNotEmpty) return preview.title;
    final call = c.call ?? preview?.call;
    if (call == null) return 'Cuộc gọi';
    final saved = _titles[call.conversationId] ?? _titles['$kConnectCallPrefix${call.conversationId}'];
    if (saved != null && saved.isNotEmpty) return saved;
    final info = call.connect;
    if (info != null) {
      final customerSide = info.isCustomer(c.me);
      if (info.group) {
        if (customerSide) return info.businessName.isNotEmpty ? 'Cuộc gọi nhóm – ${info.businessName}' : 'Cuộc gọi nhóm';
        return 'Cuộc gọi nhóm';
      }
      if (customerSide) return info.staffName.isNotEmpty ? info.staffName : (info.businessName.isNotEmpty ? info.businessName : 'Cuộc gọi');
      return info.customerName.isNotEmpty ? info.customerName : 'Khách hàng';
    }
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
    c.beginStart(conversation.id, media, title, group: conversation.kind != 'direct');
  }

  /// Mở cuộc họp bằng link [code]: tra thông tin (cùng công ty) rồi mở màn xem trước mic/camera. Chưa đăng nhập / chưa có bộ
  /// điều khiển thì giữ mã trong [CallLaunchInbox] để mở sau khi đăng nhập. Trả `true` nếu đã mở màn xem trước (hoặc quay lại
  /// đúng cuộc họp đang tham gia); lỗi thì đã báo bằng toast.
  Future<bool> openMeeting(String code, {String? knownTitle}) async {
    final c = controller.value;
    if (c == null) {
      CallLaunchInbox.putMeeting(code);
      return false;
    }
    if (c.busy) {
      if (c.isMeeting && (c.meetingCode ?? '').toLowerCase() == code.toLowerCase()) {
        openCallScreen();
        return true;
      }
      _toast('Bạn đang trong một cuộc gọi khác.', isError: true);
      return false;
    }
    if (!c.enabled) await refreshConfig(force: true);
    if (controller.value != c) return false;
    var title = knownTitle ?? '';
    if (title.isEmpty) {
      try {
        title = (await MeetingApiClient().byCode(code)).title;
      } on MeetingApiException catch (e) {
        _toast(e.message, isError: true);
        return false;
      }
    }
    if (controller.value != c || c.busy) return false;
    c.beginMeeting(code, title);
    return c.phase == CallPhase.preview;
  }

  /// KHÁCH ERP Connect vào phòng họp của cuộc họp [meetingId] gắn hội thoại (mẫu màn 14): mở màn xem trước mic/camera (theo thiết bị mặc định
  /// trong Cài đặt của khách), rồi vào phòng qua `POST calls/meetings/:id/join` (phòng chưa có nhân viên: "Đang chờ nhân viên vào phòng…").
  ///
  /// [sourceId]: nguồn cầu nối (nhân viên là khách của doanh nghiệp khác): vào phòng qua `connect-partner/<mã-dn>/calls/meetings/:id/join`.
  Future<bool> openConnectMeeting(String meetingId, String title, {bool? micOn, bool? cameraOn, String? sourceId}) async {
    final c = controller.value;
    final source = sourceById(sourceId);
    if (c == null || (source == null && !isCustomerSession) || (source != null && !source.customer)) {
      _toast('Chưa vào được phòng họp, vui lòng thử lại.', isError: true);
      return false;
    }
    if (c.busy) {
      if (c.isMeeting && (c.meetingCode ?? '') == meetingId) {
        openCallScreen();
        return true;
      }
      _toast('Bạn đang trong một cuộc gọi khác.', isError: true);
      return false;
    }
    if (source == null && !c.enabled) await refreshConfig(force: true);
    if (source != null && source.config?.enabled != true) await _refreshSourceConfig(source);
    if (controller.value != c || c.busy) return false;
    if (micOn != null || cameraOn != null) c.setPrefs(c.prefs.copyWith(micOn: micOn, cameraOn: cameraOn));
    c.beginMeeting(meetingId, title, source: source);
    return c.phase == CallPhase.preview;
  }

  /// Gọi lại từ lịch sử cuộc gọi: mở màn xem trước tới hội thoại [conversationId]. `false` nếu không gọi được lúc này
  /// (chưa đăng nhập, tính năng gọi tắt, đang bận) — khi đó đã báo lỗi bằng toast.
  ///
  /// [sourceId]: gọi qua nguồn khác nguồn mặc định (cầu nối tài khoản ERP: `connect-partner/<mã-dn>/calls`).
  bool startCallTo(String conversationId, CallMedia media, String title, {bool group = false, String? sourceId}) {
    final c = controller.value;
    if (c == null || conversationId.isEmpty) return false;
    _titles[conversationId] = title;
    c.beginStart(conversationId, media, title, group: group, source: sourceById(sourceId));
    return c.phase == CallPhase.preview;
  }

  Future<void> _refreshSourceConfig(CallSource source) async {
    final config = await source.api.config();
    if (config != null) {
      source.config = config;
      sourcesRevision.value++;
    }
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
    _syncCallKit(c);
    _syncKeepAwake(c);
    _syncRinging(c);
    _syncRingback(c);
    final phase = c.phase;
    if (phase != _lastPhase) {
      final previous = _lastPhase;
      _lastPhase = phase;
      _onPhaseChanged(c, previous, phase);
    }
    _syncOngoing(c);
    if (phase == CallPhase.joining) unawaited(_startOngoingEarly(c));
    _syncActive(c);
    _syncProximity(c);
    _surfaceMessages(c);
  }

  /// Ghi cờ "đang trong cuộc gọi" vào bộ nhớ chung để isolate nền bỏ qua cuộc gọi đến thứ hai (bận).
  void _syncActive(CallController c) {
    final String? id = (c.phase == CallPhase.idle || c.phase == CallPhase.ended)
        ? null
        : (c.call?.callId ?? c.preview?.call?.callId ?? c.remoteCallId ?? 'pending');
    if (id == _activeMarked) return;
    _activeMarked = id;
    unawaited(_coordinator.setActiveCall(id));
    unawaited(CallNative.setCallActive(id != null));
    // Hết cuộc gọi: trả quyền "hiện trên màn hình khoá" (đã bật khi app được mở từ cuộc gọi đến lúc máy khoá).
    if (id == null) unawaited(CallNative.releaseLockScreen());
  }

  void _onPhaseChanged(CallController c, CallPhase previous, CallPhase phase) {
    if (phase == CallPhase.preview || phase == CallPhase.joining) {
      if (!minimized.value) _pushRoute();
    }
    if (phase == CallPhase.joining || phase == CallPhase.inCall) {
      _releaseSocket ??= _binding?.holdInBackground();
    } else {
      _releaseSocket?.call();
      _releaseSocket = null;
    }
    if (phase == CallPhase.ended || phase == CallPhase.idle) CallHeadsetWatcher.stop();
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

  /// Android: bật dịch vụ nền loại micro NGAY lúc đang nối (app đang ở trước, đã có quyền micro), không đợi vào phòng xong —
  /// tắt màn hình trong lúc nối thì micro vẫn được giữ (không có dịch vụ này Android chặn micro khi app ở nền → bên kia
  /// không nghe tiếng).
  bool _earlyOngoingBusy = false;

  Future<void> _startOngoingEarly(CallController c) async {
    if (_earlyOngoingBusy || _lifecycle != AppLifecycleState.resumed || _ongoingWithMic || c.isMeeting) return;
    final callId = c.remoteCallId ?? c.call?.callId;
    if (callId == null) return;
    _earlyOngoingBusy = true;
    try {
      if (!await CallNative.hasMicPermission()) return;
      if (controller.value != c || c.phase != CallPhase.joining || _lifecycle != AppLifecycleState.resumed || _ongoingWithMic) return;
      _ongoingCallId = callId;
      _ongoingWithMic = true;
      await _notifications.showOngoing(callId: callId, title: titleFor(c), withMicService: true);
    } finally {
      _earlyOngoingBusy = false;
    }
  }

  void _cancelOngoing() {
    _ongoingCallId = null;
    _ongoingWithMic = false;
    unawaited(_notifications.cancelOngoing());
  }

  /// Nhạc chờ cho người gọi: phát trong lúc đang gọi mà chưa ai nhận, tắt khi có người nhận / từ chối / hết giờ / mình rời.
  void _syncRingback(CallController c) {
    final call = c.call;
    final waiting = (c.phase == CallPhase.inCall || c.phase == CallPhase.joining) &&
        call != null &&
        call.answeredAt == null &&
        !call.isMeeting &&
        !call.isEnded &&
        call.initiatorId.toLowerCase() == c.me.toLowerCase();
    if (waiting) {
      if (!_ringback.isActive) unawaited(_ringback.start());
    } else if (_ringback.isActive) {
      unawaited(_ringback.stop());
    }
  }

  void _syncRinging(CallController c) {
    final incoming = c.incoming;
    final id = incoming?.call.callId;
    if (id == _ringingCallId) return;
    final previous = _ringingCallId;
    _ringingCallId = id;
    if (incoming == null) {
      unawaited(_ringer.stop());
      unawaited(_notifications.cancelIncoming());
      if (previous != null) unawaited(_coordinator.finishRinging(previous));
      return;
    }
    _ring(c, incoming);
  }

  void _ring(CallController c, CallIncomingView incoming) {
    final left = incoming.ringTimeout - DateTime.now().difference(incoming.receivedAt);
    final callId = incoming.call.callId;
    if (_lifecycle == AppLifecycleState.resumed) {
      unawaited(_notifications.cancelIncoming());
      unawaited(_coordinator.finishRinging(callId));
      // Màn trong app đã đổ chuông: tắt màn hình CallKit của cùng cuộc (nếu push VoIP đã hiện nó) để khỏi kêu hai nơi.
      unawaited(CallVoipIos.ringingInApp(callId));
      if (ringInAppAllowed?.call() != false) unawaited(_ringer.start());
    } else if (CallVoipIos.ringsViaCallKit) {
      // iPhone đã đăng ký VoIP: máy chủ đổ chuông bằng CallKit, app ở nền không hiện thêm thông báo (tránh kêu hai lần).
      unawaited(_ringer.stop());
    } else {
      unawaited(_ringer.stop());
      unawaited(_showNotificationOnce(c, incoming, left.isNegative ? Duration.zero : left));
    }
  }

  /// Hiện thông báo cuộc gọi đến (app ở nền) trừ khi push FCM đã hiện thông báo của cuộc này (tránh chuông lặp hai lần).
  Future<void> _showNotificationOnce(CallController c, CallIncomingView incoming, Duration left) async {
    final callId = incoming.call.callId;
    final show = await _coordinator.claimNotification(CallPushIncomingLite(callId: callId, ringFor: left));
    if (!show) return;
    // Trong lúc chờ, cuộc gọi có thể đã hết / app đã quay lại phía trước.
    if (controller.value != c || c.incoming?.call.callId != callId || _lifecycle == AppLifecycleState.resumed) {
      await _coordinator.finishRinging(callId);
      return;
    }
    await _notifications.showIncoming(
      callId: callId,
      caller: c.nameOf(incoming.call.initiatorId),
      video: incoming.call.media == CallMedia.video,
      ringFor: left,
      conversationId: incoming.call.conversationId,
      meetingTitle: incoming.call.isMeeting ? (incoming.call.meetingTitle ?? 'Cuộc họp') : null,
      expiresAt: incoming.receivedAt.add(incoming.ringTimeout),
      // Cuộc cầu nối: Nghe / Từ chối từ thông báo đi đúng nguồn.
      tenantCode: c.lastSource.tenantCode,
    );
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
    if (controller.value == null) return true;
    if (parsed.kind == 'incoming') {
      final intent = CallLaunchIntent.fromNotification(response.payload, response.actionId);
      if (intent != null) _onLaunchIntent(intent);
    } else if (parsed.kind == 'ongoing') {
      openCallScreen();
    }
    return true;
  }

  /// Người dùng bấm thông báo cuộc gọi đến (Nhận / thân thông báo / màn toàn màn hình tự mở app).
  /// Nhận: vào ngay theo lựa chọn mic/camera đã nhớ. Thân thông báo: màn xem trước rồi nhận. Cả hai đợi socket nối (tối đa
  /// ~10 giây, "Đang kết nối...") trước khi hỏi máy chủ.
  void _onLaunchIntent(CallLaunchIntent intent) {
    final c = controller.value;
    if (c == null) return;
    // Phiên nhân viên + cuộc gọi phía khách của doanh nghiệp mình là khách (thông báo mang mã doanh nghiệp): đi nguồn cầu nối. Danh sách doanh
    // nghiệp có thể chưa tải xong (app vừa mở từ thông báo): chờ tải.
    final extra = _extra;
    if (extra != null && intent.tenantCode.isNotEmpty) {
      unawaited(extra.ensureTenant(intent.tenantCode).then((source) {
        if (controller.value != c) return;
        if (source != null) _sourceOfCall[intent.callId] = source;
        _handleLaunchIntent(c, intent, source: source);
      }, onError: (Object _) {
        if (controller.value == c) _handleLaunchIntent(c, intent);
      }));
      return;
    }
    final binding = _binding;
    if (binding != null && binding.isCustomer && c.phase == CallPhase.idle && intent.action != CallNotificationAction.show) {
      // Khách nhiều doanh nghiệp: cuộc gọi của doanh nghiệp khác -> chuyển doanh nghiệp trước, làm tiếp ở phiên mới.
      // Giữ sẵn TRƯỚC khi chuyển: phiên mới có thể dựng xong trước khi lời hỏi này trả về.
      _afterRebind = intent;
      unawaited(binding.redirectIfForeign(callId: intent.callId).then((moved) {
        if (moved) return;
        if (_afterRebind == intent) _afterRebind = null;
        if (controller.value == c) _handleLaunchIntent(c, intent);
      }));
      return;
    }
    _handleLaunchIntent(c, intent);
  }

  void _handleLaunchIntent(CallController c, CallLaunchIntent intent, {CallSource? source}) {
    source ??= _knownSourceOf(intent.callId);
    // Thông báo cuộc gọi kiểu điện thoại: thân thông báo / màn toàn màn hình khi máy khoá → hiện màn cuộc gọi đến đang đổ
    // chuông (không tự nhận, không tắt chuông, không ghi chống trùng để nút Nghe/Từ chối bấm sau vẫn chạy).
    if (!callLaunchStopsRinging(intent.action)) {
      unawaited(_showRingingFromNotification(c, intent));
      return;
    }
    // Cùng một cú bấm có thể tới hai đường (phản hồi thông báo + chi tiết khởi chạy): chỉ xử lý một lần.
    final now = DateTime.now();
    if (_lastLaunchCallId == intent.callId && _lastLaunchAt != null && now.difference(_lastLaunchAt!) < const Duration(seconds: 20)) {
      return;
    }
    _lastLaunchCallId = intent.callId;
    _lastLaunchAt = now;
    // Song song với REST nhận: ép socket nối lại ngay bằng cookie mới (để có `call.state`, nhịp tim, cuộc gọi sau).
    _kickRealtime();
    unawaited(_notifications.cancelIncoming());
    unawaited(_coordinator.finishRinging(intent.callId));
    switch (intent.action) {
      case CallNotificationAction.accept:
        final fromCallKit = _voipTappedAt.containsKey(intent.callId);
        final tappedAt = _voipTappedAt.remove(intent.callId);
        unawaited(c.beginAcceptRemote(
          intent.callId,
          withPreview: false,
          callerName: intent.caller,
          allowCamera: !_acceptInBackground.remove(intent.callId),
          viaCallKit: _acceptViaCallKit.remove(intent.callId),
          via: fromCallKit ? 'callkit' : 'notification',
          tappedAt: tappedAt,
          source: source,
        ));
      case CallNotificationAction.open:
        unawaited(c.beginAcceptRemote(intent.callId, withPreview: true, callerName: intent.caller, source: source));
      case CallNotificationAction.decline:
        unawaited(_declineRemote(c, intent.callId, source: source));
      case CallNotificationAction.show:
        break;
    }
  }

  /// Mở app từ thông báo cuộc gọi đang đổ chuông: dựng màn cuộc gọi đến trong app theo trạng thái thật của máy chủ (khi đã
  /// hiện thì thôi). Màn trong app hiện ra thì thông báo/chuông hệ thống được thay bằng chuông của app ([_ring]).
  Future<void> _showRingingFromNotification(CallController c, CallLaunchIntent intent) async {
    if (c.incoming?.call.callId == intent.callId || c.phase != CallPhase.idle) return;
    await _adoptRingingFromPush();
    if (controller.value != c || c.incoming != null || c.phase != CallPhase.idle) return;
    await pickupRinging();
  }

  Future<void> _declineRemote(CallController c, String callId, {CallSource? source}) async {
    if (c.incoming?.call.callId == callId) {
      await c.decline();
    } else {
      await _declineAnySource(callId, source: source);
    }
  }

  /// Gói FCM cuộc gọi đến khi app đang MỞ: socket thường đã báo `call.incoming` (bỏ qua nếu trùng); socket chậm/mất thì
  /// dựng hộp nhận cuộc gọi từ gói push rồi lấy trạng thái thật từ máy chủ.
  Future<void> _onForegroundPush(Map<String, dynamic> data, DateTime? sentAt) async {
    final c = controller.value;
    if (c == null) return;
    // Chuông phía khách của doanh nghiệp khác (tài khoản ERP làm khách) tới phiên nhân viên: đổ chuông trong app như cuộc gọi nội bộ, Nghe / Từ
    // chối đi nguồn cầu nối của doanh nghiệp đó.
    if (isPartnerConnectCallPush(data, customerSession: isCustomerSession)) {
      await _onPartnerForegroundPush(c, data, sentAt);
      return;
    }
    switch (classifyCallPush(data)) {
      case CallPushKind.incoming:
        final push = CallPushIncoming.tryParse(data, sentAt: sentAt);
        final now = DateTime.now();
        if (push == null || c.incoming != null || c.phase != CallPhase.idle) return;
        // Khách: chuông của doanh nghiệp khác -> chuyển doanh nghiệp; phiên mới tự nhặt cuộc đang đổ chuông (`calls/ringing`).
        if (await (_binding?.redirectIfForeign(tenantCode: push.tenantCode) ?? Future.value(false))) return;
        final state = await SharedPrefsCallPushStore.instance.transact((s) => s.prune(now));
        if (decideIncoming(push, state, now) != CallPushVerdict.ring || controller.value != c || c.incoming != null) return;
        await _coordinator.markSeen(push.callId);
        if (push.fromUserId.isNotEmpty && push.fromName.isNotEmpty) _pushNames[push.fromUserId] = push.fromName;
        _chat?.loadPeople();
        c.onIncoming(CallIncoming(
          call: CallState(
            callId: push.callId,
            conversationId: push.conversationId,
            media: push.media,
            initiatorId: push.fromUserId,
            hostId: push.fromUserId,
            mode: 'pair',
            status: 'ringing',
            participants: [
              CallParticipant(userId: push.fromUserId, status: 'joined'),
              CallParticipant(userId: c.me, status: 'invited'),
            ],
            maxParticipants: kCallDefaultMaxParticipants,
            startedAt: now.toUtc().toIso8601String(),
          ),
          ringTimeout: push.ringFor(now),
        ));
        // Trạng thái thật (đủ người, có thể đã được nhận ở nơi khác) thay bản dựng từ gói push.
        unawaited(_api.heartbeat(push.callId).then((ack) {
          final call = ack.call;
          if (ack.ok && call != null && controller.value == c) c.onState(call);
        }));
      case CallPushKind.cancelled:
        final cancel = CallPushCancel.tryParse(data);
        if (cancel == null) return;
        c.dismissIncoming(cancel.callId);
        // Gói "tắt chuông" đến cả máy VỪA NHẬN cuộc này: native chỉ tắt chuông, không kết thúc cuộc đã bấm Nghe trên CallKit.
        unawaited(CallVoipIos.endCall(cancel.callId, reason: 'cancel'));
        await _coordinator.finishRinging(cancel.callId, cancelled: true);
      case CallPushKind.other:
        return;
    }
  }

  Future<void> _onPartnerForegroundPush(CallController c, Map<String, dynamic> data, DateTime? sentAt) async {
    switch (classifyCallPush(data)) {
      case CallPushKind.incoming:
        final push = CallPushIncoming.tryParse(data, sentAt: sentAt);
        final now = DateTime.now();
        if (push == null || push.tenantCode.isEmpty || c.incoming != null || c.phase != CallPhase.idle) return;
        final source = await ensurePartnerSource(push.tenantCode);
        if (source == null || controller.value != c || c.incoming != null || c.phase != CallPhase.idle) return;
        final state = await SharedPrefsCallPushStore.instance.transact((s) => s.prune(now));
        if (decideIncoming(push, state, now) != CallPushVerdict.ring || controller.value != c || c.incoming != null) return;
        _sourceOfCall[push.callId] = source;
        await _coordinator.markSeen(push.callId);
        if (push.fromUserId.isNotEmpty && push.fromName.isNotEmpty) _pushNames[push.fromUserId] = push.fromName;
        c.onIncoming(
          CallIncoming(
            call: CallState(
              callId: push.callId,
              conversationId: push.conversationId,
              media: push.media,
              initiatorId: push.fromUserId,
              hostId: push.fromUserId,
              mode: 'pair',
              status: 'ringing',
              participants: [
                CallParticipant(userId: push.fromUserId, status: 'joined'),
                CallParticipant(userId: source.me, status: 'invited'),
              ],
              maxParticipants: kCallDefaultMaxParticipants,
              startedAt: now.toUtc().toIso8601String(),
            ),
            ringTimeout: push.ringFor(now),
          ),
          source: source,
        );
        unawaited(source.api.heartbeat(push.callId).then((ack) {
          final call = ack.call;
          if (!ack.ok || call == null || controller.value != c) return;
          _rememberConnectNames(call);
          c.onState(call, source: source);
        }));
      case CallPushKind.cancelled:
        final cancel = CallPushCancel.tryParse(data);
        if (cancel == null) return;
        c.dismissIncoming(cancel.callId);
        await _coordinator.finishRinging(cancel.callId, cancelled: true);
      case CallPushKind.other:
        return;
    }
  }

  /// Nhận push/thông báo cuộc gọi do người dùng bấm từ thông báo của hệ điều hành (iOS alert thường, Android do FCM tự hiện):
  /// đẩy vào hộp thư để mở màn nhận cuộc gọi. `true` nếu gói là gói cuộc gọi (đã xử lý, không đi tiếp vào router thông báo chung).
  bool handleNotificationTap(Map<String, dynamic> data, {DateTime? sentAt}) {
    CallLaunchIntent? intent;
    if (data['type']?.toString() == CallNotificationPayload.type) {
      intent = CallLaunchIntent.fromNotification(jsonEncode(data), data['actionId']?.toString());
    } else if (classifyCallPush(data) == CallPushKind.incoming) {
      intent = CallLaunchIntent.fromPushData(data, sentAt: sentAt) ??
          (data['callId']?.toString().isNotEmpty == true
              ? CallLaunchIntent(callId: data['callId'].toString(), action: CallNotificationAction.open, caller: data['fromName']?.toString() ?? '')
              : null);
    } else if (classifyCallPush(data) == CallPushKind.cancelled) {
      return true;
    }
    if (intent == null) return false;
    CallLaunchInbox.put(intent);
    return true;
  }

  /* ------------------------------------------------------------ iOS CallKit (push VoIP) */

  String? _callKitIncomingId;
  String? _callKitActiveId;

  /// Cuộc nhận từ CallKit lúc app chưa mở (máy khoá / ở nền): vào phòng không camera.
  final Set<String> _acceptInBackground = {};

  /// Cuộc nhận bằng nút Nghe của CallKit: âm thanh chỉ chạy khi CallKit đã bật phiên âm thanh.
  final Set<String> _acceptViaCallKit = {};

  /// Cú bấm Nghe trên CallKit theo cuộc: giờ bấm thật do native ghi (đo đạc "bấm Nghe → có tiếng"; `null` = không rõ giờ).
  final Map<String, DateTime?> _voipTappedAt = {};

  /// Lấy các thao tác bấm trên màn hình CallKit và xử lý như bấm thông báo cuộc gọi: Nghe → nhận và vào phòng ngay,
  /// Từ chối → từ chối (gửi bù khi socket chưa nối), Kết thúc → rời cuộc gọi đang diễn ra.
  Future<void> _drainVoip() async {
    for (final action in await CallVoipIos.takePending()) {
      final c = controller.value;
      if (c == null) return;
      if (action.action == 'end') {
        if (c.activeCallId == action.callId) unawaited(c.hangup());
        continue;
      }
      if (action.action == 'mute' || action.action == 'unmute') {
        if (c.activeCallId == action.callId) unawaited(c.setMicOn(action.action == 'unmute'));
        continue;
      }
      if (action.action == 'callback') {
        // Bấm cuộc gọi của app trong Nhật ký cuộc gọi của iPhone: gọi lại đúng hội thoại.
        if (!c.busy) startCallTo(action.conversationId, action.video ? CallMedia.video : CallMedia.audio, action.caller);
        continue;
      }
      if (action.action == 'accept') {
        // Âm thanh do CallKit bật CHỈ khi màn CallKit của cuộc này còn (đã bấm Nghe, chưa kết thúc). Cú bấm Nghe cũ lấy ra lúc mở
        // app sau khi màn CallKit đã tắt thì vào phòng với phiên âm thanh app tự quản, nếu không sẽ chờ CallKit mãi → không tiếng.
        if (await CallVoipIos.isAnswered(action.callId)) _acceptViaCallKit.add(action.callId);
        if (!await CallVoipIos.appActive()) _acceptInBackground.add(action.callId);
        _voipTappedAt[action.callId] = action.tappedAt(DateTime.now());
      }
      CallLaunchInbox.put(CallLaunchIntent(
        callId: action.callId,
        action: action.action == 'accept' ? CallNotificationAction.accept : CallNotificationAction.decline,
        caller: action.caller,
        expiresAtMs: action.expiresAtMs,
      ));
    }
  }

  /// Hộp cuộc gọi đến trong app được xử lý (nhận, từ chối, huỷ, nhận ở máy khác) hoặc cuộc gọi kết thúc: tắt màn CallKit
  /// của cuộc đó. Native bỏ qua cuộc không có trên CallKit.
  void _syncCallKit(CallController c) {
    if (!CallVoipIos.supported) return;
    final incomingId = c.incoming?.call.callId;
    // Cuộc đang ở trong / đang vào, KỂ CẢ khoảnh khắc vừa bấm Nghe (hộp cuộc gọi đến đã đóng, máy chủ chưa xác nhận): trước đây
    // chỉ xét `call`/`remoteCallId` nên lúc đó coi như cuộc bị bỏ và tắt luôn màn CallKit vừa nhận → iOS tắt phiên âm thanh
    // ("bấm Nghe là tự tắt", vào phòng mà không có tiếng, phải mở khoá vào app).
    final nowActive = c.activeCallId;
    final going = c.phase == CallPhase.preview || c.phase == CallPhase.joining || c.phase == CallPhase.inCall;
    if (incomingId != _callKitIncomingId) {
      final previous = _callKitIncomingId;
      _callKitIncomingId = incomingId;
      // Hộp cuộc đến vừa đóng vì đang nhận chính cuộc đó (kể cả khi id cuộc đang vào chưa kịp có): không tắt.
      if (previous != null && previous != nowActive && !(going && nowActive == null)) unawaited(CallVoipIos.endCall(previous));
    }
    // Chỉ tắt màn CallKit của cuộc trước khi thật sự rời nó (về rảnh / đã kết thúc / sang cuộc khác) — không bao giờ ở nhịp chuyển
    // tiếp đang vào cuộc (xem callKitActiveChange).
    final change = callKitActiveChange(previous: _callKitActiveId, now: nowActive, going: going);
    _callKitActiveId = change.keep;
    final end = change.end;
    // Cuộc đã được nhận / đang diễn ra trên thiết bị khác của mình: CallKit kết thúc với lý do "trả lời ở nơi khác" (kể cả khi máy
    // này đã bấm Nghe — nhận sau thì máy chủ trả 409), không phải "bên kia cúp".
    final elsewhere = c.phase == CallPhase.ended && c.ended?.reason == kCallEndAnsweredElsewhere;
    if (end != null) unawaited(CallVoipIos.endCall(end, reason: elsewhere ? kCallEndAnsweredElsewhere : null));
    // Báo native cuộc máy này đang ở trong: gói VoIP của cuộc KHÁC đến lúc đang gọi (app ở nền) không đổ chuông CallKit chồng lên.
    final busyWith = going ? (nowActive ?? _voipBusyWith) : null;
    if (busyWith != _voipBusyWith) {
      _voipBusyWith = busyWith;
      unawaited(CallVoipIos.setActiveCall(busyWith));
    }
  }

  String? _voipBusyWith;

  /// `call.state` từ máy chủ: cuộc đã kết thúc, hoặc mình đã nhận/từ chối ở máy khác mà máy này không ở trong cuộc → tắt
  /// màn CallKit đang đổ chuông của cuộc đó.
  void _endCallKitIfSettled(CallState state) {
    if (!CallVoipIos.supported) return;
    final c = controller.value;
    if (c == null) return;
    final mine = c.activeCallId == state.callId || c.call?.callId == state.callId || c.remoteCallId == state.callId;
    final reason = callKitEndReasonFor(state, me: c.me, mine: mine);
    if (reason != null) unawaited(CallVoipIos.endCall(state.callId, reason: reason));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _lifecycle = state;
    final c = controller.value;
    if (c == null) return;
    // Vào nền: gửi nốt mốc đo đạc (hệ điều hành có thể cho app ngủ / tắt ngay sau đó).
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) unawaited(_telemetry?.flush());
    if (state == AppLifecycleState.resumed) {
      unawaited(_verifyCallKitRinging().catchError((Object e) => debugPrint('[Call] verify CallKit ringing failed: $e')));
    }
    final incoming = c.incoming;
    if (incoming != null && (state == AppLifecycleState.resumed || state == AppLifecycleState.paused)) {
      _ring(c, incoming);
    } else if (incoming == null && state == AppLifecycleState.resumed && c.phase == CallPhase.idle) {
      // Chờ một chút: bấm Nhận từ thông báo thì ý định mở cuộc gọi đến gần như cùng lúc, đừng đổ chuông chen vào.
      unawaited(_adoptRingingFromPush()
          .then((_) => Future<void>.delayed(const Duration(milliseconds: 700)))
          .whenComplete(pickupRinging));
    }
    if (state == AppLifecycleState.resumed) _syncOngoing(c);
    _syncProximity(c);
  }
}
