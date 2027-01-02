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
  final danger = w.families[EpFamily.danger]!;
  // Màu chủ đạo của CÔNG TY (họ `primary`, web: `--ept-primary-*`; mặc định vàng #ffc90a, công ty đổi thì theo công ty) và màu chữ
  // đọc được trên nền đó (`--ept-primary-contrast`). Như web: nút chính, mục đang chọn, vùng nhấn dùng màu này, chữ trên nó luôn là
  // màu tương phản (không bao giờ chữ trắng trên nền vàng). Liên kết, nút chữ vẫn là xanh thông tin (`--ept-link`).
  final brand = w.families[EpFamily.primary]!;
  final onBrand = brand.onBase;
  final link = w.color('link', info[700]);

  final table = w.table;
  Color tableColor(String key, Color fallback) => table[key] is Color ? table[key]! as Color : fallback;
  double tableSize(String key, double fallback) => table[key] is double ? table[key]! as double : fallback;
  FontWeight tableWeight(String key) {
    final v = table[key];
    final n = v is double ? v.round() : 700;
    return FontWeight.values.firstWhere((fw) => fw.value == n, orElse: () => FontWeight.w700);
  }

  final buttonText = WidgetStatePropertyAll(role('button'));
  final disabledFg = text.withValues(alpha: 0.38);
  // Nút chính của web: `bg-[#ffc90a] font-bold text-[#18181b] hover:bg-[#ffd84d]`.
  final brandButton = ButtonStyle(
    textStyle: WidgetStatePropertyAll(role('button').copyWith(fontWeight: FontWeight.w700)),
    backgroundColor: WidgetStateProperty.resolveWith((s) {
      if (s.contains(WidgetState.disabled)) return text.withValues(alpha: 0.12);
      if (s.contains(WidgetState.pressed) || s.contains(WidgetState.hovered)) return brand[400];
      return brand.base;
    }),
    foregroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.disabled) ? disabledFg : onBrand),
    iconColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.disabled) ? disabledFg : onBrand),
    overlayColor: WidgetStatePropertyAll(onBrand.withValues(alpha: 0.06)),
  );
  bool sel(Set<WidgetState> s) => s.contains(WidgetState.selected);
  bool active(Set<WidgetState> s) => sel(s) && !s.contains(WidgetState.disabled);
  return ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(
      seedColor: brand.base,
      primary: brand.base,
      onPrimary: onBrand,
      primaryContainer: brand[100],
      onPrimaryContainer: text,
      // Nền nhạt của mục đang chọn: như web `primary-100` với chữ đậm.
      secondaryContainer: brand[100],
      onSecondaryContainer: text,
      secondary: WebPalette.success500X10b981,
      tertiary: link,
      onTertiary: info.onBase,
      error: danger.base,
      surface: surface,
      onSurface: text,
      onSurfaceVariant: textSub,
      surfaceContainer: surface,
      surfaceContainerLow: surface,
      surfaceContainerHigh: surface,
      surfaceContainerHighest: surface,
      surfaceTint: Colors.transparent,
      outline: borderStrong,
      outlineVariant: borderStrong,
    ),
    fontFamily: family,
    scaffoldBackgroundColor: bg,
    dividerTheme: DividerThemeData(color: border, space: 1, thickness: 1),
    // Tiêu đề thanh trên: cỡ / đậm / font theo vai `page-title` đặt vào `textTheme.titleLarge` (kiểu mặc định của tiêu đề AppBar), KHÔNG
    // đặt `appBarTheme.titleTextStyle`: AppBar chỉ áp `foregroundColor` của từng thanh lên kiểu mặc định
    // (`defaults.titleTextStyle?.copyWith(color: foregroundColor)`); `titleTextStyle` của theme không có màu thì chữ rơi về màu mặc định
    // của engine (trắng) → trắng trên nền sáng (hồi quy 20/12). Nay thanh sáng chữ tối, thanh tối (foregroundColor trắng) chữ trắng.
    textTheme: TextTheme(titleLarge: role('page-title')),
    // Tab đang chọn: chữ màu chữ chính, gạch chân màu chủ đạo.
    tabBarTheme: TabBarThemeData(
      labelStyle: role('tab'),
      unselectedLabelStyle: role('tab'),
      labelColor: text,
      unselectedLabelColor: textSub,
      indicatorColor: brand.base,
    ),
    // Chip/nút lọc đang chọn: web `border-[#ffc90a] bg-[#ffc90a] text-[#18181b]`.
    chipTheme: ChipThemeData(
      labelStyle: role('badge').copyWith(color: WidgetStateColor.resolveWith((s) => sel(s) ? onBrand : text)),
      selectedColor: brand.base,
      secondarySelectedColor: brand.base,
      checkmarkColor: onBrand,
      side: WidgetStateBorderSide.resolveWith((s) => BorderSide(color: sel(s) ? brand.base : borderStrong)),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        textStyle: buttonText,
        backgroundColor: WidgetStateProperty.resolveWith((s) => sel(s) ? brand.base : surface),
        foregroundColor: WidgetStateProperty.resolveWith((s) => sel(s) ? onBrand : text),
        iconColor: WidgetStateProperty.resolveWith((s) => sel(s) ? onBrand : textSub),
        side: WidgetStateProperty.resolveWith((s) => BorderSide(color: sel(s) ? brand.base : borderStrong)),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(style: brandButton),
    filledButtonTheme: FilledButtonThemeData(style: brandButton),
    // Nút viền của web: nền trắng, viền xám, chữ màu chữ chính.
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: ButtonStyle(
        textStyle: buttonText,
        foregroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.disabled) ? disabledFg : text),
        iconColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.disabled) ? disabledFg : textSub),
        side: WidgetStatePropertyAll(BorderSide(color: borderStrong)),
      ),
    ),
    // Nút chữ = liên kết của web (`--ept-link`, xanh thông tin): đọc rõ trên nền trắng, khác nút chính.
    textButtonTheme: TextButtonThemeData(
      style: ButtonStyle(
        textStyle: buttonText,
        foregroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.disabled) ? disabledFg : link),
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: brand.base,
      foregroundColor: onBrand,
      hoverColor: brand[400],
      splashColor: onBrand.withValues(alpha: 0.12),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: surface,
      surfaceTintColor: Colors.transparent,
      indicatorColor: brand.base,
      iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(color: sel(s) ? onBrand : textSub)),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => role('nav-item', color: sel(s) ? text : textSub).copyWith(fontWeight: sel(s) ? FontWeight.w700 : null),
      ),
    ),
    bottomNavigationBarTheme: BottomNavigationBarThemeData(
      backgroundColor: surface,
      selectedItemColor: text,
      unselectedItemColor: textSub,
    ),
    navigationRailTheme: NavigationRailThemeData(
      indicatorColor: brand.base,
      selectedIconTheme: IconThemeData(color: onBrand),
      selectedLabelTextStyle: role('nav-item', color: text),
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith((s) => active(s) ? brand.base : null),
      checkColor: WidgetStatePropertyAll(onBrand),
    ),
    // Vòng tròn mảnh màu chủ đạo nhạt khó thấy trên nền trắng: dùng bậc 600.
    radioTheme: RadioThemeData(
      fillColor: WidgetStateProperty.resolveWith((s) => active(s) ? brand[600] : null),
    ),
    switchTheme: SwitchThemeData(
      trackColor: WidgetStateProperty.resolveWith((s) => active(s) ? brand.base : null),
      thumbColor: WidgetStateProperty.resolveWith((s) => active(s) ? onBrand : null),
      trackOutlineColor: WidgetStateProperty.resolveWith((s) => active(s) ? brand.base : null),
    ),
    // Vòng xoay / thanh tiến độ trên nền trắng: bậc 600 cho rõ.
    progressIndicatorTheme: ProgressIndicatorThemeData(color: brand[600], linearTrackColor: brand[100]),
    sliderTheme: SliderThemeData(activeTrackColor: brand.base, thumbColor: brand[600], inactiveTrackColor: brand[100]),
    listTileTheme: ListTileThemeData(selectedColor: text, selectedTileColor: brand[50]),
    // Ô nhập đang gõ: viền màu chủ đạo (web `focus-within:border-[#ffc90a]`, Material lấy `colorScheme.primary`); nhãn nổi giữ
    // màu chữ chính để đọc được (không tô màu chủ đạo lên chữ).
    inputDecorationTheme: InputDecorationTheme(
      labelStyle: role('label', color: textSub),
      floatingLabelStyle: WidgetStateTextStyle.resolveWith(
        (s) => role('label', color: s.contains(WidgetState.error) ? danger.base : text),
      ),
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: info[600],
      selectionColor: brand.base.withValues(alpha: 0.4),
      selectionHandleColor: brand[600],
    ),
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
