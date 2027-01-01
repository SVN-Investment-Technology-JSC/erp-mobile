import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../data/connect_account_service.dart';
import '../../domain/connect_account.dart';
import '../../domain/connect_models.dart';
import '../connect_customer_theme.dart';
import 'connect_account_password_screen.dart';
import 'connect_biometric_offer.dart';
import '../../data/account/connect_recovery_api.dart' show connectLooksLikeEmail;
import 'connect_recovery_email.dart';

/// Cổng "Đặt mật khẩu để tiếp tục" (như `ClaimGate` của web): khách vào nhanh bằng link KIỂU CŨ, doanh nghiệp đang mở chưa gắn tài khoản
/// (`GET me` → `hasAccount: false`). Máy chủ đã chặn chat của phiên này (403 `account_required`), nên thay danh sách bằng màn bắt tạo tài khoản
/// (số + mật khẩu) — `account/claim` giữ NGUYÊN khách và hội thoại cũ ở doanh nghiệp này. Không còn "Để sau".
/// Tài khoản đã gắn nhưng CHƯA có mật khẩu (danh tính OTP cũ, `hasPassword: false`, 403 `password_required`): cùng màn chặn, nút mở "Mật khẩu đăng nhập"
/// (`PUT account/password`, lần đầu không cần mật khẩu cũ).
class ConnectClaimBanner extends StatefulWidget {
  const ConnectClaimBanner({super.key, required this.child, this.service});

  /// Nội dung bình thường (danh sách tin nhắn) khi không cần nhận tài khoản.
  final Widget child;
  final ConnectAccountService? service;

  /// Tắt trong test các luồng khác (bật lại ở test riêng).
  static bool enabled = true;

  @override
  State<ConnectClaimBanner> createState() => _ConnectClaimBannerState();
}

class _ConnectClaimBannerState extends State<ConnectClaimBanner> {
  CustomerSession? _target;
  String _checkedKey = '';
  bool _show = false;

  /// Đang chặn vì tài khoản chưa có mật khẩu (không phải chưa có tài khoản).
  bool _needPassword = false;
  AuthProvider? _auth;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final auth = context.read<AuthProvider>();
    if (_auth != auth) {
      _auth?.removeListener(_check);
      _auth = auth..addListener(_check);
      _check();
    }
  }

  @override
  void dispose() {
    _auth?.removeListener(_check);
    super.dispose();
  }

  /// Doanh nghiệp đang mở (thẻ vào nhanh chưa gắn tài khoản, hoặc thẻ của tài khoản có thể chưa có mật khẩu).
  CustomerSession? _candidate(AuthProvider auth) {
    final active = auth.customerSession;
    if (active != null) return active;
    final guests = auth.customerWallet.where((s) => !s.viaAccount).toList();
    return guests.isEmpty ? null : guests.first;
  }

  Future<void> _check() async {
    final auth = _auth;
    if (auth == null || !ConnectClaimBanner.enabled) return;
    final s = _candidate(auth);
    final key = s == null ? '' : '${s.tenantCode}|${s.accountId}|${s.viaAccount}';
    if (key == _checkedKey) return;
    _checkedKey = key;
    if (s == null) {
      if (mounted && _show) setState(() => _show = false);
      return;
    }
    final state = await (widget.service ?? ConnectAccountService(auth: auth)).companyAccountState(s);
    if (!mounted || _checkedKey != key) return;
    setState(() {
      _target = s;
      _needPassword = state.hasAccount == true && state.hasPassword == false;
      _show = state.hasAccount == false || _needPassword;
    });
  }

  Future<void> _open() async {
    final s = _target;
    if (s == null) return;
    if (_needPassword) {
      final done = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => ConnectAccountPasswordScreen(service: widget.service)));
      if (done == true && mounted) setState(() { _show = false; _needPassword = false; });
      return;
    }
    final done = await showConnectClaimSheet(context, s, service: widget.service);
    if (done == true && mounted) {
      setState(() => _show = false);
      await ConnectBiometricOffer.maybeShow(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_show) return widget.child;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      child: Container(
        key: const Key('claimBanner'),
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
        decoration: BoxDecoration(
          color: ConnectCustomerTheme.cardBg,
          border: Border.all(color: ConnectCustomerTheme.cardBorder),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('connect.account.claim.required_title'.tr(), style: const TextStyle(color: ConnectCustomerTheme.text, fontSize: 16, fontWeight: FontWeight.w700, height: 1.35)),
            const SizedBox(height: 6),
            Text((_needPassword ? 'connect.account.claim.password_hint' : 'connect.account.claim.required_hint').tr(), style: ConnectCustomerTheme.mutedStyle),
            const SizedBox(height: 12),
            FilledButton(
              key: const Key('claimOpen'),
              style: ConnectCustomerTheme.primaryButton(),
              onPressed: _open,
              child: Text((_needPassword ? 'connect.account.claim.set_password' : 'connect.account.claim.create').tr()),
            ),
          ],
        ),
      ),
    );
  }
}

/// Hộp "Tạo tài khoản" (`account/claim` bằng thẻ doanh nghiệp [company]): số + mật khẩu + nhập lại + đồng ý thoả thuận. Số đã có tài khoản →
/// chuyển sang "Đăng nhập để liên kết" (claim `existing: true`). Xong trả `true`.
Future<bool?> showConnectClaimSheet(BuildContext context, CustomerSession company, {ConnectAccountService? service}) => showModalBottomSheet<bool>(
  context: context,
  useSafeArea: true,
  isScrollControlled: true,
  showDragHandle: true,
  backgroundColor: Colors.white,
  builder: (ctx) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
    child: _ClaimSheet(company: company, service: service ?? ConnectAccountService(auth: context.read<AuthProvider>())),
  ),
);

class _ClaimSheet extends StatefulWidget {
  const _ClaimSheet({required this.company, required this.service});
  final CustomerSession company;
  final ConnectAccountService service;

  @override
  State<_ClaimSheet> createState() => _ClaimSheetState();
}

class _ClaimSheetState extends State<_ClaimSheet> {
  final _phoneCtl = TextEditingController();
  final _passwordCtl = TextEditingController();
  final _confirmCtl = TextEditingController();
  final _emailCtl = TextEditingController();

  /// Tài khoản vừa tạo: xác nhận email khôi phục (mã 6 số) rồi mới đóng.
  bool _verifyEmail = false;
  bool _existing = false;
  bool _agree = false;
  bool _busy = false;
  String? _error;
  ConnectAccountTerms? _terms;

  @override
  void initState() {
    super.initState();
    _loadTerms();
  }

  @override
  void dispose() {
    _phoneCtl.dispose();
    _passwordCtl.dispose();
    _confirmCtl.dispose();
    _emailCtl.dispose();
    super.dispose();
  }

  Future<void> _loadTerms() async {
    try {
      final t = await widget.service.currentTerms();
      if (mounted) setState(() => _terms = t);
    } catch (_) {}
  }

  Future<void> _submit() async {
    if (_busy) return;
    final problem = _existing
        ? connectPasswordFormProblem(phone: _phoneCtl.text, password: _passwordCtl.text)
        : connectPasswordFormProblem(phone: _phoneCtl.text, password: _passwordCtl.text, confirm: _confirmCtl.text, terms: _agree);
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    if (!_existing && !connectLooksLikeEmail(_emailCtl.text)) {
      setState(() => _error = 'Email không hợp lệ');
      return;
    }
    final terms = _terms;
    if (!_existing && terms == null) {
      setState(() => _error = 'connect.account.auth.terms_missing'.tr());
      await _loadTerms();
      return;
    }
    FocusScope.of(context).unfocus();
    final navigator = Navigator.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.service.claim(
        widget.company,
        phone: _phoneCtl.text,
        password: _passwordCtl.text,
        displayName: widget.company.displayName,
        acceptTermsVersion: _existing ? '' : terms!.version,
        existing: _existing,
      );
      if (!mounted) return;
      if (_existing) {
        navigator.pop(true);
      } else {
        setState(() {
          _busy = false;
          _verifyEmail = true;
        });
      }
    } on ConnectAccountException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        if (e.error == ConnectAccountError.phoneTaken && !_existing) {
          _existing = true;
          _passwordCtl.clear();
          _confirmCtl.clear();
          _error = 'connect.account.claim.taken'.tr();
        } else {
          if (e.error == ConnectAccountError.termsOutdated) {
            _terms = null;
            _agree = false;
            _loadTerms();
          }
          _error = connectAccountErrorText(e);
        }
      });
    } catch (e) {
      if (mounted) setState(() { _busy = false; _error = connectAccountErrorText(e); });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_verifyEmail) {
      return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          key: const Key('claimEmailStep'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Email khôi phục', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: ConnectCustomerTheme.text)),
            const SizedBox(height: 12),
            ConnectEmailCodeForm(initialEmail: _emailCtl.text.trim(), autoStart: true, onVerified: (_) => Navigator.of(context).pop(true)),
          ],
        ),
      );
    }
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: AutofillGroup(
        child: Column(
          key: const Key('claimSheet'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              (_existing ? 'connect.account.auth.login_to_link' : 'connect.account.claim.create').tr(),
              key: const Key('claimTitle'),
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: ConnectCustomerTheme.text),
            ),
            const SizedBox(height: 6),
            Text((_existing ? 'connect.account.claim.existing_hint' : 'connect.account.claim.create_hint').tr(), style: ConnectCustomerTheme.mutedStyle),
            const SizedBox(height: 12),
            connectPhoneField(_phoneCtl, key: const Key('claimPhone')),
            const SizedBox(height: 10),
            ConnectPasswordField(
              key: const Key('claimPassword'),
              controller: _passwordCtl,
              hint: _existing ? 'connect.account.auth.password'.tr() : 'connect.account.auth.password_new'.tr(args: {'n': kConnectPasswordMinLength}),
              newPassword: !_existing,
              textInputAction: _existing ? TextInputAction.done : TextInputAction.next,
              onSubmitted: _existing ? (_) => _submit() : null,
            ),
            if (!_existing) ...[
              const SizedBox(height: 10),
              TextField(
                key: const Key('claimEmail'),
                controller: _emailCtl,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                textInputAction: TextInputAction.next,
                style: const TextStyle(color: ConnectCustomerTheme.text, fontSize: 15),
                decoration: ConnectCustomerTheme.input('Email'),
              ),
              const SizedBox(height: 10),
              ConnectPasswordField(key: const Key('claimConfirm'), controller: _confirmCtl, hint: 'connect.account.auth.password_confirm'.tr(), newPassword: true, textInputAction: TextInputAction.done),
              ConnectTermsCheck(value: _agree, onChanged: (v) => setState(() => _agree = v), terms: _terms),
            ],
            if (_error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_error!, key: const Key('claimError'), style: ConnectCustomerTheme.error)),
            const SizedBox(height: 14),
            FilledButton(
              key: const Key('claimSubmit'),
              style: ConnectCustomerTheme.primaryButton(),
              onPressed: _busy ? null : _submit,
              child: _busy
                  ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: ConnectCustomerTheme.primaryText))
                  : Text((_existing ? 'connect.account.claim.login_submit' : 'connect.account.claim.create').tr()),
            ),
            if (_existing)
              TextButton(
                key: const Key('claimOtherPhone'),
                style: ConnectCustomerTheme.linkButton(),
                onPressed: () => setState(() {
                  _existing = false;
                  _error = null;
                }),
                child: Text('connect.account.claim.other_phone'.tr()),
              ),
          ],
        ),
      ),
    );
  }
}
