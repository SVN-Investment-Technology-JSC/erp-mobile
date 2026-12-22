import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/call/domain/call_controller.dart';
import 'package:power_quality_analysis/features/call/domain/call_models.dart';
import 'package:power_quality_analysis/features/call/domain/call_push_coordinator.dart';
import 'package:power_quality_analysis/features/call/domain/call_room.dart';
import 'package:power_quality_analysis/features/call/domain/call_state_merge.dart';

import 'call_controller_test.dart' show FakeApi, FakeRoom, bob, carol, me, state;
import 'call_push_coordinator_test.dart' show FakePresenter, MemoryStore;

/// Phòng LiveKit giả mà bên kia CHƯA vào (bật [bobHere] khi họ vào).
class LobbyRoom extends FakeRoom {
  LobbyRoom(super.handlers);

  bool bobHere = false;

  @override
  List<CallParticipantView> participants() => [
        CallParticipantView(identity: me, name: 'Tôi', isLocal: true, micOn: mic),
        if (bobHere)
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
}

CallController controllerWith(FakeApi api, void Function(LobbyRoom room) onRoom, {CallTimings? timings}) {
  final c = CallController(
    me: me,
    api: api,
    createRoom: (h) {
      final room = LobbyRoom(h);
      onRoom(room);
      return room;
    },
    timings: timings ?? const CallTimings(heartbeat: Duration(hours: 1), answerPoll: Duration(hours: 1)),
  );
  c.setConfig(const CallConfig(enabled: true, maxParticipants: 25));
  return c;
}

void main() {
  group('callStateAdvances: chỉ áp trạng thái máy chủ khi MỚI hơn', () {
    final ringing = state(status: 'ringing', people: {me: 'joined', bob: 'invited'});

    test('có người bắt máy / cuộc kết thúc / có người rời → mới hơn', () {
      expect(callStateAdvances(ringing, state(people: {me: 'joined', bob: 'joined'})), isTrue);
      expect(callStateAdvances(ringing, state(status: 'ended', endReason: 'timeout', people: {me: 'left', bob: 'missed'})), isTrue);
      expect(callStateAdvances(state(), state(people: {me: 'joined', bob: 'left'})), isTrue);
      expect(callStateAdvances(state(), state(people: {me: 'joined', bob: 'joined', carol: 'invited'})), isTrue);
    });

    test('giống hệt / cũ hơn / khác cuộc / bản đang giữ đã kết thúc → không áp', () {
      expect(callStateAdvances(state(), state()), isFalse);
      expect(callStateAdvances(state(), ringing), isFalse, reason: 'bob lùi từ joined về invited = gói cũ');
      expect(callStateAdvances(state(people: {me: 'joined', bob: 'joined', carol: 'invited'}), state()), isFalse,
          reason: 'thiếu người đã có = gói cũ');
      expect(callStateAdvances(ringing, state(callId: 'c2')), isFalse);
      expect(callStateAdvances(state(status: 'ended', endReason: 'hangup'), state()), isFalse);
    });
  });

  group('callAnsweredByMedia: người được mời đã vào phòng thì coi như đã bắt máy', () {
    final ringing = state(status: 'ringing', people: {me: 'joined', bob: 'invited', carol: 'invited'});
    final now = DateTime.utc(2026, 12, 18, 1, 0, 0);

    test('đánh dấu đúng người có mặt (không phân biệt hoa thường), cuộc thành active, có giờ bắt máy', () {
      final answered = callAnsweredByMedia(ringing, [bob.toUpperCase()], me: me, now: now)!;
      expect(answered.status, 'active');
      expect(answered.answeredAt, now.toIso8601String());
      expect(answered.statusOf(bob), 'joined');
      expect(answered.statusOf(carol), 'invited');
    });

    test('chỉ có mình / đã có giờ bắt máy / họp bằng link → không đổi', () {
      expect(callAnsweredByMedia(ringing, [me], me: me, now: now), isNull);
      expect(callAnsweredByMedia(state(), [bob], me: me, now: now), isNull);
      final meeting = CallState(
        callId: 'm1',
        conversationId: '',
        media: CallMedia.video,
        initiatorId: me,
        hostId: me,
        mode: 'room',
        status: 'active',
        participants: const [CallParticipant(userId: me, status: 'joined'), CallParticipant(userId: bob, status: 'invited')],
        maxParticipants: 25,
        startedAt: '2026-12-05T10:00:00.000Z',
        meetingId: 'mt1',
      );
      expect(callAnsweredByMedia(meeting, [bob], me: me, now: now), isNull);
    });
  });

  group('callKitEndReasonFor: gói trạng thái không được cắt cuộc CallKit máy này đã bấm Nghe', () {
    test('cuộc kết thúc: nhỡ nếu mình chưa nhận mà người gọi huỷ / hết giờ, còn lại là kết thúc', () {
      expect(callKitEndReasonFor(state(status: 'ended', endReason: 'cancelled', initiator: bob, people: {bob: 'left', me: 'missed'}), me: me, mine: false), 'missed');
      expect(callKitEndReasonFor(state(status: 'ended', endReason: 'hangup', initiator: bob, people: {bob: 'left', me: 'left'}), me: me, mine: true), 'ended');
    });

    test('đã nhận ở máy khác (máy này không trong cuộc) → chỉ tắt chuông; máy này đang trong cuộc / còn đổ chuông → không đụng', () {
      final joined = state(initiator: bob, people: {bob: 'joined', me: 'joined'});
      expect(callKitEndReasonFor(joined, me: me, mine: false), 'elsewhere');
      expect(callKitEndReasonFor(joined, me: me, mine: true), isNull);
      expect(callKitEndReasonFor(state(status: 'ringing', initiator: bob, people: {bob: 'joined', me: 'invited'}), me: me, mine: false), isNull);
    });
  });

  group('người gọi không kẹt "Đang gọi..." khi lỡ gói "đã nhận" qua socket', () {
    test('bên kia vào phòng LiveKit → hết "Đang gọi" ngay; gói cũ đến muộn không kéo lại; gói thật thay thế', () async {
      final api = FakeApi();
      late LobbyRoom room;
      final c = controllerWith(api, (r) => room = r);
      c.beginStart('conv1', CallMedia.audio, 'Bob');
      await c.confirmPreview(c.prefs);
      expect(c.phase, CallPhase.inCall);
      expect(c.call!.answeredAt, isNull);

      room.bobHere = true;
      room.handlers.onChange();
      expect(c.call!.answeredAt, isNotNull);
      expect(c.call!.statusOf(bob), 'joined');

      c.onState(state(status: 'ringing', people: {me: 'joined', bob: 'invited'}));
      expect(c.call!.answeredAt, isNotNull, reason: 'gói "đang đổ chuông" cũ không quay về "Đang gọi..."');

      c.onState(state(people: {me: 'joined', bob: 'joined'}));
      expect(c.call!.answeredAt, '2026-12-05T10:00:05.000Z');
      c.dispose();
    });

    test('lỡ `call.state` mà phòng chưa thấy ai: chưa ai bắt máy thì hỏi máy chủ dày, nhịp tim trả "đã nhận" là cập nhật', () async {
      final api = FakeApi()..heartbeatAck = (_) => CallAck.ok(state(status: 'ringing', people: {me: 'joined', bob: 'invited'}));
      final c = controllerWith(api, (_) {}, timings: const CallTimings(heartbeat: Duration(hours: 1), answerPoll: Duration(milliseconds: 15)));
      c.beginStart('conv1', CallMedia.audio, 'Bob');
      await c.confirmPreview(c.prefs);
      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(api.heartbeats, greaterThan(1), reason: 'chưa ai bắt máy: hỏi mỗi nhịp ngắn');
      expect(c.call!.answeredAt, isNull);

      api.heartbeatAck = (_) => CallAck.ok(state(people: {me: 'joined', bob: 'joined'}));
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(c.call!.answeredAt, isNotNull);
      expect(c.call!.statusOf(bob), 'joined');

      final after = api.heartbeats;
      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(api.heartbeats, after, reason: 'đã bắt máy: về nhịp tim thường');
      c.dispose();
    });

    test('nhịp tim trả gói cũ hơn bản đang giữ thì bỏ qua', () async {
      final api = FakeApi()..heartbeatAck = (_) => CallAck.ok(state(status: 'ringing', people: {me: 'joined', bob: 'invited'}));
      final c = controllerWith(api, (_) {}, timings: const CallTimings(heartbeat: Duration(milliseconds: 15)));
      c.beginStart('conv1', CallMedia.audio, 'Bob');
      await c.confirmPreview(c.prefs);
      c.onState(state(people: {me: 'joined', bob: 'joined'}));
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(c.call!.answeredAt, '2026-12-05T10:00:05.000Z');
      expect(c.call!.statusOf(bob), 'joined');
      c.dispose();
    });
  });

  group('app bị tắt / văng giữa cuộc gọi: mở lại thì vào lại cuộc', () {
    test('máy chủ còn giữ mình trong cuộc → vào lại phòng, camera tắt', () async {
      final api = FakeApi()..heartbeatAck = (_) => CallAck.ok(state(initiator: bob, people: {bob: 'joined', me: 'joined'}));
      late LobbyRoom room;
      final c = controllerWith(api, (r) => room = r);
      expect(await c.resumeActive('c1'), isTrue);
      expect(c.phase, CallPhase.inCall);
      expect(api.calls, contains('token:c1'));
      expect(room.connected, isTrue);
      expect(room.joinedWith!.cameraOn, isFalse);
      c.dispose();
    });

    test('đã rời / cuộc đã kết thúc / máy chủ không trả lời → không vào lại', () async {
      for (final ack in [
        CallAck.ok(state(initiator: bob, people: {bob: 'joined', me: 'left'})),
        CallAck.ok(state(status: 'ended', endReason: 'hangup')),
        CallAck.offline,
      ]) {
        final api = FakeApi()..heartbeatAck = (_) => ack;
        final c = controllerWith(api, (_) {});
        expect(await c.resumeActive('c1'), isFalse);
        expect(c.phase, CallPhase.idle);
        expect(api.calls.where((x) => x.startsWith('token:')), isEmpty);
        c.dispose();
      }
    });

    test('cờ "đang trong cuộc gọi" lưu trên máy đọc lại được sau khi khởi động', () async {
      final store = MemoryStore();
      var clock = DateTime.utc(2026, 12, 18, 1);
      final coordinator = CallPushCoordinator(store: store, presenter: FakePresenter(), now: () => clock);
      expect(await coordinator.activeCall(), isNull);
      await coordinator.setActiveCall('c1');
      expect(await coordinator.activeCall(), 'c1');
      clock = clock.add(const Duration(hours: 7));
      expect(await coordinator.activeCall(), isNull, reason: 'cờ quá cũ thì bỏ');
    });
  });
}
