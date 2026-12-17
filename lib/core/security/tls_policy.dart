import 'dart:io';

import '../config/app_environment.dart';

/// Chính sách kiểm chứng chỉ TLS của toàn app.
///
/// - Production (build Release, hoặc `APP_ENV=prod`): LUÔN kiểm chứng chỉ chuẩn, không có ngoại lệ.
/// - Dev/staging (chỉ build Debug/Profile): chấp nhận chứng chỉ tự ký để chạy với máy chủ thử nghiệm.
/// - Dù ở môi trường nào, máy chủ production thật (`erp.svndts.com`) không bao giờ được bỏ qua kiểm chứng chỉ.
class TlsPolicy {
  TlsPolicy._();

  /// Dùng để thay bằng giá trị cố định trong test.
  static bool Function()? debugAllowSelfSignedOverride;

  static bool get allowSelfSigned {
    final override = debugAllowSelfSignedOverride;
    if (override != null) return override();
    return !AppEnvironment.isProduction;
  }

  /// Quyết định cho `HttpClient.badCertificateCallback`: `true` = vẫn chấp nhận chứng chỉ không hợp lệ.
  static bool acceptBadCertificate(String host) {
    if (!allowSelfSigned) return false;
    final prodHosts = {
      Uri.tryParse(AppEnvironment.productionBaseUrl)?.host.toLowerCase(),
      Uri.tryParse(AppEnvironment.connectPortalProductionUrl)?.host.toLowerCase(),
    };
    return !prodHosts.contains(host.toLowerCase());
  }

  /// Gắn chính sách vào một `HttpClient` (callback chỉ chạy khi chứng chỉ không hợp lệ).
  static HttpClient apply(HttpClient client) {
    client.badCertificateCallback = (X509Certificate cert, String host, int port) => acceptBadCertificate(host);
    return client;
  }

  /// Callback dạng hàm cho nơi cần truyền thẳng (ví dụ `badCertificateCallback = TlsPolicy.callback`).
  static bool callback(X509Certificate cert, String host, int port) => acceptBadCertificate(host);
}
