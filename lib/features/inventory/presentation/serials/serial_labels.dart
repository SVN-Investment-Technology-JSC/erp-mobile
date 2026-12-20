import 'package:flutter/material.dart';
import '../../../../core/i18n/app_i18n.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';

/// Nhãn và màu của serial (web `inventory-labels.ts`, `stock-state-badges.tsx`).
class SerialLabels {
  static String stockState(String? s) => 'inventory.serial.state.${s ?? 'NONE'}'.tr();
  static String quality(String s) => 'inventory.reports.quality.$s'.tr();
  static String movement(String s) => 'inventory.serial.movement.$s'.tr();

  /// Tình trạng sử dụng (OPERATING, STOPPED...): có bản dịch thì dịch, không thì giữ nguyên giá trị admin khai.
  static String assetStatus(String s) {
    final key = 'inventory.serial.asset_status.$s';
    final text = key.tr();
    return text == key ? s : text;
  }

  static Color stockColor(String? s) {
    switch (s) {
      case 'IN_STOCK':
        return WebPalette.success700X047857;
      case 'ISSUED':
        return WebPalette.info600X1d4ed8;
      case 'IN_TRANSIT':
        return WebPalette.warning700Xb45309;
      case 'SCRAPPED':
        return WebPalette.danger700X991b1b;
      default:
        return WebPalette.neutral500;
    }
  }

  static Color qualityColor(String s) {
    switch (s) {
      case 'PASSED':
        return WebPalette.success700X047857;
      case 'QUARANTINE':
        return WebPalette.warning700Xb45309;
      case 'DEFECTIVE':
        return WebPalette.danger700X991b1b;
      default:
        return WebPalette.neutral500;
    }
  }
}

class SerialBadge extends StatelessWidget {
  final String text;
  final Color color;
  const SerialBadge({super.key, required this.text, required this.color});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(20)),
        child: Text(text, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: color)),
      );
}
