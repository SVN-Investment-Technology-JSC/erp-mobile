import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../presentation/providers/auth_provider.dart';
import '../login_theme.dart';

/// Giữ giao diện trang đăng nhập chung của nền tảng (cùng cấu hình với web).
///
/// Mở màn đăng nhập: dùng ngay bản đã lưu lần trước (không có thì mặc định giống web), rồi hỏi máy chủ bản mới nhất
/// (`GET /api/platform/v1/public/login-theme`, công khai, không gửi phiên, chờ ngắn). Máy chủ lỗi/chậm/trả sai thì giữ bản đang
/// dùng, nên màn đăng nhập không bao giờ hỏng vì việc này.
class LoginThemeService extends ChangeNotifier {
  LoginThemeService._();

  static final LoginThemeService instance = LoginThemeService._();

  @visibleForTesting
  LoginThemeService.forTest({this.fetcher});

  static const String cacheKey = 'login_theme.v1';
  static const Duration _staleAfter = Duration(minutes: 2);
  static const Duration _timeout = Duration(seconds: 4);

  /// Thay lời gọi máy chủ trong test: trả thân JSON (hoặc null khi lỗi).
  @visibleForTesting
  Future<Object?> Function()? fetcher;

  LoginThemeData _data = LoginThemeData.defaults;
  bool _cacheRead = false;
  DateTime? _fetchedAt;
  Future<void>? _loading;
  Dio? _dio;

  LoginThemeData get data => _data;

  /// Đã đọc bộ nhớ đệm (từ đây [data] là bản đã lưu hoặc mới hơn).
  bool get cacheRead => _cacheRead;

  /// Đọc bản đã lưu (một lần mỗi phiên chạy app). Gọi sớm được (trước `runApp`) để màn đăng nhập có màu đúng ngay khung đầu.
  Future<void> init() async {
    if (_cacheRead) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(cacheKey);
      if (!_cacheRead && raw != null && raw.isNotEmpty) {
        _set(LoginThemeData.parse(jsonDecode(raw)));
      }
    } catch (_) {
      // Bản lưu hỏng: dùng mặc định, lần hỏi máy chủ sau sẽ ghi đè.
    }
    if (!_cacheRead) {
      _cacheRead = true;
      notifyListeners();
    }
  }

  /// Bản đã lưu trước, rồi hỏi máy chủ (bỏ qua nếu vừa hỏi trong 2 phút, trừ khi [force]).
  Future<void> load({bool force = false}) async {
    await init();
    final at = _fetchedAt;
    if (!force && at != null && DateTime.now().difference(at) < _staleAfter) return;
    return _loading ??= _refresh().whenComplete(() => _loading = null);
  }

  Future<void> _refresh() async {
    // Phiên khách (ERP Connect) không gọi API ERP.
    if (AuthProvider.instance?.isCustomerSession == true) return;
    final body = await (fetcher ?? _fetch)();
    _fetchedAt = DateTime.now();
    // Chỉ nhận thân đúng hình dạng; sai thì giữ bản đang dùng (không lùi về mặc định vì một lần máy chủ trả lạ).
    if (body is! Map || body['vars'] is! Map || body['texts'] is! Map || body['show'] is! Map) return;
    final next = LoginThemeData.parse(body);
    _set(next);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(cacheKey, jsonEncode(next.toJson()));
    } catch (_) {}
  }

  Future<Object?> _fetch() async {
    try {
      // Dio riêng, KHÔNG qua ApiClientHelper: không cookie, không token, không tự làm mới phiên.
      final dio = _dio ??= Dio(
        BaseOptions(
          baseUrl: AuthProvider.authBaseUrl,
          connectTimeout: _timeout,
          sendTimeout: _timeout,
          receiveTimeout: _timeout,
          responseType: ResponseType.json,
        ),
      );
      final res = await dio.get<Object?>(kLoginThemeEndpoint, options: Options(validateStatus: (s) => s != null && s < 500));
      final data = res.data;
      if (res.statusCode != 200) return null;
      return data is String ? jsonDecode(data) : data;
    } catch (_) {
      return null;
    }
  }

  void _set(LoginThemeData next) {
    _cacheRead = true;
    if (jsonEncode(next.toJson()) == jsonEncode(_data.toJson())) return;
    _data = next;
    notifyListeners();
  }

  /// Về trạng thái ban đầu (test).
  @visibleForTesting
  void resetForTest({Future<Object?> Function()? fetcher}) {
    this.fetcher = fetcher;
    _data = LoginThemeData.defaults;
    _cacheRead = false;
    _fetchedAt = null;
    _loading = null;
  }
}
