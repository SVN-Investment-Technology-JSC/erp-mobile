import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../connect_style.dart';

/// Tab "Tài khoản" của khách: tên, doanh nghiệp, ngôn ngữ, đăng xuất (xoá sạch phiên trên máy).
class CustomerAccountTab extends StatelessWidget {
  const CustomerAccountTab({super.key});

  Future<void> _confirmLogout(BuildContext context) async {
    final auth = context.read<AuthProvider>();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('connect.account.logout_title'.tr()),
        content: Text('connect.account.logout_body'.tr()),
        actions: [
          TextButton(style: TextButton.styleFrom(minimumSize: const Size(48, 48)), onPressed: () => Navigator.pop(ctx, false), child: Text('connect.common.cancel'.tr())),
          TextButton(
            key: const Key('confirmLogout'),
            style: TextButton.styleFrom(minimumSize: const Size(48, 48), foregroundColor: ConnectStyle.danger),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('connect.account.logout'.tr()),
          ),
        ],
      ),
    );
    if (ok == true) await auth.logout();
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<AuthProvider>().customerSession;
    final i18n = context.watch<AppI18n>();
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: ConnectStyle.line)),
          child: Row(
            children: [
              ConnectAvatar(name: session?.displayName ?? '', size: 56),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(session?.displayName ?? '', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: ConnectStyle.ink)),
                    const SizedBox(height: 2),
                    Text(session?.tenantName ?? '', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5, color: ConnectStyle.muted)),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: ConnectStyle.line)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('connect.account.language'.tr(), style: const TextStyle(fontWeight: FontWeight.w700, color: ConnectStyle.ink)),
              const SizedBox(height: 10),
              SegmentedButton<String>(
                key: const Key('languageToggle'),
                showSelectedIcon: false,
                style: SegmentedButton.styleFrom(minimumSize: const Size(48, 44)),
                segments: const [
                  ButtonSegment(value: 'vi', label: Text('Tiếng Việt')),
                  ButtonSegment(value: 'en', label: Text('English')),
                ],
                selected: {i18n.locale.languageCode},
                onSelectionChanged: (s) => i18n.setLocale(Locale(s.first)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          key: const Key('logoutButton'),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(ConnectStyle.touch),
            foregroundColor: ConnectStyle.danger,
            side: const BorderSide(color: Color(0xFFFECACA)),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          icon: const Icon(Icons.logout_rounded, size: 20),
          label: Text('connect.account.logout'.tr()),
          onPressed: () => _confirmLogout(context),
        ),
      ],
    );
  }
}
