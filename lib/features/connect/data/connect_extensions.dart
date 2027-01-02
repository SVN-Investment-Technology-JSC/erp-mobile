import 'package:flutter/foundation.dart';

import '../../../core/config/app_environment.dart';
import 'api/connect_http.dart';
import 'api/staff_connect_api.dart';
import 'connect_services.dart';

/// Phần MỞ RỘNG của ERP Connect bật theo công ty (`capabilities.sales` / `capabilities.work`, Super admin › Hạn mức & tính năng, mặc định TẮT;
/// web `ConnectFeatureFlags`). Connect trước hết là app chat; phần mở rộng tắt thì app ẩn hết lối vào:
/// - [work] (Nghiệp vụ): "⚡ Biến thành…" (mục menu của tin, chip gợi ý dưới tin), Hub "Liên kết từ chat", thẻ phiếu sự cố / công việc chỉ còn tĩnh;
/// - [sales] (Bán hàng): hồ sơ CRM, bảng đơn, khuyến mãi, "#" gắn chứng từ, thẻ đơn / hợp đồng chỉ còn tĩnh.
/// Vắng trường = máy chủ cũ (các phần đó vẫn có) → BẬT; máy chủ mới luôn gửi đủ. Chưa hỏi xong / lỗi mạng chưa có kết quả → tắt.
@immutable
class ConnectExtensionFlags {
  const ConnectExtensionFlags({required this.sales, required this.work});

  static const ConnectExtensionFlags off = ConnectExtensionFlags(sales: false, work: false);

  final bool sales;
  final bool work;

  factory ConnectExtensionFlags.fromCapabilities(Object? raw) {
    final j = asMap(raw);
    return ConnectExtensionFlags(sales: j['sales'] != false, work: j['work'] != false);
  }

  /// Phần sở hữu một nguồn thẻ ERP (`crm.*` → Bán hàng; `maintenance.*`, `workspace.*`… → Nghiệp vụ), như web `erpCardFeature`.
  bool allowsCard(String source) => source.startsWith('crm.') ? sales : work;

  @override
  bool operator ==(Object other) => other is ConnectExtensionFlags && other.sales == sales && other.work == work;

  @override
  int get hashCode => Object.hash(sales, work);
}

/// Đọc + nhớ [ConnectExtensionFlags] của công ty đang đăng nhập (phía NHÂN VIÊN, `GET /api/platform/v1/connect/capabilities`).
class ConnectExtensions {
  ConnectExtensions._();

  static const Duration ttl = Duration(seconds: 60);

  /// Cờ đã biết (đồng bộ, dùng khi vẽ); null = chưa hỏi xong (coi như tắt).
  static final ValueNotifier<ConnectExtensionFlags?> current = ValueNotifier<ConnectExtensionFlags?>(null);

  static DateTime? _at;
  static Future<ConnectExtensionFlags>? _pending;

  /// Thay lời gọi `GET capabilities` (test).
  @visibleForTesting
  static Future<dynamic> Function()? debugCapabilities;

  @visibleForTesting
  static void reset() {
    _at = null;
    _pending = null;
    debugCapabilities = null;
    current.value = null;
  }

  /// Cờ đang dùng (đồng bộ); chưa biết = tắt.
  static ConnectExtensionFlags get known => current.value ?? ConnectExtensionFlags.off;

  static Future<ConnectExtensionFlags> flags({bool force = false}) {
    final at = _at;
    final pending = _pending;
    if (!force && pending != null && at != null && DateTime.now().difference(at) < ttl) return pending;
    _at = DateTime.now();
    return _pending = _fetch().then((f) {
      current.value = f;
      return f;
    }, onError: (Object _) {
      // Lỗi mạng: giữ cờ cũ (chưa có thì tắt), hỏi lại lần sau.
      _at = null;
      return known;
    });
  }

  static Future<ConnectExtensionFlags> _fetch() async {
    final fetch = debugCapabilities;
    if (fetch != null) return ConnectExtensionFlags.fromCapabilities(await fetch());
    final mock = ConnectServices.instance.mockBackend;
    if (mock != null || AppEnvironment.connectUseMock) return mock?.extensions ?? ConnectExtensionFlags.off;
    return ConnectExtensionFlags.fromCapabilities(await StaffConnectApi().call('GET', 'capabilities'));
  }
}
