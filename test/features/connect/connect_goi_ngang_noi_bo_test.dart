import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/core/i18n/app_i18n.dart';
import 'package:power_quality_analysis/features/call/domain/call_audio_logic.dart';
import 'package:power_quality_analysis/features/call/domain/call_connect_logic.dart';
import 'package:power_quality_analysis/features/call/domain/call_controller.dart';
import 'package:power_quality_analysis/features/call/domain/call_models.dart';
import 'package:power_quality_analysis/features/call/domain/call_room.dart';
import 'package:power_quality_analysis/features/call/domain/call_telemetry.dart';
import 'package:power_quality_analysis/features/call/presentation/call_headset_watcher.dart';
import 'package:power_quality_analysis/features/call/presentation/call_service.dart';
import 'package:power_quality_analysis/features/call/presentation/screens/call_screen.dart';
import 'package:power_quality_analysis/features/call/presentation/widgets/call_audio_route_sheet.dart';
import 'package:power_quality_analysis/features/connect/call/connect_call_api.dart';
import 'package:power_quality_analysis/features/connect/call/connect_customer_call_view.dart';
import 'package:power_quality_analysis/features/connect/call/connect_goi_hop_api.dart';
import 'package:power_quality_analysis/features/connect/data/api/connect_http.dart';

import '../call/call_connect_flow_test.dart' show CallFlow, connectOk, wait;
import '../call/call_controller_test.dart' show me;
import 'connect_goi_hop_test.dart' show connectState;

/// Gọi với khách ngang gọi nội bộ (29/12): cùng bộ điều khiển → cùng mốc micro/tiếng và luật "Đang chờ tiếng…"; mốc của app khách đi
/// `/api/connect/v1/calls/:id/events`; màn gọi của khách có chọn đường tiếng (tai nghe / Bluetooth) và đổi camera như màn nội bộ.

const _timings = CallTimings(
  heartbeat: Duration(hours: 1),
  answerPoll: Duration(hours: 1),
  acceptWait: Duration(milliseconds: 100),
  signalTimeout: Duration(milliseconds: 60),
  attemptTimeout: Duration(milliseconds: 400),
  joinBudget: Duration(seconds: 5),
  closeWait: Duration(milliseconds: 100),
  mediaWait: Duration(seconds: 5),
  noMicGrace: Duration(milliseconds: 60),
  noAudioNotice: Duration(milliseconds: 200),
  rejoinDelays: [Duration(milliseconds: 10)],
);

CallParticipantView _staff({bool micPublished = true, bool subscribed = false, bool? flowing}) => CallParticipantView(
  identity: 'staff-lan',
  name: 'Lan',
  isLocal: false,
  micOn: micPublished,
  micPublished: micPublished,
  mediaConnected: true,
  audioReceiving: subscribed,
  audioFlowing: flowing,
);

class _Sent {
  final List<String> paths = [];
  final List<Object?> bodies = [];
  Future<dynamic> send(String tenant, String method, String path, {Object? data}) async {
    paths.add('$tenant $method $path');
    bodies.add(data);
    if (path.endsWith('/events')) return null;
    throw const ConnectApiException(status: 404);
  }
}

void main() {
  setUpAll(() async => AppI18n.instance.init());
  tearDown(() {
    CallService.instance.debugUseController(null);
    CallHeadsetWatcher.headset.value = CallHeadsetKind.none;
  });

  test('app khách: mốc micro / tiếng đi /api/connect/v1/calls/:id/events (cùng hợp đồng với nhân viên)', () async {
    final sent = _Sent();
    final api = ConnectCustomerCallApi(tenantCode: 'abc', send: sent.send, tenants: () => ['abc']);
    final t = CallTelemetry(sink: api, context: () async => const CallTelemetryContext(platform: 'android', appVersion: '1', network: 'cellular'), debounce: const Duration(milliseconds: 10));
    t.record('c1', CallTelemetryStage.micOpening);
    t.record('c1', CallTelemetryStage.micPublished, detail: 'ms=420');
    t.record('c1', CallTelemetryStage.remoteMic, detail: 'ms=13000');
    t.record('c1', CallTelemetryStage.audioHeard);
    await wait(50);
    await t.flush();
    expect(sent.paths, everyElement('abc POST /api/connect/v1/calls/c1/events'));
    final stages = [
      for (final b in sent.bodies)
        for (final e in ((b as Map)['events'] as List)) (e as Map)['stage'],
    ];
    expect(stages, containsAll(['mic_opening', 'mic_published', 'remote_mic', 'audio_heard']));
    await t.close();
  });

  test('cuộc gọi 1-1 với khách (khối connect): "Đang chờ tiếng…", remote_audio no_mic, 10 giây → "Chưa nghe được tiếng"', () async {
    final f = CallFlow(scripts: [connectOk], timings: _timings);
    await f.startCall();
    final c = f.controller;
    c.onState(connectState());
    f.room.remotes = [_staff(micPublished: false)];
    f.room.handlers.onChange();
    expect(callIsPair(c.call!), isTrue);
    expect(c.audioWait, CallAudioWait.waiting);
    expect(connectCustomerCallStatus(c), 'Đang chờ tiếng…');
    await wait(120);
    expect(f.marks.firstWhere((m) => m.startsWith('remote_audio')), endsWith(' no_mic'));
    await wait(200);
    expect(c.audioWait, CallAudioWait.noMic);
    expect(connectCustomerCallStatus(c), matches(RegExp(r'^Đang gọi… \d\d:\d\d$')));
    f.room.remotes = [_staff(subscribed: true, flowing: true)];
    f.room.handlers.onChange();
    expect(c.audioWait, CallAudioWait.heard);
    expect(f.marks.where((m) => m.startsWith('audio_heard')).length, 1);
    c.dispose();
  });

  group('màn gọi của khách ngang màn nội bộ', () {
    Future<CallFlow> open(WidgetTester tester, {required double width, List<CallParticipantView>? remotes, bool camera = false}) async {
      tester.view.physicalSize = Size(width, 780);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      ConnectNetworkType.override = () => Stream.value('wifi');
      ConnectGoiHop.customerOverride = (code) => ConnectCustomerGoiHopApi(tenantCode: code, send: (method, path, {data, query}) async => throw const ConnectApiException(status: 404));
      late CallFlow f;
      await tester.runAsync(() async {
        f = CallFlow(scripts: [connectOk], timings: _timings)..nextRemotes = remotes ?? [_staff(subscribed: true, flowing: true)];
        await f.startCall(media: camera ? CallMedia.video : CallMedia.audio);
        f.controller.onState(connectState());
        if (camera && !f.controller.cameraOn) await f.controller.toggleCamera();
      });
      CallService.instance.debugUseController(f.controller, customer: true);
      await tester.pumpWidget(const MaterialApp(home: CallScreen()));
      await tester.pump();
      return f;
    }

    Future<void> close(WidgetTester tester, CallFlow f) async {
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(() async {
        f.controller.dispose();
        await Future<void>.delayed(const Duration(milliseconds: 20));
      });
    }

    for (final width in [320.0, 480.0]) {
      testWidgets('có tai nghe Bluetooth: nút Loa mở bảng chọn đường tiếng dùng chung; đang bật camera có "Đổi camera" (rộng $width, chữ x1.3)', (tester) async {
        CallHeadsetWatcher.headset.value = CallHeadsetKind.bluetooth;
        final f = await open(tester, width: width, camera: true);
        expect(find.byKey(const Key('connectCustomerCallView')), findsOneWidget);
        expect(find.byKey(const Key('connectCallSwitchCamera')), findsOneWidget);
        expect(find.byKey(const Key('connectCallChat')), findsOneWidget, reason: 'chat trong cuộc gọi như màn nội bộ');
        expect(tester.takeException(), isNull);
        await tester.tap(find.byKey(const Key('connectCallSpeaker')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.byType(CallAudioRouteSheet), findsOneWidget);
        expect(find.text('Bluetooth'), findsWidgets);
        await close(tester, f);
      });

      testWidgets('nhân viên đã vào mà chưa có micro: "Đang chờ tiếng…" → "Chưa nghe được tiếng của …" (rộng $width, chữ x1.3)', (tester) async {
        final f = await open(tester, width: width, remotes: [_staff(micPublished: false)]);
        expect(find.text('Đang chờ tiếng…'), findsOneWidget);
        await tester.runAsync(() => wait(350));
        await tester.pump(const Duration(seconds: 1));
        expect(find.byKey(const Key('callNoAudioNotice')), findsOneWidget);
        expect(tester.takeException(), isNull);
        await close(tester, f);
      });
    }

    testWidgets('không có tai nghe: nút Loa vẫn bật/tắt loa ngoài ngay (như trước)', (tester) async {
      final f = await open(tester, width: 390);
      final before = f.controller.prefs.speakerOn;
      await tester.tap(find.byKey(const Key('connectCallSpeaker')));
      await tester.pump();
      expect(f.controller.prefs.speakerOn, !before);
      expect(find.byType(CallAudioRouteSheet), findsNothing);
      expect(me, isNotEmpty);
      await close(tester, f);
    });
  });
}
