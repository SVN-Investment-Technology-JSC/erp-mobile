import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/call/domain/call_accept_logic.dart';
import 'package:power_quality_analysis/features/call/domain/call_audio_logic.dart';
import 'package:power_quality_analysis/features/call/domain/call_connect_logic.dart';
import 'package:power_quality_analysis/features/call/domain/call_controller.dart';
import 'package:power_quality_analysis/features/call/domain/call_models.dart';
import 'package:power_quality_analysis/features/call/domain/call_room.dart';
import 'package:power_quality_analysis/features/call/domain/call_telemetry.dart';

import 'call_controller_test.dart' show FakeApi, state, me, bob, carol;

/// Cách một lần nối phòng giả chạy.
typedef ConnectScript = Future<void> Function(ScriptRoom room);

/// Nối xong ngay (qua tín hiệu rồi xong).
Future<void> connectOk(ScriptRoom room) async => room.signal = true;

/// Lỗi ngay với loại [kind].
ConnectScript connectFail(String kind) => (room) async => throw CallRoomConnectException(kind);

/// Kẹt ở bước tín hiệu mãi (websocket không nối được).
Future<void> connectHang(ScriptRoom room) => Completer<void>().future;

/// Qua tín hiệu ngay nhưng ICE chậm [delay] rồi mới xong.
ConnectScript connectSlowMedia(Duration delay) => (room) async {
      room.signal = true;
      await Future<void>.delayed(delay);
    };

/// Phòng giả chạy theo kịch bản, ghi nhật ký thứ tự nối/dọn để kiểm "dọn phòng cũ xong mới nối phòng mới".
class ScriptRoom implements CallRoom {
  ScriptRoom(this.handlers, this.index, this.log, this.script);

  final CallRoomHandlers handlers;
  final int index;
  final List<String> log;
  final ConnectScript script;
  bool signal = false;
  bool closed = false;
  bool connected = false;
  bool mic = false;
  bool camera = false;
  CallJoinMedia? joinedWith;
  String? token;

  /// Người khác đang có trong phòng (đổi trong test rồi gọi `handlers.onChange()`).
  List<CallParticipantView> remotes = const [];

  /// Micro của mình đã phát lên phòng (LocalTrackPublished).
  bool localMicPublished = false;
  final speakerCalls = <bool>[];
  final micCalls = <bool>[];

  @override
  Future<void> connect(String url, String token, CallJoinMedia media) async {
    log.add('connect:$index');
    this.token = token;
    joinedWith = media;
    await script(this);
    connected = true;
    mic = media.micOn;
    camera = media.cameraOn;
  }

  @override
  Future<void> disconnect() async {
    if (closed) return;
    closed = true;
    await Future<void>.delayed(const Duration(milliseconds: 5));
    log.add('closed:$index');
  }

  @override
  bool get signalConnected => signal;

  @override
  Future<void> setMic(bool on) async {
    micCalls.add(on);
    mic = on;
  }

  @override
  Future<void> setCamera(bool on, {bool frontCamera = true}) async => camera = on;
  @override
  Future<void> switchCamera({required bool frontCamera}) async {}
  @override
  Future<void> setSpeaker(bool on) async => speakerCalls.add(on);
  @override
  Future<void> routeAudio(CallAudioRoute route) async {}
  @override
  Future<void> setOutputMuted(bool muted) async {}
  @override
  Future<void> sendChat(CallChatMessage message) async {}
  @override
  Future<void> sendFile({
    required String messageId,
    required String name,
    required String type,
    required Uint8List bytes,
    required void Function(double progress) onProgress,
  }) async {}

  @override
  List<CallParticipantView> participants() => [
        CallParticipantView(identity: me, name: 'Tôi', isLocal: true, micOn: mic, mediaConnected: connected, micPublished: localMicPublished),
        ...remotes,
      ];

  @override
  List<String> activeSpeakers() => const [];
  @override
  bool get micEnabled => mic;
  @override
  bool get cameraEnabled => camera;
}

/// Bên kia trong phòng: [joined] (vào bằng tín hiệu), [ice] (đã thông phương tiện), [audio] (đã nhận tiếng của họ).
CallParticipantView remote({String id = bob, bool ice = false, bool audio = false, bool micPublished = true, bool micOn = true}) =>
    CallParticipantView(
      identity: id,
      name: id,
      isLocal: false,
      micOn: micPublished && micOn,
      micPublished: micPublished,
      mediaConnected: ice,
      audioReceiving: audio,
    );

const fastTimings = CallTimings(
  heartbeat: Duration(hours: 1),
  answerPoll: Duration(hours: 1),
  remoteRetryDelay: Duration(milliseconds: 5),
  acceptWait: Duration(milliseconds: 100),
  signalTimeout: Duration(milliseconds: 60),
  attemptTimeout: Duration(milliseconds: 400),
  joinBudget: Duration(seconds: 5),
  closeWait: Duration(milliseconds: 100),
  mediaWait: Duration(milliseconds: 250),
  noMicGrace: Duration(milliseconds: 60),
  rejoinDelays: [Duration(milliseconds: 10), Duration(milliseconds: 10), Duration(milliseconds: 10)],
  retryDelay: _noDelay,
);

Duration _noDelay(int attempt, Object? error) => Duration.zero;

class CallFlow {
  CallFlow({List<ConnectScript>? scripts, CallTimings timings = fastTimings}) : _scripts = scripts ?? [connectOk] {
    controller = CallController(
      me: me,
      api: api,
      createRoom: (h) {
        final i = rooms.length;
        final script = i < _scripts.length ? _scripts[i] : _scripts.last;
        final room = ScriptRoom(h, i + 1, log, script);
        room.remotes = nextRemotes;
        rooms.add(room);
        return room;
      },
      nameOf: (id) => {bob: 'Bob', carol: 'Carol'}[id] ?? id,
      timings: timings,
    );
    controller.setConfig(const CallConfig(enabled: true, maxParticipants: 25));
    controller.onTelemetry = (callId, stage, {detail, at}) => marks.add(detail == null ? stage : '$stage $detail');
  }

  final List<ConnectScript> _scripts;
  final api = FakeApi();
  late final CallController controller;
  final rooms = <ScriptRoom>[];
  final log = <String>[];
  final marks = <String>[];

  /// Người khác có sẵn trong phòng được dựng tiếp theo.
  List<CallParticipantView> nextRemotes = const [];

  ScriptRoom get room => rooms.last;

  bool marked(String stage) => marks.any((m) => m == stage || m.startsWith('$stage '));

  /// Nhận cuộc gọi đến từ CallKit / thông báo bằng REST (thẻ kèm theo).
  Future<void> acceptRemote({CallMedia media = CallMedia.audio, bool viaCallKit = true}) {
    api.restAccept = (_) => CallAcceptResult(
          ack: CallAck.ok(state(initiator: bob, people: {bob: 'joined', me: 'joined'}, media: media)),
          token: const CallTokenResponse(url: 'wss://lk', token: 'rest', identity: me, isHost: false),
        );
    return controller.beginAcceptRemote('c1', withPreview: false, callerName: 'Bob', viaCallKit: viaCallKit, via: 'callkit');
  }

  Future<void> startCall({CallMedia media = CallMedia.audio}) async {
    controller.beginStart('conv1', media, 'Bob');
    await controller.confirmPreview(controller.prefs);
  }
}

Future<void> wait(int ms) => Future<void>.delayed(Duration(milliseconds: ms));

void main() {
  group('CallKit: bấm Nghe trên màn hình khoá không bị coi là bỏ cuộc gọi (bằng chứng 22/12)', () {
    test('nhận từ CallKit qua REST (chưa có call.incoming): activeCallId KHÔNG rỗng ở bất kỳ nhịp nào', () async {
      final f = CallFlow()..nextRemotes = [remote(ice: true, audio: true)];
      final seen = <String>[];
      f.controller.addListener(() {
        final c = f.controller;
        if (c.phase == CallPhase.joining || c.phase == CallPhase.inCall) seen.add(c.activeCallId ?? 'null');
      });
      await f.acceptRemote();
      expect(f.controller.phase, CallPhase.inCall);
      expect(seen, isNotEmpty);
      expect(seen.toSet(), {'c1'}, reason: 'một nhịp rỗng là CallService tắt màn CallKit vừa nghe → iOS cắt tiếng, cho app ngủ');
      expect(f.room.joinedWith!.callKit, isTrue);
    });

    test('vào lại sau khi app bị tắt giữa cuộc: activeCallId không rỗng giữa chừng', () async {
      final f = CallFlow()..nextRemotes = [remote(ice: true, audio: true)];
      f.api.heartbeatAck = (_) => CallAck.ok(state(initiator: bob, people: {bob: 'joined', me: 'joined'}));
      final seen = <String>[];
      f.controller.addListener(() {
        if (f.controller.phase == CallPhase.joining || f.controller.phase == CallPhase.inCall) seen.add(f.controller.activeCallId ?? 'null');
      });
      expect(await f.controller.resumeActive('c1'), isTrue);
      expect(seen.toSet(), {'c1'});
    });

    test('callKitActiveChange: nhịp chuyển tiếp không tắt, rời thật thì tắt', () {
      expect(callKitActiveChange(previous: 'c1', now: null, going: true), (end: null, keep: 'c1'));
      expect(callKitActiveChange(previous: 'c1', now: null, going: false), (end: 'c1', keep: null));
      expect(callKitActiveChange(previous: 'c1', now: 'c2', going: true), (end: 'c1', keep: 'c2'));
      expect(callKitActiveChange(previous: null, now: 'c1', going: true), (end: null, keep: 'c1'));
      expect(callKitActiveChange(previous: 'c1', now: 'c1', going: true), (end: null, keep: 'c1'));
    });
  });

  group('nối phòng hỏng/chậm thì thử lại nhanh, không treo 10–20 giây', () {
    test('lần đầu lỗi → dọn phòng cũ XONG rồi mới nối lần 2 → vào được', () async {
      final f = CallFlow(scripts: [connectFail(CallRoomConnectException.failed), connectOk])..nextRemotes = [remote(ice: true, audio: true)];
      await f.acceptRemote();
      expect(f.controller.phase, CallPhase.inCall);
      expect(f.rooms.length, 2);
      expect(f.log, ['connect:1', 'closed:1', 'connect:2'], reason: 'phòng cũ dọn muộn sẽ tắt phiên âm thanh của phòng mới');
      expect(f.marks, contains(startsWith('connect_retry failed attempt=1')));
      expect(f.marks, contains(startsWith('room_connected ms=')));
      expect(f.marks.firstWhere((m) => m.startsWith('room_connected')), contains('attempt=2'));
      expect(f.controller.connectAttempt, 0);
    });

    test('kẹt ở bước tín hiệu quá hạn → huỷ ngay và thử lại (không chờ 10 giây của thư viện)', () async {
      final f = CallFlow(scripts: [connectHang, connectOk]);
      final clock = Stopwatch()..start();
      await f.acceptRemote();
      expect(f.controller.phase, CallPhase.inCall);
      expect(clock.elapsedMilliseconds, lessThan(1000));
      expect(f.rooms.first.closed, isTrue);
      expect(f.marks, contains(startsWith('connect_retry signal_timeout attempt=1')));
    });

    test('mạng chậm thật (bước tín hiệu lần nào cũng quá hạn lần đầu): lần sau kiên nhẫn gấp đôi nên vẫn vào được', () async {
      Future<void> slowSignal(ScriptRoom room) async {
        await wait(90);
        room.signal = true;
      }

      final f = CallFlow(scripts: [slowSignal, slowSignal, slowSignal]);
      await f.acceptRemote();
      expect(f.controller.phase, CallPhase.inCall);
      expect(f.rooms.length, 2, reason: 'lần 1 huỷ ở 60 ms, lần 2 chờ tới 120 ms → nối được ở 90 ms');
    });

    test('đã qua tín hiệu, ICE chậm (TURN/TCP) nhưng trong hạn: KHÔNG huỷ ngang (huỷ là nối lại từ đầu, còn chậm hơn)', () async {
      final f = CallFlow(scripts: [connectSlowMedia(const Duration(milliseconds: 150)), connectOk]);
      await f.acceptRemote();
      expect(f.controller.phase, CallPhase.inCall);
      expect(f.rooms.length, 1);
      expect(f.marks.where((m) => m.startsWith('connect_retry')), isEmpty);
    });

    test('thẻ bị từ chối → lần sau xin thẻ mới', () async {
      final f = CallFlow(scripts: [connectFail(CallRoomConnectException.unauthorized), connectOk]);
      await f.acceptRemote();
      expect(f.controller.phase, CallPhase.inCall);
      expect(f.rooms[0].token, 'rest');
      expect(f.api.calls, contains('token:c1'));
      expect(f.rooms[1].token, 't', reason: 'thẻ mới từ POST /token');
    });

    test('hỏng mọi lần → màn "không nối được" có Gọi lại, rời cuộc ở máy chủ, không treo', () async {
      final f = CallFlow(scripts: [connectFail(CallRoomConnectException.offline)]);
      await f.acceptRemote();
      expect(f.controller.phase, CallPhase.ended);
      expect(f.controller.ended!.reason, kCallEndConnectFailed);
      expect(f.controller.ended!.text, contains('Không nối được'));
      expect(callEndOffersCallBack(f.controller.ended!.reason), isTrue);
      expect(f.api.calls, contains('end:c1'));
      expect(f.rooms.length, 3);
      expect(f.rooms.every((r) => r.closed), isTrue);
      expect(f.marks, contains(startsWith('connect_failed offline')));
      expect(f.marks, contains('ended_local connect_failed'));
    });

    test('lần nối bị bỏ dở mà xong muộn: không chiếm chỗ phòng hiện tại, sự kiện của nó bị bỏ', () async {
      final late = Completer<void>();
      final f = CallFlow(scripts: [
        (room) => late.future,
        connectOk,
      ])..nextRemotes = [remote(ice: true, audio: true)];
      await f.acceptRemote();
      expect(f.controller.phase, CallPhase.inCall);
      final stale = f.rooms.first;
      late.complete();
      await wait(10);
      // Phòng cũ báo "mất phòng" / đổi trạng thái: bị bỏ, không kích vòng vào lại, không đổi giao diện.
      stale.handlers.onDisconnected(CallRoomExit.lost);
      stale.handlers.onConnection(CallConnection.reconnecting);
      await wait(40);
      expect(f.rooms.length, 2);
      expect(f.controller.connection, CallConnection.connected);
      expect(f.controller.phase, CallPhase.inCall);
    });

    test('người dùng cúp trong lúc đang thử lại: dừng, không dựng thêm phòng', () async {
      final f = CallFlow(scripts: [connectHang]);
      final pending = f.acceptRemote();
      await wait(20);
      await f.controller.hangup();
      await pending;
      await wait(150);
      expect(f.controller.phase, CallPhase.ended);
      expect(f.rooms.length, lessThanOrEqualTo(2));
      expect(f.rooms.every((r) => r.closed), isTrue);
    });

    test('lỗi của phòng đang nối dở (thư viện báo mất phòng khi nối hỏng) không kích vòng vào lại', () async {
      final f = CallFlow(scripts: [
        (room) async {
          room.handlers.onDisconnected(CallRoomExit.lost);
          throw const CallRoomConnectException(CallRoomConnectException.failed);
        },
        connectOk,
      ]);
      await f.acceptRemote();
      await wait(60);
      expect(f.controller.phase, CallPhase.inCall);
      expect(f.rooms.length, 2, reason: 'chỉ vòng thử lại của lần vào, không có vòng vào lại thứ hai chen vào');
    });
  });

  group('"Đang kết nối…" tới khi có tiếng thật của bên kia, rồi mới tính giờ', () {
    test('người gọi: đổ chuông → bên kia bắt máy (máy chủ) → Đang kết nối → nghe được tiếng → tính giờ', () async {
      final f = CallFlow();
      await f.startCall();
      final c = f.controller;
      expect(c.phase, CallPhase.inCall);
      expect(c.mediaStage, CallMediaStage.ringing);
      expect(c.talkStartedAt, isNull);

      c.onState(state(people: {me: 'joined', bob: 'joined'}, media: CallMedia.audio));
      expect(c.mediaStage, CallMediaStage.connecting, reason: 'máy chủ báo đã nhận nhưng chưa có tiếng của họ');
      expect(c.talkStartedAt, isNull);

      f.room.remotes = [remote()];
      f.room.handlers.onChange();
      expect(c.mediaStage, CallMediaStage.connecting, reason: 'họ mới vào bằng tín hiệu, ICE chưa thông');

      f.room.remotes = [remote(ice: true, audio: true)];
      f.room.handlers.onChange();
      expect(c.mediaStage, CallMediaStage.live);
      expect(c.talkStartedAt, isNotNull);
      expect(f.marks, contains(startsWith('remote_audio wait_ms=')));
      await wait(300);
      expect(c.phase, CallPhase.inCall, reason: 'đã thông thì không còn hẹn giờ "không kết nối được"');
    });

    test('người nhận: vào phòng xong mà chưa có tiếng người gọi → Đang kết nối; có tiếng → tính giờ', () async {
      final f = CallFlow()..nextRemotes = [remote(ice: false)];
      await f.acceptRemote();
      final c = f.controller;
      expect(c.phase, CallPhase.inCall);
      expect(c.mediaStage, CallMediaStage.connecting);
      f.room.remotes = [remote(ice: true, audio: true)];
      f.room.handlers.onChange();
      expect(c.mediaStage, CallMediaStage.live);
    });

    test('quá hạn mà vẫn không có tiếng → "Không kết nối được" + Gọi lại, rời cuộc ở máy chủ', () async {
      final f = CallFlow();
      await f.startCall();
      f.controller.onState(state(people: {me: 'joined', bob: 'joined'}, media: CallMedia.audio));
      await wait(320);
      final c = f.controller;
      expect(c.phase, CallPhase.ended);
      expect(c.ended!.reason, kCallEndNoMedia);
      expect(c.ended!.text, contains('Không kết nối được với Bob'));
      expect(callEndOffersCallBack(c.ended!.reason), isTrue);
      expect(f.api.calls, contains('end:c1'));
      expect(f.marks, contains('ended_local no_media'));
    });

    test('đang tự nối lại đúng lúc hết hạn: chờ thêm, không cắt ngang', () async {
      final f = CallFlow();
      await f.startCall();
      f.controller.onState(state(people: {me: 'joined', bob: 'joined'}, media: CallMedia.audio));
      f.room.handlers.onConnection(CallConnection.reconnecting);
      await wait(300);
      expect(f.controller.phase, CallPhase.inCall);
      f.room.handlers.onConnection(CallConnection.connected);
      f.room.remotes = [remote(ice: true, audio: true)];
      f.room.handlers.onChange();
      expect(f.controller.mediaStage, CallMediaStage.live);
    });

    test('bên kia nối xong nhưng không phát micro: sau một nhịp ngắn coi là thông (không treo "Đang kết nối…")', () async {
      final f = CallFlow()..nextRemotes = [remote(ice: true, micPublished: false)];
      await f.acceptRemote();
      expect(f.controller.mediaStage, CallMediaStage.connecting);
      await wait(150);
      expect(f.controller.mediaStage, CallMediaStage.live);
    });

    test('bên kia nối xong và đang tắt micro: thông ngay', () async {
      final f = CallFlow()..nextRemotes = [remote(ice: true, micOn: false)];
      await f.acceptRemote();
      expect(f.controller.mediaStage, CallMediaStage.live);
    });

    test('gọi video: có hình của họ là thông', () {
      expect(
        callRemoteMediaReady(
          [const CallParticipantView(identity: bob, name: 'b', isLocal: false, cameraTrack: Object())],
          connectedSince: const {},
          now: DateTime(2026),
        ),
        isTrue,
      );
    });

    test('nhóm / họp: giữ cách tính giờ cũ, không hẹn giờ "không kết nối được"', () {
      final group = state(people: {me: 'joined', bob: 'joined', carol: 'invited'});
      expect(callMediaStageOf(group, me: me, mediaLive: false, remotePresent: false), CallMediaStage.live);
      expect(callIsPair(group), isFalse);
      expect(callMediaStageOf(state(status: 'ringing', people: {me: 'joined', bob: 'invited'}), me: me, mediaLive: false, remotePresent: false),
          CallMediaStage.ringing);
    });

    test('cúp khi chưa từng có tiếng: không ghi thời lượng "đã nói"', () async {
      final f = CallFlow();
      await f.startCall();
      f.controller.onState(state(people: {me: 'joined', bob: 'joined'}, media: CallMedia.audio));
      f.api.endAck = const CallAck.fail('done', '');
      await f.controller.hangup();
      expect(f.controller.ended!.text, 'Cuộc gọi đã kết thúc.');
      expect(f.marks, contains('ended_local hangup inCall connecting'));
    });

    test('bên kia cúp khi chưa từng có tiếng: tóm tắt không có thời lượng', () async {
      final f = CallFlow();
      await f.startCall();
      f.controller.onState(state(people: {me: 'joined', bob: 'joined'}, media: CallMedia.audio));
      f.controller.onState(state(status: 'ended', endReason: 'hangup', media: CallMedia.audio));
      expect(f.controller.ended!.text, 'Cuộc gọi đã kết thúc.');
    });
  });

  group('cúp máy không "đơ" khi mạng kém', () {
    test('rời ngay ở máy mình, báo máy chủ ở nền', () async {
      final slow = Completer<CallAck>();
      final api = _SlowEndApi(slow.future);
      final c = CallController(me: me, api: api, createRoom: (h) => ScriptRoom(h, 1, [], connectOk)..remotes = [remote(ice: true, audio: true)], timings: fastTimings);
      api.restAccept = (_) => CallAcceptResult(
            ack: CallAck.ok(state(initiator: bob, people: {bob: 'joined', me: 'joined'}, media: CallMedia.audio)),
            token: const CallTokenResponse(url: 'wss://lk', token: 'rest', identity: me, isHost: false),
          );
      await c.beginAcceptRemote('c1', withPreview: false);
      expect(c.phase, CallPhase.inCall);
      final done = c.hangup();
      await wait(5);
      expect(c.phase, CallPhase.ended, reason: 'không chờ máy chủ trả lời');
      expect(c.ended!.text, startsWith('Cuộc gọi đã kết thúc ·'));
      slow.complete(const CallAck.fail('done', ''));
      await done;
      c.dispose();
    });
  });

  group('mất phòng giữa cuộc (đổi mạng, mất sóng): vào lại, không cúp oan', () {
    Future<CallFlow> inCall(List<ConnectScript> scripts) async {
      final f = CallFlow(scripts: scripts)..nextRemotes = [remote(ice: true, audio: true)];
      await f.acceptRemote();
      expect(f.controller.phase, CallPhase.inCall);
      return f;
    }

    test('lượt vào lại đầu hỏng hết → lượt sau vào được: cuộc gọi vẫn tiếp tục, giờ không reset', () async {
      final fail = connectFail(CallRoomConnectException.offline);
      final f = await inCall([connectOk, fail, fail, fail, connectOk]);
      final started = f.controller.talkStartedAt;
      f.room.handlers.onDisconnected(CallRoomExit.lost);
      expect(f.controller.connection, CallConnection.reconnecting);
      await wait(200);
      expect(f.controller.phase, CallPhase.inCall);
      expect(f.controller.connection, CallConnection.connected);
      expect(f.rooms.length, 5);
      expect(f.controller.talkStartedAt, started);
      expect(f.marks, contains('reconnected rejoin'));
      expect(f.api.calls.where((x) => x == 'end:c1'), isEmpty, reason: 'không rời cuộc ở máy chủ khi đang vào lại');
    });

    test('vào lại theo lựa chọn hiện tại (đã tắt micro thì vẫn tắt), giữ chế độ CallKit', () async {
      final f = await inCall([connectOk, connectOk]);
      await f.controller.toggleMic();
      expect(f.controller.micOn, isFalse);
      f.room.handlers.onDisconnected(CallRoomExit.lost);
      await wait(100);
      expect(f.rooms.length, 2);
      expect(f.room.joinedWith!.micOn, isFalse);
      expect(f.room.joinedWith!.callKit, isTrue);
    });

    test('máy chủ báo cuộc đã kết thúc trong lúc mất phòng → tóm tắt bình thường, không "mất kết nối"', () async {
      final f = await inCall([connectOk]);
      f.api.heartbeatAck = (_) => CallAck.ok(state(status: 'ended', endReason: 'hangup', initiator: bob, people: {bob: 'left', me: 'left'}));
      f.room.handlers.onDisconnected(CallRoomExit.lost);
      await wait(60);
      expect(f.controller.phase, CallPhase.ended);
      expect(f.controller.ended!.reason, 'hangup');
    });

    test('lần nối bị bỏ dở nối MUỘN và đẩy phiên đang tốt ra (cùng tài khoản): vào lại, không kết thúc cuộc', () async {
      final hung = Completer<void>();
      final f = CallFlow(scripts: [(room) => hung.future, connectOk, connectOk])..nextRemotes = [remote(ice: true, audio: true)];
      await f.acceptRemote();
      expect(f.controller.phase, CallPhase.inCall);
      expect(f.rooms.length, 2);
      f.room.handlers.onDisconnected(CallRoomExit.replaced);
      await wait(80);
      expect(f.controller.phase, CallPhase.inCall);
      expect(f.rooms.length, 3, reason: 'coi là mất phòng → vào lại (đẩy lần nối cũ ra)');
      hung.complete();
      await wait(10);
    });

    test('tài khoản vừa vào phòng ở thiết bị khác: dừng, KHÔNG vào lại (không đẩy qua đẩy lại)', () async {
      final f = await inCall([connectOk]);
      f.room.handlers.onDisconnected(CallRoomExit.replaced);
      await wait(60);
      expect(f.controller.phase, CallPhase.ended);
      expect(f.controller.ended!.text, contains('thiết bị khác'));
      expect(f.rooms.length, 1);
    });

    test('nối lại xong: áp lại loa, bật lại micro nếu micro đã mất', () async {
      final f = await inCall([connectOk]);
      final before = f.room.speakerCalls.length;
      f.room.handlers.onConnection(CallConnection.reconnecting);
      expect(f.controller.connection, CallConnection.reconnecting);
      f.room.mic = false;
      f.room.handlers.onConnection(CallConnection.connected);
      await wait(20);
      expect(f.room.speakerCalls.length, greaterThan(before));
      expect(f.room.micCalls, contains(true));
      expect(f.marks, containsAll(['reconnecting livekit', 'reconnected livekit']));
    });
  });

  group('gọi lại sau khi không kết nối được', () {
    test('đích gọi lại: chat nội bộ, nhân viên gọi khách, khách gọi doanh nghiệp, họp thì không', () {
      expect(callBackTarget(state(), me: me), 'conv1');
      final connect = CallState.tryParse({
        'callId': 'c9',
        'media': 'audio',
        'initiatorId': 'staff',
        'participants': [
          {'userId': 'staff', 'status': 'joined'},
          {'userId': 'cus', 'status': 'joined'},
        ],
        'connect': {'conversationId': 'cv1', 'customerId': 'cus'},
      })!;
      expect(callBackTarget(connect, me: 'staff'), '${kConnectCallPrefix}cv1');
      expect(callBackTarget(connect, me: 'cus'), 'cv1');
      final meeting = CallState.tryParse({
        'callId': 'm1',
        'initiatorId': me,
        'participants': const [],
        'meeting': {'id': 'mt1', 'code': 'abc'},
      })!;
      expect(callBackTarget(meeting, me: me), isNull);
    });

    test('bấm Gọi lại: sang thẳng màn xem trước trên cùng màn hình (không về rảnh rồi mở lại)', () async {
      final f = CallFlow(scripts: [connectFail(CallRoomConnectException.failed)]);
      await f.startCall();
      expect(f.controller.phase, CallPhase.ended);
      final phases = <CallPhase>[];
      f.controller.addListener(() => phases.add(f.controller.phase));
      expect(f.controller.restartAfterEnded('conv1', CallMedia.audio, 'Bob'), isTrue);
      expect(f.controller.phase, CallPhase.preview);
      expect(phases, isNot(contains(CallPhase.idle)));
    });
  });

  group('đo đạc: không bao giờ làm chậm/hỏng cuộc gọi', () {
    test('các mốc của một lần nhận theo đúng thứ tự', () async {
      final f = CallFlow()..nextRemotes = [remote(ice: true, audio: true)];
      await f.acceptRemote();
      final stages = [for (final m in f.marks) m.split(' ').first];
      expect(stages, containsAllInOrder(['answer_tapped', 'accept_ok', 'token_ok', 'room_connecting', 'room_connected', 'remote_audio']));
      expect(f.marks.first, 'answer_tapped callkit');
    });

    test('bộ gom: gửi theo lô ≤ 20, mốc quan trọng gửi ngay, 404 thì tắt hẳn, lỗi của nơi gửi bị nuốt', () async {
      final sink = _Sink();
      final t = CallTelemetry(
        sink: sink,
        context: () async => const CallTelemetryContext(platform: 'ios', appVersion: '1.4.5+38', network: 'wifi'),
        debounce: const Duration(milliseconds: 20),
      );
      for (var i = 0; i < 25; i++) {
        t.record('c1', CallTelemetryStage.roomConnecting, detail: 'attempt=$i');
      }
      await t.flush('c1');
      expect(sink.bodies.length, 2);
      expect((sink.bodies[0]['events'] as List).length, 20);
      expect((sink.bodies[1]['events'] as List).length, 5);
      expect(sink.bodies[0]['platform'], 'ios');
      expect(sink.bodies[0]['appVersion'], '1.4.5+38');
      expect(sink.bodies[0]['network'], 'wifi');
      final first = (sink.bodies[0]['events'] as List).first as Map;
      expect(first['stage'], 'room_connecting');
      expect(DateTime.tryParse(first['at'] as String)!.isUtc, isTrue);

      sink.bodies.clear();
      t.record('c1', CallTelemetryStage.remoteAudio);
      await wait(5);
      expect(sink.bodies.length, 1, reason: 'mốc quan trọng gửi ngay');

      sink.throwNext = true;
      t.record('c1', CallTelemetryStage.endedLocal);
      await wait(5);
      expect(t.disabled, isFalse);

      sink.status = 404;
      t.record('c1', CallTelemetryStage.endedLocal);
      await wait(5);
      expect(t.disabled, isTrue);
      sink.bodies.clear();
      t.record('c1', CallTelemetryStage.endedLocal);
      await wait(30);
      expect(sink.bodies, isEmpty);
    });

    test('nơi gửi treo (máy chủ không trả lời): cuộc gọi vẫn nối như thường, ghi mốc không chờ mạng', () async {
      final t = CallTelemetry(
        sink: _HangingSink(),
        context: () async => const CallTelemetryContext(platform: 'android', appVersion: 'x', network: 'cellular'),
      );
      final f = CallFlow()..nextRemotes = [remote(ice: true, audio: true)];
      f.controller.onTelemetry = (callId, stage, {detail, at}) => t.record(callId, stage, detail: detail, at: at);
      final clock = Stopwatch()..start();
      await f.acceptRemote();
      expect(f.controller.phase, CallPhase.inCall);
      expect(f.controller.mediaStage, CallMediaStage.live);
      expect(clock.elapsedMilliseconds, lessThan(1500), reason: 'không lần gửi nào được chặn luồng cuộc gọi');
    });

    test('mốc lạ / không có id cuộc bị bỏ', () async {
      final sink = _Sink();
      final t = CallTelemetry(sink: sink, context: () async => const CallTelemetryContext(platform: 'ios', appVersion: 'x', network: 'wifi'));
      t.record('', CallTelemetryStage.endedLocal);
      t.record('c1', 'made_up_stage');
      await t.flush();
      expect(sink.bodies, isEmpty);
    });

    test('chi tiết được làm sạch: không thẻ, không địa chỉ, không email/số điện thoại, ≤ 200 ký tự', () {
      expect(sanitizeCallTelemetryDetail('ws failed wss://lk.example.com/rtc?access_token=abc.def.ghi'), isNot(contains('access_token')));
      expect(sanitizeCallTelemetryDetail('token=eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxMjM0NTY3ODkwIn0.dozjgNryP4J3jVmNHl0w5N_XgL0n3I9PlFUP0THsR8U'),
          isNot(contains('eyJ')));
      expect(sanitizeCallTelemetryDetail('user a.b@example.com called 0912345678'), allOf(isNot(contains('@')), isNot(contains('0912345678'))));
      expect(sanitizeCallTelemetryDetail('ab ' * 200)!.length, kCallTelemetryDetailMax);
      expect(sanitizeCallTelemetryDetail('x' * 500), '<redacted>', reason: 'chuỗi dài liền mạch trông như thẻ');
      expect(sanitizeCallTelemetryDetail('attempt=2 ms=1234'), 'attempt=2 ms=1234');
      expect(sanitizeCallTelemetryDetail('   '), isNull);
    });

    test('loại mạng theo hợp đồng', () {
      expect(callTelemetryNetwork(['wifi', 'mobile']), 'wifi');
      expect(callTelemetryNetwork(['mobile']), 'cellular');
      expect(callTelemetryNetwork(['ethernet']), 'ethernet');
      expect(callTelemetryNetwork(['none']), 'none');
      expect(callTelemetryNetwork(const []), 'unknown');
      expect(callTelemetryNetwork(['vpn']), 'unknown');
    });
  });
}

class _Sink implements CallTelemetrySink {
  final bodies = <Map<String, dynamic>>[];
  int status = 204;
  bool throwNext = false;

  @override
  Future<int?> post(String callId, Map<String, dynamic> body) async {
    if (throwNext) {
      throwNext = false;
      throw StateError('network');
    }
    bodies.add(body);
    return status;
  }
}

class _HangingSink implements CallTelemetrySink {
  @override
  Future<int?> post(String callId, Map<String, dynamic> body) => Completer<int?>().future;
}

/// API mà `end` trả lời chậm (mạng kém).
class _SlowEndApi extends FakeApi {
  _SlowEndApi(this._end);

  final Future<CallAck> _end;

  @override
  Future<CallAck> end(String callId, {bool all = false}) async {
    calls.add('end:$callId');
    return _end;
  }
}
