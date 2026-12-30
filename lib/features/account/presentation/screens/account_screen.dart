import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../home/presentation/screens/home_hero_settings_screen.dart';
import 'personalization_screen.dart';
import '../widgets/profile_row_label.dart';
import '../widgets/recovery_email_section.dart';
import '../../../auth/data/services/password_recovery_api.dart';
import '../../../../core/i18n/app_i18n.dart';
import '../../../../core/network/api_client_helper.dart';
import '../../../../shared/widgets/language_selector_tile.dart';
import '../../../../shared/widgets/user_avatar.dart';
import '../../../../core/utils/avatar_image.dart';
import '../../../../shared/widgets/avatar_crop_screen.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';
import '../../../audit/presentation/screens/audit_log_screen.dart';

class AccountScreen extends StatefulWidget {
  const AccountScreen({super.key, this.recoveryApi});

  /// Máy chủ email cá nhân (test thay bằng máy chủ giả); mặc định [PasswordRecoveryApi.instance].
  final PasswordRecoveryApi? recoveryApi;

  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  final _currentPasswordCtrl = TextEditingController();
  final _newPasswordCtrl = TextEditingController();
  final _confirmationCtrl = TextEditingController();

  bool _obscureCurrent = true;
  bool _obscureNew = true;
  bool _obscureConfirm = true;
  bool _isSaving = false;
  bool _isAvatarBusy = false;
  String? _inlineError;

  @override
  void initState() {
    super.initState();
    PeopleAvatarDirectory.instance.addListener(_onDirectoryChanged);
    _loadProfile();
  }

  @override
  void dispose() {
    PeopleAvatarDirectory.instance.removeListener(_onDirectoryChanged);
    _currentPasswordCtrl.dispose();
    _newPasswordCtrl.dispose();
    _confirmationCtrl.dispose();
    super.dispose();
  }

  void _onDirectoryChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _loadProfile() async {
    try {
      final dio = Dio(BaseOptions(
        baseUrl: AuthProvider.authBaseUrl,
        connectTimeout: const Duration(seconds: 10),
      ));
      ApiClientHelper.configureDio(dio);
      final res = await dio.get('/api/platform/v1/profile', options: Options(validateStatus: (s) => s != null && s < 500));
      if (!mounted) return;
      if (res.statusCode == 200 && res.data is Map) {
        final v = (res.data['avatarVersion'] as num?)?.toInt();
        final userId = Provider.of<AuthProvider>(context, listen: false).userId;
        if (userId != null && userId.isNotEmpty) {
          PeopleAvatarDirectory.instance.setVersion(userId, v);
          setState(() {});
        }
      }
    } catch (_) {}
  }

  void _showAvatarError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: WebPalette.danger500,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _chooseAvatar() async {
    try {
      final file = await FilePicker.pickFile(type: FileType.image);
      if (file == null || !mounted) return;

      final size = await file.length() ?? 0;
      if (size > kAvatarMaxSourceBytes) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('account.avatar.size_error'.tr()),
            backgroundColor: WebPalette.danger500,
            behavior: SnackBarBehavior.floating,
          ),
        );
        return;
      }

      final ext = (file.extension ?? 'png').toLowerCase();
      // Web nhận PNG/JPG/WebP; ảnh HEIC của iPhone cũng nhận vì được chuyển sang JPEG trước khi gửi.
      if (!['png', 'jpg', 'jpeg', 'webp', 'heic', 'heif'].contains(ext)) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('account.avatar.type_error'.tr()),
            backgroundColor: WebPalette.danger500,
            behavior: SnackBarBehavior.floating,
          ),
        );
        return;
      }

      // Người dùng chọn vùng cắt (kéo, phóng to) trước khi gửi; huỷ thì thôi.
      final source = await file.xFile.readAsBytes();
      if (!mounted) return;
      final crop = await showAvatarCropScreen(context, source);
      if (crop == null || !mounted) return;

      setState(() => _isAvatarBusy = true);

      // Web `prepareAvatarImage`: cắt vuông, thu về 512px, nén JPEG ≤ 1 MB (máy chủ từ chối tệp lớn hơn).
      final Uint8List bytes;
      try {
        bytes = await prepareAvatarImage(source, crop: crop);
      } on AvatarImageException catch (e) {
        if (!mounted) return;
        _showAvatarError('account.avatar.prepare_${e.code}'.tr());
        return;
      }
      final dio = Dio(BaseOptions(
        baseUrl: AuthProvider.authBaseUrl,
        connectTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(seconds: 30),
      ));
      ApiClientHelper.configureDio(dio);

      final formData = FormData.fromMap({
        'file': MultipartFile.fromBytes(bytes, filename: 'avatar.jpg', contentType: DioMediaType('image', 'jpeg')),
      });

      final res = await dio.put(
        '/api/platform/v1/profile/avatar',
        data: formData,
        options: Options(validateStatus: (s) => s != null && s < 500),
      );
      if (!mounted) return;

      if (res.statusCode == 200 && res.data is Map) {
        final newVersion = (res.data['avatarVersion'] as num?)?.toInt();
        final userId = Provider.of<AuthProvider>(context, listen: false).userId;
        if (userId != null && userId.isNotEmpty) {
          PeopleAvatarDirectory.instance.setVersion(userId, newVersion);
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('account.avatar.success'.tr()),
            backgroundColor: WebPalette.success600X059669,
            behavior: SnackBarBehavior.floating,
          ),
        );
      } else {
        final data = res.data;
        final message = data is Map ? data['message']?.toString() : null;
        _showAvatarError(message != null && message.isNotEmpty ? message : 'account.avatar.failed'.tr());
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('account.avatar.failed'.tr()),
          backgroundColor: WebPalette.danger500,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _isAvatarBusy = false);
    }
  }

  Future<void> _removeAvatar() async {
    setState(() => _isAvatarBusy = true);
    try {
      final dio = Dio(BaseOptions(
        baseUrl: AuthProvider.authBaseUrl,
        connectTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(seconds: 30),
      ));
      ApiClientHelper.configureDio(dio);

      final res = await dio.delete('/api/platform/v1/profile/avatar');
      if (!mounted) return;

      if (res.statusCode == 200) {
        final userId = Provider.of<AuthProvider>(context, listen: false).userId;
        if (userId != null && userId.isNotEmpty) {
          PeopleAvatarDirectory.instance.setVersion(userId, null);
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('account.avatar.remove_success'.tr()),
            backgroundColor: WebPalette.success600X059669,
            behavior: SnackBarBehavior.floating,
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('account.avatar.remove_failed'.tr()),
            backgroundColor: WebPalette.danger500,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('account.avatar.remove_failed'.tr()),
          backgroundColor: WebPalette.danger500,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _isAvatarBusy = false);
    }
  }

  // Password rules validation matching React
  List<Map<String, dynamic>> _getRules() {
    final current = _currentPasswordCtrl.text;
    final next = _newPasswordCtrl.text;
    final conf = _confirmationCtrl.text;

    return [
      {
        'id': 'length',
        'label': 'account.rule.length'.tr(),
        'required': true,
        'passed': next.length >= 6 && next.length <= 128,
      },
      {
        'id': 'different',
        'label': 'account.rule.different'.tr(),
        'required': true,
        'passed': next.isNotEmpty && next != current,
      },
      {
        'id': 'match',
        'label': 'account.rule.match'.tr(),
        'required': true,
        'passed': next.isNotEmpty && next == conf,
      },
      {
        'id': 'case',
        'label': 'account.rule.case'.tr(),
        'required': false,
        'passed': RegExp(r'[a-z]').hasMatch(next) && RegExp(r'[A-Z]').hasMatch(next),
      },
      {
        'id': 'digit',
        'label': 'account.rule.digit'.tr(),
        'required': false,
        'passed': RegExp(r'\d').hasMatch(next),
      },
      {
        'id': 'symbol',
        'label': 'account.rule.symbol'.tr(),
        'required': false,
        'passed': RegExp(r'[^A-Za-z0-9]').hasMatch(next),
      },
    ];
  }

  // Password strength calculation
  Map<String, dynamic> _getStrength() {
    final password = _newPasswordCtrl.text;
    if (password.isEmpty) {
      return {'label': '', 'bars': 0, 'color': Colors.transparent, 'textColor': Colors.transparent};
    }
    if (password.length < 8) {
      return {'label': 'account.strength.weak'.tr(), 'bars': 1, 'color': WebPalette.danger400Xef4444, 'textColor': WebPalette.danger500};
    }
    int classes = 0;
    if (RegExp(r'[a-z]').hasMatch(password)) classes++;
    if (RegExp(r'[A-Z]').hasMatch(password)) classes++;
    if (RegExp(r'\d').hasMatch(password)) classes++;
    if (RegExp(r'[^A-Za-z0-9]').hasMatch(password)) classes++;

    if ((classes >= 4 && password.length >= 12) || (classes >= 3 && password.length >= 16)) {
      return {'label': 'account.strength.strong'.tr(), 'bars': 3, 'color': WebPalette.success500X10b981, 'textColor': WebPalette.success600X059669};
    }
    if (classes >= 2) {
      return {'label': 'account.strength.medium'.tr(), 'bars': 2, 'color': WebPalette.warning500, 'textColor': WebPalette.warning600Xd97706};
    }
    return {'label': 'account.strength.weak'.tr(), 'bars': 1, 'color': WebPalette.danger400Xef4444, 'textColor': WebPalette.danger500};
  }

  bool _canSubmit() {
    if (_currentPasswordCtrl.text.isEmpty) return false;
    final rules = _getRules();
    return rules.every((r) => !r['required'] || r['passed'] == true);
  }

  Future<void> _handleSubmit() async {
    if (!_canSubmit()) return;

    setState(() {
      _isSaving = true;
      _inlineError = null;
    });

    final auth = Provider.of<AuthProvider>(context, listen: false);
    final res = await auth.changePassword(
      currentPassword: _currentPasswordCtrl.text,
      newPassword: _newPasswordCtrl.text,
    );

    if (mounted) {
      setState(() {
        _isSaving = false;
      });

      if (res['success'] == true) {
        _currentPasswordCtrl.clear();
        _newPasswordCtrl.clear();
        _confirmationCtrl.clear();

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('account.password_changed'.tr()),
            backgroundColor: WebPalette.success600X059669,
            behavior: SnackBarBehavior.floating,
          ),
        );
      } else {
        setState(() {
          _inlineError = res['message']?.toString() ?? 'account.password_change_failed'.tr();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = Provider.of<AuthProvider>(context);
    final displayName = auth.fullName ?? 'account.user'.tr();
    final email = auth.email ?? '';
    final tenantSlug = auth.tenantSlug ?? '';
    final isPlatformAdmin = auth.isPlatformAdmin;

    final currentVersion = auth.userId != null ? PeopleAvatarDirectory.instance.versionOf(auth.userId!) : null;
    final hasAvatar = currentVersion != null;

    final rules = _getRules();
    final strength = _getStrength();
    final canSubmit = _canSubmit();

    return Scaffold(
      backgroundColor: WebPalette.neutral50,
      appBar: AppBar(
        title: Text(
          'account.title'.tr(),
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
        ),
        backgroundColor: Colors.white,
        elevation: 0,
        centerTitle: false,
        leading: IconButton(
          icon: const Icon(LucideIcons.chevronLeft, size: 18, color: WebPalette.neutral900),
          onPressed: () => Navigator.pop(context),
        ),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: WebPalette.neutral200),
        ),
      ),
      body: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Language selector
            const Padding(
              padding: EdgeInsets.only(bottom: 16),
              child: LanguageSelectorTile(),
            ),

            // Cá nhân hoá: cỡ chữ, font chữ
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Material(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                child: ListTile(
                  key: const Key('account.personal'),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: const BorderSide(color: WebPalette.neutral200),
                  ),
                  leading: BrandSlotIcon.lucide(MobileIconSlots.navAppearance, LucideIcons.type, color: WebPalette.info500),
                  title: Text('account.personal'.tr(), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                  trailing: const Icon(LucideIcons.chevronRight),
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PersonalizationScreen())),
                ),
              ),
            ),

            // Lịch sử hoạt động của chính mình (đăng nhập, thiết bị, thao tác) — như web Tài khoản của tôi › Lịch sử hoạt động.
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Material(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                child: ListTile(
                  key: const Key('account.activity'),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: const BorderSide(color: WebPalette.neutral200),
                  ),
                  leading: BrandSlotIcon.lucide(MobileIconSlots.navAudit, LucideIcons.history, color: WebPalette.info500),
                  title: const Text('Lịch sử hoạt động', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                  trailing: const Icon(LucideIcons.chevronRight),
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AuditLogScreen(admin: false))),
                ),
              ),
            ),

            // Giao diện khối chào Trang chủ (đồng bộ với web)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Material(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                child: ListTile(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: const BorderSide(color: WebPalette.neutral200),
                  ),
                  leading: BrandSlotIcon.lucide(MobileIconSlots.appearanceHomeHero, LucideIcons.palette, color: WebPalette.info500),
                  title: Text('account.home_hero'.tr(), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                  trailing: const Icon(LucideIcons.chevronRight),
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const HomeHeroSettingsScreen())),
                ),
              ),
            ),

            // Card 1: Master Hồ sơ
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: WebPalette.neutral200),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.02),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                children: [
                  // Profile Header Banner
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.only(top: 24, bottom: 20, left: 16, right: 16),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          WebPalette.primary100Xfff8dc.withValues(alpha: 0.6),
                          Colors.white,
                        ],
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                      ),
                      borderRadius: const BorderRadius.vertical(top: Radius.circular(15)),
                      border: const Border(bottom: BorderSide(color: WebPalette.neutral100)),
                    ),
                    child: Column(
                      children: [
                        Center(
                          child: Stack(
                            clipBehavior: Clip.none,
                            children: [
                              Container(
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  boxShadow: [
                                    BoxShadow(
                                      color: WebPalette.primary500.withValues(alpha: 0.22),
                                      spreadRadius: 5,
                                      blurRadius: 0,
                                    ),
                                  ],
                                ),
                                child: UserAvatar(
                                  userId: auth.userId,
                                  name: displayName,
                                  size: 88,
                                  fontSize: 28,
                                ),
                              ),
                              Positioned(
                                bottom: -2,
                                right: -2,
                                child: Material(
                                  color: Colors.white,
                                  shape: const CircleBorder(),
                                  elevation: 2,
                                  shadowColor: Colors.black.withValues(alpha: 0.18),
                                  child: InkWell(
                                    onTap: _isAvatarBusy ? null : _chooseAvatar,
                                    customBorder: const CircleBorder(),
                                    child: Container(
                                      width: 32,
                                      height: 32,
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        border: Border.all(color: Colors.white, width: 2),
                                      ),
                                      child: _isAvatarBusy
                                          ? const SizedBox(
                                              width: 14,
                                              height: 14,
                                              child: CircularProgressIndicator(strokeWidth: 2, color: WebPalette.info500),
                                            )
                                          : BrandSlotIcon.lucide(MobileIconSlots.profileAvatarUpload, LucideIcons.camera, size: 16, color: WebPalette.info500),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          alignment: WrapAlignment.center,
                          children: [
                            OutlinedButton.icon(
                              onPressed: _isAvatarBusy ? null : _chooseAvatar,
                              icon: BrandSlotIcon.lucide(MobileIconSlots.profileAvatarUpload, LucideIcons.camera, size: 16),
                              label: Text('account.avatar.update_btn'.tr()),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: WebPalette.info600X1d4ed8,
                                side: const BorderSide(color: WebPalette.info200Xbfd3fb),
                                backgroundColor: Colors.white,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                              ),
                            ),
                            if (hasAvatar)
                              OutlinedButton.icon(
                                onPressed: _isAvatarBusy ? null : _removeAvatar,
                                icon: BrandSlotIcon.lucide(MobileIconSlots.profileAvatarRemove, LucideIcons.trash2, size: 16),
                                label: Text('account.avatar.remove_btn'.tr()),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: WebPalette.neutral600,
                                  side: const BorderSide(color: WebPalette.neutral200),
                                  backgroundColor: Colors.white,
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                  textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'account.avatar.hint'.tr(),
                          style: const TextStyle(fontSize: 12, color: WebPalette.neutral500),
                        ),
                      ],
                    ),
                  ),

                  // Profile Detail Rows
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    child: Column(
                      children: [
                        _buildProfileRow(LucideIcons.user, 'account.profile.full_name'.tr(), displayName, slot: MobileIconSlots.profileFullName),
                        const Divider(height: 16, color: WebPalette.neutral100),
                        _buildProfileRow(LucideIcons.mail, 'account.profile.login_email'.tr(), email, slot: MobileIconSlots.profileLoginEmail),
                        // Email cá nhân (nhận mã / mật khẩu mới khi quên mật khẩu); chỉ tài khoản doanh nghiệp.
                        if (!isPlatformAdmin) RecoveryEmailSection(api: widget.recoveryApi),
                        if (tenantSlug.isNotEmpty) ...[
                          const Divider(height: 16, color: WebPalette.neutral100),
                          _buildProfileRow(LucideIcons.building2, 'account.profile.enterprise'.tr(), tenantSlug.toUpperCase(), slot: MobileIconSlots.profileTenant),
                        ],
                        const Divider(height: 16, color: WebPalette.neutral100),
                        _buildProfileRow(
                          LucideIcons.shield,
                          'account.profile.account_type'.tr(),
                          isPlatformAdmin ? 'account.profile.platform_admin'.tr() : 'account.profile.tenant_user'.tr(),
                          slot: MobileIconSlots.profileAccountType,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 24),

            // Card 2: Đổi mật khẩu
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: WebPalette.neutral200),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.02),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(7),
                        decoration: BoxDecoration(
                          color: WebPalette.neutral100Xeff6ff,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: BrandSlotIcon.lucide(MobileIconSlots.profileChangePassword, LucideIcons.keyRound, size: 18, color: WebPalette.info500),
                      ),
                      const SizedBox(width: 10),
                      Flexible(
                        child: Text(
                          'account.change_password.title'.tr(),
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  if (_inlineError != null) ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: WebPalette.danger50Xfef2f2,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: WebPalette.danger100Xfecaca),
                      ),
                      child: Row(
                        children: [
                          const Icon(LucideIcons.circleAlert, size: 16, color: WebPalette.danger500),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _inlineError!,
                              style: const TextStyle(fontSize: 12, color: WebPalette.danger700X991b1b, fontWeight: FontWeight.w600),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],

                  // Mật khẩu hiện tại
                  _buildPasswordField(
                    label: 'account.field.current_password'.tr(),
                    controller: _currentPasswordCtrl,
                    obscure: _obscureCurrent,
                    onToggleObscure: () => setState(() => _obscureCurrent = !_obscureCurrent),
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: 12),

                  // Mật khẩu mới
                  _buildPasswordField(
                    label: 'account.field.new_password'.tr(),
                    controller: _newPasswordCtrl,
                    obscure: _obscureNew,
                    onToggleObscure: () => setState(() => _obscureNew = !_obscureNew),
                    onChanged: (_) => setState(() {}),
                  ),

                  // Strength Bar
                  if (_newPasswordCtrl.text.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: Row(
                            children: List.generate(3, (idx) {
                              final active = idx < (strength['bars'] as int);
                              return Expanded(
                                child: Container(
                                  height: 4,
                                  margin: EdgeInsets.only(right: idx < 2 ? 4 : 0),
                                  decoration: BoxDecoration(
                                    color: active ? strength['color'] as Color : WebPalette.neutral200,
                                    borderRadius: BorderRadius.circular(2),
                                  ),
                                ),
                              );
                            }),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          strength['label'] as String,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: strength['textColor'] as Color,
                          ),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 12),

                  // Xác nhận mật khẩu mới
                  _buildPasswordField(
                    label: 'account.field.confirm_password'.tr(),
                    controller: _confirmationCtrl,
                    obscure: _obscureConfirm,
                    onToggleObscure: () => setState(() => _obscureConfirm = !_obscureConfirm),
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: 16),

                  // Rules checklist
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: WebPalette.neutral50,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: WebPalette.neutral200),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'account.rules_title'.tr(),
                          style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: WebPalette.neutral700),
                        ),
                        const SizedBox(height: 8),
                        ...rules.map((rule) {
                          final passed = rule['passed'] as bool;
                          final required = rule['required'] as bool;

                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 3),
                            child: Row(
                              children: [
                                Icon(
                                  passed ? LucideIcons.circleCheck : LucideIcons.circle,
                                  size: 14,
                                  color: passed
                                      ? WebPalette.success600X059669
                                      : (required ? WebPalette.neutral400 : WebPalette.neutral300),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    '${rule['label']}${required ? 'account.rule_required_suffix'.tr() : 'account.rule_recommended_suffix'.tr()}',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: passed
                                          ? WebPalette.success800X065f46
                                          : (required ? WebPalette.neutral500 : WebPalette.neutral400),
                                      fontWeight: passed ? FontWeight.bold : FontWeight.normal,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );
                        }),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Submit Button
                  SizedBox(
                    width: double.infinity,
                    height: 44,
                    child: ElevatedButton(
                      onPressed: canSubmit && !_isSaving ? _handleSubmit : null,
                      style: ElevatedButton.styleFrom(
                        disabledBackgroundColor: WebPalette.neutral200,
                        disabledForegroundColor: WebPalette.neutral400,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        elevation: 0,
                      ),
                      child: _isSaving
                          ? SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Theme.of(context).colorScheme.onPrimary),
                            )
                          : Text('account.save_new_password'.tr(), style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold)),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProfileRow(IconData icon, String label, String value, {String? slot}) {
    return Row(
      children: [
        BrandSlotIcon.lucide(slot, icon, size: 16, color: WebPalette.neutral400),
        const SizedBox(width: 10),
        // Nhãn giữ đủ chữ, khung hẹp / chữ to thì xuống dòng trong tối đa nửa hàng; giá trị lấy phần còn lại.
        ProfileRowLabel(label),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.right,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
          ),
        ),
      ],
    );
  }

  Widget _buildPasswordField({
    required String label,
    required TextEditingController controller,
    required bool obscure,
    required VoidCallback onToggleObscure,
    required ValueChanged<String> onChanged,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: WebPalette.neutral700),
        ),
        const SizedBox(height: 5),
        TextField(
          controller: controller,
          obscureText: obscure,
          onChanged: onChanged,
          style: const TextStyle(fontSize: 13, color: WebPalette.neutral900),
          decoration: InputDecoration(
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            fillColor: WebPalette.neutral50,
            filled: true,
            suffixIcon: IconButton(
              icon: Icon(
                obscure ? LucideIcons.eye : LucideIcons.eyeOff,
                size: 18,
                color: WebPalette.neutral400,
              ),
              onPressed: onToggleObscure,
            ),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: WebPalette.neutral200)),
            enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: WebPalette.neutral200)),
            focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: WebPalette.info500)),
          ),
        ),
      ],
    );
  }
}
