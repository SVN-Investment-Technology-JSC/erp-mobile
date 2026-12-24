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
  static const String stagingBaseUrl = productionBaseUrl;

  /// Cổng khách hàng ERP Connect (subdomain riêng, cookie tách hẳn khỏi ERP). Chủ dự án chốt 16/12/2026.
  static const String connectPortalProductionUrl = 'https://connect.svndts.com';
  static const String _connectUrlRaw = String.fromEnvironment('CONNECT_BASE_URL', defaultValue: '');
  /// Liên kết cửa hàng ứng dụng đưa vào tin mời khách (đổi bằng `--dart-define=APP_STORE_URL=...`, `PLAY_STORE_URL=...`).
  static const String appStoreUrl = String.fromEnvironment('APP_STORE_URL', defaultValue: 'https://apps.apple.com/vn/app/svn-erp/id6833822060');
  static const String playStoreUrl = String.fromEnvironment('PLAY_STORE_URL', defaultValue: 'https://play.google.com/store/apps/details?id=com.savina.enterprise.platform');

  static const String _connectEnabledRaw = String.fromEnvironment('CONNECT_ENABLED', defaultValue: '');
  static const String _connectStaffEnabledRaw = String.fromEnvironment('CONNECT_STAFF_ENABLED', defaultValue: '');
  static const String _connectMockRaw = String.fromEnvironment('CONNECT_USE_MOCK', defaultValue: '');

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

  /// Địa chỉ cổng khách (API `/api/connect/...`, realtime, link mời). Đổi bằng `--dart-define=CONNECT_BASE_URL=https://...`.
  static String get connectBaseUrl {
    if (_connectUrlRaw.trim().isNotEmpty) {
      return _connectUrlRaw.trim().replaceAll(RegExp(r'/+$'), '');
    }
    return connectPortalProductionUrl;
  }

  /// Bật lối "Khách hàng" và tab "Khách hàng". Mặc định tắt ở production cho tới khi API thật sẵn sàng
  /// (`--dart-define=CONNECT_ENABLED=true` khi build thật); bật sẵn ở dev/staging để thử.
  static bool get connectEnabled {
    final v = _connectEnabledRaw.trim().toLowerCase();
    if (v == 'true' || v == '1') return true;
    if (v == 'false' || v == '0') return false;
    return !isProduction;
  }

  /// Phía NHÂN VIÊN của Connect (mời khách, khách của mình trong danh sách chat, tab Khách hàng theo quyền). Khác [connectEnabled]
  /// (lối đăng nhập "Khách hàng"): bản phát hành bật sẵn, vì máy chủ đã kiểm tính năng theo từng doanh nghiệp (`feature.connect`)
  /// và quyền. Tắt bằng `--dart-define=CONNECT_STAFF_ENABLED=false` hoặc `CONNECT_ENABLED=false`.
  static bool get connectStaffEnabled {
    for (final raw in [_connectStaffEnabledRaw, _connectEnabledRaw]) {
      final v = raw.trim().toLowerCase();
      if (v == 'false' || v == '0') return false;
    }
    return true;
  }

  /// Host cổng khách, dùng để nhận diện link mời / App Links.
  static String get connectHost => Uri.tryParse(connectBaseUrl)?.host.toLowerCase() ?? '';

  /// Cờ dùng bản repository giả cho kênh khách (chưa nối API thật). Mặc định BẬT cho tới khi backend chốt hợp đồng;
  /// build thật chuyển bằng `--dart-define=CONNECT_USE_MOCK=false`. Production không bao giờ dùng mock.
  static bool get connectUseMock {
    if (isProduction) return false;
    final v = _connectMockRaw.trim().toLowerCase();
    return v != 'false' && v != '0';
  }
}
