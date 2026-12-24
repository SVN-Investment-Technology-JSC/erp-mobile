import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../data/connect_account_service.dart';
import '../../domain/connect_account.dart';
import '../../domain/connect_phone.dart';
import '../connect_customer_theme.dart';
import 'connect_claim.dart';

/// "Mật khẩu đăng nhập" của TÀI KHOẢN khách (`GET/PUT account/password`): đổi mật khẩu (cần mật khẩu hiện tại), hoặc đặt mật khẩu mới không cần
/// mật khẩu cũ khi vừa vào lại bằng link doanh nghiệp cấp (quên mật khẩu, luật `canResetAccountPasswordWithoutCurrent`). Khách chưa có tài
/// khoản (vào nhanh bằng link) thì mời "Tạo tài khoản". Lưu xong trả `true`.
class ConnectAccountPasswordScreen extends StatefulWidget {
  const ConnectAccountPasswordScreen({super.key, this.service});

  final ConnectAccountService? service;

  @override
  State<ConnectAccountPasswordScreen> createState() => _ConnectAccountPasswordScreenState();
}

class _ConnectAccountPasswordScreenState extends State<ConnectAccountPasswordScreen> {
  final _currentCtl = TextEditingController();
  final _newCtl = TextEditingController();
  final _confirmCtl = TextEditingController();
  ConnectAccountPasswordStatus? _status;
  bool _noAccount = false;
  bool _loadFailed = false;
  bool _busy = false;
  String? _error;

  ConnectAccountService get _service => widget.service ?? ConnectAccountService(auth: context.read<AuthProvider>());

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _currentCtl.dispose();
    _newCtl.dispose();
    _confirmCtl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loadFailed = false;
      _noAccount = false;
    });
    try {
      final s = await _service.passwordStatus();
      if (mounted) setState(() => _status = s);
    } on ConnectAccountException catch (e) {
      // 401 bằng thẻ doanh nghiệp: doanh nghiệp này chưa gắn tài khoản đăng nhập → mời tạo tài khoản.
      if (mounted) setState(() => e.error == ConnectAccountError.sessionExpired && context.read<AuthProvider>().customerAccount == null ? _noAccount = true : _loadFailed = true);
    } catch (_) {
      if (mounted) setState(() => _loadFailed = true);
    }
  }

  Future<void> _save() async {
    final st = _status;
    if (st == null || _busy) return;
    String? problem;
    if (st.needsCurrent && _currentCtl.text.isEmpty) problem = 'connect.account.password.error_current_required'.tr();
    if (_newCtl.text.length < kConnectPasswordMinLength) problem ??= 'connect.account.password.error_short'.tr();
    if (_newCtl.text.length > kConnectPasswordMaxLength) problem ??= 'connect.account.password.error_long'.tr();
    if (_confirmCtl.text != _newCtl.text) problem ??= 'connect.account.password.error_confirm'.tr();
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    FocusScope.of(context).unfocus();
    final messenger = ScaffoldMessenger.maybeOf(context);
    final navigator = Navigator.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _service.setPassword(newPassword: _newCtl.text, currentPassword: st.needsCurrent ? _currentCtl.text : null);
      if (!mounted) return;
      messenger?.showSnackBar(SnackBar(key: const Key('passwordSaved'), content: Text('connect.account.password.saved'.tr())));
      navigator.pop(true);
    } on ConnectAccountException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        // Thiếu mật khẩu hiện tại (luật đặt lại đã hết hạn): hiện ô mật khẩu hiện tại.
        if (e.error == ConnectAccountError.currentPasswordRequired) {
          _status = ConnectAccountPasswordStatus(hasPassword: true, phone: st.phone, viaCompanySession: st.viaCompanySession);
        }
        _error = connectAccountErrorText(e);
      });
    } catch (e) {
      if (mounted) setState(() { _busy = false; _error = connectAccountErrorText(e); });
    }
  }

  Future<void> _claim() async {
    final session = context.read<AuthProvider>().customerSession;
    if (session == null) return;
    final done = await showConnectClaimSheet(context, session, service: widget.service);
    if (done == true && mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final st = _status;
    Widget body;
    if (_noAccount) {
      body = Column(
        key: const Key('passwordNoAccount'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('connect.account.claim.prompt'.tr()),
          const SizedBox(height: 14),
          FilledButton(key: const Key('passwordClaim'), style: ConnectCustomerTheme.primaryButton(), onPressed: _claim, child: Text('connect.account.claim.create'.tr())),
        ],
      );
    } else if (st == null) {
      body = _loadFailed
          ? Column(
              key: const Key('passwordLoadFailed'),
              children: [
                const SizedBox(height: 40),
                Text('connect.chat.load_failed'.tr(), textAlign: TextAlign.center, style: ConnectCustomerTheme.mutedStyle),
                const SizedBox(height: 12),
                OutlinedButton(style: ConnectCustomerTheme.outlineButton(), onPressed: _load, child: Text('connect.common.retry'.tr())),
              ],
            )
          : const Padding(padding: EdgeInsets.only(top: 80), child: Center(child: CircularProgressIndicator(color: ConnectCustomerTheme.accentStrong)));
    } else {
      body = AutofillGroup(
        child: Column(
          key: const Key('passwordForm'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if ((st.phone ?? '').isNotEmpty) Text('connect.account.password.login_phone'.tr(args: {'phone': connectPhoneLabel(st.phone!)}), key: const Key('passwordPhone')),
            if (st.canResetWithoutCurrent) ...[
              const SizedBox(height: 10),
              Container(
                key: const Key('passwordResetHint'),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: ConnectCustomerTheme.cardBg, borderRadius: BorderRadius.circular(ConnectCustomerTheme.radius)),
                child: Text('connect.account.password.reset_hint'.tr(), style: const TextStyle(fontSize: 14, color: ConnectCustomerTheme.text, height: 1.35)),
              ),
            ],
            const SizedBox(height: 14),
            if (st.needsCurrent) ...[
              ConnectPasswordField(key: const Key('passwordCurrent'), controller: _currentCtl, hint: 'connect.account.password.current'.tr()),
              const SizedBox(height: 10),
            ],
            ConnectPasswordField(key: const Key('passwordNew'), controller: _newCtl, hint: 'connect.account.password.new'.tr(), newPassword: true),
            const SizedBox(height: 4),
            Text('connect.account.password.rule'.tr(), style: ConnectCustomerTheme.mutedStyle),
            const SizedBox(height: 10),
            ConnectPasswordField(
              key: const Key('passwordConfirm'),
              controller: _confirmCtl,
              hint: 'connect.account.password.confirm'.tr(),
              newPassword: true,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _save(),
            ),
            if (_error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_error!, key: const Key('passwordError'), style: ConnectCustomerTheme.error)),
            const SizedBox(height: 16),
            FilledButton(
              key: const Key('passwordSave'),
              style: ConnectCustomerTheme.primaryButton(),
              onPressed: _busy ? null : _save,
              child: _busy
                  ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: ConnectCustomerTheme.primaryText))
                  : Text('connect.account.password.save'.tr()),
            ),
          ],
        ),
      );
    }
    return ConnectAccountScaffold(title: 'connect.account.password.title'.tr(), onBack: () => Navigator.of(context).maybePop(), child: body);
  }
}
