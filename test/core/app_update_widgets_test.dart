import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/core/app_update/app_update_checker.dart';
import 'package:power_quality_analysis/core/app_update/app_update_logic.dart';
import 'package:power_quality_analysis/core/app_update/app_update_widgets.dart';
import 'package:power_quality_analysis/core/i18n/app_i18n.dart';

import 'app_update_test.dart' show FakeConfig, FakeLauncher, FakeStore, playUrl;
import 'package:lucide_icons_flutter/lucide_icons.dart';

const _longNotes = 'Cải thiện hiệu năng và tốc độ tải dữ liệu trên toàn ứng dụng. Tối ưu giao diện và trải nghiệm người dùng '
    'trên các phân hệ quản trị doanh nghiệp. Sửa lỗi chấm công, lịch, chat, họp trực tuyến và nhiều cải tiến nhỏ khác.';

AppUpdateController _controller({FakeConfig? config, FakeLauncher? launcher}) => AppUpdateController(
      platform: AppUpdatePlatform.android,
      store: FakeStore(),
      config: config ?? FakeConfig(const AppReleaseChannel(latestVersion: '1.4.1', latestBuild: 32)),
      launcher: launcher ?? FakeLauncher(),
      currentBuild: () async => const AppBuild('1.4.0', 31),
      fallbackStoreUrl: playUrl,
    );

const _optional = UpdateOffer(target: AppBuild('1.4.1', 32), required: false, storeUrl: playUrl, releaseNotes: _longNotes);
const _required = UpdateOffer(target: AppBuild('1.5.0', 40), required: true, storeUrl: playUrl, releaseNotes: _longNotes);

Future<void> _pump(WidgetTester tester, Widget child, double width) async {
  tester.view.physicalSize = Size(width, 780);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(home: Scaffold(body: child)));
  await tester.pump();
}

Widget _host(AppUpdateController c, {ValueListenable<bool>? callBusy}) => AppUpdateHost(
      controller: c,
      callBusy: callBusy,
      child: const Center(child: Text('app-content')),
    );

void main() {
  setUpAll(() async => AppI18n.instance.init());

  const widths = [320.0, 360.0, 412.0, 600.0];

  for (final w in widths) {
    testWidgets('Banner "Có bản 1.4.1" + Để sau/Cập nhật, ghi chú thu gọn — ${w.toInt()}px không tràn', (tester) async {
      final launcher = FakeLauncher();
      final c = _controller(launcher: launcher)..debugSetOffer(_optional, current: const AppBuild('1.4.0', 31));
      await _pump(tester, _host(c), w);
      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('app_update.banner')), findsOneWidget);
      expect(find.text('Có bản 1.4.1'), findsOneWidget);
      expect(find.text('Để sau'), findsOneWidget);
      expect(find.text('Cập nhật'), findsOneWidget);
      // Ghi chú dài: mặc định 2 dòng, có "Xem thêm" → mở rộng → "Thu gọn".
      expect(find.text('Xem thêm'), findsOneWidget);
      await tester.tap(find.byKey(const Key('app_update.notes.toggle')));
      await tester.pump();
      expect(find.text('Thu gọn'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byKey(const Key('app_update.banner.update')));
      await tester.pump();
      expect(launcher.opened, [playUrl]);
      await tester.tap(find.byKey(const Key('app_update.banner.later')));
      await tester.pump();
      expect(find.byKey(const Key('app_update.banner')), findsNothing);
    });

    testWidgets('Màn chặn "Cần cập nhật" chỉ có nút Cập nhật — ${w.toInt()}px không tràn', (tester) async {
      final c = _controller()..debugSetOffer(_required, current: const AppBuild('1.4.0', 31));
      await _pump(tester, _host(c), w);
      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('app_update.blocking')), findsOneWidget);
      expect(find.text('Cần cập nhật'), findsOneWidget);
      expect(find.byKey(const Key('app_update.blocking.update')), findsOneWidget);
      expect(find.text('Để sau'), findsNothing);
      // Giải thích nằm sau nút "?".
      expect(find.text('app_update.required_help'.tr()), findsNothing);
      await tester.tap(find.byKey(const Key('app_update.help')));
      await tester.pump();
      expect(find.text('app_update.required_help'.tr()), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Dòng Phiên bản + trạng thái + nút Kiểm tra cập nhật — ${w.toInt()}px', (tester) async {
      final c = _controller()..debugSetPhase(AppUpdatePhase.idle, current: const AppBuild('1.4.0', 31));
      await _pump(tester, Padding(padding: const EdgeInsets.all(16), child: AppUpdateVersionTile(controller: c)), w);
      expect(tester.takeException(), isNull);
      expect(find.text('SVN ERP 1.4.0 (31)'), findsOneWidget);
      expect(find.text('Kiểm tra cập nhật'), findsOneWidget);
      for (final phase in AppUpdatePhase.values) {
        if (phase == AppUpdatePhase.available || phase == AppUpdatePhase.required) {
          c.debugSetOffer(phase == AppUpdatePhase.required ? _required : _optional, phase: phase);
        } else {
          c.debugSetOffer(null, phase: phase, banner: false);
        }
        await tester.pump();
        expect(tester.takeException(), isNull, reason: '$phase ở ${w}px');
      }
    });
  }

  testWidgets('Đang có cuộc gọi: màn chặn chờ, cuộc gọi kết thúc mới hiện', (tester) async {
    final busy = ValueNotifier<bool>(true);
    final c = _controller()..debugSetOffer(_required, current: const AppBuild('1.4.0', 31));
    await _pump(tester, _host(c, callBusy: busy), 360);
    expect(find.byKey(const Key('app_update.blocking')), findsNothing);
    expect(find.text('app-content'), findsOneWidget);
    busy.value = false;
    await tester.pump();
    expect(find.byKey(const Key('app_update.blocking')), findsOneWidget);
  });

  testWidgets('Android tải nền xong: thẻ "Đã tải xong bản mới" + Khởi động lại (không cần ScaffoldMessenger)', (tester) async {
    final c = _controller()..debugSetOffer(_optional, current: const AppBuild('1.4.0', 31));
    c.debugSetDownload(AppUpdateDownload.downloaded);
    tester.view.physicalSize = const Size(320, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    // Không có Scaffold/ScaffoldMessenger riêng: thẻ vẫn hiện.
    await tester.pumpWidget(MaterialApp(builder: (context, child) => _host(c), home: const SizedBox()));
    await tester.pump();
    expect(find.text('Đã tải xong bản mới'), findsOneWidget);
    expect(find.byKey(const Key('app_update.banner.restart')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Nút Kiểm tra cập nhật chạy ngay: Đang kiểm tra… → Có bản 1.4.1 + Cập nhật; lỗi mạng → Thử lại', (tester) async {
    final config = FakeConfig(const AppReleaseChannel(latestVersion: '1.4.1', latestBuild: 32));
    final c = _controller(config: config);
    await c.loadCurrent();
    await _pump(tester, AppUpdateVersionTile(controller: c), 360);
    await tester.tap(find.byKey(const Key('app_update.tile.check')));
    await tester.pump();
    await tester.pump();
    expect(config.calls, 1);
    expect(find.text('Có bản 1.4.1'), findsOneWidget);
    expect(find.byKey(const Key('app_update.tile.update')), findsOneWidget);
    expect(find.byKey(const Key('app_update.tile.dot')), findsOneWidget);

    config.channel = const AppReleaseChannel(latestVersion: '1.4.0', latestBuild: 31);
    await c.checkNow();
    await tester.pump();
    expect(find.text('Đang dùng bản mới nhất'), findsOneWidget);

    config.error = Exception('offline');
    await c.checkNow();
    await tester.pump();
    expect(find.text('Không kiểm được'), findsOneWidget);
    expect(find.byKey(const Key('app_update.tile.retry')), findsOneWidget);
  });

  testWidgets('Chấm đỏ ở biểu tượng tab Tài khoản khi có bản mới', (tester) async {
    final c = _controller()..debugSetOffer(null, phase: AppUpdatePhase.upToDate, banner: false);
    await _pump(tester, AppUpdateDot(controller: c, child: const Icon(LucideIcons.user)), 360);
    expect(find.byKey(const Key('app_update.dot')), findsNothing);
    c.debugSetOffer(_optional);
    await tester.pump();
    expect(find.byKey(const Key('app_update.dot')), findsOneWidget);
  });
}
