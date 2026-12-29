import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'call_push_logic.dart';

/// CUỘC GỌI PHÍA KHÁCH CỦA DOANH NGHIỆP KHÁC (tài khoản ERP làm khách qua cầu nối `partner/<mã-dn>`, docs/connect-tai-khoan-erp.md 3.3, 3.4b).
/// Doanh nghiệp B đổ chuông cho thiết bị đăng ký FCM qua cầu nối (`connect.call.incoming`, có `tenantCode` = B), nhưng app nhân viên CHƯA nghe được
/// cuộc gọi phía khách (bộ điều khiển cuộc gọi chỉ giữ phiên nhân viên): bấm Nghe sẽ không vào được. Vì vậy KHÔNG bật màn nghe máy (full-screen,
/// CallKit, chuông lặp) mà hiện thông báo THƯỜNG `<tên> (<công ty>) đang gọi, nghe trên web hoặc máy tính`; bấm thì mở đúng hội thoại cầu nối.
///
/// Danh sách doanh nghiệp mình là khách (mã → tên) lưu ở SharedPreferences [kPartnerCallTenantsKey] để isolate nền (Dart) và tầng native Android
/// (`flutter.connect_partner_call_tenants_v1` trong FlutterSharedPreferences) / iOS (`UserDefaults`) cùng đọc được khi app đã tắt.

/// Khoá SharedPreferences: JSON `{ "<mã-dn>": "<tên doanh nghiệp>" }`.
const String kPartnerCallTenantsKey = 'connect_partner_call_tenants_v1';

/// Loại gói của thông báo thường (payload khi bấm): đi đường mở hội thoại cầu nối như `connect.message` (không phải `connect.call.*`).
const String kPartnerCallNoticeType = 'connect.partner.call';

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
  final code = _text(data, 'tenantCode').toLowerCase();
  return code.isNotEmpty && tenants.containsKey(code);
}

/// Mã thông báo ổn định theo cuộc gọi (cùng giá trị ở mọi isolate: không dùng `String.hashCode`).
int partnerCallNotificationId(String callId) {
  var h = 0x811c9dc5;
  for (final c in callId.codeUnits) {
    h = ((h ^ c) * 0x01000193) & 0x7fffffff;
  }
  return 74000000 + (h % 1000000);
}

/// Chữ của thông báo thường.
String partnerCallNoticeText(String fromName, String businessName) {
  final who = fromName.trim().isEmpty ? 'Nhân viên' : fromName.trim();
  final where = businessName.trim();
  return where.isEmpty ? '$who đang gọi, nghe trên web hoặc máy tính' : '$who ($where) đang gọi, nghe trên web hoặc máy tính';
}

/// Thông báo thường thay cho màn nghe máy.
class PartnerCallNotice {
  const PartnerCallNotice({required this.callId, required this.tenantCode, required this.conversationId, required this.body});
  final String callId;
  final String tenantCode;
  final String conversationId;
  final String body;

  String get title => 'Cuộc gọi đến';
  int get id => partnerCallNotificationId(callId);

  /// Payload khi bấm: mở hội thoại cầu nối (`ConnectLink.fromPushData` → `ConnectPartnerTarget.open`).
  Map<String, String> get payload => {'type': kPartnerCallNoticeType, 'module': 'connect', 'tenantCode': tenantCode, 'conversationId': conversationId, 'callId': callId};
}

/// Thông báo của gói đổ chuông [data] nếu là cuộc gọi phía khách ở doanh nghiệp trong [tenants]; null khi không phải. [assumePartner]: app đang mở
/// ở phiên nhân viên (mọi gói `connect.call.*` tới phiên nhân viên đều đi qua cầu nối) dù danh sách chưa kịp lưu doanh nghiệp đó.
PartnerCallNotice? partnerCallNoticeOf(Map<String, dynamic>? data, Map<String, String> tenants, {bool assumePartner = false}) {
  if (data == null || _text(data, 'type') != kConnectCallPushIncomingType) return null;
  if (!assumePartner && !isPartnerCallPushFor(data, tenants)) return null;
  final callId = _text(data, 'callId');
  final code = _text(data, 'tenantCode').toLowerCase();
  if (callId.isEmpty || code.isEmpty) return null;
  final business = _text(data, 'businessName').isNotEmpty ? _text(data, 'businessName') : (tenants[code] ?? '');
  return PartnerCallNotice(callId: callId, tenantCode: code, conversationId: _text(data, 'conversationId'), body: partnerCallNoticeText(_text(data, 'fromName'), business));
}

/// Nơi hiện / gỡ thông báo thường (bản giả khi thử nghiệm).
abstract class PartnerCallPresenter {
  Future<void> show(PartnerCallNotice notice);
  Future<void> cancel(String callId);
}

/// Xử lý gói cuộc gọi phía khách của doanh nghiệp khác: đổ chuông → thông báo thường; huỷ chuông → gỡ thông báo đó. Trả `true` khi đã nhận gói (người
/// gọi KHÔNG được đổ chuông / bật màn nghe máy nữa).
Future<bool> handlePartnerCallPush(Map<String, dynamic> data, {required Map<String, String> tenants, required PartnerCallPresenter presenter, bool assumePartner = false}) async {
  if (!_isConnectCallType(data)) return false;
  if (!assumePartner && !isPartnerCallPushFor(data, tenants)) return false;
  if (_text(data, 'type') == kConnectCallPushCancelledType) {
    final callId = _text(data, 'callId');
    if (callId.isNotEmpty) await presenter.cancel(callId);
    return true;
  }
  final notice = partnerCallNoticeOf(data, tenants, assumePartner: assumePartner);
  if (notice != null) await presenter.show(notice);
  return true;
}

/// Bấm thông báo của hệ thống (iOS hiện chữ của máy chủ cho gói `connect.call.incoming`) ở doanh nghiệp mình là khách: đổi thành gói mở hội thoại
/// cầu nối; null khi không phải.
Map<String, dynamic>? partnerCallTapRedirect(Map<String, dynamic> data, Map<String, String> tenants) {
  if (!isPartnerCallPushFor(data, tenants)) return null;
  if (_text(data, 'conversationId').isEmpty) return null;
  return {...data, 'type': kPartnerCallNoticeType, 'tenantCode': _text(data, 'tenantCode').toLowerCase()};
}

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
