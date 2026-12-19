import 'package:flutter/material.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';

/// Design Token Colors for the Enterprise Platform
class AppColors {
  // Brand & Primary
  static const Color primary = WebPalette.info500;
  static const Color primaryDark = WebPalette.info600X1d4ed8;
  static const Color primaryLight = WebPalette.neutral100Xeff6ff;
  static const Color primaryBorder = WebPalette.info200Xbfdbfe;

  // Dark & Enterprise Navy
  static const Color darkNavy = WebPalette.neutral900;
  static const Color darkSlate = WebPalette.neutral800;
  static const Color navyAccent = WebPalette.neutral700;

  // Neutral Slates
  static const Color slate50 = WebPalette.neutral50;
  static const Color slate100 = WebPalette.neutral100;
  static const Color slate200 = WebPalette.neutral200;
  static const Color slate300 = WebPalette.neutral300;
  static const Color slate400 = WebPalette.neutral400;
  static const Color slate500 = WebPalette.neutral500;
  static const Color slate600 = WebPalette.neutral600;
  static const Color slate700 = WebPalette.neutral700;
  static const Color slate800 = WebPalette.neutral800;
  static const Color slate900 = WebPalette.neutral900;

  // Success & Emerald
  static const Color emerald50 = WebPalette.success50Xecfdf5;
  static const Color emerald100 = WebPalette.success100Xd1fae5;
  static const Color emerald200 = WebPalette.success200Xa7f3d0;
  static const Color emerald600 = WebPalette.success600X059669;
  static const Color emerald700 = WebPalette.success700X047857;
  static const Color emerald800 = WebPalette.success800X065f46;
  static const Color emerald = WebPalette.success500X10b981;
  static const Color successBg = WebPalette.success50Xecfdf5;
  static const Color successFg = WebPalette.success600X059669;

  // Warning & Amber
  static const Color warningBg = WebPalette.primary50;
  static const Color warningFg = WebPalette.warning600Xd97706;
  static const Color warningBorder = WebPalette.primary300Xfde68a;
  static const Color amber = WebPalette.warning500;

  // Error & Rose / Red
  static const Color errorBg = WebPalette.danger50Xfef2f2;
  static const Color errorFg = WebPalette.danger500;
  static const Color errorBorder = WebPalette.danger100Xfecaca;
  static const Color rose = WebPalette.danger400Xf43f5e;
  static const Color roseAccent = WebPalette.danger200Xfda4af;

  // Purple / Suspended / Info
  static const Color purpleBg = WebPalette.neutral100Xf5f3ff;
  static const Color purpleFg = Color(0xFF7C3AED);
  static const Color purpleBorder = WebPalette.info100Xddd6fe;

  // Common Surface Colors
  static const Color background = WebPalette.neutral50;
  static const Color surface = Colors.white;
  static const Color border = WebPalette.neutral200;
  static const Color textPrimary = WebPalette.neutral900;
  static const Color textSecondary = WebPalette.neutral500;
  static const Color textMuted = WebPalette.neutral400;
}
