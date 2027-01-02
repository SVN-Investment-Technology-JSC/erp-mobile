import 'connect_models.dart';

/// TÀI KHOẢN KHÁCH DÙNG CHUNG (đợt "Connect theo mẫu khách hàng" 23/12, hợp đồng `connect-account.ts` + `connect-account-auth.ts` của web, slice W0).
///
/// MỘT tài khoản (số điện thoại + mật khẩu, KHÔNG OTP) cho mọi doanh nghiệp khách làm việc cùng. Đăng nhập ra PHIÊN TÀI KHOẢN (thẻ danh tính `cid1`,
/// làm mới bằng `idr1.` qua `POST identity/refresh`), rồi đổi lấy thẻ từng doanh nghiệp (`cx1`, con của phiên tài khoản) bằng
/// `POST account/companies/:mã/token`. "Ví phiên" trên máy vẫn giữ thẻ theo doanh nghiệp ([CustomerSession]); thẻ sinh từ tài khoản có
/// [CustomerSession.viaAccount]. Khách vào nhanh bằng link (chưa có tài khoản) vẫn dùng thẻ doanh nghiệp riêng như cũ.

const int kConnectPasswordMinLength = 8;
const int kConnectPasswordMaxLength = 128;

/// Ô "Tên đăng nhập" chung: nhận ra số điện thoại của KHÁCH (không có '@', 9–15 chữ số, cho phép +, dấu cách, chấm, gạch, ngoặc).
/// Cùng luật với `looksLikeCustomerPhone` của hợp đồng.
bool looksLikeCustomerPhone(String input) {
  final value = input.trim();
  if (value.isEmpty || value.contains('@')) return false;
  if (!RegExp(r'^\+?[\d\s.\-()]+$').hasMatch(value)) return false;
  final digits = value.replaceAll(RegExp(r'\D'), '');
  return digits.length >= 9 && digits.length <= 15;
}

// ------------------------------------------------------------------ mã mời gõ tay

/// Mã mời gõ tay (mẫu màn 1 "Nhập mã mời: ABC-7K2Q"): 3 ký tự + gạch + 4 ký tự, bỏ ký tự dễ nhầm (0/O, 1/I). Như `normalizeInviteShortCode`.
final RegExp kConnectInviteShortCodePattern = RegExp(r'^[23456789A-HJ-NP-Z]{3}-[23456789A-HJ-NP-Z]{4}$');

String? normalizeInviteShortCode(String input) {
  final compact = input.toUpperCase().replaceAll(RegExp(r'[^0-9A-Z]'), '');
  if (compact.length != 7) return null;
  final code = '${compact.substring(0, 3)}-${compact.substring(3)}';
  return kConnectInviteShortCodePattern.hasMatch(code) ? code : null;
}

/// Lời mời mở bằng mã ngắn thì lưu vết `via: 'code'`, còn lại là `link`.
String inviteVia(String? invitationCode) => kConnectInviteShortCodePattern.hasMatch(invitationCode ?? '') ? 'code' : 'link';

/// Phần chữ "hết hạn sau 7 ngày, dùng 1 lần" (mẫu màn 1) từ dữ liệu thật của lời mời, như `inviteExpiryText` của hợp đồng. Hạn ≥ 10 năm
/// (QR công ty) thì không nói hạn. Trả các phần để giao diện dịch: (số ngày | null, số giờ | null, số lượt | null).
({int? days, int? hours, int? uses}) inviteExpiryParts(DateTime? expiresAt, int? maxUses, {DateTime? now}) {
  int? days;
  int? hours;
  if (expiresAt != null) {
    final ms = expiresAt.difference(now ?? DateTime.now()).inMilliseconds;
    if (ms > 0 && ms < 10 * 365 * 86400000) {
      final h = (ms / 3600000).ceil();
      if (h >= 48) {
        days = (h / 24).round();
      } else {
        hours = h;
      }
    }
  }
  final uses = maxUses != null && maxUses >= 1 ? maxUses : null;
  return (days: days, hours: hours, uses: uses);
}

/// Tên chào ở màn 2 "Chào mừng …": tên điền sẵn của lời mời, không có thì tên công ty của khách theo CRM ("KH0123 – Cty Minh Phát" → "Cty Minh Phát").
String welcomeName({String? inviteeName, String? crmCustomerLabel}) {
  final invitee = (inviteeName ?? '').trim();
  if (invitee.isNotEmpty) return invitee;
  final crm = (crmCustomerLabel ?? '').trim();
  final i = crm.indexOf('–');
  return i >= 0 ? crm.substring(i + 1).trim() : crm;
}

// ------------------------------------------------------------------ dữ liệu tài khoản

/// `ConnectAccountProfile`: hồ sơ tài khoản (chính chủ xem). [phone] là số đăng nhập đầy đủ (+84…).
class ConnectAccountProfile {
  const ConnectAccountProfile({
    required this.id,
    required this.displayName,
    this.avatarUrl,
    this.jobTitle,
    this.phone,
    this.phoneVerified = false,
    this.language = 'vi',
    this.hasPassword = true,
    this.createdAt,
  });

  final String id;
  final String displayName;
  final String? avatarUrl;
  final String? jobTitle;
  final String? phone;
  final bool phoneVerified;
  final String language;
  final bool hasPassword;
  final DateTime? createdAt;
}

enum ConnectAccountCompanyStatus { active, blocked, left }

/// `ConnectAccountCompany`: một doanh nghiệp ở vùng "Công việc".
class ConnectAccountCompany {
  const ConnectAccountCompany({
    required this.tenantCode,
    required this.tenantName,
    this.logoUrl,
    this.unread = 0,
    this.lastMessagePreview,
    this.lastMessageAt,
    this.status = ConnectAccountCompanyStatus.active,
    this.portalPermissions = const [],
    this.myCompanyName,
    this.invitedByName,
    this.accent,
  });

  final String tenantCode;
  final String tenantName;
  final String? logoUrl;
  final int unread;
  final String? lastMessagePreview;
  final DateTime? lastMessageAt;
  final ConnectAccountCompanyStatus status;
  final List<String> portalPermissions;

  /// Tên công ty của CHÍNH khách theo CRM của doanh nghiệp (vd. "Cty Minh Phát").
  final String? myCompanyName;

  /// Vết người mời (`inviteTrace.invitedByName`).
  final String? invitedByName;

  /// Màu nhấn `--ept-accent` của doanh nghiệp (`#rrggbb`); null = mặc định ERP.
  final String? accent;

  bool get isActive => status == ConnectAccountCompanyStatus.active;
}

/// `ConnectAccountTerms`: thoả thuận ứng dụng (nội dung Super admin nhập).
class ConnectAccountTerms {
  const ConnectAccountTerms({required this.version, required this.title, required this.body, this.acceptedVersion});
  final String version;
  final String title;
  final String body;
  final String? acceptedVersion;
}

/// PHIÊN TÀI KHOẢN lưu trên máy (trong ví, kho an toàn). Khi bật Face ID / vân tay ([biometric]), thẻ làm mới KHÔNG nằm trong ví mà ở khoá riêng
/// chỉ đọc sau khi mở khoá sinh trắc học; lúc mở app phiên ở trạng thái khoá (không có [accessToken]).
class ConnectAccountSession {
  const ConnectAccountSession({
    required this.accountId,
    required this.displayName,
    this.phone,
    this.accessToken = '',
    this.refreshToken,
    this.expiresAt,
    this.biometric = false,
  });

  final String accountId;
  final String displayName;

  /// Số đăng nhập (+84…), để điền sẵn khi đăng nhập lại.
  final String? phone;
  final String accessToken;
  final String? refreshToken;
  final DateTime? expiresAt;
  final bool biometric;

  /// Chưa mở khoá (bật sinh trắc học, mới mở app): chưa gọi được API tài khoản.
  bool get locked => accessToken.isEmpty;

  /// Còn dưới 30 giây là coi như hết hạn (làm mới trước khi gọi).
  bool get isExpired => expiresAt != null && DateTime.now().isAfter(expiresAt!.subtract(const Duration(seconds: 30)));

  ConnectAccountSession copyWith({String? displayName, String? phone, String? accessToken, String? refreshToken, DateTime? expiresAt, bool? biometric}) => ConnectAccountSession(
    accountId: accountId,
    displayName: displayName ?? this.displayName,
    phone: phone ?? this.phone,
    accessToken: accessToken ?? this.accessToken,
    refreshToken: refreshToken ?? this.refreshToken,
    expiresAt: expiresAt ?? this.expiresAt,
    biometric: biometric ?? this.biometric,
  );

  /// Bản đã khoá: bỏ thẻ khỏi bộ nhớ (giữ tên/số để màn mở khoá hiện).
  ConnectAccountSession lockedCopy() => ConnectAccountSession(accountId: accountId, displayName: displayName, phone: phone, biometric: biometric);

  /// [withTokens] = false khi bật sinh trắc học: thẻ không ghi vào ví (thẻ làm mới nằm ở khoá riêng, xem `SessionVault.writeCustomerBiometric`).
  Map<String, dynamic> toJson({bool withTokens = true}) => {
    'accountId': accountId,
    'displayName': displayName,
    if (phone != null) 'phone': phone,
    if (withTokens && accessToken.isNotEmpty) 'accessToken': accessToken,
    if (withTokens && refreshToken != null) 'refreshToken': refreshToken,
    if (withTokens && expiresAt != null) 'expiresAt': expiresAt!.toIso8601String(),
    'biometric': biometric,
  };

  static ConnectAccountSession? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['accountId']?.toString() ?? '';
    if (id.isEmpty) return null;
    final biometric = raw['biometric'] == true;
    final token = raw['accessToken']?.toString() ?? '';
    final refresh = raw['refreshToken']?.toString();
    // Không sinh trắc học mà mất cả hai thẻ: phiên hỏng, bỏ.
    if (!biometric && token.isEmpty && (refresh ?? '').isEmpty) return null;
    return ConnectAccountSession(
      accountId: id,
      displayName: raw['displayName']?.toString() ?? '',
      phone: raw['phone']?.toString(),
      accessToken: biometric ? '' : token,
      refreshToken: biometric ? null : refresh,
      expiresAt: biometric ? null : DateTime.tryParse(raw['expiresAt']?.toString() ?? ''),
      biometric: biometric,
    );
  }
}

/// Kết quả đăng nhập / đăng ký / nhận tài khoản: phiên tài khoản + hồ sơ + doanh nghiệp (+ phiên doanh nghiệp vừa cấp kèm, nếu có).
class ConnectAccountAuthResult {
  const ConnectAccountAuthResult({required this.session, required this.profile, this.companies = const [], this.companySession});
  final ConnectAccountSession session;
  final ConnectAccountProfile profile;
  final List<ConnectAccountCompany> companies;

  /// `session` của phản hồi: phiên doanh nghiệp của lời mời (đăng ký). Nhận tài khoản thì null (phiên doanh nghiệp đang dùng thành con).
  final CustomerSession? companySession;
}

/// POST `account/invite/phone` — bước "Xác nhận số điện thoại" của trang mời.
class ConnectInvitePhoneCheck {
  const ConnectInvitePhoneCheck({required this.phoneMasked, this.fixed = false, this.hasAccount = false, this.otpRequired = false, this.canReset = false, this.signupBlocked});

  /// Số sẽ dùng, dạng che.
  final String phoneMasked;

  /// Lời mời cá nhân gắn sẵn số: khách chỉ xác nhận, không đổi được (gửi máy chủ không kèm số).
  final bool fixed;

  /// Số đã có tài khoản → nhập mật khẩu; chưa → đặt mật khẩu.
  final bool hasAccount;

  /// Nền tảng bật OTP (Zalo OA): phải nhập mã khi đăng ký.
  final bool otpRequired;

  /// Link do doanh nghiệp cấp cho đúng tài khoản này: "Quên mật khẩu" đặt lại ngay được.
  final bool canReset;

  /// Số CHƯA có tài khoản mà hệ thống đang chặn tạo tài khoản mới (`signup_closed` / `signup_limit`): báo ngay ở bước nhập số, không đi tiếp.
  final String? signupBlocked;
}

/// Câu báo khi chặn tạo tài khoản mới (khớp web `CONNECT_SIGNUP_MESSAGES`).
const Map<String, String> kConnectSignupMessages = {
  'signup_closed': 'Hệ thống tạm ngừng đăng ký tài khoản mới',
  'signup_limit': 'Đã đủ số tài khoản đăng ký hôm nay, vui lòng thử lại sau',
};

/// Câu báo của một mã chặn đăng ký (mã lạ: câu "tạm ngừng").
String connectSignupBlockedText(String code) => kConnectSignupMessages[code] ?? kConnectSignupMessages['signup_closed']!;

/// GET `account/me`.
class ConnectAccountMe {
  const ConnectAccountMe({required this.profile, this.companies = const [], this.terms, this.canResetPasswordWithoutCurrent = false, this.personalEnabled = false});
  final ConnectAccountProfile profile;
  final List<ConnectAccountCompany> companies;
  final ConnectAccountTerms? terms;
  final bool canResetPasswordWithoutCurrent;
  final bool personalEnabled;
}

/// `ConnectAccountPasswordStatus` (GET/PUT `account/password`).
class ConnectAccountPasswordStatus {
  const ConnectAccountPasswordStatus({required this.hasPassword, this.phone, this.canResetWithoutCurrent = false, this.viaCompanySession = false});
  final bool hasPassword;
  final String? phone;
  final bool canResetWithoutCurrent;
  final bool viaCompanySession;

  /// Phải nhập mật khẩu hiện tại khi đổi.
  bool get needsCurrent => hasPassword && !canResetWithoutCurrent;
}

/// Lỗi của các route tài khoản (mã `{code}` của máy chủ + lỗi chung). [invalidCredentials] cố ý chung (401 "Số điện thoại hoặc mật khẩu không đúng.").
enum ConnectAccountError {
  invalidCredentials,
  phoneTaken,
  termsOutdated,
  companyAlreadyLinked,
  accountAlreadyLinked,
  currentPasswordRequired,
  companyBlocked,

  /// 404 chung: lời mời / mã mời sai hoặc hết hạn.
  inviteInvalid,

  /// 400 kèm câu của máy chủ.
  invalid,
  rateLimited,
  network,
  unavailable,

  /// Phiên tài khoản hết hạn / bị thu hồi (làm mới thất bại): phải đăng nhập lại.
  sessionExpired,

  /// Máy đang đăng nhập nhân viên (một máy một phiên).
  staffSession,

  /// 403 `account_required`: phiên doanh nghiệp chưa có tài khoản (vào nhanh kiểu cũ) / lối vào nhanh đã bỏ — phải đặt mật khẩu.
  accountRequired,

  /// 409 `invite_phone_mismatch`: lời mời cá nhân gắn sẵn số khác.
  invitePhoneMismatch,

  /// 400 `otp_required`: nền tảng bật OTP, thiếu mã.
  otpRequired,

  /// 403 `reset_not_allowed`: link này không đặt lại mật khẩu được.
  resetNotAllowed,

  /// 403 `password_required`: tài khoản đã gắn nhưng chưa có mật khẩu (vd. tạo qua OTP cũ) — phải đặt mật khẩu trước khi chat.
  passwordRequired,

  /// 403 `signup_closed`: hệ thống tạm ngừng đăng ký tài khoản mới (hoặc đủ tổng số tài khoản).
  signupClosed,

  /// 403 `signup_limit`: đã đủ số tài khoản đăng ký hôm nay.
  signupLimit,
}

class ConnectAccountException implements Exception {
  const ConnectAccountException(this.error, {this.message});
  final ConnectAccountError error;

  /// Câu tiếng Việt của máy chủ (400/409), nếu có.
  final String? message;

  @override
  String toString() => 'ConnectAccountException($error, $message)';
}

/// Gọi HTTP các route tài khoản (bản thật `ApiConnectAccountApi`, bản giả `MockConnectAccountApi`, cùng ở `data/api/connect_account_api.dart`).
/// Hàm cần thẻ tài khoản nhận thẳng [accessToken]; làm mới / lưu phiên là việc của `ConnectAccountService`.
/// Mọi lỗi ném [ConnectAccountException]; 401 của thẻ tài khoản ném [ConnectAccountError.sessionExpired].
abstract class ConnectAccountApi {
  // ---- công khai
  Future<ConnectAccountAuthResult> login({required String phone, required String password});

  /// [phone] null: lời mời gắn sẵn số (máy chủ dùng số của lời mời). [otpRequestId]/[otpCode]: khi nền tảng bật OTP.
  Future<ConnectAccountAuthResult> register({
    required String tenantCode,
    required String invitationCode,
    required String displayName,
    required String? phone,
    required String password,
    required String acceptTermsVersion,
    String via = 'link',
    String? otpRequestId,
    String? otpCode,
  });

  /// `POST account/invite/phone` (công khai): số có tài khoản chưa / lời mời gắn sẵn số / cần OTP / đặt lại mật khẩu được không.
  Future<ConnectInvitePhoneCheck> invitePhone({required String tenantCode, required String invitationCode, String? phone});

  /// `POST account/invite/login` (công khai): đúng mật khẩu → phiên tài khoản + áp lời mời (`companySession`). Sai gì cũng [ConnectAccountError.invalidCredentials].
  Future<ConnectAccountAuthResult> inviteLogin({required String tenantCode, required String invitationCode, String? phone, required String password, String via = 'link'});

  /// `POST account/invite/reset-password` (công khai): "Quên mật khẩu" bằng link doanh nghiệp cấp cho đúng tài khoản.
  Future<ConnectAccountAuthResult> inviteResetPassword({required String tenantCode, required String invitationCode, required String newPassword});

  /// `POST auth/otp/request` cho bước xác nhận số (nền tảng bật OTP). Trả `requestId`.
  Future<String> requestInviteOtp({required String tenantCode, required String invitationCode, String? phone});

  Future<ConnectAccountTerms> currentTerms();

  /// `POST invite-code/resolve` → đường dẫn trong cổng (`/<mã-dn>/moi/<mã>`). 404 chung → [ConnectAccountError.inviteInvalid].
  Future<String> resolveInviteCode(String code);

  /// `POST identity/refresh`: null khi thẻ làm mới bị từ chối (phiên đã thu hồi / hết hạn); lỗi mạng ném [ConnectAccountError.network].
  Future<ConnectAccountSession?> refresh(ConnectAccountSession session);

  // ---- thẻ DOANH NGHIỆP
  /// `POST account/claim` (thẻ doanh nghiệp [company]): tạo tài khoản, hoặc [existing] = đăng nhập tài khoản đã có, rồi nối doanh nghiệp này.
  Future<ConnectAccountAuthResult> claim(
    CustomerSession company, {
    required String phone,
    required String password,
    String? displayName,
    String acceptTermsVersion = '',
    bool existing = false,
  });

  /// `GET me` (thẻ doanh nghiệp) → `hasAccount`; null khi máy chủ cũ không trả.
  Future<bool?> companyHasAccount(CustomerSession company);

  /// `GET me` (thẻ doanh nghiệp) → đã gắn tài khoản chưa (`hasAccount`) và tài khoản đó có mật khẩu chưa (`hasPassword`); null khi máy chủ không trả.
  /// Thiếu một trong hai thì máy chủ chặn chat (403 `account_required` / `password_required`).
  Future<({bool? hasAccount, bool? hasPassword})> companyAccountState(CustomerSession company);

  // ---- thẻ TÀI KHOẢN (hoặc doanh nghiệp đã nối, với mật khẩu)
  Future<({List<ConnectAccountCompany> companies, CustomerSession session})> link(String accessToken, {required String tenantCode, required String invitationCode, String via = 'link'});

  Future<ConnectAccountMe> me(String accessToken);

  Future<List<ConnectAccountCompany>> companies(String accessToken);

  Future<CustomerSession> companyToken(String accessToken, String tenantCode);

  Future<void> leaveCompany(String accessToken, String tenantCode);

  Future<void> logout(String accessToken);

  /// `PUT account/biometric`.
  Future<void> setBiometric(String accessToken, {required bool enabled, String? deviceLabel});

  /// GET `account/password` bằng thẻ tài khoản ([accessToken]) HOẶC thẻ doanh nghiệp đã nối ([company]).
  Future<ConnectAccountPasswordStatus> passwordStatus({String? accessToken, CustomerSession? company});

  Future<ConnectAccountPasswordStatus> setPassword({String? accessToken, CustomerSession? company, required String newPassword, String? currentPassword});
}
