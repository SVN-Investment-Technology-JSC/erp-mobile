import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'call_push_logic.dart';

/// CUỘC GỌI PHÍA KHÁCH CỦA DOANH NGHIỆP KHÁC (tài khoản ERP làm khách qua cầu nối `partner/<mã-dn>`, docs/connect-tai-khoan-erp.md 3.3, 3.4b).
/// Doanh nghiệp B đổ chuông cho thiết bị đăng ký FCM qua cầu nối (`connect.call.incoming`, có `tenantCode` = B). App nhân viên nghe được cuộc gọi
/// này như cuộc gọi nội bộ: bộ điều khiển cuộc gọi đổi sang nguồn cầu nối (`connect-partner/<mã-dn>/calls`) theo từng cuộc. Thông báo cuộc gọi đến
/// mang mã doanh nghiệp để Nghe / Từ chối đi đúng nguồn.
///
/// Danh sách doanh nghiệp mình là khách (mã → tên) lưu ở SharedPreferences [kPartnerCallTenantsKey] để isolate nền (Dart: Từ chối ở thông báo khi
/// app đã tắt) và tầng native Android (`flutter.connect_partner_call_tenants_v1` trong FlutterSharedPreferences: nhường gói cho Dart) / iOS
/// (`UserDefaults`: máy chủ không gửi VoIP cho phiên cầu nối) cùng đọc được khi app đã tắt.

/// Khoá SharedPreferences: JSON `{ "<mã-dn>": "<tên doanh nghiệp>" }`.
const String kPartnerCallTenantsKey = 'connect_partner_call_tenants_v1';

Map<String, String> parsePartnerCallTenants(String? raw) {
  if (raw == null || raw.trim().isEmpty) return const {};
  try {
    final decoded = jsonDecode(raw);
    if (decoded is! Map) return const {};
    return {
      for (final e in decoded.entries)
        if (e.key.toString().trim().isNotEmpty) e.key.toString().trim().toLowerCase(): (e.value ?? '').toString(),
    };
  } catch (_) {
    return const {};
  }
}

String _text(Map<String, dynamic> data, String key) => (data[key] ?? '').toString().trim();

bool _isConnectCallType(Map<String, dynamic> data) {
  final type = _text(data, 'type');
  return type == kConnectCallPushIncomingType || type == kConnectCallPushCancelledType;
}

/// Gói `connect.call.*` của một doanh nghiệp trong [tenants] (mình là khách bằng tài khoản ERP).
bool isPartnerCallPushFor(Map<String, dynamic>? data, Map<String, String> tenants) {
  if (data == null || !_isConnectCallType(data)) return false;
  return isPartnerCallTenant(_text(data, 'tenantCode'), tenants);
}

/// [tenantCode] là doanh nghiệp mình là khách bằng tài khoản ERP.
bool isPartnerCallTenant(String tenantCode, Map<String, String> tenants) {
  final code = tenantCode.trim().toLowerCase();
  return code.isNotEmpty && tenants.containsKey(code);
}

/// Gốc REST cuộc gọi phía khách qua cầu nối (realtime-api, phiên ERP; `connectPartnerCallRestRoot` của web): cùng hậu tố với `/api/connect/v1/calls`.
String connectPartnerCallRoot(String tenantCode) => '/api/realtime/v1/connect-partner/${Uri.encodeComponent(tenantCode.trim().toLowerCase())}/calls';

/// Danh sách doanh nghiệp mình là khách (tài khoản ERP), dùng chung mọi isolate.
class PartnerCallTenantsStore {
  PartnerCallTenantsStore._();

  /// [reload]: đọc lại từ đĩa (isolate nền thấy thay đổi của isolate chính).
  static Future<Map<String, String>> read({bool reload = false}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (reload) await prefs.reload();
      return parsePartnerCallTenants(prefs.getString(kPartnerCallTenantsKey));
    } catch (_) {
      return const {};
    }
  }

  /// Thêm / cập nhật doanh nghiệp (tên rỗng thì giữ tên cũ).
  static Future<void> remember(Map<String, String> tenants) async {
    if (tenants.isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final next = Map<String, String>.of(parsePartnerCallTenants(prefs.getString(kPartnerCallTenantsKey)));
      tenants.forEach((code, name) {
        final c = code.trim().toLowerCase();
        if (c.isEmpty) return;
        next[c] = name.trim().isEmpty ? (next[c] ?? '') : name.trim();
      });
      await prefs.setString(kPartnerCallTenantsKey, jsonEncode(next));
    } catch (_) {}
  }

  /// Đăng xuất ERP: không còn là khách qua cầu nối trên máy này.
  static Future<void> clear() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(kPartnerCallTenantsKey);
    } catch (_) {}
  }
}
