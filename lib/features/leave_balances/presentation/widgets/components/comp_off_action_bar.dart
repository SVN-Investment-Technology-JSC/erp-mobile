import 'package:flutter/material.dart';
import '../../../../../core/permissions/hrm_permissions.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Thanh chuyển tab phụ cho Quỹ nghỉ bù: Số dư | Chuyển đổi tháng | Phân loại làm thêm
class CompOffSubTabBar extends StatelessWidget {
  final int selectedIndex;
  final ValueChanged<int> onTabSelected;

  const CompOffSubTabBar({
    super.key,
    required this.selectedIndex,
    required this.onTabSelected,
  });

  @override
  Widget build(BuildContext context) {
    const tabs = ['Số dư', 'Chuyển đổi tháng', 'Phân loại làm thêm'];
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: WebPalette.neutral200)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: List.generate(tabs.length, (idx) {
          final isSelected = selectedIndex == idx;
          return InkWell(
            onTap: () => onTabSelected(idx),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(
                    color: isSelected ? WebPalette.primary600Xeab308 : Colors.transparent,
                    width: 2.5,
                  ),
                ),
              ),
              child: Text(
                tabs[idx],
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                  color: isSelected ? WebPalette.neutral900 : WebPalette.neutral500,
                ),
              ),
            ),
          );
        }),
        ),
      ),
    );
  }
}

/// Thanh các nút thao tác nhanh: Điều chỉnh quỹ (nổi bật) + Xuất/Import Excel, Chạy hết hạn lô
class CompOffActionBar extends StatelessWidget {
  final bool isExpiringLots;
  final VoidCallback onExportExcel;
  final VoidCallback onImportExcel;
  final VoidCallback onRunExpire;
  final VoidCallback onOpenAdjust;

  const CompOffActionBar({
    super.key,
    required this.isExpiringLots,
    required this.onExportExcel,
    required this.onImportExcel,
    required this.onRunExpire,
    required this.onOpenAdjust,
  });

  @override
  Widget build(BuildContext context) {
    final canAdjust = HrmCapabilities.instance.can('hrm.comp_off.adjust');
    if (!canAdjust) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Nút hành động chính: Điều chỉnh quỹ (chỉ hiện với quyền hrm.comp_off.adjust)
        InkWell(
          onTap: onOpenAdjust,
          borderRadius: BorderRadius.circular(10),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 14),
            decoration: BoxDecoration(
              color: WebPalette.primary600Xeab308,
              borderRadius: BorderRadius.circular(10),
              boxShadow: [
                BoxShadow(
                  color: WebPalette.primary600Xeab308.withValues(alpha: 0.25),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(LucideIcons.slidersHorizontal, size: 17, color: WebPalette.neutral900),
                SizedBox(width: 8),
                Text(
                  'Điều chỉnh quỹ nghỉ bù',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: WebPalette.neutral900,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),

        // 2. Chạy hết hạn lô (API thực tế POST /comp-off/expire)
        _buildSecondaryButton(
          label: isExpiringLots ? 'Đang chạy…' : 'Hết hạn lô',
          icon: LucideIcons.timer,
          isLoading: isExpiringLots,
          onTap: isExpiringLots ? null : onRunExpire,
        ),
      ],
    );
  }

  Widget _buildSecondaryButton({
    required String label,
    required IconData icon,
    VoidCallback? onTap,
    bool isLoading = false,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: WebPalette.neutral300),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.02),
              blurRadius: 2,
              offset: const Offset(0, 1),
            ),
          ],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (isLoading)
              const SizedBox(
                width: 13,
                height: 13,
                child: CircularProgressIndicator(strokeWidth: 2, color: WebPalette.info500),
              )
            else
              Icon(icon, size: 15, color: WebPalette.neutral600),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: WebPalette.neutral700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
