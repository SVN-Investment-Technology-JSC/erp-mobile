import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../data/api/connect_password_api.dart';
import '../../domain/connect_models.dart';
import '../../domain/connect_password.dart';
import '../../domain/connect_phone.dart';
import '../connect_style.dart';
import 'customer_password_login.dart';

/// "Mật khẩu đăng nhập" của KHÁCH cho MỘT doanh nghiệp: đặt lần đầu (số điền sẵn), đổi mật khẩu (cần mật khẩu cũ), hoặc đặt mật khẩu
/// mới sau khi vào lại bằng link (phiên mới: không cần mật khẩu cũ). Lưu xong trả `true`.
class CustomerPasswordScreen extends StatefulWidget {
  const CustomerPasswordScreen({super.key, required this.session, this.initialStatus, this.api});

  final CustomerSession session;
  final ConnectPasswordStatus? initialStatus;
  final ConnectPasswordApi? api;

  @override
  State<CustomerPasswordScreen> createState() => _CustomerPasswordScreenState();
}

class _CustomerPasswordScreenState extends State<CustomerPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _phoneCtl = TextEditingController();
  final _currentCtl = TextEditingController();
  final _newCtl = TextEditingController();
  final _confirmCtl = TextEditingController();
  ConnectPasswordStatus? _status;
  bool _loadFailed = false;
  bool _busy = false;
  bool _obscure = true;
  String? _error;

  ConnectPasswordApi get _api => widget.api ?? ConnectPasswordApis.current;

  @override
  void initState() {
    super.initState();
    final s = widget.initialStatus;
    if (s != null) {
      _apply(s);
    } else {
      _load();
    }
  }

  @override
  void dispose() {
    _phoneCtl.dispose();
    _currentCtl.dispose();
    _newCtl.dispose();
    _confirmCtl.dispose();
    super.dispose();
  }

  void _apply(ConnectPasswordStatus s) {
    _status = s;
    _loadFailed = false;
    if (_phoneCtl.text.isEmpty && s.prefillPhone.isNotEmpty) _phoneCtl.text = connectPhoneLabel(s.prefillPhone);
  }

  Future<void> _load() async {
    setState(() => _loadFailed = false);
    try {
      final s = await _api.status(widget.session);
      if (mounted) setState(() => _apply(s));
    } catch (_) {
      if (mounted) setState(() => _loadFailed = true);
    }
  }

  Future<void> _save() async {
    final st = _status;
    if (st == null || _busy) return;
    setState(() => _error = null);
    if (!(_formKey.currentState?.validate() ?? false)) return;
    FocusScope.of(context).unfocus();
    final phone = connectPhoneE164(_phoneCtl.text)!;
    final messenger = ScaffoldMessenger.maybeOf(context);
    final navigator = Navigator.of(context);
    setState(() => _busy = true);
    try {
      await _api.setPassword(
        widget.session,
        // Chỉ gửi số khi chưa có số đăng nhập hoặc khách đổi số.
        phone: st.loginPhone == null || connectPhoneE164(st.loginPhone!) != phone ? phone : null,
        newPassword: _newCtl.text,
        currentPassword: st.needsCurrent ? _currentCtl.text : null,
      );
      if (!mounted) return;
      messenger?.showSnackBar(SnackBar(key: const Key('passwordSaved'), content: Text('connect.account.password.saved'.tr())));
      navigator.pop(true);
    } on ConnectPasswordException catch (e) {
      if (!mounted) return;
      // Máy chủ trả câu rõ ràng (400: thiếu/sai mật khẩu hiện tại, số không hợp lệ...; 409; 503): hiện đúng câu đó, không câu chung.
      final msg = (e.message ?? '').trim().isNotEmpty ? e.message!.trim() : connectPasswordErrorKey(e.error).tr();
      setState(() {
        _busy = false;
        _error = msg;
      });
    } catch (_) {
      if (mounted) setState(() { _busy = false; _error = 'connect.login.error.unavailable'.tr(); });
    }
  }

  String? _validatePhone(String? v) => connectPhoneE164(v ?? '') == null ? 'connect.account.password.error_phone'.tr() : null;

  String? _validateNew(String? v) {
    final s = v ?? '';
    if (s.length < kConnectPasswordMinLength) return 'connect.account.password.error_short'.tr();
    if (s.length > kConnectPasswordMaxLength) return 'connect.account.password.error_long'.tr();
    return null;
  }

  String? _validateConfirm(String? v) => (v ?? '') != _newCtl.text ? 'connect.account.password.error_confirm'.tr() : null;

  String? _validateCurrent(String? v) => (v ?? '').isEmpty ? 'connect.account.password.error_current_required'.tr() : null;

  Widget _eye() => IconButton(
    key: const Key('passwordToggle'),
    tooltip: (_obscure ? 'login.form.show_password' : 'login.form.hide_password').tr(),
    constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
    icon: Icon(_obscure ? LucideIcons.eye : LucideIcons.eyeOff, color: ConnectPalette.of(context).muted, size: 20),
    onPressed: () => setState(() => _obscure = !_obscure),
  );

  @override
  Widget build(BuildContext context) {
    final p = ConnectPalette.of(context);
    final st = _status;
    Widget body;
    if (st == null) {
      body = _loadFailed
          ? Column(
              key: const Key('passwordLoadFailed'),
              children: [
                const SizedBox(height: 48),
                Icon(LucideIcons.wifiOff, size: 48, color: p.muted),
                const SizedBox(height: 12),
                Text('connect.chat.load_failed'.tr(), textAlign: TextAlign.center, style: TextStyle(color: p.muted, fontSize: 15)),
                const SizedBox(height: 12),
                OutlinedButton(style: p.secondary(), onPressed: _load, child: Text('connect.common.retry'.tr())),
              ],
            )
          : Padding(padding: const EdgeInsets.only(top: 80), child: Center(child: CircularProgressIndicator(color: p.brand)));
    } else {
      final field = TextStyle(color: p.ink, fontSize: 16);
      body = Form(
        key: _formKey,
        child: AutofillGroup(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'connect.account.password.intro'.tr(args: {'tenant': widget.session.tenantName}),
                style: TextStyle(fontSize: 14.5, color: p.muted, height: 1.4),
              ),
              if (st.hasPassword && st.canResetWithoutCurrent) ...[
                const SizedBox(height: 10),
                Container(
                  key: const Key('passwordResetHint'),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: p.brandSoft, borderRadius: BorderRadius.circular(12)),
                  child: Text('connect.account.password.reset_hint'.tr(), style: TextStyle(fontSize: 14, color: p.ink, height: 1.35)),
                ),
              ],
              const SizedBox(height: 18),
              TextFormField(
                key: const Key('passwordPhone'),
                controller: _phoneCtl,
                keyboardType: TextInputType.phone,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.telephoneNumber],
                style: field,
                decoration: p.input('connect.account.password.phone'.tr(), prefix: Icon(LucideIcons.phone, color: p.muted)),
                validator: _validatePhone,
              ),
              if (st.needsCurrent) ...[
                const SizedBox(height: 12),
                TextFormField(
                  key: const Key('passwordCurrent'),
                  controller: _currentCtl,
                  obscureText: _obscure,
                  textInputAction: TextInputAction.next,
                  autofillHints: const [AutofillHints.password],
                  autocorrect: false,
                  enableSuggestions: false,
                  style: field,
                  decoration: p.input('connect.account.password.current'.tr(), prefix: Icon(LucideIcons.lock, color: p.muted), suffix: _eye()),
                  validator: _validateCurrent,
                ),
              ],
              const SizedBox(height: 12),
              TextFormField(
                key: const Key('passwordNew'),
                controller: _newCtl,
                obscureText: _obscure,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.newPassword],
                autocorrect: false,
                enableSuggestions: false,
                maxLength: kConnectPasswordMaxLength,
                buildCounter: (_, {required currentLength, required isFocused, maxLength}) => null,
                style: field,
                decoration: p.input(
                  'connect.account.password.new'.tr(),
                  hint: 'connect.account.password.rule'.tr(),
                  prefix: Icon(LucideIcons.keyRound, color: p.muted),
                  suffix: st.needsCurrent ? null : _eye(),
                ),
                validator: _validateNew,
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const Key('passwordConfirm'),
                controller: _confirmCtl,
                obscureText: _obscure,
                textInputAction: TextInputAction.done,
                autofillHints: const [AutofillHints.newPassword],
                autocorrect: false,
                enableSuggestions: false,
                style: field,
                decoration: p.input('connect.account.password.confirm'.tr(), prefix: Icon(LucideIcons.keyRound, color: p.muted)),
                validator: _validateConfirm,
                onFieldSubmitted: (_) => _save(),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, key: const Key('passwordError'), style: TextStyle(color: p.danger, fontSize: 14)),
              ],
              const SizedBox(height: 18),
              FilledButton(
                key: const Key('passwordSave'),
                style: p.primary(height: 52),
                onPressed: _busy ? null : _save,
                child: _busy
                    ? SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: p.onBrand))
                    : Text('connect.account.password.save'.tr()),
              ),
            ],
          ),
        ),
      );
    }
    return Scaffold(
      backgroundColor: p.bg,
      appBar: AppBar(
        backgroundColor: p.bg,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          tooltip: MaterialLocalizations.of(context).backButtonTooltip,
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          icon: Icon(LucideIcons.chevronLeft, size: 18, color: p.ink),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Text('connect.account.password.title'.tr(), style: TextStyle(color: p.ink, fontSize: 17, fontWeight: FontWeight.w800)),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          child: ConnectMaxWidth(child: body),
        ),
      ),
    );
  }
}

/// Mở "Mật khẩu đăng nhập" từ tab Tôi: mật khẩu là của từng doanh nghiệp, ví nhiều doanh nghiệp thì hỏi chọn trước.
Future<void> openCustomerPasswordSettings(BuildContext context, AuthProvider auth) async {
  final wallet = auth.customerWallet;
  if (wallet.isEmpty) return;
  var session = auth.customerSession ?? wallet.first;
  if (wallet.length > 1) {
    final picked = await showConnectTenantChooser(context, [for (final s in wallet) ConnectTenantChoice(tenantCode: s.tenantCode, tenantName: s.tenantName)]);
    if (picked == null || !context.mounted) return;
    session = wallet.firstWhere((s) => s.tenantCode == picked.tenantCode, orElse: () => session);
  }
  await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => CustomerPasswordScreen(session: session)));
}

/// Gợi ý MỘT lần sau khi vào bằng link/QR/ghép máy: tài khoản chưa có mật khẩu thì mời đặt ("Để sau" nhớ theo doanh nghiệp + tài khoản);
/// đã có mật khẩu mà phiên vừa vào bằng link (vd. "link vào lại" khi quên mật khẩu) thì mời đặt mật khẩu mới.
class ConnectPasswordPrompt {
  ConnectPasswordPrompt._();

  /// Tắt trong test các luồng khác (bật lại ở test riêng của gợi ý).
  static bool enabled = true;
  static Duration timeout = const Duration(seconds: 6);

  static String laterKey(CustomerSession s) => 'connect_password_prompt_later:${s.tenantCode}:${s.accountId}';

  static Future<bool> _later(CustomerSession s) async {
    try {
      return (await SharedPreferences.getInstance()).getBool(laterKey(s)) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> _rememberLater(CustomerSession s) async {
    try {
      await (await SharedPreferences.getInstance()).setBool(laterKey(s), true);
    } catch (_) {}
  }

  /// Hiện gợi ý cho thẻ đầu tiên (trong [sessions]) cần đặt mật khẩu. Lỗi mạng / máy chủ cũ: bỏ qua, không chặn khách vào chat.
  static Future<void> maybeShow(BuildContext context, List<CustomerSession> sessions, {ConnectPasswordApi? api}) async {
    if (!enabled) return;
    for (final s in sessions.take(3)) {
      ConnectPasswordStatus st;
      try {
        st = await (api ?? ConnectPasswordApis.current).status(s).timeout(timeout);
      } catch (_) {
        continue;
      }
      final reset = st.hasPassword && st.canResetWithoutCurrent;
      if (st.hasPassword && !reset) continue;
      if (!reset && await _later(s)) continue;
      if (!context.mounted) return;
      final now = await _sheet(context, reset: reset);
      if (!context.mounted) return;
      if (now == true) {
        await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => CustomerPasswordScreen(session: s, initialStatus: st, api: api)));
      } else if (now == false && !reset) {
        await _rememberLater(s);
      }
      return;
    }
  }

  static Future<bool?> _sheet(BuildContext context, {required bool reset}) {
    final p = ConnectPalette.of(context);
    return showModalBottomSheet<bool>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: p.card,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            key: const Key('passwordPrompt'),
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(color: p.brandSoft, borderRadius: BorderRadius.circular(14)),
                  child: Icon(LucideIcons.keyRound, color: p.brand, size: 26),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                (reset ? 'connect.account.password.reset_title' : 'connect.account.password.prompt_title').tr(),
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: p.ink, height: 1.3),
              ),
              const SizedBox(height: 8),
              Text(
                (reset ? 'connect.account.password.reset_body' : 'connect.account.password.prompt_body').tr(),
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14.5, color: p.muted, height: 1.4),
              ),
              const SizedBox(height: 18),
              FilledButton(
                key: const Key('passwordPromptNow'),
                style: p.primary(height: 50),
                onPressed: () => Navigator.pop(ctx, true),
                child: Text((reset ? 'connect.account.password.reset_now' : 'connect.account.password.prompt_now').tr()),
              ),
              const SizedBox(height: 8),
              TextButton(
                key: const Key('passwordPromptLater'),
                style: TextButton.styleFrom(minimumSize: const Size.fromHeight(48), foregroundColor: p.muted),
                onPressed: () => Navigator.pop(ctx, false),
                child: Text('connect.account.password.prompt_later'.tr()),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
