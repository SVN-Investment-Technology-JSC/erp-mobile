import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../data/connect_account_service.dart';
import '../../data/connect_biometric.dart';
import '../../domain/connect_phone.dart';
import '../connect_customer_theme.dart';
import 'connect_recovery_email.dart' show openConnectForgotPassword;

/// Mở app khi tài khoản khách đã bật Face ID / vân tay (`AuthProvider.customerAccountLocked`): hỏi sinh trắc học thay vì mật khẩu. Không mở
/// được thì "Đăng nhập bằng mật khẩu" (số điền sẵn) hoặc "Đăng xuất". Mở khoá xong gốc app tự chuyển sang vỏ khách.
class ConnectAccountUnlockScreen extends StatefulWidget {
  const ConnectAccountUnlockScreen({super.key, this.autoPrompt = true});

  /// Tự hỏi sinh trắc học khi màn vừa hiện.
  final bool autoPrompt;

  @override
  State<ConnectAccountUnlockScreen> createState() => _ConnectAccountUnlockScreenState();
}

class _ConnectAccountUnlockScreenState extends State<ConnectAccountUnlockScreen> {
  final _passwordCtl = TextEditingController();
  bool _busy = false;
  bool _passwordMode = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.autoPrompt) WidgetsBinding.instance.addPostFrameCallback((_) => _unlock());
  }

  @override
  void dispose() {
    _passwordCtl.dispose();
    super.dispose();
  }

  Future<void> _unlock() async {
    if (_busy || !mounted) return;
    final auth = context.read<AuthProvider>();
    setState(() {
      _busy = true;
      _error = null;
    });
    final r = await ConnectAccountBiometric(auth: auth).unlock(reason: 'connect.account.bio.reason'.tr());
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = switch (r) {
        ConnectBiometricUnlock.ok => null,
        ConnectBiometricUnlock.cancelled => 'connect.account.bio.unlock_failed'.tr(),
        ConnectBiometricUnlock.network => 'connect.login.error.network'.tr(),
        ConnectBiometricUnlock.expired => 'connect.account.auth.expired'.tr(),
      };
    });
  }

  Future<void> _passwordLogin(String phone) async {
    if (_busy) return;
    if (_passwordCtl.text.isEmpty) {
      setState(() => _error = 'login.error.password_required'.tr());
      return;
    }
    final service = ConnectAccountService(auth: context.read<AuthProvider>());
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await service.login(phone: phone, password: _passwordCtl.text);
    } catch (e) {
      if (mounted) setState(() => _error = connectAccountErrorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final account = auth.customerAccount;
    final name = account?.displayName ?? '';
    final phone = account?.phone ?? '';
    return ConnectAccountScaffold(
      title: 'ERP Connect',
      center: true,
      child: Column(
        key: const Key('accountUnlock'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 24),
          Center(
            child: CircleAvatar(
              radius: 36,
              backgroundColor: ConnectCustomerTheme.avatarBg,
              child: Text(connectInitials(name), style: const TextStyle(color: ConnectCustomerTheme.avatarText, fontSize: 24, fontWeight: FontWeight.w700)),
            ),
          ),
          const SizedBox(height: 12),
          Text.rich(TextSpan(children: connectBoldArgs('connect.account.bio.hello'.tr(), {'name': name})), textAlign: TextAlign.center),
          if (phone.isNotEmpty) Text(connectPhoneLabel(phone), textAlign: TextAlign.center, style: ConnectCustomerTheme.mutedStyle),
          const SizedBox(height: 20),
          if (!_passwordMode) ...[
            FilledButton.icon(
              key: const Key('unlockBiometric'),
              style: ConnectCustomerTheme.primaryButton(height: 50),
              onPressed: _busy ? null : _unlock,
              icon: BrandSlotIcon.lucide(MobileIconSlots.connectBiometric, LucideIcons.scanFace, size: 20),
              label: Text('connect.account.bio.unlock'.tr()),
            ),
            TextButton(
              key: const Key('unlockUsePassword'),
              style: ConnectCustomerTheme.linkButton(),
              onPressed: () => setState(() {
                _passwordMode = true;
                _error = null;
              }),
              child: Text('connect.account.bio.use_password'.tr()),
            ),
          ] else ...[
            ConnectPasswordField(
              key: const Key('unlockPassword'),
              controller: _passwordCtl,
              hint: 'connect.account.auth.password'.tr(),
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _passwordLogin(phone),
            ),
            const SizedBox(height: 12),
            FilledButton(
              key: const Key('unlockPasswordSubmit'),
              style: ConnectCustomerTheme.primaryButton(),
              onPressed: _busy || phone.isEmpty ? null : () => _passwordLogin(phone),
              child: Text('connect.account.auth.login'.tr()),
            ),
            TextButton(
              key: const Key('unlockForgot'),
              style: ConnectCustomerTheme.linkButton(),
              onPressed: _busy ? null : () => openConnectForgotPassword(context, phone: phone),
              child: Text('connect.account.auth.forgot'.tr()),
            ),
          ],
          if (_error != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(_error!, key: const Key('unlockError'), textAlign: TextAlign.center, style: ConnectCustomerTheme.error)),
          const SizedBox(height: 24),
          TextButton(
            key: const Key('unlockLogout'),
            style: TextButton.styleFrom(foregroundColor: ConnectCustomerTheme.muted, minimumSize: const Size(48, 48)),
            onPressed: _busy ? null : () => auth.logout(),
            child: Text('connect.account.logout'.tr()),
          ),
        ],
      ),
    );
  }
}
