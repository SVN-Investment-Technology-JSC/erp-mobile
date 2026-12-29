import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/call/domain/call_accept_logic.dart';
import 'package:power_quality_analysis/features/call/domain/call_controller.dart';
import 'package:power_quality_analysis/features/call/domain/call_models.dart';
import 'package:power_quality_analysis/features/call/domain/call_push_logic.dart';
import 'package:power_quality_analysis/features/call/domain/call_source.dart';
import 'package:power_quality_analysis/features/call/domain/call_telemetry.dart';
import 'package:power_quality_analysis/features/call/presentation/call_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'call_controller_test.dart' show FakeApi, Harness, bob, me, state;

/// Mã khách của mình ở doanh nghiệp B (cầu nối tài khoản ERP).
const cu = 'cu-me';

CallState pstate({String callId = 'pc1', String status = 'active', Map<String, String>? people, String? endReason, bool meeting = false}) => CallState(
  callId: callId,
  conversationId: 'pconv',
  media: CallMedia.audio,
  initiatorId: bob,
  hostId: bob,
  mode: meeting ? 'meeting' : 'pair',
  status: status,
  participants: [for (final e in (people ?? {bob: 'joined', cu: 'joined'}).entries) CallParticipant(userId: e.key, status: e.value)],
  maxParticipants: 8,
  startedAt: '2026-12-29T10:00:00.000Z',
  answeredAt: status == 'ringing' ? null : '2026-12-29T10:00:05.000Z',
  endedAt: status == 'ended' ? '2026-12-29T10:02:00.000Z' : null,
  endReason: endReason,
);

/// API của nguồn cầu nối: trạng thái trả về có mình là mã khách.
class PartnerApi extends FakeApi {
  PartnerApi() {
    acceptAck = () => CallAck.ok(pstate());
    inviteAck = () => CallAck.ok(pstate(status: 'ringing', people: {cu: 'joined', bob: 'invited'}));
    heartbeatAck = (_) => CallAck.ok(pstate(status: 'ringing', people: {bob: 'joined', cu: 'invited'}));
  }

  final joins = <String>[];

  @override
  Future<CallAck> joinMeeting(String code) async {
    joins.add(code);
    return CallAck.ok(pstate(meeting: true));
  }
}

class _Sink implements CallTelemetrySink {
  final posts = <String>[];
  @override
  Future<int?> post(String callId, Map<String, dynamic> body) async {
    posts.add(callId);
    return 204;
  }
}

CallSource partnerSource(PartnerApi api, {bool enabled = true, CallTelemetrySink? telemetry}) => CallSource(
  id: partnerCallSourceId('cty-b'),
  me: cu,
  api: api,
  telemetry: telemetry,
  customer: true,
  tenantCode: 'cty-b',
  tenantName: 'Công ty B',
  config: CallConfig(enabled: enabled, maxParticipants: 8),
);

CallIncoming pincoming({String callId = 'pc1'}) =>
    CallIncoming(call: pstate(callId: callId, status: 'ringing', people: {bob: 'joined', cu: 'invited'}), ringTimeout: kCallRingTimeout);

class FakeExtra extends CallExtraSources {
  FakeExtra(this.list);
  final List<CallSource> list;
  final ValueNotifier<int> _rev = ValueNotifier(0);
  int loads = 0;
  void Function(CallSource, CallIncoming)? incoming;
  void Function(CallSource, CallState)? stateOf;

  @override
  List<CallSource> get sources => list;
  @override
  ValueListenable<int> get revision => _rev;
  @override
  Future<void> load({bool force = false}) async => loads++;
  @override
  VoidCallback listen({
    required void Function(CallSource source, CallIncoming incoming) onIncoming,
    required void Function(CallSource source, CallState state) onState,
    VoidCallback? onReconnected,
  }) {
    incoming = onIncoming;
    stateOf = onState;
    return () {};
  }
}

void main() {
  group('CallController: nguồn cuộc gọi theo từng cuộc (nội bộ / cầu nối)', () {
    test('chuông cầu nối: mình là mã khách, Nghe đi API cầu nối (không đụng API nội bộ); xong thì về nguồn mặc định', () async {
      final h = Harness();
      final papi = PartnerApi();
      final p = partnerSource(papi);
      expect((h.controller.me, h.controller.source.isHome), (me, true));
      h.controller.onIncoming(pincoming(), source: p);
      expect(h.controller.incoming?.call.callId, 'pc1');
      expect((h.controller.me, h.controller.source.id), (cu, 'partner:cty-b'));
      await h.controller.beginAccept();
      expect(h.controller.phase, CallPhase.inCall);
      expect(papi.calls, containsAll(['accept:pc1', 'token:pc1']));
      expect(h.api.calls, isEmpty, reason: 'API nội bộ không bị gọi');
      // Trạng thái của nguồn nội bộ cùng id: không phải cuộc đang theo dõi.
      h.controller.onState(pstate(status: 'ended', endReason: 'hangup'));
      expect(h.controller.phase, CallPhase.inCall);
      h.controller.onState(pstate(status: 'ended', endReason: 'hangup'), source: p);
      expect(h.controller.phase, CallPhase.ended);
      expect(h.controller.me, cu, reason: 'màn "đã kết thúc" vẫn của cuộc cầu nối');
      h.controller.dismissEnded();
      expect((h.controller.phase, h.controller.me, h.controller.source.isHome), (CallPhase.idle, me, true));
    });

    test('đang ở cuộc cầu nối: chuông nội bộ bị bỏ qua (một người một cuộc), rảnh rồi thì chuông nội bộ đi nguồn nội bộ như cũ', () async {
      final h = Harness();
      final papi = PartnerApi();
      final p = partnerSource(papi);
      h.controller.onIncoming(pincoming(), source: p);
      await h.controller.beginAccept();
      h.controller.onIncoming(CallIncoming(call: state(callId: 'c9', status: 'ringing', initiator: bob, people: {bob: 'joined', me: 'invited'}), ringTimeout: kCallRingTimeout));
      expect(h.controller.incoming, isNull);
      await h.controller.hangup();
      expect(papi.calls, contains('end:pc1'));
      h.controller.dismissEnded();
      h.controller.onIncoming(CallIncoming(call: state(callId: 'c9', status: 'ringing', initiator: bob, people: {bob: 'joined', me: 'invited'}), ringTimeout: kCallRingTimeout));
      expect((h.controller.incoming?.call.callId, h.controller.me), ('c9', me));
      await h.controller.beginAccept();
      expect(h.api.calls, contains('accept:c9'));
      expect(papi.calls.where((c) => c.contains('c9')), isEmpty);
    });

    test('gọi đi từ khung cầu nối: cấu hình của nguồn (tắt thì báo), mời qua API cầu nối; nút nội bộ vẫn theo cấu hình nội bộ', () async {
      final h = Harness();
      final papi = PartnerApi();
      final off = partnerSource(papi, enabled: false);
      h.controller.beginStart('pconv', CallMedia.audio, 'Công ty B', source: off);
      expect(h.controller.phase, CallPhase.idle);
      expect(h.controller.error, contains('chưa được bật'));
      h.controller.dismissError();
      final p = partnerSource(papi);
      h.controller.beginStart('pconv', CallMedia.audio, 'Công ty B', source: p);
      expect((h.controller.phase, h.controller.source.id), (CallPhase.preview, p.id));
      await h.controller.confirmPreview(h.controller.prefs);
      expect(papi.calls, contains('invite:pconv:audio'));
      expect(h.api.calls, isEmpty);
      expect(h.controller.maxParticipants, 8, reason: 'trần người của nguồn cầu nối');
      await h.controller.hangup();
      h.controller.dismissEnded();
      expect((h.controller.enabled, h.controller.maxParticipants), (true, 25), reason: 'rảnh: cấu hình nội bộ');
    });

    test('họp online qua cầu nối: vào phòng bằng API cầu nối (meetings/:id/join)', () async {
      final h = Harness();
      final papi = PartnerApi();
      h.controller.beginMeeting('m-1', 'Họp B', source: partnerSource(papi));
      expect(h.controller.isMeeting, isTrue);
      await h.controller.confirmPreview(h.controller.prefs);
      expect(papi.joins, ['m-1']);
      expect(h.api.calls, isEmpty);
    });

    test('nhận từ thông báo (app nền / đã tắt) với nguồn cầu nối: REST nhận của cầu nối', () async {
      final h = Harness();
      final papi = PartnerApi()..restAccept = (_) => CallAcceptResult(ack: CallAck.ok(pstate()));
      h.api.restAccept = (_) => CallAcceptResult(ack: CallAck.ok(state()));
      await h.controller.beginAcceptRemote('pc1', withPreview: false, source: partnerSource(papi));
      expect((papi.restAccepts, h.api.restAccepts), (1, 0));
      expect((h.controller.phase, h.controller.me), (CallPhase.inCall, cu));
    });

    test('nhặt chuông (calls/ringing) của nguồn cầu nối theo mã khách của mình', () {
      final h = Harness();
      final p = partnerSource(PartnerApi());
      expect(h.controller.adoptRinging([pincoming()]), isNull, reason: 'nguồn nội bộ: không phải cuộc của mình');
      expect(h.controller.adoptRinging([pincoming()], source: p)?.call.callId, 'pc1');
      expect(h.controller.me, cu);
    });

    test('mốc đo đạc về đúng nguồn của từng cuộc (CallSourceTelemetrySink)', () async {
      final home = _Sink(), partner = _Sink();
      final routed = CallSourceTelemetrySink(home)..route('pc1', partner);
      await routed.post('pc1', const {});
      await routed.post('c1', const {});
      expect(partner.posts, ['pc1']);
      expect(home.posts, ['c1']);
      final h = Harness();
      h.controller.onIncoming(pincoming(), source: partnerSource(PartnerApi(), telemetry: partner));
      expect(h.controller.lastSource.telemetry, same(partner));
    });
  });

  group('CallService: cuộc gọi cầu nối khi app đang mở / từ thông báo', () {
    late Harness h;
    late PartnerApi papi;
    late CallSource p;
    late FakeExtra extra;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      h = Harness();
      papi = PartnerApi();
      p = partnerSource(papi);
      extra = FakeExtra([p]);
      CallService.instance.debugUseController(h.controller);
      CallService.instance.debugUseExtraSources(extra);
    });

    tearDown(() {
      CallService.instance.debugUseExtraSources(null);
      CallService.instance.debugUseController(null);
    });

    Map<String, dynamic> push({String type = 'connect.call.incoming'}) => {
      'type': type,
      'callId': 'pc1',
      'conversationId': 'pconv',
      'tenantCode': 'CTY-B',
      'businessName': 'Công ty B',
      'media': 'audio',
      'fromUserId': bob,
      'fromName': 'Chị Hoa',
      'ringTimeoutMs': '30000',
      'expiresAt': DateTime.now().toUtc().add(const Duration(seconds: 30)).toIso8601String(),
    };

    test('gói FCM connect.call.incoming (phiên nhân viên): đổ chuông trong app ở nguồn cầu nối, hỏi trạng thái thật qua cầu nối', () async {
      await CallService.instance.debugForegroundPush(push());
      expect(h.controller.incoming?.call.callId, 'pc1');
      expect((h.controller.me, h.controller.source.id, CallService.instance.isCustomer), (cu, p.id, true));
      await Future<void>.delayed(Duration.zero);
      expect(papi.heartbeats, greaterThan(0));
      expect(h.api.heartbeats, 0);
      await CallService.instance.debugForegroundPush(push(type: 'connect.call.cancelled'));
      expect(h.controller.incoming, isNull);
      expect(CallService.instance.isCustomer, isFalse, reason: 'rảnh: phiên nhân viên');
    });

    test('bấm Nghe trên thông báo mang mã doanh nghiệp: nhận qua cầu nối; thông báo nội bộ (không mã) giữ nguồn nội bộ', () async {
      papi.restAccept = (_) => CallAcceptResult(ack: CallAck.ok(pstate()));
      CallService.instance.debugLaunchIntent(const CallLaunchIntent(callId: 'pc1', action: CallNotificationAction.accept, tenantCode: 'cty-b'));
      for (var i = 0; i < 20 && h.controller.phase != CallPhase.inCall; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      expect((papi.restAccepts, h.api.restAccepts, h.controller.me), (1, 0, cu));
      await h.controller.hangup();
      h.controller.dismissEnded();
      h.api.restAccept = (_) => CallAcceptResult(ack: CallAck.ok(state(callId: 'c2')));
      CallService.instance.debugLaunchIntent(const CallLaunchIntent(callId: 'c2', action: CallNotificationAction.accept));
      for (var i = 0; i < 20 && h.controller.phase != CallPhase.inCall; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      expect((h.api.restAccepts, papi.restAccepts, h.controller.me), (1, 1, me));
    });

    test('bấm thân thông báo / banner iOS (FCM, không VoIP): mở màn nghe (xem trước) của cuộc cầu nối', () async {
      papi.ringingItems = [pincoming()];
      CallService.instance.debugLaunchIntent(CallLaunchIntent.fromPushData(push())!);
      for (var i = 0; i < 20 && h.controller.phase != CallPhase.preview; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      expect(h.controller.phase, CallPhase.preview);
      expect((h.controller.preview?.call?.callId, h.controller.me), ('pc1', cu));
    });

    test('nhặt chuông khi mở app / socket nối lại: nội bộ trống thì hỏi calls/ringing của các doanh nghiệp cầu nối', () async {
      papi.ringingItems = [pincoming()];
      await CallService.instance.pickupRinging(force: true);
      expect((h.api.ringingPolls, papi.ringingPolls), (1, 1));
      expect((h.controller.incoming?.call.callId, h.controller.me), ('pc1', cu));
    });

    test('sự kiện connect.partner.call (socket ERP) đi vào cùng bộ điều khiển kèm nguồn', () async {
      CallService.instance.debugListenExtra();
      extra.incoming!(p, pincoming());
      expect((h.controller.incoming?.call.callId, h.controller.me), ('pc1', cu));
      extra.stateOf!(p, pstate(status: 'ended', endReason: 'cancelled', people: {bob: 'left', cu: 'missed'}));
      expect(h.controller.incoming, isNull);
      expect(extra.loads, 1);
    });

    test('nút gọi của khung cầu nối: bật theo cấu hình của nguồn, gọi đi qua nguồn đó', () {
      expect(CallService.instance.sourceEnabled(p.id), isTrue);
      expect(CallService.instance.startCallTo('pconv', CallMedia.audio, 'Công ty B', sourceId: p.id), isTrue);
      expect(h.controller.source.id, p.id);
      h.controller.cancelPreview();
      p.config = const CallConfig(enabled: false, maxParticipants: 8);
      expect(CallService.instance.sourceEnabled(p.id), isFalse);
    });
  });
}
