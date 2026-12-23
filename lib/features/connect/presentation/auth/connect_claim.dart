import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../data/connect_account_service.dart';
import '../../domain/connect_account.dart';
import '../../domain/connect_models.dart';
import '../connect_customer_theme.dart';
import 'connect_biometric_offer.dart';

/// Lời nhắc ở đầu danh sách tin nhắn (thay lời nhắc "đặt mật khẩu" cũ, như `ClaimPrompt` của web): khách vào bằng link, doanh nghiệp đó chưa
/// gắn tài khoản (`GET me` → `hasAccount: false`) → "Tạo tài khoản để lần sau đăng nhập bằng số điện thoại". "Để sau" nhớ theo doanh nghiệp + tài khoản.
class ConnectClaimBanner extends StatefulWidget {
  const ConnectClaimBanner({super.key, this.service});

  final ConnectAccountService? service;

  /// Tắt trong test các luồng khác (bật lại ở test riêng).
  static bool enabled = true;

  static String laterKey(CustomerSession s) => 'connect_claim_later:${s.tenantCode}:${s.accountId}';

  @override
  State<ConnectClaimBanner> createState() => _ConnectClaimBannerState();
}

class _ConnectClaimBannerState extends State<ConnectClaimBanner> {
  CustomerSession? _target;
  String _checkedKey = '';
  bool _show = false;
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

  /// Thẻ vào nhanh (không phải thẻ tài khoản) cần nhắc: ưu tiên doanh nghiệp đang mở.
  CustomerSession? _candidate(AuthProvider auth) {
    final guests = auth.customerWallet.where((s) => !s.viaAccount).toList();
    if (guests.isEmpty) return null;
    final active = auth.customerSession;
    return guests.firstWhere((s) => s.tenantCode == active?.tenantCode, orElse: () => guests.first);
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
    try {
      if ((await SharedPreferences.getInstance()).getBool(ConnectClaimBanner.laterKey(s)) == true) {
        if (mounted) setState(() => _show = false);
        return;
      }
    } catch (_) {}
    final has = await (widget.service ?? ConnectAccountService(auth: auth)).companyHasAccount(s);
    if (!mounted || _checkedKey != key) return;
    setState(() {
      _target = s;
      _show = has == false;
    });
  }

  Future<void> _later() async {
    final s = _target;
    setState(() => _show = false);
    if (s == null) return;
    try {
      await (await SharedPreferences.getInstance()).setBool(ConnectClaimBanner.laterKey(s), true);
    } catch (_) {}
  }

  Future<void> _open() async {
    final s = _target;
    if (s == null) return;
    final done = await showConnectClaimSheet(context, s, service: widget.service);
    if (done == true && mounted) {
      setState(() => _show = false);
      await ConnectBiometricOffer.maybeShow(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_show) return const SizedBox.shrink();
    return Container(
      key: const Key('claimBanner'),
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      padding: const EdgeInsets.fromLTRB(12, 10, 8, 6),
      decoration: BoxDecoration(
        color: ConnectCustomerTheme.cardBg,
        border: Border.all(color: ConnectCustomerTheme.cardBorder),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('connect.account.claim.prompt'.tr(), style: const TextStyle(color: ConnectCustomerTheme.text, fontSize: 14.5, fontWeight: FontWeight.w600, height: 1.35)),
          Wrap(
            alignment: WrapAlignment.end,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              TextButton(
                key: const Key('claimLater'),
                style: TextButton.styleFrom(minimumSize: const Size(48, 44), foregroundColor: ConnectCustomerTheme.muted),
                onPressed: _later,
                child: Text('connect.account.claim.later'.tr()),
              ),
              const SizedBox(width: 4),
              FilledButton(
                key: const Key('claimOpen'),
                style: FilledButton.styleFrom(
                  backgroundColor: ConnectCustomerTheme.primary,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(48, 40),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(ConnectCustomerTheme.radius)),
                ),
                onPressed: _open,
                child: Text('connect.account.claim.create'.tr()),
              ),
            ],
          ),
        ],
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
      if (mounted) navigator.pop(true);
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
                  ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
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
