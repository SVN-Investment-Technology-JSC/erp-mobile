import 'package:flutter/foundation.dart';

import '../domain/connect_account.dart';
import '../domain/connect_models.dart';
import '../call/connect_call_log.dart';
import 'api/connect_account_api.dart';
import 'connect_push_registrar.dart';
import 'connect_services.dart';

/// Việc phải làm khi phiên KHÁCH kết thúc (gọi từ AuthProvider): gỡ thiết bị nhận push của kênh khách và huỷ mọi thẻ
/// phía máy chủ (phiên tài khoản + thẻ vào nhanh). Lỗi mạng bị bỏ qua: đăng xuất phía máy luôn thành công.
class ConnectSessionHooks {
  ConnectSessionHooks._();

  static Future<void> onCustomerLogout(List<CustomerSession> wallet, CustomerIdentity? identity, {ConnectAccountSession? account}) async {
    final services = ConnectServices.instance..ensureReady();
    try {
      await ConnectPushRegistrar.instance.unregister();
    } catch (e) {
      debugPrint('[Connect] unregister push failed: $e');
    }
    await ConnectCallLog.instance.clear();
    // Phiên tài khoản: `account/logout` thu hồi luôn mọi thẻ doanh nghiệp con của nó.
    if (account != null && !account.locked) {
      try {
        await ConnectAccountApis.current.logout(account.accessToken);
      } catch (e) {
        debugPrint('[Connect] account logout failed: $e');
      }
    }
    for (final session in wallet) {
      if (session.viaAccount && account != null && !account.locked) continue;
      try {
        await services.auth.leaveWorkspace(session);
      } catch (e) {
        debugPrint('[Connect] server logout failed: $e');
      }
    }
  }
}
