import 'connect_models.dart';

/// Đăng nhập KHÁCH bằng số điện thoại + mật khẩu (hợp đồng `connect-contracts.ts`, mục "Đăng nhập khách bằng số điện thoại + mật khẩu").
/// Mật khẩu là của TỪNG tài khoản khách trong TỪNG doanh nghiệp; quên mật khẩu thì nhân viên gửi "link vào lại", khách mở link
/// (phiên mới) rồi đặt mật khẩu mới không cần mật khẩu cũ.

const int kConnectPasswordMinLength = 8;
const int kConnectPasswordMaxLength = 128;

/// Ô "Tên đăng nhập" chung: nhận ra số điện thoại của KHÁCH (không có '@', 9–15 chữ số, cho phép +, dấu cách, chấm, gạch, ngoặc).
/// Cùng luật với `looksLikeCustomerPhone` của máy chủ.
bool looksLikeCustomerPhone(String input) {
  final value = input.trim();
  if (value.isEmpty || value.contains('@')) return false;
  if (!RegExp(r'^\+?[\d\s.\-()]+$').hasMatch(value)) return false;
  final digits = value.replaceAll(RegExp(r'\D'), '');
  return digits.length >= 9 && digits.length <= 15;
}

/// `GET me/password`.
class ConnectPasswordStatus {
  const ConnectPasswordStatus({required this.hasPassword, this.loginPhone, this.suggestedPhone, this.canResetWithoutCurrent = false});

  final bool hasPassword;

  /// Số dùng để đăng nhập (dạng +84…); null khi chưa đặt.
  final String? loginPhone;

  /// Số đang gắn với tài khoản (nhân viên nhập / khách khai), điền sẵn khi đặt lần đầu.
  final String? suggestedPhone;

  /// Phiên vừa vào bằng link/QR/ghép máy: đặt mật khẩu mới không cần mật khẩu cũ.
  final bool canResetWithoutCurrent;

  /// Phải nhập mật khẩu hiện tại khi đổi.
  bool get needsCurrent => hasPassword && !canResetWithoutCurrent;

  /// Số điền sẵn ở màn đặt mật khẩu.
  String get prefillPhone => loginPhone ?? suggestedPhone ?? '';
}

/// Một doanh nghiệp khách chọn khi cùng số + mật khẩu khớp nhiều nơi (`status: 'choose'`).
class ConnectTenantChoice {
  const ConnectTenantChoice({required this.tenantCode, required this.tenantName});
  final String tenantCode;
  final String tenantName;
}

/// Kết quả `POST auth/password`.
sealed class ConnectPasswordLoginResult {
  const ConnectPasswordLoginResult();
}

class ConnectPasswordLoginOk extends ConnectPasswordLoginResult {
  const ConnectPasswordLoginOk(this.session);
  final CustomerSession session;
}

class ConnectPasswordLoginChoose extends ConnectPasswordLoginResult {
  const ConnectPasswordLoginChoose(this.tenants);
  final List<ConnectTenantChoice> tenants;
}

/// Lỗi đăng nhập / đặt mật khẩu. [invalidCredentials] cố ý chung (không nói số chưa đăng ký hay sai mật khẩu).
enum ConnectPasswordError { invalidCredentials, wrongCurrent, phoneTaken, invalid, rateLimited, network, unavailable, staffSession }

class ConnectPasswordException implements Exception {
  const ConnectPasswordException(this.error, {this.message});
  final ConnectPasswordError error;

  /// Câu của máy chủ (lỗi kiểm tra dữ liệu 400), nếu có.
  final String? message;

  @override
  String toString() => 'ConnectPasswordException($error)';
}

/// API mật khẩu của khách (bản thật ở `data/api/connect_password_api.dart`, bản giả cho dev/test cùng file).
abstract class ConnectPasswordApi {
  Future<ConnectPasswordStatus> status(CustomerSession session);

  /// [phone] gửi khi chưa có số đăng nhập hoặc đổi số; [currentPassword] khi [ConnectPasswordStatus.needsCurrent].
  Future<ConnectPasswordStatus> setPassword(CustomerSession session, {String? phone, required String newPassword, String? currentPassword});

  /// Đăng nhập bằng số + mật khẩu; gửi lại kèm [tenantCode] sau khi khách chọn doanh nghiệp.
  Future<ConnectPasswordLoginResult> login({required String phone, required String password, String? tenantCode});
}
