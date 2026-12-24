import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../data/login_theme.dart';
import '../../data/services/login_theme_service.dart';
import '../providers/auth_provider.dart';
import '../widgets/login_theme_widgets.dart';
import 'login_screen.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

/// Bước nhập đường dẫn/slug doanh nghiệp, cùng khung giao diện với màn đăng nhập (giống trang `/login` của web).
class TenantInputScreen extends StatefulWidget {
  const TenantInputScreen({super.key});

  @override
  State<TenantInputScreen> createState() => _TenantInputScreenState();
}

class _TenantInputScreenState extends State<TenantInputScreen> {
  final TextEditingController _urlController = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  @override
  void initState() {
    super.initState();
    LoginThemeService.instance.load();
  }

  @override
  void dispose() {
    _urlController.dispose();
    super.dispose();
  }

  void _handleSubmit() async {
    if (_formKey.currentState!.validate()) {
      final authProvider = context.read<AuthProvider>();
      final success = await authProvider.setTenant(_urlController.text);
      if (success && mounted) {
        Navigator.push(context, MaterialPageRoute(builder: (context) => const LoginScreen()));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = context.watch<AuthProvider>();
    return ListenableBuilder(
      listenable: Listenable.merge([LoginThemeService.instance, AppI18n.instance]),
      builder: (context, _) {
        final t = LoginThemeService.instance.data;
        return LoginPageScaffold(
          theme: t,
          topBar: Align(
            alignment: Alignment.centerRight,
            child: LoginLanguageToggle(theme: t),
          ),
          card: LoginCard(theme: t, child: _buildForm(t, authProvider)),
        );
      },
    );
  }

  Widget _buildForm(LoginThemeData t, AuthProvider provider) {
    final d = kLoginThemeDefaultTexts;
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LoginCardHeader(
            theme: t,
            eyebrow: 'tenant.form.badge'.tr().toUpperCase(),
            title: 'tenant.form.title'.tr(),
            subtitle: 'tenant.form.subtitle'.tr(),
          ),
          const SizedBox(height: 24),
          LoginInput(
            key: const Key('tenant.url'),
            theme: t,
            controller: _urlController,
            label: 'tenant.form.url_label'.tr(),
            hint: 'tenant.form.url_hint'.tr(),
            slot: MobileIconSlots.authFieldTenant,
            icon: LucideIcons.building2,
            keyboardType: TextInputType.url,
            textInputAction: TextInputAction.go,
            autocorrect: false,
            validator: (val) {
              if (val.trim().isEmpty) {
                return 'tenant.form.url_required'.tr();
              }
              return null;
            },
            onSubmitted: (_) => _handleSubmit(),
          ),
          if (provider.errorMessage != null) ...[
            const SizedBox(height: 16),
            LoginErrorBox(theme: t, message: provider.errorMessage!),
          ],
          const SizedBox(height: 24),
          LoginSubmitButton(
            key: const Key('tenant.submit'),
            theme: t,
            label: 'tenant.form.continue'.tr(),
            onPressed: _handleSubmit,
          ),
          // Như màn đăng nhập: bỏ dòng cuối mặc định ("Liên hệ quản trị viên…"), chỉ hiện chữ Super admin đặt riêng.
          if (t.texts.footer.trim().isNotEmpty && t.texts.footer != d.footer) LoginCardFooter(theme: t, text: t.texts.footer),
        ],
      ),
    );
  }
}
