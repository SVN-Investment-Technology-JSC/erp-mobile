import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../app_root.dart';
import '../../../../core/i18n/app_i18n.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../data/account/connect_recovery_api.dart' show connectLooksLikeEmail;
import '../../data/api/connect_http.dart';
import '../../data/api/connect_signup_api.dart';
import '../../data/connect_account_service.dart';
import '../../domain/connect_account.dart';
import '../connect_customer_theme.dart';
import '../settings/cx_date_wheel.dart';
import '../shell/customer_shell.dart';
import 'connect_biometric_offer.dart';
import 'connect_recovery_email.dart' show ConnectForgotPasswordScreen;
import 'otp_input_field.dart';

enum _SignupStep { phone, details, code }

/// "Đăng ký" tài khoản ERP Connect không cần lời mời (docs connect-chat-nhu-zalo.md mục 12), 3 bước:
/// 1. Số điện thoại (`signup/check`): số đã có tài khoản → Đăng nhập / Quên mật khẩu; số của nhân viên / tạm ngừng / hết lượt → câu của máy chủ.
/// 2. Họ tên, Ngày sinh (bảng chọn của app), Mật khẩu, Email, đồng ý thoả thuận (`signup/start` gửi mã tới email).
/// 3. Mã email 6 số (`signup/complete`, gửi lại sau `resendAfterSeconds`) → vào thẳng Chat (vùng Cá nhân).
class ConnectSignupScreen extends StatefulWidget {
  const ConnectSignupScreen({super.key, this.initialPhone, this.service, this.api});
  final String? initialPhone;
  final ConnectAccountService? service;
  final ConnectSignupApi? api;

  @override
  State<ConnectSignupScreen> createState() => _ConnectSignupScreenState();
}

class _ConnectSignupScreenState extends State<ConnectSignupScreen> {
  _SignupStep _step = _SignupStep.phone;
  final _phoneCtl = TextEditingController();
  final _nameCtl = TextEditingController();
  final _emailCtl = TextEditingController();
  final _passwordCtl = TextEditingController();
  final _confirmCtl = TextEditingController();
  final _codeCtl = TextEditingController();
  String? _birth;
  bool _agree = false;
  ConnectAccountTerms? _terms;
  bool _busy = false;
  String? _error;

  /// Số bị chặn vì đã có tài khoản: hiện nút Đăng nhập / Quên mật khẩu.
  bool _taken = false;
  String _phone = '';
  ConnectSignupTicket? _ticket;
  int _resendLeft = 0;
  Timer? _timer;

  ConnectSignupApi get _api => widget.api ?? ConnectSignupApi.current;
  ConnectAccountService _service() => widget.service ?? ConnectAccountService(auth: context.read<AuthProvider>());

  @override
  void initState() {
    super.initState();
    _phoneCtl.text = widget.initialPhone ?? '';
  }

  @override
  void dispose() {
    _timer?.cancel();
    for (final c in [_phoneCtl, _nameCtl, _emailCtl, _passwordCtl, _confirmCtl, _codeCtl]) {
      c.dispose();
    }
    super.dispose();
  }

  static String _errorOf(Object e, String fallback) =>
      e is ConnectApiException && (e.message ?? '').trim().isNotEmpty ? e.message!.trim() : (e is ConnectApiException && e.network ? 'Mất kết nối mạng.' : fallback);

  Future<void> _run(Future<void> Function() work, {String fallback = 'Không thực hiện được. Thử lại sau.'}) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await work();
    } catch (e) {
      if (mounted) setState(() => _error = _errorOf(e, fallback));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _checkPhone() => _run(() async {
    final raw = _phoneCtl.text.replaceAll(RegExp(r'[\s.\-()]'), '');
    if (raw.length < 9) {
      setState(() => _error = 'Số điện thoại không hợp lệ');
      return;
    }
    final r = await _api.check(raw);
    if (!mounted) return;
    if (!r.available) {
      setState(() {
        _taken = r.reason == 'phone_taken';
        _error = r.message ?? 'Số này không đăng ký được.';
      });
      return;
    }
    _phone = r.phone;
    _taken = false;
    setState(() => _step = _SignupStep.details);
    unawaited(_loadTerms());
  });

  Future<void> _loadTerms() async {
    if (_terms != null) return;
    try {
      final t = await _service().currentTerms();
      if (mounted) setState(() => _terms = t);
    } catch (_) {}
  }

  Future<void> _start({bool resend = false}) => _run(() async {
    final name = _nameCtl.text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (!resend) {
      if (name.length < 2) {
        setState(() => _error = 'Nhập họ tên (ít nhất 2 ký tự)');
        return;
      }
      if ((_birth ?? '').isEmpty) {
        setState(() => _error = 'Chọn ngày sinh');
        return;
      }
      final problem = connectNewPasswordProblem(password: _passwordCtl.text, confirm: _confirmCtl.text, terms: _agree);
      if (problem != null) {
        setState(() => _error = problem);
        return;
      }
      if (!connectLooksLikeEmail(_emailCtl.text)) {
        setState(() => _error = 'Email không hợp lệ');
        return;
      }
    }
    final terms = _terms;
    if (terms == null) {
      setState(() => _error = 'connect.account.auth.terms_missing'.tr());
      unawaited(_loadTerms());
      return;
    }
    final t = await _api.start(
      phone: _phone,
      fullName: name,
      dateOfBirth: _birth!,
      password: _passwordCtl.text,
      email: _emailCtl.text,
      acceptTermsVersion: terms.version,
    );
    if (!mounted) return;
    setState(() {
      _ticket = t;
      _step = _SignupStep.code;
      _codeCtl.clear();
    });
    _countdown(t.resendAfterSeconds);
  }, fallback: 'Không gửi được mã. Thử lại sau.');

  /// Đếm ngược "Gửi lại mã" bằng hẹn giờ MỘT LẦN tự nối tiếp (dừng khi hết / rời màn), không dùng `Timer.periodic`.
  void _countdown(int seconds) {
    _timer?.cancel();
    setState(() => _resendLeft = seconds);
    void tick() {
      _timer = Timer(const Duration(seconds: 1), () {
        if (!mounted) return;
        setState(() => _resendLeft = _resendLeft > 0 ? _resendLeft - 1 : 0);
        if (_resendLeft > 0) tick();
      });
    }

    if (seconds > 0) tick();
  }

  Future<void> _complete(String code) => _run(() async {
    final ticket = _ticket;
    if (ticket == null || code.trim().length != OtpInputField.length) return;
    final navigator = Navigator.of(context);
    final r = await _api.complete(signupId: ticket.signupId, code: code);
    ConnectBiometricOffer.offerOnNextShell();
    await _service().adoptSignup(r);
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    // Vào thẳng Chat (vỏ khách, vùng Cá nhân).
    if (CustomerShell.mounted > 0) {
      navigator.popUntil((route) => route.isFirst);
    } else {
      unawaited(navigator.pushAndRemoveUntil(appRootRoute(), (route) => false));
    }
  }, fallback: 'Mã không đúng hoặc đã hết hạn.');

  void _back() {
    if (_step == _SignupStep.phone) {
      Navigator.of(context).maybePop();
      return;
    }
    setState(() {
      _error = null;
      _step = _step == _SignupStep.code ? _SignupStep.details : _SignupStep.phone;
    });
  }

  Widget _busyChild(String label) => _busy
      ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: ConnectCustomerTheme.primaryText))
      : Text(label);

  Widget _errorText() => _error == null
      ? const SizedBox.shrink()
      : Padding(padding: const EdgeInsets.only(top: 8), child: Text(_error!, key: const Key('signupError'), style: ConnectCustomerTheme.error));

  Widget _stepLabel(int n) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Row(
      children: [
        // Đầu màn "Tạo tài khoản" (bước 1).
        if (n == 1) ...[BrandSlotIcon.lucide(MobileIconSlots.connectPortalSignupStart, LucideIcons.userPlus, size: 18, color: ConnectCustomerTheme.muted), const SizedBox(width: 6)],
        Text('Bước $n/3', key: Key('signupStep_$n'), style: const TextStyle(fontSize: 13, color: ConnectCustomerTheme.muted)),
      ],
    ),
  );

  Widget _label(String slot, IconData icon, String text) => _busy
      ? _busyChild(text)
      : Row(mainAxisSize: MainAxisSize.min, children: [BrandSlotIcon.lucide(slot, icon, size: 18), const SizedBox(width: 8), Flexible(child: Text(text))]);

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _step == _SignupStep.phone,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: ConnectAccountScaffold(
        title: 'Đăng ký',
        onBack: _back,
        child: switch (_step) {
          _SignupStep.phone => _phoneView(),
          _SignupStep.details => _detailsView(),
          _SignupStep.code => _codeView(),
        },
      ),
    );
  }

  Widget _phoneView() => Column(
    key: const Key('signupPhoneStep'),
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _stepLabel(1),
      TextField(
        key: const Key('signupPhone'),
        controller: _phoneCtl,
        keyboardType: TextInputType.phone,
        autofillHints: const [AutofillHints.telephoneNumber],
        textInputAction: TextInputAction.next,
        onSubmitted: (_) => unawaited(_checkPhone()),
        style: const TextStyle(color: ConnectCustomerTheme.text, fontSize: 15),
        decoration: ConnectCustomerTheme.input('Số điện thoại'),
      ),
      _errorText(),
      if (_taken) ...[
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                key: const Key('signupLogin'),
                style: ConnectCustomerTheme.outlineButton(),
                onPressed: () => Navigator.of(context).maybePop(),
                child: const Text('Đăng nhập'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton(
                key: const Key('signupForgot'),
                style: ConnectCustomerTheme.outlineButton(),
                onPressed: () => Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => ConnectForgotPasswordScreen(initialPhone: _phoneCtl.text.trim()))),
                child: const Text('Quên mật khẩu'),
              ),
            ),
          ],
        ),
      ],
      const SizedBox(height: 14),
      FilledButton(key: const Key('signupPhoneNext'), style: ConnectCustomerTheme.primaryButton(), onPressed: _busy ? null : () => unawaited(_checkPhone()), child: _label(MobileIconSlots.connectPortalSignupPhone, LucideIcons.smartphone, 'Tiếp tục')),
    ],
  );

  Widget _detailsView() => AutofillGroup(
    child: Column(
      key: const Key('signupDetailsStep'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _stepLabel(2),
        Text(_phone, key: const Key('signupPhoneShown'), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: ConnectCustomerTheme.text)),
        const SizedBox(height: 12),
        TextField(
          key: const Key('signupName'),
          controller: _nameCtl,
          maxLength: 80,
          textCapitalization: TextCapitalization.words,
          autofillHints: const [AutofillHints.name],
          textInputAction: TextInputAction.next,
          style: const TextStyle(color: ConnectCustomerTheme.text, fontSize: 15),
          decoration: ConnectCustomerTheme.input('Họ tên').copyWith(counterText: ''),
        ),
        const SizedBox(height: 10),
        InkWell(
          key: const Key('signupBirthday'),
          borderRadius: BorderRadius.circular(ConnectCustomerTheme.radius),
          onTap: _busy
              ? null
              : () async {
                  final v = await showCxDateWheel(context, initial: _birth);
                  if (v != null && mounted) setState(() => _birth = v);
                },
          child: InputDecorator(
            decoration: ConnectCustomerTheme.input('Ngày sinh'),
            isEmpty: (_birth ?? '').isEmpty,
            child: Text(cxDateLabel(_birth), style: const TextStyle(color: ConnectCustomerTheme.text, fontSize: 15)),
          ),
        ),
        const SizedBox(height: 10),
        ConnectPasswordField(key: const Key('signupPassword'), controller: _passwordCtl, hint: 'connect.account.auth.password_new'.tr(args: {'n': kConnectPasswordMinLength}), newPassword: true),
        const SizedBox(height: 10),
        ConnectPasswordField(key: const Key('signupConfirm'), controller: _confirmCtl, hint: 'connect.account.auth.password_confirm'.tr(), newPassword: true),
        const SizedBox(height: 10),
        TextField(
          key: const Key('signupEmail'),
          controller: _emailCtl,
          keyboardType: TextInputType.emailAddress,
          autofillHints: const [AutofillHints.email],
          textInputAction: TextInputAction.done,
          style: const TextStyle(color: ConnectCustomerTheme.text, fontSize: 15),
          decoration: ConnectCustomerTheme.input('Email (nhận mã xác nhận)'),
        ),
        ConnectTermsCheck(key: const Key('signupTerms'), value: _agree, onChanged: (v) => setState(() => _agree = v), terms: _terms),
        _errorText(),
        const SizedBox(height: 12),
        FilledButton(key: const Key('signupStart'), style: ConnectCustomerTheme.primaryButton(), onPressed: _busy ? null : () => unawaited(_start()), child: _label(MobileIconSlots.connectPortalSignupEmail, LucideIcons.mail, 'Gửi mã tới email')),
      ],
    ),
  );

  Widget _codeView() => Column(
    key: const Key('signupCodeStep'),
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _stepLabel(3),
      Text('Nhập mã 6 số đã gửi tới ${_ticket?.emailMasked ?? 'email'}', key: const Key('signupCodeHint'), style: const TextStyle(fontSize: 15, color: ConnectCustomerTheme.text)),
      const SizedBox(height: 14),
      OtpInputField(key: const Key('signupCode'), activeColor: ConnectCustomerTheme.accentStrong, controller: _codeCtl, enabled: !_busy, hasError: _error != null, onCompleted: (c) => unawaited(_complete(c))),
      _errorText(),
      const SizedBox(height: 14),
      FilledButton(key: const Key('signupComplete'), style: ConnectCustomerTheme.primaryButton(), onPressed: _busy ? null : () => unawaited(_complete(_codeCtl.text)), child: _label(MobileIconSlots.connectPortalSignupCode, LucideIcons.keyRound, 'Tạo tài khoản')),
      const SizedBox(height: 6),
      TextButton(
        key: const Key('signupResend'),
        style: ConnectCustomerTheme.linkButton(),
        onPressed: _busy || _resendLeft > 0 ? null : () => unawaited(_start(resend: true)),
        child: Text(_resendLeft > 0 ? 'Gửi lại mã sau ${_resendLeft}s' : 'Gửi lại mã'),
      ),
    ],
  );
}
