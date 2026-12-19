import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'personalization.dart';
import 'web_theme/ep_color.dart';
import 'web_theme/web_text_scaler.dart';
import 'web_theme/web_theme_data.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';

/// Giao diện toàn app, dựng từ cấu hình giao diện của công ty trên web ([web]; vắng thì là mặc định của web).
/// - Font: người dùng tự chọn ở Cá nhân hoá thì theo người dùng, còn lại theo font công ty đặt trên web.
/// - Màu nền trang, nền thẻ, chữ, đường kẻ, bảng: đúng token web (`--ept-bg`, `--ept-surface`, `--ept-text`...).
/// - Cỡ chữ vai trò (tiêu đề trang, nút, nhãn, tab, huy hiệu) lấy đúng cỡ web; thang chữ công ty áp ở [WebTextScaler].
ThemeData buildAppTheme({AppFont font = AppFont.system, WebThemeData? web}) {
  final w = web ?? WebThemeData.defaults;
  final family = font.family ?? w.mobileFontFamily;
  final scale = WebFontScale.of(w);

  // Cỡ viết trong theme còn bị [WebTextScaler] đổi thang một lần nữa: viết cỡ "ngược" để ra đúng cỡ web của vai trò.
  TextStyle role(String id, {Color? color}) {
    final r = w.role(id);
    return TextStyle(fontSize: scale.unmap(r.size), fontWeight: r.weight, color: color, fontFamily: family);
  }

  final text = w.color('text', const Color(0xFF18181B));
  final textSub = w.color('textSub', WebPalette.neutral600X4b5563);
  final bg = w.color('bg', WebPalette.neutral100Xf6f7f9);
  final surface = w.color('surface', Colors.white);
  final border = w.color('border', WebPalette.neutral100Xeef0f3);
  final borderStrong = w.color('borderStrong', WebPalette.neutral200Xe5e7eb);
  final info = w.families[EpFamily.info]!;

  final table = w.table;
  Color tableColor(String key, Color fallback) => table[key] is Color ? table[key]! as Color : fallback;
  double tableSize(String key, double fallback) => table[key] is double ? table[key]! as double : fallback;
  FontWeight tableWeight(String key) {
    final v = table[key];
    final n = v is double ? v.round() : 700;
    return FontWeight.values.firstWhere((fw) => fw.value == n, orElse: () => FontWeight.w700);
  }

  final buttonText = WidgetStatePropertyAll(role('button'));
  return ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(
      seedColor: WebPalette.info500, // Professional Enterprise Blue
      primary: WebPalette.info500,
      secondary: WebPalette.success500X10b981,
      surface: surface,
      onSurface: text,
      surfaceContainer: surface,
      surfaceContainerLow: surface,
      surfaceContainerHigh: surface,
      surfaceContainerHighest: surface,
      surfaceTint: Colors.transparent,
      outlineVariant: borderStrong,
    ),
    fontFamily: family,
    scaffoldBackgroundColor: bg,
    dividerTheme: DividerThemeData(color: border, space: 1, thickness: 1),
    appBarTheme: AppBarTheme(titleTextStyle: role('page-title', color: text)),
    tabBarTheme: TabBarThemeData(labelStyle: role('tab'), unselectedLabelStyle: role('tab')),
    chipTheme: ChipThemeData(labelStyle: role('badge')),
    elevatedButtonTheme: ElevatedButtonThemeData(style: ButtonStyle(textStyle: buttonText)),
    filledButtonTheme: FilledButtonThemeData(style: ButtonStyle(textStyle: buttonText)),
    outlinedButtonTheme: OutlinedButtonThemeData(style: ButtonStyle(textStyle: buttonText)),
    textButtonTheme: TextButtonThemeData(style: ButtonStyle(textStyle: buttonText)),
    inputDecorationTheme: InputDecorationTheme(
      labelStyle: role('label', color: textSub),
      floatingLabelStyle: role('label'),
    ),
    textSelectionTheme: TextSelectionThemeData(cursorColor: info[600]),
    iconTheme: IconThemeData(size: w.icon('xl')),
    dataTableTheme: DataTableThemeData(
      headingRowColor: WidgetStatePropertyAll(tableColor('thBg', WebPalette.neutral50)),
      headingTextStyle: TextStyle(
        fontSize: scale.unmap(tableSize('thSize', 12)),
        fontWeight: tableWeight('thWeight'),
        color: tableColor('thColor', WebPalette.neutral600),
        fontFamily: family,
      ),
      dataTextStyle: TextStyle(
        fontSize: scale.unmap(tableSize('tdSize', 13)),
        color: tableColor('tdColor', text),
        fontFamily: family,
      ),
      headingRowHeight: tableSize('thHeight', 40),
      dataRowMinHeight: tableSize('rowHeight', 44),
      dataRowMaxHeight: math.max(tableSize('rowHeight', 44), kMinInteractiveDimension),
      dividerThickness: 1,
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: surface,
      surfaceTintColor: Colors.transparent,
      elevation: 8,
      shadowColor: Colors.black.withValues(alpha: 0.12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: WebPalette.neutral200),
      ),
      textStyle: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w500,
        color: WebPalette.neutral800,
        fontFamily: family,
      ),
    ),
  );
}

/// Hệ số chữ cá nhân: cỡ chữ hệ điều hành x mức người dùng chọn, giới hạn an toàn.
TextScaler personalTextScaler(TextScaler system, int level) => TextScaler.linear(
      TextSizeLevel.effectiveScale(systemScale: system.scale(100) / 100, level: level),
    );

/// Bọc `MaterialApp.builder`: áp cỡ chữ vào mọi màn (kể cả hộp thoại/bottom sheet cùng Navigator):
/// thang chữ công ty trên web ([web], vd. chữ nội dung 14 → 16) rồi đến cỡ chữ cá nhân.
class PersonalTextScale extends StatelessWidget {
  const PersonalTextScale({super.key, required this.level, required this.child, this.web});

  final int level;
  final WebThemeData? web;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final personal = personalTextScaler(media.textScaler, level);
    final scale = WebFontScale.of(web ?? WebThemeData.defaults);
    return MediaQuery(
      data: media.copyWith(textScaler: scale.isIdentity ? personal : WebTextScaler(personal, scale)),
      child: child,
    );
  }
}
