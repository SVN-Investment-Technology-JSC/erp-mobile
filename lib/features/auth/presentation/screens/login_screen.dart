import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/features/connect/presentation/auth/connect_signup_screen.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../app_root.dart';
import '../../../../core/app_update/app_update_service.dart';
import '../../../../core/config/app_environment.dart';
import '../../../../core/i18n/app_i18n.dart';
import '../../../chat/presentation/providers/chat_provider.dart';
import '../../../connect/data/connect_account_service.dart';
import '../../../connect/domain/connect_account.dart';
import '../../../connect/presentation/auth/connect_biometric_offer.dart';
import '../../../connect/presentation/auth/connect_pending_link.dart';
import '../../../connect/presentation/auth/customer_entry_screen.dart';
import '../../../connect/presentation/connect_customer_theme.dart';
import '../../../connect/presentation/shell/customer_shell.dart';
import '../../../home/presentation/screens/home_screen.dart';
import '../../data/login_theme.dart';
import '../../data/services/login_theme_service.dart';
import '../../data/services/password_recovery_api.dart';
import '../providers/auth_provider.dart';
import '../widgets/login_theme_widgets.dart';
import 'forgot_password_screen.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';
import '../../../connect/presentation/auth/connect_recovery_email.dart' show openConnectForgotPassword;

/// Màn đăng nhập DUY NHẤT của app, giao diện giống trang `/login` của web và theo cùng cấu hình giao diện đăng nhập của nền tảng
/// (Super admin chỉnh ở `/platform/login-theme`). Một ô "Email hoặc số điện thoại": email -> nhân viên như cũ; số điện thoại -> khách
/// (ERP Connect) đăng nhập TÀI KHOẢN khách dùng chung (`account/login`, một tài khoản cho mọi doanh nghiệp) rồi vào vỏ khách. Khách lần đầu
/// (chưa có tài khoản) vào bằng QR / link / mã mời.
class LoginScreen extends StatefulWidget {
  final String initialPortal; // retained for backwards compatibility

  const LoginScreen({super.key, this.initialPortal = 'tenant'});

  /// Kênh khách bật (mặc định bật ở mọi bản; chỉ tắt bằng cờ build `CONNECT_ENABLED=false`).
  static bool get customerLoginEnabled => AppEnvironment.connectEnabled || AppEnvironment.connectStaffEnabled;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> with ConnectPendingLinkOpener<LoginScreen> {
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final FocusNode _passwordFocus = FocusNode();
  final _formKey = GlobalKey<FormState>();
  bool _obscurePassword = true;
  bool _rememberMe = true;
  /// Ghi chú "Quên mật khẩu?" của khách (số điện thoại). Nhân viên mở thẳng màn quên mật khẩu.
  bool _showForgot = false;
  bool _wasPhone = false;
  // Lối khách (số điện thoại): trạng thái riêng, hiện ở cùng ô lỗi với đăng nhập nhân viên.
  bool _customerBusy = false;
  String? _customerError;
  bool _customerForgot = false;

  LoginThemeService get _themeService => LoginThemeService.instance;

  bool get _customerChannel => LoginScreen.customerLoginEnabled;

  @override
  bool get opensConnectLinks => _customerChannel;

  bool get _identifierIsPhone => _customerChannel && looksLikeCustomerPhone(_emailController.text);

  @override
  void initState() {
    super.initState();
    _themeService.load();
    _loadSavedCredentials();
    // "Quên mật khẩu?" khác nhau cho nhân viên / khách: đổi theo ô tên đăng nhập.
    _emailController.addListener(_onIdentifier);
  }

  void _onIdentifier() {
    final phone = _identifierIsPhone;
    if (phone == _wasPhone || !mounted) return;
    setState(() {
      _wasPhone = phone;
      if (!phone) _showForgot = false;
    });
  }

  /// Khách (số điện thoại): quên mật khẩu bằng Số điện thoại + Email đã xác nhận (máy chủ cũ: lời nhắc xin link vào lại ngay trong màn đó);
  /// xong thì điền sẵn số. Nhân viên: màn quên mật khẩu (mã gửi tới email cá nhân đã xác nhận); xong thì điền sẵn email vừa dùng.
  Future<void> _openForgot() async {
    if (_identifierIsPhone) {
      final phone = await openConnectForgotPassword(context, phone: _emailController.text.trim());
      if (!mounted) return;
      setState(() {
        _showForgot = false;
        if (phone != null && phone.isNotEmpty) {
          _emailController.text = phone;
          _passwordController.clear();
        }
      });
      return;
    }
    final typed = _emailController.text.trim();
    context.read<AuthProvider>().clearError();
    final email = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => ForgotPasswordScreen(initialEmail: typed.contains('@') ? typed : '')),
    );
    if (!mounted) return;
    setState(() {
      if (email != null && email.isNotEmpty) {
        _emailController.text = email;
        _passwordController.clear();
      }
    });
  }

  /// Máy chủ cũ chưa có quên mật khẩu (404 ở lần thử trước): ẩn lối của nhân viên, khách vẫn có ghi chú.
  bool get _forgotVisible => _identifierIsPhone || !PasswordRecoveryApi.forgotUnsupported;

  Future<void> _loadSavedCredentials() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final rememberMe = prefs.getBool('saved_remember_me') ?? true;
      final savedEmail = prefs.getString('saved_login_email') ?? '';
      // Mật khẩu không bao giờ được lưu trên máy; dọn bản cũ nếu còn sót.
      await prefs.remove('saved_login_password');
      await prefs.remove('saved_login_portal');

      if (mounted) {
        setState(() {
          _rememberMe = rememberMe;
          if (_rememberMe) {
            if (savedEmail.isNotEmpty) {
              _emailController.text = savedEmail;
            }
          }
        });
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _emailController.removeListener(_onIdentifier);
    _emailController.dispose();
    _passwordController.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  Future<void> _rememberIdentifier(String identifier) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('saved_remember_me', _rememberMe);
      if (_rememberMe) {
        await prefs.setString('saved_login_email', identifier);
      } else {
        await prefs.remove('saved_login_email');
      }
    } catch (_) {}
  }

  Future<void> _handleLogin() async {
    final authProvider = context.read<AuthProvider>();
    if (authProvider.isLoading || _customerBusy) return;
    if (_formKey.currentState!.validate()) {
      final identifier = _emailController.text.trim();
      if (_customerChannel && looksLikeCustomerPhone(identifier)) {
        await _handleCustomerLogin(identifier);
        return;
      }
      if (_customerError != null || _customerForgot) setState(() { _customerError = null; _customerForgot = false; });
      final success = await authProvider.login(email: identifier, password: _passwordController.text);
      if (success) {
        await _rememberIdentifier(identifier);

        if (mounted) {
          try {
            final chat = context.read<ChatProvider>();
            chat.loadPeople();
            chat.loadConversations(silent: true);
            chat.loadPresence(silent: true);
          } catch (_) {}

          Navigator.pushAndRemoveUntil(context, MaterialPageRoute(builder: (context) => const HomeScreen()), (route) => false);
        }
      }
    }
  }

  /// Khách: số + mật khẩu -> phiên tài khoản + thẻ mọi doanh nghiệp của tài khoản vào ví -> vỏ khách (gợi ý bật Face ID / vân tay ở vỏ khách).
  Future<void> _handleCustomerLogin(String phone) async {
    final auth = context.read<AuthProvider>();
    final navigator = Navigator.of(context);
    if (auth.errorMessage != null) auth.clearError();
    setState(() {
      _customerBusy = true;
      _customerError = null;
      _customerForgot = false;
    });
    try {
      // Vỏ khách dựng ngay khi phiên tài khoản vào ví (màn này là gốc): hẹn gợi ý sinh trắc học cho lần dựng đó.
      ConnectBiometricOffer.offerOnNextShell();
      await ConnectAccountService(auth: auth).login(phone: phone, password: _passwordController.text);
      await _rememberIdentifier(phone);
      // Màn này là gốc của app thì gốc tự chuyển sang vỏ khách ở khung hình kế tiếp; không thì đưa về đúng gốc.
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
      if (CustomerShell.mounted > 0) {
        navigator.popUntil((r) => r.isFirst);
      } else {
        navigator.pushAndRemoveUntil(appRootRoute(), (r) => false);
      }
    } on ConnectAccountException catch (e) {
      ConnectBiometricOffer.cancelPending();
      if (!mounted) return;
      setState(() {
        _customerBusy = false;
        _customerError = connectAccountErrorText(e);
        _customerForgot = e.error == ConnectAccountError.invalidCredentials;
      });
    } catch (_) {
      ConnectBiometricOffer.cancelPending();
      if (!mounted) return;
      setState(() {
        _customerBusy = false;
        _customerError = 'connect.login.error.unavailable'.tr();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = context.watch<AuthProvider>();
    return ListenableBuilder(
      // Giao diện đăng nhập mới từ máy chủ, hoặc đổi ngôn ngữ: vẽ lại.
      listenable: Listenable.merge([_themeService, AppI18n.instance]),
      builder: (context, _) {
        final t = _themeService.data;
        return LoginPageScaffold(
          theme: t,
          topBar: Align(
            alignment: Alignment.centerRight,
            child: LoginLanguageToggle(theme: t),
          ),
          card: LoginCard(theme: t, child: _buildForm(t, authProvider)),
          bottom: _buildVersion(t),
        );
      },
    );
  }

  Widget _buildVersion(LoginThemeData t) {
    // Phiên bản thật (PackageInfo), không ghi cứng.
    return ListenableBuilder(
      listenable: AppUpdateService.instance.controller,
      builder: (context, _) {
        final current = AppUpdateService.instance.controller.current;
        return Text(
          current == null ? '© 2026 SVN Technology' : '© 2026 SVN Technology · ${current.label}',
          key: const Key('login.app_version'),
          textAlign: TextAlign.center,
          style: TextStyle(color: t.muted, fontSize: 12),
        );
      },
    );
  }

  Widget _buildForm(LoginThemeData t, AuthProvider authProvider) {
    final d = kLoginThemeDefaultTexts;
    return Form(
      key: _formKey,
      child: AutofillGroup(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LoginCardHeader(
              theme: t,
              eyebrow: loginThemeText(t.texts.eyebrow, d.eyebrow, 'login.theme.eyebrow'),
            ),
            const SizedBox(height: 24),
            LoginInput(
              key: const Key('login.email'),
              theme: t,
              controller: _emailController,
              label: (_customerChannel ? 'login.form.identifier' : 'login.form.email').tr(),
              hint: (_customerChannel ? 'login.form.identifier_hint' : 'login.form.email_hint').tr(),
              slot: MobileIconSlots.authFieldIdentifier,
              icon: LucideIcons.user,
              // Bàn phím email gõ được cả chữ số (số điện thoại của khách).
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.username, AutofillHints.email],
              autocorrect: false,
              onSubmitted: (_) => _passwordFocus.requestFocus(),
              validator: (val) {
                final v = val.trim();
                if (v.isEmpty) {
                  return (_customerChannel ? 'login.error.identifier_required' : 'login.error.email_required').tr();
                }
                if (v.contains('@')) return null;
                if (_customerChannel) {
                  return looksLikeCustomerPhone(v) ? null : 'login.error.identifier_invalid'.tr();
                }
                return 'login.error.email_invalid'.tr();
              },
            ),
            const SizedBox(height: 16),
            LoginInput(
              key: const Key('login.password'),
              theme: t,
              controller: _passwordController,
              focusNode: _passwordFocus,
              label: 'login.form.password'.tr(),
              hint: 'login.form.password_hint'.tr(),
              slot: MobileIconSlots.authFieldPassword,
              icon: LucideIcons.lock,
              obscureText: _obscurePassword,
              keyboardType: TextInputType.visiblePassword,
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.password],
              autocorrect: false,
              validator: (val) {
                if (val.isEmpty) {
                  return 'login.error.password_required'.tr();
                }
                return null;
              },
              onSubmitted: (_) {
                if (!authProvider.isLoading && !_customerBusy) _handleLogin();
              },
              trailing: IconButton(
                key: const Key('login.toggle_password'),
                tooltip: (_obscurePassword ? 'login.form.show_password' : 'login.form.hide_password').tr(),
                icon: Icon(
                  _obscurePassword ? LucideIcons.eye : LucideIcons.eyeOff,
                  color: t.muted,
                  size: 20,
                ),
                onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 16,
              children: [
                _buildRememberMe(t),
                if (_forgotVisible)
                  LoginLink(
                    key: const Key('login.forgot'),
                    theme: t,
                    label: 'login.form.forgot'.tr(),
                    onTap: _openForgot,
                  ),
              ],
            ),
            if (_showForgot && _identifierIsPhone) ...[
              const SizedBox(height: 4),
              LoginNote(key: const Key('login.forgot_note'), theme: t, text: 'connect.login.forgot_password'.tr()),
            ],
            if ((_customerError ?? authProvider.errorMessage) != null) ...[
              const SizedBox(height: 16),
              LoginErrorBox(theme: t, message: (_customerError ?? authProvider.errorMessage)!),
            ],
            if (_customerForgot) ...[
              const SizedBox(height: 8),
              LoginNote(key: const Key('login.customer_forgot'), theme: t, text: 'connect.login.forgot_password'.tr()),
            ],
            const SizedBox(height: 16),
            LoginSubmitButton(
              key: const Key('login.submit'),
              theme: t,
              label: 'login.form.submit'.tr(),
              busyLabel: 'login.form.verifying'.tr(),
              busy: authProvider.isLoading || _customerBusy,
              onPressed: _handleLogin,
            ),
            // Dòng cuối mặc định ("Liên hệ quản trị viên…") đã bỏ; chỉ hiện khi Super admin đặt chữ riêng.
            if (t.texts.footer.trim().isNotEmpty && t.texts.footer != d.footer) LoginCardFooter(theme: t, text: t.texts.footer),
            // Khách LẦN ĐẦU (chưa có mật khẩu): nhận lời mời bằng QR / link (hoặc QR từ máy khác). Không phải ô đăng nhập thứ hai:
            // khách đã đặt mật khẩu đăng nhập ngay ở ô trên bằng số điện thoại.
            if (_customerChannel) ...[
              const SizedBox(height: 8),
              Center(
                child: TextButton(
                  key: const Key('loginCustomerLink'),
                  style: TextButton.styleFrom(minimumSize: const Size(48, 48), foregroundColor: t.label),
                  onPressed: () =>
                      Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => const CustomerEntryScreen())),
                  child: Text(
                    'connect.entry.first_time'.tr(),
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
              // Tự đăng ký tài khoản ERP Connect bằng số điện thoại (không cần lời mời): vào thẳng Chat.
              Center(
                child: TextButton.icon(
                  key: const Key('loginSignup'),
                  style: TextButton.styleFrom(minimumSize: const Size(48, 48), foregroundColor: t.label),
                  onPressed: () => Navigator.of(context).push<void>(
                    MaterialPageRoute(builder: (_) => ConnectSignupScreen(initialPhone: _identifierIsPhone ? _emailController.text.trim() : null)),
                  ),
                  icon: BrandSlotIcon.lucide(MobileIconSlots.connectPortalSignupEntry, LucideIcons.userPlus, size: 18),
                  label: const Text('Chưa có tài khoản? Đăng ký', textAlign: TextAlign.center, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildRememberMe(LoginThemeData t) {
    return InkWell(
      key: const Key('login.remember'),
      onTap: () => setState(() => _rememberMe = !_rememberMe),
      borderRadius: BorderRadius.circular(8),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: 20,
              width: 20,
              child: Checkbox(
                value: _rememberMe,
                onChanged: (val) => setState(() => _rememberMe = val ?? false),
                activeColor: t.accentTo,
                checkColor: t.onAccent,
                side: BorderSide(color: t.fieldBorder, width: 1.5),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                visualDensity: VisualDensity.compact,
              ),
            ),
            const SizedBox(width: 10),
            Flexible(
              child: Text('login.form.remember_me'.tr(), style: TextStyle(color: t.text, fontSize: 15)),
            ),
          ],
        ),
      ),
    );
  }
}
