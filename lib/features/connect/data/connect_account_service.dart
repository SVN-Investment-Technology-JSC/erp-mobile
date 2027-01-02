import 'package:flutter/foundation.dart';

import '../../auth/presentation/providers/auth_provider.dart';
import '../domain/connect_account.dart';
import '../domain/connect_links.dart';
import '../domain/connect_models.dart';
import 'api/connect_account_api.dart';

/// Luồng TÀI KHOẢN khách trên app (đăng nhập, đăng ký từ lời mời, liên kết, nhận tài khoản, làm mới, đồng bộ doanh nghiệp, đăng xuất) nối
/// [ConnectAccountApi] với ví phiên trong [AuthProvider]. Màn hình và phần Cài đặt (slice M1) chỉ gọi lớp này, không gọi API trực tiếp.
///
/// - Phiên tài khoản (`cid1`) lưu ở `AuthProvider.customerAccount`; mọi lời gọi bằng thẻ tài khoản đi qua [withAccount] (làm mới MỘT lần, dùng chung
///   giữa các lời gọi đồng thời). Thẻ làm mới bị từ chối: bỏ phiên tài khoản và thẻ doanh nghiệp con của nó; thẻ vào nhanh bằng link giữ nguyên.
/// - Mỗi doanh nghiệp đang hoạt động của tài khoản có một thẻ `viaAccount` trong ví ([syncCompanies]); thẻ đó hết hạn thì đổi lại ([reissueCompany]).
class ConnectAccountService {
  ConnectAccountService({AuthProvider? auth, ConnectAccountApi? api}) : _auth = auth, _api = api;

  final AuthProvider? _auth;
  final ConnectAccountApi? _api;

  AuthProvider get auth => _auth ?? AuthProvider.instance!;
  ConnectAccountApi get api => _api ?? ConnectAccountApis.current;

  /// Một lần làm mới dùng chung cho mọi lời gọi (mọi phiên bản của lớp này).
  static Future<ConnectAccountSession?>? _refreshing;

  /// Đổi thẻ doanh nghiệp song song tối đa chừng này lời gọi.
  static const int _exchangeBatch = 4;

  ConnectAccountSession? get account => auth.customerAccount;

  // ------------------------------------------------------------------ đăng nhập / đăng ký / liên kết

  /// Ô đăng nhập chung: số + mật khẩu → phiên tài khoản + thẻ mọi doanh nghiệp đang hoạt động. Ném [ConnectAccountException].
  Future<ConnectAccountAuthResult> login({required String phone, required String password}) async {
    _requireNotStaff();
    final r = await api.login(phone: phone, password: password);
    await _adopt(r);
    return r;
  }

  /// Màn 2 "Tạo tài khoản và vào kênh": tạo tài khoản từ lời mời, vào luôn doanh nghiệp/nhóm của lời mời. Trả thẻ doanh nghiệp đó.
  /// 409 `phone_taken` → [ConnectAccountError.phoneTaken] (giao diện mời "Đăng nhập để liên kết").
  Future<CustomerSession> register({
    required String tenantCode,
    required String invitationCode,
    required String displayName,
    required String? phone,
    required String password,
    required String acceptTermsVersion,
    String? otpRequestId,
    String? otpCode,
  }) async {
    _requireNotStaff();
    final r = await api.register(
      tenantCode: tenantCode,
      invitationCode: invitationCode,
      displayName: displayName,
      phone: phone,
      password: password,
      acceptTermsVersion: acceptTermsVersion,
      via: inviteVia(invitationCode),
      otpRequestId: otpRequestId,
      otpCode: otpCode,
    );
    return _entered(r, tenantCode);
  }

  /// Tự đăng ký xong (`account/signup/complete`): nhận phiên tài khoản như đăng nhập rồi vào thẳng vùng Cá nhân (Chat). Không có doanh nghiệp nào.
  Future<void> adoptSignup(ConnectAccountAuthResult r) async {
    _requireNotStaff();
    await _adopt(r);
  }

  Future<CustomerSession> _entered(ConnectAccountAuthResult r, String tenantCode) async {
    await _adopt(r, activate: r.companySession?.tenantCode ?? tenantCode);
    return r.companySession ?? _walletSession(tenantCode) ?? (throw const ConnectAccountException(ConnectAccountError.unavailable));
  }

  /// Trang mời, bước "Xác nhận số điện thoại" ([phone] null khi lời mời gắn sẵn số).
  Future<ConnectInvitePhoneCheck> invitePhone({required String tenantCode, required String invitationCode, String? phone}) =>
      api.invitePhone(tenantCode: tenantCode, invitationCode: invitationCode, phone: phone);

  /// Trang mời, số đã có tài khoản: đúng mật khẩu → lưu phiên tài khoản (nhớ đăng nhập) + vào doanh nghiệp/nhóm của lời mời.
  Future<CustomerSession> inviteLogin({required String tenantCode, required String invitationCode, String? phone, required String password}) async {
    _requireNotStaff();
    final r = await api.inviteLogin(tenantCode: tenantCode, invitationCode: invitationCode, phone: phone, password: password, via: inviteVia(invitationCode));
    return _entered(r, tenantCode);
  }

  /// Trang mời, "Quên mật khẩu" bằng link doanh nghiệp cấp cho đúng tài khoản: đặt mật khẩu mới (máy khác bị đăng xuất) và vào luôn.
  Future<CustomerSession> inviteResetPassword({required String tenantCode, required String invitationCode, required String newPassword}) async {
    _requireNotStaff();
    final r = await api.inviteResetPassword(tenantCode: tenantCode, invitationCode: invitationCode, newPassword: newPassword);
    return _entered(r, tenantCode);
  }

  /// Xin mã OTP cho bước xác nhận số (chỉ khi nền tảng bật OTP). Trả `requestId`.
  Future<String> requestInviteOtp({required String tenantCode, required String invitationCode, String? phone}) =>
      api.requestInviteOtp(tenantCode: tenantCode, invitationCode: invitationCode, phone: phone);

  /// Đang đăng nhập tài khoản, mở lời mời của doanh nghiệp/nhóm ("Vào kênh"): nối vào tài khoản và trả thẻ doanh nghiệp đó.
  Future<CustomerSession> link({required String tenantCode, required String invitationCode}) async {
    _requireNotStaff();
    final linked = await withAccount((t) => api.link(t, tenantCode: tenantCode, invitationCode: invitationCode, via: inviteVia(invitationCode)));
    final session = linked.session;
    final ok = await auth.addWalletSession(session);
    if (!ok) throw const ConnectAccountException(ConnectAccountError.staffSession);
    return session;
  }

  /// "Đăng nhập để liên kết" (số đã có tài khoản): đăng nhập rồi liên kết lời mời.
  Future<CustomerSession> loginAndLink({required String phone, required String password, required String tenantCode, required String invitationCode}) async {
    await login(phone: phone, password: password);
    return link(tenantCode: tenantCode, invitationCode: invitationCode);
  }

  /// Lời nhắc "Tạo tài khoản…" (khách vào bằng link): tạo tài khoản ([existing] = false) hoặc đăng nhập tài khoản đã có ([existing] = true) rồi
  /// nối doanh nghiệp của [company]. Thẻ [company] thành con của phiên tài khoản.
  Future<ConnectAccountAuthResult> claim(
    CustomerSession company, {
    required String phone,
    required String password,
    String? displayName,
    String acceptTermsVersion = '',
    bool existing = false,
  }) async {
    _requireNotStaff();
    final r = await api.claim(company, phone: phone, password: password, displayName: displayName, acceptTermsVersion: acceptTermsVersion, existing: existing);
    final ok = await auth.setCustomerAccount(r.session);
    if (!ok) throw const ConnectAccountException(ConnectAccountError.staffSession);
    final current = _walletSession(company.tenantCode) ?? company;
    await auth.addWalletSession(current.copyWith(viaAccount: true), activate: auth.customerSession?.tenantCode == company.tenantCode);
    await syncCompanies(companies: r.companies);
    return r;
  }

  Future<void> _adopt(ConnectAccountAuthResult r, {String? activate}) async {
    final ok = await auth.setCustomerAccount(r.session);
    if (!ok) throw const ConnectAccountException(ConnectAccountError.staffSession);
    final joined = r.companySession;
    if (joined != null) await auth.addWalletSession(joined, activate: true);
    await syncCompanies(companies: r.companies);
    if (activate != null && auth.customerSession?.tenantCode != activate) await auth.setActiveWorkspace(activate);
  }

  void _requireNotStaff() {
    if (auth.isLoggedIn) throw const ConnectAccountException(ConnectAccountError.staffSession);
  }

  CustomerSession? _walletSession(String tenantCode) {
    for (final s in auth.customerWallet) {
      if (s.tenantCode == tenantCode) return s;
    }
    return null;
  }

  // ------------------------------------------------------------------ doanh nghiệp của tài khoản

  /// Khớp ví với danh sách doanh nghiệp của tài khoản: đổi thẻ cho doanh nghiệp đang hoạt động chưa có thẻ tài khoản trong ví (thay thẻ vào
  /// nhanh cùng doanh nghiệp nếu có), bỏ thẻ tài khoản của doanh nghiệp đã rời / tạm dừng. Lỗi từng doanh nghiệp được bỏ qua (lần sau thử lại).
  /// Trả danh sách doanh nghiệp (null khi không tải được).
  Future<List<ConnectAccountCompany>?> syncCompanies({List<ConnectAccountCompany>? companies}) async {
    final a = account;
    if (a == null || a.locked) return null;
    List<ConnectAccountCompany> list;
    try {
      list = companies ?? await withAccount(api.companies);
    } on ConnectAccountException catch (e) {
      debugPrint('[ConnectAccount] companies failed: $e');
      return null;
    }
    final active = {for (final c in list) if (c.isActive && c.tenantCode.isNotEmpty) c.tenantCode};
    for (final s in auth.customerWallet.where((s) => s.viaAccount && !active.contains(s.tenantCode)).toList()) {
      await auth.removeWalletSession(s.tenantCode);
    }
    final missing = [
      for (final code in active)
        if (!auth.customerWallet.any((s) => s.tenantCode == code && s.viaAccount)) code,
    ];
    for (var i = 0; i < missing.length; i += _exchangeBatch) {
      final batch = missing.skip(i).take(_exchangeBatch);
      final issued = await Future.wait([
        for (final code in batch)
          withAccount((t) => api.companyToken(t, code)).then<CustomerSession?>((s) => s).catchError((Object e) {
            debugPrint('[ConnectAccount] company token $code failed: $e');
            return null;
          }),
      ]);
      for (final s in issued) {
        if (s != null && account != null) await auth.addWalletSession(s.copyWith(viaAccount: true), activate: false);
      }
      if (account == null) break;
    }
    return list;
  }

  /// Thẻ doanh nghiệp con hết hạn mà không làm mới được: đổi thẻ mới từ tài khoản. Doanh nghiệp đã rời / chặn: bỏ khỏi ví. Lỗi mạng: null, giữ thẻ cũ.
  Future<CustomerSession?> reissueCompany(String tenantCode) async {
    if (account == null || account!.locked) return null;
    try {
      final s = await withAccount((t) => api.companyToken(t, tenantCode));
      await auth.addWalletSession(s.copyWith(viaAccount: true), activate: auth.customerSession?.tenantCode == tenantCode);
      return _walletSession(tenantCode);
    } on ConnectAccountException catch (e) {
      switch (e.error) {
        case ConnectAccountError.network:
        case ConnectAccountError.unavailable:
        case ConnectAccountError.rateLimited:
          return null;
        case ConnectAccountError.sessionExpired:
          // withAccount đã bỏ phiên tài khoản cùng các thẻ con.
          return null;
        default:
          await auth.removeWalletSession(tenantCode);
          return null;
      }
    }
  }

  /// Rời một doanh nghiệp của tài khoản (`account/companies/:mã/leave`) rồi bỏ khỏi ví. Lỗi mạng vẫn bỏ khỏi ví trên máy.
  Future<void> leaveCompany(String tenantCode) async {
    try {
      await withAccount((t) => api.leaveCompany(t, tenantCode));
    } catch (e) {
      debugPrint('[ConnectAccount] leave $tenantCode failed: $e');
    }
    await auth.removeWalletSession(tenantCode);
  }

  // ------------------------------------------------------------------ thẻ tài khoản

  /// Gọi [body] bằng thẻ tài khoản: thẻ sắp hết hạn thì làm mới trước; 401 thì làm mới MỘT lần rồi gọi lại. Làm mới bị từ chối: bỏ phiên
  /// tài khoản (và thẻ con) rồi ném [ConnectAccountError.sessionExpired]. Dùng cho mọi route `account/*` của phần Cài đặt (M1).
  Future<T> withAccount<T>(Future<T> Function(String accessToken) body) async {
    var a = account;
    if (a == null || a.locked) throw const ConnectAccountException(ConnectAccountError.sessionExpired);
    if (a.isExpired) a = await _refresh(a);
    try {
      return await body(a.accessToken);
    } on ConnectAccountException catch (e) {
      if (e.error != ConnectAccountError.sessionExpired) rethrow;
      final fresh = await _refresh(a);
      return body(fresh.accessToken);
    }
  }

  Future<ConnectAccountSession> _refresh(ConnectAccountSession stale) async {
    final fresh = await (_refreshing ??= _doRefresh(stale).whenComplete(() => _refreshing = null));
    if (fresh == null) throw const ConnectAccountException(ConnectAccountError.sessionExpired);
    return fresh;
  }

  Future<ConnectAccountSession?> _doRefresh(ConnectAccountSession stale) async {
    final current = account;
    if (current == null || current.locked) return null;
    // Lời gọi khác vừa làm mới xong: dùng luôn thẻ mới.
    if (current.accessToken != stale.accessToken && !current.isExpired) return current;
    final fresh = await api.refresh(current);
    if (fresh == null) {
      await auth.clearCustomerAccount();
      return null;
    }
    final next = fresh.copyWith(biometric: current.biometric, phone: current.phone);
    await auth.setCustomerAccount(next);
    return next;
  }

  /// Đăng xuất TÀI KHOẢN (thu hồi phiên tài khoản + thẻ doanh nghiệp con phía máy chủ); thẻ vào nhanh bằng link trên máy vẫn giữ.
  /// Đăng xuất hẳn khỏi app vẫn là `AuthProvider.logout()`.
  Future<void> logoutAccount() async {
    final a = account;
    if (a == null) return;
    if (!a.locked) {
      try {
        await api.logout(a.accessToken);
      } catch (e) {
        debugPrint('[ConnectAccount] logout failed: $e');
      }
    }
    await auth.clearCustomerAccount();
  }

  // ------------------------------------------------------------------ tiện ích cho màn hình

  Future<ConnectAccountTerms> currentTerms() => api.currentTerms();

  /// "Nhập mã mời": chuẩn hoá mã ngắn rồi tra máy chủ → link mời để mở (màn 1). Mã sai dạng / không tồn tại: [ConnectAccountError.inviteInvalid].
  Future<ConnectLink> resolveInviteCode(String raw) async {
    final code = normalizeInviteShortCode(raw);
    if (code == null) throw const ConnectAccountException(ConnectAccountError.invalid);
    final path = await api.resolveInviteCode(code);
    final link = ConnectLink.tryParsePath(path) ?? ConnectLink.tryParse(path);
    if (link == null || !link.isInvite) throw const ConnectAccountException(ConnectAccountError.inviteInvalid);
    return link;
  }

  /// Doanh nghiệp của [company] đã gắn tài khoản chưa (`GET me` → `hasAccount`): quyết định hiện lời nhắc "Tạo tài khoản…".
  Future<bool?> companyHasAccount(CustomerSession company) async => company.viaAccount ? true : api.companyHasAccount(company);

  /// Doanh nghiệp [company] đã gắn tài khoản chưa và tài khoản đó có mật khẩu chưa (thiếu thì máy chủ chặn chat).
  Future<({bool? hasAccount, bool? hasPassword})> companyAccountState(CustomerSession company) => api.companyAccountState(company);

  /// "Mật khẩu đăng nhập": bằng thẻ tài khoản khi có, không thì bằng thẻ doanh nghiệp đã nối ([company], quên mật khẩu → vào lại bằng link).
  Future<ConnectAccountPasswordStatus> passwordStatus({CustomerSession? company}) {
    final a = account;
    if (a != null && !a.locked) return withAccount((t) => api.passwordStatus(accessToken: t));
    return api.passwordStatus(company: company ?? auth.customerSession);
  }

  Future<ConnectAccountPasswordStatus> setPassword({required String newPassword, String? currentPassword, CustomerSession? company}) {
    final a = account;
    if (a != null && !a.locked) return withAccount((t) => api.setPassword(accessToken: t, newPassword: newPassword, currentPassword: currentPassword));
    return api.setPassword(company: company ?? auth.customerSession, newPassword: newPassword, currentPassword: currentPassword);
  }
}
