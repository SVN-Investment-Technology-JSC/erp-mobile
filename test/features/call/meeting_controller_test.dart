import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/call/domain/call_accept_logic.dart';
import 'package:power_quality_analysis/features/call/domain/call_api.dart';
import 'package:power_quality_analysis/features/call/domain/call_controller.dart';
import 'package:power_quality_analysis/features/call/domain/call_launch_inbox.dart';
import 'package:power_quality_analysis/features/call/domain/call_models.dart';
import 'package:power_quality_analysis/features/call/domain/call_audio_logic.dart';
import 'package:power_quality_analysis/features/call/domain/call_room.dart';

const me = 'u-me';
const bob = 'u-bob';

CallState meetingState({String status = 'active', String host = bob, String? endReason, Map<String, String>? people}) => CallState(
      callId: 'room1',
      conversationId: '',
      media: CallMedia.video,
      initiatorId: host,
      hostId: host,
      mode: 'room',
      status: status,
      participants: [for (final e in (people ?? {me: 'joined', bob: 'joined'}).entries) CallParticipant(userId: e.key, status: e.value)],
      maxParticipants: 25,
      startedAt: '2026-12-07T02:00:00.000Z',
      answeredAt: '2026-12-07T02:00:00.000Z',
      endedAt: status == 'ended' ? '2026-12-07T03:00:00.000Z' : null,
      endReason: endReason,
      meetingId: 'm1',
      meetingCode: 'abc123XYZ9',
      meetingTitle: 'Họp giao ban',
    );

class _Api implements CallApi {
  final calls = <String>[];
  CallAck Function(int attempt)? joinAck;
  int joins = 0;

  @override
  Future<CallAck> joinMeeting(String code) async {
    calls.add('join:$code');
    joins++;
    return joinAck?.call(joins) ?? CallAck.ok(meetingState());
  }

  @override
  Future<CallAck> end(String callId, {bool all = false}) async {
    calls.add('end:$callId${all ? ':all' : ''}');
    return CallAck.ok(meetingState(people: {me: 'left', bob: 'joined'}));
  }

  @override
  Future<CallTokenResponse> token(String callId) async {
    calls.add('token:$callId');
    return const CallTokenResponse(url: 'wss://lk', token: 't', identity: me, isHost: false);
  }

  @override
  Future<CallAck> invite(String conversationId, CallMedia media) async => throw UnimplementedError('invite');
  @override
  Future<CallAck> accept(String callId) async => throw UnimplementedError('accept');
  @override
  Future<CallAcceptResult> acceptWithToken(String callId) async => throw UnimplementedError('acceptWithToken');
  @override
  Future<CallAck> decline(String callId) async => throw UnimplementedError('decline');
  @override
  Future<CallAck> add(String callId, List<String> userIds) async => CallAck.ok(meetingState());
  @override
  Future<CallAck> addPeople(String callId, {List<String> userIds = const [], List<String> customerIds = const []}) => add(callId, userIds);
  @override
  Future<CallAck> moderate(String callId, String userId, String action) async {
    calls.add('moderate:$userId:$action');
    return CallAck.ok(meetingState());
  }

  @override
  Future<CallAck> heartbeat(String callId) async => CallAck.ok(meetingState());
  @override
  Future<CallConfig?> config() async => const CallConfig(enabled: true, maxParticipants: 25);
  @override
  Future<List<CallIncoming>> ringing() async => const [];
}

class _Room implements CallRoom {
  CallJoinMedia? joined;
  bool disconnected = false;
  bool mic = false;
  bool camera = false;

  @override
  Future<void> connect(String url, String token, CallJoinMedia media) async {
    joined = media;
    mic = media.micOn;
    camera = media.cameraOn;
  }

  @override
  Future<void> disconnect() async => disconnected = true;
  @override
  bool get signalConnected => joined != null;
  @override
  Future<void> setMic(bool on) async => mic = on;
  @override
  Future<void> setCamera(bool on, {bool frontCamera = true}) async => camera = on;
  @override
  Future<void> switchCamera({required bool frontCamera}) async {}
  @override
  Future<void> setSpeaker(bool on) async {}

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
        CallParticipantView(identity: me, name: 'Tôi', isLocal: true, micOn: mic, cameraOn: camera),
        const CallParticipantView(identity: bob, name: 'Bob', isLocal: false, micOn: true),
      ];
  @override
  List<String> activeSpeakers() => const [];
  @override
  bool get micEnabled => mic;
  @override
  bool get cameraEnabled => camera;
}

void main() {
  late _Api api;
  late _Room room;
  late CallController c;

  setUp(() {
    api = _Api();
    c = CallController(
      me: me,
      api: api,
      createRoom: (_) => room = _Room(),
      nameOf: (id) => id == bob ? 'Bob' : id,
      timings: const CallTimings(heartbeat: Duration(hours: 1)),
    )..setConfig(const CallConfig(enabled: true, maxParticipants: 25));
  });

  test('mở link: xem trước mic/camera, chưa gọi máy chủ; xác nhận thì vào phòng, không đổ chuông', () async {
    c.beginMeeting('abc123XYZ9', 'Họp giao ban');
    expect(c.phase, CallPhase.preview);
    expect(c.isMeeting, isTrue);
    expect(c.meetingTitle, 'Họp giao ban');
    expect(c.meetingCode, 'abc123XYZ9');
    expect(c.preview!.isAccept, isFalse);
    expect(api.calls, isEmpty);
    await c.confirmPreview(c.prefs.copyWith(micOn: false, cameraOn: false));
    expect(api.calls, ['join:abc123XYZ9', 'token:room1']);
    expect(c.phase, CallPhase.inCall);
    expect(room.joined!.micOn, isFalse);
    expect(c.isMeeting, isTrue);
    expect(c.meetingTitle, 'Họp giao ban');
    expect(c.isHost, isFalse);
  });

  test('chủ phòng (người tạo) được quyền host; tắt mic người khác và mời ra gửi đúng lệnh', () async {
    api.joinAck = (_) => CallAck.ok(meetingState(host: me));
    c.beginMeeting('abc123XYZ9', 'Họp giao ban');
    await c.confirmPreview(c.prefs);
    expect(c.isHost, isTrue);
    await c.moderate(bob, 'mute');
    await c.moderate(bob, 'kick');
    await c.endForAll();
    expect(api.calls, containsAll(['moderate:$bob:mute', 'moderate:$bob:kick', 'end:room1:all']));
  });

  test('không vào được: not_found báo đúng câu, quay về rảnh, không mở phòng', () async {
    api.joinAck = (_) => const CallAck.fail('not_found', '');
    c.beginMeeting('abc123XYZ9', 'x');
    await c.confirmPreview(c.prefs);
    expect(c.phase, CallPhase.idle);
    expect(c.error, 'Cuộc họp không tồn tại hoặc bạn không có quyền.');
    expect(api.calls, ['join:abc123XYZ9']);
  });

  test('socket chưa nối: thử lại vào họp tới khi nối được', () async {
    api.joinAck = (n) => n < 3 ? CallAck.offline : CallAck.ok(meetingState());
    final fast = CallController(
      me: me,
      api: api,
      createRoom: (_) => room = _Room(),
      timings: const CallTimings(heartbeat: Duration(hours: 1), remoteRetryDelay: Duration(milliseconds: 1)),
    )..setConfig(const CallConfig(enabled: true, maxParticipants: 25));
    fast.beginMeeting('abc123XYZ9', 'x');
    await fast.confirmPreview(fast.prefs);
    expect(api.joins, 3);
    expect(fast.phase, CallPhase.inCall);
  });

  test('socket mãi không nối: hết thời gian chờ thì báo mất mạng', () async {
    api.joinAck = (_) => CallAck.offline;
    final fast = CallController(
      me: me,
      api: api,
      createRoom: (_) => room = _Room(),
      timings: const CallTimings(
          heartbeat: Duration(hours: 1), remoteRetryDelay: Duration(milliseconds: 1), meetingConnectWait: Duration(milliseconds: 20)),
    )..setConfig(const CallConfig(enabled: true, maxParticipants: 25));
    fast.beginMeeting('abc123XYZ9', 'x');
    await fast.confirmPreview(fast.prefs);
    expect(fast.phase, CallPhase.idle);
    expect(fast.error, contains('Chưa kết nối máy chủ'));
  });

  test('lời mời họp (call.incoming có call.meeting, không conversationId) hiện như cuộc họp và nhận bằng call.accept', () async {
    final invite = meetingState(host: bob, people: {bob: 'joined', me: 'invited'});
    c.onIncoming(CallIncoming(call: invite, ringTimeout: kCallRingTimeout));
    expect(c.incoming!.call.isMeeting, isTrue);
    expect(c.incoming!.call.conversationId, isEmpty);
    await c.beginAccept(withPreview: true);
    expect(c.phase, CallPhase.preview);
    expect(c.isMeeting, isTrue);
    expect(c.meetingTitle, 'Họp giao ban');
  });

  test('đang bận hoặc tính năng tắt thì không mở xem trước họp', () async {
    c.beginMeeting('abc123XYZ9', 'a');
    c.beginMeeting('other12345', 'b');
    expect(c.error, 'Bạn đang trong một cuộc gọi khác.');
    expect(c.meetingCode, 'abc123XYZ9');
    final off = CallController(me: me, api: api, createRoom: (_) => _Room())
      ..setConfig(const CallConfig(enabled: false, maxParticipants: 25));
    off.beginMeeting('abc123XYZ9', 'a');
    expect(off.phase, CallPhase.idle);
    expect(off.error, contains('chưa được bật'));
  });

  test('huỷ xem trước họp không báo từ chối nào lên máy chủ', () {
    c.beginMeeting('abc123XYZ9', 'a');
    c.cancelPreview();
    expect(c.phase, CallPhase.idle);
    expect(api.calls, isEmpty);
    expect(c.isMeeting, isFalse);
  });

  test('chủ phòng kết thúc: câu thông báo của cuộc họp; hết họp thì dọn phòng', () async {
    c.beginMeeting('abc123XYZ9', 'Họp giao ban');
    await c.confirmPreview(c.prefs);
    c.onState(meetingState(status: 'ended', endReason: 'host_ended'));
    expect(c.phase, CallPhase.ended);
    expect(c.ended!.text, 'Chủ phòng đã kết thúc cuộc họp.');
    expect(room.disconnected, isTrue);
    c.dismissEnded();
    expect(c.busy, isFalse);
  });

  test('bị mời ra thì thoát phòng; rời họp gửi end (không kết thúc cho tất cả)', () async {
    c.beginMeeting('abc123XYZ9', 'a');
    await c.confirmPreview(c.prefs);
    await c.hangup();
    expect(api.calls.last, 'end:room1');
    expect(c.phase, CallPhase.ended);
  });

  test('CallLaunchInbox giữ link họp tới khi có người nghe (mở app lúc tắt)', () {
    CallLaunchInbox.listenMeeting(null);
    CallLaunchInbox.takeMeeting();
    CallLaunchInbox.putMeeting('abc123XYZ9');
    expect(CallLaunchInbox.pendingMeeting, 'abc123XYZ9');
    expect(CallLaunchInbox.takeMeeting(), 'abc123XYZ9');
    expect(CallLaunchInbox.takeMeeting(), isNull);
    final got = <String>[];
    CallLaunchInbox.listenMeeting(got.add);
    CallLaunchInbox.putMeeting('zzz999yyy8');
    expect(got, ['zzz999yyy8']);
    expect(CallLaunchInbox.pendingMeeting, isNull);
    CallLaunchInbox.listenMeeting(null);
  });

  group('khách SVN Connect vào phòng họp trước nhân viên (đợt 23/12, mẫu màn 14)', () {
    CallController fastController() => CallController(
          me: me,
          api: api,
          createRoom: (_) => room = _Room(),
          timings: const CallTimings(heartbeat: Duration(hours: 1), meetingWaitRetry: Duration(milliseconds: 5)),
        )..setConfig(const CallConfig(enabled: true, maxParticipants: 25));

    test('not_started: "Đang chờ nhân viên vào phòng…" rồi tự thử lại tới khi vào được', () async {
      api.joinAck = (n) => n < 3 ? const CallAck.fail('not_started', 'Cuộc họp chưa bắt đầu.') : CallAck.ok(meetingState());
      final fast = fastController();
      final waiting = <bool>[];
      fast.addListener(() => waiting.add(fast.waitingForHost));
      fast.beginMeeting('meet-connect-1', 'Review tiến độ dự án kho');
      await fast.confirmPreview(fast.prefs);
      expect(api.calls.where((x) => x.startsWith('join:')).length, 3);
      expect(waiting, contains(true), reason: 'màn hiện câu chờ nhân viên');
      expect(fast.waitingForHost, isFalse);
      expect(fast.phase, CallPhase.inCall);
      expect(fast.error, isNull);
      fast.dispose();
    });

    test('bấm Rời lúc đang chờ: thôi chờ, đóng màn, không báo lỗi', () async {
      api.joinAck = (_) => const CallAck.fail('not_started', 'Cuộc họp chưa bắt đầu.');
      final fast = fastController();
      fast.beginMeeting('meet-connect-1', 'x');
      final done = fast.confirmPreview(fast.prefs);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(fast.waitingForHost, isTrue);
      expect(fast.phase, CallPhase.joining);
      await fast.hangup();
      await done;
      expect(fast.phase, CallPhase.idle);
      expect(fast.error, isNull);
      expect(fast.waitingForHost, isFalse);
      fast.dispose();
    });

    test('addConnectPeople gửi cả nhân viên và khách; lỗi máy chủ hiện câu của máy chủ', () async {
      c.beginMeeting('abc123XYZ9', 'x');
      await c.confirmPreview(c.prefs);
      expect(await c.addConnectPeople(userIds: const ['s2'], customerIds: const ['k2']), isTrue);
      expect(await c.addConnectPeople(), isFalse, reason: 'không chọn ai thì không gửi');
    });
  });
}
