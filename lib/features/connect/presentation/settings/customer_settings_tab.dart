import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../domain/connect_account_models.dart';
import '../../domain/connect_models.dart';
import '../customer/cx_theme.dart';
import '../auth/connect_recovery_email.dart' show openConnectRecoveryEmail;
import '../shell/customer_chat_tab.dart';
import '../shell/customer_inbox_controller.dart';
import '../shell/customer_shell_slots.dart';
import 'customer_misc_pages.dart';
import 'customer_privacy_page.dart';
import 'customer_profile_page.dart';
import 'customer_security_pages.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

/// Mọi thứ trang Cài đặt cần từ vỏ khách (một lần dựng; trang con đọc qua [CustomerSettingsScope]).
class CustomerSettingsContext {
  const CustomerSettingsContext({
    required this.account,
    required this.session,
    required this.threads,
    required this.companies,
    required this.onAccountChanged,
    required this.onReadAll,
    required this.onCleared,
    required this.onLogout,
    required this.onDeleted,
    required this.onAddBusiness,
    required this.onLeave,
  });

  /// Phiên tài khoản (null: khách vãng lai chỉ có phiên doanh nghiệp).
  final ConnectAccountMe? account;

  /// Doanh nghiệp đang mở (route theo doanh nghiệp: quyền riêng tư của khách vãng lai, xoá toàn bộ, xuất PDF, dung lượng, thiết bị).
  final CustomerSession? session;

  /// Hội thoại của doanh nghiệp đang mở (xuất PDF, đánh dấu đã đọc tất cả).
  final List<CustomerThread> threads;
  final List<CustomerCompanyRow> companies;

  /// Đọc lại `account/me` sau khi đổi hồ sơ, ảnh, số, quyền riêng tư, thoả thuận.
  final Future<void> Function() onAccountChanged;

  /// "Đánh dấu đã đọc tất cả" (doanh nghiệp đang mở): trả số cuộc vừa đánh dấu.
  final Future<int> Function() onReadAll;
  final VoidCallback onCleared;
  final Future<void> Function() onLogout;
  final Future<void> Function() onDeleted;
  final VoidCallback onAddBusiness;
  final Future<void> Function(String tenantCode) onLeave;

  bool get hasAccount => account != null;
  String get displayName => account?.account.displayName ?? session?.displayName ?? '';

  /// Doanh nghiệp đang mở trong danh sách doanh nghiệp của tài khoản (tên công ty CRM của khách).
  ConnectAccountCompany? get accountCompany {
    for (final c in account?.companies ?? const <ConnectAccountCompany>[]) {
      if (c.tenantCode == session?.tenantCode) return c;
    }
    return null;
  }
}

/// Cài đặt đọc bối cảnh mới nhất (vỏ dựng lại khi tài khoản / ví đổi; trang con đang mở cũng thấy).
class CustomerSettingsScope extends InheritedWidget {
  const CustomerSettingsScope({super.key, required this.value, required super.child});
  final CustomerSettingsContext value;

  static CustomerSettingsContext of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<CustomerSettingsScope>()!.value;

  @override
  bool updateShouldNotify(CustomerSettingsScope oldWidget) => !identical(value, oldWidget.value);
}

/// Mở một trang con của Cài đặt (giữ theme khách + bối cảnh mới nhất).
Future<T?> openCustomerSettingsPage<T>(BuildContext context, Widget page) {
  final holder = context.getInheritedWidgetOfExactType<_HolderScope>()?.holder;
  return Navigator.of(context).push<T>(cxRoute<T>((ctx) => holder == null ? page : _LiveScope(holder: holder, child: page)));
}

class _HolderScope extends InheritedWidget {
  const _HolderScope({required this.holder, required super.child});
  final _CustomerSettingsHolder holder;

  @override
  bool updateShouldNotify(_HolderScope oldWidget) => holder != oldWidget.holder;
}

/// Giữ bối cảnh mới nhất cho các trang đã đẩy (route mới không nằm dưới vỏ nên không nhận InheritedWidget của vỏ).
class _CustomerSettingsHolder extends ChangeNotifier {
  _CustomerSettingsHolder(this._value);
  CustomerSettingsContext _value;
  CustomerSettingsContext get value => _value;
  set value(CustomerSettingsContext v) {
    if (identical(v, _value)) return;
    _value = v;
    notifyListeners();
  }
}

class _LiveScope extends StatelessWidget {
  const _LiveScope({required this.holder, required this.child});
  final _CustomerSettingsHolder holder;
  final Widget child;

  @override
  Widget build(BuildContext context) => _HolderScope(
    holder: holder,
    child: ListenableBuilder(listenable: holder, builder: (context, _) => CustomerSettingsScope(value: holder.value, child: child)),
  );
}

/// Bọc [child] bằng bối cảnh Cài đặt mới nhất (tab Thêm): trang con mở bằng [openCustomerSettingsPage] từ bên trong đọc được bối cảnh.
class CustomerSettingsHost extends StatefulWidget {
  const CustomerSettingsHost({super.key, required this.settings, required this.child});
  final CustomerSettingsContext settings;
  final Widget child;

  @override
  State<CustomerSettingsHost> createState() => _CustomerSettingsHostState();
}

class _CustomerSettingsHostState extends State<CustomerSettingsHost> {
  late final _CustomerSettingsHolder _holder = _CustomerSettingsHolder(widget.settings);

  @override
  void didUpdateWidget(covariant CustomerSettingsHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _holder.value = widget.settings;
    });
  }

  @override
  void dispose() {
    _holder.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _HolderScope(holder: _holder, child: CustomerSettingsScope(value: widget.settings, child: widget.child));
}

/// Trang Cài đặt mở từ tab Thêm (có nút quay lại), đọc bối cảnh mới nhất qua [CustomerSettingsScope].
class CustomerSettingsPage extends StatelessWidget {
  const CustomerSettingsPage({super.key});

  @override
  Widget build(BuildContext context) => CustomerSettingsTab(settings: CustomerSettingsScope.of(context), showBack: true);
}

/// Cài đặt (mẫu màn 8 + danh sách "Cài đặt người dùng" của sơ đồ; từ 02/01/2027 mở ở Thêm › Cài đặt). Có tài khoản: dùng chung mọi doanh nghiệp
/// (`account/*`). Khách vãng lai: tên trong doanh nghiệp, quyền riêng tư `me/privacy`, thông báo, thiết bị, lối "Tạo tài khoản" (phần M0).
class CustomerSettingsTab extends StatefulWidget {
  const CustomerSettingsTab({super.key, required this.settings, this.showBack = false});
  final CustomerSettingsContext settings;

  /// Trang đẩy từ Thêm: có nút quay lại.
  final bool showBack;

  @override
  State<CustomerSettingsTab> createState() => _CustomerSettingsTabState();
}

class _CustomerSettingsTabState extends State<CustomerSettingsTab> {
  late final _CustomerSettingsHolder _holder = _CustomerSettingsHolder(widget.settings);

  @override
  void didUpdateWidget(covariant CustomerSettingsTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Trang con nằm ở route khác: báo sau khung hình (không đánh dấu widget ngoài cây đang dựng).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _holder.value = widget.settings;
    });
  }

  @override
  void dispose() {
    _holder.dispose();
    super.dispose();
  }

  // context của tab nằm TRÊN _HolderScope nó dựng: đưa thẳng holder cho route mới.
  void _open(Widget page) => Navigator.of(context).push<void>(cxRoute<void>((ctx) => _LiveScope(holder: _holder, child: page)));

  bool _avatarBusy = false;

  /// Bấm ảnh ở đầu Cài đặt: Chụp ảnh · Chọn từ thư viện · Xoá ảnh (cắt tròn, tải lên), xong đọc lại hồ sơ.
  Future<void> _changeAvatar(ConnectAccountMe account) async {
    final r = await changeCustomerAvatar(context, hasAvatar: (account.account.avatarUrl ?? '').isNotEmpty, onBusy: (v) {
      if (mounted) setState(() => _avatarBusy = v);
    });
    if (!mounted || r == null) return;
    if (r.error != null) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(r.error!)));
      return;
    }
    await widget.settings.onAccountChanged();
  }

  /// "Email khôi phục": thêm / đổi email (mã 6 số gửi tới email), xong đọc lại hồ sơ.
  Future<void> _recoveryEmail(ConnectAccountMe account) async {
    final email = await openConnectRecoveryEmail(context, currentEmail: account.account.hasRecoveryEmail ? account.account.email : null);
    if (email != null && mounted) await widget.settings.onAccountChanged();
  }

  Future<void> _logout() async {
    final ok = await cxConfirmLogout(context);
    if (ok) await widget.settings.onLogout();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.settings;
    context.watch<AppI18n>();
    final account = s.account;
    final name = s.displayName;
    final langName = AppI18n.instance.isVietnamese ? 'Tiếng Việt' : 'English';
    final subtitle = [
      s.accountCompany?.myCompanyName ?? (account == null ? s.session?.tenantName : null),
      if (account?.account.phone != null) connectDisplayPhone(account!.account.phone),
    ].whereType<String>().where((x) => x.isNotEmpty).join(' · ');
    final claim = CustomerShellSlots.instance.claimAccount;
    return _HolderScope(
      holder: _holder,
      child: CustomerSettingsScope(
      value: s,
      child: Scaffold(
        backgroundColor: Cx.surface,
        appBar: CxTopBar(key: const Key('cxSettingsBar'), title: 'connect.account.settings.title'.tr(), showBack: widget.showBack),
        body: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListView(
              key: const Key('cxSettings'),
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 24),
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
                  decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Cx.border))),
                  child: Row(
                    children: [
                      // Bấm ảnh để đổi (có tài khoản): huy hiệu máy ảnh cho dễ thấy.
                      Semantics(
                        button: account != null,
                        label: account != null ? 'connect.account.profile.change_photo'.tr() : null,
                        child: InkWell(
                          key: const Key('cxSettingsAvatarEdit'),
                          customBorder: const CircleBorder(),
                          onTap: account == null || _avatarBusy ? null : () => _changeAvatar(account),
                          child: Stack(
                            clipBehavior: Clip.none,
                            children: [
                              CxAvatar(key: const Key('cxSettingsAvatar'), seed: account?.account.id ?? s.session?.accountId ?? name, name: name, imageUrl: account?.account.avatarUrl, size: 58),
                              if (account != null)
                                Positioned(
                                  right: -2,
                                  bottom: -2,
                                  child: Container(
                                    key: const Key('cxSettingsAvatarBadge'),
                                    width: 24,
                                    height: 24,
                                    decoration: BoxDecoration(color: Cx.surface, shape: BoxShape.circle, border: Border.all(color: Cx.borderStrong)),
                                    alignment: Alignment.center,
                                    child: _avatarBusy
                                        ? const SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 1.6))
                                        : const Icon(LucideIcons.camera, size: 14, color: Cx.n600),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(name, key: const Key('cxSettingsName'), maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Cx.text)),
                            if (subtitle.isNotEmpty) Text(subtitle, style: const TextStyle(fontSize: 12.5, color: Cx.muted)),
                            InkWell(
                              key: const Key('cxEditProfile'),
                              onTap: () => _open(const CustomerProfilePage()),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(vertical: 4),
                                child: Text(
                                  'connect.account.settings.edit_profile'.tr(),
                                  style: const TextStyle(color: Cx.link, decoration: TextDecoration.underline, decorationColor: Cx.link, fontSize: 13.5),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                CxRow(key: const Key('cxSet_profile'), iconData: LucideIcons.userRound, slot: MobileIconSlots.connectPortalSettingsProfile, label: 'connect.account.settings.profile'.tr(), onTap: () => _open(const CustomerProfilePage())),
                if (account != null)
                  CxRow(
                    key: const Key('cxSet_email'),
                    iconData: LucideIcons.mail,
                    label: 'Email khôi phục',
                    hint: account.account.hasRecoveryEmail ? account.account.email!.trim() : null,
                    trailing: account.account.hasRecoveryEmail
                        ? null
                        : const Text('Thêm email', key: Key('cxSet_emailAdd'), style: TextStyle(color: Cx.link, fontWeight: FontWeight.w600, fontSize: 13.5)),
                    onTap: () => _recoveryEmail(account),
                  ),
                CxRow(key: const Key('cxSet_security'), iconData: LucideIcons.lock, slot: MobileIconSlots.connectPortalSettingsSecurity, label: 'connect.account.settings.security'.tr(), onTap: () => _open(const CustomerSecurityPage())),
                CxRow(key: const Key('cxSet_privacy'), iconData: LucideIcons.shieldCheck, slot: MobileIconSlots.connectPortalSettingsPrivacy, label: 'connect.account.settings.privacy'.tr(), onTap: () => _open(const CustomerPrivacyPage())),
                CxRow(key: const Key('cxSet_calls'), iconData: LucideIcons.phone, slot: MobileIconSlots.connectPortalSettingsCalls, label: 'connect.account.settings.calls'.tr(), onTap: () => _open(const CustomerCallPrefsPage())),
                CxRow(key: const Key('cxSet_notify'), iconData: LucideIcons.bell, slot: MobileIconSlots.connectPortalSettingsNotify, label: 'connect.account.settings.notifications'.tr(), onTap: () => _open(const CustomerNotifyPage())),
                CxRow(key: const Key('cxSet_storage'), iconData: LucideIcons.hardDrive, slot: MobileIconSlots.connectPortalSettingsStorage, label: 'connect.account.settings.storage'.tr(), onTap: () => _open(const CustomerStoragePage())),
                CxRow(key: const Key('cxSet_language'), iconData: LucideIcons.globe, slot: MobileIconSlots.connectPortalSettingsLanguage, label: 'connect.account.settings.language'.tr(args: {'lang': langName}), onTap: () => _open(const CustomerLanguagePage())),
                if (account != null) ...[
                  CxRow(
                    key: const Key('cxSet_terms'),
                    iconData: LucideIcons.fileText, slot: MobileIconSlots.connectPortalSettingsTerms,
                    label: 'connect.account.settings.terms'.tr(),
                    trailing: account.termsOutdated ? const CxBadgeText('!') : null,
                    onTap: () => _open(const CustomerTermsPage()),
                  ),
                  CxRow(key: const Key('cxSet_methods'), iconData: LucideIcons.keyRound, slot: MobileIconSlots.connectPortalSettingsMethods, label: 'connect.account.settings.login_methods'.tr(), onTap: () => _open(const CustomerLoginMethodsPage())),
                  CxRow(key: const Key('cxSet_delete'), iconData: LucideIcons.trash2, slot: MobileIconSlots.connectPortalSettingsDelete, label: 'connect.account.settings.delete_account'.tr(), danger: true, onTap: () => _open(const CustomerDeleteAccountPage())),
                ] else if (claim != null && s.session != null)
                  CxRow(
                    key: const Key('cxSet_claim'),
                    iconData: LucideIcons.userPlus, slot: MobileIconSlots.connectPortalSettingsClaim,
                    label: 'connect.account.settings.create_account'.tr(),
                    onTap: () => claim(context, s.session!),
                  ),
                CxRow(key: const Key('cxSet_companies'), iconData: LucideIcons.building2, slot: MobileIconSlots.connectPortalSettingsCompanies, label: 'connect.account.settings.other_company'.tr(), onTap: () => _open(const CustomerCompaniesPage())),
                const SizedBox(height: 14),
                CxButton('connect.account.settings.logout'.tr(), key: const Key('logoutButton'), danger: true, onPressed: _logout),
              ],
            ),
          ),
        ),
      ),
      ),
    );
  }
}

/// Chữ trong viên đỏ nhỏ (dấu "!" thoả thuận mới).
class CxBadgeText extends StatelessWidget {
  const CxBadgeText(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
    decoration: BoxDecoration(color: Cx.badge, borderRadius: BorderRadius.circular(10)),
    child: Text(text, style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w700)),
  );
}

Future<bool> cxConfirmLogout(BuildContext context) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => cxThemed(
      ctx,
      AlertDialog(
        backgroundColor: Cx.surface,
        title: Text('connect.account.logout_title'.tr()),
        content: Text('connect.account.logout_body'.tr()),
        actions: [
          TextButton(style: TextButton.styleFrom(minimumSize: const Size(48, 48), foregroundColor: Cx.muted), onPressed: () => Navigator.pop(ctx, false), child: Text('connect.common.cancel'.tr())),
          TextButton(
            key: const Key('confirmLogout'),
            style: TextButton.styleFrom(minimumSize: const Size(48, 48), foregroundColor: Cx.danger),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('connect.account.logout'.tr()),
          ),
        ],
      ),
    ),
  );
  return ok == true;
}
