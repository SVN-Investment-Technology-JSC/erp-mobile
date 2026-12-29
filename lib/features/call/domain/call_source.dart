import 'package:flutter/foundation.dart';

import 'call_api.dart';
import 'call_models.dart';
import 'call_telemetry.dart';

/// Id của nguồn cuộc gọi mặc định của phiên đang gắn (nhân viên: REST/socket ERP; khách: thẻ doanh nghiệp).
const String kCallHomeSourceId = 'home';

/// Id nguồn cuộc gọi của CẦU NỐI tài khoản ERP ở doanh nghiệp [tenantCode] (mình là khách ở đó).
String partnerCallSourceId(String tenantCode) => 'partner:${tenantCode.trim().toLowerCase()}';

/// NGUỒN CUỘC GỌI (backend) của MỘT cuộc gọi: mình là ai trong cuộc ([me]), gọi máy chủ nào ([api]), gửi mốc đo đạc về đâu ([telemetry]).
/// Bộ điều khiển cuộc gọi giữ một nguồn mặc định (phiên đang gắn: nội bộ hoặc khách) và đổi sang nguồn của từng cuộc khi cuộc đó bắt đầu
/// (gọi đi, có chuông, nhận từ thông báo) — vd. nhân viên công ty A là khách của doanh nghiệp B (cầu nối `connect-partner/<mã-dn>/calls`).
class CallSource {
  CallSource({
    required this.id,
    required this.me,
    required this.api,
    this.telemetry,
    this.customer = false,
    this.tenantCode = '',
    this.tenantName = '',
    this.config,
  });

  final String id;

  /// Mã của mình trong cuộc gọi (nhân viên: userId; khách / cầu nối: mã khách của mình ở doanh nghiệp đó).
  final String me;
  final CallApi api;
  final CallTelemetrySink? telemetry;

  /// Cuộc gọi phía KHÁCH (màn gọi / họp / cuộc gọi đến theo mẫu của khách).
  final bool customer;

  /// Doanh nghiệp của nguồn (cầu nối); rỗng với nguồn mặc định.
  final String tenantCode;
  final String tenantName;

  /// Cấu hình gọi của nguồn (bật/tắt, số người tối đa); null = chưa biết. Nguồn mặc định dùng cấu hình của bộ điều khiển.
  CallConfig? config;

  bool get isHome => id == kCallHomeSourceId;

  @override
  String toString() => 'CallSource($id, me: $me)';
}

/// Các nguồn cuộc gọi THÊM của phiên nhân viên (cầu nối tài khoản ERP: mỗi doanh nghiệp mình là khách một nguồn). Phân hệ connect dựng bản thật,
/// `CallService` nghe sự kiện, nhặt chuông và đổi nguồn theo từng cuộc.
abstract class CallExtraSources {
  /// Nguồn đang có (đã tải danh sách doanh nghiệp).
  List<CallSource> get sources;

  /// Đổi mỗi khi danh sách nguồn hoặc cấu hình của chúng đổi (nút gọi vẽ lại).
  ValueListenable<int> get revision;

  CallSource? byId(String id) {
    for (final s in sources) {
      if (s.id == id) return s;
    }
    return null;
  }

  CallSource? byTenant(String tenantCode) => byId(partnerCallSourceId(tenantCode));

  /// Nguồn có [userId] là "mình" trong [call] (sự kiện cầu nối không mang mã doanh nghiệp: tra theo mã khách của mình trong cuộc).
  CallSource? byCall(CallState call) {
    for (final s in sources) {
      if (call.statusOf(s.me) != null) return s;
    }
    final code = call.connect?.tenantCode ?? '';
    return code.isEmpty ? null : byTenant(code);
  }

  /// Tải (lại) danh sách nguồn. [force]: bỏ bộ nhớ đệm.
  Future<void> load({bool force = false});

  /// Nguồn của doanh nghiệp [tenantCode]; chưa có thì tải lại danh sách một lần.
  Future<CallSource?> ensureTenant(String tenantCode) async {
    final code = tenantCode.trim().toLowerCase();
    if (code.isEmpty) return null;
    final known = byTenant(code);
    if (known != null) return known;
    await load(force: true);
    return byTenant(code);
  }

  /// Nghe sự kiện cuộc gọi của mọi nguồn. [onReconnected]: socket nối lại (có thể đã lỡ chuông). Trả hàm huỷ.
  VoidCallback listen({
    required void Function(CallSource source, CallIncoming incoming) onIncoming,
    required void Function(CallSource source, CallState state) onState,
    VoidCallback? onReconnected,
  });

  void dispose() {}
}

/// Gửi mốc đo đạc về đúng nguồn của từng cuộc (nội bộ: `/api/realtime/v1/calls/:id/events`; cầu nối: `connect-partner/<mã-dn>/calls/:id/events`).
class CallSourceTelemetrySink implements CallTelemetrySink {
  CallSourceTelemetrySink(this.home);

  final CallTelemetrySink? home;
  final Map<String, CallTelemetrySink> _byCall = {};

  void route(String callId, CallTelemetrySink? sink) {
    if (callId.isEmpty || sink == null || identical(sink, home)) return;
    _byCall[callId] = sink;
    if (_byCall.length > 50) _byCall.remove(_byCall.keys.first);
  }

  CallTelemetrySink? sinkOf(String callId) => _byCall[callId] ?? home;

  @override
  Future<int?> post(String callId, Map<String, dynamic> body) => sinkOf(callId)?.post(callId, body) ?? Future<int?>.value(null);
}
