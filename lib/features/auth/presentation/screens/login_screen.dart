import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/app_update/app_update_service.dart';
import '../../../../core/config/app_environment.dart';
import '../../../../core/i18n/app_i18n.dart';
import '../../../chat/presentation/providers/chat_provider.dart';
import '../../../connect/presentation/auth/customer_entry_screen.dart';
import '../../../home/presentation/screens/home_screen.dart';
import '../../data/login_theme.dart';
import '../../data/services/login_theme_service.dart';
import '../providers/auth_provider.dart';
import '../widgets/login_theme_widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Màn đăng nhập nhân viên, giao diện giống trang `/login` của web và theo cùng cấu hình giao diện đăng nhập của nền tảng
/// (Super admin chỉnh ở `/platform/login-theme`).
class LoginScreen extends StatefulWidget {
  final String initialPortal; // retained for backwards compatibility

  const LoginScreen({super.key, this.initialPortal = 'tenant'});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final FocusNode _passwordFocus = FocusNode();
  final _formKey = GlobalKey<FormState>();
  bool _obscurePassword = true;
  bool _rememberMe = true;
  bool _showForgot = false;

  LoginThemeService get _themeService => LoginThemeService.instance;

  @override
  void initState() {
    super.initState();
    _themeService.load();
    _loadSavedCredentials();
  }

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
    _emailController.dispose();
    _passwordController.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  Future<void> _handleLogin() async {
    final authProvider = context.read<AuthProvider>();
    if (authProvider.isLoading) return;
    if (_formKey.currentState!.validate()) {
      final success = await authProvider.login(email: _emailController.text.trim(), password: _passwordController.text);
      if (success) {
        try {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setBool('saved_remember_me', _rememberMe);
          if (_rememberMe) {
            await prefs.setString('saved_login_email', _emailController.text.trim());
          } else {
            await prefs.remove('saved_login_email');
          }
        } catch (_) {}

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
              label: 'login.form.email'.tr(),
              hint: 'login.form.email_hint'.tr(),
              icon: LucideIcons.user,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.username, AutofillHints.email],
              autocorrect: false,
              onSubmitted: (_) => _passwordFocus.requestFocus(),
              validator: (val) {
                if (val.trim().isEmpty) {
                  return 'login.error.email_required'.tr();
                }
                if (!val.contains('@')) {
                  return 'login.error.email_invalid'.tr();
                }
                return null;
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
                if (!authProvider.isLoading) _handleLogin();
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
                LoginLink(
                  key: const Key('login.forgot'),
                  theme: t,
                  label: 'login.form.forgot'.tr(),
                  onTap: () => setState(() => _showForgot = !_showForgot),
                ),
              ],
            ),
            if (_showForgot) ...[
              const SizedBox(height: 4),
              LoginNote(key: const Key('login.forgot_note'), theme: t, text: 'login.form.forgot_note'.tr()),
            ],
            if (authProvider.errorMessage != null) ...[
              const SizedBox(height: 16),
              LoginErrorBox(theme: t, message: authProvider.errorMessage!),
            ],
            const SizedBox(height: 16),
            LoginSubmitButton(
              key: const Key('login.submit'),
              theme: t,
              label: 'login.form.submit'.tr(),
              busyLabel: 'login.form.verifying'.tr(),
              busy: authProvider.isLoading,
              onPressed: _handleLogin,
            ),
            LoginCardFooter(theme: t, text: loginThemeText(t.texts.footer, d.footer, 'login.theme.footer')),
            // Lối Khách hàng (SVN Connect): khách không có link/QR vẫn vào được (quét QR, dán link, QR từ máy khác, số điện thoại).
            // Luồng nhân viên ở trên không đổi; chỉ là một dòng chữ nhỏ dưới thẻ.
            if (AppEnvironment.connectStaffEnabled) ...[
              const SizedBox(height: 8),
              Center(
                child: TextButton(
                  key: const Key('loginCustomerLink'),
                  style: TextButton.styleFrom(minimumSize: const Size(48, 48), foregroundColor: t.label),
                  onPressed: () =>
                      Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => const CustomerEntryScreen())),
                  child: Text(
                    'connect.entry.i_am_customer'.tr(),
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                  ),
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
