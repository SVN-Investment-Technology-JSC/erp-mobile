import 'package:flutter/foundation.dart';

import '../../../core/config/app_environment.dart';
import '../../auth/presentation/providers/auth_provider.dart';
import '../domain/connect_repositories.dart';
import 'connect_services.dart';

/// Quyết định nhân viên có thấy tab "Khách hàng" không: cần ĐỦ ba điều kiện
/// 1) kênh khách bật ở bản build (`AppEnvironment.connectEnabled`),
/// 2) có quyền `connect.inbox.view` (cấu hình trên web, theo cách app kiểm quyền hiện có),
/// 3) máy chủ đã bật tính năng cho doanh nghiệp (`ConnectInboxRepository.isFeatureEnabled`).
class ConnectInboxAccess {
  ConnectInboxAccess._();

  static const String viewPermission = 'connect.inbox.view';
  static const String managePermission = 'connect.inbox.manage';
  static const String invitePermission = 'connect.invite.manage';

  static bool canView(AuthProvider auth) =>
      auth.isLoggedIn && !auth.isCustomerSession && auth.hasTenantAction(viewPermission);

  /// Nút "Mời khách" (quyền cấu hình trên web).
  static bool canInvite(AuthProvider auth) => auth.isLoggedIn && auth.hasTenantAction(invitePermission);

  static bool canManage(AuthProvider auth) => auth.isLoggedIn && auth.hasTenantAction(managePermission);

  static final Map<String, bool> _featureCache = {};

  @visibleForTesting
  static void resetCache() => _featureCache.clear();

  static String _key(AuthProvider auth) => '${auth.tenantId ?? auth.tenantSlug ?? ''}|${auth.userId ?? ''}';

  /// Kết quả đã biết (đồng bộ, để vẽ tab ngay lần mở sau); null là chưa biết.
  static bool? cachedVisible(AuthProvider auth) {
    if (!AppEnvironment.connectEnabled || !canView(auth)) return false;
    return _featureCache[_key(auth)];
  }

  /// Thiếu quyền hoặc tắt build -> false KHÔNG gọi máy chủ. Lỗi mạng -> false (ẩn, không làm vỡ hub).
  static Future<bool> resolve(AuthProvider auth, {ConnectInboxRepository? repository}) async {
    if (!AppEnvironment.connectEnabled || !canView(auth)) return false;
    try {
      final repo = repository ?? (ConnectServices.instance..ensureReady()).inbox;
      final enabled = await repo.isFeatureEnabled();
      _featureCache[_key(auth)] = enabled;
      return enabled;
    } catch (_) {
      return false;
    }
  }
}
