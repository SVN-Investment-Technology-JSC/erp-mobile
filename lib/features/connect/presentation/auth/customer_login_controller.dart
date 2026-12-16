import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../domain/connect_models.dart';
import '../../domain/connect_repositories.dart';

enum CustomerLoginStep { phone, otp }

/// Mã lỗi hiển thị cho khách. CỐ Ý ít loại để chống dò: số/email chưa đăng ký, lời mời hết hạn đều là [invalid];
/// mã sai/hết hạn đều là [otp].
enum CustomerLoginError { invalid, otp, rateLimited, network, unavailable, deviceBound }

CustomerLoginError customerLoginErrorOf(Object e) {
  if (e is ConnectAuthException) {
    switch (e.error) {
      case ConnectAuthError.rateLimited:
        return CustomerLoginError.rateLimited;
      case ConnectAuthError.otpRejected:
        return CustomerLoginError.otp;
      case ConnectAuthError.network:
        return CustomerLoginError.network;
      case ConnectAuthError.notAvailable:
        return CustomerLoginError.unavailable;
      case ConnectAuthError.deviceBound:
        return CustomerLoginError.deviceBound;
      case ConnectAuthError.invalidRequest:
        return CustomerLoginError.invalid;
    }
  }
  return CustomerLoginError.unavailable;
}

/// Logic đăng nhập bằng SỐ ĐIỆN THOẠI (tuỳ chọn, chỉ khi OA Zalo đã cấu hình): số -> mã 6 số qua Zalo -> thẻ danh tính. KHÔNG có email.
/// Thuần Dart (test không cần widget).
class CustomerLoginController extends ChangeNotifier {
  CustomerLoginController({required this.repository});

  final ConnectAuthRepository repository;

  static final RegExp _phoneRe = RegExp(r'^\+?\d{9,12}$');

  CustomerLoginStep _step = CustomerLoginStep.phone;
  ConnectOtpChallenge? _challenge;
  CustomerLoginError? _error;
  bool _busy = false;
  int _resendLeft = 0;
  Timer? _timer;
  bool _disposed = false;

  CustomerLoginStep get step => _step;
  ConnectOtpChallenge? get challenge => _challenge;
  CustomerLoginError? get error => _error;
  bool get busy => _busy;
  int get resendLeft => _resendLeft;
  bool get canResend => _resendLeft <= 0 && !_busy;

  static String normalizePhone(String raw) => raw.replaceAll(RegExp(r'[\s.\-()]'), '');
  static bool isPhone(String raw) => _phoneRe.hasMatch(normalizePhone(raw));

  void clearError() {
    if (_error == null) return;
    _error = null;
    notifyListeners();
  }

  Future<T?> _guard<T>(Future<T> Function() body) async {
    if (_busy) return null;
    _busy = true;
    _error = null;
    notifyListeners();
    try {
      return await body();
    } catch (e) {
      _error = customerLoginErrorOf(e);
      return null;
    } finally {
      _busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  /// Gửi mã qua Zalo tới số điện thoại. Trả `true` khi đã chuyển sang bước nhập mã.
  Future<bool> submitPhone(String input) async {
    if (!isPhone(input)) {
      _error = CustomerLoginError.invalid;
      notifyListeners();
      return false;
    }
    final c = await _guard(() => repository.requestLoginOtp(phone: normalizePhone(input)));
    if (c == null) return false;
    _challenge = c;
    _step = CustomerLoginStep.otp;
    _startCountdown(c.resendAfter);
    notifyListeners();
    return true;
  }

  /// Xác minh mã 6 số. Trả thẻ danh tính khi thành công.
  Future<CustomerIdentity?> submitOtp(String code) async {
    final c = _challenge;
    final digits = code.replaceAll(RegExp(r'\D'), '');
    if (c == null || digits.length != 6) {
      _error = CustomerLoginError.otp;
      notifyListeners();
      return null;
    }
    return _guard(() => repository.confirmLoginOtp(challengeId: c.id, code: digits));
  }

  Future<bool> resend() async {
    final c = _challenge;
    if (c == null || !canResend) return false;
    final next = await _guard(() => repository.resendPhoneVerification(c.id));
    if (next == null) return false;
    _challenge = next;
    _startCountdown(next.resendAfter);
    notifyListeners();
    return true;
  }

  /// Quay lại ô nhập số (đổi số).
  void back() {
    _error = null;
    _timer?.cancel();
    _resendLeft = 0;
    _challenge = null;
    _step = CustomerLoginStep.phone;
    notifyListeners();
  }

  void _startCountdown(Duration d) {
    _timer?.cancel();
    _resendLeft = d.inSeconds;
    if (_resendLeft <= 0) return;
    _tick();
  }

  /// Đếm ngược từng giây bằng hẹn giờ MỘT LẦN tự nối tiếp (ngắn, dừng khi hết lượt) thay cho `Timer.periodic`.
  void _tick() {
    _timer = Timer(const Duration(seconds: 1), () {
      _resendLeft--;
      if (!_disposed) notifyListeners();
      if (_resendLeft > 0 && !_disposed) _tick();
    });
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    super.dispose();
  }
}
