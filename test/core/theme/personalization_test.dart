import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/core/theme/app_theme.dart';
import 'package:power_quality_analysis/core/theme/personalization.dart';
import 'package:power_quality_analysis/core/theme/text_scale.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('TextSizeLevel', () {
    test('5 mức, mặc định là Vừa = 1.0', () {
      expect(TextSizeLevel.factors.length, 5);
      expect(TextSizeLevel.factors[TextSizeLevel.defaultIndex], 1.0);
      expect(TextSizeLevel.labelKeys.length, 5);
    });

    test('nhân với cỡ chữ hệ điều hành và giới hạn 0.8–1.6', () {
      double eff(double sys, int lv) => TextSizeLevel.effectiveScale(systemScale: sys, level: lv);
      expect(eff(1.0, 1), 1.0);
      expect(eff(1.0, 3), closeTo(1.3, 1e-9));
      expect(eff(1.2, 2), closeTo(1.38, 1e-9));
      expect(eff(1.4, 4), 1.6); // 2.1 bị chặn
      expect(eff(0.5, 0), 0.8); // 0.45 bị nâng lên
      expect(eff(1.0, 99), 1.5); // mức ngoài khoảng được kẹp về mức cao nhất
      expect(eff(1.0, -3), 0.9);
    });
  });

  group('PersonalizationSettings', () {
    test('JSON khứ hồi và chịu được dữ liệu hỏng', () {
      const s = PersonalizationSettings(sizeLevel: 3, font: AppFont.inter);
      expect(PersonalizationSettings.fromJson(s.toJson()), s);
      expect(PersonalizationSettings.fromJson('rác'), PersonalizationSettings.defaults);
      expect(PersonalizationSettings.fromJson({'sizeLevel': 'x', 'font': 'không có'}), PersonalizationSettings.defaults);
      expect(PersonalizationSettings.fromJson({'sizeLevel': 40}).sizeLevel, 4);
    });
  });

  group('PersonalizationController', () {
    test('lưu theo từng người dùng và giữ sau khi đăng nhập lại', () async {
      final c = PersonalizationController.forTest();
      await c.bindUser('u1');
      await c.setSizeLevel(3);
      await c.setFont(AppFont.beVietnamPro);
      expect(c.settings, const PersonalizationSettings(sizeLevel: 3, font: AppFont.beVietnamPro));

      // Người khác đăng nhập trên cùng máy: bắt đầu từ mặc định, không thấy của u1.
      await c.bindUser('u2');
      expect(c.settings, PersonalizationSettings.defaults);
      await c.setFont(AppFont.notoSerif);

      // u1 quay lại (cả khi app khởi động lại bằng bản điều khiển mới): lấy lại đúng của u1.
      await c.bindUser('u1');
      expect(c.settings, const PersonalizationSettings(sizeLevel: 3, font: AppFont.beVietnamPro));
      final fresh = PersonalizationController.forTest();
      await fresh.bindUser('u2');
      expect(fresh.settings, const PersonalizationSettings(font: AppFont.notoSerif));
    });

    test('đăng xuất (userId null) giữ cài đặt; init nạp người dùng gần nhất', () async {
      final c = PersonalizationController.forTest();
      await c.bindUser('u1');
      await c.setSizeLevel(4);
      await c.bindUser(null);
      expect(c.settings.sizeLevel, 4);

      final cold = PersonalizationController.forTest();
      await cold.init();
      expect(cold.settings.sizeLevel, 4);
      expect(cold.userId, 'u1');
    });

    test('đổi áp dụng ngay (thông báo người nghe) và đặt lại xoá bản lưu', () async {
      final c = PersonalizationController.forTest();
      await c.bindUser('u1');
      var notified = 0;
      c.addListener(() => notified++);
      await c.setSizeLevel(2);
      expect(notified, 1);
      await c.setSizeLevel(2); // không đổi thì không thông báo
      expect(notified, 1);
      await c.reset();
      expect(c.settings.isDefault, isTrue);
      expect(notified, 2);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('personalization.v1.u1'), isNull);

      final again = PersonalizationController.forTest();
      await again.bindUser('u1');
      expect(again.settings.isDefault, isTrue);
    });

    test('chưa có userId thì vẫn áp dụng nhưng không lưu', () async {
      final c = PersonalizationController.forTest();
      await c.setSizeLevel(3);
      expect(c.settings.sizeLevel, 3);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getKeys(), isEmpty);
    });
  });

  group('Áp dụng vào app', () {
    test('theme dùng đúng họ font đã chọn (kể cả menu)', () {
      for (final f in AppFont.values) {
        final t = buildAppTheme(font: f);
        // "Theo công ty" (mặc định): font công ty đặt trên web, mặc định web là Be Vietnam Pro.
        final want = f.family ?? 'BeVietnamPro';
        expect(t.textTheme.bodyMedium?.fontFamily, want, reason: f.id);
        expect(t.popupMenuTheme.textStyle?.fontFamily, want, reason: f.id);
      }
      expect(AppFont.system.family, isNull);
      expect(AppFont.device.family, 'Roboto');
    });

    test('mọi font đóng gói đều khai báo trong pubspec và có tệp .ttf', () {
      final pubspec = File('pubspec.yaml').readAsStringSync();
      for (final f in AppFont.values.where((f) => f.family != null && f != AppFont.device)) {
        expect(pubspec, contains('family: ${f.family}'), reason: f.id);
        final regular = File('assets/fonts/${f.family}-Regular.ttf');
        expect(regular.existsSync(), isTrue, reason: f.id);
        expect(pubspec, contains('assets/fonts/${f.family}-Regular.ttf'));
      }
    });

    testWidgets('PersonalTextScale nhân với cỡ chữ hệ điều hành và giới hạn', (tester) async {
      Future<double> scaleFor({required double os, required int level}) async {
        double? got;
        await tester.pumpWidget(MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(os)),
          child: PersonalTextScale(
            level: level,
            child: Builder(builder: (context) {
              got = MediaQuery.textScalerOf(context).scale(10) / 10;
              return const SizedBox();
            }),
          ),
        ));
        return got!;
      }

      expect(await scaleFor(os: 1.0, level: 1), closeTo(1.0, 1e-9));
      expect(await scaleFor(os: 1.0, level: 3), closeTo(1.3, 1e-9));
      expect(await scaleFor(os: 1.2, level: 3), closeTo(1.56, 1e-9));
      expect(await scaleFor(os: 2.0, level: 4), closeTo(1.6, 1e-9));
    });

    testWidgets('chữ trong MaterialApp lấy font + cỡ chữ từ cá nhân hoá', (tester) async {
      Widget app(PersonalizationSettings s) => MaterialApp(
            theme: buildAppTheme(font: s.font),
            builder: (context, child) => PersonalTextScale(level: s.sizeLevel, child: child!),
            home: const Scaffold(body: Text('Đơn nghỉ phép', key: Key('t'))),
          );

      await tester.pumpWidget(app(const PersonalizationSettings(sizeLevel: 4, font: AppFont.notoSerif)));
      final ctx = tester.element(find.byKey(const Key('t')));
      expect(DefaultTextStyle.of(ctx).style.fontFamily, 'NotoSerif');
      expect(MediaQuery.textScalerOf(ctx).scale(10), closeTo(15, 1e-9));
      final box = tester.getSize(find.byKey(const Key('t')));

      await tester.pumpWidget(app(PersonalizationSettings.defaults));
      await tester.pumpAndSettle();
      final ctx2 = tester.element(find.byKey(const Key('t')));
      expect(MediaQuery.textScalerOf(ctx2).scale(10), closeTo(10, 1e-9));
      expect(tester.getSize(find.byKey(const Key('t'))).height, lessThan(box.height));
    });
  });

  group('Bố cục theo cỡ chữ', () {
    Future<(double, double, double)> measure(WidgetTester tester, double scale) async {
      late (double, double, double) r;
      await tester.pumpWidget(MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(scale)),
        child: Builder(builder: (context) {
          r = (textScaleOf(context), scaledExtent(context, 40), scaledAspectRatio(context, 2.0));
          return const SizedBox();
        }),
      ));
      return r;
    }

    testWidgets('giữ nguyên ở cỡ thường và nhỏ, nở theo cỡ chữ khi chữ to', (tester) async {
      expect(await measure(tester, 1.0), (1.0, 40.0, 2.0));
      expect(await measure(tester, 0.9), (1.0, 40.0, 2.0));
      final big = await measure(tester, 1.6);
      expect(big.$1, closeTo(1.6, 1e-9));
      expect(big.$2, closeTo(64, 1e-9));
      expect(big.$3, closeTo(1.25, 1e-9));
    });
  });
}
