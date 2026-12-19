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

    test('nền trang, nền thẻ, đường kẻ theo token web', () {
      final t = buildAppTheme();
      final d = WebThemeData.defaults;
      expect(t.scaffoldBackgroundColor, d.colors['bg']);
      expect(t.colorScheme.surface, d.colors['surface']);
      expect(t.dividerTheme.color, d.colors['border']);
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
