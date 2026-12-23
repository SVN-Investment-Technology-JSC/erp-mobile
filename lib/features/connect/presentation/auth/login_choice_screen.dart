import 'package:flutter/material.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../../auth/presentation/screens/login_screen.dart';
import '../connect_style.dart';
import 'connect_pending_link.dart';
import 'customer_entry_screen.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Màn chọn lối cũ: hai thẻ lớn "Nhân viên" và "Khách hàng" (quét QR / dán link mời). Gốc app KHÔNG còn dùng màn này (từ 23/12 nhân
/// viên và khách đăng nhập chung một ô ở `LoginScreen`); giữ lại cho nơi còn gọi. Link mời mở app vẫn vào thẳng màn mời.
class LoginChoiceScreen extends StatefulWidget {
  const LoginChoiceScreen({super.key});

  @override
  State<LoginChoiceScreen> createState() => _LoginChoiceScreenState();
}

class _LoginChoiceScreenState extends State<LoginChoiceScreen> with ConnectPendingLinkOpener<LoginChoiceScreen> {
  @override
  Widget build(BuildContext context) {
    final p = ConnectPalette.of(context);
    return Scaffold(
      backgroundColor: p.bg,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, c) => SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: (c.maxHeight - 48).clamp(0, double.infinity)),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: ConnectStyle.maxFormWidth),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Container(
                          width: 76,
                          height: 76,
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: p.line)),
                          child: Image.asset('assets/images/svn_logo.png', fit: BoxFit.contain, errorBuilder: (_, _, _) => Icon(LucideIcons.messageCircle, color: p.brand)),
                        ),
                      ),
                      const SizedBox(height: 18),
                      Text('connect.choice.title'.tr(), textAlign: TextAlign.center, style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: p.ink)),
                      const SizedBox(height: 28),
                      ConnectChoiceCard(
                        key: const Key('choiceStaff'),
                        icon: LucideIcons.idCard,
                        title: 'connect.choice.staff'.tr(),
                        subtitle: 'connect.choice.staff_desc'.tr(),
                        onTap: () => Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => const LoginScreen())),
                      ),
                      const SizedBox(height: 14),
                      ConnectChoiceCard(
                        key: const Key('choiceCustomer'),
                        icon: LucideIcons.messagesSquare,
                        title: 'connect.choice.customer'.tr(),
                        subtitle: 'connect.choice.customer_desc'.tr(),
                        onTap: () => Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => const CustomerEntryScreen())),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Thẻ chọn lớn: icon trong ô màu, tên, MỘT dòng mô tả, mũi tên.
class ConnectChoiceCard extends StatelessWidget {
  const ConnectChoiceCard({super.key, required this.icon, required this.title, required this.subtitle, required this.onTap});
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = ConnectPalette.of(context);
    return Material(
      color: p.card,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 96),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(18), border: Border.all(color: p.line)),
          child: Row(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(color: p.brandSoft, borderRadius: BorderRadius.circular(14)),
                child: Icon(icon, color: p.brand, size: 28),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: p.ink)),
                    const SizedBox(height: 2),
                    Text(subtitle, style: TextStyle(fontSize: 14, color: p.muted, height: 1.3)),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(LucideIcons.chevronRight, color: p.muted),
            ],
          ),
        ),
      ),
    );
  }
}
