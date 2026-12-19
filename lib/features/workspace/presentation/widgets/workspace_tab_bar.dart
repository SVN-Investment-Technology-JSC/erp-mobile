import 'package:flutter/material.dart';
import '../../../../core/i18n/app_i18n.dart';
import '../../../../core/theme/text_scale.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

class WorkspaceTabBar extends StatelessWidget {
  final int activeTab;
  final ValueChanged<int> onTabSelected;

  const WorkspaceTabBar({
    super.key,
    required this.activeTab,
    required this.onTabSelected,
  });

  @override
  Widget build(BuildContext context) {
    final tabs = [
      {'label': 'workspace.title.my_tasks'.tr(), 'icon': LucideIcons.circleCheckBig},
      {'label': 'workspace.title.adhoc'.tr(), 'icon': LucideIcons.clipboardList},
      {'label': 'workspace.title.projects'.tr(), 'icon': LucideIcons.folder},
      {'label': 'workspace.title.customers'.tr(), 'icon': LucideIcons.building2},
      {'label': 'workspace.title.documents'.tr(), 'icon': LucideIcons.fileText},
      {'label': 'workspace.title.reports'.tr(), 'icon': LucideIcons.chartColumn},
    ];

    return Container(
      height: scaledExtent(context, 46),
      color: Colors.white,
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        scrollDirection: Axis.horizontal,
        itemCount: tabs.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final isSelected = activeTab == index;
          final item = tabs[index];
          return InkWell(
            onTap: () => onTabSelected(index),
            borderRadius: BorderRadius.circular(20),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: isSelected ? WebPalette.neutral900 : WebPalette.neutral100,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    item['icon'] as IconData,
                    size: 15,
                    color: isSelected ? WebPalette.warning500 : WebPalette.neutral500,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    item['label'] as String,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                      color: isSelected ? Colors.white : WebPalette.neutral600,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
