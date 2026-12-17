import 'package:flutter/material.dart';

import 'personalization.dart';

/// Giao diện toàn app. Font lấy từ cá nhân hoá của người dùng (không đặt font riêng từng màn).
ThemeData buildAppTheme({AppFont font = AppFont.system}) {
  final family = font.family;
  return ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(
      seedColor: const Color(0xFF2563EB), // Professional Enterprise Blue
      primary: const Color(0xFF2563EB),
      secondary: const Color(0xFF10B981),
      surface: Colors.white,
      surfaceContainer: Colors.white,
      surfaceContainerLow: Colors.white,
      surfaceContainerHigh: Colors.white,
      surfaceContainerHighest: Colors.white,
      surfaceTint: Colors.transparent,
    ),
    fontFamily: family,
    scaffoldBackgroundColor: const Color(0xFFF8FAFC),
    popupMenuTheme: PopupMenuThemeData(
      color: Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 8,
      shadowColor: Colors.black.withValues(alpha: 0.12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: Color(0xFFE2E8F0)),
      ),
      textStyle: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w500,
        color: const Color(0xFF1E293B),
        fontFamily: family,
      ),
    ),
  );
}

/// Hệ số chữ cuối cùng: cỡ chữ hệ điều hành x mức người dùng chọn, giới hạn an toàn.
TextScaler personalTextScaler(TextScaler system, int level) => TextScaler.linear(
      TextSizeLevel.effectiveScale(systemScale: system.scale(100) / 100, level: level),
    );

/// Bọc `MaterialApp.builder`: áp cỡ chữ cá nhân vào mọi màn (kể cả hộp thoại/bottom sheet cùng Navigator).
class PersonalTextScale extends StatelessWidget {
  const PersonalTextScale({super.key, required this.level, required this.child});

  final int level;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    return MediaQuery(
      data: media.copyWith(textScaler: personalTextScaler(media.textScaler, level)),
      child: child,
    );
  }
}
