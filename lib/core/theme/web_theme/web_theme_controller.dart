import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../features/auth/presentation/providers/auth_provider.dart';
import '../../network/api_client_helper.dart';
import 'brand_slot_icons.dart';
import 'ep_color.dart';
import 'web_theme_data.dart';
import 'web_theme_refresh.dart';

/// Giữ cấu hình giao diện của CÔNG TY đang đăng nhập, lấy từ web, áp dụng cho toàn app.
///
/// Web là nơi cấu hình (Quản trị → Giao diện, theo từng tenant); mobile chỉ đọc theo: mở app dùng bản đã lưu của công ty (không
/// nháy giao diện mặc định), rồi hỏi máy chủ bản mới nhất; quay lại app sau một lúc thì hỏi lại. Web đổi gì thì mobile đổi theo
/// mà không cần ra bản mới. Máy chủ chưa có phần `native` thì dựng từ biến CSS
/// (`css.vars`) web đã trả; không có cả hai thì giữ nguyên.
class WebThemeController extends ChangeNotifier with WidgetsBindingObserver {
  WebThemeController._();

  static final WebThemeController instance = WebThemeController._();

  @visibleForTesting
  WebThemeController.forTest({this.fetcher});

  static const String _cachePrefix = 'web_theme.native.v1.';
  static const String _lastTenantKey = 'web_theme.last_tenant';
  static const Duration _staleAfter = Duration(minutes: 2);

  /// Thay lời gọi máy chủ trong test; trả về thân JSON của `GET /api/platform/v1/theme` (hoặc null khi lỗi).
  @visibleForTesting
  Future<Object?> Function()? fetcher;

  WebThemeData _data = WebThemeData.defaults;
  String? _tenantId;
  DateTime? _fetchedAt;
  Future<void>? _loading;
  bool _observing = false;
  Dio? _dio;

  WebThemeData get data => _data;
  String? get tenantId => _tenantId;

  /// Gọi trước `runApp`: áp ngay cấu hình đã lưu của công ty dùng gần nhất.
  Future<void> init() async {
    _observe();
    try {
      final prefs = await SharedPreferences.getInstance();
      final last = prefs.getString(_lastTenantKey);
      if (last != null && last.isNotEmpty) {
        _tenantId = last;
        final cached = _readCache(prefs, last);
        if (cached != null) _apply(cached, repaint: false);
      }
    } catch (_) {}
  }

  /// Đăng nhập / đổi công ty: dùng bản đã lưu của công ty đó rồi hỏi máy chủ. `null` (đăng xuất) giữ giao diện đang dùng,
  /// như web giữ giao diện ở màn đăng nhập.
  Future<void> bindTenant(String? tenantId) async {
    _observe();
    if (tenantId == null || tenantId.isEmpty) return;
    if (tenantId == _tenantId) {
      await refresh();
      return;
    }
    _tenantId = tenantId;
    _fetchedAt = null;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (_tenantId != tenantId) return;
      await prefs.setString(_lastTenantKey, tenantId);
      _apply(_readCache(prefs, tenantId) ?? WebThemeData.defaults, repaint: true);
    } catch (_) {}
    await refresh(force: true);
  }

  /// Hỏi máy chủ cấu hình mới nhất (bỏ qua nếu vừa hỏi trong 2 phút, trừ khi [force]).
  Future<void> refresh({bool force = false}) {
    final at = _fetchedAt;
    if (!force && at != null && DateTime.now().difference(at) < _staleAfter) return Future.value();
    return _loading ??= _load().whenComplete(() => _loading = null);
  }

  Future<void> _load() async {
    final tenant = _tenantId;
    // Phiên khách (ERP Connect) không có cấu hình giao diện nhân viên.
    if (tenant == null || AuthProvider.instance?.isCustomerSession == true) return;
    final body = await (fetcher ?? _fetch)();
    if (tenant != _tenantId) return;
    _fetchedAt = DateTime.now();
    if (body is! Map) return;
    // Máy chủ chưa có `native` thì dựng từ biến CSS của web (`css.vars`); không có cả hai thì giữ nguyên.
    final native = WebThemeData.nativeJsonOf(body);
    final next = WebThemeData.tryParse(native);
    if (next == null) return;
    _apply(next, repaint: true);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('$_cachePrefix$tenant', jsonEncode(native));
    } catch (_) {}
  }

  Future<Object?> _fetch() async {
    try {
      final dio = _dio ??= () {
        final d = Dio(BaseOptions(
          baseUrl: AuthProvider.authBaseUrl,
          connectTimeout: const Duration(seconds: 10),
          receiveTimeout: const Duration(seconds: 15),
        ));
        ApiClientHelper.configureDio(d);
        return d;
      }();
      final res = await dio.get<Object?>(
        '/api/platform/v1/theme',
        options: Options(validateStatus: (s) => s != null && s < 500),
      );
      return res.statusCode == 200 ? res.data : null;
    } catch (_) {
      return null;
    }
  }

  static WebThemeData? _readCache(SharedPreferences prefs, String tenantId) {
    final raw = prefs.getString('$_cachePrefix$tenantId');
    if (raw == null || raw.isEmpty) return null;
    try {
      return WebThemeData.tryParse(jsonDecode(raw));
    } catch (_) {
      return null;
    }
  }

  /// Đổi cấu hình (test, xem trước).
  @visibleForTesting
  void applyForTest(WebThemeData next) => _apply(next, repaint: false);

  void _apply(WebThemeData next, {required bool repaint}) {
    if (next.signature == _data.signature) return;
    final colorsChanged = !_sameRamps(next, _data);
    _data = next;
    EpColorRuntime.apply(next.overriddenRamps);
    notifyListeners();
    // Màu hằng trong mã không tự báo đổi: vẽ lại cả app (giữ màn đang mở).
    if (repaint && colorsChanged) WebThemeRefresh.schedule();
  }

  static bool _sameRamps(WebThemeData a, WebThemeData b) {
    final ra = a.overriddenRamps, rb = b.overriddenRamps;
    if (ra.length != rb.length) return false;
    for (final e in ra.entries) {
      final other = rb[e.key];
      if (other == null || !mapEquals(other, e.value)) return false;
    }
    return true;
  }

  void _observe() {
    if (_observing) return;
    _observing = true;
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed || AuthProvider.instance?.isLoggedIn != true) return;
    refresh();
    if (identical(this, instance)) BrandSlotService.instance.refresh();
  }
}
