import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/call/domain/call_accept_logic.dart';
import 'package:power_quality_analysis/features/call/domain/call_connect_logic.dart';
import 'package:power_quality_analysis/features/call/domain/call_controller.dart';
import 'package:power_quality_analysis/features/call/domain/call_models.dart';
import 'package:power_quality_analysis/features/call/domain/call_room.dart';
import 'package:power_quality_analysis/features/call/domain/call_state_merge.dart';

import 'call_connect_flow_test.dart' show CallFlow, ScriptRoom, connectOk, fastTimings, remote, wait;
import 'call_controller_test.dart' show state, me, bob;

/// Bằng chứng robot e2e trên prod 22/12:
/// 1. REST accept/decline/end KHÔNG phát `call.state` qua socket cho các bên khác → máy thứ 2 cùng tài khoản đổ chuông tới hết giờ,
///    người gọi không biết bên kia đã nghe/từ chối/cúp (chỉ nhờ nhịp tim / phòng LiveKit). Sau khi máy chủ sửa, các gói này sẽ tới
///    thêm → xử lý phải chịu được gói lặp / đến muộn.
/// 2. Hai thiết bị cùng tài khoản cùng "Nghe" → LiveKit đẩy nhau (DUPLICATE_IDENTITY) → máy bị đẩy gửi `end` → chết cả cuộc. Máy chủ
///    sẽ trả 409 `answered_elsewhere` cho thiết bị nhận sau.
/// 3. Máy chủ sẽ kết thúc cuộc "đã nghe mà không vào phòng" sau ~20 s với lý do `join_timeout`.
void main() {
  List<String> endsAndDeclines(CallFlow f) => [for (final c in f.api.calls) if (c.startsWith('end:') || c.startsWith('decline:')) c];

  group('409 answered_elsewhere: nhận sau trên thiết bị thứ hai → rời êm, KHÔNG gửi end/decline', () {
    test('đọc phản hồi 409 (có mã / thân lạ / kiểu Connect)', () {
      for (final body in <Object?>[
        {'ok': false, 'error': 'answered_elsewhere', 'message': 'Đã nhận ở thiết bị khác.'},
        {'code': 'answered_elsewhere'},
        'Conflict',
        null,
        {'ok': false, 'error': 'invalid', 'message': ''},
      ]) {
        final r = parseCallAcceptResponse(status: 409, body: body);
        expect(r.ack.error, kCallAnsweredElsewhere, reason: '$body');
        expect(r.retryable, isFalse, reason: 'không được thử nhận lại');
        expect(r.token, isNull);
        expect(callAcceptGone(r.ack), isTrue);
        expect(callAcceptFailureText(r.ack), contains('thiết bị khác'));
      }
    });

    test('nhận từ CallKit / thông báo: 409 → màn "đã được nhận trên thiết bị khác", không vào phòng, không end/decline', () async {
      final f = CallFlow();
      f.api.restAccept = (_) => parseCallAcceptResponse(status: 409, body: {'ok': false, 'error': 'answered_elsewhere'});
      await f.controller.beginAcceptRemote('c1', withPreview: false, viaCallKit: true, via: 'callkit');
      expect(f.controller.phase, CallPhase.ended);
      expect(f.controller.ended!.reason, kCallEndAnsweredElsewhere);
      expect(f.controller.ended!.text, contains('thiết bị khác'));
      expect(f.rooms, isEmpty);
      expect(endsAndDeclines(f), isEmpty);
      expect(callEndOffersCallBack(f.controller.ended!.reason), isFalse);
    });

    test('nhận từ hộp trong app: 409 → như trên, không end/decline', () async {
      final f = CallFlow();
      f.api.restAccept = (_) => parseCallAcceptResponse(status: 409, body: 'Conflict');
      f.controller.onIncoming(CallIncoming(call: state(status: 'ringing', initiator: bob, people: {bob: 'joined', me: 'invited'}), ringTimeout: kCallRingTimeout));
      await f.controller.beginAccept();
      expect(f.controller.phase, CallPhase.ended);
      expect(f.controller.ended!.reason, kCallEndAnsweredElsewhere);
      expect(f.controller.error, isNull);
      expect(endsAndDeclines(f), isEmpty);
    });
  });

  group('LiveKit đẩy ra vì cùng danh tính (thiết bị khác của mình vào phòng): rời êm, không gửi end', () {
    test('đang nối thì bị đẩy: dừng ngay, không thử lại (đẩy qua đẩy lại), không end', () async {
      final f = CallFlow(scripts: [
        (ScriptRoom room) async {
          room.signal = true;
          room.handlers.onDisconnected(CallRoomExit.replaced);
          await wait(1000);
        },
        connectOk,
      ]);
      final clock = Stopwatch()..start();
      await f.acceptRemote();
      expect(clock.elapsedMilliseconds, lessThan(800), reason: 'không chờ hết hạn nối');
      expect(f.controller.phase, CallPhase.ended);
      expect(f.controller.ended!.reason, kCallEndAnsweredElsewhere);
      expect(f.rooms.length, 1, reason: 'không thử lại');
      expect(endsAndDeclines(f), isEmpty);
    });

    test('đang nói thì bị đẩy: rời êm ở máy này, không end, không vào lại', () async {
      final f = CallFlow()..nextRemotes = [remote(ice: true, audio: true)];
      await f.acceptRemote();
      f.room.handlers.onDisconnected(CallRoomExit.replaced);
      await wait(60);
      expect(f.controller.phase, CallPhase.ended);
      expect(f.controller.ended!.reason, kCallEndAnsweredElsewhere);
      expect(f.rooms.length, 1);
      expect(endsAndDeclines(f), isEmpty, reason: 'gửi end là giết cả cuộc đang nói ở thiết bị kia');
    });
  });

  group('máy chủ không phát call.state cho thao tác REST: tự hỏi, không đổ chuông tới hết giờ', () {
    const polling = CallTimings(
      heartbeat: Duration(hours: 1),
      answerPoll: Duration(hours: 1),
      incomingPoll: Duration(milliseconds: 20),
      remoteGoneRecheck: Duration(milliseconds: 40),
      mediaWait: Duration(seconds: 5),
    );
    CallIncoming ringing() =>
        CallIncoming(call: state(status: 'ringing', initiator: bob, people: {bob: 'joined', me: 'invited'}), ringTimeout: kCallRingTimeout);

    test('máy thứ hai đang đổ chuông: thiết bị khác của mình đã nghe → tắt chuông, báo "đã nhận ở thiết bị khác"', () async {
      final f = CallFlow(timings: polling);
      final told = <CallState>[];
      f.controller.onServerState = told.add;
      f.api.heartbeatAck = (_) => CallAck.ok(ringing().call);
      f.controller.onIncoming(ringing());
      await wait(30);
      expect(f.controller.incoming, isNotNull, reason: 'máy chủ vẫn báo đang đổ chuông');
      f.api.heartbeatAck = (_) => CallAck.ok(state(initiator: bob, people: {bob: 'joined', me: 'joined'}));
      await wait(60);
      expect(f.controller.incoming, isNull);
      expect(f.controller.notice, contains('thiết bị khác'));
      expect(told, isNotEmpty, reason: 'CallService tắt CallKit với lý do "đã trả lời ở nơi khác"');
      expect(callKitEndReasonFor(told.last, me: me, mine: false), 'elsewhere');
      expect(endsAndDeclines(f), isEmpty);
    });

    test('người gọi huỷ (REST): hỏi thấy cuộc đã kết thúc → tắt chuông, báo nhỡ', () async {
      final f = CallFlow(timings: polling);
      f.controller.onIncoming(ringing());
      f.api.heartbeatAck = (_) => CallAck.ok(state(status: 'ended', endReason: 'cancelled', initiator: bob, people: {bob: 'left', me: 'missed'}));
      await wait(60);
      expect(f.controller.incoming, isNull);
      expect(f.controller.notice, contains('nhỡ'));
    });

    test('hỏi lỗi mạng: chuông vẫn kêu (không tắt nhầm)', () async {
      final f = CallFlow(timings: polling);
      f.controller.onIncoming(ringing());
      f.api.heartbeatAck = (_) => CallAck.offline;
      await wait(80);
      expect(f.controller.incoming, isNotNull);
      f.controller.dismissIncoming();
    });

    test('nhận / từ chối xong thì thôi hỏi', () async {
      final f = CallFlow(timings: polling);
      f.controller.onIncoming(ringing());
      await f.controller.decline();
      final before = f.api.heartbeats;
      await wait(80);
      expect(f.api.heartbeats, before);
    });

    test('người gọi: bên kia cúp bằng REST (không có call.state) → rời phòng LiveKit → hỏi ngay, kết thúc gọn', () async {
      final f = CallFlow(timings: polling);
      await f.startCall();
      f.controller.onState(state(people: {me: 'joined', bob: 'joined'}, media: CallMedia.audio));
      f.room.remotes = [remote(ice: true, audio: true)];
      f.room.handlers.onChange();
      expect(f.controller.mediaStage, CallMediaStage.live);
      f.api.heartbeatAck = (_) => CallAck.ok(state(status: 'ended', endReason: 'hangup', media: CallMedia.audio, people: {me: 'joined', bob: 'left'}));
      f.room.remotes = const [];
      f.room.handlers.onChange();
      await wait(20);
      expect(f.controller.phase, CallPhase.ended);
      expect(f.controller.ended!.text, startsWith('Cuộc gọi đã kết thúc'));
    });

    test('bên kia chỉ rớt mạng (máy chủ báo cuộc còn): giữ cuộc gọi', () async {
      final f = CallFlow(timings: polling);
      await f.startCall();
      f.controller.onState(state(people: {me: 'joined', bob: 'joined'}, media: CallMedia.audio));
      f.room.remotes = [remote(ice: true, audio: true)];
      f.room.handlers.onChange();
      f.api.heartbeatAck = (_) => CallAck.ok(state(people: {me: 'joined', bob: 'joined'}, media: CallMedia.audio));
      f.room.remotes = const [];
      f.room.handlers.onChange();
      await wait(80);
      expect(f.controller.phase, CallPhase.inCall);
    });
  });

  group('gói lặp / đến muộn (sau khi máy chủ phát thêm sự kiện) không cúp nhầm, không đổ chuông lại', () {
    test('call.incoming lặp của cuộc vừa từ chối / vừa nhận ở máy khác: không đổ chuông lại', () async {
      final f = CallFlow();
      final incoming = CallIncoming(call: state(status: 'ringing', initiator: bob, people: {bob: 'joined', me: 'invited'}), ringTimeout: kCallRingTimeout);
      f.controller.onIncoming(incoming);
      await f.controller.decline();
      f.controller.onIncoming(incoming);
      expect(f.controller.incoming, isNull);

      f.controller.onIncoming(CallIncoming(call: state(callId: 'c2', status: 'ringing', initiator: bob, people: {bob: 'joined', me: 'invited'}), ringTimeout: kCallRingTimeout));
      f.controller.onState(state(callId: 'c2', initiator: bob, people: {bob: 'joined', me: 'joined'}));
      expect(f.controller.incoming, isNull);
      f.controller.onIncoming(CallIncoming(call: state(callId: 'c2', status: 'ringing', initiator: bob, people: {bob: 'joined', me: 'invited'}), ringTimeout: kCallRingTimeout));
      expect(f.controller.incoming, isNull, reason: 'gói đến muộn sau khi đã nhận ở máy khác');
    });

    test('người nhận: gói cũ ghi mình còn "được mời" đến sau khi đã nhận → bỏ, không lùi trạng thái', () async {
      final f = CallFlow()..nextRemotes = [remote(ice: true, audio: true)];
      await f.acceptRemote();
      expect(f.controller.call!.statusOf(me), 'joined');
      f.controller.onState(state(status: 'ringing', initiator: bob, people: {bob: 'joined', me: 'invited'}, media: CallMedia.audio));
      expect(f.controller.call!.statusOf(me), 'joined');
      expect(f.controller.phase, CallPhase.inCall);
      expect(callStateRegressesMe(state(initiator: bob), state(status: 'ringing', initiator: bob, people: {bob: 'joined', me: 'invited'}), me: me), isTrue);
    });

    test('gói "đã kết thúc" lặp: chỉ xử lý một lần, không lỗi', () async {
      final f = CallFlow()..nextRemotes = [remote(ice: true, audio: true)];
      await f.acceptRemote();
      final ended = state(status: 'ended', endReason: 'hangup', initiator: bob, people: {bob: 'left', me: 'left'});
      f.controller.onState(ended);
      final text = f.controller.ended!.text;
      f.controller.onState(ended);
      expect(f.controller.phase, CallPhase.ended);
      expect(f.controller.ended!.text, text);
      expect(endsAndDeclines(f), isEmpty);
    });

    test('gói "đã nhận" lặp ở người gọi: không đặt lại đồng hồ, không quay về "Đang kết nối"', () async {
      final f = CallFlow();
      await f.startCall();
      final answered = state(people: {me: 'joined', bob: 'joined'}, media: CallMedia.audio);
      f.controller.onState(answered);
      f.room.remotes = [remote(ice: true, audio: true)];
      f.room.handlers.onChange();
      final started = f.controller.talkStartedAt;
      f.controller.onState(answered);
      f.controller.onState(answered);
      expect(f.controller.talkStartedAt, started);
      expect(f.controller.mediaStage, CallMediaStage.live);
    });
  });

  group('join_timeout của máy chủ (đã nghe mà không vào được phòng ~20 s)', () {
    test('người gọi: câu rõ ràng có tên người nghe + Gọi lại', () async {
      final f = CallFlow(timings: fastTimings);
      await f.startCall();
      f.controller.onState(state(people: {me: 'joined', bob: 'joined'}, media: CallMedia.audio));
      f.controller.onState(state(status: 'ended', endReason: kCallEndJoinTimeout, media: CallMedia.audio, people: {me: 'joined', bob: 'left'}));
      expect(f.controller.phase, CallPhase.ended);
      expect(f.controller.ended!.reason, kCallEndJoinTimeout);
      expect(f.controller.ended!.text, contains('Bob'));
      expect(f.controller.ended!.text, contains('chưa vào được'));
      expect(callEndOffersCallBack(f.controller.ended!.reason), isTrue);
    });

    test('người nhận: câu riêng (máy mình chưa vào kịp)', () async {
      final f = CallFlow()..nextRemotes = [remote()];
      await f.acceptRemote();
      f.controller.onState(state(status: 'ended', endReason: kCallEndJoinTimeout, initiator: bob, people: {bob: 'left', me: 'joined'}));
      expect(f.controller.ended!.text, contains('máy bạn'));
      expect(f.controller.ended!.text, isNot(contains('·')), reason: 'chưa từng có tiếng: không ghi thời lượng');
    });
  });
}
