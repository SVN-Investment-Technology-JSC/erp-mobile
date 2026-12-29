import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../../core/config/app_environment.dart';
import '../../../core/realtime/realtime_service.dart';
import '../../call/domain/call_models.dart';
import '../../call/domain/call_source.dart';
import '../data/api/connect_http.dart';
import '../data/api/staff_connect_api.dart';
import '../data/connect_services.dart';
import '../domain/connect_partner.dart';
import 'connect_call_api.dart';

/// Sự kiện socket NHÂN VIÊN của cầu nối (`CONNECT_PARTNER_CALL_EVENT`): bản bọc `{type, data}` của `call.incoming` / `call.state` gửi tới mình (khách)
/// ở doanh nghiệp khác. Màn cuộc gọi nội bộ không nghe tên này nên không bao giờ đổ chuông nhầm.
const String kConnectPartnerCallEvent = 'connect.partner.call';

/// Đọc thân `connect.partner.call`: (`incoming`, CallIncoming) | (`state`, CallState) | null khi sai dạng.
({CallIncoming? incoming, CallState? state})? parseConnectPartnerCallSignal(Map<String, dynamic> data) {
  final type = data['type']?.toString();
  final inner = data['data'];
  if (inner is! Map) return null;
  final body = Map<String, dynamic>.from(inner);
  if (type == kCallIncomingEvent) {
    final incoming = CallIncoming.tryParse(body);
    return incoming == null ? null : (incoming: incoming, state: null);
  }
  if (type == kCallStateEvent) {
    final state = CallState.tryParse(body);
    return state == null ? null : (incoming: null, state: state);
  }
  return null;
}

/// Gửi REST cuộc gọi của cầu nối bằng phiên ERP (cookie + JWT nhân viên của [StaffConnectApi]); [path] tuyệt đối (`/api/realtime/v1/...`).
ConnectCallSend connectPartnerCallSender(Dio dio) => (tenant, method, path, {data}) => connectGuard(() async {
  final r = await dio.request<dynamic>(path, data: data, options: Options(method: method));
  return r.data;
});

/// NGUỒN CUỘC GỌI CẦU NỐI của phiên nhân viên (docs/connect-tai-khoan-erp.md): mỗi doanh nghiệp mình là khách bằng tài khoản ERP một [CallSource]
/// (mình = mã khách ở đó, REST `connect-partner/<mã-dn>/calls`, mốc đo đạc `.../events`). Sự kiện cuộc gọi đến từ socket ERP thường
/// (`connect.partner.call`); gặp mã khách chưa biết (vừa vào doanh nghiệp mới) thì tải lại danh sách rồi giao lại.
class ConnectPartnerCallSources extends CallExtraSources {
  ConnectPartnerCallSources({
    required this.repository,
    required ConnectCallSend send,
    VoidCallback Function(String event, void Function(Map<String, dynamic> data) onData, {VoidCallback? onReconnected})? listenRealtime,
    this.configTtl = const Duration(minutes: 5),
  }) : _send = send,
       _listen = listenRealtime ?? RealtimeService.instance.listen;

  /// Bản thật cho phiên nhân viên đang đăng nhập; null khi kênh khách tắt / chế độ giả lập.
  static CallExtraSources? forStaff() {
    if (!AppEnvironment.connectStaffEnabled || AppEnvironment.connectUseMock) return null;
    final services = ConnectServices.instance..ensureReady();
    return ConnectPartnerCallSources(repository: services.partner, send: connectPartnerCallSender(StaffConnectApi().dio));
  }

  final ConnectPartnerRepository repository;
  final ConnectCallSend _send;
  final VoidCallback Function(String event, void Function(Map<String, dynamic> data) onData, {VoidCallback? onReconnected}) _listen;
  final Duration configTtl;

  final Map<String, CallSource> _byTenant = {};
  final ValueNotifier<int> _revision = ValueNotifier<int>(0);
  Future<void>? _loading;
  DateTime? _configAt;
  bool _disposed = false;

  @override
  List<CallSource> get sources => List.unmodifiable(_byTenant.values);

  @override
  ValueListenable<int> get revision => _revision;

  CallSource _sourceFor(ConnectPartnerTenant t) {
    final old = _byTenant[t.tenantCode];
    if (old != null && old.me.toLowerCase() == t.customerId.toLowerCase()) return old;
    final api = ConnectCustomerCallApi.partner(tenantCode: t.tenantCode, send: _send);
    return CallSource(
      id: partnerCallSourceId(t.tenantCode),
      me: t.customerId,
      api: api,
      telemetry: api,
      customer: true,
      tenantCode: t.tenantCode,
      tenantName: t.tenantName,
    );
  }

  @override
  Future<void> load({bool force = false}) {
    final running = _loading;
    if (running != null) return running;
    final work = _load(force).whenComplete(() => _loading = null);
    _loading = work;
    return work;
  }

  Future<void> _load(bool force) async {
    List<ConnectPartnerTenant> tenants;
    try {
      tenants = await repository.tenants(force: force);
    } catch (e) {
      debugPrint('[PartnerCall] tenants failed: $e');
      return;
    }
    if (_disposed) return;
    final next = <String, CallSource>{
      for (final t in tenants)
        if (t.tenantCode.isNotEmpty && t.customerId.isNotEmpty) t.tenantCode: _sourceFor(t),
    };
    _byTenant
      ..clear()
      ..addAll(next);
    _revision.value++;
    final stale = _configAt == null || force || DateTime.now().difference(_configAt!) >= configTtl;
    if (stale || next.values.any((s) => s.config == null)) await _loadConfigs();
  }

  Future<void> _loadConfigs() async {
    _configAt = DateTime.now();
    final list = List<CallSource>.of(_byTenant.values);
    final configs = await Future.wait([for (final s in list) s.api.config().catchError((Object _) => null)]);
    if (_disposed) return;
    for (var i = 0; i < list.length; i++) {
      list[i].config = configs[i] ?? list[i].config;
    }
    _revision.value++;
  }

  @override
  VoidCallback listen({
    required void Function(CallSource source, CallIncoming incoming) onIncoming,
    required void Function(CallSource source, CallState state) onState,
    VoidCallback? onReconnected,
  }) {
    Future<void> deliver(({CallIncoming? incoming, CallState? state}) signal, {bool retried = false}) async {
      final call = signal.incoming?.call ?? signal.state!;
      final source = byCall(call);
      if (source == null) {
        // Mã khách chưa biết (vừa nhận lời mời / danh sách cũ): tải lại một lần rồi giao lại.
        if (retried || signal.incoming == null) return;
        await load(force: true);
        if (!_disposed) await deliver(signal, retried: true);
        return;
      }
      ConnectCustomerCallApi.callTenants[call.callId] = source.tenantCode;
      if (signal.incoming != null) {
        onIncoming(source, signal.incoming!);
      } else {
        onState(source, signal.state!);
      }
    }

    return _listen(kConnectPartnerCallEvent, (data) {
      final signal = parseConnectPartnerCallSignal(data);
      if (signal != null && !_disposed) unawaited(deliver(signal));
    }, onReconnected: onReconnected);
  }

  @override
  void dispose() {
    _disposed = true;
    _byTenant.clear();
  }
}
