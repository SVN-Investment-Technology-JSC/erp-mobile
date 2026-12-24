import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';

import '../../../core/storage/session_vault.dart';
import '../../auth/presentation/providers/auth_provider.dart';
import '../domain/connect_account.dart';
import 'connect_account_service.dart';

/// Loại sinh trắc học máy có (để giao diện nói "Face ID" hay "vân tay").
enum ConnectBiometricKind { face, fingerprint, other }

class ConnectBiometricSupport {
  const ConnectBiometricSupport({required this.available, this.kind = ConnectBiometricKind.other});
  static const ConnectBiometricSupport none = ConnectBiometricSupport(available: false);

  /// Máy có phần cứng VÀ đã đăng ký ít nhất một vân tay / khuôn mặt.
  final bool available;
  final ConnectBiometricKind kind;
}

/// Hỏi hệ điều hành (Face ID / vân tay). Tách interface để test không cần plugin.
abstract class ConnectBiometricAuthenticator {
  Future<ConnectBiometricSupport> support();

  /// `true` khi người dùng xác thực thành công; huỷ / lỗi / bị khoá tạm trả `false`.
  Future<bool> authenticate(String reason);
}

/// Bản thật dùng `local_auth`. Android cần `FlutterFragmentActivity` + quyền `USE_BIOMETRIC` (đã khai báo); chỉ bật từ Android 9 (API 28):
/// dưới đó hộp vân tay cũ của androidx.biometric cần theme AppCompat mà app không dùng.
class LocalAuthBiometricAuthenticator implements ConnectBiometricAuthenticator {
  LocalAuthBiometricAuthenticator();

  final LocalAuthentication _auth = LocalAuthentication();
  static const MethodChannel _native = MethodChannel('ep_call/native');

  Future<bool> _androidTooOld() async {
    try {
      if (!Platform.isAndroid) return false;
      final sdk = await _native.invokeMethod<int>('sdkInt');
      return sdk != null && sdk < 28;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<ConnectBiometricSupport> support() async {
    try {
      if (await _androidTooOld()) return ConnectBiometricSupport.none;
      if (!await _auth.isDeviceSupported() || !await _auth.canCheckBiometrics) return ConnectBiometricSupport.none;
      final kinds = await _auth.getAvailableBiometrics();
      if (kinds.isEmpty) return ConnectBiometricSupport.none;
      final kind = kinds.contains(BiometricType.face)
          ? ConnectBiometricKind.face
          : kinds.contains(BiometricType.fingerprint)
          ? ConnectBiometricKind.fingerprint
          : ConnectBiometricKind.other;
      return ConnectBiometricSupport(available: true, kind: kind);
    } catch (e) {
      debugPrint('[ConnectBiometric] support check failed: $e');
      return ConnectBiometricSupport.none;
    }
  }

  @override
  Future<bool> authenticate(String reason) async {
    try {
      return await _auth.authenticate(localizedReason: reason, biometricOnly: true, persistAcrossBackgrounding: true);
    } catch (e) {
      // LocalAuthException (huỷ, khoá tạm, chưa đăng ký...) hoặc PlatformException: coi như không mở khoá được.
      debugPrint('[ConnectBiometric] authenticate failed: $e');
      return false;
    }
  }
}

/// Kết quả mở khoá lúc mở app.
enum ConnectBiometricUnlock {
  ok,

  /// Người dùng huỷ / không khớp: vẫn khoá, cho thử lại hoặc đăng nhập bằng mật khẩu.
  cancelled,

  /// Phiên tài khoản đã hết (thẻ làm mới bị từ chối / mất khoá): đã bỏ phiên tài khoản, phải đăng nhập lại.
  expired,

  /// Mất mạng / máy chủ trục trặc: vẫn khoá, thử lại sau.
  network,
}

/// "Mở khoá bằng Face ID / vân tay" của TÀI KHOẢN khách trên máy này. Phần Cài đặt (slice M1, công tắc ở "Phương thức đăng nhập") gọi
/// [support] / [enabled] / [enable] / [disable]; màn mở khoá lúc mở app gọi [unlock].
///
/// Khi bật: thẻ làm mới của phiên tài khoản chuyển khỏi ví sang khoá riêng (`SessionVault.customerBiometricKey`), thẻ truy cập và thẻ doanh
/// nghiệp sinh từ tài khoản không ghi xuống máy. Lần mở app sau, phiên ở trạng thái khoá ([AuthProvider.customerAccountLocked]) cho tới khi
/// xác thực sinh trắc học → đọc thẻ làm mới → `identity/refresh` → đổi lại thẻ từng doanh nghiệp. Máy chủ chỉ được báo để liệt kê
/// (`PUT account/biometric`).
class ConnectAccountBiometric {
  ConnectAccountBiometric({AuthProvider? auth, ConnectAccountService? service}) : _auth = auth, _service = service;

  /// Bản hỏi hệ điều hành (test thay bằng bản giả).
  static ConnectBiometricAuthenticator authenticator = LocalAuthBiometricAuthenticator();

  final AuthProvider? _auth;
  final ConnectAccountService? _service;

  AuthProvider get auth => _auth ?? AuthProvider.instance!;
  ConnectAccountService get service => _service ?? ConnectAccountService(auth: auth);

  /// Máy này đã bật mở khoá sinh trắc học cho tài khoản đang đăng nhập.
  bool get enabled => auth.customerAccount?.biometric == true;

  Future<ConnectBiometricSupport> support() => authenticator.support();

  /// Bật: xác thực một lần (chắc chắn dùng được), cất thẻ làm mới sau sinh trắc học, báo máy chủ. Trả `false` khi máy không hỗ trợ / người
  /// dùng huỷ / chưa đăng nhập tài khoản. [reason] là câu hệ điều hành hiện trong hộp xác thực.
  Future<bool> enable({required String reason, String? deviceLabel}) async {
    final a = auth.customerAccount;
    if (a == null || a.locked) return false;
    if (a.biometric) return true;
    if (!(await support()).available) return false;
    if (!await authenticator.authenticate(reason)) return false;
    await auth.setCustomerAccountBiometric(true);
    await _report(true, deviceLabel);
    return true;
  }

  /// Tắt: thẻ làm mới về lại ví như bình thường (lần sau mở app vào thẳng).
  Future<void> disable() async {
    if (!enabled) return;
    await auth.setCustomerAccountBiometric(false);
    await _report(false, null);
  }

  Future<void> _report(bool on, String? deviceLabel) async {
    try {
      await service.withAccount((t) => service.api.setBiometric(t, enabled: on, deviceLabel: deviceLabel));
    } catch (e) {
      // Máy chủ chỉ ghi nhận để liệt kê ở "Phương thức đăng nhập": lỗi không chặn bật/tắt trên máy.
      debugPrint('[ConnectBiometric] report failed: $e');
    }
  }

  /// Mở khoá phiên tài khoản đang khoá (mở app khi đã bật sinh trắc học).
  Future<ConnectBiometricUnlock> unlock({required String reason}) async {
    final a = auth.customerAccount;
    if (a == null) return ConnectBiometricUnlock.expired;
    if (!a.locked) return ConnectBiometricUnlock.ok;
    if (!await authenticator.authenticate(reason)) return ConnectBiometricUnlock.cancelled;
    final refresh = await SessionVault.readCustomerBiometric();
    if (refresh == null) {
      await auth.clearCustomerAccount();
      return ConnectBiometricUnlock.expired;
    }
    ConnectAccountSession? fresh;
    try {
      fresh = await service.api.refresh(a.copyWith(refreshToken: refresh));
    } on ConnectAccountException {
      return ConnectBiometricUnlock.network;
    }
    if (fresh == null) {
      await auth.clearCustomerAccount();
      return ConnectBiometricUnlock.expired;
    }
    await auth.setCustomerAccount(fresh.copyWith(biometric: true, phone: a.phone));
    await service.syncCompanies();
    return ConnectBiometricUnlock.ok;
  }
}
