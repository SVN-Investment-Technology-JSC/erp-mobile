import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../data/connect_account_service.dart';
import '../../data/connect_services.dart';
import '../../data/connect_biometric.dart';
import '../../domain/connect_account.dart';
import '../../domain/connect_links.dart';
import '../../domain/connect_models.dart';
import '../../domain/connect_phone.dart';
import '../connect_customer_theme.dart';
import '../connect_style.dart';
import '../shell/customer_shell.dart';
import '../../data/account/connect_recovery_api.dart' show connectLooksLikeEmail;
import 'connect_biometric_offer.dart';
import 'connect_recovery_email.dart';

enum _Step { invite, phone, login, create, reset, email }

/// Mở link / quét QR / nhập mã mời (mọi loại lời mời doanh nghiệp: link cá nhân, link chung/QR, nhóm, mời đồng nghiệp, mã gõ tay), màu xanh của phía khách.
///
/// 1. Màn mời: "Công ty «X» mời bạn tham gia kênh làm việc" (nhóm: "…tham gia nhóm «Y»"), người mời, hạn, mã mời, khách hàng CRM, nút "Tiếp tục".
/// 2. Máy ĐÃ đăng nhập tài khoản (phiên lưu an toàn; khoá vân tay/Face ID thì mở khoá trước): áp lời mời (`account/link`) và vào thẳng chat.
/// 3. Chưa đăng nhập: "Xác nhận số điện thoại" (lời mời gắn sẵn số: điền sẵn dạng che, không đổi được) → `account/invite/phone`:
///    - số đã có tài khoản: nhập mật khẩu (`account/invite/login`, áp lời mời luôn); "Quên mật khẩu" đặt lại khi link do doanh nghiệp cấp cho đúng tài khoản;
///    - số chưa có: đặt mật khẩu 2 lần + tên (điền sẵn) + EMAIL + đồng ý Thoả thuận (+ mã OTP khi nền tảng bật) → `account/register`, rồi
///      xác nhận email bằng mã 6 số (`account/email/start|verify`, email khôi phục khi quên mật khẩu) mới vào chat.
///    Xong mới vào chat. Không còn đường "vào nhanh không cần tài khoản".
class InviteStartScreen extends StatefulWidget {
  const InviteStartScreen({super.key, required this.tenantCode, this.inviteCode, this.via});

  final String tenantCode;
  final String? inviteCode;

  /// Lối vào để lưu vết người mời: `qr` (link có `?v=qr`), `code` (gõ mã tay), null = link.
  final String? via;

  @override
  State<InviteStartScreen> createState() => _InviteStartScreenState();
}

class _InviteStartScreenState extends State<InviteStartScreen> {
  final _nameCtl = TextEditingController();
  final _phoneCtl = TextEditingController();
  final _passwordCtl = TextEditingController();
  final _confirmCtl = TextEditingController();
  final _otpCtl = TextEditingController();
  final _emailCtl = TextEditingController();

  /// Vừa tạo tài khoản: chờ xác nhận email khôi phục rồi mới vào chat.
  CustomerSession? _registered;
  ConnectInvitePreview? _preview;
  ConnectAccountTerms? _terms;
  ConnectInvitePhoneCheck? _checked;
  String? _otpRequestId;
  _Step _step = _Step.invite;
  bool _loading = true;
  bool _invalid = false;
  bool _busy = false;
  bool _agree = false;
  bool _autoTried = false;
  String? _error;
  String? _notice;

  String get _code => widget.inviteCode ?? '';
  ConnectAccountService _service() => ConnectAccountService(auth: context.read<AuthProvider>());

  /// Lời mời gắn sẵn số: không gửi số (máy chủ dùng số của lời mời).
  bool get _fixedPhone => (_preview?.phoneMasked ?? '').isNotEmpty || _checked?.fixed == true;
  String? get _phoneParam => _fixedPhone ? null : _phoneCtl.text;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _nameCtl.dispose();
    _phoneCtl.dispose();
    _passwordCtl.dispose();
    _confirmCtl.dispose();
    _otpCtl.dispose();
    _emailCtl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final services = ConnectServices.instance..ensureReady();
    try {
      final p = await services.auth.resolveInvite(widget.tenantCode, inviteCode: widget.inviteCode);
      if (!mounted) return;
      setState(() {
        _preview = p;
        _loading = false;
        if (_nameCtl.text.isEmpty) {
          final name = (p.inviteeName ?? '').trim();
          if (name.isNotEmpty) _nameCtl.text = name;
        }
        final phone = (p.phone ?? '').trim();
        if (_phoneCtl.text.isEmpty && phone.isNotEmpty && (p.phoneMasked ?? '').isEmpty) _phoneCtl.text = connectPhoneLabel(phone);
      });
      _autoLink();
    } catch (_) {
      // Mã sai / hết hạn / đã dùng: một thông báo chung (chống dò).
      if (mounted) setState(() { _loading = false; _invalid = true; });
    }
  }

  /// Máy đã đăng nhập tài khoản (không khoá sinh trắc học): áp lời mời và vào thẳng chat, không hỏi gì.
  void _autoLink() {
    if (_autoTried || !mounted) return;
    _autoTried = true;
    final account = context.read<AuthProvider>().customerAccount;
    if (account != null && !account.locked) _link();
  }

  Future<void> _loadTerms() async {
    if (_terms != null) return;
    try {
      final t = await _service().currentTerms();
      if (mounted) setState(() => _terms = t);
    } catch (_) {}
  }

  void _go(_Step step) {
    FocusScope.of(context).unfocus();
    setState(() {
      _step = step;
      _error = null;
      _passwordCtl.clear();
      _confirmCtl.clear();
    });
    if (step == _Step.create) _loadTerms();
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
    } on ConnectAccountException catch (e) {
      if (mounted) setState(() => _error = connectAccountErrorText(e));
    } on ConnectAuthException catch (e) {
      final key = switch (e.error) {
        ConnectAuthError.rateLimited => 'connect.login.error.rate',
        ConnectAuthError.network => 'connect.login.error.network',
        _ => 'connect.invite.failed',
      };
      if (mounted) setState(() => _error = key.tr());
    } catch (_) {
      if (mounted) setState(() => _error = 'connect.invite.failed'.tr());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Đã vào doanh nghiệp: (gợi ý bật Face ID / vân tay khi vừa có tài khoản) rồi mở thẳng hội thoại vừa vào trong vỏ khách.
  Future<void> _entered(CustomerSession session, {bool offerBiometric = false}) async {
    final navigator = Navigator.of(context);
    if (offerBiometric) await ConnectBiometricOffer.maybeShow(context);
    if (!mounted) return;
    final conv = session.joinedConversationId;
    ConnectLinkInbox.pending.value = ConnectLink(tenantCode: session.tenantCode, conversationId: (conv ?? '').isEmpty ? null : conv);
    if (CustomerShell.mounted > 0) {
      navigator.popUntil((r) => r.isFirst);
    } else {
      navigator.pushAndRemoveUntil(MaterialPageRoute<void>(builder: (_) => const CustomerShell()), (r) => false);
    }
  }

  void _confirmPhone() {
    if (!_fixedPhone && !looksLikeCustomerPhone(_phoneCtl.text)) {
      setState(() => _error = 'connect.account.auth.bad_phone'.tr());
      return;
    }
    final service = _service();
    _run(() async {
      final checked = await service.invitePhone(tenantCode: widget.tenantCode, invitationCode: _code, phone: _phoneParam);
      if (!mounted) return;
      setState(() {
        _checked = checked;
        _otpRequestId = null;
        _otpCtl.clear();
      });
      _go(checked.hasAccount ? _Step.login : _Step.create);
    });
  }

  void _register() {
    final needName = (_preview?.inviteeName ?? '').trim().isEmpty;
    if (needName && _nameCtl.text.trim().isEmpty) {
      setState(() => _error = 'connect.account.auth.need_name'.tr());
      return;
    }
    final problem = connectNewPasswordProblem(password: _passwordCtl.text, confirm: _confirmCtl.text, terms: _agree);
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    final terms = _terms;
    if (terms == null) {
      setState(() => _error = 'connect.account.auth.terms_missing'.tr());
      _loadTerms();
      return;
    }
    if (_checked?.otpRequired == true && (_otpRequestId == null || _otpCtl.text.trim().isEmpty)) {
      setState(() => _error = 'connect.account.auth.otp_needed'.tr());
      return;
    }
    // Email khôi phục bắt buộc với tài khoản mới (quên mật khẩu bằng email).
    if (!connectLooksLikeEmail(_emailCtl.text)) {
      setState(() => _error = 'Email không hợp lệ');
      return;
    }
    final service = _service();
    _run(() async {
      try {
        final session = await service.register(
          tenantCode: widget.tenantCode,
          invitationCode: _code,
          displayName: _nameCtl.text.trim().isEmpty ? (_preview?.inviteeName ?? '') : _nameCtl.text.trim(),
          phone: _phoneParam,
          password: _passwordCtl.text,
          acceptTermsVersion: terms.version,
          otpRequestId: _otpRequestId,
          otpCode: _otpRequestId == null ? null : _otpCtl.text,
        );
        // Tài khoản mới: xác nhận email khôi phục (mã 6 số) rồi mới vào chat.
        if (mounted) {
          setState(() => _registered = session);
          _go(_Step.email);
        }
      } on ConnectAccountException catch (e) {
        if (e.error == ConnectAccountError.phoneTaken) {
          // Số vừa có tài khoản (máy khác vừa tạo): sang bước nhập mật khẩu.
          if (mounted) _go(_Step.login);
          if (mounted) setState(() => _error = 'connect.account.auth.phone_taken_login'.tr());
          return;
        }
        if (e.error == ConnectAccountError.termsOutdated) {
          // Thoả thuận vừa đổi: tải bản mới, bỏ dấu đồng ý để khách đọc và đồng ý lại.
          if (mounted) setState(() { _terms = null; _agree = false; });
          await _loadTerms();
        }
        rethrow;
      }
    });
  }

  void _sendOtp() {
    final service = _service();
    _run(() async {
      final id = await service.requestInviteOtp(tenantCode: widget.tenantCode, invitationCode: _code, phone: _phoneParam);
      if (mounted) setState(() { _otpRequestId = id; _notice = 'connect.account.auth.otp_sent'.tr(args: {'phone': _checked?.phoneMasked ?? ''}); });
    });
  }

  void _login() {
    if (_passwordCtl.text.isEmpty) {
      setState(() => _error = 'connect.account.auth.need_password'.tr());
      return;
    }
    final service = _service();
    _run(() async {
      final session = await service.inviteLogin(tenantCode: widget.tenantCode, invitationCode: _code, phone: _phoneParam, password: _passwordCtl.text);
      if (mounted) await _entered(session, offerBiometric: true);
    });
  }

  void _reset() {
    final problem = connectNewPasswordProblem(password: _passwordCtl.text, confirm: _confirmCtl.text);
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    final service = _service();
    _run(() async {
      final session = await service.inviteResetPassword(tenantCode: widget.tenantCode, invitationCode: _code, newPassword: _passwordCtl.text);
      if (mounted) await _entered(session, offerBiometric: true);
    });
  }

  /// Quên mật khẩu bằng Số điện thoại + Email đã xác nhận (máy chủ cũ: lời nhắc xin link vào lại ngay trong màn đó).
  Future<void> _forgotByEmail() async {
    final done = await openConnectForgotPassword(context, phone: _fixedPhone ? null : _phoneCtl.text);
    if (done != null && mounted) {
      setState(() {
        _passwordCtl.clear();
        _error = null;
      });
    }
  }

  void _link() {
    final auth = context.read<AuthProvider>();
    final service = _service();
    _run(() async {
      // Tài khoản khoá vân tay/Face ID: mở khoá trước rồi mới áp lời mời.
      if (auth.customerAccount?.locked == true) {
        final r = await ConnectAccountBiometric(auth: auth).unlock(reason: 'connect.account.bio.reason'.tr());
        if (r != ConnectBiometricUnlock.ok) throw const ConnectAccountException(ConnectAccountError.sessionExpired);
      }
      final session = await service.link(tenantCode: widget.tenantCode, invitationCode: _code);
      if (mounted) await _entered(session);
    });
  }

  void _otherAccount() {
    final service = _service();
    _run(() async {
      await service.logoutAccount();
      if (mounted) setState(() => _step = _Step.phone);
    });
  }

  Future<void> _copyShortCode(String code) async {
    try {
      await Clipboard.setData(ClipboardData(text: code));
      if (mounted) setState(() => _notice = 'connect.invite.code_copied'.tr());
    } catch (_) {
      if (mounted) setState(() => _notice = 'connect.invite.short_code'.tr(args: {'code': code}));
    }
  }

  @override
  Widget build(BuildContext context) {
    final preview = _preview;
    if (_loading) {
      return const ConnectAccountScaffold(
        title: 'ERP Connect',
        center: true,
        child: Padding(padding: EdgeInsets.only(top: 80), child: Center(child: CircularProgressIndicator(color: ConnectCustomerTheme.accentStrong))),
      );
    }
    if (_invalid || preview == null) return _invalidView();
    return PopScope(
      canPop: _step == _Step.invite,
      onPopInvokedWithResult: (didPop, _) {
        // Bước xác nhận email (tài khoản vừa tạo) là bắt buộc: không quay lại.
        if (didPop || _step == _Step.email) return;
        _go(switch (_step) { _Step.reset => _Step.login, _Step.phone => _Step.invite, _ => _Step.phone });
      },
      child: switch (_step) {
        _Step.invite => _inviteView(preview),
        _Step.phone => _phoneView(preview),
        _Step.login => _loginView(preview),
        _Step.create => _createView(preview),
        _Step.reset => _resetView(preview),
        _Step.email => _emailView(),
      },
    );
  }

  Widget _invalidView() => ConnectAccountScaffold(
    title: 'ERP Connect',
    onBack: () => Navigator.of(context).maybePop(),
    center: true,
    child: Column(
      key: const Key('inviteInvalid'),
      children: [
        const SizedBox(height: 40),
        Text('connect.invite.invalid'.tr(), textAlign: TextAlign.center, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: ConnectCustomerTheme.text)),
        const SizedBox(height: 8),
        Text('connect.invite.invalid_hint'.tr(), textAlign: TextAlign.center, style: ConnectCustomerTheme.mutedStyle),
      ],
    ),
  );

  Widget _errorText() => _error == null
      ? const SizedBox.shrink()
      : Padding(padding: const EdgeInsets.only(top: 8), child: Text(_error!, key: const Key('inviteError'), style: ConnectCustomerTheme.error));

  Widget _busyChild(String label) => _busy
      ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: ConnectCustomerTheme.primaryText))
      : Text(label);

  // ------------------------------------------------------------------ màn 1

  static bool _hasCompanyWord(String name) => RegExp(r'^(công ty|cty|company)\b', caseSensitive: false).hasMatch(name.trim());

  static String _groupLabel(ConnectInvitePreview p) => (p.label ?? '').trim().isEmpty ? p.tenant.name : p.label!.trim();

  Widget _inviteView(ConnectInvitePreview p) {
    final tenant = p.tenant;
    final parts = inviteExpiryParts(p.expiresAt, p.maxUses);
    final expiry = [
      if (parts.days != null) 'connect.invite.expires_days'.tr(args: {'n': parts.days}),
      if (parts.hours != null) 'connect.invite.expires_hours'.tr(args: {'n': parts.hours}),
      if (parts.uses == 1) 'connect.invite.uses_once'.tr() else if (parts.uses != null) 'connect.invite.uses_many'.tr(args: {'n': parts.uses}),
    ].join(', ');
    final shortCode = normalizeInviteShortCode(p.shortCode ?? '');
    final inviter = [(p.inviterName ?? '').trim(), (p.inviterTitle ?? '').trim()].where((s) => s.isNotEmpty).join(' · ');
    final crm = (p.crmCustomerLabel ?? '').trim();
    return ConnectAccountScaffold(
      title: 'ERP Connect',
      onBack: () => Navigator.of(context).maybePop(),
      center: true,
      child: Column(
        key: const Key('inviteLanding'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 8),
          Center(child: ConnectTenantLogo(name: tenant.name, logoUrl: tenant.logoUrl, size: 76)),
          const SizedBox(height: 16),
          Text.rich(
            TextSpan(
              // Tên doanh nghiệp đã bắt đầu bằng "Công ty"/"Cty" thì không lặp chữ "Công ty" của mẫu.
              children: switch ((p.isGroup, _hasCompanyWord(tenant.name))) {
                (true, false) => connectBoldArgs('connect.invite.lead_group'.tr(), {'tenant': tenant.name, 'group': _groupLabel(p)}),
                (true, true) => connectBoldArgs('connect.invite.lead_group_named'.tr(), {'tenant': tenant.name, 'group': _groupLabel(p)}),
                (false, false) => connectBoldArgs('connect.invite.lead'.tr(), {'tenant': tenant.name}),
                (false, true) => connectBoldArgs('connect.invite.lead_named'.tr(), {'tenant': tenant.name}),
              },
            ),
            key: const Key('inviteTenantName'),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 16, color: ConnectCustomerTheme.text, height: 1.4),
          ),
          if (inviter.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text('connect.invite.invited_by'.tr(args: {'name': inviter}), key: const Key('inviteInviter'), textAlign: TextAlign.center, style: ConnectCustomerTheme.mutedStyle),
          ],
          const SizedBox(height: 10),
          Text(
            expiry.isEmpty ? 'connect.invite.open_hint'.tr() : 'connect.invite.open_hint_expiry'.tr(args: {'expiry': expiry}),
            key: const Key('inviteExpiry'),
            textAlign: TextAlign.center,
            style: ConnectCustomerTheme.mutedStyle,
          ),
          const SizedBox(height: 16),
          FilledButton(key: const Key('inviteContinue'), style: ConnectCustomerTheme.primaryButton(), onPressed: () => _go(_Step.phone), child: Text('connect.common.continue'.tr())),
          if (shortCode != null) ...[
            const SizedBox(height: 8),
            OutlinedButton(
              key: const Key('inviteShortCode'),
              style: ConnectCustomerTheme.outlineButton(),
              onPressed: () => _copyShortCode(shortCode),
              child: Text('connect.invite.short_code'.tr(args: {'code': shortCode})),
            ),
          ],
          if (_notice != null) ...[
            const SizedBox(height: 6),
            Text(_notice!, key: const Key('inviteNotice'), textAlign: TextAlign.center, style: const TextStyle(color: ConnectCustomerTheme.success, fontSize: 13)),
          ],
          if (crm.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text('connect.invite.crm_label'.tr(args: {'crm': crm}), key: const Key('inviteCrm'), textAlign: TextAlign.center, style: ConnectCustomerTheme.mutedStyle),
          ],
        ],
      ),
    );
  }

  // ------------------------------------------------------------------ màn 2

  String _welcome(ConnectInvitePreview p) {
    final name = welcomeName(inviteeName: p.inviteeName, crmCustomerLabel: p.crmCustomerLabel);
    return name.isEmpty ? 'connect.account.auth.welcome_you'.tr() : 'connect.account.auth.welcome'.tr(args: {'name': name});
  }

  Widget _phoneLine() => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Row(
      children: [
        Expanded(
          child: Text.rich(
            TextSpan(children: connectBoldArgs('connect.account.auth.phone_line'.tr(), {'phone': _checked?.phoneMasked ?? _preview?.phoneMasked ?? _phoneCtl.text})),
            key: const Key('invitePhoneLine'),
          ),
        ),
        if (!_fixedPhone)
          TextButton(key: const Key('inviteChangePhone'), style: ConnectCustomerTheme.linkButton(), onPressed: () => _go(_Step.phone), child: Text('connect.account.auth.change_phone'.tr())),
      ],
    ),
  );

  Widget _phoneView(ConnectInvitePreview p) {
    final account = context.watch<AuthProvider>().customerAccount;
    if (account != null) {
      // Đã đăng nhập (đang áp lời mời tự động, hoặc tài khoản khoá sinh trắc học / áp lời mời lỗi): "Vào kênh" thử lại, "Dùng tài khoản khác".
      final who = (account.phone ?? '').isNotEmpty ? connectPhoneLabel(account.phone!) : account.displayName;
      return ConnectAccountScaffold(
        title: _welcome(p),
        onBack: () => _go(_Step.invite),
        child: Column(
          key: const Key('inviteLinked'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text.rich(TextSpan(children: connectBoldArgs('connect.account.auth.signed_in_as'.tr(), {'phone': who})), key: const Key('inviteLinkedAs')),
            _errorText(),
            const SizedBox(height: 12),
            FilledButton(key: const Key('inviteEnter'), style: ConnectCustomerTheme.primaryButton(), onPressed: _busy ? null : _link, child: _busyChild('connect.account.auth.enter'.tr())),
            TextButton(key: const Key('inviteOtherAccount'), style: ConnectCustomerTheme.linkButton(), onPressed: _busy ? null : _otherAccount, child: Text('connect.account.auth.other_account'.tr())),
          ],
        ),
      );
    }
    final masked = (p.phoneMasked ?? '').trim();
    return ConnectAccountScaffold(
      title: _welcome(p),
      onBack: () => _go(_Step.invite),
      child: AutofillGroup(
        child: Column(
          key: const Key('invitePhoneStep'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text.rich(TextSpan(children: connectBoldArgs('connect.account.auth.phone_intro'.tr(), {'tenant': p.tenant.name}))),
            const SizedBox(height: 8),
            if (masked.isNotEmpty) ...[
              TextField(
                key: const Key('invitePhoneFixed'),
                controller: TextEditingController(text: masked),
                readOnly: true,
                style: const TextStyle(color: ConnectCustomerTheme.text, fontSize: 15),
                decoration: ConnectCustomerTheme.input('connect.account.auth.phone'.tr()),
              ),
              const SizedBox(height: 6),
              Text('connect.account.auth.phone_fixed_hint'.tr(), style: ConnectCustomerTheme.mutedStyle),
            ] else
              connectPhoneField(_phoneCtl, key: const Key('invitePhone'), onChanged: (_) => _error == null ? null : setState(() => _error = null)),
            _errorText(),
            const SizedBox(height: 12),
            FilledButton(
              key: const Key('invitePhoneSubmit'),
              style: ConnectCustomerTheme.primaryButton(),
              onPressed: _busy ? null : _confirmPhone,
              child: _busyChild((masked.isNotEmpty ? 'connect.account.auth.phone_confirm_fixed' : 'connect.common.continue').tr()),
            ),
            const ConnectAccountTicks(),
          ],
        ),
      ),
    );
  }

  Widget _loginView(ConnectInvitePreview p) => ConnectAccountScaffold(
    title: _welcome(p),
    onBack: () => _go(_Step.phone),
    child: AutofillGroup(
      child: Column(
        key: const Key('inviteLogin'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text.rich(TextSpan(children: connectBoldArgs('connect.account.auth.login_intro'.tr(), {'tenant': p.tenant.name}))),
          const SizedBox(height: 8),
          _phoneLine(),
          ConnectPasswordField(key: const Key('linkPassword'), controller: _passwordCtl, hint: 'connect.account.auth.password'.tr(), textInputAction: TextInputAction.done, onSubmitted: (_) => _login()),
          _errorText(),
          const SizedBox(height: 12),
          FilledButton(key: const Key('linkSubmit'), style: ConnectCustomerTheme.primaryButton(), onPressed: _busy ? null : _login, child: _busyChild('connect.account.auth.login_enter'.tr())),
          TextButton(
            key: const Key('inviteForgot'),
            style: ConnectCustomerTheme.linkButton(),
            // Link do doanh nghiệp cấp cho đúng tài khoản: đặt lại ngay; còn lại: quên mật khẩu bằng email đã xác nhận.
            onPressed: () => _checked?.canReset == true ? _go(_Step.reset) : _forgotByEmail(),
            child: Text('connect.account.auth.forgot'.tr()),
          ),
        ],
      ),
    ),
  );

  /// Xác nhận email khôi phục ngay sau khi tạo tài khoản (gửi mã tới email vừa nhập).
  Widget _emailView() => ConnectAccountScaffold(
    title: 'Email khôi phục',
    child: ConnectEmailCodeForm(
      key: const Key('inviteEmailStep'),
      initialEmail: _emailCtl.text.trim(),
      autoStart: true,
      onVerified: (_) {
        final session = _registered;
        if (session != null) unawaited(_entered(session, offerBiometric: true));
      },
    ),
  );

  Widget _resetView(ConnectInvitePreview p) => ConnectAccountScaffold(
    title: 'connect.account.auth.reset_title'.tr(),
    onBack: () => _go(_Step.login),
    child: AutofillGroup(
      child: Column(
        key: const Key('inviteReset'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text.rich(TextSpan(children: connectBoldArgs('connect.account.auth.reset_intro'.tr(), {'tenant': p.tenant.name}))),
          const SizedBox(height: 8),
          _phoneLine(),
          ConnectPasswordField(key: const Key('resetPassword'), controller: _passwordCtl, hint: 'connect.account.auth.password_new'.tr(args: {'n': kConnectPasswordMinLength}), newPassword: true),
          const SizedBox(height: 10),
          ConnectPasswordField(key: const Key('resetConfirm'), controller: _confirmCtl, hint: 'connect.account.auth.password_confirm'.tr(), newPassword: true, textInputAction: TextInputAction.done),
          _errorText(),
          const SizedBox(height: 12),
          FilledButton(key: const Key('resetSubmit'), style: ConnectCustomerTheme.primaryButton(), onPressed: _busy ? null : _reset, child: _busyChild('connect.account.auth.reset_submit'.tr())),
        ],
      ),
    ),
  );

  Widget _createView(ConnectInvitePreview p) {
    final needName = (p.inviteeName ?? '').trim().isEmpty;
    return ConnectAccountScaffold(
      title: _welcome(p),
      onBack: () => _go(_Step.phone),
      child: AutofillGroup(
        child: Column(
          key: const Key('inviteVerify'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('connect.account.auth.create_intro'.tr()),
            const SizedBox(height: 8),
            _phoneLine(),
            if (needName) ...[connectNameField(_nameCtl, key: const Key('regName')), const SizedBox(height: 10)],
            TextField(
              key: const Key('regEmail'),
              controller: _emailCtl,
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email],
              textInputAction: TextInputAction.next,
              style: const TextStyle(color: ConnectCustomerTheme.text, fontSize: 15),
              decoration: ConnectCustomerTheme.input('Email'),
            ),
            const SizedBox(height: 10),
            ConnectPasswordField(key: const Key('regPassword'), controller: _passwordCtl, hint: 'connect.account.auth.password_new'.tr(args: {'n': kConnectPasswordMinLength}), newPassword: true),
            const SizedBox(height: 10),
            ConnectPasswordField(
              key: const Key('regConfirm'),
              controller: _confirmCtl,
              hint: 'connect.account.auth.password_confirm'.tr(),
              newPassword: true,
              textInputAction: TextInputAction.done,
            ),
            if (_checked?.otpRequired == true) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const Key('regOtp'),
                      controller: _otpCtl,
                      keyboardType: TextInputType.number,
                      autofillHints: const [AutofillHints.oneTimeCode],
                      style: const TextStyle(color: ConnectCustomerTheme.text, fontSize: 15),
                      decoration: ConnectCustomerTheme.input('connect.account.auth.otp_code'.tr()),
                    ),
                  ),
                  TextButton(
                    key: const Key('regOtpSend'),
                    style: ConnectCustomerTheme.linkButton(),
                    onPressed: _busy ? null : _sendOtp,
                    child: Text((_otpRequestId == null ? 'connect.account.auth.otp_send' : 'connect.account.auth.otp_resend').tr()),
                  ),
                ],
              ),
              if (_notice != null) Text(_notice!, key: const Key('regOtpSent'), style: const TextStyle(color: ConnectCustomerTheme.success, fontSize: 13)),
            ],
            ConnectTermsCheck(value: _agree, onChanged: (v) => setState(() => _agree = v), terms: _terms),
            _errorText(),
            const SizedBox(height: 12),
            FilledButton(key: const Key('regSubmit'), style: ConnectCustomerTheme.primaryButton(), onPressed: _busy ? null : _register, child: _busyChild('connect.account.auth.register_submit'.tr())),
          ],
        ),
      ),
    );
  }
}
