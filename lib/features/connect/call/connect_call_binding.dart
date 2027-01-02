import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:socket_io_client/socket_io_client.dart' as sio;

import '../../../core/config/app_environment.dart';
import '../../auth/presentation/providers/auth_provider.dart';
import '../../call/domain/call_api.dart';
import '../../call/domain/call_binding.dart';
import '../../call/domain/call_models.dart';
import '../../call/domain/call_telemetry.dart';
import '../data/api/connect_realtime.dart' show ConnectRealtime, kSocketServerDisconnect;
import '../data/connect_services.dart';
import '../domain/connect_models.dart';
import '../personal/data/personal_space_controller.dart';
import 'connect_call_api.dart';
import 'connect_call_log.dart';

/// Socket kênh khách của MỘT doanh nghiệp cho cuộc gọi: chỉ NGHE `call.incoming` / `call.state` (mọi thao tác đi REST, hợp đồng mục 3).
abstract class ConnectCallSocket {
  void on(String event, void Function(Map<String, dynamic> data) handler);
  void onConnect(VoidCallback handler);

  /// [reason] như socket.io; `io server disconnect` (thẻ hết hạn lúc nối lại) thì socket.io không tự nối lại.
  void onDisconnect(void Function(String? reason) handler);
  void connect();
  void reconnect();
  void dispose();
}

class _IoCallSocket implements ConnectCallSocket {
  _IoCallSocket(String token)
    : _s = sio.io(
        AppEnvironment.connectBaseUrl,
        sio.OptionBuilder().setPath('/realtime/socket.io').setTransports(['websocket']).setAuth({'token': token}).disableAutoConnect().enableReconnection().build(),
      );

  final sio.Socket _s;

  @override
  void on(String event, void Function(Map<String, dynamic> data) handler) => _s.on(event, (payload) {
    // Bao thư realtime `{ data: ... }` (có thể nằm trong mảng ack).
    final env = payload is List ? (payload.isEmpty ? null : payload.first) : payload;
    final data = env is Map ? env['data'] : null;
    if (data is Map) handler(Map<String, dynamic>.from(data));
  });

  @override
  void onConnect(VoidCallback handler) => _s.onConnect((_) => handler());

  @override
  void onDisconnect(void Function(String? reason) handler) => _s.onDisconnect((reason) => handler(reason?.toString()));

  @override
  void connect() => _s.connect();

  @override
  void reconnect() {
    if (_s.connected) return;
    _s.connect();
  }

  @override
  void dispose() => _s.dispose();
}

/// Phiên cuộc gọi của KHÁCH cho doanh nghiệp đang mở trong ví (gắn vào `CallService`). Nghe socket của MỌI doanh nghiệp trong ví:
/// cuộc gọi đến của doanh nghiệp khác thì chuyển doanh nghiệp đang mở (phiên này bị thay, phiên mới tự nhặt chuông qua `calls/ringing`).
/// Máy chủ ngắt socket vì thẻ hết hạn (`io server disconnect`): làm mới thẻ của doanh nghiệp đó qua [refreshToken] rồi mở socket mới
/// (doanh nghiệp đang mở thì coi như nối lại: nhặt lại chuông/trạng thái).
class ConnectCallBinding extends CallBinding {
  ConnectCallBinding({
    required this.session,
    required List<CustomerSession> wallet,
    required this.connectApi,
    required this.switchTenant,
    ConnectCallSocket Function(String token)? socketFactory,
    this.refreshToken,
    Duration Function(int attempt)? recoveryDelay,
  }) : _wallet = wallet,
       _socketFactory = socketFactory ?? _IoCallSocket.new,
       _recoveryDelay = recoveryDelay ?? _jitterDelay;

  final CustomerSession session;
  final List<CustomerSession> _wallet;
  final ConnectCustomerCallApi connectApi;
  final Future<void> Function(String tenantCode) switchTenant;
  final ConnectCallSocket Function(String token) _socketFactory;

  /// Thẻ mới của [tenantCode] sau khi [expiredToken] bị máy chủ ngắt; null = không làm mới được (thôi nghe doanh nghiệp đó).
  final Future<String?> Function(String tenantCode, String expiredToken)? refreshToken;
  final Duration Function(int attempt) _recoveryDelay;
  static const int _maxRecoveries = 3;
  static final math.Random _rng = math.Random();
  static Duration _jitterDelay(int attempt) => Duration(milliseconds: (500 + _rng.nextInt(2500)) * attempt);
  final Map<String, int> _recoveries = {};
  final Map<String, DateTime> _connectedAt = {};
  bool _firstConnect = true;

  final ValueNotifier<bool> _connected = ValueNotifier<bool>(false);
  final Map<String, ConnectCallSocket> _sockets = {};
  final Map<String, List<void Function(Map<String, dynamic>)>> _handlers = {};
  final List<VoidCallback> _reconnected = [];
  bool _disposed = false;

  /// Dựng phiên cho doanh nghiệp đang mở của [AuthProvider]; null khi không phải phiên khách / chế độ giả lập / kênh khách tắt.
  static ConnectCallBinding? forActive() {
    final auth = AuthProvider.instance;
    final s = auth?.customerSession;
    if (auth == null || s == null || !AppEnvironment.connectStaffEnabled || AppEnvironment.connectUseMock) return null;
    final services = ConnectServices.instance..ensureReady();
    return ConnectCallBinding(
      session: s,
      wallet: auth.customerWallet,
      connectApi: ConnectCustomerCallApi(
        tenantCode: s.tenantCode,
        send: connectCallSender(services.customerClientFor),
        tenants: () => [for (final w in AuthProvider.instance?.customerWallet ?? const <CustomerSession>[]) w.tenantCode],
      ),
      switchTenant: (code) async => AuthProvider.instance?.setActiveWorkspace(code),
      refreshToken: (code, expired) => services.customerClientFor(code).refreshAfterReject(expired),
    );
  }

  /// Dựng phiên cuộc gọi cho VÙNG CÁ NHÂN (thẻ `cx1` cá nhân, tenant `ca-nhan`): cùng hợp đồng `/api/connect/v1/calls` như gọi nhóm
  /// khách, chỉ khác thẻ + socket dùng thẻ cá nhân. Null khi chưa mở vùng cá nhân / chế độ giả lập / kênh khách tắt.
  static ConnectCallBinding? forPersonal() {
    final controller = PersonalSpaceController.instance;
    final s = controller?.session;
    if (controller == null || s == null || !AppEnvironment.connectStaffEnabled || AppEnvironment.connectUseMock) return null;
    return ConnectCallBinding(
      session: s,
      wallet: [s],
      connectApi: ConnectCustomerCallApi(
        tenantCode: s.tenantCode,
        send: controller.callApiSend,
        tenants: () => [s.tenantCode],
      ),
      // Vùng cá nhân chỉ một "doanh nghiệp" ẩn: không chuyển doanh nghiệp.
      switchTenant: (_) async {},
      refreshToken: (_, expired) => controller.refreshAfterReject(expired),
    );
  }

  @override
  String get key => '${session.tenantCode}|${session.accountId}|${(_wallet.map((w) => w.tenantCode).toList()..sort()).join(',')}';

  @override
  String get me => session.accountId;

  @override
  bool get isCustomer => true;

  @override
  CallApi get api => connectApi;

  /// Mốc đo đạc: `/api/connect/v1/calls/:id/events` bằng thẻ doanh nghiệp.
  @override
  CallTelemetrySink get telemetry => connectApi;

  @override
  ValueListenable<bool> get connection => _connected;

  void _ensureSockets() {
    if (_sockets.isNotEmpty || _disposed) return;
    for (final w in _wallet) {
      if (w.accessToken.isEmpty) continue;
      _openSocket(w.tenantCode, w.accessToken);
    }
  }

  void _openSocket(String tenant, String token) {
    final socket = _socketFactory(token);
    final mine = tenant == session.tenantCode;
    for (final ev in const [kCallIncomingEvent, kCallStateEvent]) {
      socket.on(ev, (data) => _dispatch(tenant, ev, data));
    }
    socket.onConnect(() {
      _connectedAt[tenant] = DateTime.now();
      if (!mine) return;
      _connected.value = true;
      // Lần nối đầu của phiên thì thôi; nối lại (kể cả bằng socket mới sau khi làm mới thẻ) thì nhặt lại chuông/trạng thái.
      if (_firstConnect) {
        _firstConnect = false;
        return;
      }
      for (final cb in List<VoidCallback>.of(_reconnected)) {
        cb();
      }
    });
    socket.onDisconnect((reason) {
      if (mine) _connected.value = false;
      if (reason != kSocketServerDisconnect) return;
      final at = _connectedAt.remove(tenant);
      if (at != null && DateTime.now().difference(at) > ConnectRealtime.stableAfter) _recoveries[tenant] = 0;
      unawaited(_recover(tenant, socket, token));
    });
    socket.connect();
    _sockets[tenant] = socket;
  }

  Future<void> _recover(String tenant, ConnectCallSocket old, String usedToken) async {
    while ((_recoveries[tenant] ?? 0) < _maxRecoveries) {
      final attempt = (_recoveries[tenant] ?? 0) + 1;
      _recoveries[tenant] = attempt;
      await Future<void>.delayed(_recoveryDelay(attempt));
      if (_disposed || !identical(_sockets[tenant], old)) return;
      String? fresh;
      try {
        fresh = refreshToken == null ? null : await refreshToken!(tenant, usedToken);
      } catch (e) {
        debugPrint('[ConnectCall] refresh after server disconnect failed: $e');
        continue;
      }
      if (_disposed || !identical(_sockets[tenant], old)) return;
      if (fresh == null || fresh.isEmpty) return;
      _sockets.remove(tenant);
      old.dispose();
      _openSocket(tenant, fresh);
      return;
    }
  }

  void _dispatch(String tenant, String event, Map<String, dynamic> data) {
    if (_disposed) return;
    if (tenant != session.tenantCode) {
      // Doanh nghiệp khác gọi tới: chuyển sang doanh nghiệp đó (phiên mới nhặt chuông). Trạng thái của doanh nghiệp khác thì bỏ.
      if (event == kCallIncomingEvent) {
        final incoming = CallIncoming.tryParse(data);
        if (incoming != null) ConnectCustomerCallApi.callTenants[incoming.call.callId] = tenant;
        unawaited(switchTenant(tenant));
      }
      return;
    }
    final call = event == kCallIncomingEvent ? CallState.tryParse(data['call']) : CallState.tryParse(data);
    if (call != null) ConnectCustomerCallApi.callTenants[call.callId] = tenant;
    // Nhật ký tab "Cuộc gọi" (trên máy): ghi khi cuộc gọi kết thúc.
    final logged = call == null ? null : ConnectCallLogEntry.fromEnded(call, tenantCode: tenant);
    if (logged != null) unawaited(ConnectCallLog.instance.add(logged));
    for (final h in List.of(_handlers[event] ?? const <void Function(Map<String, dynamic>)>[])) {
      try {
        h(data);
      } catch (e) {
        debugPrint('[ConnectCall] handler $event failed: $e');
      }
    }
  }

  @override
  VoidCallback listen(String event, void Function(Map<String, dynamic> data) onData, {VoidCallback? onReconnected}) {
    _ensureSockets();
    final list = _handlers.putIfAbsent(event, () => []);
    list.add(onData);
    if (onReconnected != null) _reconnected.add(onReconnected);
    return () {
      list.remove(onData);
      if (onReconnected != null) _reconnected.remove(onReconnected);
    };
  }

  @override
  void reconnectNow() {
    for (final s in _sockets.values) {
      s.reconnect();
    }
  }

  @override
  VoidCallback holdInBackground() => () {};

  @override
  Future<bool> redirectIfForeign({String? callId, String? tenantCode}) async {
    final inWallet = {for (final w in _wallet) w.tenantCode};
    String? target;
    final code = (tenantCode ?? '').toLowerCase();
    if (code.isNotEmpty) {
      target = code;
    } else if (callId != null && callId.isNotEmpty) {
      target = ConnectCustomerCallApi.tenantOf(callId);
      if (target == null) {
        // Chưa biết cuộc gọi thuộc đâu (bấm Nghe trên CallKit): doanh nghiệp đang mở trước, rồi các doanh nghiệp khác.
        for (final t in [session.tenantCode, ...inWallet.where((t) => t != session.tenantCode)]) {
          final items = await connectApi.ringingOf(t);
          if (items.any((i) => i.call.callId == callId)) {
            target = t;
            break;
          }
        }
      }
    }
    if (target == null || target == session.tenantCode || !inWallet.contains(target)) return false;
    await switchTenant(target);
    return true;
  }

  @override
  void dispose() {
    _disposed = true;
    for (final s in _sockets.values) {
      s.dispose();
    }
    _sockets.clear();
    _handlers.clear();
    _reconnected.clear();
  }
}
