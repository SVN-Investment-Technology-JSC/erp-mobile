import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../data/connect_services.dart';
import '../../domain/connect_repositories.dart';
import '../connect_style.dart';
import '../shell/customer_shell.dart';
import 'customer_login_controller.dart';
import 'otp_input_field.dart';

/// Lối đăng nhập KHÁCH HÀNG: mã doanh nghiệp (hoặc từ link mời) -> số điện thoại -> OTP (Zalo) -> vào CustomerShell.
/// Nhớ doanh nghiệp đã vào để lần sau không phải nhập lại.
class CustomerLoginScreen extends StatefulWidget {
  const CustomerLoginScreen({super.key, this.initialTenantCode, this.inviteCode, this.repository});

  final String? initialTenantCode;
  final String? inviteCode;

  /// Thay được khi test; mặc định lấy từ [ConnectServices].
  final ConnectAuthRepository? repository;

  @override
  State<CustomerLoginScreen> createState() => _CustomerLoginScreenState();
}

class _CustomerLoginScreenState extends State<CustomerLoginScreen> {
  late final CustomerLoginController _c;
  final _tenantCtl = TextEditingController();
  final _phoneCtl = TextEditingController();
  final _emailCtl = TextEditingController();
  final _otpCtl = TextEditingController();
  bool _finishing = false;

  @override
  void initState() {
    super.initState();
    ConnectServices.instance.ensureReady();
    _c = CustomerLoginController(
      repository: widget.repository ?? ConnectServices.instance.auth,
      inviteCode: widget.inviteCode,
    )..addListener(_onChanged);
    _tenantCtl.text = widget.initialTenantCode ?? '';
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    var code = widget.initialTenantCode ?? '';
    if (code.isEmpty) {
      try {
        final prefs = await SharedPreferences.getInstance();
        code = prefs.getString(AuthProvider.kConnectLastTenantKey) ?? '';
      } catch (_) {}
    }
    if (!mounted || code.isEmpty) return;
    _tenantCtl.text = code;
    // Có sẵn doanh nghiệp (link mời hoặc đã vào lần trước): vào thẳng bước số điện thoại.
    await _c.submitTenant(code);
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _c.removeListener(_onChanged);
    _c.dispose();
    _tenantCtl.dispose();
    _phoneCtl.dispose();
    _emailCtl.dispose();
    _otpCtl.dispose();
    super.dispose();
  }

  Future<void> _verify(String code) async {
    if (_finishing || _c.busy) return;
    final session = await _c.submitOtp(code);
    if (session == null || !mounted) {
      _otpCtl.clear();
      return;
    }
    _finishing = true;
    final auth = context.read<AuthProvider>();
    final navigator = Navigator.of(context);
    final ok = await auth.startCustomerSession(session);
    if (!mounted) return;
    if (!ok) {
      _finishing = false;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('connect.login.error.staff_session'.tr())));
      return;
    }
    navigator.pushAndRemoveUntil(MaterialPageRoute<void>(builder: (_) => const CustomerShell()), (r) => false);
  }

  String? _errorText() {
    switch (_c.error) {
      case null:
        return null;
      case CustomerLoginError.invalid:
        return 'connect.login.error.invalid'.tr();
      case CustomerLoginError.otp:
        return 'connect.login.error.otp'.tr();
      case CustomerLoginError.rateLimited:
        return 'connect.login.error.rate'.tr();
      case CustomerLoginError.network:
        return 'connect.login.error.network'.tr();
      case CustomerLoginError.unavailable:
        return 'connect.login.error.unavailable'.tr();
    }
  }

  @override
  Widget build(BuildContext context) {
    final step = _c.step;
    return Scaffold(
      backgroundColor: ConnectStyle.surface,
      appBar: AppBar(
        backgroundColor: ConnectStyle.surface,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          tooltip: MaterialLocalizations.of(context).backButtonTooltip,
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          icon: const Icon(Icons.arrow_back_ios_new, size: 18, color: ConnectStyle.ink),
          onPressed: () {
            if (step == CustomerLoginStep.tenant) {
              Navigator.of(context).maybePop();
            } else {
              _otpCtl.clear();
              _c.back();
            }
          },
        ),
        title: Text('connect.login.title'.tr(), style: const TextStyle(color: ConnectStyle.ink, fontSize: 16, fontWeight: FontWeight.w700)),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: ConnectStyle.maxFormWidth),
            child: SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_c.tenant != null) _TenantHeader(name: _c.tenant!.name),
                  const SizedBox(height: 8),
                  switch (step) {
                    CustomerLoginStep.tenant => _buildTenant(),
                    CustomerLoginStep.phone => _buildPhone(),
                    CustomerLoginStep.otp => _buildOtp(),
                  },
                  if (_errorText() != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      key: const Key('loginError'),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEF2F2),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFFFECACA)),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(Icons.error_outline, size: 18, color: ConnectStyle.danger),
                          const SizedBox(width: 8),
                          Expanded(child: Text(_errorText()!, style: const TextStyle(color: ConnectStyle.danger, fontSize: 13))),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _primary({required String label, required VoidCallback? onPressed, Key? key}) => FilledButton(
    key: key,
    style: ConnectStyle.primaryButton(),
    onPressed: _c.busy ? null : onPressed,
    child: _c.busy
        ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
        : Text(label, textAlign: TextAlign.center),
  );

  Widget _link(String label, VoidCallback onTap, {Key? key}) => TextButton(
    key: key,
    style: TextButton.styleFrom(minimumSize: const Size(48, 48), foregroundColor: ConnectStyle.brandDark),
    onPressed: onTap,
    child: Text(label, textAlign: TextAlign.center),
  );

  Widget _buildTenant() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text('connect.login.tenant.heading'.tr(), style: _h1),
      const SizedBox(height: 6),
      Text('connect.login.tenant.hint'.tr(), style: _sub),
      const SizedBox(height: 18),
      TextField(
        key: const Key('tenantField'),
        controller: _tenantCtl,
        autocorrect: false,
        textInputAction: TextInputAction.done,
        textCapitalization: TextCapitalization.none,
        decoration: ConnectStyle.field('connect.login.tenant.label'.tr(), prefix: const Icon(Icons.business_outlined)),
        onChanged: (_) => _c.clearError(),
        onSubmitted: (v) => _c.submitTenant(v),
      ),
      const SizedBox(height: 16),
      _primary(key: const Key('tenantNext'), label: 'connect.common.continue'.tr(), onPressed: () => _c.submitTenant(_tenantCtl.text)),
    ],
  );

  Widget _buildPhone() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text('connect.login.phone.heading'.tr(), style: _h1),
      const SizedBox(height: 6),
      Text(_c.useEmail ? 'connect.login.phone.hint_email'.tr() : 'connect.login.phone.hint_zalo'.tr(), style: _sub),
      const SizedBox(height: 18),
      TextField(
        key: const Key('phoneField'),
        controller: _phoneCtl,
        keyboardType: TextInputType.phone,
        autofillHints: const [AutofillHints.telephoneNumber],
        textInputAction: _c.useEmail ? TextInputAction.next : TextInputAction.done,
        decoration: ConnectStyle.field('connect.login.phone.label'.tr(), hint: '09xx xxx xxx', prefix: const Icon(Icons.phone_outlined)),
        onChanged: (_) => _c.clearError(),
        onSubmitted: (_) {
          if (!_c.useEmail) _c.submitPhone(_phoneCtl.text);
        },
      ),
      if (_c.useEmail) ...[
        const SizedBox(height: 12),
        TextField(
          key: const Key('emailField'),
          controller: _emailCtl,
          keyboardType: TextInputType.emailAddress,
          autocorrect: false,
          autofillHints: const [AutofillHints.email],
          decoration: ConnectStyle.field('connect.login.email.label'.tr(), prefix: const Icon(Icons.mail_outline)),
          onChanged: (_) => _c.clearError(),
        ),
      ],
      const SizedBox(height: 16),
      _primary(
        key: const Key('phoneNext'),
        label: 'connect.login.phone.send'.tr(),
        onPressed: () => _c.submitPhone(_phoneCtl.text, email: _emailCtl.text),
      ),
      if (_c.emailFallbackAvailable)
        _link(
          _c.useEmail ? 'connect.login.use_zalo'.tr() : 'connect.login.use_email'.tr(),
          () => _c.setUseEmail(!_c.useEmail),
          key: const Key('toggleChannel'),
        ),
      _link('connect.login.change_tenant'.tr(), () {
        _otpCtl.clear();
        _c.back();
      }, key: const Key('changeTenant')),
    ],
  );

  Widget _buildOtp() {
    final ch = _c.challenge!;
    final viaEmail = ch.channel.name == 'email';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('connect.login.otp.heading'.tr(), style: _h1),
        const SizedBox(height: 6),
        Text(
          (viaEmail ? 'connect.login.otp.sent_email' : 'connect.login.otp.sent_zalo').tr(args: {'target': ch.maskedTarget}),
          style: _sub,
        ),
        const SizedBox(height: 20),
        OtpInputField(controller: _otpCtl, enabled: !_c.busy, hasError: _c.error == CustomerLoginError.otp, onCompleted: _verify),
        const SizedBox(height: 16),
        _primary(key: const Key('otpVerify'), label: 'connect.login.otp.verify'.tr(), onPressed: () => _verify(_otpCtl.text)),
        const SizedBox(height: 4),
        _link(
          _c.resendLeft > 0
              ? 'connect.login.otp.resend_in'.tr(args: {'s': _c.resendLeft})
              : 'connect.login.otp.resend'.tr(),
          () {
            if (_c.canResend) _c.resend();
          },
          key: const Key('otpResend'),
        ),
        _link('connect.login.otp.change_phone'.tr(), () {
          _otpCtl.clear();
          _c.back();
        }, key: const Key('otpChangePhone')),
      ],
    );
  }

  static const TextStyle _h1 = TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: ConnectStyle.ink);
  static const TextStyle _sub = TextStyle(fontSize: 14, color: ConnectStyle.muted, height: 1.4);
}

class _TenantHeader extends StatelessWidget {
  const _TenantHeader({required this.name});
  final String name;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: ConnectStyle.line)),
      child: Row(
        children: [
          ConnectAvatar(name: name, size: 40),
          const SizedBox(width: 12),
          Expanded(
            child: Text(name, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: ConnectStyle.ink)),
          ),
        ],
      ),
    );
  }
}
