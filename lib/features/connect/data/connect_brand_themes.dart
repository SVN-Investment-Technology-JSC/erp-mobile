import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/theme/web_theme/connect_customer_palette.dart';
import '../personal/domain/personal_models.dart' show kPersonalTenantCode;
import 'connect_services.dart';

/// Màu ERP của từng DOANH NGHIỆP cho màn khách ERP Connect (cùng nguồn cấu hình giao diện với ERP nhân viên: `portal/:mã` → `theme.vars`).
///
/// Giữ trong bộ nhớ + đĩa theo mã doanh nghiệp: mở lại app / chuyển qua lại giữa các doanh nghiệp dùng ngay bản đã lưu (không nháy màu mặc
/// định), rồi hỏi máy chủ bản mới (không quá 2 phút một lần). Không hỏi được thì giữ bản đã lưu; máy chủ cũ chưa có `theme` = mặc định ERP.
/// Vùng Cá nhân (`ca-nhan`) và lúc chưa biết doanh nghiệp luôn là mặc định ERP.
class ConnectBrandThemes extends ChangeNotifier {
  ConnectBrandThemes._();

  static final ConnectBrandThemes instance = ConnectBrandThemes._();

  @visibleForTesting
  ConnectBrandThemes.forTest({this.fetcher});

  static const String _prefix = 'connect.brand.v1.';
  static const Duration _staleAfter = Duration(minutes: 2);

  /// Thay lời gọi máy chủ (test): trả `theme.vars` (`{}` = mặc định) hoặc null khi lỗi.
  Future<Map<String, Object?>?> Function(String tenantCode)? fetcher;

  final Map<String, CxPalette> _mem = {};
  final Map<String, DateTime> _fetchedAt = {};
  final Map<String, Future<void>> _loading = {};

  /// Không có màu riêng: chưa biết doanh nghiệp, vùng Cá nhân.
  static bool isNeutral(String? tenantCode) {
    final c = (tenantCode ?? '').trim().toLowerCase();
    return c.isEmpty || c == kPersonalTenantCode;
  }

  static String _key(String code) => code.trim().toLowerCase();

  /// Gọi trước `runApp`: nạp mọi bảng màu đã lưu vào bộ nhớ (vào doanh nghiệp không nháy màu mặc định).
  Future<void> init() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      for (final k in prefs.getKeys()) {
        if (!k.startsWith(_prefix)) continue;
        final p = CxPalette.fromSignature(prefs.getString(k));
        if (p != null) _mem[k.substring(_prefix.length)] = p;
      }
    } catch (_) {}
  }

  /// Bảng đã biết của doanh nghiệp (null = chưa nạp lần nào).
  CxPalette? cached(String? tenantCode) => isNeutral(tenantCode) ? null : _mem[_key(tenantCode!)];

  /// Bảng để vẽ ngay: đã lưu, không thì mặc định ERP.
  CxPalette paletteOf(String? tenantCode) => cached(tenantCode) ?? CxPalette.erpDefault;

  /// Nạp (nếu cũ) bảng của doanh nghiệp: bản đĩa trước, rồi máy chủ. Báo người nghe khi bảng đổi.
  Future<void> ensure(String? tenantCode, {bool force = false}) {
    if (isNeutral(tenantCode)) return Future.value();
    final code = _key(tenantCode!);
    final at = _fetchedAt[code];
    if (!force && at != null && DateTime.now().difference(at) < _staleAfter) return Future.value();
    return _loading[code] ??= _load(code).whenComplete(() => _loading.remove(code));
  }

  Future<void> _load(String code) async {
    if (!_mem.containsKey(code)) {
      try {
        final prefs = await SharedPreferences.getInstance();
        final p = CxPalette.fromSignature(prefs.getString('$_prefix$code'));
        if (p != null) _set(code, p);
      } catch (_) {}
    }
    Map<String, Object?>? vars;
    try {
      vars = await (fetcher ?? _fetch)(code);
    } catch (_) {
      vars = null;
    }
    if (vars == null) return; // lỗi mạng: giữ bản đang có
    _fetchedAt[code] = DateTime.now();
    final next = CxPalette.fromVars(vars);
    _set(code, next);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('$_prefix$code', next.signature);
    } catch (_) {}
  }

  static Future<Map<String, Object?>?> _fetch(String code) => (ConnectServices.instance..ensureReady()).auth.portalTheme(code);

  void _set(String code, CxPalette p) {
    if (_mem[code]?.signature == p.signature) return;
    _mem[code] = p;
    notifyListeners();
  }

  /// Đặt sẵn bảng (test, xem trước).
  @visibleForTesting
  void seed(String tenantCode, CxPalette palette, {bool fresh = true}) {
    final code = _key(tenantCode);
    _mem[code] = palette;
    if (fresh) _fetchedAt[code] = DateTime.now();
    notifyListeners();
  }

  @visibleForTesting
  void clear() {
    _mem.clear();
    _fetchedAt.clear();
    _loading.clear();
  }
}
