import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/call/domain/call_connect_logic.dart';
import 'package:power_quality_analysis/features/call/domain/call_controller.dart';
import 'package:power_quality_analysis/features/call/domain/call_models.dart';
import 'package:power_quality_analysis/features/call/domain/call_room.dart';
import 'package:power_quality_analysis/features/call/domain/call_telemetry.dart';
import 'package:power_quality_analysis/features/call/presentation/call_status_text.dart';

import 'call_connect_flow_test.dart' show CallFlow, ScriptRoom, wait;
import 'call_controller_test.dart' show state, me, bob, carol;

/// Cuộc 17031500 (29/12): người nhận vào phòng sau 1,8 giây nhưng micro của họ tới máy chủ sau 13 giây; máy người gọi đã hiện "đang nói
/// chuyện" + đồng hồ theo nhánh noMicGrace khi chưa có tiếng. Nay: mốc micro/tiếng (cùng tên web) và giao diện theo TIẾNG THẬT.

const _timings = CallTimings(
  heartbeat: Duration(hours: 1),
  answerPoll: Duration(hours: 1),
  remoteRetryDelay: Duration(milliseconds: 5),
  acceptWait: Duration(milliseconds: 100),
  signalTimeout: Duration(milliseconds: 60),
  attemptTimeout: Duration(milliseconds: 400),
  joinBudget: Duration(seconds: 5),
  closeWait: Duration(milliseconds: 100),
  mediaWait: Duration(seconds: 5),
  noMicGrace: Duration(milliseconds: 60),
  noAudioNotice: Duration(milliseconds: 200),
  micPublishWait: Duration(milliseconds: 150),
  rejoinDelays: [Duration(milliseconds: 10)],
);

/// Phòng mở micro SAU khi vào phòng (như LiveKitCallRoom): báo `onMicOpening` trong lúc nối.
Future<void> _connectOpeningMic(ScriptRoom room) async {
  room.signal = true;
  room.handlers.onMicOpening?.call();
}

CallParticipantView _bob({bool ice = true, bool micPublished = true, bool micOn = true, bool subscribed = false, bool? flowing}) => CallParticipantView(
  identity: bob,
  name: 'Bob',
  isLocal: false,
  micOn: micPublished && micOn,
  micPublished: micPublished,
  mediaConnected: ice,
  audioReceiving: subscribed,
  audioFlowing: flowing,
);

List<String> _stages(CallFlow f) => [for (final m in f.marks) m.split(' ').first];
int _count(CallFlow f, String stage) => _stages(f).where((s) => s == stage).length;
String? _detail(CallFlow f, String stage) {
  for (final m in f.marks) {
    if (m.split(' ').first == stage) return m.length > stage.length ? m.substring(stage.length + 1) : '';
  }
  return null;
}

void main() {
  group('mốc micro / tiếng (một lần mỗi cuộc)', () {
    test('thứ tự mic_opening → mic_published → remote_mic → remote_audio(heard) → audio_heard; mỗi mốc một lần', () async {
      final f = CallFlow(scripts: [_connectOpeningMic], timings: _timings);
      await f.startCall();
      final c = f.controller;
      expect(_count(f, CallTelemetryStage.micOpening), 1);
      f.room.localMicPublished = true;
      f.room.handlers.onChange();
      expect(_detail(f, CallTelemetryStage.micPublished), startsWith('ms='));
      c.onState(state(people: {me: 'joined', bob: 'joined'}, media: CallMedia.audio));
      // Họ vào phòng, micro đã phát và đã nhận track, nhưng gói tiếng chưa tới.
      f.room.remotes = [_bob(subscribed: true, flowing: false)];
      f.room.handlers.onChange();
      expect(_detail(f, CallTelemetryStage.remoteMic), startsWith('ms='));
      expect(_detail(f, CallTelemetryStage.remoteAudio), endsWith(' heard'));
      expect(_detail(f, CallTelemetryStage.remoteAudio), startsWith('wait_ms='), reason: 'giữ wait_ms');
      expect(_count(f, CallTelemetryStage.audioHeard), 0);
      expect(c.audioWait, CallAudioWait.waiting);
      expect(callStatusText(c), 'Đang chờ tiếng…');
      expect(c.talkStartedAt, isNull, reason: 'chưa có tiếng thật thì không chạy đồng hồ');
      // Gói tiếng đầu tiên về.
      f.room.remotes = [_bob(subscribed: true, flowing: true)];
      f.room.handlers.onChange();
      f.room.handlers.onChange();
      expect(c.audioWait, CallAudioWait.heard);
      expect(callStatusText(c, now: c.talkStartedAt!.add(const Duration(seconds: 7))), '00:07');
      for (final stage in [CallTelemetryStage.micOpening, CallTelemetryStage.micPublished, CallTelemetryStage.remoteMic, CallTelemetryStage.remoteAudio, CallTelemetryStage.audioHeard]) {
        expect(_count(f, stage), 1, reason: stage);
      }
      final order = _stages(f).where((s) => {'mic_opening', 'mic_published', 'remote_mic', 'remote_audio', 'audio_heard'}.contains(s)).toList();
      expect(order, ['mic_opening', 'mic_published', 'remote_mic', 'remote_audio', 'audio_heard']);
      expect(CallTelemetryStage.all, containsAll(['mic_opening', 'mic_published', 'mic_failed', 'remote_mic', 'audio_heard']));
      c.dispose();
    });

    test('mic_failed: lý do ngắn permission / busy / timeout / other, một lần; mở micro mà không phát kịp → timeout', () async {
      expect(callMicFailReason(Exception('NotAllowedError: Permission denied')), 'permission');
      expect(callMicFailReason(Exception('NotReadableError: device in use')), 'busy');
      expect(callMicFailReason(Exception('getUserMedia timed out')), 'timeout');
      expect(callMicFailReason(Exception('boom')), 'other');
      final f = CallFlow(scripts: [_connectOpeningMic], timings: _timings);
      await f.startCall();
      f.room.handlers.onDeviceError(Exception('NotAllowedError'), 'mic');
      f.room.handlers.onDeviceError(Exception('NotReadableError'), 'mic');
      expect(_count(f, CallTelemetryStage.micFailed), 1);
      expect(_detail(f, CallTelemetryStage.micFailed), 'permission');
      f.controller.dispose();

      final g = CallFlow(scripts: [_connectOpeningMic], timings: _timings);
      await g.startCall();
      await wait(200);
      expect(_detail(g, CallTelemetryStage.micFailed), 'timeout');
      g.controller.dispose();
    });
  });

  group('giao diện cuộc gọi đôi theo tiếng thật', () {
    test('nhánh noMicGrace: remote_audio no_mic, "Đang chờ tiếng…"; 10 giây (rút ngắn) không có micro → "Chưa nghe được tiếng của Bob" + đồng hồ',
        () async {
      final f = CallFlow(timings: _timings)..nextRemotes = [_bob(micPublished: false)];
      await f.acceptRemote();
      final c = f.controller;
      expect(c.audioWait, CallAudioWait.waiting);
      expect(callStatusText(c), 'Đang chờ tiếng…');
      expect(callStatusIsWarning(c), isTrue);
      await wait(100);
      expect(c.mediaStage, CallMediaStage.live, reason: 'remote_audio vẫn theo ngữ nghĩa cũ (connectedAt của máy chủ)');
      expect(_detail(f, CallTelemetryStage.remoteAudio), endsWith(' no_mic'));
      expect(callStatusText(c), 'Đang chờ tiếng…', reason: 'chưa có tiếng thật thì không hiện đồng hồ');
      expect(callNoAudioNotice(c), isNull);
      await wait(200);
      expect(c.audioWait, CallAudioWait.noMic);
      expect(callNoAudioNotice(c), 'Chưa nghe được tiếng của Bob');
      final started = c.talkStartedAt!;
      expect(callStatusText(c, now: started.add(const Duration(seconds: 4))), '00:04');
      // Micro của họ tới muộn (13 giây ở cuộc thật): hết dòng báo, đồng hồ chạy tiếp không nhảy về 0.
      f.room.remotes = [_bob(subscribed: true, flowing: true)];
      f.room.handlers.onChange();
      expect(c.audioWait, CallAudioWait.heard);
      expect(callNoAudioNotice(c), isNull);
      expect(c.talkStartedAt, started);
      expect(_count(f, CallTelemetryStage.audioHeard), 1);
      c.dispose();
    });

    test('họ đã phát micro mà gói tiếng chưa về: chỉ "Đang chờ tiếng…", không báo "chưa nghe được" sau 10 giây', () async {
      final f = CallFlow(timings: _timings)..nextRemotes = [_bob(subscribed: true, flowing: false)];
      await f.acceptRemote();
      await wait(300);
      expect(f.controller.audioWait, CallAudioWait.waiting);
      expect(callNoAudioNotice(f.controller), isNull);
      f.controller.dispose();
    });

    test('họ phát micro rồi tự tắt: coi là có tiếng thật, chạy đồng hồ ngay (không có audio_heard)', () async {
      final f = CallFlow(timings: _timings)..nextRemotes = [_bob(micOn: false)];
      await f.acceptRemote();
      expect(f.controller.audioWait, CallAudioWait.heard);
      expect(f.controller.talkStartedAt, isNotNull);
      expect(_count(f, CallTelemetryStage.audioHeard), 0);
      f.controller.dispose();
    });

    test('họp / gọi nhóm: không đổi (không mốc micro/tiếng mới, không "Đang chờ tiếng…")', () async {
      final f = CallFlow(scripts: [_connectOpeningMic], timings: _timings);
      await f.startCall();
      final c = f.controller;
      c.onState(state(people: {me: 'joined', bob: 'joined', carol: 'invited'}, media: CallMedia.audio));
      f.room.remotes = [_bob(micPublished: false)];
      f.room.handlers.onChange();
      await wait(300);
      expect(c.audioWait, CallAudioWait.none);
      expect(callStatusText(c), isNot('Đang chờ tiếng…'));
      expect(callNoAudioNotice(c), isNull);
      for (final stage in ['mic_published', 'remote_mic', 'audio_heard']) {
        expect(_count(f, stage), 0, reason: stage);
      }
      c.dispose();
    });
  });

  // Màn trong cuộc gọi cần plugin WebRTC (không chạy được trong test): dựng đúng khối đầu màn (tên, dòng trạng thái 1 dòng, dòng báo 2 dòng,
  // hai nút bên phải) bằng chữ thật của bộ điều khiển.
  group('đầu màn cuộc gọi: "Đang chờ tiếng…" rồi "Chưa nghe được tiếng của …" + đồng hồ, không tràn', () {
    for (final width in [320.0, 480.0]) {
      testWidgets('rộng $width, chữ x1.3', (tester) async {
        tester.view.physicalSize = Size(width, 760);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        late CallFlow f;
        await tester.runAsync(() async {
          f = CallFlow(timings: _timings)..nextRemotes = [_bob(micPublished: false)];
          await f.acceptRemote();
        });
        final c = f.controller;
        Widget header() => MaterialApp(
          builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.3)), child: child!),
          home: Scaffold(
            body: Row(
              children: [
                IconButton(onPressed: () {}, icon: const Icon(LucideIcons.chevronDown)),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Nguyễn Thị Phương Thảo', maxLines: 1, overflow: TextOverflow.ellipsis),
                      Text('Thoại · ${callStatusText(c)}', key: const Key('status'), maxLines: 1, overflow: TextOverflow.ellipsis),
                      if (callNoAudioNotice(c) case final notice?) Text(notice, key: const Key('callNoAudioNotice'), maxLines: 2, overflow: TextOverflow.ellipsis),
                    ],
                  ),
                ),
                IconButton(onPressed: () {}, icon: const Icon(LucideIcons.layoutGrid)),
                IconButton(onPressed: () {}, icon: const Icon(LucideIcons.users)),
              ],
            ),
          ),
        );
        await tester.pumpWidget(header());
        expect(find.text('Thoại · Đang chờ tiếng…'), findsOneWidget);
        expect(find.byKey(const Key('callNoAudioNotice')), findsNothing);
        await tester.runAsync(() => wait(350));
        await tester.pumpWidget(header());
        expect(find.text('Chưa nghe được tiếng của Bob'), findsOneWidget);
        expect(tester.widget<Text>(find.byKey(const Key('status'))).data, matches(RegExp(r'^Thoại · \d\d:\d\d$')));
        expect(tester.takeException(), isNull);
        await tester.runAsync(() async => c.dispose());
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 2));
      });
    }
  });
}
