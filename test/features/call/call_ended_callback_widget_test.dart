import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/core/i18n/app_i18n.dart';
import 'package:power_quality_analysis/features/call/domain/call_connect_logic.dart';
import 'package:power_quality_analysis/features/call/domain/call_controller.dart';
import 'package:power_quality_analysis/features/call/domain/call_models.dart';
import 'package:power_quality_analysis/features/call/domain/call_room.dart';
import 'package:power_quality_analysis/features/call/presentation/call_service.dart';
import 'package:power_quality_analysis/features/call/presentation/call_status_text.dart';
import 'package:power_quality_analysis/features/call/presentation/screens/call_screen.dart';

import 'call_connect_flow_test.dart' show CallFlow, connectFail, connectOk, remote, wait;
import 'call_controller_test.dart' show state, me, bob;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await AppI18n.instance.init();
  });

  tearDown(() => CallService.instance.debugUseController(null));

  testWidgets('không kết nối được: màn "đã kết thúc" có nút Gọi lại; cúp bình thường thì không', (tester) async {
    late CallFlow f;
    await tester.runAsync(() async {
      f = CallFlow(scripts: [connectFail(CallRoomConnectException.failed)]);
      await f.startCall();
    });
    expect(f.controller.phase, CallPhase.ended);
    expect(f.controller.ended!.reason, kCallEndConnectFailed);
    CallService.instance.debugUseController(f.controller);
    await tester.pumpWidget(const MaterialApp(home: CallScreen()));
    await tester.pump();
    expect(find.text('Gọi lại'), findsOneWidget);
    expect(find.textContaining('Không nối được'), findsOneWidget);

    late CallFlow g;
    await tester.runAsync(() async {
      g = CallFlow()..nextRemotes = [remote(ice: true, audio: true)];
      await g.startCall();
      g.controller.onState(state(status: 'ended', endReason: 'hangup'));
    });
    CallService.instance.debugUseController(g.controller);
    await tester.pump();
    expect(g.controller.phase, CallPhase.ended);
    expect(find.text('Gọi lại'), findsNothing);
  });

  test('CallService.callBack: từ màn "không kết nối được" sang thẳng màn xem trước gọi lại đúng hội thoại', () async {
    final f = CallFlow(scripts: [connectFail(CallRoomConnectException.failed)]);
    await f.startCall();
    final media = f.controller.call!.media;
    CallService.instance.debugUseController(f.controller);
    expect(CallService.instance.callBack(), isTrue);
    expect(f.controller.phase, CallPhase.preview);
    expect(f.controller.preview!.conversationId, 'conv1');
    expect(f.controller.preview!.media, media, reason: 'gọi lại đúng loại cuộc gọi vừa hỏng');
  });

  test('dòng trạng thái: Đang gọi → Đang kết nối (đã bắt máy, chưa có tiếng) → đồng hồ; mất mạng → Đang kết nối lại', () async {
    final f = CallFlow(scripts: [connectOk]);
    await f.startCall();
    final c = f.controller;
    expect(callStatusText(c), 'Đang gọi...');
    c.onState(state(people: {me: 'joined', bob: 'joined'}, media: CallMedia.audio));
    expect(callStatusText(c), 'Đang kết nối…');
    expect(callStatusIsWarning(c), isTrue);
    f.room.remotes = [remote(ice: true, audio: true)];
    f.room.handlers.onChange();
    expect(callStatusText(c, now: c.talkStartedAt!.add(const Duration(seconds: 65))), '01:05');
    f.room.handlers.onConnection(CallConnection.reconnecting);
    expect(callStatusText(c), 'Đang kết nối lại…');
    f.room.handlers.onConnection(CallConnection.connected);
    await wait(10);
    expect(callStatusText(c, now: c.talkStartedAt!.add(const Duration(seconds: 3))), '00:03');
    c.dispose();
  });
}
