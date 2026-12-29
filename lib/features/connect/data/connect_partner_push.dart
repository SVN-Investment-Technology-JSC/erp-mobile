import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../../core/config/app_environment.dart';
import '../domain/connect_partner.dart';
import '../../call/domain/partner_call_notice.dart';
import 'connect_services.dart';

/// Push của các doanh nghiệp mình là khách bằng tài khoản ERP (docs/connect-tai-khoan-erp.md mục 3.3): thiết bị đăng ký FCM với TỪNG doanh nghiệp
/// (`partner/<mã-dn>/devices`), gắn với phiên cầu nối ở doanh nghiệp đó nên worker của doanh nghiệp đó gửi thẳng về app. Đăng ký lại mỗi lần
/// đăng ký push ERP (mở app, đổi token) và ngay sau khi vào doanh nghiệp mới; gỡ khi đăng xuất ERP. Không đụng push ERP của công ty mình.
class ConnectPartnerPush {
  ConnectPartnerPush({ConnectPartnerRepository Function()? repository, String? platform})
    : _repository = repository ?? (() => (ConnectServices.instance..ensureReady()).partner),
      _platform = platform;

  static ConnectPartnerPush instance = ConnectPartnerPush();

  final ConnectPartnerRepository Function() _repository;
  final String? _platform;
  String? _token;

  /// Doanh nghiệp đã đăng ký với token hiện tại (gỡ đúng các nơi này khi đăng xuất).
  final Set<String> _registered = {};

  String get platformName {
    final p = _platform;
    if (p != null) return p;
    try {
      return Platform.isIOS ? 'ios' : 'android';
    } catch (_) {
      return 'android';
    }
  }

  @visibleForTesting
  Set<String> get registered => Set.unmodifiable(_registered);

  /// Đăng ký [token] với mọi doanh nghiệp mình là khách. Lỗi của một doanh nghiệp không chặn doanh nghiệp khác.
  Future<void> registerAll(String token) async {
    final t = token.trim();
    if (t.isEmpty || !AppEnvironment.connectStaffEnabled) return;
    if (_token != t) _registered.clear();
    _token = t;
    List<ConnectPartnerTenant> tenants;
    try {
      tenants = await _repository().tenants(force: true);
    } catch (e) {
      debugPrint('[ConnectPartnerPush] tenants failed: $e');
      return;
    }
    // Doanh nghiệp mình là khách: cuộc gọi phía khách của họ chỉ báo thông báo thường, không bật màn nghe máy (isolate nền / native đọc lại).
    await rememberCallTenants({for (final x in tenants) x.tenantCode: x.tenantName});
    for (final tenant in tenants) {
      await _register(tenant.tenantCode, t);
    }
  }

  /// Ghi danh sách doanh nghiệp cho đường cuộc gọi khi app ở nền / đã tắt ([PartnerCallTenantsStore]); thay được khi thử nghiệm.
  @visibleForTesting
  static Future<void> Function(Map<String, String> tenants) rememberCallTenants = PartnerCallTenantsStore.remember;

  @visibleForTesting
  static Future<void> Function() clearCallTenants = PartnerCallTenantsStore.clear;

  /// Vừa vào doanh nghiệp [tenantCode]: đăng ký ngay token đã biết (chưa có token, vd. chưa cho phép thông báo, thì thôi).
  Future<void> registerTenant(String tenantCode, {String tenantName = ''}) async {
    await rememberCallTenants({tenantCode.toLowerCase(): tenantName});
    final t = _token;
    if (t == null || t.isEmpty) return;
    await _register(tenantCode.toLowerCase(), t);
  }

  Future<void> _register(String code, String token) async {
    try {
      await _repository().registerDevice(code, token: token, platform: platformName);
      _registered.add(code);
    } catch (e) {
      debugPrint('[ConnectPartnerPush] register $code failed: $e');
    }
  }

  /// Đăng xuất ERP: gỡ thiết bị ở mọi doanh nghiệp đã đăng ký (lỗi mạng bỏ qua).
  Future<void> unregisterAll() async {
    await clearCallTenants();
    final t = _token;
    final codes = Set.of(_registered);
    _registered.clear();
    _token = null;
    if (t == null || t.isEmpty) return;
    for (final code in codes) {
      try {
        await _repository().unregisterDevice(code, token: t);
      } catch (e) {
        debugPrint('[ConnectPartnerPush] unregister $code failed: $e');
      }
    }
  }
}
