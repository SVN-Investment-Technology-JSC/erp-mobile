import 'package:flutter/material.dart';
import '../../../../core/i18n/app_i18n.dart';

/// Nhãn và màu của serial (web `inventory-labels.ts`, `stock-state-badges.tsx`).
class SerialLabels {
  static String stockState(String? s) => 'inventory.serial.state.${s ?? 'NONE'}'.tr();
  static String quality(String s) => 'inventory.reports.quality.$s'.tr();
  static String movement(String s) => 'inventory.serial.movement.$s'.tr();

  static Color stockColor(String? s) {
    switch (s) {
      case 'IN_STOCK':
        return const Color(0xFF047857);
      case 'ISSUED':
        return const Color(0xFF1D4ED8);
      case 'IN_TRANSIT':
        return const Color(0xFFB45309);
      case 'SCRAPPED':
        return const Color(0xFF991B1B);
      default:
        return const Color(0xFF64748B);
    }
  }

  static Color qualityColor(String s) {
    switch (s) {
      case 'PASSED':
        return const Color(0xFF047857);
      case 'QUARANTINE':
        return const Color(0xFFB45309);
      case 'DEFECTIVE':
        return const Color(0xFF991B1B);
      default:
        return const Color(0xFF64748B);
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
