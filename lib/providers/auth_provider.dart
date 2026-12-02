import 'package:power_quality_analysis/core/i18n/app_i18n.dart';
import '../core/permissions/hrm_permissions.dart';
import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import '../services/push_notification_service.dart';
import '../features/finance/presentation/utils/finance_scope.dart';
import '../features/inventory/presentation/utils/inventory_scope.dart';
import '../features/crm/presentation/utils/crm_scope.dart';
import '../features/workspace/presentation/controllers/workspace_controller.dart';
import '../core/config/app_environment.dart';
import '../core/realtime/realtime_service.dart';
import '../features/dev_tools/data/dev_toolkit_controller.dart';
import '../widgets/user_avatar.dart';

class AuthProvider extends ChangeNotifier {
  static AuthProvider? instance;

  bool _isLoggedIn = false;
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

  bool get isLoggedIn => _isLoggedIn;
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

  // Lịch biểu (core.calendar.*): quyền cao bao hàm quyền thấp; tenant.manage bao hàm tất cả.
  bool get canManageCalendarSettings => hasTenantAction('core.calendar.settings');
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

  AuthProvider() {
    instance = this;
    // Ignore SSL certificate errors for dev server
    (_dio.httpClientAdapter as IOHttpClientAdapter).createHttpClient = () {
      final client = HttpClient();
      client.badCertificateCallback = (X509Certificate cert, String host, int port) => true;
      return client;
    };
    init();
  }

  // Load persisted session
  Future<void> init() async {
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
    _cookies = prefs.getString('session_cookies');
    notifyListeners();

    // If logged in and saved credentials exist, trigger silent renewal to ensure fresh session
    if (_isLoggedIn) {
      unawaited(PushNotificationService.instance.registerDeviceToken());
      final savedEmail = prefs.getString('saved_login_email');
      final savedPassword = prefs.getString('saved_login_password');
      if (savedEmail != null && savedEmail.isNotEmpty && savedPassword != null && savedPassword.isNotEmpty) {
        silentRelogin();
      }
    }
  }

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

  // Perform unified login with automatic portal discovery and fallback
  Future<bool> login({
    required String email,
    required String password,
    String? portal,
    String? tenantSlug,
  }) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    final cleanEmail = email.trim();
    // Intelligent auto-detection of initial portal if not explicitly provided
    final String initialPortal = portal ?? (cleanEmail.toLowerCase().endsWith('@platform.local') ? 'platform' : 'tenant');

    bool success = await _executeLoginAttempt(
      email: cleanEmail,
      password: password,
      portal: initialPortal,
      tenantSlug: tenantSlug,
    );

    // If failed on tenant with bad credentials, transparently attempt platform portal as fallback
    if (!success && initialPortal == 'tenant') {
      final platformSuccess = await _executeLoginAttempt(
        email: cleanEmail,
        password: password,
        portal: 'platform',
        tenantSlug: tenantSlug,
      );
      if (platformSuccess) {
        success = true;
      }
    }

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

      final response = await _dio.post(
        '/api/auth/v1/login',
        data: requestBody,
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
          await prefs.setString('session_cookies', _cookies!);
        }
        
        // Save login credentials for seamless silent background renewal
        await prefs.setString('saved_login_email', email);
        await prefs.setString('saved_login_password', password);
        await prefs.setString('saved_login_portal', portal);

        // Register FCM device token with Backend on successful login
        unawaited(PushNotificationService.instance.registerDeviceToken());

        return true;
      }
      return false;
    } on DioException catch (e) {
      debugPrint("DioException ($portal): ${e.toString()}");
      if (e.type == DioExceptionType.connectionTimeout || e.type == DioExceptionType.receiveTimeout) {
        _errorMessage = 'core_misc.auth.timeout'.tr();
      } else if (e.type == DioExceptionType.connectionError) {
        _errorMessage = 'core_misc.auth.conn_error'.tr(args: {'url': AuthProvider.authBaseUrl});
      } else if (e.response != null && e.response!.data != null && e.response!.data['message'] != null) {
        _errorMessage = e.response!.data['message'].toString();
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
    WorkspaceController.clearCache();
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
    _isLoading = true;
    notifyListeners();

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
    WorkspaceController.clearCache();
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
    await prefs.remove('session_cookies');

    final rememberMe = prefs.getBool('saved_remember_me') ?? true;
    if (!rememberMe) {
      await prefs.remove('saved_login_email');
      await prefs.remove('saved_login_password');
      await prefs.remove('saved_login_portal');
    }
    
    notifyListeners();
  }

  // Extract ep_csrf from stored cookies string for POST requests
  String _getCsrfToken() {
    return extractCsrf(_cookies);
  }

  static String extractCsrf(String? cookies) {
    if (cookies == null || cookies.isEmpty) return '';
    final parts = cookies.split('; ');
    for (var part in parts) {
      if (part.startsWith('ep_csrf=')) {
        return part.substring('ep_csrf='.length);
      }
    }
    return '';
  }

  static String? _cachedCookies;

  // Static helper to get cookies for API requests (RAM-cached to avoid SharedPreferences I/O per request)
  static Future<String?> getStoredCookies() async {
    if (_cachedCookies != null && _cachedCookies!.isNotEmpty) return _cachedCookies;
    if (instance?._cookies != null && instance!._cookies!.isNotEmpty) {
      _cachedCookies = instance!._cookies;
      return _cachedCookies;
    }
    final prefs = await SharedPreferences.getInstance();
    _cachedCookies = prefs.getString('session_cookies');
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
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('session_cookies', merged);
    } catch (e) {
      debugPrint('[AuthProvider] Error updating cookies: $e');
    }
  }

  static DateTime? _lastSilentReloginTime;
  static bool _isSilentRelogging = false;
  static Completer<bool>? _silentReloginCompleter;

  // Silent automatic background login to renew session seamlessly
  static Future<bool> silentRelogin() async {
    if (_isSilentRelogging && _silentReloginCompleter != null) {
      debugPrint('[AuthProvider] silentRelogin: Another silent relogin already in progress. Waiting for its result...');
      return _silentReloginCompleter!.future;
    }
    if (_lastSilentReloginTime != null && DateTime.now().difference(_lastSilentReloginTime!).inSeconds < 5) {
      return false;
    }

    _isSilentRelogging = true;
    final completer = Completer<bool>();
    _silentReloginCompleter = completer;
    _lastSilentReloginTime = DateTime.now();

    try {
      final prefs = await SharedPreferences.getInstance();
      final savedEmail = prefs.getString('saved_login_email');
      final savedPassword = prefs.getString('saved_login_password');
      final savedPortal = prefs.getString('saved_login_portal') ?? 'tenant';
      final savedTenantSlug = prefs.getString('tenant_slug');

      if (savedEmail == null || savedEmail.trim().isEmpty || savedPassword == null || savedPassword.trim().isEmpty) {
        debugPrint('[AuthProvider] silentRelogin: No saved credentials found.');
        completer.complete(false);
        return false;
      }

      debugPrint('[AuthProvider] silentRelogin: Attempting silent renewal for $savedEmail...');
      final standaloneDio = Dio(BaseOptions(
        baseUrl: authBaseUrl,
        connectTimeout: const Duration(seconds: 10),
        receiveTimeout: const Duration(seconds: 15),
      ));
      (standaloneDio.httpClientAdapter as IOHttpClientAdapter).createHttpClient = () {
        final client = HttpClient();
        client.badCertificateCallback = (X509Certificate cert, String host, int port) => true;
        return client;
      };

      final Map<String, dynamic> body = {
        'email': savedEmail.trim(),
        'password': savedPassword,
        'portal': savedPortal,
      };
      if (savedTenantSlug != null && savedTenantSlug.isNotEmpty && savedPortal == 'tenant') {
        body['tenantSlug'] = savedTenantSlug.trim().toLowerCase();
      }

      final response = await standaloneDio.post('/api/auth/v1/login', data: body);
      if (response.statusCode == 200 && response.data != null) {
        final data = response.data;
        final principal = data['principal'];
        if (principal != null) {
          final setCookies = response.headers['set-cookie'];
          if (setCookies != null && setCookies.isNotEmpty) {
            final newCookies = setCookies.map((c) => c.split(';').first).join('; ');
            _cachedCookies = newCookies;
            await prefs.setString('session_cookies', newCookies);
            if (instance != null) {
              instance!._cookies = newCookies;
              instance!._isLoggedIn = true;
              final uid = principal['userId']?.toString() ?? principal['id']?.toString() ?? principal['sub']?.toString();
              if (uid != null) {
                instance!._userId = uid;
                await prefs.setString('user_id', uid);
              }
              instance!._fullName = principal['displayName']?.toString() ?? principal['fullName']?.toString();
              instance!._email = principal['email']?.toString() ?? savedEmail;
              instance!._tenantId = principal['tenantId']?.toString();
              instance!._tenantSlug = principal['tenantSlug']?.toString() ?? savedTenantSlug;
              final List<dynamic> rolesList = principal['roles'] ?? [];
              instance!._roles = rolesList.map((r) => r.toString()).toList();
              final List<dynamic> permsList = principal['permissions'] ?? [];
              instance!._permissions = permsList.map((p) => p.toString()).toList();
              instance!.notifyListeners();
            }
          }
          debugPrint('[AuthProvider] silentRelogin: Session renewed successfully!');
          completer.complete(true);
          return true;
        }
      }
      completer.complete(false);
    } catch (e) {
      debugPrint('[AuthProvider] silentRelogin failed: $e');
      if (!completer.isCompleted) {
        completer.complete(false);
      }
    } finally {
      _isSilentRelogging = false;
      _silentReloginCompleter = null;
    }
    return false;
  }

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
