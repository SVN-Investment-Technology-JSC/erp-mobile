// web_theme_codemod: bỏ qua tệp (test so đúng mã màu gốc và màu công ty).
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/core/theme/app_theme.dart';
import 'package:power_quality_analysis/core/theme/personalization.dart';
import 'package:power_quality_analysis/core/theme/web_theme/ep_color.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_text_scaler.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_theme_controller.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_theme_data.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_theme_defaults.g.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_theme_refresh.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Cấu hình công ty giả: lấy mặc định web rồi đổi vài mục như quản trị đổi ở trang Giao diện.
Map<String, dynamic> tenantNative({String? accent, double? body, String? font}) {
  final json = jsonDecode(kWebThemeDefaultsJson) as Map<String, dynamic>;
  final overridden = <String>[];
  if (accent != null) {
    final primary = (json['families'] as Map)['primary'] as Map;
    primary['overridden'] = true;
    primary['base'] = accent;
    (primary['ramp'] as Map)['500'] = accent;
    (primary['ramp'] as Map)['600'] = '#123456';
    overridden.add('accent');
  }
  if (body != null) {
    (json['fontSizes'] as Map)['body'] = body;
    overridden.add('fsBody');
  }
  if (font != null) {
    json['font'] = {'id': font, 'overridden': true};
    overridden.add('fontFamily');
  }
  json['overridden'] = overridden;
  return json;
}

void main() {
  tearDown(EpColorRuntime.reset);

  group('Mặc định của web', () {
    test('đọc được, đủ 6 họ màu, thang chữ 12/13/14/16/20, font Be Vietnam Pro', () {
      final d = WebThemeData.defaults;
      expect(d.families.length, EpFamily.values.length);
      expect([for (final k in ['caption', 'small', 'body', 'title', 'heading']) d.fontSize(k)], [12, 13, 14, 16, 20]);
      expect(d.mobileFontFamily, 'BeVietnamPro');
      expect(d.isDefault, isTrue);
      expect(d.overriddenRamps, isEmpty);
      expect(d.role('button').size, greaterThan(0));
    });

    test('cấu hình hỏng / thiếu mục thì lấy mục đó của mặc định, không ném lỗi', () {
      expect(WebThemeData.tryParse('rác'), isNull);
      final partial = WebThemeData.tryParse({'fontSizes': {'body': 16}})!;
      expect(partial.fontSize('body'), 16);
      expect(partial.fontSize('small'), 13);
      expect(partial.families[EpFamily.primary]![500], WebThemeData.defaults.families[EpFamily.primary]![500]);
    });
  });

  group('EpColor: màu cứng đi theo họ màu công ty đổi', () {
    const brand = EpColor(0xFFEAB308, EpFamily.primary, 600);
    const translucent = EpColor(0x33EAB308, EpFamily.primary, 600);
    const slate = EpColor(0xFF64748B, EpFamily.neutral, 500);

    test('mặc định vẽ đúng màu gốc', () {
      expect(brand.toARGB32(), 0xFFEAB308);
      expect(slate.toARGB32(), 0xFF64748B);
    });

    test('công ty đổi màu chủ đạo: chỉ họ đó đổi, giữ độ trong suốt; về mặc định thì trở lại', () {
      final data = WebThemeData.tryParse(tenantNative(accent: '#ff0000'))!;
      EpColorRuntime.apply(data.overriddenRamps);
      expect(brand.toARGB32(), 0xFF123456);
      expect(translucent.toARGB32(), 0x33123456);
      expect(slate.toARGB32(), 0xFF64748B, reason: 'tông xám chưa đổi');
      EpColorRuntime.reset();
      expect(brand.toARGB32(), 0xFFEAB308);
    });

    test('so sánh và băm ổn định khi cấu hình đổi (dùng làm khoá được)', () {
      final before = brand.hashCode;
      EpColorRuntime.apply(WebThemeData.tryParse(tenantNative(accent: '#ff0000'))!.overriddenRamps);
      expect(brand.hashCode, before);
      expect(brand, const EpColor(0xFFEAB308, EpFamily.primary, 600));
    });
  });

  group('Thang chữ công ty', () {
    test('không đổi thì cỡ chữ giữ nguyên', () {
      expect(WebFontScale.of(WebThemeData.defaults).isIdentity, isTrue);
    });

    test('chữ nội dung 14 → 16: cỡ 14 thành 16, cỡ giữa hai mốc nội suy, đổi ngược ra đúng cỡ', () {
      final scale = WebFontScale.of(WebThemeData.tryParse(tenantNative(body: 16))!);
      expect(scale.map(14), 16);
      expect(scale.map(13), 13);
      expect(scale.map(15), closeTo(16, 0.001));
      expect(scale.map(13.5), closeTo(14.5, 0.001));
      expect(scale.unmap(scale.map(13.5)), closeTo(13.5, 0.001));
      const personal = TextScaler.linear(1.15);
      expect(WebTextScaler(personal, scale).scale(14), closeTo(16 * 1.15, 0.001));
    });
  });

  group('Theme dựng từ cấu hình web', () {
    test('font: "Theo công ty" lấy font web; người dùng chọn font riêng thì theo người dùng', () {
      final web = WebThemeData.tryParse(tenantNative(font: 'inter'))!;
      expect(buildAppTheme(web: web).textTheme.bodyMedium?.fontFamily, 'Inter');
      expect(buildAppTheme(font: AppFont.notoSerif, web: web).textTheme.bodyMedium?.fontFamily, 'NotoSerif');
      expect(buildAppTheme().textTheme.bodyMedium?.fontFamily, 'BeVietnamPro');
    });

    test('tiêu đề thanh trên không đặt titleTextStyle ở theme (để AppBar áp foregroundColor từng thanh); cỡ / đậm theo vai page-title', () {
      final t = buildAppTheme();
      final role = WebThemeData.defaults.role('page-title');
      expect(t.appBarTheme.titleTextStyle, isNull);
      expect(t.textTheme.titleLarge?.fontWeight, role.weight);
      expect(t.textTheme.titleLarge?.fontFamily, 'BeVietnamPro');
    });

    testWidgets('tiêu đề thanh trên có màu theo thanh: nền sáng chữ tối, nền tối (foregroundColor trắng) chữ trắng — không bao giờ màu mặc định', (tester) async {
      Color? titleColor() => tester.widget<RichText>(find.descendant(of: find.byType(AppBar), matching: find.byType(RichText)).first).text.style?.color;
      await tester.pumpWidget(MaterialApp(theme: buildAppTheme(), home: Scaffold(appBar: AppBar(backgroundColor: Colors.white, title: const Text('Sáng')))));
      expect(titleColor(), buildAppTheme().colorScheme.onSurface);
      await tester.pumpWidget(MaterialApp(theme: buildAppTheme(), home: Scaffold(appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white, title: const Text('Tối')))));
      expect(titleColor(), Colors.white);
      await tester.pumpWidget(MaterialApp(theme: buildAppTheme(), home: Scaffold(appBar: AppBar(backgroundColor: Colors.white, foregroundColor: Colors.black87, title: const Text('Có cỡ', style: TextStyle(fontSize: 16))))));
      expect(titleColor(), Colors.black87, reason: 'Text có style riêng không màu vẫn nhận màu của thanh');
    });

    test('nền trang, nền thẻ, đường kẻ theo token web', () {
      final t = buildAppTheme();
      final d = WebThemeData.defaults;
      expect(t.scaffoldBackgroundColor, d.colors['bg']);
      expect(t.colorScheme.surface, d.colors['surface']);
      expect(t.dividerTheme.color, d.colors['border']);
    });

    test('màu chủ đạo mặc định như web: vàng #ffc90a, chữ trên nó tối #18181b; nút chính vàng chữ đậm tối, nút chữ xanh liên kết', () {
      final t = buildAppTheme();
      expect(t.colorScheme.primary.toARGB32(), 0xFFFFC90A);
      expect(t.colorScheme.onPrimary.toARGB32(), 0xFF18181B);
      final filled = t.filledButtonTheme.style!;
      expect(filled.backgroundColor!.resolve({})!.toARGB32(), 0xFFFFC90A);
      expect(filled.foregroundColor!.resolve({})!.toARGB32(), 0xFF18181B, reason: 'không bao giờ chữ trắng trên nền vàng');
      expect(filled.backgroundColor!.resolve({WidgetState.pressed})!.toARGB32(), 0xFFFFD747, reason: 'bấm: bậc 400');
      expect(filled.textStyle!.resolve({})!.fontWeight, FontWeight.w700);
      expect(t.elevatedButtonTheme.style!.backgroundColor!.resolve({})!.toARGB32(), 0xFFFFC90A);
      expect(t.floatingActionButtonTheme.backgroundColor!.toARGB32(), 0xFFFFC90A);
      expect(t.floatingActionButtonTheme.foregroundColor!.toARGB32(), 0xFF18181B);
      expect(t.textButtonTheme.style!.foregroundColor!.resolve({})!.toARGB32(), 0xFF1B47A9, reason: '--ept-link');
      expect(t.tabBarTheme.indicatorColor!.toARGB32(), 0xFFFFC90A);
      expect(t.tabBarTheme.labelColor!.toARGB32(), 0xFF18181B);
      expect(t.checkboxTheme.checkColor!.resolve({WidgetState.selected})!.toARGB32(), 0xFF18181B);
    });

    test('công ty đổi màu chủ đạo trên web: theme đổi theo, chữ trên nó là màu tương phản của họ màu đó', () {
      final web = WebThemeData.tryParse(tenantNative(accent: '#0f3d7a'))!;
      final primary = web.families[EpFamily.primary]!;
      final t = buildAppTheme(web: web);
      expect(t.colorScheme.primary.toARGB32(), 0xFF0F3D7A);
      expect(t.colorScheme.onPrimary, primary.onBase);
      expect(t.filledButtonTheme.style!.backgroundColor!.resolve({})!.toARGB32(), 0xFF0F3D7A);
      expect(t.progressIndicatorTheme.color!.toARGB32(), 0xFF123456, reason: 'vòng xoay dùng bậc 600 của công ty');
    });

    test('màu chữ tương phản tính như contrastOn của web khi máy chủ không gửi', () {
      expect(webContrastOn(const Color(0xFFFFC90A)).toARGB32(), 0xFF18181B);
      expect(webContrastOn(const Color(0xFF8ECEFF)).toARGB32(), 0xFF18181B);
      expect(webContrastOn(const Color(0xFF004F8B)).toARGB32(), 0xFFFFFFFF);
      expect(webContrastOn(const Color(0xFF2563EB)).toARGB32(), 0xFFFFFFFF);
    });
  });

  group('Máy chủ chưa có `native`: dựng từ biến CSS của web (`css.vars`)', () {
    // Như công ty savina trên web: màu chủ đạo xanh nhạt #8eceff, thông tin #004f8b, nền #eef6fb, tông xám gray, bảng cam.
    Map<String, String> ramp(String family, List<String> hex) => {
          for (var i = 0; i < kEpSteps.length; i++) '--ept-$family-${kEpSteps[i]}': hex[i],
        };
    final savinaVars = <String, String>{
      ...ramp('primary', ['#f3faff', '#e8f5ff', '#d1ebff', '#b9e1ff', '#a3d8ff', '#8eceff', '#7db5e0', '#6794b7', '#50738f', '#395266', '#22313d']),
      '--ept-primary-contrast': '#18181b',
      ...ramp('info', ['#ebf1f6', '#d6e3ee', '#adc7dd', '#80a8c9', '#407bab', '#004f8b', '#00467a', '#003964', '#002d4e', '#002038', '#001321']),
      '--ept-info-contrast': '#ffffff',
      '--ept-link': '#003964',
      '--ept-accent': '#8eceff',
      '--color-amber-500': '#8eceff',
      ...ramp('neutral', ['#f9fafb', '#f3f4f6', '#e5e7eb', '#d1d5db', '#9ca3af', '#6b7280', '#4b5563', '#374151', '#1f2937', '#111827', '#030712']),
      '--ept-bg': '#eef6fb',
      '--ept-text-sub': '#0b77c8',
      '--ept-text-muted': '#0b77c8',
      '--ept-border': '#def4ff',
      '--ept-border-strong': '#ffffff',
      '--ep-th-color': '#8a310e',
      '--ep-row-hover': '#ffc094',
      '--ep-table-border': '#ee7721',
      '--fs-body': '16px',
      '--ept-role-button-size': '15px',
    };
    final savinaOverrides = <String, String>{
      'accent': '#8eceff',
      'info': '#004f8b',
      'neutralTone': 'gray',
      'bg': '#eef6fb',
      'textSub': '#0b77c8',
      'textMuted': '#0b77c8',
      'border': '#def4ff',
      'borderStrong': '#ffffff',
      'thColor': '#8a310e',
      'rowHover': '#ffc094',
      'tableBorder': '#ee7721',
      'fsBody': '16',
      'role_button_size': '15',
      'fontFamily': 'inter',
    };
    final body = <String, Object>{
      'overrides': savinaOverrides,
      'updatedAt': '2026-12-01T00:00:00.000Z',
      'css': {'vars': savinaVars, 'flags': <String>[], 'fonts': <String>[]},
    };

    test('họ màu có đủ biến là họ công ty đã đổi; màu nền, chữ, bảng, thang chữ, font lấy từ biến; vắng thì mặc định', () {
      final web = WebThemeData.tryParse(WebThemeData.nativeJsonOf(body))!;
      expect(web.isDefault, isFalse);
      final primary = web.families[EpFamily.primary]!;
      expect(primary.overridden, isTrue);
      expect(primary[500].toARGB32(), 0xFF8ECEFF);
      expect(primary.onBase.toARGB32(), 0xFF18181B);
      expect(web.families[EpFamily.info]!.overridden, isTrue);
      expect(web.families[EpFamily.neutral]!.overridden, isTrue);
      expect(web.families[EpFamily.success]!.overridden, isFalse, reason: 'không có biến: giữ mặc định');
      expect(web.families[EpFamily.success]![500], WebThemeData.defaults.families[EpFamily.success]![500]);
      expect(web.colors['bg']!.toARGB32(), 0xFFEEF6FB);
      expect(web.colors['textSub']!.toARGB32(), 0xFF0B77C8);
      expect(web.colors['link']!.toARGB32(), 0xFF003964);
      expect(web.colors['text'], WebThemeData.defaults.colors['text']);
      expect((web.table['thColor']! as Color).toARGB32(), 0xFF8A310E);
      expect((web.table['border']! as Color).toARGB32(), 0xFFEE7721);
      expect(web.table['thSize'], 12.0, reason: 'mặc định');
      expect(web.fontSize('body'), 16);
      expect(web.fontSize('small'), 13);
      expect(web.role('button').size, 15, reason: 'vai trò chỉnh riêng');
      expect(web.role('input').size, 16, reason: 'vai trò 14 theo mốc chữ nội dung 14 → 16');
      expect(web.role('label').size, 13, reason: 'vai trò 13 theo mốc chữ nhỏ (không đổi)');
      expect(web.role('page-title').weight, FontWeight.w700);
      expect(web.mobileFontFamily, 'Inter');

      final t = buildAppTheme(web: web);
      expect(t.colorScheme.primary.toARGB32(), 0xFF8ECEFF);
      expect(t.colorScheme.onPrimary.toARGB32(), 0xFF18181B);
      expect(t.scaffoldBackgroundColor.toARGB32(), 0xFFEEF6FB);
    });

    test('có `native` thì dùng `native`; không có cả hai thì null', () {
      final native = tenantNative(accent: '#ff0000');
      expect(WebThemeData.nativeJsonOf({...body, 'native': native}), same(native));
      expect(WebThemeData.nativeJsonOf({'overrides': {}}), isNull);
      expect(WebThemeData.nativeJsonOf('rác'), isNull);
    });

    test('công ty chưa đổi gì (vars rỗng) thì như mặc định', () {
      final web = WebThemeData.tryParse(WebThemeData.nativeJsonOf({'overrides': {}, 'css': {'vars': {}}}))!;
      expect(web.isDefault, isTrue);
      expect(web.overriddenRamps, isEmpty);
      expect(buildAppTheme(web: web).colorScheme.primary.toARGB32(), 0xFFFFC90A);
    });

    test('controller: máy chủ hiện tại (không có native) vẫn áp màu công ty và lưu lại', () async {
      SharedPreferences.setMockInitialValues({});
      final c = WebThemeController.forTest(fetcher: () async => body);
      await c.bindTenant('savina');
      expect(c.data.families[EpFamily.primary]!.overridden, isTrue);
      expect(EpColorRuntime.isOverridden(EpFamily.primary), isTrue);
      expect(const EpColor(0xFFFFC90A, EpFamily.primary, 500).toARGB32(), 0xFF8ECEFF, reason: 'màu cứng họ chủ đạo theo công ty');

      EpColorRuntime.reset();
      final reopened = WebThemeController.forTest(fetcher: () async => null);
      await reopened.init();
      expect(reopened.data.families[EpFamily.primary]![500].toARGB32(), 0xFF8ECEFF, reason: 'bản đã lưu');
    });
  });

  group('WebThemeController', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    test('lấy cấu hình công ty từ máy chủ, lưu lại; mở lại app dùng bản đã lưu; máy chủ cũ (không có native) giữ nguyên', () async {
      var body = <String, dynamic>{'overrides': {}, 'native': tenantNative(accent: '#ff0000')};
      final c = WebThemeController.forTest(fetcher: () async => body);
      await c.bindTenant('t1');
      expect(c.data.families[EpFamily.primary]!.overridden, isTrue);
      expect(EpColorRuntime.isOverridden(EpFamily.primary), isTrue);

      body = {'overrides': {}}; // máy chủ cũ
      await c.refresh(force: true);
      expect(c.data.families[EpFamily.primary]!.overridden, isTrue);

      EpColorRuntime.reset();
      final reopened = WebThemeController.forTest(fetcher: () async => null);
      await reopened.init();
      expect(reopened.data.families[EpFamily.primary]!.overridden, isTrue, reason: 'bản đã lưu của công ty t1');
      expect(EpColorRuntime.isOverridden(EpFamily.primary), isTrue);
    });

    test('đổi sang công ty khác thì dùng cấu hình công ty đó', () async {
      final bodies = {
        't1': {'native': tenantNative(accent: '#ff0000')},
        't2': {'native': tenantNative()},
      };
      late String current;
      final c = WebThemeController.forTest(fetcher: () async => bodies[current]);
      current = 't1';
      await c.bindTenant('t1');
      current = 't2';
      await c.bindTenant('t2');
      expect(c.data.isDefault, isTrue);
      expect(EpColorRuntime.isOverridden(EpFamily.primary), isFalse);
    });
  });

  testWidgets('đổi cấu hình lúc đang mở: hộp màu hằng vẽ lại màu mới, không dựng lại màn', (tester) async {
    const box = EpColor(0xFFEAB308, EpFamily.primary, 600);
    var builds = 0;
    await tester.pumpWidget(MaterialApp(
      home: StatefulBuilder(builder: (context, _) {
        builds++;
        return const Center(
          child: DecoratedBox(
            decoration: BoxDecoration(color: box),
            child: SizedBox(width: 40, height: 40),
          ),
        );
      }),
    ));
    expect(find.byType(DecoratedBox), paints..rect(color: const Color(0xFFEAB308)));
    final state = tester.state(find.byType(StatefulBuilder));

    EpColorRuntime.apply(WebThemeData.tryParse(tenantNative(accent: '#ff0000'))!.overriddenRamps);
    WebThemeRefresh.repaintAll();
    await tester.pump();
    expect(find.byType(DecoratedBox), paints..rect(color: const Color(0xFF123456)));
    expect(tester.state(find.byType(StatefulBuilder)), same(state), reason: 'giữ nguyên trạng thái màn');
    expect(builds, greaterThan(1));
  });
}
