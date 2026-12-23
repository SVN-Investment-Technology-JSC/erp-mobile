import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../data/connect_account_service.dart';
import '../../data/connect_services.dart';
import '../../data/connect_workspace_actions.dart';
import '../../domain/connect_account.dart';
import '../../domain/connect_links.dart';
import '../../domain/connect_models.dart';
import '../../domain/connect_phone.dart';
import '../connect_customer_theme.dart';
import '../connect_style.dart';
import '../../data/api/connect_w3_api.dart';
import '../shell/customer_shell.dart';
import 'connect_biometric_offer.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

enum _Step { invite, verify, login, guest }

/// Mở link / quét QR / nhập mã mời: mẫu màn 1 "Nhận QR mời & kích hoạt" và màn 2 "Đăng nhập / Xác thực" (không OTP), màu xanh của phía khách.
///
/// 1. Màn mời: "Công ty «X» mời bạn tham gia kênh làm việc" (nhóm: "…tham gia nhóm «Y»"), người mời, hạn ("hết hạn sau 7 ngày, dùng 1 lần"),
///    "Nhập mã mời: ABC-7K2Q", "Mã mời gắn sẵn với khách hàng trong ERP (KH0123 – Cty Minh Phát)", nút "Tiếp tục".
/// 2. "Chào mừng «tên»" — "Xác minh để vào kênh:" tên (khi lời mời chưa điền sẵn), số điện thoại, mật khẩu + nhập lại, đồng ý Thoả thuận ứng
///    dụng, ba dòng ✔ → `account/register`. Số đã có tài khoản (409 `phone_taken`) → "Đăng nhập để liên kết" (`account/login` + `account/link`).
///    Đã đăng nhập tài khoản trên máy → "Vào kênh" (`account/link`). Vẫn còn "Vào nhanh không cần tài khoản" (`guest/start`).
class InviteStartScreen extends StatefulWidget {
  const InviteStartScreen({super.key, required this.tenantCode, this.inviteCode, this.via, this.isGroupLink = false, this.w3Api});

  final String tenantCode;
  final String? inviteCode;

  /// Lối vào gửi kèm `guest/start` để lưu vết người mời: `qr` (link có `?v=qr`), `code` (gõ mã tay), null = link.
  final String? via;

  /// Link vào NHÓM (`/<mã-dn>/nhom/<mã>`): hiện màn 21 "Lời mời tham gia nhóm" [Xin tham gia] [Từ chối].
  final bool isGroupLink;

  /// API xem trước lời mời nhóm (công khai); mặc định theo chế độ chạy.
  final ConnectCustomerW3Api? w3Api;

  @override
  State<InviteStartScreen> createState() => _InviteStartScreenState();
}

class _InviteStartScreenState extends State<InviteStartScreen> {
  final _nameCtl = TextEditingController();
  final _phoneCtl = TextEditingController();
  final _passwordCtl = TextEditingController();
  final _confirmCtl = TextEditingController();
  ConnectInvitePreview? _preview;
  ConnectAccountTerms? _terms;
  _Step _step = _Step.invite;
  bool _loading = true;
  bool _invalid = false;
  bool _busy = false;
  bool _agree = false;
  bool _phoneTaken = false;
  String? _error;
  String? _notice;

  String get _code => widget.inviteCode ?? '';
  ConnectAccountService _service() => ConnectAccountService(auth: context.read<AuthProvider>());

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
          final known = context.read<AuthProvider>().customerWallet.map((s) => s.displayName).where((n) => n.trim().isNotEmpty).firstOrNull;
          final name = (p.inviteeName ?? '').trim().isNotEmpty ? p.inviteeName! : (known ?? '');
          if (name.isNotEmpty) _nameCtl.text = name;
        }
        final phone = (p.phone ?? '').trim();
        if (_phoneCtl.text.isEmpty && phone.isNotEmpty) _phoneCtl.text = connectPhoneLabel(phone);
      });
    } catch (_) {
      // Mã sai / hết hạn / đã dùng: một thông báo chung (chống dò).
      if (mounted) setState(() { _loading = false; _invalid = true; });
    }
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
    });
    if (step == _Step.verify) _loadTerms();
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
        ConnectAuthError.deviceBound => 'connect.invite.device_bound',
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

  void _register() {
    final needName = (_preview?.inviteeName ?? '').trim().isEmpty;
    final problem = connectPasswordFormProblem(
      phone: _phoneCtl.text,
      password: _passwordCtl.text,
      confirm: _confirmCtl.text,
      terms: _agree,
      name: _nameCtl.text,
      needName: needName,
    );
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
    final service = _service();
    _run(() async {
      try {
        final session = await service.register(
          tenantCode: widget.tenantCode,
          invitationCode: _code,
          displayName: _nameCtl.text.trim().isEmpty ? (_preview?.inviteeName ?? '') : _nameCtl.text.trim(),
          phone: _phoneCtl.text,
          password: _passwordCtl.text,
          acceptTermsVersion: terms.version,
        );
        if (mounted) await _entered(session, offerBiometric: true);
      } on ConnectAccountException catch (e) {
        if (e.error == ConnectAccountError.phoneTaken) {
          if (mounted) setState(() => _phoneTaken = true);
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

  void _loginAndLink() {
    final problem = connectPasswordFormProblem(phone: _phoneCtl.text, password: _passwordCtl.text);
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    final service = _service();
    _run(() async {
      final session = await service.loginAndLink(phone: _phoneCtl.text, password: _passwordCtl.text, tenantCode: widget.tenantCode, invitationCode: _code);
      if (mounted) await _entered(session, offerBiometric: true);
    });
  }

  void _link() {
    final service = _service();
    _run(() async {
      final session = await service.link(tenantCode: widget.tenantCode, invitationCode: _code);
      if (mounted) await _entered(session);
    });
  }

  void _otherAccount() {
    final service = _service();
    _run(() async {
      await service.logoutAccount();
      if (mounted) setState(() => _step = _Step.verify);
    });
  }

  void _startGuest() {
    final name = _nameCtl.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'connect.account.auth.need_name'.tr());
      return;
    }
    final actions = ConnectWorkspaceActions(context.read<AuthProvider>());
    _run(() async {
      final session = await actions.startWithInvite(tenantCode: widget.tenantCode, inviteCode: widget.inviteCode, displayName: name);
      if (mounted) await _entered(session);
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
        title: 'SVN Connect',
        center: true,
        child: Padding(padding: EdgeInsets.only(top: 80), child: Center(child: CircularProgressIndicator(color: ConnectCustomerTheme.primary))),
      );
    }
    if (_invalid || preview == null) return _invalidView();
    return PopScope(
      canPop: _step == _Step.invite,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _go(_step == _Step.verify ? _Step.invite : _Step.verify);
      },
      child: switch (_step) {
        _Step.invite => _inviteView(preview),
        _Step.verify => _verifyView(preview),
        _Step.login => _loginView(preview),
        _Step.guest => _guestView(preview),
      },
    );
  }

  Widget _invalidView() => ConnectAccountScaffold(
    title: 'SVN Connect',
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
      ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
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
      title: 'SVN Connect',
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
          FilledButton(key: const Key('inviteContinue'), style: ConnectCustomerTheme.primaryButton(), onPressed: () => _go(_Step.verify), child: Text('connect.common.continue'.tr())),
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

  Widget _verifyView(ConnectInvitePreview p) {
    final account = context.watch<AuthProvider>().customerAccount;
    if (account != null && !account.locked) {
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
            const ConnectAccountTicks(),
          ],
        ),
      );
    }
    final needName = (p.inviteeName ?? '').trim().isEmpty;
    return ConnectAccountScaffold(
      title: _welcome(p),
      onBack: () => _go(_Step.invite),
      child: AutofillGroup(
        child: Column(
          key: const Key('inviteVerify'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('connect.account.auth.verify_intro'.tr()),
            const SizedBox(height: 8),
            if (needName) ...[connectNameField(_nameCtl, key: const Key('regName')), const SizedBox(height: 10)],
            connectPhoneField(_phoneCtl, key: const Key('regPhone'), onChanged: (_) {
              if (_phoneTaken) setState(() => _phoneTaken = false);
            }),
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
            ConnectTermsCheck(value: _agree, onChanged: (v) => setState(() => _agree = v), terms: _terms),
            _errorText(),
            if (_phoneTaken)
              Container(
                key: const Key('regPhoneTaken'),
                margin: const EdgeInsets.only(top: 8),
                padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
                decoration: BoxDecoration(
                  color: ConnectCustomerTheme.warningBg,
                  border: Border.all(color: ConnectCustomerTheme.warningBorder),
                  borderRadius: BorderRadius.circular(ConnectCustomerTheme.radius),
                ),
                child: Row(
                  children: [
                    Expanded(child: Text('connect.account.auth.phone_taken'.tr(), style: const TextStyle(color: ConnectCustomerTheme.warningText, fontSize: 14))),
                    TextButton(
                      key: const Key('regPhoneTakenLogin'),
                      style: ConnectCustomerTheme.linkButton(),
                      onPressed: () {
                        _passwordCtl.clear();
                        _go(_Step.login);
                      },
                      child: Text('connect.account.auth.login_to_link'.tr()),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 12),
            FilledButton(key: const Key('regSubmit'), style: ConnectCustomerTheme.primaryButton(), onPressed: _busy ? null : _register, child: _busyChild('connect.account.auth.register_submit'.tr())),
            TextButton(key: const Key('regToLogin'), style: ConnectCustomerTheme.linkButton(), onPressed: () => _go(_Step.login), child: Text('connect.account.auth.have_account'.tr())),
            const ConnectAccountTicks(),
            const SizedBox(height: 16),
            TextButton(key: const Key('inviteGuestLink'), style: ConnectCustomerTheme.linkButton(), onPressed: () => _go(_Step.guest), child: Text('connect.account.auth.guest_link'.tr())),
          ],
        ),
      ),
    );
  }

  Widget _loginView(ConnectInvitePreview p) => ConnectAccountScaffold(
    title: _welcome(p),
    onBack: () => _go(_Step.verify),
    child: AutofillGroup(
      child: Column(
        key: const Key('inviteLogin'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text.rich(TextSpan(children: connectBoldArgs('connect.account.auth.login_intro'.tr(), {'tenant': p.tenant.name}))),
          const SizedBox(height: 8),
          connectPhoneField(_phoneCtl, key: const Key('linkPhone')),
          const SizedBox(height: 10),
          ConnectPasswordField(key: const Key('linkPassword'), controller: _passwordCtl, hint: 'connect.account.auth.password'.tr(), textInputAction: TextInputAction.done, onSubmitted: (_) => _loginAndLink()),
          _errorText(),
          const SizedBox(height: 12),
          FilledButton(key: const Key('linkSubmit'), style: ConnectCustomerTheme.primaryButton(), onPressed: _busy ? null : _loginAndLink, child: _busyChild('connect.account.auth.login'.tr())),
          const SizedBox(height: 8),
          Text('connect.login.forgot_password'.tr(), style: ConnectCustomerTheme.mutedStyle),
        ],
      ),
    ),
  );

  Widget _guestView(ConnectInvitePreview p) => ConnectAccountScaffold(
    title: _welcome(p),
    onBack: () => _go(_Step.verify),
    child: Column(
      key: const Key('inviteGuest'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('connect.account.auth.guest_intro'.tr()),
        const SizedBox(height: 8),
        connectNameField(_nameCtl, key: const Key('inviteNameField'), onSubmitted: (_) => _startGuest(), onChanged: (_) => setState(() => _error = null)),
        _errorText(),
        const SizedBox(height: 12),
        if (p.captchaRequired)
          OutlinedButton.icon(
            key: const Key('inviteOpenBrowser'),
            style: ConnectCustomerTheme.outlineButton(),
            icon: const Icon(LucideIcons.externalLink, size: 18),
            label: Text('connect.invite.open_browser'.tr()),
            onPressed: () => launchUrl(Uri.parse(ConnectLink(tenantCode: widget.tenantCode, inviteCode: widget.inviteCode).toWebLink()), mode: LaunchMode.externalApplication),
          )
        else
          FilledButton(
            key: const Key('inviteStart'),
            style: ConnectCustomerTheme.primaryButton(),
            onPressed: _busy || _nameCtl.text.trim().isEmpty ? null : _startGuest,
            child: _busyChild('connect.account.auth.guest_start'.tr()),
          ),
        const SizedBox(height: 10),
        Text('connect.invite.next_time'.tr(), textAlign: TextAlign.center, style: ConnectCustomerTheme.mutedStyle),
      ],
    ),
  );
}
