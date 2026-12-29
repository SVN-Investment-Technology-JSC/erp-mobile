import 'package:flutter/foundation.dart';

import '../../../core/config/app_environment.dart';
import '../../auth/presentation/providers/auth_provider.dart';
import '../data/api/connect_http.dart';
import '../data/api/staff_connect_api.dart';
import '../data/connect_services.dart';
import '../personal/data/personal_space_controller.dart';
import '../personal/domain/personal_models.dart';
import 'connect_goi_hop.dart';

/// Gửi một lời gọi REST (thay được khi test): [path] tuyệt đối với khách (`/api/connect/v1/...`), tương đối `.../connect/` với nhân viên.
typedef ConnectGoiHopSend = Future<dynamic> Function(String method, String path, {Object? data, Map<String, dynamic>? query});

/// Câu lỗi tiếng Việt của máy chủ (hoặc [fallback]).
String connectGoiHopError(Object error, String fallback) {
  if (error is ConnectApiException) {
    final m = error.message?.trim() ?? '';
    if (m.isNotEmpty) return m;
    if (error.network) return 'Chưa kết nối máy chủ, vui lòng kiểm tra mạng rồi thử lại.';
  }
  return fallback;
}

/// Phía KHÁCH (`/api/connect/v1`, thẻ của MỘT doanh nghiệp): họp online, thiết bị mặc định, người mời thêm được vào cuộc gọi.
class ConnectCustomerGoiHopApi {
  ConnectCustomerGoiHopApi({required this.tenantCode, required this.send});

  final String tenantCode;
  final ConnectGoiHopSend send;

  static const String _root = '/api/connect/v1';

  /// Nút nào hiện ("Họp ngay", "Lên lịch họp", gọi nhóm, "Thêm người"). Lỗi / máy chủ cũ → tắt hết (không ném).
  Future<ConnectMeetingConfig> config() async {
    try {
      return ConnectMeetingConfig.fromJson(await send('GET', '$_root/meetings/config'));
    } catch (e) {
      debugPrint('[ConnectMeet] config failed: $e');
      return ConnectMeetingConfig.off;
    }
  }

  /// Cuộc họp (của một hội thoại nếu có [conversationId]): sắp/đang diễn ra trước, rồi đã kết thúc trong 7 ngày.
  Future<List<ConnectMeetingView>> list({String? conversationId}) async =>
      ConnectMeetingView.listOf(await send('GET', '$_root/meetings', query: {'conversationId': ?conversationId}));

  /// Tạo cuộc họp: [scheduledAt] null = "📹 Họp ngay".
  Future<ConnectMeetingView> create({required String conversationId, String? title, String? description, DateTime? scheduledAt, int? durationMinutes}) async {
    final m = ConnectMeetingView.tryParse(await send('POST', '$_root/meetings', data: {
      'conversationId': conversationId,
      if ((title ?? '').trim().isNotEmpty) 'title': title!.trim(),
      if ((description ?? '').trim().isNotEmpty) 'description': description!.trim(),
      'scheduledAt': scheduledAt?.toUtc().toIso8601String(),
      'durationMinutes': ?durationMinutes,
    }));
    if (m == null) throw const ConnectApiException(message: 'Chưa tạo được cuộc họp.');
    return m;
  }

  Future<ConnectMeetingView> get(String id) async {
    final m = ConnectMeetingView.tryParse(await send('GET', '$_root/meetings/${Uri.encodeComponent(id)}'));
    if (m == null) throw const ConnectApiException(status: 404, message: 'Không tìm thấy cuộc họp.');
    return m;
  }

  Future<ConnectMeetingView?> cancel(String id) async => ConnectMeetingView.tryParse(await send('POST', '$_root/meetings/${Uri.encodeComponent(id)}/cancel', data: const <String, dynamic>{}));

  /// Thiết bị mặc định ("Nhận cuộc gọi đến", micro, camera, loa ngoài, lọc ồn); lỗi → mặc định.
  Future<ConnectCustomerCallPrefs> prefs() async {
    try {
      return ConnectCustomerCallPrefs.fromJson(await send('GET', '$_root/me/call-prefs'));
    } catch (e) {
      debugPrint('[ConnectMeet] prefs failed: $e');
      return const ConnectCustomerCallPrefs();
    }
  }

  /// Lưu một phần thiết bị mặc định; trả bản máy chủ đã lưu (ném khi lỗi).
  Future<ConnectCustomerCallPrefs> savePrefs(Map<String, bool> patch) async => ConnectCustomerCallPrefs.fromJson(await send('PUT', '$_root/me/call-prefs', data: patch));

  /// Người mời thêm được vào cuộc gọi của hội thoại (chỉ người của chính hội thoại; `subtitle` luôn null). Lỗi → tắt.
  Future<ConnectCallCandidates> candidates(String conversationId) async {
    try {
      return ConnectCallCandidates.fromJson(await send('GET', '$_root/chat/conversations/${Uri.encodeComponent(conversationId)}/call-candidates'));
    } catch (e) {
      debugPrint('[ConnectMeet] candidates failed: $e');
      return const ConnectCallCandidates();
    }
  }
}

/// Phía NHÂN VIÊN (`/api/platform/v1/connect`, JWT/cookie của ERP): cài đặt cuộc gọi, người mời thêm, lịch sử gọi, họp online với khách.
class ConnectStaffGoiHopApi {
  ConnectStaffGoiHopApi({required this.send});

  final ConnectGoiHopSend send;

  String _conv(String id) => 'chat/conversations/${Uri.encodeComponent(id)}';

  Future<ConnectCallSettings> settings() async => ConnectCallSettings.fromJson(await send('GET', 'call-settings'));

  Future<ConnectCallSettings> saveSettings(Map<String, Object> patch) async => ConnectCallSettings.fromJson(await send('PUT', 'call-settings', data: patch));

  /// Cài đặt hoặc mặc định khi không đọc được (máy chủ cũ / không có quyền).
  Future<ConnectCallSettings?> trySettings() async {
    try {
      return await settings();
    } catch (e) {
      debugPrint('[ConnectMeet] staff settings failed: $e');
      return null;
    }
  }

  /// Khách + thành viên nhân viên của hội thoại; [query] từ 2 ký tự tìm thêm nhân viên đang hoạt động của công ty.
  Future<ConnectCallCandidates> candidates(String conversationId, {String? query}) async {
    final q = query?.trim() ?? '';
    return ConnectCallCandidates.fromJson(await send('GET', '${_conv(conversationId)}/call-candidates', query: q.length >= 2 ? {'q': q} : null));
  }

  Future<ConnectCallLogPage> callsOfCustomer(String customerId, {String? before, int limit = 10}) async =>
      ConnectCallLogPage.fromJson(await send('GET', 'customers/${Uri.encodeComponent(customerId)}/calls', query: {'before': ?before, 'limit': limit}));

  Future<ConnectCallLogPage> callsOfConversation(String conversationId, {String? before, int limit = 10}) async =>
      ConnectCallLogPage.fromJson(await send('GET', '${_conv(conversationId)}/calls', query: {'before': ?before, 'limit': limit}));

  Future<List<ConnectMeetingView>> meetings(String conversationId) async => ConnectMeetingView.listOf(await send('GET', '${_conv(conversationId)}/meetings'));

  Future<ConnectMeetingView> createMeeting(String conversationId, {String? title, String? description, DateTime? scheduledAt, int? durationMinutes, List<String> staffUserIds = const []}) async {
    final m = ConnectMeetingView.tryParse(await send('POST', '${_conv(conversationId)}/meetings', data: {
      if ((title ?? '').trim().isNotEmpty) 'title': title!.trim(),
      if ((description ?? '').trim().isNotEmpty) 'description': description!.trim(),
      'scheduledAt': scheduledAt?.toUtc().toIso8601String(),
      'durationMinutes': ?durationMinutes,
      if (staffUserIds.isNotEmpty) 'staffUserIds': staffUserIds,
    }));
    if (m == null) throw const ConnectApiException(message: 'Chưa tạo được cuộc họp.');
    return m;
  }

  Future<ConnectMeetingView> meeting(String id) async {
    final m = ConnectMeetingView.tryParse(await send('GET', 'meetings/${Uri.encodeComponent(id)}'));
    if (m == null) throw const ConnectApiException(status: 404, message: 'Không tìm thấy cuộc họp.');
    return m;
  }

  Future<ConnectMeetingView?> cancelMeeting(String id) async => ConnectMeetingView.tryParse(await send('POST', 'meetings/${Uri.encodeComponent(id)}/cancel', data: const <String, dynamic>{}));
}

/// Chỗ lấy cổng gọi/họp của Connect (thay được khi test). Chế độ giả lập (`connectUseMock`) không có máy chủ thật: trả null, giao diện ẩn nút.
class ConnectGoiHop {
  ConnectGoiHop._();

  /// Thay khi test.
  static ConnectCustomerGoiHopApi Function(String tenantCode)? customerOverride;
  static ConnectStaffGoiHopApi? staffOverride;

  static final Map<String, ConnectCustomerGoiHopApi> _customers = {};
  static ConnectStaffGoiHopApi? _staff;

  static bool get _real => AppEnvironment.connectStaffEnabled && !AppEnvironment.connectUseMock;

  /// Cổng của KHÁCH cho doanh nghiệp [tenantCode] (mặc định doanh nghiệp đang mở).
  static ConnectCustomerGoiHopApi? customer([String? tenantCode]) {
    final code = (tenantCode ?? AuthProvider.instance?.customerSession?.tenantCode ?? '').toLowerCase();
    if (code.isEmpty) return null;
    final override = customerOverride;
    if (override != null) return override(code);
    // Phiên NHÂN VIÊN: doanh nghiệp [code] là nơi mình là khách bằng tài khoản ERP (cầu nối `partner/<mã-dn>/...`, bằng phiên ERP).
    final auth = AuthProvider.instance;
    if (auth != null && !auth.isCustomerSession && auth.isLoggedIn) return partner(code);
    if (!_real) return null;
    // Vùng CÁ NHÂN (`ca-nhan`): cổng gọi/họp (người mời thêm, "Nhận cuộc gọi đến") gửi bằng thẻ cá nhân, không phải thẻ doanh nghiệp.
    if (code == kPersonalTenantCode) {
      final personal = PersonalSpaceController.instance;
      if (personal == null) return null;
      return _customers[code] ??= ConnectCustomerGoiHopApi(tenantCode: code, send: personal.goiHopSend);
    }
    return _customers[code] ??= ConnectCustomerGoiHopApi(
      tenantCode: code,
      send: (method, path, {data, query}) => (ConnectServices.instance..ensureReady()).customerClientFor(code).call(method, path, data: data, query: query),
    );
  }

  /// Cổng phía KHÁCH của doanh nghiệp [tenantCode] qua CẦU NỐI tài khoản ERP (nhân viên là khách ở đó): cùng đường `/api/connect/v1/<đường>` nhưng gửi
  /// `partner/<mã-dn>/<đường>` bằng phiên ERP (họp online, thiết bị mặc định, người mời thêm). Đường ngoài danh sách cầu nối bị chặn trước.
  static ConnectCustomerGoiHopApi? partner(String tenantCode) {
    final code = tenantCode.trim().toLowerCase();
    if (code.isEmpty) return null;
    final override = partnerOverride;
    if (override != null) return override(code);
    if (!_real) return null;
    return _partners[code] ??= ConnectCustomerGoiHopApi(
      tenantCode: code,
      send: (method, path, {data, query}) =>
          (ConnectServices.instance..ensureReady()).partner.call(code, method, path.replaceFirst(RegExp(r'^/api/connect/v1/'), ''), data: data, query: query),
    );
  }

  /// Thay khi test.
  static ConnectCustomerGoiHopApi Function(String tenantCode)? partnerOverride;
  static final Map<String, ConnectCustomerGoiHopApi> _partners = {};

  /// Cổng của NHÂN VIÊN.
  static ConnectStaffGoiHopApi? staff() {
    final override = staffOverride;
    if (override != null) return override;
    if (!_real) return null;
    return _staff ??= () {
      final api = StaffConnectApi();
      return ConnectStaffGoiHopApi(send: (method, path, {data, query}) => api.call(method, path, data: data, query: query));
    }();
  }

  /// Cấu hình họp/gọi nhóm của khách, nhớ theo doanh nghiệp trong lần chạy app (đổi ở web thì 5 phút sau app thấy).
  static final Map<String, ({ConnectMeetingConfig config, DateTime at})> _configs = {};

  static Future<ConnectMeetingConfig> customerConfig(String tenantCode) async {
    final code = tenantCode.toLowerCase();
    final cached = _configs[code];
    if (cached != null && DateTime.now().difference(cached.at) < const Duration(minutes: 5)) return cached.config;
    final api = customer(code);
    if (api == null) return ConnectMeetingConfig.off;
    final config = await api.config();
    _configs[code] = (config: config, at: DateTime.now());
    return config;
  }

  /// Cài đặt cuộc gọi của công ty (nhân viên), nhớ 5 phút.
  static ({ConnectCallSettings? settings, DateTime at})? _staffSettings;

  static Future<ConnectCallSettings?> staffSettings() async {
    final cached = _staffSettings;
    if (cached != null && DateTime.now().difference(cached.at) < const Duration(minutes: 5)) return cached.settings;
    final api = staff();
    if (api == null) return null;
    final s = await api.trySettings();
    _staffSettings = (settings: s, at: DateTime.now());
    return s;
  }

  @visibleForTesting
  static void reset() {
    customerOverride = null;
    staffOverride = null;
    partnerOverride = null;
    _partners.clear();
    _customers.clear();
    _staff = null;
    _configs.clear();
    _staffSettings = null;
  }

  /// Nhớ lại cài đặt vừa lưu (màn cài đặt).
  static void rememberStaffSettings(ConnectCallSettings s) => _staffSettings = (settings: s, at: DateTime.now());
}
