/// Mở khoá app bằng Face ID / vân tay (mẫu màn 10 "🧬 Mở khoá bằng Face ID / vân tay"). Phần M1 chỉ gọi giao diện này từ
/// Cài đặt › Bảo mật; phần M0 cài đặt bằng `local_auth` + kho bí mật của máy.
///
/// TODO(integrator M0): gán `BiometricUnlockServices.current = <bản của M0>`. Bản của M0 chịu trách nhiệm TRỌN VẸN: hỏi sinh trắc học,
/// giữ bí mật mở khoá trên máy, và báo máy chủ `PUT /api/connect/v1/account/biometric {enabled, deviceLabel}` (W0) để danh sách
/// "Phương thức đăng nhập" hiện máy này. M1 không gọi route đó.
abstract class BiometricUnlockService {
  /// Máy có cảm biến và đã đăng ký vân tay/khuôn mặt chưa (false: nút bật bị khoá kèm lời "Thiết bị chưa hỗ trợ").
  Future<bool> isAvailable();

  /// Đã bật mở khoá sinh trắc học cho tài khoản trên máy này chưa.
  Future<bool> isEnabled();

  /// Bật: hỏi sinh trắc học; true khi bật xong, false khi người dùng huỷ / không xác thực được.
  Future<bool> enable();

  /// Tắt và xoá bí mật mở khoá trên máy.
  Future<void> disable();
}

class BiometricUnlockServices {
  BiometricUnlockServices._();
  static BiometricUnlockService current = const UnavailableBiometricUnlockService();
}

/// Mặc định khi chưa gắn bản M0: chưa hỗ trợ.
class UnavailableBiometricUnlockService implements BiometricUnlockService {
  const UnavailableBiometricUnlockService();
  @override
  Future<bool> isAvailable() async => false;
  @override
  Future<bool> isEnabled() async => false;
  @override
  Future<bool> enable() async => false;
  @override
  Future<void> disable() async {}
}
