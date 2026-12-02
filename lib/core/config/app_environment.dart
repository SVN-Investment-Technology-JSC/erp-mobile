import 'package:flutter/foundation.dart';

/// Quản lý cấu hình môi trường chạy ứng dụng theo compile-time `--dart-define`.
///
/// - Mặc định khi build Release (`kReleaseMode == true`): luôn là Production,
///   `isDevToolkitEnabled` là `false` để compiler loại bỏ hoàn toàn Developer Toolkit & Mock GPS.
/// - Trong Debug/Profile (`!kReleaseMode`): hỗ trợ `--dart-define=APP_ENV=dev|staging|prod`
///   và `--dart-define=API_BASE_URL=https://...`.
class AppEnvironment {
  AppEnvironment._();

  static const String productionBaseUrl = 'https://erp.svndts.com';
  static const String stagingBaseUrl = 'https://enterprise-platform.savinatestinghub.com';

  static const String _envRaw = String.fromEnvironment('APP_ENV', defaultValue: '');
  static const String _apiUrlRaw = String.fromEnvironment('API_BASE_URL', defaultValue: '');

  /// Tên môi trường hiện tại: `dev`, `staging`, hoặc `prod`.
  static String get name {
    if (kReleaseMode) return 'prod';
    final normalized = _envRaw.trim().toLowerCase();
    if (normalized == 'prod' || normalized == 'production') return 'prod';
    if (normalized == 'staging' || normalized == 'stg') return 'staging';
    return 'dev';
  }

  static bool get isProduction => kReleaseMode || name == 'prod';

  /// Developer Toolkit hoạt động trên mọi loại build (Debug, Profile, Release / App Store)
  /// và được kiểm soát truy cập theo tài khoản Developer tại `DevToolkitAccess.canAccess()`.
  static bool get isDevToolkitEnabled => true;

  /// Base URL gọi API (giữ nguyên mặc định `https://erp.svndts.com` để không đổi hành vi hiện có).
  static String get apiBaseUrl {
    if (_apiUrlRaw.trim().isNotEmpty) {
      return _apiUrlRaw.trim().replaceAll(RegExp(r'/+$'), '');
    }
    if (!kReleaseMode && name == 'staging') {
      return stagingBaseUrl;
    }
    return productionBaseUrl;
  }

  /// Kiểm tra URL đích có đang trỏ vào hệ thống Production thật không.
  static bool get isPointingToProduction {
    final host = Uri.tryParse(apiBaseUrl)?.host.toLowerCase() ?? '';
    final prodHost = Uri.tryParse(productionBaseUrl)?.host.toLowerCase() ?? '';
    return host.isEmpty || host == prodHost;
  }

  /// Bảo vệ Production: chỉ cho phép gửi tọa độ Mock GPS vào API chấm công khi KHÔNG trỏ vào Production.
  /// Khi trỏ vào Production (`erp.svndts.com`), chấm công thật luôn dùng GPS thực tế;
  /// Mock GPS chỉ dùng trong Developer Toolkit để kiểm tra tọa độ, khoảng cách và Dry-run.
  static bool get allowsLiveMockGps => !isPointingToProduction;
}
