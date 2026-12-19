import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/core/i18n/app_i18n.dart';
import 'package:power_quality_analysis/features/call/domain/call_audio_logic.dart';
import 'package:power_quality_analysis/features/call/presentation/widgets/call_audio_route_sheet.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await AppI18n.instance.init();
  });

  Future<List<CallAudioRoute>> open(WidgetTester tester, {CallHeadsetKind headset = CallHeadsetKind.none, CallAudioRoute current = CallAudioRoute.earpiece}) async {
    final picked = <CallAudioRoute>[];
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: IconButton(
              key: const ValueKey('speaker'),
              icon: const Icon(LucideIcons.volume2),
              // CHẠM (không giữ) mở ngay menu.
              onPressed: () => showCallAudioRouteSheet(context, headset: headset, current: current, onSelect: picked.add),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.byKey(const ValueKey('speaker')));
    await tester.pumpAndSettle();
    return picked;
  }

  testWidgets('chạm một lần mở menu có Loa trong, Loa ngoài, Tắt loa và đánh dấu mục đang chọn', (tester) async {
    await open(tester, current: CallAudioRoute.earpiece);
    expect(find.text('Loa trong'), findsOneWidget);
    expect(find.text('Loa ngoài'), findsOneWidget);
    expect(find.text('Tắt loa'), findsOneWidget);
    expect(find.text('Tai nghe có dây'), findsNothing);
    final earpiece = tester.widget<ListTile>(find.byKey(const ValueKey('call-audio-earpiece')));
    expect(earpiece.selected, isTrue);
    expect(earpiece.trailing, isNotNull);
    expect(tester.widget<ListTile>(find.byKey(const ValueKey('call-audio-speaker'))).trailing, isNull);
  });

  testWidgets('chọn Loa ngoài đóng menu và trả đúng lựa chọn', (tester) async {
    final picked = await open(tester);
    await tester.tap(find.byKey(const ValueKey('call-audio-speaker')));
    await tester.pumpAndSettle();
    expect(picked, [CallAudioRoute.speaker]);
    expect(find.text('Loa ngoài'), findsNothing, reason: 'menu đã đóng');
  });

  testWidgets('chọn Tắt loa', (tester) async {
    final picked = await open(tester, current: CallAudioRoute.speaker);
    await tester.tap(find.byKey(const ValueKey('call-audio-off')));
    await tester.pumpAndSettle();
    expect(picked, [CallAudioRoute.off]);
  });

  testWidgets('có tai nghe Bluetooth thì thêm mục Bluetooth, đang dùng thì có dấu tích', (tester) async {
    await open(tester, headset: CallHeadsetKind.bluetooth, current: CallAudioRoute.bluetooth);
    expect(find.text('Tai nghe Bluetooth'), findsOneWidget);
    expect(tester.widget<ListTile>(find.byKey(const ValueKey('call-audio-bluetooth'))).selected, isTrue);
  });
}
