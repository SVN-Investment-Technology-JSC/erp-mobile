import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/core/realtime/realtime_reconnect_logic.dart';
import 'package:power_quality_analysis/features/auth/presentation/providers/auth_provider.dart';
import 'package:power_quality_analysis/features/call/data/call_api_client.dart';
import 'package:power_quality_analysis/features/call/domain/call_accept_logic.dart';
import 'package:power_quality_analysis/features/call/domain/call_controller.dart';
import 'package:power_quality_analysis/features/call/domain/call_models.dart';
import 'package:power_quality_analysis/features/call/domain/call_room.dart';

import 'call_controller_test.dart' show Harness, state, me, bob;

const _token = {'url': 'wss://lk', 'token': 'tok-1', 'identity': me, 'isHost': false};

Map<String, dynamic> _stateJson({String status = 'active', Map<String, String>? people, CallMedia media = CallMedia.audio}) => {
      'callId': 'c1',
      'conversationId': 'conv1',
      'media': media.wire,
      'initiatorId': bob,
      'hostId': bob,
      'mode': 'pair',
      'status': status,
      'participants': [
        for (final e in (people ?? {bob: 'joined', me: 'joined'}).entries) {'userId': e.key, 'status': e.value},
      ],
      'maxParticipants': 25,
      'startedAt': '2026-12-17T01:00:00.000Z',
      'answeredAt': '2026-12-17T01:00:03.000Z',
    };

String _jwt(int expSeconds) {
  String part(Map<String, dynamic> m) => base64Url.encode(utf8.encode(jsonEncode(m))).replaceAll('=', '');
  return '${part({'alg': 'HS256'})}.${part({'sub': 'u', 'exp': expSeconds})}.sig';
}

void main() {
  group('hợp đồng REST POST /calls/:id/accept', () {
    test('200 ok: nhận + thẻ vào phòng một lượt', () {
      final r = parseCallAcceptResponse(status: 200, body: {'ok': true, 'call': _stateJson(), 'token': _token});
      expect(r.ack.ok, isTrue);
      expect(r.ack.call!.callId, 'c1');
      expect(r.token!.token, 'tok-1');
      expect(r.unsupported, isFalse);
      expect(r.retryable, isFalse);
    });

    test('200 ok nhưng thiếu/sai thẻ: vẫn nhận, thẻ lấy sau bằng /token', () {
      final r = parseCallAcceptResponse(status: 200, body: {'ok': true, 'call': _stateJson(), 'token': {'url': ''}});
      expect(r.ack.ok, isTrue);
      expect(r.token, isNull);
    });

    test('200 ok:false: lỗi nghiệp vụ giữ nguyên mã + câu của máy chủ', () {
      final r = parseCallAcceptResponse(status: 200, body: {'ok': false, 'error': 'ended', 'message': 'Cuộc gọi đã kết thúc.'});
      expect(r.ack.ok, isFalse);
      expect(r.ack.error, 'ended');
      expect(callAcceptGone(r.ack), isTrue);
      expect(r.retryable, isFalse);
    });

    test('404/405/501: máy chủ cũ → lùi về socket', () {
      for (final code in [404, 405, 501]) {
        expect(parseCallAcceptResponse(status: code, body: 'Not Found').unsupported, isTrue, reason: '$code');
      }
    });

    test('mất mạng / 5xx / thân lạ: thử lại được', () {
      expect(parseCallAcceptResponse(status: null).retryable, isTrue);
      expect(parseCallAcceptResponse(status: 502, body: 'Bad gateway').retryable, isTrue);
      expect(parseCallAcceptResponse(status: 200, body: 'html').retryable, isTrue);
      expect(parseCallAcceptResponse(status: 200, body: {'ok': true}).retryable, isTrue, reason: 'thiếu call');
    });

    test('401 sau khi đã làm mới: báo đăng nhập lại, không thử mãi', () {
      final r = parseCallAcceptResponse(status: 401, body: {'message': 'Unauthorized'});
      expect(r.retryable, isFalse);
      expect(r.unsupported, isFalse);
      expect(callAcceptFailureText(r.ack), contains('đăng nhập'));
    });

    test('decline: ok / route thiếu / chưa gửi được', () {
      expect(parseCallDeclineResponse(status: 200, body: {'ok': true}), isTrue);
      expect(parseCallDeclineResponse(status: 200, body: {'ok': false, 'error': 'ended'}), isTrue);
      expect(parseCallDeclineResponse(status: 404), isNull);
      expect(parseCallDeclineResponse(status: null), isFalse);
      expect(parseCallDeclineResponse(status: 503), isFalse);
      expect(parseCallDeclineResponse(status: 401), isFalse);
      expect(parseCallDeclineResponse(status: 409, body: {'ok': false}), isTrue);
      final done = CallApiClient.declineAckOf({'ok': true});
      expect(done.ok || done.error != 'unavailable', isTrue, reason: 'người gọi coi là đã gửi');
    });

    test('câu báo lỗi nhận cuộc gọi rõ ràng theo mã', () {
      expect(callAcceptFailureText(const CallAck.fail('not_found', '')), contains('đã kết thúc'));
      expect(callAcceptFailureText(const CallAck.fail('forbidden', '')), contains('không thuộc'));
      expect(callAcceptFailureText(CallAck.offline), contains('Kiểm tra mạng'));
      expect(callAcceptFailureText(const CallAck.fail('rate_limited', 'Thử lại sau.')), 'Thử lại sau.');
    });
  });

  group('nhận nhanh qua REST (không chờ socket)', () {
    const fast = CallTimings(
      heartbeat: Duration(hours: 1),
      remoteConnectWait: Duration(milliseconds: 300),
      remoteRetryDelay: Duration(milliseconds: 5),
      acceptWait: Duration(milliseconds: 200),
    );
    CallState joined({CallMedia media = CallMedia.audio}) =>
        state(initiator: bob, people: {bob: 'joined', me: 'joined'}, media: media);

    test('bấm Nghe từ CallKit/thông báo: REST một lượt, dùng luôn thẻ, KHÔNG nhịp tim / socket / POST token', () async {
      final h = Harness(timings: fast);
      h.api.restAccept = (_) => CallAcceptResult(
            ack: CallAck.ok(joined()),
            token: const CallTokenResponse(url: 'wss://lk', token: 'rest', identity: me, isHost: false),
          );
      final done = h.controller.beginAcceptRemote('c1', withPreview: false, callerName: 'Bob', viaCallKit: true);
      expect(h.controller.isConnectingRemote, isTrue, reason: 'hiện "Đang kết nối..." ngay');
      await done;
      expect(h.api.calls, ['rest-accept:c1']);
      expect(h.api.heartbeats, 0);
      expect(h.controller.phase, CallPhase.inCall);
      expect(h.room!.joinedWith!.callKit, isTrue, reason: 'âm thanh theo CallKit');
      expect(h.room!.joinedWith!.cameraOn, isFalse);
      expect(h.controller.viaCallKit, isTrue);
    });

    test('REST nhận được nhưng thiếu thẻ: lấy thẻ bằng /token', () async {
      final h = Harness(timings: fast);
      h.api.restAccept = (_) => CallAcceptResult(ack: CallAck.ok(joined()));
      await h.controller.beginAcceptRemote('c1', withPreview: false);
      expect(h.api.calls, ['rest-accept:c1', 'token:c1']);
      expect(h.controller.phase, CallPhase.inCall);
    });

    test('mạng chập chờn: thử lại REST rồi vào được', () async {
      final h = Harness(timings: fast);
      h.api.restAccept = (n) => n < 3 ? CallAcceptResult.offline : CallAcceptResult(ack: CallAck.ok(joined()));
      await h.controller.beginAcceptRemote('c1', withPreview: false);
      expect(h.api.restAccepts, 3);
      expect(h.controller.phase, CallPhase.inCall);
    });

    test('hết thời gian thử: dừng xoay, báo câu rõ ràng', () async {
      final h = Harness(timings: fast);
      h.api.restAccept = (_) => CallAcceptResult.offline;
      await h.controller.beginAcceptRemote('c1', withPreview: false);
      expect(h.controller.phase, CallPhase.ended);
      expect(h.controller.ended!.text, contains('Không kết nối được'));
      expect(h.controller.isConnectingRemote, isFalse);
      expect(h.api.heartbeats, 0, reason: 'máy chủ mới: không rơi về chờ socket');
    });

    test('cuộc gọi đã kết thúc khi bấm nghe: màn "đã kết thúc"', () async {
      final h = Harness(timings: fast);
      h.api.restAccept = (_) => const CallAcceptResult(ack: CallAck.fail('ended', 'Cuộc gọi đã kết thúc.'));
      await h.controller.beginAcceptRemote('c1', withPreview: false);
      expect(h.controller.phase, CallPhase.ended);
      expect(h.controller.ended!.text, contains('đã kết thúc'));
      expect(h.room, isNull);
    });

    test('huỷ trong lúc đang nhận: máy chủ đã tính là nhận thì rời ngay', () async {
      final h = Harness(timings: fast);
      h.api.restAccept = (_) => CallAcceptResult(ack: CallAck.ok(joined()));
      final done = h.controller.beginAcceptRemote('c1', withPreview: false);
      await h.controller.hangup();
      await done;
      expect(h.controller.phase, CallPhase.idle);
      expect(h.api.calls, containsAll(['decline:c1', 'end:c1']));
      expect(h.room, isNull);
    });

    test('hộp cuộc gọi đến trong app: Nhận cũng đi REST (một lượt)', () async {
      final h = Harness(timings: fast);
      h.api.restAccept = (_) => CallAcceptResult(
            ack: CallAck.ok(joined(media: CallMedia.video)),
            token: const CallTokenResponse(url: 'wss://lk', token: 'rest', identity: me, isHost: false),
          );
      await h.acceptIncoming();
      expect(h.api.calls, ['rest-accept:c1']);
      expect(h.controller.phase, CallPhase.inCall);
      expect(h.room!.joinedWith!.callKit, isFalse);
    });

    test('hộp trong app: REST báo cuộc đã kết thúc → màn đã kết thúc, không phải hộp lỗi', () async {
      final h = Harness(timings: fast);
      h.api.restAccept = (_) => const CallAcceptResult(ack: CallAck.fail('not_found', ''));
      await h.acceptIncoming();
      expect(h.controller.phase, CallPhase.ended);
      expect(h.controller.error, isNull);
    });

    test('bấm thân thông báo: trạng thái qua HTTP calls/ringing, không chờ socket', () async {
      final h = Harness(timings: fast);
      h.api.ringingItems = [
        CallIncoming(call: state(status: 'ringing', initiator: bob, people: {bob: 'joined', me: 'invited'}), ringTimeout: kCallRingTimeout),
      ];
      await h.controller.beginAcceptRemote('c1', withPreview: true);
      expect(h.controller.phase, CallPhase.preview);
      expect(h.api.ringingPolls, 1);
      expect(h.api.heartbeats, 0);
      expect(h.api.calls, isEmpty, reason: 'chưa nhận khi chưa bấm');
    });

    test('máy chủ cũ (404): vẫn lùi về socket như trước', () async {
      final h = Harness(timings: fast);
      h.api.heartbeatAck = (_) => CallAck.ok(state(status: 'ringing', initiator: bob, people: {bob: 'joined', me: 'invited'}));
      await h.controller.beginAcceptRemote('c1', withPreview: false);
      expect(h.api.restAccepts, greaterThanOrEqualTo(1));
      expect(h.api.calls, ['accept:c1', 'token:c1']);
      expect(h.controller.phase, CallPhase.inCall);
    });

    test('nút tắt tiếng trên CallKit: đặt đúng trạng thái micro', () async {
      final h = Harness(timings: fast);
      h.api.restAccept = (_) => CallAcceptResult(ack: CallAck.ok(joined()));
      await h.controller.beginAcceptRemote('c1', withPreview: false);
      expect(h.controller.micOn, isTrue);
      await h.controller.setMicOn(false);
      expect(h.controller.micOn, isFalse);
      await h.controller.setMicOn(false);
      expect(h.controller.micOn, isFalse);
      await h.controller.setMicOn(true);
      expect(h.controller.micOn, isTrue);
    });
  });

  group('nhịp tim / rời cuộc qua REST (socket chưa nối không làm rớt cuộc gọi)', () {
    test('REST heartbeat: 200 như CallAck, 404 = máy chủ cũ, mất mạng/5xx/401 = chưa kết nối', () {
      final ok = parseCallHeartbeatResponse(status: 200, body: {'ok': true, 'call': _stateJson()})!;
      expect(ok.ok, isTrue);
      final gone = parseCallHeartbeatResponse(status: 200, body: {'ok': false, 'error': 'not_found', 'message': 'Hết.'})!;
      expect(gone.error, 'not_found');
      expect(parseCallHeartbeatResponse(status: 404), isNull);
      expect(parseCallHeartbeatResponse(status: null)!.error, 'unavailable');
      expect(parseCallHeartbeatResponse(status: 502, body: 'x')!.error, 'unavailable');
      expect(parseCallHeartbeatResponse(status: 401)!.error, 'unavailable');
    });

    test('REST end/decline {ok:true} → "đã xong"; lỗi nghiệp vụ giữ mã', () {
      expect(callAckDone(callSimpleAckOf({'ok': true})), isTrue);
      expect(callSimpleAckOf({'ok': true, 'call': _stateJson()}).ok, isTrue);
      expect(callSimpleAckOf({'ok': false, 'error': 'not_found', 'message': 'x'}).error, 'not_found');
    });

    test('chu kỳ nhịp tim < 30 giây (máy chủ chỉ chờ socket nối lại 30 giây)', () {
      expect(kCallHeartbeatInterval, lessThan(const Duration(seconds: 30)));
      expect(const CallTimings().heartbeat, lessThan(const Duration(seconds: 30)));
    });

    test('socket vừa nối lại giữa cuộc gọi: gửi nhịp tim ngay', () async {
      final h = Harness();
      await h.startCall(media: CallMedia.audio);
      final before = h.api.heartbeats;
      await h.controller.heartbeatNow();
      expect(h.api.heartbeats, before + 1);
    });

    test('không trong cuộc gọi thì không gửi', () async {
      final h = Harness();
      await h.controller.heartbeatNow();
      expect(h.api.heartbeats, 0);
    });

    test('nhịp tim báo cuộc gọi không còn: dọn ngay', () async {
      final h = Harness();
      await h.startCall(media: CallMedia.audio);
      h.api.heartbeatAck = (_) => const CallAck.fail('not_found', 'Cuộc gọi không còn.');
      await h.controller.heartbeatNow();
      expect(h.controller.phase, CallPhase.ended);
    });

    test('cúp máy bằng REST (trả "đã xong", không kèm trạng thái): kết thúc kèm thời lượng', () async {
      final h = Harness();
      await h.startCall(media: CallMedia.audio);
      h.controller.onState(state(initiator: me, people: {me: 'joined', bob: 'joined'}, media: CallMedia.audio));
      h.api.endAck = const CallAck.fail('done', '');
      await h.controller.hangup();
      expect(h.controller.phase, CallPhase.ended);
      expect(h.controller.ended!.text, startsWith('Cuộc gọi đã kết thúc'));
      expect(h.room!.disconnected, isTrue);
    });
  });

  group('chỉ báo mạng yếu và cảm biến tiệm cận', () {
    test('mạng yếu: của mình, hoặc người kia trong cuộc gọi đôi', () {
      expect(callNetworkWeak(CallNetworkQuality.poor, const [], pair: true), isTrue);
      expect(callNetworkWeak(CallNetworkQuality.good, const [CallNetworkQuality.lost], pair: true), isTrue);
      expect(callNetworkWeak(CallNetworkQuality.good, const [CallNetworkQuality.poor, CallNetworkQuality.good], pair: false), isFalse);
      expect(callNetworkWeak(CallNetworkQuality.unknown, const [CallNetworkQuality.excellent], pair: true), isFalse);
    });

    test('tắt màn hình khi áp tai: chỉ gọi thoại, loa trong, không tai nghe, app đang mở', () {
      bool wants({bool inCall = true, bool cameraOn = false, bool speakerOn = false, bool headset = false, bool meeting = false, bool foreground = true}) =>
          callWantsProximity(inCall: inCall, cameraOn: cameraOn, speakerOn: speakerOn, headset: headset, meeting: meeting, foreground: foreground);
      expect(wants(), isTrue);
      expect(wants(cameraOn: true), isFalse);
      expect(wants(speakerOn: true), isFalse);
      expect(wants(headset: true), isFalse);
      expect(wants(meeting: true), isFalse);
      expect(wants(foreground: false), isFalse);
      expect(wants(inCall: false), isFalse);
    });

    test('bộ điều khiển: networkWeak theo chất lượng người trong phòng', () async {
      final h = Harness(timings: const CallTimings(heartbeat: Duration(hours: 1)));
      await h.startCall(media: CallMedia.audio);
      h.controller.onState(state(initiator: me, people: {me: 'joined', bob: 'joined'}));
      expect(h.controller.networkWeak, isFalse);
      expect(const CallParticipantView(identity: 'x', name: 'x', isLocal: true).quality, CallNetworkQuality.unknown);
    });
  });

  group('socket realtime nối lại ngay', () {
    test('bắt tay bị từ chối vì phiên (400/401/403) mới làm mới phiên', () {
      expect(
        realtimeHandshakeRejected(
          "WebSocketException: Connection to 'https://erp.svndts.com:0/realtime/socket.io/?EIO=4&transport=websocket#' was not upgraded to websocket, HTTP status code: 400",
        ),
        isTrue,
      );
      expect(realtimeHandshakeRejected('status code: 401'), isTrue);
      expect(realtimeHandshakeRejected('HTTP status code: 502'), isFalse);
      expect(realtimeHandshakeRejected('SocketException: Failed host lookup'), isFalse);
      expect(realtimeHandshakeRejected(null), isFalse);
    });

    test('không làm mới cưỡng bức dồn dập', () {
      final now = DateTime(2026, 12, 17, 9);
      expect(realtimeMayForceRefresh(now: now, lastAt: null), isTrue);
      expect(realtimeMayForceRefresh(now: now, lastAt: now.subtract(const Duration(seconds: 5))), isFalse);
      expect(realtimeMayForceRefresh(now: now, lastAt: now.subtract(const Duration(seconds: 31))), isTrue);
    });

    test('mạng đổi wifi ↔ 4G / mất → có thì nối lại; mất mạng thì chờ', () {
      expect(realtimeNetworkChanged({'wifi'}, {'mobile'}), isTrue);
      expect(realtimeNetworkChanged({'none'}, {'wifi'}), isTrue);
      expect(realtimeNetworkChanged({'wifi'}, {'wifi'}), isFalse);
      expect(realtimeNetworkChanged({'wifi'}, {'none'}), isFalse);
      expect(realtimeNetworkChanged({'wifi'}, {'wifi', 'vpn'}), isTrue);
    });

    test('wifi + 4G: 4G chập chờn trong lúc wifi vẫn giữ thì KHÔNG dựng lại socket (khỏi rơi tín hiệu cuộc gọi)', () {
      expect(realtimeNetworkChanged({'wifi'}, {'wifi', 'mobile'}), isFalse);
      expect(realtimeNetworkChanged({'wifi', 'mobile'}, {'wifi'}), isFalse);
      // Wifi vừa có (máy chuyển đường mặc định sang wifi) hoặc vừa mất: socket cũ có thể đã chết → nối lại.
      expect(realtimeNetworkChanged({'mobile'}, {'wifi', 'mobile'}), isTrue);
      expect(realtimeNetworkChanged({'wifi', 'mobile'}, {'mobile'}), isTrue);
    });

    test('nhịp nối lại ngắn (trần 8 giây thay vì 30)', () {
      expect(kRealtimeReconnectDelayMax, lessThanOrEqualTo(const Duration(seconds: 8)));
    });
  });

  group('hạn token truy cập (làm mới trước hạn)', () {
    test('đọc đúng cookie ep_access_exp của máy chủ (bản cũ đọc nhầm tên → không bao giờ làm mới)', () {
      final soon = DateTime.now().add(const Duration(minutes: 2)).millisecondsSinceEpoch;
      final cookies = 'ep_access=abc; ep_csrf=x; ep_access_exp=$soon';
      expect(AuthProvider.extractAccessExpiryMs(cookies), soon);
      expect(AuthProvider.isAccessTokenExpiringSoon(cookies), isTrue);
    });

    test('vẫn đọc tên cũ ep_access_expiry', () {
      expect(AuthProvider.extractAccessExpiryMs('ep_access_expiry=1900000000000'), 1900000000000);
    });

    test('không có cookie hạn: đọc exp trong JWT', () {
      final exp = DateTime.now().subtract(const Duration(minutes: 1)).millisecondsSinceEpoch ~/ 1000;
      final cookies = 'ep_access=${_jwt(exp)}; ep_csrf=x';
      expect(AuthProvider.extractAccessExpiryMs(cookies), exp * 1000);
      expect(AuthProvider.isAccessTokenExpiringSoon(cookies, leadMargin: Duration.zero), isTrue);
      expect(AuthProvider.jwtExpiryMs('not-a-jwt'), isNull);
      expect(AuthProvider.jwtExpiryMs('a.!!!.c'), isNull);
    });

    test('isolate khác đã làm mới: chỉ nhận bộ cookie hạn muộn hơn', () {
      const older = 'ep_access=a; ep_access_exp=1000';
      const newer = 'ep_access=b; ep_access_exp=2000';
      expect(AuthProvider.isNewerSession(newer, than: older), isTrue);
      expect(AuthProvider.isNewerSession(older, than: newer), isFalse);
      expect(AuthProvider.isNewerSession('ep_access=c', than: older), isFalse);
      expect(AuthProvider.isNewerSession(newer, than: null), isTrue);
    });
  });
}
