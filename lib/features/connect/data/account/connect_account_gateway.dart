import '../../../auth/presentation/providers/auth_provider.dart';
import '../../domain/connect_account_models.dart';
import '../../domain/connect_models.dart';
import '../api/connect_api_client.dart';
import '../api/connect_http.dart';
import '../api/connect_parsers.dart';
import '../connect_services.dart';

/// CỬA HẸP tới PHIÊN TÀI KHOẢN khách (đăng nhập số điện thoại + mật khẩu, thẻ `cid1`) cho vỏ khách và Cài đặt (phần M1).
///
/// Phần M0 giữ đăng nhập / đăng ký / nhận tài khoản / lưu phiên / mở khoá sinh trắc học; M1 KHÔNG đụng các phần đó mà chỉ gọi lớp này.
/// TODO(integrator M0): gán `ConnectAccountGateways.current = <bản của M0>` lúc khởi động (bản M0 đọc thẻ tài khoản từ kho phiên của M0,
/// tự làm mới bằng `identity/refresh`, lưu phiên doanh nghiệp vừa đổi được vào ví). Bản mặc định dưới đây ([IdentityAccountGateway])
/// dùng thẻ danh tính `cid1` sẵn có trong `AuthProvider.customerVerifiedIdentity` (cùng loại thẻ với phiên tài khoản theo W0).
abstract class ConnectAccountGateway {
  /// Máy đang có phiên TÀI KHOẢN (false: khách vãng lai chỉ có phiên doanh nghiệp vào bằng link/QR).
  bool get hasAccount;

  /// Thẻ tài khoản hiện tại (Bearer cho `account/*`); null khi chưa có. [forceRefresh]: thẻ vừa bị 401, làm mới rồi trả thẻ mới (null nếu
  /// không làm mới được — phiên tài khoản đã hết).
  Future<String?> accountToken({bool forceRefresh = false});

  /// GET `account/me`; null khi không có phiên tài khoản (hoặc hết hạn không làm mới được).
  Future<ConnectAccountMe?> me();

  /// GET `account/companies` (vùng "Công việc": mỗi dòng một doanh nghiệp, số chưa đọc, tin cuối). Rỗng khi không có tài khoản.
  Future<List<ConnectAccountCompany>> companies();

  /// POST `account/companies/:mã/token`: đổi phiên tài khoản lấy phiên DOANH NGHIỆP để mở chat của doanh nghiệp đó. Bản cài đặt tự cất
  /// phiên vào ví (`AuthProvider.addWalletSession`) nếu muốn; vỏ khách vẫn gọi `addWalletSession` sau khi nhận về (gọi lặp vô hại).
  Future<CustomerSession> exchange(String tenantCode);

  /// POST `account/logout` (lỗi bỏ qua). Vỏ khách gọi trước `AuthProvider.logout()`.
  Future<void> logout();

  /// Sau "Xoá tài khoản" thành công: dọn phiên tài khoản trên máy (vỏ khách gọi tiếp `AuthProvider.logout()`).
  Future<void> forget();
}

/// Điểm gắn bản cài đặt. Test gán bản giả; M0 gán bản thật.
class ConnectAccountGateways {
  ConnectAccountGateways._();
  static ConnectAccountGateway? _current;
  static ConnectAccountGateway get current => _current ??= IdentityAccountGateway();
  static set current(ConnectAccountGateway value) => _current = value;
  static void resetForTest() => _current = null;
}

/// Bản mặc định: thẻ danh tính `cid1` đã có trong `AuthProvider` (OTP cũ / bản M0 nếu M0 giữ cùng chỗ). Không làm mới thẻ (M0 làm).
class IdentityAccountGateway implements ConnectAccountGateway {
  IdentityAccountGateway({ConnectApiClient? client}) : _client = client;
  final ConnectApiClient? _client;
  ConnectApiClient? _anon;

  ConnectApiClient get _c => _client ?? (_anon ??= ConnectApiClient(access: const _NoAccess()));

  String? get _token {
    final t = AuthProvider.instance?.customerVerifiedIdentity?.accessToken;
    return (t == null || t.isEmpty) ? null : t;
  }

  @override
  bool get hasAccount => _token != null && ConnectServices.instance.mockBackend == null;

  @override
  Future<String?> accountToken({bool forceRefresh = false}) async => forceRefresh ? null : _token;

  @override
  Future<ConnectAccountMe?> me() async {
    final t = _token;
    if (t == null || !hasAccount) return null;
    try {
      final raw = await _c.withToken('GET', '/api/connect/v1/account/me', t);
      final j = asMap(raw);
      return j['account'] is Map ? ConnectAccountMe.fromJson(j) : null;
    } on ConnectApiException {
      return null;
    }
  }

  @override
  Future<List<ConnectAccountCompany>> companies() async {
    final t = _token;
    if (t == null || !hasAccount) return const [];
    return ConnectAccountCompany.listFrom(await _c.withToken('GET', '/api/connect/v1/account/companies', t));
  }

  @override
  Future<CustomerSession> exchange(String tenantCode) async {
    final t = _token;
    if (t == null) throw const ConnectApiException(status: 401, code: 'no-account');
    return parseSessionResponse(await _c.withToken('POST', '/api/connect/v1/account/companies/${Uri.encodeComponent(tenantCode)}/token', t));
  }

  @override
  Future<void> logout() async {
    final t = _token;
    if (t == null) return;
    try {
      await _c.withToken('POST', '/api/connect/v1/account/logout', t);
    } catch (_) {}
  }

  @override
  Future<void> forget() async {}
}

class _NoAccess implements ConnectSessionAccess {
  const _NoAccess();
  @override
  CustomerSession? get active => null;
  @override
  Future<CustomerSession?> refresh(CustomerSession expired) async => null;
}
