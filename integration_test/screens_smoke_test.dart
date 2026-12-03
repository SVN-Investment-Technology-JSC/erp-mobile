import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:power_quality_analysis/main.dart' as app;

/// Smoke test trên giả lập: mở app (dùng phiên đăng nhập sẵn), đi qua các màn chính, chụp ảnh và bắt lỗi render.
/// Ảnh lưu vào thư mục `SHOT_DIR` (--dart-define=SHOT_DIR=/abs/path).
const _shotDir = String.fromEnvironment('SHOT_DIR', defaultValue: '/tmp');

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  Future<void> settle(WidgetTester t, {int seconds = 4}) async {
    for (var i = 0; i < seconds * 4; i++) {
      await t.pump(const Duration(milliseconds: 250));
    }
  }

  Future<void> shot(WidgetTester t, String name) async {
    await settle(t, seconds: 1);
    try {
      final bytes = await binding.takeScreenshot(name);
      await File('$_shotDir/$name.png').writeAsBytes(bytes);
    } catch (e) {
      debugPrint('SHOT_FAIL $name: $e');
    }
    final err = t.takeException();
    debugPrint('SCREEN $name exception=${err ?? "none"}');
    expect(err, isNull, reason: 'màn $name phát sinh lỗi');
  }

  Future<bool> tapText(WidgetTester t, String text, {int index = 0}) async {
    final f = find.text(text);
    if (f.evaluate().isEmpty) {
      debugPrint('TAP_MISS "$text"');
      return false;
    }
    await t.tap(f.at(index));
    await settle(t);
    return true;
  }

  Future<void> back(WidgetTester t) async {
    for (final f in [
      find.byTooltip('Back'),
      find.byIcon(Icons.arrow_back_ios_new_rounded),
      find.byIcon(Icons.arrow_back_rounded),
      find.byIcon(Icons.arrow_back),
      find.byIcon(Icons.chevron_left),
    ]) {
      if (f.evaluate().isNotEmpty) {
        await t.tap(f.first);
        await settle(t, seconds: 2);
        return;
      }
    }
    final nav = t.state<NavigatorState>(find.byType(Navigator).first);
    await nav.maybePop();
    await settle(t, seconds: 2);
  }

  Future<void> scrollTo(WidgetTester t, String text) async {
    final f = find.text(text);
    for (var i = 0; i < 8 && f.evaluate().isEmpty; i++) {
      await t.drag(find.byType(Scrollable).first, const Offset(0, -500));
      await t.pump(const Duration(milliseconds: 300));
    }
    if (f.evaluate().isNotEmpty) {
      await t.ensureVisible(f.first);
      await t.pump(const Duration(milliseconds: 300));
    }
  }

  Future<void> openModule(WidgetTester t, String label, String shotName) async {
    await tapText(t, 'Phân hệ');
    await scrollTo(t, label);
    if (!await tapText(t, label)) return;
    await settle(t, seconds: 4);
    await shot(t, shotName);
    await back(t);
  }

  testWidgets('đi qua các màn chính', (t) async {
    await binding.convertFlutterSurfaceToImage();
    app.main();
    await settle(t, seconds: 8);
    await shot(t, '01_home');

    await tapText(t, 'Mạng nội bộ');
    await shot(t, '03_social');

    await tapText(t, 'Trang chủ');
    final fab = find.byIcon(Icons.chat_bubble_outline_rounded);
    if (fab.evaluate().isNotEmpty) {
      await t.tap(fab.first);
      await settle(t, seconds: 5);
      await shot(t, '06_chat_internal');
      final tiles = find.byType(ListTile);
      if (tiles.evaluate().isNotEmpty) {
        await t.tap(tiles.first);
        await settle(t, seconds: 5);
        await shot(t, '06b_chat_thread');
        await back(t);
      }
      if (await tapText(t, 'Công việc')) {
        await shot(t, '07_chat_work');
        await t.drag(find.byType(Scrollable).last, const Offset(0, -3000));
        await settle(t, seconds: 3);
        await shot(t, '08_chat_work_scrolled');
        final cards = find.byType(InkWell);
        if (cards.evaluate().length > 6) {
          await t.tap(cards.at(6));
          await settle(t, seconds: 5);
          await shot(t, '09_work_thread');
          await back(t);
        }
      }
      await back(t);
    } else {
      debugPrint('TAP_MISS chat fab');
    }

    for (final m in const [
      ['Công việc của tôi', '10_my_tasks'],
      ['Dự án', '11_projects'],
      ['Tài liệu', '12_documents'],
      ['Bàn làm việc', '13_desk'],
      ['Bảng công của tôi', '14_my_timesheet'],
    ]) {
      await openModule(t, m[0], m[1]);
    }

    await tapText(t, 'Chấm công');
    await shot(t, '04_attendance');
    await tapText(t, 'Sổ chấm công');
    await shot(t, '04b_attendance_log');
    await back(t);

    await tapText(t, 'Tài khoản');
    await shot(t, '05_account');
  });
}
