import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../../../core/theme/web_theme/brand_slot_icons.dart';
import '../../../../core/theme/web_theme/mobile_icon_slots.dart';
import '../../data/login_theme.dart';
import '../../data/services/login_theme_service.dart';
import '../../data/services/password_recovery_api.dart';
import '../widgets/login_theme_widgets.dart';
import '../widgets/otp_code_input.dart';

enum _Step { identify, code, done }

/// Quên mật khẩu (nhân viên): email đăng nhập → mã 6 số gửi tới email cá nhân đã xác nhận → nhập đúng mã → máy chủ gửi mật khẩu
/// mới tới email đó → về đăng nhập (trả email để điền sẵn). Cùng khung và màu với màn đăng nhập.
class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key, this.initialEmail = '', this.api});

  final String initialEmail;

  /// Mặc định [PasswordRecoveryApi.instance].
  final PasswordRecoveryApi? api;

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _emailCtrl = TextEditingController(text: widget.initialEmail.trim());
  final _codeCtrl = TextEditingController();
  final _codeFocus = FocusNode();

  _Step _step = _Step.identify;
  RecoveryCodeTicket? _ticket;
  bool _busy = false;
  String? _error;
  bool _notConfigured = false;
  int _resendLeft = 0;
  Timer? _timer;

  PasswordRecoveryApi get _api => widget.api ?? PasswordRecoveryApi.instance;
  bool get _unsupported => PasswordRecoveryApi.forgotUnsupported;

  @override
  void initState() {
    super.initState();
    _codeCtrl.addListener(_onCode);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _codeCtrl.removeListener(_onCode);
    _emailCtrl.dispose();
    _codeCtrl.dispose();
    _codeFocus.dispose();
    super.dispose();
  }

  void _onCode() {
    if (mounted) setState(() {});
  }

  void _setError(Object e) {
    final error = e is RecoveryApiException ? e : RecoveryApiException.generic();
    _notConfigured = error.kind == RecoveryErrorKind.notConfigured;
    _error = error.kind == RecoveryErrorKind.unsupported ? null : error.message;
  }

  void _startCountdown(int seconds) {
    _timer?.cancel();
    _resendLeft = seconds;
    if (seconds > 0) _tick();
  }

  /// Đếm ngược từng giây bằng hẹn giờ MỘT LẦN tự nối tiếp (dừng khi hết lượt / rời màn) thay cho `Timer.periodic`.
  void _tick() {
    _timer = Timer(const Duration(seconds: 1), () {
      if (!mounted) return;
      setState(() => _resendLeft = _resendLeft > 0 ? _resendLeft - 1 : 0);
      if (_resendLeft > 0) _tick();
    });
  }

  Future<void> _start() async {
    if (_busy || _unsupported) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final ticket = await _api.startForgot(_emailCtrl.text);
      if (!mounted) return;
      setState(() {
        _ticket = ticket;
        _step = _Step.code;
        _codeCtrl.clear();
        _startCountdown(ticket.resendAfterSeconds);
      });
    } catch (e) {
      if (mounted) setState(() => _setError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resend() async {
    final ticket = _ticket;
    if (ticket == null || _busy || _resendLeft > 0) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final next = await _api.resendForgot(ticket.requestId);
      if (!mounted) return;
      setState(() {
        _ticket = next;
        _codeCtrl.clear();
        _startCountdown(next.resendAfterSeconds);
      });
      _codeFocus.requestFocus();
    } catch (e) {
      if (mounted) setState(() => _setError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _verify() async {
    final ticket = _ticket;
    final code = _codeCtrl.text;
    if (ticket == null || _busy || code.length != 6) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _api.verifyForgot(requestId: ticket.requestId, code: code);
      if (!mounted) return;
      _timer?.cancel();
      FocusScope.of(context).unfocus();
      setState(() => _step = _Step.done);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _setError(e);
        _codeCtrl.clear();
      });
      _codeFocus.requestFocus();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _changeEmail() {
    _timer?.cancel();
    setState(() {
      _step = _Step.identify;
      _ticket = null;
      _error = null;
      _codeCtrl.clear();
    });
  }

  void _backToLogin() => Navigator.of(context).pop(_step == _Step.done ? _emailCtrl.text.trim() : null);

  @override
  Widget build(BuildContext context) {
    final themeService = LoginThemeService.instance;
    return ListenableBuilder(
      listenable: Listenable.merge([themeService, AppI18n.instance]),
      builder: (context, _) {
        final t = themeService.data;
        return LoginPageScaffold(
          theme: t,
          showIntro: false,
          topBar: Row(
            children: [
              IconButton(
                key: const Key('forgot.back'),
                tooltip: 'auth.forgot.back_to_login'.tr(),
                onPressed: _backToLogin,
                icon: Icon(LucideIcons.chevronLeft, color: t.title, size: 22),
              ),
              const Spacer(),
              LoginLanguageToggle(theme: t),
            ],
          ),
          card: LoginCard(theme: t, child: _card(t)),
        );
      },
    );
  }

  Widget _card(LoginThemeData t) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Column(
          children: [
            LoginBrand(theme: t),
            const SizedBox(height: 18),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                BrandSlotIcon.lucide(MobileIconSlots.authForgotPassword, LucideIcons.keyRound, size: 16, color: t.label),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    'auth.forgot.eyebrow'.tr(),
                    key: const Key('forgot.eyebrow'),
                    textAlign: TextAlign.center,
                    style: TextStyle(color: t.label, fontSize: 13, fontWeight: FontWeight.w700, letterSpacing: 0.52),
                  ),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 24),
        ...switch (_step) {
          _Step.identify => _identify(t),
          _Step.code => _code(t),
          _Step.done => _done(t),
        },
      ],
    );
  }

  List<Widget> _messages(LoginThemeData t) => [
    if (_error != null) ...[
      const SizedBox(height: 16),
      if (_notConfigured)
        LoginNote(key: const Key('forgot.not_configured'), theme: t, text: _error!)
      else
        LoginErrorBox(theme: t, message: _error!),
    ],
  ];

  List<Widget> _identify(LoginThemeData t) => [
    Form(
      key: _formKey,
      child: LoginInput(
        key: const Key('forgot.email'),
        theme: t,
        controller: _emailCtrl,
        label: 'login.form.email'.tr(),
        hint: 'login.form.email_hint'.tr(),
        slot: MobileIconSlots.authFieldIdentifier,
        icon: LucideIcons.user,
        keyboardType: TextInputType.emailAddress,
        textInputAction: TextInputAction.send,
        autofillHints: const [AutofillHints.username, AutofillHints.email],
        autocorrect: false,
        onSubmitted: (_) => _start(),
        validator: (v) {
          final value = v.trim();
          if (value.isEmpty) return 'login.error.email_required'.tr();
          if (!value.contains('@')) return 'login.error.email_invalid'.tr();
          return null;
        },
      ),
    ),
    if (_unsupported) ...[
      const SizedBox(height: 16),
      LoginNote(key: const Key('forgot.unsupported'), theme: t, text: 'auth.forgot.unsupported'.tr()),
    ],
    ..._messages(t),
    const SizedBox(height: 16),
    LoginSubmitButton(
      key: const Key('forgot.send'),
      theme: t,
      label: 'auth.forgot.send'.tr(),
      busyLabel: 'auth.forgot.sending'.tr(),
      busy: _busy,
      onPressed: _unsupported ? null : _start,
    ),
  ];

  List<Widget> _code(LoginThemeData t) {
    final masked = _ticket?.maskedEmail;
    return [
      Text(
        masked != null ? 'auth.forgot.sent_to'.tr(args: {'email': masked}) : 'auth.forgot.sent_generic'.tr(),
        key: const Key('forgot.sent'),
        textAlign: TextAlign.center,
        style: TextStyle(color: t.text, fontSize: 15, height: 1.45),
      ),
      const SizedBox(height: 16),
      OtpCodeInput(
        key: const Key('forgot.code'),
        controller: _codeCtrl,
        focusNode: _codeFocus,
        semanticsLabel: 'auth.forgot.code_label'.tr(),
        onSubmitted: (_) => _verify(),
        colors: OtpCodeColors(
          fill: t.card,
          border: t.fieldBorder,
          focusBorder: t.accentFrom,
          text: t.title,
          cursor: t.accentTo,
        ),
      ),
      ..._messages(t),
      const SizedBox(height: 16),
      LoginSubmitButton(
        key: const Key('forgot.verify'),
        theme: t,
        label: 'auth.forgot.verify'.tr(),
        busyLabel: 'auth.forgot.verifying'.tr(),
        busy: _busy,
        onPressed: _codeCtrl.text.length == 6 ? _verify : null,
      ),
      const SizedBox(height: 4),
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 16,
        children: [
          if (_resendLeft > 0 || _busy)
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Align(
                widthFactor: 1,
                child: Text(
                  _resendLeft > 0 ? 'auth.forgot.resend_in'.tr(args: {'s': _resendLeft}) : 'auth.forgot.resend'.tr(),
                  key: const Key('forgot.resend_wait'),
                  style: TextStyle(color: t.muted, fontSize: 15),
                ),
              ),
            )
          else
            LoginLink(key: const Key('forgot.resend'), theme: t, label: 'auth.forgot.resend'.tr(), onTap: _resend),
          LoginLink(key: const Key('forgot.change'), theme: t, label: 'auth.forgot.change_login'.tr(), onTap: _changeEmail),
        ],
      ),
    ];
  }

  List<Widget> _done(LoginThemeData t) => [
    Container(
      key: const Key('forgot.done'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      decoration: BoxDecoration(color: Color.lerp(t.card, t.accentFrom, 0.10), borderRadius: BorderRadius.circular(10)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(LucideIcons.circleCheck, size: 18, color: t.label),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'auth.forgot.done'.tr(),
              style: TextStyle(color: t.text, fontSize: 15, fontWeight: FontWeight.w600, height: 1.45),
            ),
          ),
        ],
      ),
    ),
    const SizedBox(height: 16),
    LoginSubmitButton(
      key: const Key('forgot.back_to_login'),
      theme: t,
      label: 'auth.forgot.back_to_login'.tr(),
      onPressed: _backToLogin,
    ),
  ];
}
