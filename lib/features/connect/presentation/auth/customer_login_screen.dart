import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:flutter/services.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../data/connect_services.dart';
import '../../data/connect_workspace_actions.dart';
import '../../domain/connect_repositories.dart';
import '../connect_style.dart';
import '../shell/customer_shell.dart';
import 'customer_login_controller.dart';
import 'otp_input_field.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Đăng nhập bằng SỐ ĐIỆN THOẠI (TUỲ CHỌN, chỉ hiện khi OA Zalo đã cấu hình): số -> mã 6 số gửi qua Zalo -> gom các doanh nghiệp của số này vào ví.
/// Dành cho khách đã từng xác minh số, đổi máy hoặc mất ví. Cách vào chính vẫn là link/QR mời (không OTP). KHÔNG có email.
class CustomerLoginScreen extends StatefulWidget {
  const CustomerLoginScreen({super.key, this.repository});

  /// Thay được khi test; mặc định lấy từ [ConnectServices].
  final ConnectAuthRepository? repository;

  @override
  State<CustomerLoginScreen> createState() => _CustomerLoginScreenState();
}

class _CustomerLoginScreenState extends State<CustomerLoginScreen> {
  late final CustomerLoginController _c;
  final _phoneCtl = TextEditingController();
  final _otpCtl = TextEditingController();
  bool _finishing = false;

  @override
  void initState() {
    super.initState();
    ConnectServices.instance.ensureReady();
    _c = CustomerLoginController(repository: widget.repository ?? ConnectServices.instance.auth)..addListener(_onChanged);
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _c.removeListener(_onChanged);
    _c.dispose();
    _phoneCtl.dispose();
    _otpCtl.dispose();
    super.dispose();
  }

  Future<void> _verify(String code) async {
    if (_finishing || _c.busy) return;
    final identity = await _c.submitOtp(code);
    if (identity == null || !mounted) {
      _otpCtl.clear();
      return;
    }
    _finishing = true;
    final auth = context.read<AuthProvider>();
    final navigator = Navigator.of(context);
    if (auth.isLoggedIn) {
      _finishing = false;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('connect.login.error.staff_session'.tr())));
      return;
    }
    await ConnectWorkspaceActions(auth).adoptVerified(identity, activate: identity.workspaces.length == 1 ? identity.workspaces.first.tenantCode : null);
    if (!mounted) return;
    if (!auth.isCustomerSession) {
      _finishing = false;
      _otpCtl.clear();
      return;
    }
    navigator.pushAndRemoveUntil(MaterialPageRoute<void>(builder: (_) => const CustomerShell()), (r) => false);
  }

  /// Đọc clipboard CHỈ khi khách bấm "Dán mã" (không bao giờ đọc tự động).
  Future<void> _pasteCode() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final match = RegExp(r'\d{6}').firstMatch(data?.text ?? '');
    if (match == null) return;
    _otpCtl.text = match.group(0)!;
    await _verify(_otpCtl.text);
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
      case CustomerLoginError.deviceBound:
        return 'connect.invite.device_bound'.tr();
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
          icon: const Icon(LucideIcons.chevronLeft, size: 18, color: ConnectStyle.ink),
          onPressed: () {
            if (step == CustomerLoginStep.phone) {
              Navigator.of(context).maybePop();
            } else {
              _otpCtl.clear();
              _c.back();
            }
          },
        ),
        title: Text('connect.login.title'.tr(), style: const TextStyle(color: ConnectStyle.ink, fontSize: 16, fontWeight: FontWeight.w700)),
        actions: const [ConnectHelpButton('connect.login.phone.hint')],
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
                  if (step == CustomerLoginStep.phone) _buildPhone() else _buildOtp(),
                  if (_errorText() != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      key: const Key('loginError'),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: WebPalette.danger50Xfef2f2,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: WebPalette.danger100Xfecaca),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(LucideIcons.circleAlert, size: 18, color: ConnectStyle.danger),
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

  Widget _buildPhone() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text('connect.login.phone.heading'.tr(), style: _h1),
      const SizedBox(height: 18),
      TextField(
        key: const Key('phoneField'),
        controller: _phoneCtl,
        keyboardType: TextInputType.phone,
        autofillHints: const [AutofillHints.telephoneNumber],
        textInputAction: TextInputAction.done,
        decoration: ConnectStyle.field('connect.login.phone.label'.tr(), hint: '09xx xxx xxx', prefix: const Icon(LucideIcons.phone)),
        onChanged: (_) => _c.clearError(),
        onSubmitted: (v) => _c.submitPhone(v),
      ),
      const SizedBox(height: 16),
      _primary(key: const Key('phoneNext'), label: 'connect.login.send_code'.tr(), onPressed: () => _c.submitPhone(_phoneCtl.text)),
    ],
  );

  Widget _buildOtp() {
    final ch = _c.challenge!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('connect.login.otp.heading'.tr(), style: _h1),
        const SizedBox(height: 6),
        Text('connect.login.otp.sent_zalo'.tr(args: {'target': ch.maskedTarget}), style: _sub),
        const SizedBox(height: 20),
        OtpInputField(controller: _otpCtl, enabled: !_c.busy, hasError: _c.error == CustomerLoginError.otp, onCompleted: _verify),
        const SizedBox(height: 4),
        _link('connect.login.otp.paste'.tr(), _pasteCode, key: const Key('otpPaste')),
        _primary(key: const Key('otpVerify'), label: 'connect.login.otp.verify'.tr(), onPressed: () => _verify(_otpCtl.text)),
        const SizedBox(height: 4),
        _link(
          _c.resendLeft > 0 ? 'connect.login.otp.resend_in'.tr(args: {'s': _c.resendLeft}) : 'connect.login.otp.resend'.tr(),
          () {
            if (_c.canResend) _c.resend();
          },
          key: const Key('otpResend'),
        ),
        _link('connect.login.otp.change_phone'.tr(), () {
          _otpCtl.clear();
          _c.back();
        }, key: const Key('otpChange')),
      ],
    );
  }

  static const TextStyle _h1 = TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: ConnectStyle.ink);
  static const TextStyle _sub = TextStyle(fontSize: 14, color: ConnectStyle.muted, height: 1.4);
}
