import 'package:flutter/material.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';

/// Hộp báo lỗi (web `ErrorBanner`) hoặc lưu ý màu vàng ([warning]).
class FinanceBanner extends StatelessWidget {
  final String message;
  final bool warning;
  const FinanceBanner({super.key, required this.message, this.warning = false});

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: warning ? WebPalette.primary50 : WebPalette.danger50Xfef2f2,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: warning ? WebPalette.primary300Xfde68a : WebPalette.danger100Xfecaca),
        ),
        child: Text(message,
            style: TextStyle(fontSize: 13, color: warning ? WebPalette.warning800X92400e : WebPalette.danger600Xb91c1c)),
      );
}
