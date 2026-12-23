import 'package:flutter/material.dart';

import '../auth/presentation/providers/auth_provider.dart';
import 'data/account/biometric_unlock_service.dart';
import 'data/account/connect_account_gateway.dart';
import 'data/api/connect_api_client.dart';
import 'data/api/connect_http.dart';
import 'data/api/connect_w3_api.dart';
import 'data/connect_account_service.dart';
import 'data/connect_biometric.dart';
import 'domain/connect_account_models.dart';
import 'domain/connect_models.dart';
import 'personal/data/personal_space_controller.dart';
import 'personal/presentation/friends_section.dart';
import 'personal/presentation/personal_space.dart';
import 'personal/presentation/personal_thread.dart';
import 'presentation/auth/connect_claim.dart';
import 'presentation/crm/customer_crm_widgets.dart';
import 'presentation/crm/customer_orders_tab.dart';
import 'presentation/shell/customer_shell_slots.dart';
import 'presentation/w3/connect_colleagues_section.dart';
import 'presentation/w3/connect_customer_plus_menu.dart';
import 'presentation/w3/connect_invite_colleagues_screen.dart';

/// GỘP MOBILE (đợt 23/12): nối các "ô cắm" mà slice M1 dựng trong vỏ khách (`CustomerShellSlots`) với phần nội dung do các slice khác dựng,
/// và gắn bản thật của M0 vào các cửa hẹp tài khoản / sinh trắc học mà M1 định nghĩa. Gọi MỘT lần lúc khởi động (`main`), sau khi `AuthProvider`
/// đã có. Test không gọi hàm này (dùng bản giả / mặc định).
void installConnectCustomerIntegration() {
  // M0: phiên TÀI KHOẢN khách (số điện thoại + mật khẩu, `cid1` ở `AuthProvider.customerAccount`) đứng sau cửa hẹp của M1.
  ConnectAccountGateways.current = AccountServiceGateway();
  // M0: mở khoá Face ID / vân tay (local_auth) đứng sau cửa hẹp của M1 (Cài đặt › Bảo mật).
  BiometricUnlockServices.current = AccountBiometricUnlockService();
  // M7: vùng Cá nhân đọc thẻ TÀI KHOẢN thật của M0 (không phải thẻ danh tính OTP cũ).
  PersonalSpaceController.instance = PersonalSpaceController(accountTokenProvider: _accountToken);

  CustomerShellSlots.instance = CustomerShellSlots(
    // M7: tab Chat › "Cá nhân" và mục "Bạn bè" ở Danh bạ.
    personalSpace: (context, slot) {
      final c = PersonalSpaceController.instance;
      return c == null ? const SizedBox.shrink() : PersonalSpace(controller: c, query: slot.query);
    },
    friendsSection: (context, slot) {
      final c = PersonalSpaceController.instance;
      // Bấm một người bạn → mở khung chat 1-1 cá nhân (hội thoại do `_openChat` của FriendsSection lấy qua `friends/:id/chat`).
      return c == null
          ? const SizedBox.shrink()
          : FriendsSection(controller: c, embedded: true, onOpenChat: (conversationId) => openPersonalConversation(context, c, conversationId));
    },
    // M4: tab "📦 Đơn hàng" của doanh nghiệp đang mở.
    ordersTab: (context, slot) {
      final tenant = slot.session?.tenantCode;
      if (tenant == null || tenant.isEmpty) return const SizedBox.shrink();
      return CustomerOrdersTab(tenantCode: tenant, onOpenConversation: (ctx, tc, conv) => slot.openConversation(tc, conv), showTopBar: false);
    },
    // M3: mục "Đồng nghiệp" ở Danh bạ (người cùng công ty khách trong doanh nghiệp đang mở).
    colleaguesSection: (context, slot) {
      final tenant = slot.session?.tenantCode;
      if (tenant == null || tenant.isEmpty) return const SizedBox.shrink();
      return ConnectColleaguesSection(api: ConnectCustomerW3Api.forTenant(tenant), onOpen: (c) => slot.openConversation(tenant, c.id));
    },
    // M3: menu "＋" của danh sách tin — "Tạo nhóm" (gắn đơn hàng của M4) và "Mời đồng nghiệp".
    extraNewMenuItems: [
      CustomerNewMenuItem(
        id: 'create-group',
        emoji: '👥',
        label: 'Tạo nhóm',
        onSelected: (context, session) async {
          final tenant = session?.tenantCode;
          if (tenant == null || tenant.isEmpty) return;
          await openConnectCreateGroup(
            context,
            api: ConnectCustomerW3Api.forTenant(tenant),
            meName: session!.displayName,
            orderPicker: (ctx, {required value, required onChanged}) =>
                CustomerOrderPicker(tenantCode: tenant, value: value, onChanged: (orderId, order) => onChanged(orderId, order?.code)),
          );
        },
      ),
      CustomerNewMenuItem(
        id: 'invite-colleagues',
        emoji: '➕',
        label: 'Mời đồng nghiệp',
        onSelected: (context, session) async {
          final tenant = session?.tenantCode;
          if (tenant == null || tenant.isEmpty) return;
          await showConnectInviteColleagues(context, api: ConnectCustomerW3Api.forTenant(tenant));
        },
      ),
    ],
    // M0: "🆕 Tạo tài khoản" cho khách vãng lai trong Cài đặt.
    claimAccount: (context, session) async {
      await showConnectClaimSheet(context, session);
    },
  );
}

String? _accountToken() {
  final t = AuthProvider.instance?.customerAccount?.accessToken;
  return (t == null || t.isEmpty) ? null : t;
}

/// Cửa hẹp tài khoản (M1) chạy trên phiên tài khoản thật của M0 ([ConnectAccountService] + `AuthProvider.customerAccount`).
class AccountServiceGateway implements ConnectAccountGateway {
  AccountServiceGateway({ConnectAccountService? service, ConnectApiClient? client}) : _service = service, _client = client;

  final ConnectAccountService? _service;
  final ConnectApiClient? _client;
  ConnectApiClient? _anon;

  ConnectAccountService get _svc => _service ?? ConnectAccountService();
  ConnectApiClient get _c => _client ?? (_anon ??= ConnectApiClient(access: const _NoAccess()));

  @override
  bool get hasAccount {
    final a = AuthProvider.instance?.customerAccount;
    return a != null && !a.locked;
  }

  @override
  Future<String?> accountToken({bool forceRefresh = false}) async {
    if (!hasAccount) return null;
    try {
      return await _svc.withAccount((t) async => t);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<ConnectAccountMe?> me() async {
    if (!hasAccount) return null;
    try {
      return await _svc.withAccount((t) async {
        final j = asMap(await _c.withToken('GET', '/api/connect/v1/account/me', t));
        return j['account'] is Map ? ConnectAccountMe.fromJson(j) : null;
      });
    } catch (_) {
      return null;
    }
  }

  @override
  Future<List<ConnectAccountCompany>> companies() async {
    if (!hasAccount) return const [];
    try {
      return await _svc.withAccount((t) async => ConnectAccountCompany.listFrom(await _c.withToken('GET', '/api/connect/v1/account/companies', t)));
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<CustomerSession> exchange(String tenantCode) => _svc.withAccount((t) => _svc.api.companyToken(t, tenantCode));

  @override
  Future<void> logout() => _svc.logoutAccount();

  @override
  Future<void> forget() async {
    await AuthProvider.instance?.clearCustomerAccount();
  }
}

/// Cửa hẹp mở khoá sinh trắc học (M1) chạy trên bản local_auth thật của M0 ([ConnectAccountBiometric]).
class AccountBiometricUnlockService implements BiometricUnlockService {
  AccountBiometricUnlockService({ConnectAccountBiometric? bio}) : _bio = bio ?? ConnectAccountBiometric();

  final ConnectAccountBiometric _bio;

  @override
  Future<bool> isAvailable() async => (await _bio.support()).available;

  @override
  Future<bool> isEnabled() async => _bio.enabled;

  @override
  Future<bool> enable() => _bio.enable(reason: 'Xác thực để bật mở khoá bằng Face ID / vân tay');

  @override
  Future<void> disable() => _bio.disable();
}

class _NoAccess implements ConnectSessionAccess {
  const _NoAccess();
  @override
  CustomerSession? get active => null;
  @override
  Future<CustomerSession?> refresh(CustomerSession expired) async => null;
}
