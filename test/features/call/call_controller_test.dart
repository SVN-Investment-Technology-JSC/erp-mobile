import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/call/domain/call_accept_logic.dart';
import 'package:power_quality_analysis/features/call/domain/call_api.dart';
import 'package:power_quality_analysis/features/call/domain/call_audio_logic.dart';
import 'package:power_quality_analysis/features/call/domain/call_controller.dart';
import 'package:power_quality_analysis/features/call/domain/call_files.dart';
import 'package:power_quality_analysis/features/call/domain/call_models.dart';
import 'package:power_quality_analysis/features/call/domain/call_room.dart';
import 'package:power_quality_analysis/features/call/domain/call_session_key.dart';
import 'package:power_quality_analysis/features/call/presentation/call_notifications.dart';
import 'package:power_quality_analysis/features/call/presentation/call_ringer.dart';

const me = 'u-me';
const bob = 'u-bob';
const carol = 'u-carol';

CallState state({
  String callId = 'c1',
  String status = 'active',
  String initiator = me,
  String? host,
  Map<String, String> people = const {me: 'joined', bob: 'joined'},
  String? endReason,
  CallMedia media = CallMedia.video,
}) =>
    CallState(
      callId: callId,
      conversationId: 'conv1',
      media: media,
      initiatorId: initiator,
      hostId: host ?? initiator,
      mode: 'pair',
      status: status,
      participants: [for (final e in people.entries) CallParticipant(userId: e.key, status: e.value)],
      maxParticipants: 25,
      startedAt: '2026-12-05T10:00:00.000Z',
      answeredAt: status == 'ringing' ? null : '2026-12-05T10:00:05.000Z',
      endedAt: status == 'ended' ? '2026-12-05T10:02:10.000Z' : null,
      endReason: endReason,
    );

class FakeApi implements CallApi {
  final calls = <String>[];
  CallAck Function()? inviteAck;
  CallAck Function()? acceptAck;
  CallAck endAck = CallAck.ok(state(status: 'ended', endReason: 'hangup'));
  CallAck Function(int attempt)? heartbeatAck;
  int heartbeats = 0;

  @override
  Future<CallAck> invite(String conversationId, CallMedia media) async {
    calls.add('invite:$conversationId:${media.wire}');
    return inviteAck?.call() ?? CallAck.ok(state(status: 'ringing', people: {me: 'joined', bob: 'invited'}));
  }

  @override
  Future<CallAck> accept(String callId) async {
    calls.add('accept:$callId');
    return acceptAck?.call() ?? CallAck.ok(state(initiator: bob));
  }

  /// `null` = máy chủ cũ (404, chưa có REST accept): bộ điều khiển phải lùi về socket như trước.
  CallAcceptResult Function(int attempt)? restAccept;
  int restAccepts = 0;
  List<CallIncoming> ringingItems = const [];
  int ringingPolls = 0;

  @override
  Future<CallAcceptResult> acceptWithToken(String callId) async {
    restAccepts++;
    final build = restAccept;
    if (build == null) return const CallAcceptResult.unsupported();
    calls.add('rest-accept:$callId');
    return build(restAccepts);
  }

  @override
  Future<CallAck> decline(String callId) async {
    calls.add('decline:$callId');
    return CallAck.ok(state(status: 'ended', endReason: 'declined'));
  }

  @override
  Future<CallAck> end(String callId, {bool all = false}) async {
    calls.add('end:$callId${all ? ':all' : ''}');
    return endAck;
  }

  @override
  Future<CallAck> add(String callId, List<String> userIds) async {
    calls.add('add:${userIds.join(',')}');
    return CallAck.ok(state(people: {me: 'joined', bob: 'joined', for (final u in userIds) u: 'invited'}));
  }

  @override
  Future<CallAck> addPeople(String callId, {List<String> userIds = const [], List<String> customerIds = const []}) async {
    calls.add('addPeople:${userIds.join(',')}|${customerIds.join(',')}');
    return CallAck.ok(state(people: {me: 'joined', bob: 'joined', for (final u in [...userIds, ...customerIds]) u: 'invited'}));
  }

  @override
  Future<CallAck> moderate(String callId, String userId, String action) async {
    calls.add('moderate:$userId:$action');
    return CallAck.ok(state());
  }

  @override
  Future<CallAck> heartbeat(String callId) async {
    heartbeats++;
    return heartbeatAck?.call(heartbeats) ?? CallAck.ok(state());
  }

  @override
  Future<CallTokenResponse> token(String callId) async {
    calls.add('token:$callId');
    return const CallTokenResponse(url: 'wss://lk', token: 't', identity: me, isHost: true);
  }

  @override
  Future<CallConfig?> config() async => const CallConfig(enabled: true, maxParticipants: 25);

  @override
  Future<List<CallIncoming>> ringing() async {
    ringingPolls++;
    return ringingItems;
  }

  @override
  Future<CallAck> joinMeeting(String code) async => CallAck.offline;
}

class FakeRoom implements CallRoom {
  FakeRoom(this.handlers);

  final CallRoomHandlers handlers;
  bool connected = false;
  bool disconnected = false;
  bool mic = false;
  bool camera = false;
  final sentChats = <CallChatMessage>[];
  final sentFiles = <String>[];
  CallJoinMedia? joinedWith;

  @override
  Future<void> connect(String url, String token, CallJoinMedia media) async {
    connected = true;
    joinedWith = media;
    mic = media.micOn;
    camera = media.cameraOn;
  }

  @override
  Future<void> disconnect() async => disconnected = true;

  @override
  bool get signalConnected => connected;

  @override
  Future<void> setMic(bool on) async => mic = on;

  @override
  Future<void> setCamera(bool on, {bool frontCamera = true}) async => camera = on;

  @override
  Future<void> switchCamera({required bool frontCamera}) async {}

  final speakerCalls = <bool>[];
  final routeCalls = <CallAudioRoute>[];
  final muteCalls = <bool>[];

  @override
  Future<void> setSpeaker(bool on) async => speakerCalls.add(on);

  @override
  Future<void> routeAudio(CallAudioRoute route) async => routeCalls.add(route);

  @override
  Future<void> setOutputMuted(bool muted) async => muteCalls.add(muted);

  @override
  Future<void> sendChat(CallChatMessage message) async => sentChats.add(message);

  @override
  Future<void> sendFile({
    required String messageId,
    required String name,
    required String type,
    required Uint8List bytes,
    required void Function(double progress) onProgress,
  }) async {
    onProgress(0.5);
    sentFiles.add('$messageId|$name|$type|${bytes.length}');
  }

  @override
  List<CallParticipantView> participants() => [
        CallParticipantView(identity: me, name: 'Tôi', isLocal: true, micOn: mic, cameraOn: camera),
        const CallParticipantView(
          identity: bob,
          name: 'Bob',
          isLocal: false,
          micOn: true,
          micPublished: true,
          audioReceiving: true,
          mediaConnected: true,
        ),
      ];

  @override
  List<String> activeSpeakers() => const [];

  @override
  bool get micEnabled => mic;

  @override
  bool get cameraEnabled => camera;
}

class Harness {
  Harness({CallTimings timings = const CallTimings(heartbeat: Duration(hours: 1))}) {
    controller = CallController(
      me: me,
      api: api,
      createRoom: (h) => room = FakeRoom(h),
      nameOf: (id) => {bob: 'Bob', carol: 'Carol'}[id] ?? id,
      timings: timings,
      savePrefs: saved.add,
    );
    controller.setConfig(const CallConfig(enabled: true, maxParticipants: 25));
  }

  final api = FakeApi();
  late final CallController controller;
  FakeRoom? room;
  final saved = <CallPrefs>[];

  Future<void> startCall({CallMedia media = CallMedia.video}) async {
    controller.beginStart('conv1', media, 'Bob');
    await controller.confirmPreview(controller.prefs);
  }

  Future<void> acceptIncoming() async {
    controller.onIncoming(CallIncoming(call: state(status: 'ringing', initiator: bob, people: {bob: 'joined', me: 'invited'}), ringTimeout: kCallRingTimeout));
    await controller.beginAccept();
  }
}

CallLocalFile file(String name, int size) =>
    CallLocalFile(name: name, size: size, read: () async => Uint8List(size));

void main() {
  ringbackWavTests();
  group('loa ngoài mặc định và giữ lựa chọn loa', () {
    test('gọi thoại 1-1 → loa trong; gọi video / gọi nhóm → loa ngoài', () {
      final h = Harness();
      h.controller.beginStart('conv1', CallMedia.audio, 'Bob');
      expect(h.controller.prefs.speakerOn, isFalse);
      h.controller.cancelPreview();
      h.controller.beginStart('conv1', CallMedia.video, 'Bob');
      expect(h.controller.prefs.speakerOn, isTrue);
      h.controller.cancelPreview();
      h.controller.beginStart('g1', CallMedia.audio, 'Nhóm', group: true);
      expect(h.controller.prefs.speakerOn, isTrue, reason: 'gọi thoại nhóm mặc định loa ngoài');
    });

    test('nhận cuộc gọi thoại nhóm → loa ngoài, thoại 1-1 → loa trong', () async {
      final h = Harness();
      h.controller.onIncoming(CallIncoming(
        call: state(status: 'ringing', initiator: bob, media: CallMedia.audio, people: {bob: 'joined', me: 'invited', carol: 'invited'}),
        ringTimeout: kCallRingTimeout,
      ));
      await h.controller.beginAccept(withPreview: true);
      expect(h.controller.prefs.speakerOn, isTrue);
      h.controller.cancelPreview();
      h.controller.onIncoming(CallIncoming(
        call: state(callId: 'c2', status: 'ringing', initiator: bob, media: CallMedia.audio, people: {bob: 'joined', me: 'invited'}),
        ringTimeout: kCallRingTimeout,
      ));
      await h.controller.beginAccept(withPreview: true);
      expect(h.controller.prefs.speakerOn, isFalse);
    });

    test('bật/tắt mic, camera, đổi camera thì áp lại lựa chọn loa đang có', () async {
      final h = Harness();
      await h.startCall(media: CallMedia.audio);
      await h.controller.toggleSpeaker();
      expect(h.controller.prefs.speakerOn, isTrue);
      h.room!.speakerCalls.clear();
      await h.controller.toggleMic();
      await h.controller.toggleCamera();
      await h.controller.switchCamera();
      expect(h.room!.speakerCalls, [true, true, true]);
      expect(h.controller.prefs.speakerOn, isTrue);
    });

    test('menu Loa: chọn loa ngoài / loa trong / tắt loa rồi chọn lại loa', () async {
      final h = Harness();
      await h.startCall(media: CallMedia.audio);
      expect(h.controller.prefs.speakerOn, isFalse);

      await h.controller.selectAudioRoute(CallAudioRoute.speaker);
      expect(h.controller.prefs.speakerOn, isTrue);
      expect(h.controller.prefs.outputMuted, isFalse);
      expect(h.controller.prefs.audioPick, CallAudioRoute.speaker);
      expect(h.room!.speakerCalls.last, isTrue);
      expect(h.room!.routeCalls.last, CallAudioRoute.speaker);
      expect(h.room!.muteCalls.last, isFalse);

      await h.controller.selectAudioRoute(CallAudioRoute.off);
      expect(h.controller.prefs.outputMuted, isTrue);
      expect(h.controller.prefs.speakerOn, isTrue, reason: 'giữ lựa chọn loa cũ để bật lại');
      expect(h.room!.muteCalls.last, isTrue);

      await h.controller.toggleMic(); // đổi thiết bị khác vẫn giữ trạng thái tắt loa
      expect(h.room!.muteCalls.last, isTrue);

      await h.controller.selectAudioRoute(CallAudioRoute.earpiece);
      expect(h.controller.prefs.outputMuted, isFalse);
      expect(h.controller.prefs.speakerOn, isFalse);
      expect(h.room!.muteCalls.last, isFalse);
      expect(h.room!.routeCalls.last, CallAudioRoute.earpiece);
    });
  });
  group('gọi đi', () {
    test('bấm gọi mở màn xem trước, xác nhận thì mời rồi vào phòng LiveKit', () async {
      final h = Harness();
      h.controller.beginStart('conv1', CallMedia.audio, 'Bob');
      expect(h.controller.phase, CallPhase.preview);
      expect(h.controller.prefs.cameraOn, isFalse, reason: 'gọi thoại không tự bật camera');
      expect(h.controller.busy, isTrue);
      await h.controller.confirmPreview(h.controller.prefs);
      expect(h.api.calls, ['invite:conv1:audio', 'token:c1']);
      expect(h.controller.phase, CallPhase.inCall);
      expect(h.room!.connected, isTrue);
      expect(h.controller.isHost, isTrue);
      expect(h.saved, isNotEmpty, reason: 'lựa chọn thiết bị được nhớ cho lần sau');
    });

    test('tính năng chưa bật hoặc đang gọi thì báo lỗi, không mở xem trước', () async {
      final h = Harness();
      h.controller.setConfig(const CallConfig(enabled: false, maxParticipants: 25));
      h.controller.beginStart('conv1', CallMedia.video, 'Bob');
      expect(h.controller.phase, CallPhase.idle);
      expect(h.controller.error, contains('chưa được bật'));
      h.controller.setConfig(const CallConfig(enabled: true, maxParticipants: 25));
      await h.startCall();
      h.controller.beginStart('conv1', CallMedia.video, 'Bob');
      expect(h.controller.error, 'Bạn đang trong một cuộc gọi khác.');
    });

    test('người nhận bận: hiện màn máy bận (không tắt lặng lẽ), không vào phòng', () async {
      final h = Harness();
      h.api.inviteAck = () => const CallAck.fail('busy', 'Người này đang trong một cuộc gọi khác.');
      await h.startCall();
      expect(h.controller.phase, CallPhase.ended);
      expect(h.controller.ended!.text, 'Người này đang trong một cuộc gọi khác.');
      expect(h.controller.ended!.reason, 'busy');
      expect(h.room, isNull);
    });

    test('gọi bị từ chối vì lý do khác: quay về rảnh và báo câu tiếng Việt', () async {
      final h = Harness();
      h.api.inviteAck = () => const CallAck.fail('forbidden', 'Bạn không thuộc cuộc trò chuyện này.');
      await h.startCall();
      expect(h.controller.phase, CallPhase.idle);
      expect(h.controller.error, 'Bạn không thuộc cuộc trò chuyện này.');
      expect(h.room, isNull);
    });

    test('gọi người lạ đã tắt "Nhận cuộc gọi từ người lạ" (stranger_calls_off, ERP Connect): báo đúng câu của máy chủ', () async {
      final h = Harness();
      h.api.inviteAck = () => const CallAck.fail('stranger_calls_off', 'Người này chưa nhận cuộc gọi từ người lạ.');
      await h.startCall();
      expect(h.controller.phase, CallPhase.idle);
      expect(h.controller.error, 'Người này chưa nhận cuộc gọi từ người lạ.');
      expect(h.room, isNull);
    });

    test('người nhận từ chối: cuộc kết thúc, phòng đóng', () async {
      final h = Harness();
      await h.startCall();
      h.controller.onState(state(status: 'ended', endReason: 'declined', people: {me: 'joined', bob: 'declined'}));
      expect(h.controller.phase, CallPhase.ended);
      expect(h.controller.ended!.text, 'Người nhận đã từ chối cuộc gọi.');
      expect(h.room!.disconnected, isTrue);
      h.controller.dismissEnded();
      expect(h.controller.phase, CallPhase.idle);
      expect(h.controller.busy, isFalse);
    });

    test('kết thúc bình thường hiện thời lượng', () async {
      final h = Harness();
      await h.startCall();
      h.controller.onState(state(status: 'ended', endReason: 'hangup'));
      expect(h.controller.ended!.text, 'Cuộc gọi đã kết thúc · 02:05');
    });

    test('huỷ màn xem trước khi gọi đi không báo máy chủ', () {
      final h = Harness();
      h.controller.beginStart('conv1', CallMedia.video, 'Bob');
      h.controller.cancelPreview();
      expect(h.controller.phase, CallPhase.idle);
      expect(h.api.calls, isEmpty);
    });
  });

  group('cuộc gọi đến', () {
    test('nhận ngay: chấp nhận rồi vào phòng; cuộc thoại không tự bật camera', () async {
      final h = Harness();
      h.controller.onIncoming(CallIncoming(
        call: state(status: 'ringing', initiator: bob, people: {bob: 'joined', me: 'invited'}, media: CallMedia.audio),
        ringTimeout: kCallRingTimeout,
      ));
      expect(h.controller.incoming, isNotNull);
      expect(h.controller.busy, isTrue);
      await h.controller.beginAccept();
      expect(h.api.calls, ['accept:c1', 'token:c1']);
      expect(h.controller.phase, CallPhase.inCall);
      expect(h.room!.joinedWith!.cameraOn, isFalse);
      expect(h.controller.isHost, isFalse);
    });

    test('ringOn = desktop vẫn đổ chuông trên điện thoại', () {
      final h = Harness();
      final incoming = CallIncoming.tryParse({
        'call': {'callId': 'c1', 'conversationId': 'conv1', 'media': 'video', 'initiatorId': bob, 'hostId': bob, 'status': 'ringing', 'participants': []},
        'ringTimeoutMs': 45000,
        'ringOn': 'desktop',
      })!;
      h.controller.onIncoming(incoming);
      expect(h.controller.incoming, isNotNull);
      expect(h.controller.incoming!.ringOn, 'desktop');
    });

    test('từ chối báo máy chủ và tắt chuông', () async {
      final h = Harness();
      h.controller.onIncoming(CallIncoming(call: state(status: 'ringing', initiator: bob, people: {bob: 'joined', me: 'invited'}), ringTimeout: kCallRingTimeout));
      await h.controller.decline();
      expect(h.api.calls, ['decline:c1']);
      expect(h.controller.incoming, isNull);
      expect(h.controller.phase, CallPhase.idle);
    });

    test('xem trước rồi huỷ coi như từ chối', () async {
      final h = Harness();
      h.controller.onIncoming(CallIncoming(call: state(status: 'ringing', initiator: bob, people: {bob: 'joined', me: 'invited'}), ringTimeout: kCallRingTimeout));
      await h.controller.beginAccept(withPreview: true);
      expect(h.controller.phase, CallPhase.preview);
      expect(h.controller.preview!.isAccept, isTrue);
      h.controller.cancelPreview();
      expect(h.api.calls, ['decline:c1']);
    });

    test('hết chuông: tự tắt dù không nhận được call.state', () async {
      final h = Harness(timings: const CallTimings(incomingGrace: Duration(milliseconds: 5), heartbeat: Duration(hours: 1)));
      h.controller.onIncoming(CallIncoming(call: state(status: 'ringing', initiator: bob, people: {bob: 'joined', me: 'invited'}), ringTimeout: const Duration(milliseconds: 10)));
      expect(h.controller.incoming, isNotNull);
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(h.controller.incoming, isNull);
    });

    test('hết chuông + 3 s mà máy chủ không báo kết thúc: tắt chuông đúng hạn, báo nhỡ một lần; call.state/call.incoming đến muộn không kêu lại', () async {
      final h = Harness(timings: const CallTimings(incomingGrace: Duration(milliseconds: 40), heartbeat: Duration(hours: 1)));
      expect(const CallTimings().incomingGrace, const Duration(seconds: 3), reason: 'mặc định ringTimeout + 3 s');
      final missed = <String>[];
      h.controller.onMissedCall = (c) => missed.add(c.callId);
      final ringing = state(status: 'ringing', initiator: bob, people: {bob: 'joined', me: 'invited'});
      h.controller.onIncoming(CallIncoming(call: ringing, ringTimeout: const Duration(milliseconds: 40)));
      // Cập nhật giữa chừng (vẫn "được mời") không huỷ / kéo dài hẹn giờ.
      await Future<void>.delayed(const Duration(milliseconds: 20));
      h.controller.onState(state(status: 'ringing', initiator: bob, people: {bob: 'joined', me: 'invited', carol: 'invited'}));
      await Future<void>.delayed(const Duration(milliseconds: 40));
      expect(h.controller.incoming, isNotNull, reason: 'chưa hết ringTimeout + grace');
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(h.controller.incoming, isNull);
      expect(h.controller.notice, 'Cuộc gọi video nhỡ từ Bob.');
      expect(missed, ['c1']);
      expect(h.api.calls, isEmpty, reason: 'chỉ tắt ở máy này, không gửi từ chối');

      h.controller.onState(state(status: 'ended', initiator: bob, endReason: 'timeout', people: {bob: 'joined', me: 'missed'}));
      h.controller.onIncoming(CallIncoming(call: ringing, ringTimeout: kCallRingTimeout));
      expect(h.controller.incoming, isNull, reason: 'gói đến muộn của cuộc đã hết chuông');
      expect(missed, ['c1'], reason: 'không báo nhỡ lần hai');
    });

    test('người gọi huỷ: tắt chuông, báo cuộc gọi nhỡ', () {
      final h = Harness();
      h.controller.onIncoming(CallIncoming(call: state(status: 'ringing', initiator: bob, people: {bob: 'joined', me: 'invited'}), ringTimeout: kCallRingTimeout));
      h.controller.onState(state(status: 'ended', initiator: bob, endReason: 'cancelled', people: {bob: 'joined', me: 'missed'}));
      expect(h.controller.incoming, isNull);
      expect(h.controller.notice, 'Cuộc gọi video nhỡ từ Bob.');
    });

    test('đã nhận ở thiết bị khác thì máy này tắt chuông', () {
      final h = Harness();
      h.controller.onIncoming(CallIncoming(call: state(status: 'ringing', initiator: bob, people: {bob: 'joined', me: 'invited'}), ringTimeout: kCallRingTimeout));
      h.controller.onState(state(initiator: bob, people: {bob: 'joined', me: 'joined'}));
      expect(h.controller.incoming, isNull);
      expect(h.controller.notice, contains('thiết bị khác'));
    });

    test('một người một cuộc: đang gọi thì không đổ chuông cuộc khác', () async {
      final h = Harness();
      await h.startCall();
      h.controller.onIncoming(CallIncoming(call: state(callId: 'c2', status: 'ringing', initiator: carol), ringTimeout: kCallRingTimeout));
      expect(h.controller.incoming, isNull);
    });
  });

  group('nhận cuộc gọi từ thông báo (app vừa mở, chưa có call.incoming)', () {
    const fast = CallTimings(
      heartbeat: Duration(hours: 1),
      remoteConnectWait: Duration(milliseconds: 300),
      remoteRetryDelay: Duration(milliseconds: 10),
    );
    CallState invited({String status = 'ringing', Map<String, String>? people, String? endReason, CallMedia media = CallMedia.audio}) =>
        state(status: status, initiator: bob, people: people ?? {bob: 'joined', me: 'invited'}, endReason: endReason, media: media);

    test('bấm Nhận: hiện "đang kết nối", chờ socket nối rồi nhận ngay không qua xem trước', () async {
      final h = Harness(timings: fast);
      h.api.heartbeatAck = (n) => n < 3 ? CallAck.offline : CallAck.ok(invited());
      final done = h.controller.beginAcceptRemote('c1', withPreview: false, callerName: 'Bob');
      expect(h.controller.phase, CallPhase.joining);
      expect(h.controller.isConnectingRemote, isTrue);
      expect(h.controller.remoteCaller, 'Bob');
      await done;
      expect(h.api.heartbeats, 3, reason: 'thử lại tới khi socket nối');
      expect(h.api.calls, ['accept:c1', 'token:c1']);
      expect(h.controller.phase, CallPhase.inCall);
      expect(h.controller.isConnectingRemote, isFalse);
      expect(h.controller.error, isNull);
    });

    test('bấm thân thông báo: vào màn xem trước nhận cuộc gọi, chưa nhận', () async {
      final h = Harness(timings: fast);
      h.api.heartbeatAck = (_) => CallAck.ok(invited(media: CallMedia.video));
      await h.controller.beginAcceptRemote('c1', withPreview: true);
      expect(h.controller.phase, CallPhase.preview);
      expect(h.controller.preview!.isAccept, isTrue);
      expect(h.api.calls, isEmpty);
      await h.controller.confirmPreview(h.controller.prefs);
      expect(h.api.calls, ['accept:c1', 'token:c1']);
      expect(h.controller.phase, CallPhase.inCall);
    });

    test('socket chưa nối kịp trong thời gian chờ: báo lỗi mạng, KHÔNG báo "đã kết thúc"', () async {
      final h = Harness(timings: fast);
      h.api.heartbeatAck = (_) => CallAck.offline;
      await h.controller.beginAcceptRemote('c1', withPreview: false);
      expect(h.controller.phase, CallPhase.ended);
      expect(h.controller.ended!.text, CallAck.offline.message);
      expect(h.controller.ended!.text, isNot(contains('kết thúc')));
      expect(h.api.calls, isEmpty);
    });

    test('cuộc gọi đã kết thúc / người gọi đã huỷ: báo rõ', () async {
      final h = Harness(timings: fast);
      h.api.heartbeatAck = (_) => CallAck.ok(invited(status: 'ended', endReason: 'cancelled'));
      await h.controller.beginAcceptRemote('c1');
      expect(h.controller.phase, CallPhase.ended);
      expect(h.controller.ended!.text, contains('đã kết thúc'));
      expect(h.api.calls, isEmpty);
    });

    test('cuộc gọi không còn (not_found): báo đã kết thúc', () async {
      final h = Harness(timings: fast);
      h.api.heartbeatAck = (_) => const CallAck.fail('not_found', 'Cuộc gọi không còn.');
      await h.controller.beginAcceptRemote('c1');
      expect(h.controller.ended!.text, contains('đã kết thúc'));
    });

    test('đã nhận ở thiết bị khác của mình: báo đúng câu đó', () async {
      final h = Harness(timings: fast);
      h.api.heartbeatAck = (_) => CallAck.ok(invited(status: 'active', people: {bob: 'joined', me: 'joined'}));
      await h.controller.beginAcceptRemote('c1', withPreview: false);
      expect(h.controller.phase, CallPhase.ended);
      expect(h.controller.ended!.text, 'Cuộc gọi này đã được nhận ở một thiết bị khác của bạn.');
      expect(h.api.calls, isEmpty);
    });

    test('đã từ chối trước đó: báo câu riêng', () async {
      final h = Harness(timings: fast);
      h.api.heartbeatAck = (_) => CallAck.ok(invited(people: {bob: 'joined', me: 'declined'}));
      await h.controller.beginAcceptRemote('c1');
      expect(h.controller.ended!.text, 'Bạn đã từ chối hoặc bỏ lỡ cuộc gọi này.');
    });

    test('không thuộc cuộc gọi (forbidden)', () async {
      final h = Harness(timings: fast);
      h.api.heartbeatAck = (_) => const CallAck.fail('forbidden', 'Bạn không thuộc cuộc gọi này.');
      await h.controller.beginAcceptRemote('c1');
      expect(h.controller.ended!.text, 'Bạn không thuộc cuộc gọi này.');
    });

    test('socket đã báo call.incoming đúng cuộc này: dùng hộp đang hiện, không hỏi lại', () async {
      final h = Harness(timings: fast);
      h.controller.onIncoming(CallIncoming(call: invited(), ringTimeout: kCallRingTimeout));
      await h.controller.beginAcceptRemote('c1', withPreview: false);
      expect(h.api.heartbeats, 0);
      expect(h.api.calls, ['accept:c1', 'token:c1']);
      expect(h.controller.phase, CallPhase.inCall);
    });

    test('đang trong cuộc gọi khác thì bỏ qua yêu cầu nhận', () async {
      final h = Harness(timings: fast);
      await h.startCall();
      final before = h.api.calls.length;
      await h.controller.beginAcceptRemote('c9');
      expect(h.api.heartbeats, 0);
      expect(h.api.calls.length, before);
      expect(h.controller.phase, CallPhase.inCall);
    });

    test('bấm rời trong lúc "đang kết nối": từ chối và về rảnh, không nhảy sang màn khác', () async {
      final h = Harness(timings: const CallTimings(
        heartbeat: Duration(hours: 1),
        remoteConnectWait: Duration(seconds: 5),
        remoteRetryDelay: Duration(milliseconds: 10),
      ));
      h.api.heartbeatAck = (_) => CallAck.offline;
      final pending = h.controller.beginAcceptRemote('c1');
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await h.controller.hangup();
      await pending;
      expect(h.controller.phase, CallPhase.idle);
      expect(h.controller.isConnectingRemote, isFalse);
      expect(h.api.calls, ['decline:c1']);
    });
  });

  group('chủ phòng và kết thúc', () {
    test('tắt mic người khác, mời thêm người, kết thúc cho tất cả', () async {
      final h = Harness();
      await h.startCall();
      await h.controller.moderate(bob, 'mute');
      expect(h.controller.notice, 'Đã tắt micro của Bob.');
      expect(await h.controller.addPeople([carol]), isTrue);
      expect(h.controller.call!.statusOf(carol), 'invited');
      await h.controller.endForAll();
      expect(h.api.calls, containsAll(['moderate:$bob:mute', 'add:$carol', 'end:c1:all']));
      h.controller.onState(state(status: 'ended', endReason: 'host_ended'));
      expect(h.controller.ended!.text, 'Chủ phòng đã kết thúc cuộc gọi.');
    });

    test('chuyển quyền chủ phòng: máy chủ đổi hostId thì mình không còn là chủ phòng', () async {
      final h = Harness();
      await h.startCall();
      expect(h.controller.isHost, isTrue);
      h.controller.onState(state(host: bob));
      expect(h.controller.isHost, isFalse);
    });

    test('bị mời ra khỏi phòng: dọn phòng, báo đã rời', () async {
      final h = Harness();
      await h.acceptIncoming();
      h.controller.onState(state(initiator: bob, people: {bob: 'joined', me: 'left', carol: 'joined'}));
      expect(h.controller.phase, CallPhase.ended);
      expect(h.controller.ended!.text, 'Bạn đã rời cuộc gọi.');
      expect(h.room!.disconnected, isTrue);
    });

    test('rời cuộc gọi: báo máy chủ và kết thúc ở máy mình', () async {
      final h = Harness();
      await h.startCall();
      await h.controller.hangup();
      expect(h.api.calls.last, 'end:c1');
      expect(h.controller.phase, CallPhase.ended);
    });
  });

  group('chat trong cuộc gọi', () {
    test('gửi và nhận tin, đếm tin chưa đọc, hết cuộc là xoá sạch', () async {
      final h = Harness();
      await h.startCall();
      await h.controller.sendChat('  xin chào  ');
      expect(h.room!.sentChats.single.text, 'xin chào');
      h.room!.handlers.onChat(const CallChatMessage(id: 'm2', from: bob, text: 'chào', at: '2026-12-05T10:01:00Z'));
      h.room!.handlers.onChat(const CallChatMessage(id: 'm3', from: me, text: 'tin của chính mình vọng lại', at: ''));
      expect(h.controller.chat.map((m) => m.text), ['xin chào', 'chào']);
      expect(h.controller.unreadChat, 1);
      h.controller.setChatOpen(true);
      expect(h.controller.unreadChat, 0);
      h.controller.onState(state(status: 'ended', endReason: 'hangup'));
      expect(h.controller.chat, isEmpty, reason: 'không lưu lịch sử chat cuộc gọi');
    });

    test('gửi tệp: tối đa 5 tệp một lượt', () async {
      final h = Harness();
      await h.startCall();
      await h.controller.sendFiles(List.generate(6, (i) => file('a$i.pdf', 10)));
      expect(h.controller.error, kCallFileTooMany);
      expect(h.room!.sentFiles, isEmpty);
    });

    test('gửi tệp: chặn tệp quá 20 MB, tệp rỗng và loại chạy được; tệp hợp lệ vẫn gửi', () async {
      final h = Harness();
      await h.startCall();
      await h.controller.sendFiles([
        file('lon.zip', kCallFileMaxBytes + 1),
        file('rong.txt', 0),
        file('virus.exe', 100),
        file('trang.html', 100),
        file('bao-cao.pdf', 1234),
      ]);
      expect(h.controller.error, contains('vượt quá 20 MB'));
      expect(h.controller.error, contains('tệp rỗng'));
      expect(h.controller.error, contains('virus.exe: loại tệp này không gửi được'));
      expect(h.controller.error, contains('trang.html'));
      expect(h.room!.sentFiles, hasLength(1));
      expect(h.room!.sentFiles.single, endsWith('|bao-cao.pdf|application/pdf|1234'));
      final message = h.controller.chat.single;
      expect(message.text, isEmpty);
      expect(message.id, startsWith('$me:'));
      expect(h.controller.chatFiles[message.id]!.status, CallFileStatus.ready);
      expect(h.controller.fileBytes(message.id)!.length, 1234);
    });

    test('nhận tệp: chỉ từ người đang trong cuộc, đúng dung lượng thì xem được', () async {
      final h = Harness();
      await h.startCall();
      h.controller.onState(state(people: {me: 'joined', bob: 'joined', carol: 'invited'}));
      final handlers = h.room!.handlers;
      expect(handlers.onFileStart(const CallIncomingFile(id: '$carol:x', from: carol, name: 'a.pdf', size: 10, type: 'application/pdf')), isFalse,
          reason: 'carol không ở trạng thái joined');
      expect(handlers.onFileStart(const CallIncomingFile(id: '$bob:x', from: bob, name: 'a.exe', size: 10, type: '')), isFalse);
      expect(handlers.onFileStart(const CallIncomingFile(id: '$bob:y', from: bob, name: '../../a.pdf', size: 10, type: 'text/html')), isTrue);
      final msg = h.controller.chat.single;
      expect(msg.file!.name, 'a.pdf');
      expect(msg.file!.type, 'application/pdf');
      expect(h.controller.chatFiles['$bob:y']!.available, isFalse, reason: 'không bao giờ tự mở, chưa nhận xong thì chưa xem được');
      handlers.onFileDone('$bob:y', Uint8List(10));
      expect(h.controller.chatFiles['$bob:y']!.status, CallFileStatus.ready);
      expect(h.controller.chatFiles['$bob:y']!.available, isTrue);
      expect(handlers.onFileStart(const CallIncomingFile(id: '$bob:y', from: bob, name: 'b.pdf', size: 10, type: '')), isFalse,
          reason: 'id trùng bị bỏ qua');
      expect(handlers.onFileStart(const CallIncomingFile(id: '$bob:z', from: bob, name: 'c.pdf', size: 10, type: '')), isTrue);
      handlers.onFileDone('$bob:z', Uint8List(9));
      expect(h.controller.chatFiles['$bob:z']!.status, CallFileStatus.failed);
    });
  });

  group('luật tệp và hợp đồng', () {
    test('làm sạch tên tệp và loại nội dung như web', () {
      expect(sanitizeCallFileName('C:\\Users\\x\\bao cao.pdf'), 'bao cao.pdf');
      expect(sanitizeCallFileName('a\u202Efdp.exe'), 'afdp.exe');
      expect(sanitizeCallFileName('...an.txt'), 'an.txt');
      expect(sanitizeCallFileName(''), 'tep');
      final long = '${'a' * 200}.docx';
      expect(sanitizeCallFileName(long).length, 120);
      expect(sanitizeCallFileName(long), endsWith('.docx'));
      expect(callFileTypeOf('x.unknown', 'text/html'), 'application/octet-stream');
      expect(callFileTypeOf('x.unknown', 'application/x-custom'), 'application/x-custom');
      expect(callFileTypeOf('anh.JPG'), 'image/jpeg');
      expect(problemOfCallFile(name: 'script.svg', size: 5), isNotNull);
    });

    test('đọc ack của socket', () {
      expect(CallAck.parse(null).error, 'unavailable');
      expect(CallAck.parse({'ok': false, 'error': 'busy', 'message': 'Bận'}).message, 'Bận');
      final ok = CallAck.parse([
        {'ok': true, 'call': {'callId': 'c9', 'conversationId': 'v', 'media': 'audio', 'initiatorId': me, 'status': 'ringing', 'participants': [{'userId': me, 'status': 'joined'}]}}
      ]);
      expect(ok.ok, isTrue);
      expect(ok.call!.callId, 'c9');
      expect(ok.call!.media, CallMedia.audio);
      expect(ok.call!.statusOf('U-ME'), 'joined');
    });

    test('tin chat trên kênh dữ liệu lấy người gửi từ danh tính LiveKit', () {
      final m = CallChatMessage.fromWire({'id': '1', 'from': 'gia-mao', 'text': 'x', 'at': 'a'}, sender: bob)!;
      expect(m.from, bob);
      expect(m.file, isNull);
      expect(CallChatMessage.fromWire({'id': 1}), isNull);
    });

    test('payload thông báo cuộc gọi', () {
      final parsed = CallNotifications.parsePayload(CallNotifications.payloadFor('incoming', 'c1'))!;
      expect(parsed.kind, 'incoming');
      expect(parsed.callId, 'c1');
      expect(CallNotifications.parsePayload('{"type":"chat"}'), isNull);
    });

    test('nhạc chuông tự sinh là WAV hợp lệ', () {
      final wav = buildCallRingtoneWav();
      expect(String.fromCharCodes(wav.sublist(0, 4)), 'RIFF');
      expect(String.fromCharCodes(wav.sublist(8, 12)), 'WAVE');
      expect(wav.length, greaterThan(44 + 16000));
    });

    test('định dạng thời lượng', () {
      expect(formatCallDuration(const Duration(seconds: 65)), '01:05');
      expect(formatCallDuration(const Duration(hours: 1, minutes: 2, seconds: 3)), '1:02:03');
    });
  });

  group('nhặt cuộc đang đổ chuông (calls/ringing)', () {
    CallIncoming ringing({String callId = 'r1', int ms = 30000, String status = 'invited', String initiator = bob}) => CallIncoming(
          call: state(status: 'ringing', callId: callId, initiator: initiator, people: {initiator: 'joined', me: status}),
          ringTimeout: Duration(milliseconds: ms),
        );

    test('cuộc còn chuông được dựng thành hộp Nhận/Từ chối với thời gian chuông còn lại', () {
      final h = Harness();
      final picked = h.controller.adoptRinging([ringing(ms: 20000)]);
      expect(picked?.call.callId, 'r1');
      expect(h.controller.incoming?.call.callId, 'r1');
      expect(h.controller.incoming?.ringTimeout, const Duration(seconds: 20));
      expect(h.controller.busy, isTrue);
    });

    test('đang bận / đã có hộp thì không nhặt', () async {
      final h = Harness();
      await h.startCall();
      expect(h.controller.adoptRinging([ringing()]), isNull);
      final h2 = Harness();
      h2.controller.adoptRinging([ringing(callId: 'a')]);
      expect(h2.controller.adoptRinging([ringing(callId: 'b')]), isNull);
      expect(h2.controller.incoming?.call.callId, 'a');
    });

    test('socket đã báo cùng callId: không dựng lần hai', () {
      final h = Harness();
      h.controller.onIncoming(ringing());
      expect(h.controller.adoptRinging([ringing()]), isNull);
      expect(h.controller.incoming?.call.callId, 'r1');
    });

    test('cuộc đã từ chối ở máy này thì danh sách đến muộn không dựng lại hộp', () async {
      final h = Harness();
      h.controller.onIncoming(ringing());
      await h.controller.decline();
      expect(h.controller.incoming, isNull);
      expect(h.controller.adoptRinging([ringing()]), isNull);
      expect(h.controller.incoming, isNull);
    });

    test('cuộc đã kết thúc (huỷ/hết giờ) rồi thì không nhặt lại', () {
      final h = Harness();
      h.controller.onIncoming(ringing());
      h.controller.onState(state(callId: 'r1', status: 'ended', endReason: 'timeout', initiator: bob, people: {bob: 'joined', me: 'missed'}));
      expect(h.controller.incoming, isNull);
      expect(h.controller.adoptRinging([ringing()]), isNull);
    });

    test('chuông của người khác/đã nhận ở máy khác/gần hết/nằm trong danh sách bỏ qua: không nhặt', () {
      final h = Harness();
      expect(h.controller.adoptRinging([ringing(status: 'joined')]), isNull);
      expect(h.controller.adoptRinging([ringing(ms: 500)]), isNull);
      expect(h.controller.adoptRinging([ringing(initiator: me)]), isNull);
      expect(h.controller.adoptRinging([ringing()], skip: {'r1'}), isNull);
      expect(h.controller.incoming, isNull);
    });

    test('cuộc đến kết thúc không ai nhận báo onMissedCall (để chống báo trùng với push call.missed)', () {
      final h = Harness();
      final missed = <String>[];
      h.controller.onMissedCall = (c) => missed.add(c.callId);
      h.controller.onIncoming(ringing());
      h.controller.onState(state(callId: 'r1', status: 'ended', endReason: 'cancelled', initiator: bob, people: {bob: 'joined', me: 'missed'}));
      expect(missed, ['r1']);
      expect(h.controller.notice, contains('nhỡ'));
    });
  });
}

void ringbackWavTests() {
  group('Nhạc chờ cho người gọi', () {
    test('một chu kỳ 4 giây, WAV hợp lệ, có tiếng ở giây đầu và im sau đó', () {
      final wav = buildCallRingbackWav();
      expect(String.fromCharCodes(wav.sublist(0, 4)), 'RIFF');
      expect(String.fromCharCodes(wav.sublist(8, 12)), 'WAVE');
      expect(wav.length, 44 + 16000 * 4 * 2);
      final pcm = wav.buffer.asByteData(wav.offsetInBytes + 44);
      var loud = 0;
      for (var i = 0; i < 16000; i += 100) {
        if (pcm.getInt16(i * 2, Endian.little).abs() > 1000) loud++;
      }
      var quiet = 0;
      for (var i = 17000; i < 64000; i += 100) {
        if (pcm.getInt16(i * 2, Endian.little).abs() > 10) quiet++;
      }
      expect(loud, greaterThan(20));
      expect(quiet, 0);
    });
  });

  group('bấm Nghe trên CallKit (iOS) không bị coi là bỏ cuộc gọi', () {
    test('từ lúc bấm Nghe tới khi vào phòng, activeCallId luôn là cuộc đang nhận (kể cả khi máy chủ chưa xác nhận)', () async {
      final h = Harness();
      h.controller.onIncoming(CallIncoming(call: state(status: 'ringing', initiator: bob, people: {bob: 'joined', me: 'invited'}), ringTimeout: kCallRingTimeout));
      expect(h.controller.activeCallId, isNull, reason: 'đang đổ chuông, chưa ở trong cuộc');
      final seen = <String>[];
      var oldFormulaLost = false;
      void listener() {
        final c = h.controller;
        if (c.phase != CallPhase.joining && c.phase != CallPhase.inCall) return;
        seen.add(c.activeCallId ?? 'null');
        // Công thức cũ của _syncCallKit (call ?? remoteCallId) trả null ngay khi bấm Nghe → tắt nhầm màn CallKit vừa nhận.
        if (c.incoming == null && (c.call?.callId ?? c.remoteCallId) == null) oldFormulaLost = true;
      }

      h.controller.addListener(listener);
      await h.controller.beginAccept(viaCallKit: true);
      h.controller.removeListener(listener);
      expect(oldFormulaLost, isTrue, reason: 'tái hiện đúng khoảnh khắc gây lỗi');
      expect(seen, isNotEmpty);
      expect(seen.toSet(), {'c1'}, reason: 'không có lúc nào activeCallId rỗng giữa chừng');
      expect(h.controller.phase, CallPhase.inCall);
      expect(h.controller.activeCallId, 'c1');
    });

    test('hết cuộc gọi thì activeCallId rỗng; gọi đi không mang id cuộc nhận cũ', () async {
      final h = Harness();
      await h.acceptIncoming();
      h.controller.onState(state(status: 'ended', endReason: 'hangup'));
      expect(h.controller.activeCallId, isNull);
    });
  });

  group('khoá phiên cuộc gọi của nhân viên', () {
    test('chỉ theo người dùng: đổi slug -> id công ty không gắn lại (không cúp cuộc đang gọi)', () {
      expect(staffCallSessionKey(loggedIn: true, userId: 'ABC-1'), staffCallSessionKey(loggedIn: true, userId: 'abc-1'));
      expect(staffCallSessionKey(loggedIn: true, userId: 'u1'), 'staff|u1');
      expect(staffCallSessionKey(loggedIn: true, userId: 'u2'), isNot(staffCallSessionKey(loggedIn: true, userId: 'u1')));
      expect(staffCallSessionKey(loggedIn: false, userId: 'u1'), isNull);
      expect(staffCallSessionKey(loggedIn: true, userId: '  '), isNull);
      expect(staffCallSessionKey(loggedIn: true, userId: null), isNull);
    });
  });
}
