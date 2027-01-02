import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';
import 'package:provider/provider.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../domain/connect_account_models.dart' show connectDisplayPhone;
import '../customer/cx_theme.dart';
import '../settings/customer_misc_pages.dart' show CustomerCompaniesPage;
import '../settings/customer_settings_tab.dart';

/// Tab "Thêm" của khách (02/01/2027): ảnh + tên (bấm mở Cài đặt), Lịch, Cuộc gọi, Doanh nghiệp, Cài đặt, (Nhật ký khi máy chủ bật), Đăng xuất.
/// Chữ ngắn, không câu giải thích.
class CustomerMoreTab extends StatelessWidget {
  const CustomerMoreTab({super.key, required this.settings, required this.onCalls, this.onCalendar, this.onDiary});

  final CustomerSettingsContext settings;
  final VoidCallback onCalls;

  /// Lịch cá nhân (null = chưa có vùng Cá nhân: ẩn).
  final VoidCallback? onCalendar;

  /// Nhật ký (chỉ khi máy chủ bật `diaryEnabled`; mặc định ẩn).
  final VoidCallback? onDiary;

  @override
  Widget build(BuildContext context) {
    context.watch<AppI18n>();
    return CustomerSettingsHost(
      settings: settings,
      child: Builder(builder: (context) => _body(context)),
    );
  }

  Future<void> _logout(BuildContext context) async {
    if (await cxConfirmLogout(context)) await settings.onLogout();
  }

  Widget _body(BuildContext context) {
    final s = settings;
    final account = s.account;
    final name = s.displayName;
    final subtitle = [
      s.accountCompany?.myCompanyName ?? (account == null ? s.session?.tenantName : null),
      if (account?.account.phone != null) connectDisplayPhone(account!.account.phone),
    ].whereType<String>().where((x) => x.isNotEmpty).join(' · ');
    void settingsPage() => openCustomerSettingsPage<void>(context, const CustomerSettingsPage());
    return Scaffold(
      backgroundColor: Cx.surface,
      appBar: const CxTopBar(key: Key('cxMoreBar'), title: 'Thêm', showBack: false),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListView(
            key: const Key('cxMore'),
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 24),
            children: [
              InkWell(
                key: const Key('moreProfile'),
                onTap: settingsPage,
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
                  decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Cx.border))),
                  child: Row(
                    children: [
                      CxAvatar(seed: account?.account.id ?? s.session?.accountId ?? name, name: name, imageUrl: account?.account.avatarUrl, size: 52),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(name, key: const Key('moreName'), maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Cx.text)),
                            if (subtitle.isNotEmpty) Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, color: Cx.muted)),
                          ],
                        ),
                      ),
                      const Icon(LucideIcons.chevronRight, size: 18, color: Cx.n400),
                    ],
                  ),
                ),
              ),
              if (onCalendar != null)
                CxRow(key: const Key('moreCalendar'), iconData: LucideIcons.calendar, slot: MobileIconSlots.connectPortalPersonalCalendar, label: 'Lịch', onTap: onCalendar),
              CxRow(key: const Key('moreCalls'), iconData: LucideIcons.phone, slot: MobileIconSlots.connectProfileCallHistory, label: 'connect.shell.calls'.tr(), onTap: onCalls),
              CxRow(
                key: const Key('moreCompanies'),
                iconData: LucideIcons.building2,
                slot: MobileIconSlots.connectPortalSettingsCompanies,
                label: 'Doanh nghiệp',
                onTap: () => openCustomerSettingsPage<void>(context, const CustomerCompaniesPage()),
              ),
              CxRow(key: const Key('moreSettings'), iconData: LucideIcons.settings, slot: MobileIconSlots.connectPortalTabSettings, label: 'connect.shell.tab_settings'.tr(), onTap: settingsPage),
              if (onDiary != null)
                CxRow(key: const Key('moreDiary'), iconData: LucideIcons.notebook, slot: MobileIconSlots.connectPortalPersonalDiary, label: 'Nhật ký', onTap: onDiary),
              const SizedBox(height: 14),
              CxButton('connect.account.settings.logout'.tr(), key: const Key('logoutButton'), danger: true, onPressed: () => _logout(context)),
            ],
          ),
        ),
      ),
    );
  }
}
