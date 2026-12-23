import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../data/api/connect_password_api.dart';
import '../../domain/connect_models.dart';
import '../../domain/connect_password.dart';
import '../connect_style.dart';

/// Đăng nhập KHÁCH từ màn đăng nhập chung (ô "Email hoặc số điện thoại"): số + mật khẩu -> thẻ doanh nghiệp vào ví (như vào bằng
/// link mời). Số khớp nhiều doanh nghiệp thì hỏi khách chọn rồi gửi lại kèm mã doanh nghiệp.
class CustomerPasswordLoginFlow {
  CustomerPasswordLoginFlow({required this.auth, required this.chooseTenant, ConnectPasswordApi? api}) : _api = api;

  final AuthProvider auth;

  /// Hỏi khách chọn doanh nghiệp; null = huỷ.
  final Future<ConnectTenantChoice?> Function(List<ConnectTenantChoice> tenants) chooseTenant;
  final ConnectPasswordApi? _api;

  ConnectPasswordApi get api => _api ?? ConnectPasswordApis.current;

  /// Trả thẻ đã vào ví; null khi khách huỷ bước chọn doanh nghiệp. Ném [ConnectPasswordException].
  Future<CustomerSession?> run({required String phone, required String password}) async {
    // Một máy một phiên: đang đăng nhập nhân viên thì không thêm thẻ khách.
    if (auth.isLoggedIn) throw const ConnectPasswordException(ConnectPasswordError.staffSession);
    var result = await api.login(phone: phone, password: password);
    if (result is ConnectPasswordLoginChoose) {
      final picked = await chooseTenant(result.tenants);
      if (picked == null) return null;
      result = await api.login(phone: phone, password: password, tenantCode: picked.tenantCode);
    }
    if (result is! ConnectPasswordLoginOk) throw const ConnectPasswordException(ConnectPasswordError.unavailable);
    final ok = await auth.addWalletSession(result.session);
    if (!ok) throw const ConnectPasswordException(ConnectPasswordError.staffSession);
    return result.session;
  }
}

/// Khoá dịch cho lỗi đăng nhập / đặt mật khẩu.
String connectPasswordErrorKey(ConnectPasswordError e) => switch (e) {
  ConnectPasswordError.invalidCredentials => 'connect.login.error.password',
  ConnectPasswordError.wrongCurrent => 'connect.account.password.error_current',
  ConnectPasswordError.phoneTaken => 'connect.account.password.error_phone_taken',
  ConnectPasswordError.invalid => 'connect.login.error.invalid',
  ConnectPasswordError.rateLimited => 'connect.login.error.rate',
  ConnectPasswordError.network => 'connect.login.error.network',
  ConnectPasswordError.unavailable => 'connect.login.error.unavailable',
  ConnectPasswordError.staffSession => 'connect.login.error.staff_session',
};

/// Bảng chọn doanh nghiệp (cùng số + mật khẩu khớp nhiều nơi; hoặc chọn doanh nghiệp để đặt mật khẩu).
Future<ConnectTenantChoice?> showConnectTenantChooser(BuildContext context, List<ConnectTenantChoice> tenants, {String? hint}) {
  final p = ConnectPalette.of(context);
  return showModalBottomSheet<ConnectTenantChoice>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: p.card,
    builder: (ctx) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.7),
        child: Column(
          key: const Key('connectTenantChooser'),
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
              child: Text('connect.login.choose_tenant'.tr(), style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: p.ink)),
            ),
            if (hint != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Text(hint, style: TextStyle(fontSize: 14, color: p.muted, height: 1.35)),
              ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final t in tenants)
                    ListTile(
                      key: Key('chooseTenant_${t.tenantCode}'),
                      minTileHeight: 56,
                      leading: ConnectTenantLogo(name: t.tenantName, size: 36),
                      title: Text(t.tenantName, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w600, color: p.ink)),
                      trailing: Icon(LucideIcons.chevronRight, color: p.muted),
                      onTap: () => Navigator.pop(ctx, t),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    ),
  );
}
