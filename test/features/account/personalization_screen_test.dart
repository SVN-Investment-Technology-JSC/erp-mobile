import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/core/i18n/app_i18n.dart';
import 'package:power_quality_analysis/core/theme/app_theme.dart';
import 'package:power_quality_analysis/core/theme/personalization.dart';
import 'package:power_quality_analysis/features/account/presentation/screens/personalization_screen.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await AppI18n.instance.init();
  });
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<PersonalizationController> pump(WidgetTester tester, {Size size = const Size(390, 800), double os = 1.0}) async {
    final c = PersonalizationController.forTest();
    await c.bindUser('u1');
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: c,
      child: Consumer<PersonalizationController>(
        builder: (_, ctl, _) => MaterialApp(
          theme: buildAppTheme(font: ctl.settings.font),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(os)),
            child: PersonalTextScale(level: ctl.settings.sizeLevel, child: child!),
          ),
          home: const PersonalizationScreen(),
        ),
      ),
    ));
    await tester.pump();
    return c;
  }

  testWidgets('hiện xem trước, 5 mức cỡ chữ, các font và nút đặt lại', (tester) async {
    await pump(tester);
    expect(find.text('Cá nhân hoá'), findsOneWidget);
    expect(find.byKey(const Key('personal.preview.body')), findsOneWidget);
    expect(find.text('Vừa'), findsOneWidget);
    for (final f in AppFont.values) {
      expect(find.byKey(Key('personal.font.${f.id}')), findsOneWidget);
    }
    // Mặc định thì nút đặt lại bị khoá.
    expect(tester.widget<OutlinedButton>(find.byKey(const Key('personal.reset'))).onPressed, isNull);
  });

  testWidgets('đổi mức cỡ chữ: áp dụng ngay vào xem trước và lưu', (tester) async {
    final c = await pump(tester);
    final before = tester.getSize(find.byKey(const Key('personal.preview.body'))).height;

    final slider = tester.getRect(find.byKey(const Key('personal.size.slider')));
    // Chạm ngay mút phải của thanh trượt: mức cao nhất (Cực lớn).
    await tester.tapAt(Offset(slider.right - 14, slider.center.dy));
    await tester.pump();
    expect(c.settings.sizeLevel, 4);
    expect(find.text('Cực lớn'), findsOneWidget);
    final after = tester.getSize(find.byKey(const Key('personal.preview.body'))).height;
    expect(after, greaterThan(before));

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('personalization.v1.u1'), contains('"sizeLevel":4'));
  });

  testWidgets('chọn font: áp dụng vào theme và lưu; đặt lại về mặc định', (tester) async {
    final c = await pump(tester);
    await tester.tap(find.byKey(const Key('personal.font.noto_serif')));
    await tester.pump();
    await tester.pumpAndSettle(); // theme đổi có hoạt ảnh
    expect(c.settings.font, AppFont.notoSerif);
    final ctx = tester.element(find.byKey(const Key('personal.preview.body')));
    expect(DefaultTextStyle.of(ctx).style.fontFamily, 'NotoSerif');

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('personalization.v1.u1'), contains('noto_serif'));

    await tester.tap(find.byKey(const Key('personal.reset')));
    await tester.pump();
    expect(c.settings.isDefault, isTrue);
    expect(find.text('Vừa'), findsOneWidget);
    expect(prefs.getString('personalization.v1.u1'), isNull);
  });

  for (final os in [1.0, 1.6]) {
    testWidgets('không tràn bố cục ở màn nhỏ (320x640), cỡ hệ điều hành x$os, mức Cực lớn', (tester) async {
      final c = await pump(tester, size: const Size(320, 640), os: os);
      await c.setSizeLevel(4);
      await c.setFont(AppFont.beVietnamPro);
      await tester.pump();
      expect(tester.takeException(), isNull);
      await tester.drag(find.byType(ListView), const Offset(0, -600));
      await tester.pump();
      expect(tester.takeException(), isNull);
    });
  }
}
