import 'package:flutter/material.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../../auth/presentation/screens/login_screen.dart';
import '../../domain/connect_links.dart';
import '../connect_style.dart';
import 'customer_entry_screen.dart';
import 'device_login_screen.dart';
import 'invite_start_screen.dart';

/// Màn đầu khi CHƯA đăng nhập (chỉ hiện khi kênh khách bật): chọn lối "Nhân viên" (đăng nhập ERP như cũ, không đổi gì)
/// hoặc "Khách hàng". Link mời của khách mở app sẽ vào thẳng lối Khách hàng với mã doanh nghiệp/mã mời điền sẵn.
class LoginChoiceScreen extends StatefulWidget {
  const LoginChoiceScreen({super.key});

  @override
  State<LoginChoiceScreen> createState() => _LoginChoiceScreenState();
}

class _LoginChoiceScreenState extends State<LoginChoiceScreen> {
  bool _opening = false;

  @override
  void initState() {
    super.initState();
    ConnectLinkInbox.pending.addListener(_consumeLink);
    WidgetsBinding.instance.addPostFrameCallback((_) => _consumeLink());
  }

  @override
  void dispose() {
    ConnectLinkInbox.pending.removeListener(_consumeLink);
    super.dispose();
  }

  void _consumeLink() {
    if (!mounted || _opening) return;
    final link = ConnectLinkInbox.pending.value;
    if (link == null) return;
    // Màn khác đang phủ lên (đang ở giữa luồng đăng nhập): để link lại, không chen ngang.
    if (ModalRoute.of(context)?.isCurrent != true) return;
    ConnectLinkInbox.take();
    _opening = true;
    Navigator.of(context)
        .push<void>(MaterialPageRoute(builder: (_) => link.isInvite ? InviteStartScreen(tenantCode: link.tenantCode, inviteCode: link.inviteCode) : link.isDeviceLogin ? const DeviceLoginScreen() : const CustomerEntryScreen()))
        .whenComplete(() => _opening = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ConnectStyle.surface,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: ConnectStyle.maxFormWidth),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 72,
                      height: 72,
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: ConnectStyle.line)),
                      child: Image.asset('assets/images/svn_logo.png', fit: BoxFit.contain, errorBuilder: (_, _, _) => const Icon(Icons.chat_bubble_outline, color: ConnectStyle.brand)),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text('connect.choice.title'.tr(), textAlign: TextAlign.center, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: ConnectStyle.ink)),
                  const SizedBox(height: 6),
                  Text('connect.choice.subtitle'.tr(), textAlign: TextAlign.center, style: const TextStyle(fontSize: 14, color: ConnectStyle.muted)),
                  const SizedBox(height: 28),
                  _ChoiceCard(
                    key: const Key('choiceStaff'),
                    icon: Icons.badge_outlined,
                    title: 'connect.choice.staff'.tr(),
                    subtitle: 'connect.choice.staff_hint'.tr(),
                    onTap: () => Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => const LoginScreen())),
                  ),
                  const SizedBox(height: 12),
                  _ChoiceCard(
                    key: const Key('choiceCustomer'),
                    icon: Icons.forum_outlined,
                    title: 'connect.choice.customer'.tr(),
                    subtitle: 'connect.choice.customer_hint'.tr(),
                    onTap: () => Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => const CustomerEntryScreen())),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ChoiceCard extends StatelessWidget {
  const _ChoiceCard({super.key, required this.icon, required this.title, required this.subtitle, required this.onTap});
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 76),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: ConnectStyle.line)),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(color: const Color(0xFFCCFBF1), borderRadius: BorderRadius.circular(12)),
                child: Icon(icon, color: ConnectStyle.brandDark),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: ConnectStyle.ink)),
                    const SizedBox(height: 2),
                    Text(subtitle, style: const TextStyle(fontSize: 12.5, color: ConnectStyle.muted)),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: ConnectStyle.muted),
            ],
          ),
        ),
      ),
    );
  }
}
