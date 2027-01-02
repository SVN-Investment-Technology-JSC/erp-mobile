import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../../domain/connect_account_models.dart';
import '../../domain/connect_models.dart';
import '../api/connect_api_client.dart';
import '../api/connect_http.dart';
import '../connect_services.dart';
import 'connect_account_gateway.dart';

/// Máy khách của phần CÀI ĐẶT phía khách (M1), cùng route với web W1 `account-settings-api.ts`:
///  - `account/*` (phiên TÀI KHOẢN qua [ConnectAccountGateway]; máy chủ W0);
///  - route theo DOANH NGHIỆP (thẻ `cx1` của [CustomerSession]; máy chủ W1): `me/privacy`, `PATCH me`, `chat/conversations/clear-all`,
///    `chat/conversations/:id/export.pdf`, `chat/storage`.
/// Lỗi: [ConnectApiException] (câu tiếng Việt của máy chủ ở `message`).
abstract class ConnectSettingsApi {
  // ---- tài khoản
  /// `PATCH account/me`: tên hiển thị, chức danh, ngôn ngữ; [fullName] họ tên đầy đủ và [dateOfBirth] `YYYY-MM-DD` (chỉ chính chủ xem, sai → 400).
  Future<ConnectAccountProfile> updateProfile({String? displayName, String? jobTitle, bool clearJobTitle = false, String? language, String? fullName, String? dateOfBirth});
  /// [postToFeed] false: không đăng "Đã cập nhật ảnh đại diện." lên Nhật ký (mặc định máy chủ đăng khi Nhật ký bật).
  Future<String?> uploadAvatar(Uint8List jpeg, {String fileName = 'avatar.jpg', bool postToFeed = true});
  Future<void> removeAvatar();
  Future<ConnectAccountProfile> changePhone({required String phone, required String password});
  Future<void> setPassword({required String newPassword, String? currentPassword});
  Future<ConnectAccountPrivacy> accountPrivacy();
  Future<ConnectAccountPrivacy> updateAccountPrivacy(Map<String, Object> patch);
  Future<ConnectAccountTerms> terms();
  Future<ConnectAccountTerms> acceptTerms(String version);
  Future<List<ConnectAccountSessionView>> sessions();
  Future<void> revokeSession(String id);
  Future<ConnectAccountLoginMethods> loginMethods();
  Future<void> deleteAccount({required String password, required String confirm});

  // ---- doanh nghiệp
  Future<ConnectPrivacyState> companyPrivacy(CustomerSession session);
  Future<ConnectPrivacyState> updateCompanyPrivacy(CustomerSession session, Map<String, Object> patch);
  Future<String> updateCompanyName(CustomerSession session, String displayName);
  Future<int> clearAll(CustomerSession session);
  Future<ConnectStorageSummary> storage(CustomerSession session, {int limit = 100});

  /// PDF một cuộc trò chuyện (đúng góc nhìn của khách). Trả bytes + tên tệp máy chủ đặt (`tro-chuyen-<tên>-<ngày>.pdf`).
  Future<({Uint8List bytes, String fileName})> exportPdf(CustomerSession session, String conversationId);
}

/// Chọn bản theo chế độ của [ConnectServices]; test gán [debugOverride].
class ConnectSettingsApis {
  ConnectSettingsApis._();
  static ConnectSettingsApi? debugOverride;
  static ApiConnectSettingsApi? _api;
  static final Expando<MockConnectSettingsApi> _mocks = Expando<MockConnectSettingsApi>();

  static ConnectSettingsApi get current {
    final o = debugOverride;
    if (o != null) return o;
    final services = ConnectServices.instance..ensureReady();
    final mock = services.mockBackend;
    if (mock != null) return _mocks[mock] ??= MockConnectSettingsApi();
    return _api ??= ApiConnectSettingsApi();
  }
}

const String _root = '/api/connect/v1';

class ApiConnectSettingsApi implements ConnectSettingsApi {
  ApiConnectSettingsApi({ConnectAccountGateway? gateway, ConnectApiClient Function(CustomerSession s)? clientFor, ConnectApiClient? accountClient})
    : _gateway = gateway,
      _clientFor = clientFor,
      _accountClient = accountClient;

  final ConnectAccountGateway? _gateway;
  final ConnectApiClient Function(CustomerSession s)? _clientFor;
  final ConnectApiClient? _accountClient;
  ConnectApiClient? _anon;

  ConnectAccountGateway get gateway => _gateway ?? ConnectAccountGateways.current;
  ConnectApiClient get _acc => _accountClient ?? (_anon ??= ConnectApiClient(access: const _NoAccess()));
  ConnectApiClient _company(CustomerSession s) => _clientFor?.call(s) ?? ConnectServices.instance.customerClientFor(s.tenantCode);

  /// Gọi `account/*` bằng thẻ tài khoản; 401 thì xin thẻ mới MỘT lần rồi gọi lại.
  Future<dynamic> _account(String method, String path, {Object? data}) async {
    final token = await gateway.accountToken();
    if (token == null) throw const ConnectApiException(status: 401, code: 'no-account', message: 'Chưa đăng nhập tài khoản.');
    try {
      return await _acc.withToken(method, '$_root/$path', token, data: data);
    } on ConnectApiException catch (e) {
      if (!e.unauthorized) rethrow;
      final fresh = await gateway.accountToken(forceRefresh: true);
      if (fresh == null || fresh == token) rethrow;
      return _acc.withToken(method, '$_root/$path', fresh, data: data is FormData ? data.clone() : data);
    }
  }

  Future<dynamic> _co(CustomerSession s, String method, String path, {Object? data, Map<String, dynamic>? query}) =>
      _company(s).call(method, '$_root/$path', data: data, query: query, session: s);

  @override
  Future<ConnectAccountProfile> updateProfile({String? displayName, String? jobTitle, bool clearJobTitle = false, String? language, String? fullName, String? dateOfBirth}) async =>
      ConnectAccountProfile.fromJson(await _account('PATCH', 'account/me', data: {
        'displayName': ?displayName,
        if (jobTitle != null || clearJobTitle) 'jobTitle': clearJobTitle ? null : jobTitle,
        'language': ?language,
        'fullName': ?fullName,
        'dateOfBirth': ?dateOfBirth,
      }));

  @override
  Future<String?> uploadAvatar(Uint8List jpeg, {String fileName = 'avatar.jpg', bool postToFeed = true}) async {
    final form = FormData.fromMap({
      'postToFeed': postToFeed ? 'true' : 'false',
      'file': MultipartFile.fromBytes(jpeg, filename: fileName, contentType: DioMediaType('image', 'jpeg')),
    });
    final j = asMap(await _account('POST', 'account/me/avatar', data: form));
    return str(j['avatarUrl']) ?? str(asMap(j['account'])['avatarUrl']);
  }

  @override
  Future<void> removeAvatar() async => _account('DELETE', 'account/me/avatar');

  @override
  Future<ConnectAccountProfile> changePhone({required String phone, required String password}) async =>
      ConnectAccountProfile.fromJson(await _account('PUT', 'account/me/phone', data: {'phone': phone, 'password': password}));

  @override
  Future<void> setPassword({required String newPassword, String? currentPassword}) async =>
      _account('PUT', 'account/password', data: {'newPassword': newPassword, 'currentPassword': ?currentPassword});

  @override
  Future<ConnectAccountPrivacy> accountPrivacy() async => _privacyOf(await _account('GET', 'account/privacy'));

  @override
  Future<ConnectAccountPrivacy> updateAccountPrivacy(Map<String, Object> patch) async => _privacyOf(await _account('PUT', 'account/privacy', data: patch));

  ConnectAccountPrivacy _privacyOf(Object? raw) {
    final j = asMap(raw);
    return ConnectAccountPrivacy.fromJson(j['privacy'] is Map ? j['privacy'] : j);
  }

  @override
  Future<ConnectAccountTerms> terms() async => ConnectAccountTerms.fromJson(await _account('GET', 'account/terms'));

  @override
  Future<ConnectAccountTerms> acceptTerms(String version) async => ConnectAccountTerms.fromJson(await _account('POST', 'account/terms/accept', data: {'version': version}));

  @override
  Future<List<ConnectAccountSessionView>> sessions() async => ConnectAccountSessionView.listFrom(await _account('GET', 'account/sessions'));

  @override
  Future<void> revokeSession(String id) async => _account('DELETE', 'account/sessions/${Uri.encodeComponent(id)}');

  @override
  Future<ConnectAccountLoginMethods> loginMethods() async => ConnectAccountLoginMethods.fromJson(await _account('GET', 'account/login-methods'));

  @override
  Future<void> deleteAccount({required String password, required String confirm}) async =>
      _account('POST', 'account/delete', data: {'password': password, 'confirm': confirm});

  @override
  Future<ConnectPrivacyState> companyPrivacy(CustomerSession session) async => ConnectPrivacyState.fromJson(await _co(session, 'GET', 'me/privacy'));

  @override
  Future<ConnectPrivacyState> updateCompanyPrivacy(CustomerSession session, Map<String, Object> patch) async =>
      ConnectPrivacyState.fromJson(await _co(session, 'PUT', 'me/privacy', data: patch));

  @override
  Future<String> updateCompanyName(CustomerSession session, String displayName) async {
    final j = asMap(await _co(session, 'PATCH', 'me', data: {'displayName': displayName}));
    return str(j['displayName']) ?? displayName;
  }

  @override
  Future<int> clearAll(CustomerSession session) async {
    final j = asMap(await _co(session, 'POST', 'chat/conversations/clear-all'));
    return j['count'] is num ? (j['count'] as num).toInt() : 0;
  }

  @override
  Future<ConnectStorageSummary> storage(CustomerSession session, {int limit = 100}) async =>
      ConnectStorageSummary.fromJson(await _co(session, 'GET', 'chat/storage', query: {'limit': limit}));

  @override
  Future<({Uint8List bytes, String fileName})> exportPdf(CustomerSession session, String conversationId) async {
    final client = _company(session);
    final path = '$_root/chat/conversations/${Uri.encodeComponent(conversationId)}/export.pdf';
    Future<Response<List<int>>> get(String token) => client.dio.get<List<int>>(
      path,
      options: Options(responseType: ResponseType.bytes, headers: {...ConnectApiClient.clientHeader, 'Authorization': 'Bearer $token'}),
    );
    Response<List<int>> r;
    try {
      r = await connectGuard(() => get(client.access.active?.accessToken ?? session.accessToken));
    } on ConnectApiException catch (e) {
      if (!e.unauthorized) rethrow;
      final fresh = await client.access.refresh(session);
      if (fresh == null) rethrow;
      r = await connectGuard(() => get(fresh.accessToken));
    }
    return (bytes: Uint8List.fromList(r.data ?? const []), fileName: connectFileNameFromDisposition(r.headers.value('content-disposition')) ?? 'tro-chuyen.pdf');
  }
}

/// Tên tệp từ `Content-Disposition` (`filename*=UTF-8''…` hoặc `filename="…"`); bỏ ký tự đường dẫn.
String? connectFileNameFromDisposition(String? header) {
  if (header == null || header.isEmpty) return null;
  final star = RegExp(r"filename\*\s*=\s*(?:UTF-8|utf-8)''([^;]+)").firstMatch(header);
  String? name;
  if (star != null) {
    try {
      name = Uri.decodeComponent(star.group(1)!.trim());
    } catch (_) {
      name = star.group(1)!.trim();
    }
  } else {
    final plain = RegExp(r'filename\s*=\s*"?([^";]+)"?').firstMatch(header);
    name = plain?.group(1)?.trim();
  }
  if (name == null || name.isEmpty) return null;
  name = name.replaceAll(RegExp(r'[\\/:*?"<>|]'), '-');
  return name.isEmpty ? null : name;
}

class _NoAccess implements ConnectSessionAccess {
  const _NoAccess();
  @override
  CustomerSession? get active => null;
  @override
  Future<CustomerSession?> refresh(CustomerSession expired) async => null;
}

/// Bản giả trong bộ nhớ (dev `connectUseMock` và test): ghi lại mọi lời gọi ở [calls].
class MockConnectSettingsApi implements ConnectSettingsApi {
  MockConnectSettingsApi({
    ConnectAccountProfile? profile,
    this.privacy = const ConnectAccountPrivacy(),
    this.autoDeleteAllowed = true,
    this.exportAllowed = true,
    this.ready = true,
    ConnectAccountTerms? terms,
    List<ConnectAccountSessionView>? sessions,
    this.methods = const ConnectAccountLoginMethods(password: true, qrPairing: true),
    this.storageSummary = const ConnectStorageSummary(),
    this.password = 'MatKhau@123',
  }) : profile = profile ?? const ConnectAccountProfile(id: 'acc-1', displayName: 'Nguyễn Hùng', jobTitle: 'Giám đốc mua hàng', phone: '+84903123456'),
       termsValue = terms ?? const ConnectAccountTerms(version: '2026-12-23', title: 'Thoả thuận ứng dụng ERP Connect', body: '1. Tài khoản…\n\n2. Doanh nghiệp…'),
       sessionsValue = sessions ??
           [
             const ConnectAccountSessionView(id: 's-1', platform: 'android', deviceLabel: 'Điện thoại này', current: true),
             const ConnectAccountSessionView(id: 's-2', platform: 'web', deviceLabel: 'Chrome trên Windows'),
           ];

  ConnectAccountProfile profile;
  ConnectAccountPrivacy privacy;
  bool autoDeleteAllowed;
  bool exportAllowed;
  bool ready;
  ConnectAccountTerms termsValue;
  List<ConnectAccountSessionView> sessionsValue;
  ConnectAccountLoginMethods methods;
  ConnectStorageSummary storageSummary;
  String password;
  final List<String> calls = [];

  /// Lỗi ném ở lời gọi kế tiếp (test lỗi máy chủ).
  ConnectApiException? failNext;

  void _hit(String call) {
    calls.add(call);
    final f = failNext;
    if (f != null) {
      failNext = null;
      throw f;
    }
  }

  @override
  Future<ConnectAccountProfile> updateProfile({String? displayName, String? jobTitle, bool clearJobTitle = false, String? language, String? fullName, String? dateOfBirth}) async {
    _hit('updateProfile');
    profile = ConnectAccountProfile(
      id: profile.id,
      displayName: displayName ?? profile.displayName,
      avatarUrl: profile.avatarUrl,
      jobTitle: clearJobTitle ? null : (jobTitle ?? profile.jobTitle),
      phone: profile.phone,
      language: language ?? profile.language,
      fullName: fullName ?? profile.fullName,
      dateOfBirth: dateOfBirth ?? profile.dateOfBirth,
    );
    return profile;
  }

  @override
  Future<String?> uploadAvatar(Uint8List jpeg, {String fileName = 'avatar.jpg', bool postToFeed = true}) async {
    _hit('uploadAvatar');
    lastAvatarPostToFeed = postToFeed;
    return null;
  }

  /// `postToFeed` của lần đổi ảnh đại diện gần nhất.
  bool? lastAvatarPostToFeed;

  @override
  Future<void> removeAvatar() async => _hit('removeAvatar');

  @override
  Future<ConnectAccountProfile> changePhone({required String phone, required String password}) async {
    _hit('changePhone');
    if (password != this.password) throw const ConnectApiException(status: 400, message: 'Mật khẩu không đúng.');
    profile = profile.copyWith(phone: phone);
    return profile;
  }

  @override
  Future<void> setPassword({required String newPassword, String? currentPassword}) async {
    _hit('setPassword');
    if (currentPassword != password) throw const ConnectApiException(status: 400, code: 'current_password_required', message: 'Mật khẩu hiện tại không đúng.');
    password = newPassword;
  }

  @override
  Future<ConnectAccountPrivacy> accountPrivacy() async {
    _hit('accountPrivacy');
    return privacy;
  }

  @override
  Future<ConnectAccountPrivacy> updateAccountPrivacy(Map<String, Object> patch) async {
    _hit('updateAccountPrivacy:${patch.keys.join(',')}');
    privacy = privacy.apply(patch);
    return privacy;
  }

  @override
  Future<ConnectAccountTerms> terms() async {
    _hit('terms');
    return termsValue;
  }

  @override
  Future<ConnectAccountTerms> acceptTerms(String version) async {
    _hit('acceptTerms');
    termsValue = ConnectAccountTerms(version: termsValue.version, title: termsValue.title, body: termsValue.body, acceptedVersion: version, acceptedAt: DateTime.now());
    return termsValue;
  }

  @override
  Future<List<ConnectAccountSessionView>> sessions() async {
    _hit('sessions');
    return sessionsValue;
  }

  @override
  Future<void> revokeSession(String id) async {
    _hit('revokeSession:$id');
    sessionsValue = [for (final s in sessionsValue) if (s.id != id) s];
  }

  @override
  Future<ConnectAccountLoginMethods> loginMethods() async {
    _hit('loginMethods');
    return methods;
  }

  @override
  Future<void> deleteAccount({required String password, required String confirm}) async {
    _hit('deleteAccount');
    if (password != this.password || !isConnectAccountDeleteConfirm(confirm)) throw const ConnectApiException(status: 400, message: 'Mật khẩu không đúng.');
  }

  @override
  Future<ConnectPrivacyState> companyPrivacy(CustomerSession session) async {
    _hit('companyPrivacy:${session.tenantCode}');
    return ConnectPrivacyState(privacy: privacy, autoDeleteAllowed: autoDeleteAllowed, exportAllowed: exportAllowed, ready: ready);
  }

  @override
  Future<ConnectPrivacyState> updateCompanyPrivacy(CustomerSession session, Map<String, Object> patch) async {
    _hit('updateCompanyPrivacy:${patch.keys.join(',')}');
    privacy = privacy.apply(patch);
    return ConnectPrivacyState(privacy: privacy, autoDeleteAllowed: autoDeleteAllowed, exportAllowed: exportAllowed, ready: ready);
  }

  @override
  Future<String> updateCompanyName(CustomerSession session, String displayName) async {
    _hit('updateCompanyName');
    return displayName;
  }

  @override
  Future<int> clearAll(CustomerSession session) async {
    _hit('clearAll:${session.tenantCode}');
    return 3;
  }

  @override
  Future<ConnectStorageSummary> storage(CustomerSession session, {int limit = 100}) async {
    _hit('storage:${session.tenantCode}');
    return storageSummary;
  }

  @override
  Future<({Uint8List bytes, String fileName})> exportPdf(CustomerSession session, String conversationId) async {
    _hit('exportPdf:$conversationId');
    return (bytes: Uint8List.fromList('%PDF-1.4'.codeUnits), fileName: 'tro-chuyen-$conversationId.pdf');
  }
}
