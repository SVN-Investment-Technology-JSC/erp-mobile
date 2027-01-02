import 'dart:io';

import '../../domain/connect_account.dart';
import '../../domain/connect_models.dart';
import 'connect_account_api.dart' show parseAccountSessionResponse;
import 'connect_api_client.dart';
import 'connect_http.dart';

/// Kết quả `POST account/signup/check`: số còn đăng ký được không; không thì [reason] (`phone_taken` | `phone_staff` | `signup_closed` |
/// `signup_limit`) kèm câu của máy chủ [message].
class ConnectSignupCheck {
  const ConnectSignupCheck({required this.available, required this.phone, this.reason, this.message});
  final bool available;

  /// Số đã chuẩn hoá `0366820736`.
  final String phone;
  final String? reason;
  final String? message;
}

/// `POST account/signup/start`: đã gửi mã 6 số tới email.
class ConnectSignupTicket {
  const ConnectSignupTicket({required this.signupId, required this.emailMasked, this.expiresIn = 600, this.resendAfterSeconds = 60});
  final String signupId;
  final String emailMasked;
  final int expiresIn;
  final int resendAfterSeconds;
}

/// Tự đăng ký tài khoản ERP Connect không cần lời mời (docs connect-chat-nhu-zalo.md mục 12, hợp đồng `connect-signup.ts`): route công khai
/// `/api/connect/v1/account/signup/*`. Lỗi ném [ConnectApiException] (mã + câu của máy chủ).
class ConnectSignupApi {
  ConnectSignupApi({ConnectApiClient? client}) : _client = client;

  /// Bản đang dùng (test gán bản có máy chủ giả).
  static ConnectSignupApi current = ConnectSignupApi();

  ConnectApiClient? _client;
  ConnectApiClient get _c => _client ??= ConnectApiClient(access: const _NoSession());

  static const String _base = '/api/connect/v1/account/signup';

  static String _platform() {
    try {
      return Platform.isIOS ? 'ios' : 'android';
    } catch (_) {
      return 'android';
    }
  }

  Future<ConnectSignupCheck> check(String phone) async {
    final j = asMap(await _c.publicCall('POST', '$_base/check', data: {'phone': phone.trim()}));
    return ConnectSignupCheck(available: j['available'] == true, phone: str(j['phone']) ?? phone.trim(), reason: str(j['reason']), message: str(j['message']));
  }

  Future<ConnectSignupTicket> start({
    required String phone,
    required String fullName,
    required String dateOfBirth,
    required String password,
    required String email,
    required String acceptTermsVersion,
  }) async {
    final j = asMap(await _c.publicCall('POST', '$_base/start', data: {
      'phone': phone,
      'fullName': fullName,
      'dateOfBirth': dateOfBirth,
      'password': password,
      'email': email.trim(),
      'acceptTermsVersion': acceptTermsVersion,
      'platform': _platform(),
    }));
    return ConnectSignupTicket(
      signupId: str(j['signupId']) ?? '',
      emailMasked: str(j['emailMasked']) ?? '',
      expiresIn: (j['expiresIn'] as num?)?.toInt() ?? 600,
      resendAfterSeconds: (j['resendAfterSeconds'] as num?)?.toInt() ?? 60,
    );
  }

  /// Mã đúng → phiên TÀI KHOẢN (như `account/register`); `session` của phản hồi là phiên vùng Cá nhân (không đưa vào ví doanh nghiệp).
  Future<ConnectAccountAuthResult> complete({required String signupId, required String code}) async {
    final r = parseAccountSessionResponse(await _c.publicCall('POST', '$_base/complete', data: {'signupId': signupId, 'code': code.trim(), 'platform': _platform()}));
    return ConnectAccountAuthResult(session: r.session, profile: r.profile, companies: r.companies);
  }
}

class _NoSession implements ConnectSessionAccess {
  const _NoSession();
  @override
  CustomerSession? get active => null;
  @override
  Future<CustomerSession?> refresh(CustomerSession expired) async => null;
}
