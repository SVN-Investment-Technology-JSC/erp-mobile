import 'package:flutter/material.dart';
import '../../../../../core/i18n/app_i18n.dart';
import 'package:provider/provider.dart';
import '../../../../../core/theme/colors.dart';
import '../../../../../shared/widgets/language_selector_tile.dart';
import '../../../../auth/presentation/providers/auth_provider.dart';
import '../../../../account/presentation/screens/account_screen.dart';
import '../../../../account/presentation/screens/personalization_screen.dart';
import '../../../../auth/presentation/screens/login_screen.dart';
import '../../../../../shared/widgets/user_avatar.dart';
import '../../../../../core/theme/text_scale.dart';
import '../../../../../core/app_update/app_update_service.dart';
import '../../../../../core/app_update/app_update_widgets.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../../../core/theme/web_theme/brand_slot_icons.dart';
import '../../../../../core/theme/web_theme/mobile_icon_slots.dart';

class HomeMobileProfileView extends StatelessWidget {
  final String userName;
  final String tenantDisplay;

  const HomeMobileProfileView({
    super.key,
    required this.userName,
    required this.tenantDisplay,
  });

  @override
  Widget build(BuildContext context) {
    final authProvider = context.read<AuthProvider>();

    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Profile Card
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppColors.slate200),
            ),
            child: Row(
              children: [
                UserAvatar(
                  userId: authProvider.userId,
                  name: userName,
                  size: 60,
                  background: AppColors.slate900,
                  foreground: Colors.white,
                  fontSize: 22,
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        userName,
                        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: AppColors.slate900),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        authProvider.email ?? 'admin@company.com',
                        style: const TextStyle(fontSize: 12.5, color: AppColors.slate500),
                      ),
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: AppColors.emerald50,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          'home.profile.tenant_admin'.tr(),
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.emerald700),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // My Account & Password Change Tile (Matching Web /account)
          InkWell(
            onTap: () {
              Navigator.push(context, MaterialPageRoute(builder: (_) => const AccountScreen()));
            },
            borderRadius: BorderRadius.circular(16),
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: WebPalette.neutral100Xeff6ff,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: WebPalette.info200Xbfdbfe),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: const BoxDecoration(
                      color: WebPalette.info500,
                      shape: BoxShape.circle,
                    ),
                    child: BrandSlotIcon.lucide(MobileIconSlots.navAccount, LucideIcons.keyRound, color: Colors.white, size: 18),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'home.profile.my_account'.tr(),
                          style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold, color: WebPalette.info800X1e3a8a),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'home.profile.my_account_desc'.tr(),
                          style: TextStyle(fontSize: 11, color: WebPalette.info400X3b82f6),
                        ),
                      ],
                    ),
                  ),
                  const Icon(LucideIcons.chevronRight, color: WebPalette.info500, size: 20),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Workspace details
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.slate200),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('home.profile.sec_company'.tr(), style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.slate400)),
                const SizedBox(height: 12),
                _buildProfileItem(LucideIcons.building, 'home.profile.tenant_code'.tr(), tenantDisplay, slot: MobileIconSlots.profileTenant),
                const Divider(height: 1, color: AppColors.slate100),
                _buildProfileItem(LucideIcons.badgeCheck, 'home.profile.plan'.tr(), 'Enterprise Unlimited', slot: MobileIconSlots.accountPlan),
                const Divider(height: 1, color: AppColors.slate100),
                _buildProfileItem(LucideIcons.shield, 'home.profile.security_policy'.tr(), 'home.profile.auth_standard'.tr(), slot: MobileIconSlots.accountSecurityPolicy),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // App Information
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.slate200),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('home.profile.sec_app'.tr(), style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.slate400)),
                const SizedBox(height: 12),
                // Phiên bản thật (PackageInfo) + trạng thái cập nhật + nút "Kiểm tra cập nhật".
                AppUpdateVersionTile(controller: AppUpdateService.instance.controller),
                const Divider(height: 1, color: AppColors.slate100),
                _buildProfileItem(LucideIcons.headset, 'home.profile.tech_support'.tr(), 'support@savina.vn', slot: MobileIconSlots.accountSupport),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Cá nhân hoá: cỡ chữ, font chữ
          Material(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            child: ListTile(
              key: const Key('profile.personal'),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: const BorderSide(color: AppColors.slate200),
              ),
              leading: BrandSlotIcon.lucide(MobileIconSlots.navAppearance, LucideIcons.type, size: 24, color: WebPalette.info500),
              title: Text('personal.title'.tr(), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
              subtitle: Text('account.personal_desc'.tr(), style: const TextStyle(fontSize: 12)),
              trailing: const Icon(LucideIcons.chevronRight),
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PersonalizationScreen())),
            ),
          ),
          const SizedBox(height: 16),

          // Language selector
          const LanguageSelectorTile(),
          const SizedBox(height: 28),

          // Logout Button
          SizedBox(
            width: double.infinity,
            height: scaledExtent(context, 48),
            child: ElevatedButton.icon(
              onPressed: () async {
                await authProvider.logout();
                if (context.mounted) {
                  Navigator.pushAndRemoveUntil(
                    context,
                    MaterialPageRoute(builder: (context) => const LoginScreen()),
                    (route) => false,
                  );
                }
              },
              icon: BrandSlotIcon.lucide(MobileIconSlots.shellLogout, LucideIcons.logOut, size: 18),
              label: Text('home.profile.logout'.tr(), style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red.shade50,
                foregroundColor: Colors.red.shade700,
                elevation: 0,
                side: BorderSide(color: Colors.red.shade200),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ),
          const SizedBox(height: 20),
        ],
      ),
    );
  }

  Widget _buildProfileItem(IconData icon, String title, String val, {String? slot}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: BrandSlotIcon.lucide(slot, icon, size: 18, color: AppColors.slate400),
          ),
          const SizedBox(width: 12),
          Text(title, style: const TextStyle(fontSize: 13, color: AppColors.slate700)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              val,
              textAlign: TextAlign.end,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: AppColors.slate900),
            ),
          ),
        ],
      ),
    );
  }
}
