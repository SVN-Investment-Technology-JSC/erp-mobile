import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../domain/connect_models.dart';
import '../../domain/connect_repositories.dart';

enum CustomerLoginStep { tenant, phone, otp }

/// Mã lỗi hiển thị cho khách. CỐ Ý ít loại để chống dò: mã doanh nghiệp sai, số chưa đăng ký, lời mời hết hạn đều là
/// [invalid]; mã OTP sai/hết hạn/số sai đều là [otp].
enum CustomerLoginError { invalid, otp, rateLimited, network, unavailable }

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
      case ConnectAuthError.invalidRequest:
        return CustomerLoginError.invalid;
    }
  }
  return CustomerLoginError.unavailable;
}

/// Logic ba bước đăng nhập khách: mã doanh nghiệp -> số điện thoại -> OTP. Thuần Dart (test không cần widget).
class CustomerLoginController extends ChangeNotifier {
  CustomerLoginController({required this.repository, String? inviteCode}) : inviteCode = inviteCode?.trim();

  final ConnectAuthRepository repository;
  final String? inviteCode;

  static final RegExp _phoneRe = RegExp(r'^\+?\d{9,12}$');
  static final RegExp _emailRe = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  CustomerLoginStep _step = CustomerLoginStep.tenant;
  ConnectTenant? _tenant;
  ConnectOtpChallenge? _challenge;
  CustomerLoginError? _error;
  bool _busy = false;
  bool _useEmail = false;
  String _phone = '';
  int _resendLeft = 0;
  Timer? _timer;
  bool _disposed = false;

  CustomerLoginStep get step => _step;
  ConnectTenant? get tenant => _tenant;
  ConnectOtpChallenge? get challenge => _challenge;
  CustomerLoginError? get error => _error;
  bool get busy => _busy;
  bool get useEmail => _useEmail;
  String get phone => _phone;
  int get resendLeft => _resendLeft;
  bool get canResend => _resendLeft <= 0 && !_busy;

  /// Tenant bật OTP email dự phòng thì mới cho chọn kênh email.
  bool get emailFallbackAvailable => _tenant?.emailFallbackEnabled ?? false;

  static String normalizePhone(String raw) => raw.replaceAll(RegExp(r'[\s.\-()]'), '');
  static bool isValidPhone(String raw) => _phoneRe.hasMatch(normalizePhone(raw));
  static bool isValidEmail(String raw) => _emailRe.hasMatch(raw.trim());

  void setUseEmail(bool value) {
    if (!emailFallbackAvailable) return;
    _useEmail = value;
    _error = null;
    notifyListeners();
  }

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

  /// Bước 1: tra doanh nghiệp theo mã (hoặc mã từ link mời).
  Future<bool> submitTenant(String code) async {
    final clean = code.trim().toLowerCase();
    if (clean.isEmpty) {
      _error = CustomerLoginError.invalid;
      notifyListeners();
      return false;
    }
    final tenant = await _guard(() => repository.resolveTenant(clean, inviteCode: inviteCode));
    if (tenant == null) return false;
    _tenant = tenant;
    _step = CustomerLoginStep.phone;
    notifyListeners();
    return true;
  }

  /// Bước 2: gửi OTP tới số điện thoại (Zalo) hoặc email (nếu tenant cho phép và khách chọn).
  Future<bool> submitPhone(String phone, {String? email}) async {
    final tenant = _tenant;
    if (tenant == null) return false;
    final cleanPhone = normalizePhone(phone);
    if (!_phoneRe.hasMatch(cleanPhone) || (_useEmail && !isValidEmail(email ?? ''))) {
      _error = CustomerLoginError.invalid;
      notifyListeners();
      return false;
    }
    final c = await _guard(
      () => repository.requestOtp(
        tenantCode: tenant.code,
        phone: cleanPhone,
        email: _useEmail ? email!.trim() : null,
        inviteCode: inviteCode,
        channel: _useEmail ? ConnectOtpChannel.email : ConnectOtpChannel.zalo,
      ),
    );
    if (c == null) return false;
    _phone = cleanPhone;
    _challenge = c;
    _step = CustomerLoginStep.otp;
    _startCountdown(c.resendAfter);
    notifyListeners();
    return true;
  }

  /// Bước 3: xác minh OTP 6 số. Trả phiên khách khi thành công.
  Future<CustomerSession?> submitOtp(String code) async {
    final c = _challenge;
    final digits = code.replaceAll(RegExp(r'\D'), '');
    if (c == null || digits.length != 6) {
      _error = CustomerLoginError.otp;
      notifyListeners();
      return null;
    }
    return _guard(() => repository.verifyOtp(challengeId: c.id, code: digits));
  }

  Future<bool> resend() async {
    final c = _challenge;
    if (c == null || !canResend) return false;
    final next = await _guard(() => repository.resendOtp(c.id));
    if (next == null) return false;
    _challenge = next;
    _startCountdown(next.resendAfter);
    notifyListeners();
    return true;
  }

  /// Quay lại bước trước (đổi số, đổi doanh nghiệp).
  void back() {
    _error = null;
    _timer?.cancel();
    _resendLeft = 0;
    switch (_step) {
      case CustomerLoginStep.otp:
        _challenge = null;
        _step = CustomerLoginStep.phone;
      case CustomerLoginStep.phone:
        _tenant = null;
        _useEmail = false;
        _step = CustomerLoginStep.tenant;
      case CustomerLoginStep.tenant:
        break;
    }
    notifyListeners();
  }

  void _startCountdown(Duration d) {
    _timer?.cancel();
    _resendLeft = d.inSeconds;
    if (_resendLeft <= 0) return;
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      _resendLeft--;
      if (_resendLeft <= 0) t.cancel();
      if (!_disposed) notifyListeners();
    });
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    super.dispose();
  }
}
