import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../../../core/utils/vn_phone.dart';
import '../../data/account/connect_recovery_api.dart';
import '../../domain/connect_account.dart' show kConnectPasswordMinLength;
import '../connect_customer_theme.dart';
import 'otp_input_field.dart';

/// Email khôi phục + quên mật khẩu của KHÁCH bằng email (docs/connect-chat-nhu-zalo.md mục 6). Nhãn ngắn: "Email", "Mã xác thực", "Gửi lại mã",
/// "Đặt lại mật khẩu".

/// Đếm ngược "Gửi lại mã" bằng hẹn giờ MỘT LẦN tự nối tiếp (dừng khi rời màn).
mixin _ResendCountdown<T extends StatefulWidget> on State<T> {
  Timer? _timer;
  int resendLeft = 0;

  void startCountdown(int seconds) {
    _timer?.cancel();
    setState(() => resendLeft = seconds < 0 ? 0 : seconds);
    if (resendLeft > 0) _tick();
  }

  void _tick() {
    _timer = Timer(const Duration(seconds: 1), () {
      if (!mounted) return;
      setState(() => resendLeft = resendLeft > 0 ? resendLeft - 1 : 0);
      if (resendLeft > 0) _tick();
    });
  }

  String resendLabel() => resendLeft > 0 ? 'Gửi lại mã (${resendLeft}s)' : 'Gửi lại mã';

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}

/// Nhập email → "Gửi mã" → "Mã xác thực" (6 số) → "Xác nhận". [autoStart] + [initialEmail]: gửi mã ngay (vừa tạo tài khoản).
class ConnectEmailCodeForm extends StatefulWidget {
  const ConnectEmailCodeForm({super.key, required this.onVerified, this.initialEmail, this.autoStart = false, this.api, this.onLater, this.onMailUnavailable});
  final ValueChanged<String> onVerified;
  final String? initialEmail;
  final bool autoStart;
  final ConnectRecoveryApi? api;

  /// "Để sau": CHỈ hiện khi máy chủ chưa gửi được thư (`mail_not_configured` / `email_not_ready`) hoặc chưa có chức năng (máy chủ cũ) — bước
  /// email bắt buộc không nhốt người dùng.
  final VoidCallback? onLater;

  /// Máy chủ báo chưa gửi được thư (409 `mail_not_configured`): màn "Cập nhật email" của tài khoản cũ đóng ngay (không nhắc nữa).
  final VoidCallback? onMailUnavailable;

  @override
  State<ConnectEmailCodeForm> createState() => _ConnectEmailCodeFormState();
}

class _ConnectEmailCodeFormState extends State<ConnectEmailCodeForm> with _ResendCountdown {
  late final TextEditingController _email = TextEditingController(text: widget.initialEmail ?? '');
  final _code = TextEditingController();
  ConnectEmailTicket? _ticket;
  bool _busy = false;
  String? _error;
  ConnectRecoveryError? _errorKind;

  ConnectRecoveryApi get _api => widget.api ?? ConnectRecoveryApis.current;

  bool get _canLater =>
      widget.onLater != null && (_errorKind == ConnectRecoveryError.mailNotConfigured || _errorKind == ConnectRecoveryError.unsupported);

  @override
  void initState() {
    super.initState();
    if (widget.autoStart && connectLooksLikeEmail(_email.text)) WidgetsBinding.instance.addPostFrameCallback((_) => _send());
  }

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() work) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
      _errorKind = null;
    });
    try {
      await work();
    } on ConnectRecoveryException catch (e) {
      final gone = widget.onMailUnavailable;
      if (e.error == ConnectRecoveryError.mailNotConfigured && gone != null) {
        gone();
        return;
      }
      if (mounted) {
        setState(() {
          _error = e.text;
          _errorKind = e.error;
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _send() async {
    if (!connectLooksLikeEmail(_email.text)) {
      setState(() => _error = 'Email không hợp lệ');
      return;
    }
    FocusScope.of(context).unfocus();
    await _run(() async {
      final t = await _api.startEmail(_email.text.trim());
      if (!mounted) return;
      setState(() {
        _ticket = t;
        _code.clear();
      });
      startCountdown(t.resendAfterSeconds);
    });
  }

  Future<void> _verify() async {
    final t = _ticket;
    if (t == null || _code.text.trim().length != OtpInputField.length) {
      setState(() => _error = 'Nhập đủ 6 số');
      return;
    }
    await _run(() async {
      final email = await _api.verifyEmail(requestId: t.requestId, code: _code.text);
      if (mounted) widget.onVerified(email.isEmpty ? _email.text.trim() : email);
    });
  }

  Widget _busyChild(String label) => _busy
      ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: ConnectCustomerTheme.primaryText))
      : Text(label);

  @override
  Widget build(BuildContext context) {
    final t = _ticket;
    return Column(
      key: const Key('emailCodeForm'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (t == null) ...[
          TextField(
            key: const Key('recoveryEmail'),
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
            textInputAction: TextInputAction.send,
            onSubmitted: (_) => _send(),
            style: const TextStyle(color: ConnectCustomerTheme.text, fontSize: 15),
            decoration: ConnectCustomerTheme.input('Email'),
          ),
          if (_error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_error!, key: const Key('recoveryEmailError'), style: ConnectCustomerTheme.error)),
          const SizedBox(height: 12),
          FilledButton(key: const Key('recoveryEmailSend'), style: ConnectCustomerTheme.primaryButton(), onPressed: _busy ? null : _send, child: _busyChild('Gửi mã')),
          if (_canLater) TextButton(key: const Key('recoveryEmailLater'), style: ConnectCustomerTheme.linkButton(), onPressed: widget.onLater, child: const Text('Để sau')),
        ] else ...[
          Text(t.maskedEmail ?? _email.text.trim(), key: const Key('recoveryEmailTo'), style: ConnectCustomerTheme.mutedStyle),
          const SizedBox(height: 8),
          Text('Mã xác thực', style: const TextStyle(color: ConnectCustomerTheme.text, fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          OtpInputField(key: const Key('recoveryEmailCode'), activeColor: ConnectCustomerTheme.accentStrong, controller: _code, enabled: !_busy, hasError: _error != null, onCompleted: (_) => _verify()),
          if (_error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_error!, key: const Key('recoveryEmailError'), style: ConnectCustomerTheme.error)),
          const SizedBox(height: 12),
          FilledButton(key: const Key('recoveryEmailVerify'), style: ConnectCustomerTheme.primaryButton(), onPressed: _busy ? null : _verify, child: _busyChild('Xác nhận')),
          // Hẹp / chữ to: hai nút xuống dòng thay vì tràn.
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            children: [
              TextButton(
                key: const Key('recoveryEmailResend'),
                style: ConnectCustomerTheme.linkButton(),
                onPressed: _busy || resendLeft > 0 ? null : _send,
                child: Text(resendLabel()),
              ),
              TextButton(
                key: const Key('recoveryEmailChange'),
                style: ConnectCustomerTheme.linkButton(),
                onPressed: _busy ? null : () => setState(() {
                  _ticket = null;
                  _error = null;
                }),
                child: const Text('Đổi email'),
              ),
            ],
          ),
          if (_canLater) TextButton(key: const Key('recoveryEmailLater'), style: ConnectCustomerTheme.linkButton(), onPressed: widget.onLater, child: const Text('Để sau')),
        ],
      ],
    );
  }
}

/// Trang "Email khôi phục" (Cài đặt, hoặc ngay sau khi tạo tài khoản). Xác nhận xong thì đóng trang, trả email.
class ConnectRecoveryEmailPage extends StatelessWidget {
  const ConnectRecoveryEmailPage({
    super.key,
    this.currentEmail,
    this.initialEmail,
    this.autoStart = false,
    this.api,
    this.onBack,
    this.onLater,
    this.onMailUnavailable,
    this.title = 'Email khôi phục',
  });

  /// "Để sau" (bước bắt buộc, chỉ khi máy chủ chưa gửi được thư).
  final VoidCallback? onLater;
  final VoidCallback? onMailUnavailable;
  final String title;
  final String? currentEmail;
  final String? initialEmail;
  final bool autoStart;
  final ConnectRecoveryApi? api;

  /// Nút quay lại (null: không có — ví dụ bước bắt buộc sau khi tạo tài khoản).
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final current = (currentEmail ?? '').trim();
    return ConnectAccountScaffold(
      title: title,
      onBack: onBack,
      child: Column(
        key: const Key('recoveryEmailPage'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (current.isNotEmpty) ...[
            Text(current, key: const Key('recoveryEmailCurrent'), style: const TextStyle(color: ConnectCustomerTheme.text, fontWeight: FontWeight.w700, fontSize: 15)),
            const SizedBox(height: 12),
          ],
          ConnectEmailCodeForm(
            api: api,
            initialEmail: initialEmail,
            autoStart: autoStart,
            onLater: onLater,
            onMailUnavailable: onMailUnavailable,
            onVerified: (email) => Navigator.of(context).pop(email),
          ),
        ],
      ),
    );
  }
}

/// Mở [ConnectRecoveryEmailPage]; trả email vừa xác nhận (null = bỏ). [required]: màn "Cập nhật email" của tài khoản cũ (mở / vào lại app):
/// không nút quay lại; máy chủ báo chưa gửi được thư thì đóng ngay và [onMailUnavailable].
Future<String?> openConnectRecoveryEmail(
  BuildContext context, {
  String? currentEmail,
  String? initialEmail,
  bool autoStart = false,
  bool required = false,
  ConnectRecoveryApi? api,
  VoidCallback? onMailUnavailable,
}) => Navigator.of(context).push<String>(MaterialPageRoute(
  settings: RouteSettings(name: required ? kConnectEmailGateRoute : null),
  builder: (ctx) => PopScope(
    canPop: !required,
    child: ConnectRecoveryEmailPage(
      currentEmail: currentEmail,
      initialEmail: initialEmail,
      autoStart: autoStart,
      api: api,
      title: required ? 'Cập nhật email' : 'Email khôi phục',
      onBack: required ? null : () => Navigator.of(ctx).maybePop(),
      onLater: required ? () => Navigator.of(ctx).pop() : null,
      onMailUnavailable: required
          ? () {
              onMailUnavailable?.call();
              if (ctx.mounted) Navigator.of(ctx).pop();
            }
          : null,
    ),
  ),
));

/// Tên route của màn "Cập nhật email" bắt buộc (nhận ra khi cần).
const String kConnectEmailGateRoute = 'connect-email-gate';

/// Quên mật khẩu của KHÁCH: Số điện thoại + Email đã xác nhận → mã 6 số → mật khẩu mới → "Đặt lại mật khẩu". Máy chủ cũ (404): lời nhắc cũ.
/// Xong: đóng màn, trả số điện thoại (màn đăng nhập điền sẵn).
class ConnectForgotPasswordScreen extends StatefulWidget {
  const ConnectForgotPasswordScreen({super.key, this.initialPhone, this.api});
  final String? initialPhone;
  final ConnectRecoveryApi? api;

  @override
  State<ConnectForgotPasswordScreen> createState() => _ConnectForgotPasswordScreenState();
}

class _ConnectForgotPasswordScreenState extends State<ConnectForgotPasswordScreen> with _ResendCountdown {
  late final TextEditingController _phone = TextEditingController(text: localVnPhone(widget.initialPhone ?? '') ?? (widget.initialPhone ?? '').trim());
  final _email = TextEditingController();
  final _code = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  ConnectEmailTicket? _ticket;
  bool _busy = false;
  bool _unsupported = false;
  String? _error;

  ConnectRecoveryApi get _api => widget.api ?? ConnectRecoveryApis.current;

  @override
  void dispose() {
    for (final c in [_phone, _email, _code, _password, _confirm]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _run(Future<void> Function() work) async {
    if (_busy) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await work();
    } on ConnectRecoveryException catch (e) {
      if (!mounted) return;
      if (e.error == ConnectRecoveryError.unsupported) {
        setState(() => _unsupported = true);
      } else {
        setState(() => _error = e.text);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _start() async {
    if (localVnPhone(_phone.text) == null) {
      setState(() => _error = 'Số điện thoại không hợp lệ');
      return;
    }
    if (!connectLooksLikeEmail(_email.text)) {
      setState(() => _error = 'Email không hợp lệ');
      return;
    }
    await _run(() async {
      final t = await _api.forgotStart(phone: _phone.text, email: _email.text.trim());
      if (!mounted) return;
      setState(() {
        _ticket = t;
        _code.clear();
      });
      startCountdown(t.resendAfterSeconds);
    });
  }

  Future<void> _complete() async {
    final t = _ticket;
    if (t == null) return;
    if (_code.text.trim().length != OtpInputField.length) {
      setState(() => _error = 'Nhập đủ 6 số');
      return;
    }
    final problem = connectNewPasswordProblem(password: _password.text, confirm: _confirm.text);
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    await _run(() async {
      await _api.forgotComplete(requestId: t.requestId, code: _code.text, newPassword: _password.text);
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(const SnackBar(content: Text('Đã đặt lại mật khẩu')));
      Navigator.of(context).pop(localVnPhone(_phone.text));
    });
  }

  Widget _busyChild(String label) => _busy
      ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: ConnectCustomerTheme.primaryText))
      : Text(label);

  Widget _errorText() => _error == null
      ? const SizedBox.shrink()
      : Padding(padding: const EdgeInsets.only(top: 8), child: Text(_error!, key: const Key('forgotError'), style: ConnectCustomerTheme.error));

  @override
  Widget build(BuildContext context) {
    final t = _ticket;
    return ConnectAccountScaffold(
      title: 'connect.account.auth.forgot'.tr().replaceAll('?', ''),
      onBack: () => Navigator.of(context).maybePop(),
      child: AutofillGroup(
        child: Column(
          key: const Key('customerForgot'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_unsupported)
              Text('connect.login.forgot_password'.tr(), key: const Key('customerForgotLegacy'), style: ConnectCustomerTheme.body)
            else if (t == null) ...[
              connectPhoneField(_phone, key: const Key('forgotPhone'), onChanged: (_) => _error == null ? null : setState(() => _error = null)),
              const SizedBox(height: 10),
              TextField(
                key: const Key('forgotEmail'),
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => _start(),
                style: const TextStyle(color: ConnectCustomerTheme.text, fontSize: 15),
                decoration: ConnectCustomerTheme.input('Email'),
              ),
              _errorText(),
              const SizedBox(height: 12),
              FilledButton(key: const Key('forgotSend'), style: ConnectCustomerTheme.primaryButton(), onPressed: _busy ? null : _start, child: _busyChild('Gửi mã')),
            ] else ...[
              Text(t.maskedEmail ?? _email.text.trim(), key: const Key('forgotSentTo'), style: ConnectCustomerTheme.mutedStyle),
              const SizedBox(height: 8),
              const Text('Mã xác thực', style: TextStyle(color: ConnectCustomerTheme.text, fontWeight: FontWeight.w600)),
              const SizedBox(height: 6),
              OtpInputField(key: const Key('forgotCode'), activeColor: ConnectCustomerTheme.accentStrong, controller: _code, enabled: !_busy, hasError: _error != null, onCompleted: (_) {}),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  key: const Key('forgotResend'),
                  style: ConnectCustomerTheme.linkButton(),
                  onPressed: _busy || resendLeft > 0 ? null : _start,
                  child: Text(resendLabel()),
                ),
              ),
              ConnectPasswordField(key: const Key('forgotPassword'), controller: _password, hint: 'connect.account.auth.password_new'.tr(args: {'n': kConnectPasswordMinLength}), newPassword: true),
              const SizedBox(height: 10),
              ConnectPasswordField(key: const Key('forgotConfirm'), controller: _confirm, hint: 'connect.account.auth.password_confirm'.tr(), newPassword: true, textInputAction: TextInputAction.done),
              _errorText(),
              const SizedBox(height: 12),
              FilledButton(key: const Key('forgotSubmit'), style: ConnectCustomerTheme.primaryButton(), onPressed: _busy ? null : _complete, child: _busyChild('Đặt lại mật khẩu')),
            ],
          ],
        ),
      ),
    );
  }
}

/// Mở [ConnectForgotPasswordScreen]; trả số vừa đặt lại mật khẩu (null = bỏ).
Future<String?> openConnectForgotPassword(BuildContext context, {String? phone, ConnectRecoveryApi? api}) =>
    Navigator.of(context).push<String>(MaterialPageRoute(builder: (_) => ConnectForgotPasswordScreen(initialPhone: phone, api: api)));
