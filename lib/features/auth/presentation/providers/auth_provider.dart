import '../../../chat/data/services/chat_draft_store.dart';
import 'package:power_quality_analysis/core/i18n/app_i18n.dart';
import '../../../../core/permissions/hrm_permissions.dart';
import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart' show mapEquals;
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import '../../../notifications/data/services/push_notification_service.dart';
import '../../../finance/presentation/utils/finance_scope.dart';
import '../../../inventory/presentation/utils/inventory_scope.dart';
import '../../../crm/presentation/utils/crm_scope.dart';
import '../../../report/presentation/report_scope.dart';
import '../../../mail/presentation/mail_scope.dart';
import '../../../social/data/services/social_service.dart';
import '../../../workspace/presentation/controllers/workspace_controller.dart';
import '../../../../core/config/app_environment.dart';
import '../../../../core/security/tls_policy.dart';
import '../../../../core/storage/session_vault.dart';
import '../../../connect/data/connect_partner_push.dart';
import '../../../connect/data/connect_session_hooks.dart';
import '../../../connect/domain/connect_account.dart';
import '../../../connect/domain/connect_models.dart';
import '../../domain/session_kind.dart';
import '../../data/services/login_device_id.dart';
import 'dart:convert';
import '../../../../core/realtime/realtime_service.dart';
import '../../../dev_tools/data/dev_toolkit_controller.dart';
import '../../../../shared/widgets/user_avatar.dart';

class AuthProvider extends ChangeNotifier {
  static AuthProvider? instance;

  bool _isLoggedIn = false;
  // Phiên KHÁCH (ERP Connect): "ví phiên" các thẻ theo doanh nghiệp + doanh nghiệp đang mở + (tuỳ chọn) danh tính đã xác minh số.
  List<CustomerSession> _wallet = [];
  String? _activeTenant;
  CustomerIdentity? _verifiedIdentity;
  // Tài khoản khách dùng chung (số + mật khẩu): phiên tài khoản sinh ra các thẻ doanh nghiệp `viaAccount` trong ví.
  ConnectAccountSession? _account;
  Map<String, int> _unread = {};
  String? _kind; // 'tenant-user' | 'platform-admin'
  String? _userId;
  String? _tenantSlug;
  String? _fullName;
  String? _email;
  String? _tenantId;
  List<String> _roles = [];
  List<String> _permissions = [];
  String? _cookies;
  bool _isLoading = false;
  String? _errorMessage;

  /// Đã đăng nhập bằng tài khoản NHÂN VIÊN (ERP). Phiên khách KHÔNG làm cờ này thành true: mọi cổng kiểm `isLoggedIn`
  /// của ERP (khởi động, push, realtime, mở màn) vì thế tự đóng khi máy đang là phiên khách. Dùng [hasSession] để biết "có phiên nào".
  bool get isLoggedIn => _isLoggedIn;

  /// Loại phiên hiện tại. Một máy một phiên ở MVP.
  SessionKind get sessionKind => isCustomerSession ? SessionKind.customer : SessionKind.staff;
  /// Có phiên khách: còn thẻ doanh nghiệp trong ví, HOẶC đã đăng nhập tài khoản khách (kể cả khi chưa có doanh nghiệp nào / đang khoá chờ Face ID).
  bool get isCustomerSession => _wallet.isNotEmpty || _account != null;

  /// Phiên TÀI KHOẢN khách (null = chỉ có thẻ vào nhanh bằng link, hoặc không phải khách).
  ConnectAccountSession? get customerAccount => _account;

  /// Tài khoản bật Face ID / vân tay và chưa mở khoá trong lần chạy này: app hiện màn mở khoá thay vì vỏ khách.
  bool get customerAccountLocked => _account?.locked == true;

  /// Các thẻ theo doanh nghiệp trong ví của máy.
  List<CustomerSession> get customerWallet => List.unmodifiable(_wallet);

  /// Thẻ THEO DOANH NGHIỆP đang mở (null khi đang ở màn danh sách doanh nghiệp).
  CustomerSession? get customerSession {
    for (final s in _wallet) {
      if (s.tenantCode == _activeTenant) return s;
    }
    return null;
  }

  /// Thẻ danh tính đã xác minh số điện thoại (tuỳ chọn); null nếu khách chưa xác minh.
  CustomerIdentity? get customerVerifiedIdentity => _verifiedIdentity;

  /// Số tin chưa đọc của từng doanh nghiệp trong ví.
  Map<String, int> get customerUnread => Map.unmodifiable(_unread);

  /// [customerUnread] để nghe riêng: đổi số chưa đọc KHÔNG báo cho mọi người nghe của [AuthProvider] (cả app dựng lại theo từng tin mới).
  final ValueNotifier<Map<String, int>> customerUnreadListenable = ValueNotifier<Map<String, int>>(const {});

  void _publishUnread() {
    if (!mapEquals(customerUnreadListenable.value, _unread)) customerUnreadListenable.value = Map.unmodifiable(_unread);
  }
  bool get hasSession => _isLoggedIn || isCustomerSession;
  String? get kind => _kind;
  String? get userId => _userId;
  bool get isPlatformAdmin => _kind == 'platform-admin' || _roles.contains('platform-admin');
  bool get isTenantAdmin => _roles.contains('tenant-admin');
  bool get isAdmin => isPlatformAdmin || isTenantAdmin || canManageTenant;
  String? get tenantSlug => _tenantSlug;
  String? get fullName => _fullName;
  String? get email => _email;
  String? get tenantId => _tenantId;
  List<String> get roles => _roles;
  List<String> get permissions => _permissions;
  String? get cookies => _cookies;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;

  bool hasPermission(String permission) {
    if (isPlatformAdmin || isTenantAdmin) return true;
    return _permissions.contains(permission) || _permissions.contains('*');
  }

  bool hasRole(String role) {
    if (isPlatformAdmin) return true;
    return _roles.contains(role);
  }

  /// Same rule as the web `hasTenantAction`: `tenant.manage` implies every tenant action.
  bool get canManageTenant => isPlatformAdmin || _permissions.contains('tenant.manage') || _permissions.contains('*');
  bool hasTenantAction(String action) => canManageTenant || _permissions.contains(action);

  // Tenant shell pages (web tenant-shell.tsx): authorization needs tenant.manage; users / organization need their read action.
  bool get canViewRoles => canManageTenant;
  bool get canViewUsers => hasTenantAction('core.users.read');
  bool get canViewOrganization => hasTenantAction('core.organization.read');

  bool get canCreateUser => hasTenantAction('core.users.create');
  bool get canUpdateUser => hasTenantAction('core.users.update');
  bool get canDeleteUser => hasTenantAction('core.users.delete');
  bool get canCreateOrganization => hasTenantAction('core.organization.create');
  bool get canUpdateOrganization => hasTenantAction('core.organization.update');
  bool get canDeleteOrganization => hasTenantAction('core.organization.delete');

  bool get canManageAppearance =>
      canManageTenant || hasTenantAction('core.appearance.manage');

  // Lịch biểu (core.calendar.*): quyền cao bao hàm quyền thấp; tenant.manage bao hàm tất cả.
  bool get canManageCalendarSettings => hasTenantAction('core.calendar.settings');
  // Duyệt, điều chỉnh lịch điều xe KHÔNG suy từ quyền ở máy khách: do máy chủ tính theo cấu hình của Lịch biểu (trống = chỉ quản trị tenant), đọc cờ `CalendarScope.canDispatch`, `canApproveFleet`.
  bool get canManageCalendarEvents => hasTenantAction('core.calendar.event.manage');
  bool get canBookCalendarRooms => hasTenantAction('core.calendar.room.book');
  bool get canCreateCalendar => hasTenantAction('core.calendar.create');
  bool get canViewCalendarAll => hasTenantAction('core.calendar.view_all');
  bool get canViewCalendarTeam => canViewCalendarAll || hasTenantAction('core.calendar.view_team');
  bool get canViewCalendar =>
      canManageTenant ||
      hasTenantAction('core.calendar.read') ||
      canViewCalendarTeam ||
      canCreateCalendar ||
      canBookCalendarRooms ||
      canManageCalendarEvents ||
      canManageCalendarSettings;

  void clearError() {
    _errorMessage = null;
    notifyListeners();
  }

  static String get authBaseUrl => AppEnvironment.apiBaseUrl;

  final Dio _dio = Dio(BaseOptions(
    baseUrl: authBaseUrl,
    connectTimeout: const Duration(seconds: 8),
    receiveTimeout: const Duration(seconds: 12),
  ));

  /// Test thay `httpClientAdapter` để xem yêu cầu đăng nhập (header mã máy…).
  @visibleForTesting
  Dio get dioForTest => _dio;

  AuthProvider() {
    instance = this;
    // Chứng chỉ tự ký chỉ được chấp nhận ở dev/staging (xem TlsPolicy); production kiểm chứng chỉ chuẩn.
    (_dio.httpClientAdapter as IOHttpClientAdapter).createHttpClient = () => TlsPolicy.apply(HttpClient());
    init();
  }

  final Completer<void> _ready = Completer<void>();

  /// Hoàn tất khi đã đọc xong phiên đã lưu (nhân viên hoặc khách). Bấm thông báo lúc app tắt hẳn phải chờ mốc này trước khi định tuyến.
  Future<void> get ready => _ready.future;

  bool _restoring = false;

  /// Đang đọc phiên đã lưu lúc mở app (chưa biết là nhân viên hay khách): link mời Connect tới lúc này phải chờ [ready] mới định tuyến
  /// (nhân viên vào bằng tài khoản ERP, chưa đăng nhập thì lối khách).
  bool get restoringSession => _restoring;

  // Load persisted session
  Future<void> init() async {
    _restoring = true;
    try {
      await _initImpl();
    } finally {
      _restoring = false;
      if (!_ready.isCompleted) _ready.complete();
    }
  }

  Future<void> _initImpl() async {
    // Chuyển cookie phiên cũ (SharedPreferences) sang kho an toàn và xoá mật khẩu đã lưu thô.
    await SessionVault.migrateLegacy();
    final prefs = await SharedPreferences.getInstance();
    _isLoggedIn = prefs.getBool('is_logged_in') ?? false;
    _kind = prefs.getString('user_kind') ?? 'tenant-user';
    _userId = prefs.getString('user_id');
    _tenantSlug = prefs.getString('tenant_slug');
    _fullName = prefs.getString('full_name');
    _email = prefs.getString('email');
    _tenantId = prefs.getString('tenant_id');
    _roles = prefs.getStringList('roles') ?? [];
    _permissions = prefs.getStringList('permissions') ?? [];
    _cookies = await SessionVault.readCookies();
    _cachedCookies = _cookies;
    if (_isLoggedIn) {
      // Một máy một phiên: nếu còn sót phiên khách thì bỏ (nhân viên được ưu tiên).
      await SessionVault.clearAllCustomer();
    } else {
      await _restoreCustomerSession();
    }
    notifyListeners();

    // Phiên khách: KHÔNG chạy khởi động ERP (đăng ký push ERP, làm mới cookie nhân viên...).
    // If logged in, register push token & proactively refresh access token if expiring soon
    if (_isLoggedIn) {
      unawaited(PushNotificationService.instance.registerDeviceToken());
      unawaited(refreshIfExpiringSoon());
    }
  }

  Future<void> _restoreCustomerSession() async {
    try {
      final raw = await SessionVault.readCustomerWallet();
      if (raw == null) return;
      final map = jsonDecode(raw);
      if (map is! Map) throw const FormatException('wallet');
      _wallet = [for (final s in (map['sessions'] is List ? map['sessions'] as List : const [])) ?CustomerSession.tryParse(s)];
      _verifiedIdentity = CustomerIdentity.tryParse(map['identity']);
      _account = ConnectAccountSession.tryParse(map['account']);
      // Bật sinh trắc học: thẻ doanh nghiệp sinh từ tài khoản không được lưu (xem _persistWallet); còn sót thì bỏ, mở khoá xong đổi lại.
      if (_account?.biometric == true) _wallet = [..._wallet.where((s) => !s.viaAccount)];
      // Mất phiên tài khoản (ví cũ / hỏng): thẻ con của nó không dùng một mình.
      if (_account == null) _wallet = [..._wallet.where((s) => !s.viaAccount)];
      final active = map['active']?.toString();
      _activeTenant = _wallet.any((s) => s.tenantCode == active) ? active : null;
      if (_wallet.isEmpty && _account == null) {
        await SessionVault.clearAllCustomer();
        return;
      }
      _kind = null;
    } catch (e) {
      debugPrint('[AuthProvider] restore customer wallet failed: $e');
      await SessionVault.clearAllCustomer();
      _wallet = [];
      _activeTenant = null;
      _verifiedIdentity = null;
      _account = null;
    }
  }

  Future<void> _persistWallet() async {
    if (_wallet.isEmpty && _account == null) {
      await SessionVault.clearAllCustomer();
      return;
    }
    final account = _account;
    // Face ID / vân tay: thẻ tài khoản và thẻ doanh nghiệp sinh từ nó KHÔNG nằm trong ví; thẻ làm mới (đã quay vòng) ghi vào khoá riêng.
    final bio = account?.biometric == true;
    if (bio && !account!.locked && (account.refreshToken ?? '').isNotEmpty) {
      await SessionVault.writeCustomerBiometric(account.refreshToken!);
    }
    final saved = await SessionVault.writeCustomerWallet(jsonEncode({
      'sessions': [for (final s in _wallet) if (!(bio && s.viaAccount)) s.toJson()],
      'active': _activeTenant,
      if (_verifiedIdentity != null) 'identity': _verifiedIdentity!.toJson(),
      if (account != null) 'account': account.toJson(withTokens: !bio),
    }));
    if (!saved) debugPrint('[AuthProvider] customer wallet kept in memory only');
  }

  /// Ghi (hoặc thay) phiên TÀI KHOẢN khách. Trả `false` nếu máy đang có phiên nhân viên. [biometric] giữ nguyên lựa chọn cũ khi null.
  Future<bool> setCustomerAccount(ConnectAccountSession account) async {
    if (isLoggedIn) return false;
    final prev = _account;
    final keepBio = prev != null && prev.accountId == account.accountId && prev.biometric;
    // Đổi sang tài khoản KHÁC: thẻ doanh nghiệp của tài khoản cũ bỏ đi; Face ID của tài khoản cũ không áp cho tài khoản mới.
    if (prev != null && prev.accountId != account.accountId) {
      _wallet = [..._wallet.where((s) => !s.viaAccount)];
      if (_activeTenant != null && !_wallet.any((s) => s.tenantCode == _activeTenant)) _activeTenant = null;
      await SessionVault.clearCustomerBiometric();
    }
    _account = keepBio && !account.biometric ? account.copyWith(biometric: true) : account;
    _errorMessage = null;
    _kind = null;
    await _persistWallet();
    notifyListeners();
    return true;
  }

  /// Bật/tắt mở khoá bằng Face ID / vân tay cho phiên tài khoản trên máy này (gọi qua `ConnectAccountBiometric`).
  Future<void> setCustomerAccountBiometric(bool enabled) async {
    final a = _account;
    if (a == null || a.biometric == enabled) return;
    _account = a.copyWith(biometric: enabled);
    if (!enabled) await SessionVault.clearCustomerBiometric();
    await _persistWallet();
    notifyListeners();
  }

  /// Phiên tài khoản kết thúc (đăng xuất tài khoản, thẻ làm mới bị từ chối): bỏ tài khoản và mọi thẻ doanh nghiệp sinh từ nó; thẻ vào
  /// nhanh bằng link vẫn giữ. Không gọi máy chủ.
  Future<void> clearCustomerAccount() async {
    if (_account == null) return;
    _account = null;
    final removed = _wallet.where((s) => s.viaAccount).map((s) => s.tenantCode).toSet();
    _wallet = [..._wallet.where((s) => !s.viaAccount)];
    if (removed.contains(_activeTenant)) _activeTenant = null;
    for (final code in removed) {
      _unread.remove(code);
    }
    _publishUnread();
    await SessionVault.clearCustomerBiometric();
    await _persistWallet();
    notifyListeners();
  }

  /// Thêm (hoặc thay) thẻ THEO DOANH NGHIỆP vào "ví phiên" của máy (mỗi lần mở lời mời của một doanh nghiệp). Trả `false` nếu máy đang có
  /// phiên nhân viên (phải đăng xuất trước). Không tải quyền, phạm vi ERP hay đăng ký push ERP; chỉ giữ thông tin tối thiểu.
  Future<bool> addWalletSession(CustomerSession session, {bool activate = true}) async {
    if (isLoggedIn) return false;
    // Thẻ con của tài khoản phải có tài khoản đi kèm (không có thì là thẻ thường).
    if (session.viaAccount && _account == null) session = session.copyWith(viaAccount: false, joinedConversationId: session.joinedConversationId);
    _wallet = [..._wallet.where((s) => s.tenantCode != session.tenantCode), session];
    if (activate) _activeTenant = session.tenantCode;
    _errorMessage = null;
    await _persistWallet();
    if (activate) await _rememberTenant(session.tenantCode);
    notifyListeners();
    return true;
  }

  Future<void> _rememberTenant(String code) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(kConnectLastTenantKey, code);
    } catch (_) {}
  }

  /// Chuyển sang doanh nghiệp [tenantCode] đã có thẻ trong ví. Màn hình/bộ nhớ đệm của doanh nghiệp trước bị bỏ (CustomerShell dựng lại
  /// theo mã doanh nghiệp), không lẫn dữ liệu.
  Future<bool> setActiveWorkspace(String tenantCode) async {
    if (!_wallet.any((s) => s.tenantCode == tenantCode)) return false;
    _activeTenant = tenantCode;
    await _persistWallet();
    await _rememberTenant(tenantCode);
    notifyListeners();
    return true;
  }

  /// Về màn danh sách doanh nghiệp (không doanh nghiệp nào đang mở).
  Future<void> clearActiveWorkspace() async {
    if (_activeTenant == null) return;
    _activeTenant = null;
    await _persistWallet();
    notifyListeners();
  }

  /// Bỏ một doanh nghiệp khỏi ví (rời doanh nghiệp / thẻ hết hạn). Hết thẻ thì coi như đăng xuất khách.
  Future<void> removeWalletSession(String tenantCode) async {
    _wallet = [..._wallet.where((s) => s.tenantCode != tenantCode)];
    if (_activeTenant == tenantCode) _activeTenant = null;
    _unread.remove(tenantCode);
    _publishUnread();
    await _persistWallet();
    notifyListeners();
  }

  /// Ghi thẻ danh tính đã xác minh số và/hoặc số tin chưa đọc từng doanh nghiệp. Chỉ đổi số chưa đọc thì chỉ báo [customerUnreadListenable]
  /// (không dựng lại mọi màn nghe [AuthProvider] theo từng tin mới); số không đổi thì không báo gì.
  Future<void> updateCustomerWallet({CustomerIdentity? verifiedIdentity, Map<String, int>? unread}) async {
    if (_wallet.isEmpty) return;
    if (unread != null && !mapEquals(unread, _unread)) {
      _unread = Map.of(unread);
      _publishUnread();
    }
    if (verifiedIdentity != null) {
      _verifiedIdentity = verifiedIdentity;
      await _persistWallet();
      notifyListeners();
    }
  }

  /// Phiên khách hết hạn / bị thu hồi: xoá sạch cục bộ (không gọi máy chủ), quay về màn đầu.
  Future<void> expireCustomerSession() async {
    if (_wallet.isEmpty && _account == null) return;
    _wallet = [];
    _activeTenant = null;
    _verifiedIdentity = null;
    _account = null;
    _unread = {};
    _publishUnread();
    await SessionVault.clearAllCustomer();
    notifyListeners();
  }

  Future<void> _logoutCustomer() async {
    final wallet = List<CustomerSession>.of(_wallet);
    final identity = _verifiedIdentity;
    final account = _account;
    _isLoading = true;
    notifyListeners();
    try {
      await ConnectSessionHooks.onCustomerLogout(wallet, identity, account: account);
    } catch (_) {}
    try {
      await ChatDraftStore.instance.clearForCurrentUser();
    } catch (_) {}
    _wallet = [];
    _activeTenant = null;
    _verifiedIdentity = null;
    _account = null;
    _unread = {};
    _publishUnread();
    await SessionVault.clearAllCustomer();
    _isLoading = false;
    _errorMessage = null;
    notifyListeners();
  }

  /// Khoá SharedPreferences nhớ doanh nghiệp khách đã vào (chỉ là mã công khai, không phải bí mật).
  static const String kConnectLastTenantKey = 'connect_last_tenant_code';

  // Set tenant slug optionally
  Future<bool> setTenant(String inputUrl) async {
    _errorMessage = null;
    String cleanSlug = inputUrl.trim().toLowerCase();
    
    // Parse /t/tenant-slug/login or similar patterns
    final tPattern = RegExp(r'/t/([^/]+)');
    if (tPattern.hasMatch(cleanSlug)) {
      final match = tPattern.firstMatch(cleanSlug);
      if (match != null && match.groupCount >= 1) {
        cleanSlug = match.group(1)!;
      }
    }
    
    cleanSlug = cleanSlug
        .replaceAll('http://', '')
        .replaceAll('https://', '')
        .split('.')
        .first
        .split('/')
        .first;

    if (cleanSlug.isEmpty) {
      _errorMessage = 'core_misc.auth.invalid_tenant'.tr();
      notifyListeners();
      return false;
    }

    _tenantSlug = cleanSlug;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('tenant_slug', _tenantSlug!);
    notifyListeners();
    return true;
  }

  // Perform login — strictly 1 request per tap (no automatic double-request fallback)
  Future<bool> login({
    required String email,
    required String password,
    String? portal,
    String? tenantSlug,
  }) async {
    if (_isLoading) return false;
    // Một máy một phiên: đang là khách thì phải đăng xuất khách trước khi đăng nhập nhân viên.
    if (isCustomerSession) return false;
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    final cleanEmail = email.trim();
    final String targetPortal =
        portal ?? (cleanEmail.toLowerCase().endsWith('@platform.local') ? 'platform' : 'tenant');

    final bool success = await _executeLoginAttempt(
      email: cleanEmail,
      password: password,
      portal: targetPortal,
      tenantSlug: tenantSlug,
    );

    _isLoading = false;
    notifyListeners();
    return success;
  }

  Future<bool> _executeLoginAttempt({
    required String email,
    required String password,
    required String portal,
    String? tenantSlug,
  }) async {
    try {
      final Map<String, dynamic> requestBody = {
        'email': email,
        'password': password,
        'portal': portal,
      };

      if (tenantSlug != null && tenantSlug.trim().isNotEmpty) {
        requestBody['tenantSlug'] = tenantSlug.trim().toLowerCase();
      } else if (_tenantSlug != null && _tenantSlug!.trim().isNotEmpty && portal == 'tenant') {
        requestBody['tenantSlug'] = _tenantSlug!.trim().toLowerCase();
      }

      // Mã máy (giữ qua đăng xuất): nhật ký biết lần đăng nhập sai đến từ máy của ai.
      final response = await _dio.post(
        '/api/auth/v1/login',
        data: requestBody,
        options: Options(headers: {LoginDeviceId.header: await LoginDeviceId.get()}),
      );

      if (response.statusCode == 200 && response.data != null) {
        final data = response.data;
        final principal = data['principal'];
        
        if (principal == null) {
          throw Exception('core_misc.auth.no_credentials'.tr());
        }

        _kind = principal['kind']?.toString() ?? (portal == 'platform' ? 'platform-admin' : 'tenant-user');
        _userId = principal['userId']?.toString() ?? principal['id']?.toString() ?? principal['sub']?.toString();
        _fullName = principal['displayName']?.toString() ?? principal['fullName']?.toString() ?? (portal == 'platform' ? 'Platform Super Admin' : 'Người dùng');
        _email = principal['email']?.toString() ?? email;
        _tenantId = principal['tenantId']?.toString();
        _tenantSlug = principal['tenantSlug']?.toString() ?? (portal == 'platform' ? 'PLATFORM' : 'SVN');
        _isLoggedIn = true;
        DevToolkitController.instance.reset();
        
        final List<dynamic> rolesList = principal['roles'] ?? [];
        _roles = rolesList.map((r) => r.toString()).toList();

        final List<dynamic> permsList = principal['permissions'] ?? [];
        _permissions = permsList.map((p) => p.toString()).toList();

        // Extract cookies
        final List<String>? setCookies = response.headers['set-cookie'];
        if (setCookies != null && setCookies.isNotEmpty) {
          _cookies = setCookies.map((c) => c.split(';').first).join('; ');
        }

        // Persist to SharedPreferences
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool('is_logged_in', true);
        await prefs.setString('user_kind', _kind ?? 'tenant-user');
        if (_userId != null) await prefs.setString('user_id', _userId!);
        await prefs.setString('full_name', _fullName ?? '');
        await prefs.setString('email', _email ?? '');
        await prefs.setString('tenant_id', _tenantId ?? '');
        await prefs.setString('tenant_slug', _tenantSlug ?? '');
        await prefs.setStringList('roles', _roles);
        await prefs.setStringList('permissions', _permissions);
        if (_cookies != null) {
          _cachedCookies = _cookies;
          await SessionVault.writeCookies(_cookies!);
        }
        // Mật khẩu KHÔNG được lưu trên máy: phiên được giữ bằng refresh token trong cookie (kho an toàn).

        // Register FCM device token with Backend on successful login
        unawaited(PushNotificationService.instance.registerDeviceToken());

        return true;
      }
      return false;
    } on DioException catch (e) {
      debugPrint("DioException ($portal): ${e.toString()}");
      final statusCode = e.response?.statusCode;
      final serverMessage = (e.response?.data is Map && e.response!.data['message'] != null)
          ? e.response!.data['message'].toString().trim()
          : '';
      if (statusCode == 429) {
        _errorMessage = serverMessage.isNotEmpty
            ? serverMessage
            : 'Đăng nhập sai quá nhiều lần nên tạm bị chặn. Vui lòng thử lại sau ít phút hoặc liên hệ quản trị viên để mở khoá.';
      } else if (e.type == DioExceptionType.connectionTimeout || e.type == DioExceptionType.receiveTimeout) {
        _errorMessage = 'core_misc.auth.timeout'.tr();
      } else if (e.type == DioExceptionType.connectionError) {
        _errorMessage = 'core_misc.auth.conn_error'.tr(args: {'url': AuthProvider.authBaseUrl});
      } else if (serverMessage.isNotEmpty) {
        _errorMessage = serverMessage;
      } else {
        _errorMessage = 'core_misc.auth.bad_credentials'.tr();
      }
      return false;
    } catch (e) {
      debugPrint("Login General Error ($portal): ${e.toString()}");
      _errorMessage = e.toString().replaceAll('Exception:', '').trim();
      return false;
    }
  }

  // Clear tenant selection
  Future<void> clearTenant() async {
    FinanceScope.instance.reset();
    InventoryScope.instance.reset();
    CrmScope.instance.reset();
    ReportScope.instance.reset();
    MailScope.instance.reset();
    WorkspaceController.clearCache();
    SocialService().clearDirectoryCache();
    RealtimeService.instance.reset();
    PeopleAvatarDirectory.instance.reset();
    DevToolkitController.instance.reset();
    _tenantSlug = null;
    _errorMessage = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('tenant_slug');
    notifyListeners();
  }

  // Perform logout
  Future<void> logout() async {
    if (isCustomerSession) {
      await _logoutCustomer();
      return;
    }
    _isLoading = true;
    notifyListeners();

    // Xoá nháp tin nhắn chưa gửi của tài khoản này khỏi máy.
    try {
      await ChatDraftStore.instance.clearForCurrentUser();
    } catch (_) {}

    // Gỡ thiết bị khỏi các doanh nghiệp mình là khách bằng tài khoản ERP (cầu nối cần phiên nhân viên: làm TRƯỚC khi đăng xuất).
    try {
      await ConnectPartnerPush.instance.unregisterAll().timeout(const Duration(seconds: 6));
    } catch (_) {}

    try {
      await PushNotificationService.instance.unregisterDeviceToken();
    } catch (_) {}

    try {
      if (_cookies != null) {
        await _dio.post(
          '/api/auth/v1/logout',
          options: Options(
            headers: {
              'cookie': _cookies,
              'x-csrf-token': _getCsrfToken(),
            },
          ),
        );
      }
    } catch (_) {
      // Ignore network errors on logout
    }

    HrmCapabilities.instance.clear();
    FinanceScope.instance.reset();
    InventoryScope.instance.reset();
    CrmScope.instance.reset();
    ReportScope.instance.reset();
    MailScope.instance.reset();
    WorkspaceController.clearCache();
    SocialService().clearDirectoryCache();
    RealtimeService.instance.reset();
    PeopleAvatarDirectory.instance.reset();
    DevToolkitController.instance.reset();
    _isLoggedIn = false;
    _kind = null;
    _fullName = null;
    _email = null;
    _tenantId = null;
    _tenantSlug = null;
    _roles = [];
    _permissions = [];
    _cookies = null;
    _isLoading = false;
    _errorMessage = null;

    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('is_logged_in');
    await prefs.remove('user_kind');
    await prefs.remove('full_name');
    await prefs.remove('email');
    await prefs.remove('tenant_id');
    await prefs.remove('tenant_slug');
    await prefs.remove('roles');
    await prefs.remove('permissions');
    _cachedCookies = null;
    _lastRefreshTime = null;
    _lastRefreshSucceeded = false;
    await SessionVault.clearCookies();

    final rememberMe = prefs.getBool('saved_remember_me') ?? true;
    if (!rememberMe) {
      await prefs.remove('saved_login_email');
    }
    await prefs.remove('saved_login_password');
    await prefs.remove('saved_login_portal');
    
    notifyListeners();
  }

  // Extract ep_csrf from stored cookies string for POST requests
  String _getCsrfToken() {
    return extractCsrf(_cookies);
  }

  static String extractCookieValue(String? cookies, String name) {
    if (cookies == null || cookies.isEmpty) return '';
    final prefix = '$name=';
    for (final part in cookies.split(';')) {
      final trimmed = part.trim();
      if (trimmed.startsWith(prefix)) {
        return trimmed.substring(prefix.length).trim();
      }
    }
    return '';
  }

  static String extractCsrf(String? cookies) => extractCookieValue(cookies, 'ep_csrf');

  /// Hạn của token truy cập (epoch ms). Máy chủ ghi cookie `ep_access_exp` (xem `platform-identity.controller.ts`); bản app
  /// cũ đọc nhầm tên `ep_access_expiry` nên KHÔNG BAO GIỜ làm mới trước hạn: socket bắt tay bằng cookie đã hết hạn (400) và
  /// lùi dần tới 30 giây, cuộc gọi đến hết chuông trước khi nối lại. Thứ tự: `ep_access_exp`, tên cũ, rồi `exp` trong JWT.
  static int? extractAccessExpiryMs(String? cookies) {
    for (final name in const ['ep_access_exp', 'ep_access_expiry']) {
      final value = int.tryParse(extractCookieValue(cookies, name));
      if (value != null && value > 0) return value;
    }
    return jwtExpiryMs(extractCookieValue(cookies, 'ep_access'));
  }

  /// `exp` (giây) trong phần thân JWT → epoch ms; không phải JWT / không đọc được thì `null`.
  static int? jwtExpiryMs(String token) {
    final parts = token.split('.');
    if (parts.length != 3 || parts[1].isEmpty) return null;
    try {
      final body = jsonDecode(utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))));
      final exp = body is Map ? body['exp'] : null;
      if (exp is num && exp > 0) return (exp * 1000).toInt();
    } catch (_) {}
    return null;
  }

  /// Bộ cookie [candidate] mang token truy cập hạn muộn hơn [than] (isolate khác đã làm mới phiên).
  static bool isNewerSession(String candidate, {required String? than}) {
    final next = extractAccessExpiryMs(candidate);
    if (next == null) return false;
    final current = extractAccessExpiryMs(than);
    return current == null || next > current;
  }

  /// True when the access token expiry is known and within [leadMargin] (~5 min) of expiry.
  static bool isAccessTokenExpiringSoon(
    String? cookies, {
    Duration leadMargin = const Duration(minutes: 5),
  }) {
    final expiryMs = extractAccessExpiryMs(cookies);
    if (expiryMs == null) return false;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    return nowMs >= expiryMs - leadMargin.inMilliseconds;
  }

  static String? _cachedCookies;

  // Static helper to get cookies for API requests (RAM-cached to avoid SharedPreferences I/O per request)
  static Future<String?> getStoredCookies() async {
    if (_cachedCookies != null && _cachedCookies!.isNotEmpty) return _cachedCookies;
    if (instance?._cookies != null && instance!._cookies!.isNotEmpty) {
      _cachedCookies = instance!._cookies;
      return _cachedCookies;
    }
    _cachedCookies = await SessionVault.readCookies();
    return _cachedCookies;
  }

  // Static helper to merge and update cookies from response headers
  static Future<void> updateCookiesFromSetCookie(List<String>? setCookies) async {
    if (setCookies == null || setCookies.isEmpty) return;
    try {
      final existingCookies = await getStoredCookies();
      final Map<String, String> cookieMap = {};

      if (existingCookies != null && existingCookies.isNotEmpty) {
        for (var part in existingCookies.split('; ')) {
          final idx = part.indexOf('=');
          if (idx > 0) {
            cookieMap[part.substring(0, idx).trim()] = part.substring(idx + 1).trim();
          }
        }
      }

      for (var sc in setCookies) {
        final mainPart = sc.split(';').first;
        final idx = mainPart.indexOf('=');
        if (idx > 0) {
          cookieMap[mainPart.substring(0, idx).trim()] = mainPart.substring(idx + 1).trim();
        }
      }

      final merged = cookieMap.entries.map((e) => '${e.key}=${e.value}').join('; ');
      if (merged == existingCookies) return;
      _cachedCookies = merged;
      if (instance != null) {
        instance!._cookies = merged;
      }
      await SessionVault.writeCookies(merged);
    } catch (e) {
      debugPrint('[AuthProvider] Error updating cookies: $e');
    }
  }

  static DateTime? _lastRefreshTime;
  static bool _lastRefreshSucceeded = false;
  static bool _isRefreshing = false;
  static Completer<bool>? _refreshCompleter;

  /// Proactively refresh session when `ep_access_expiry` is within ~5 minutes.
  static Future<bool> refreshIfExpiringSoon() async {
    final cookies = await getStoredCookies();
    if (cookies == null || cookies.isEmpty) return false;
    if (!isAccessTokenExpiringSoon(cookies)) return true;
    return refreshSession();
  }

  /// Single-flight rotating refresh via `POST /api/auth/v1/refresh`.
  /// - Only 1 refresh runs at a time (concurrent callers await the same Completer).
  /// - Immediately persists new rotating cookies (`ep_access`, refresh, `ep_csrf`, `ep_access_expiry`).
  /// - On HTTP 401, clears session so user must log in again (never loops).
  static Future<bool> refreshSession() async {
    if (_isRefreshing && _refreshCompleter != null) {
      return _refreshCompleter!.future;
    }
    if (_lastRefreshSucceeded &&
        _lastRefreshTime != null &&
        DateTime.now().difference(_lastRefreshTime!).inSeconds < 2) {
      return true;
    }

    _isRefreshing = true;
    _lastRefreshSucceeded = false;
    final completer = Completer<bool>();
    _refreshCompleter = completer;

    try {
      var cookies = await getStoredCookies();
      // Isolate khác (nền FCM / thông báo) có thể vừa xoay phiên và ghi vào kho: dùng bản đó thay vì gửi mã làm mới cũ (máy chủ
      // coi là dùng lại mã → đăng xuất). Bản trong kho còn hạn thì khỏi làm mới.
      try {
        final vault = await SessionVault.readCookies();
        if (vault != null && vault.isNotEmpty && vault != cookies && isNewerSession(vault, than: cookies)) {
          _cachedCookies = vault;
          if (instance != null) instance!._cookies = vault;
          cookies = vault;
          if (!isAccessTokenExpiringSoon(vault, leadMargin: const Duration(minutes: 1))) {
            _lastRefreshTime = DateTime.now();
            _lastRefreshSucceeded = true;
            completer.complete(true);
            return true;
          }
        }
      } catch (_) {}
      if (cookies == null || cookies.isEmpty) {
        completer.complete(false);
        return false;
      }

      final csrf = extractCsrf(cookies);
      final standaloneDio = Dio(BaseOptions(
        baseUrl: authBaseUrl,
        connectTimeout: const Duration(seconds: 10),
        receiveTimeout: const Duration(seconds: 15),
        validateStatus: (status) => status != null && status < 500,
      ));
      (standaloneDio.httpClientAdapter as IOHttpClientAdapter).createHttpClient = () => TlsPolicy.apply(HttpClient());

      final headers = <String, dynamic>{
        'cookie': cookies,
        'Origin': authBaseUrl,
        'Referer': '$authBaseUrl/applications',
      };
      if (csrf.isNotEmpty) {
        headers['x-csrf-token'] = csrf;
      }

      final response = await standaloneDio.post(
        '/api/auth/v1/refresh',
        options: Options(headers: headers),
      );

      final status = response.statusCode ?? 0;
      if (status >= 200 && status < 300) {
        final setCookies = response.headers['set-cookie'];
        if (setCookies != null && setCookies.isNotEmpty) {
          await updateCookiesFromSetCookie(setCookies);
        }
        final data = response.data;
        if (data is Map && data['principal'] is Map && instance != null) {
          final principal = data['principal'] as Map;
          final prefs = await SharedPreferences.getInstance();
          final uid = principal['userId']?.toString() ??
              principal['id']?.toString() ??
              principal['sub']?.toString();
          if (uid != null && uid.isNotEmpty) {
            instance!._userId = uid;
            await prefs.setString('user_id', uid);
          }
          if (principal['displayName'] != null || principal['fullName'] != null) {
            instance!._fullName =
                principal['displayName']?.toString() ?? principal['fullName']?.toString();
          }
          if (principal['email'] != null) {
            instance!._email = principal['email'].toString();
          }
          if (principal['tenantId'] != null) {
            instance!._tenantId = principal['tenantId'].toString();
          }
          if (principal['tenantSlug'] != null) {
            instance!._tenantSlug = principal['tenantSlug'].toString();
          }
          if (principal['roles'] is List) {
            instance!._roles = (principal['roles'] as List).map((r) => r.toString()).toList();
          }
          if (principal['permissions'] is List) {
            instance!._permissions =
                (principal['permissions'] as List).map((p) => p.toString()).toList();
          }
          instance!._isLoggedIn = true;
          instance!.notifyListeners();
        }
        _lastRefreshTime = DateTime.now();
        _lastRefreshSucceeded = true;
        completer.complete(true);
        return true;
      }

      if (status == 401 || status == 403) {
        debugPrint('[AuthProvider] refreshSession returned $status — forcing re-login.');
        await _clearExpiredSession();
      }
      completer.complete(false);
      return false;
    } catch (e) {
      debugPrint('[AuthProvider] refreshSession failed: $e');
      if (!completer.isCompleted) {
        completer.complete(false);
      }
      return false;
    } finally {
      _isRefreshing = false;
      _refreshCompleter = null;
    }
  }

  static Future<void> _clearExpiredSession() async {
    _cachedCookies = null;
    _lastRefreshTime = null;
    _lastRefreshSucceeded = false;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('is_logged_in');
      await SessionVault.clearCookies();
    } catch (_) {}
    if (instance != null) {
      instance!._cookies = null;
      instance!._isLoggedIn = false;
      instance!.notifyListeners();
    }
  }

  /// Backwards-compatible alias for callers still invoking `AuthProvider.silentRelogin()`.
  static Future<bool> silentRelogin() => refreshSession();

  // Self-service password change (POST /auth/v1/password)
  Future<Map<String, dynamic>> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final res = await _dio.post(
        '/api/auth/v1/password',
        data: {
          'currentPassword': currentPassword,
          'newPassword': newPassword,
        },
        options: Options(
          headers: {
            if (_cookies != null) 'cookie': _cookies,
            'x-csrf-token': _getCsrfToken(),
          },
          validateStatus: (status) => status != null && status < 500,
        ),
      );

      _isLoading = false;
      if (res.statusCode == 200 || res.statusCode == 204) {
        final setCookies = res.headers['set-cookie'];
        if (setCookies != null && setCookies.isNotEmpty) {
          await updateCookiesFromSetCookie(setCookies);
        }
        notifyListeners();
        return {'success': true, 'message': 'core_misc.auth.pwd_changed'.tr()};
      } else {
        final data = res.data;
        String msg = 'core_misc.auth.pwd_change_failed'.tr();
        if (data is Map && data['message'] != null) {
          msg = data['message'].toString();
        }
        _errorMessage = msg;
        notifyListeners();
        return {'success': false, 'message': msg};
      }
    } catch (e) {
      _isLoading = false;
      _errorMessage = e.toString();
      notifyListeners();
      return {'success': false, 'message': 'core_misc.auth.server_conn_error'.tr(args: {'error': e.toString()})};
    }
  }
}
