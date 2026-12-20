import 'package:flutter/material.dart';
import '../../../data/models/social_directory_models.dart';
import '../../../data/models/social_models.dart';
import '../../../../auth/presentation/providers/auth_provider.dart';
import 'social_user_avatar.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

class SocialNavDrawer extends StatelessWidget {
  final String activeSection; // 'feed', 'wall', 'pending', 'groups', 'scheduled'
  final String? selectedTopicId;
  final List<SocialTopic> topics;
  final Function(String section) onSectionSelected;
  final Function(String? topicId) onTopicSelected;

  const SocialNavDrawer({
    super.key,
    required this.activeSection,
    this.selectedTopicId,
    required this.topics,
    required this.onSectionSelected,
    required this.onTopicSelected,
  });

  @override
  Widget build(BuildContext context) {
    final auth = AuthProvider.instance;
    final userName = auth?.fullName ?? 'Nhân sự';
    final userRef = SocialUserRef(
      id: auth?.userId ?? '',
      name: userName,
    );

    return Drawer(
      backgroundColor: WebPalette.neutral50,
      child: SafeArea(
        top: false,
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            // 1. User Profile Card (Matching Web 1:1)
            Container(
              margin: const EdgeInsets.fromLTRB(14, 48, 14, 14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: WebPalette.neutral200),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x06000000),
                    blurRadius: 8,
                    offset: Offset(0, 2),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Blue curved banner
                  Container(
                    height: 55,
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        colors: [WebPalette.info100Xdbeafe, WebPalette.neutral100Xeff6ff],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.vertical(top: Radius.circular(15)),
                    ),
                  ),

                  // Avatar & User Info
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Transform.translate(
                          offset: const Offset(0, -24),
                          child: Container(
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 3),
                            ),
                            child: SocialUserAvatar(
                              user: userRef,
                              radius: 26,
                            ),
                          ),
                        ),
                        Transform.translate(
                          offset: const Offset(0, -14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                userName,
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                  color: WebPalette.neutral900,
                                ),
                              ),
                              const SizedBox(height: 3),
                              const Text(
                                'Thành viên · Doanh nghiệp Savina',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: WebPalette.neutral500,
                                ),
                              ),
                              const SizedBox(height: 12),
                              const Divider(height: 1, color: WebPalette.neutral100),
                              const SizedBox(height: 8),
                              InkWell(
                                onTap: () {
                                  Navigator.pop(context);
                                  onSectionSelected('profile');
                                },
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 4),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      const Text(
                                        'Trang cá nhân',
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w600,
                                          color: WebPalette.info500,
                                        ),
                                      ),
                                      Icon(LucideIcons.chevronRight, size: 12, color: Colors.blue[600]),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // 2. Navigation Menu Box (Matching Web 1:1)
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: WebPalette.neutral200),
              ),
              child: Column(
                children: [
                  _buildNavItem(
                    title: 'Bảng tin',
                    slot: MobileIconSlots.sidebarSocialFeed,
                    section: 'feed',
                    icon: LucideIcons.newspaper,
                    context: context,
                  ),
                  _buildNavItem(
                    title: 'Tường công ty',
                    slot: MobileIconSlots.socialWall,
                    section: 'wall',
                    icon: LucideIcons.building2,
                    context: context,
                  ),
                  _buildNavItem(
                    title: 'Bài viết chờ duyệt',
                    slot: MobileIconSlots.socialPending,
                    section: 'pending',
                    icon: LucideIcons.hourglass,
                    context: context,
                  ),
                  _buildNavItem(
                    title: 'Nhóm, thảo luận',
                    slot: MobileIconSlots.sidebarSocialGroups,
                    section: 'groups',
                    icon: LucideIcons.users,
                    context: context,
                  ),
                  _buildNavItem(
                    title: 'Bài viết hẹn giờ',
                    slot: MobileIconSlots.socialScheduled,
                    section: 'scheduled',
                    icon: LucideIcons.clock,
                    context: context,
                  ),
                  _buildNavItem(
                    title: 'Bài viết đã lưu',
                    slot: MobileIconSlots.sidebarSocialSaved,
                    section: 'saved',
                    icon: LucideIcons.bookmark,
                    context: context,
                  ),
                  _buildNavItem(
                    title: 'Sinh nhật',
                    slot: MobileIconSlots.sidebarSocialBirthday,
                    section: 'birthdays',
                    icon: LucideIcons.cake,
                    context: context,
                  ),
                  _buildNavItem(
                    title: socialDirectoryTitle,
                    slot: MobileIconSlots.socialDirectory,
                    section: 'directory',
                    icon: LucideIcons.bookUser,
                    context: context,
                  ),
                ],
              ),
            ),

            const SizedBox(height: 14),

            // 3. Chuyên mục (Categories Section Matching Web 1:1)
            Container(
              margin: const EdgeInsets.fromLTRB(14, 0, 14, 24),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: WebPalette.neutral200),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Title row
                  Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        const Icon(LucideIcons.alignLeft, size: 18, color: WebPalette.danger400Xef4444),
                        const SizedBox(width: 8),
                        const Text(
                          'Chuyên mục',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: WebPalette.danger400Xef4444,
                          ),
                        ),
                        const Spacer(),
                        const Icon(LucideIcons.slidersHorizontal, size: 16, color: WebPalette.neutral400),
                      ],
                    ),
                  ),
                  const Divider(height: 1, color: WebPalette.neutral100),

                  // "Tất cả" item
                  _buildTopicItem(
                    title: 'Tất cả',
                    isSelected: selectedTopicId == null,
                    count: null,
                    onTap: () {
                      Navigator.pop(context);
                      onTopicSelected(null);
                    },
                  ),

                  // Topics list
                  ...topics.map((t) => _buildTopicItem(
                        title: t.name,
                        isSelected: selectedTopicId == t.id,
                        count: t.postCount,
                        onTap: () {
                          Navigator.pop(context);
                          onTopicSelected(t.id);
                        },
                      )),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNavItem({
    required String title,
    required String section,
    required String slot,
    required IconData icon,
    required BuildContext context,
  }) {
    final isSelected = activeSection == section;

    return Container(
      decoration: BoxDecoration(
        color: isSelected ? WebPalette.primary200Xfef9c3 : Colors.transparent, // Cream yellow on active
        borderRadius: BorderRadius.circular(10),
      ),
      margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      child: ListTile(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        dense: true,
        leading: BrandSlotIcon.lucide(
          slot,
          icon,
          size: 19,
          color: isSelected ? WebPalette.neutral900 : WebPalette.neutral500,
        ),
        title: Text(
          title,
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
            color: isSelected ? WebPalette.neutral900 : WebPalette.neutral700,
          ),
        ),
        onTap: () {
          Navigator.pop(context);
          onSectionSelected(section);
        },
      ),
    );
  }

  Widget _buildTopicItem({
    required String title,
    required bool isSelected,
    required int? count,
    required VoidCallback onTap,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: isSelected ? WebPalette.primary200Xfef9c3 : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
      ),
      margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      child: ListTile(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        dense: true,
        title: Text(
          title,
          style: TextStyle(
            fontSize: 13,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
            color: isSelected ? WebPalette.neutral900 : WebPalette.neutral700,
          ),
        ),
        trailing: count != null
            ? Text(
                '$count',
                style: const TextStyle(
                  fontSize: 12,
                  color: WebPalette.neutral400,
                  fontWeight: FontWeight.w500,
                ),
              )
            : null,
        onTap: onTap,
      ),
    );
  }
}

