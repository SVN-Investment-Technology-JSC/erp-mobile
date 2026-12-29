import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/auth/presentation/providers/auth_provider.dart';
import 'package:power_quality_analysis/features/call/domain/call_controller.dart';
import 'package:power_quality_analysis/features/call/domain/call_models.dart';
import 'package:power_quality_analysis/features/call/domain/call_source.dart';
import 'package:power_quality_analysis/features/call/presentation/call_service.dart';
import 'package:power_quality_analysis/features/connect/call/connect_call_api.dart';
import 'package:power_quality_analysis/features/connect/call/connect_call_buttons.dart';
import 'package:power_quality_analysis/features/connect/call/connect_goi_hop_api.dart';
import 'package:power_quality_analysis/features/connect/call/connect_meetings_screen.dart';
import 'package:power_quality_analysis/features/connect/call/connect_partner_call_sources.dart';
import 'package:power_quality_analysis/features/connect/data/api/connect_http.dart';
import 'package:power_quality_analysis/features/connect/data/connect_services.dart';
import 'package:power_quality_analysis/features/connect/data/mock/mock_connect_partner.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_partner.dart';

import '../call/call_controller_test.dart' show Harness, bob;
import '../call/call_source_test.dart' show FakeExtra, PartnerApi, cu, pincoming, pstate;
import 'connect_test_support.dart';

Map<String, dynamic> _json(CallState c) => {
  'callId': c.callId,
  'conversationId': c.conversationId,
  'media': c.media.wire,
  'initiatorId': c.initiatorId,
  'hostId': c.hostId,
  'mode': c.mode,
  'status': c.status,
  'participants': [for (final p in c.participants) {'userId': p.userId, 'status': p.status}],
  'maxParticipants': c.maxParticipants,
  'startedAt': c.startedAt,
  'answeredAt': ?c.answeredAt,
};

Map<String, dynamic> _incoming(CallState c) => {'call': _json(c), 'ringTimeoutMs': 30000};

Map<String, dynamic> _meeting() => {
  'id': 'mt-1',
  'conversationId': 'conv-abc-1',
  'title': 'Họp tiến độ',
  'scheduledAt': DateTime.now().toUtc().subtract(const Duration(minutes: 5)).toIso8601String(),
  'endAt': DateTime.now().toUtc().add(const Duration(minutes: 55)).toIso8601String(),
  'status': 'scheduled',
  'live': true,
  'joinPath': '/abc/hop/mt-1',
  'copyLink': 'https://connect.svndts.com/abc/hop/mt-1',
};

void main() {
  connectTestSetUpAll();

  group('REST cuộc gọi qua cầu nối (connect-partner/<mã-dn>/calls, phiên ERP)', () {
    test('mọi thao tác đi gốc cầu nối của đúng doanh nghiệp, cùng hậu tố với /api/connect/v1/calls', () async {
      final sent = <String>[];
      final api = ConnectCustomerCallApi.partner(
        tenantCode: 'ABC',
        send: (t, m, p, {data}) async {
          sent.add('$t $m $p');
          if (p.endsWith('/token')) return {'url': 'wss://lk', 'token': 'x', 'identity': cu};
          if (p.endsWith('/ringing')) return {'items': []};
          if (p.endsWith('/config')) return {'enabled': true, 'maxParticipants': 8};
          return {'ok': true, 'call': _json(pstate())};
        },
      );
      await api.invite('conv-1', CallMedia.audio);
      await api.acceptWithToken('pc1');
      await api.decline('pc1');
      await api.heartbeat('pc1');
      await api.end('pc1');
      await api.token('pc1');
      await api.joinMeeting('mt-1');
      await api.ringing();
      expect((await api.config())?.enabled, isTrue);
      expect(await api.post('pc1', const {'events': []}), 204);
      const root = '/api/realtime/v1/connect-partner/abc/calls';
      expect(sent, [
        'abc POST $root',
        'abc POST $root/pc1/accept',
        'abc POST $root/pc1/decline',
        'abc POST $root/pc1/heartbeat',
        'abc POST $root/pc1/end',
        'abc POST $root/pc1/token',
        'abc POST $root/meetings/mt-1/join',
        'abc GET $root/ringing',
        'abc GET $root/config',
        'abc POST $root/pc1/events',
      ]);
    });

    test('connect.partner.call: đọc bản bọc call.incoming / call.state; sai dạng thì bỏ', () {
      final inc = parseConnectPartnerCallSignal({'type': kCallIncomingEvent, 'data': _incoming(pstate(status: 'ringing'))});
      expect(inc?.incoming?.call.callId, 'pc1');
      final st = parseConnectPartnerCallSignal({'type': kCallStateEvent, 'data': _json(pstate())});
      expect(st?.state?.callId, 'pc1');
      expect(parseConnectPartnerCallSignal({'type': 'x', 'data': {}}), isNull);
      expect(parseConnectPartnerCallSignal({'type': kCallStateEvent}), isNull);
    });
  });

  group('ConnectPartnerCallSources', () {
    test('mỗi doanh nghiệp mình là khách một nguồn (mình = mã khách, cấu hình gọi của doanh nghiệp); sự kiện giao đúng nguồn, mã lạ thì tải lại', () async {
      final repo = MockConnectPartnerRepository()..tenantList = [const ConnectPartnerTenant(tenantCode: 'abc', tenantName: 'ABC', customerId: cu)];
      void Function(Map<String, dynamic>)? handler;
      final sources = ConnectPartnerCallSources(
        repository: repo,
        send: (t, m, p, {data}) async => p.endsWith('/config') ? {'enabled': true, 'maxParticipants': 8} : null,
        listenRealtime: (event, onData, {onReconnected}) {
          expect(event, kConnectPartnerCallEvent);
          handler = onData;
          return () {};
        },
      );
      await sources.load();
      final s = sources.byTenant('ABC')!;
      expect((s.id, s.me, s.customer, s.config?.enabled, s.config?.maxParticipants), ('partner:abc', cu, true, true, 8));
      final got = <String>[];
      sources.listen(onIncoming: (src, i) => got.add('in ${src.tenantCode} ${i.call.callId}'), onState: (src, st) => got.add('st ${src.tenantCode} ${st.callId}'));
      handler!({'type': kCallIncomingEvent, 'data': _incoming(pincoming().call)});
      handler!({'type': kCallStateEvent, 'data': _json(pstate())});
      await Future<void>.delayed(Duration.zero);
      expect(got, ['in abc pc1', 'st abc pc1']);
      expect(ConnectCustomerCallApi.tenantOf('pc1'), 'abc');
      // Vừa vào doanh nghiệp mới: mã khách chưa biết → tải lại danh sách rồi giao.
      repo.tenantList = [...repo.tenantList, const ConnectPartnerTenant(tenantCode: 'xyz', tenantName: 'XYZ', customerId: 'cu-2')];
      final other = pstate(callId: 'pc2', status: 'ringing', people: {bob: 'joined', 'cu-2': 'invited'});
      handler!({'type': kCallIncomingEvent, 'data': _incoming(other)});
      for (var i = 0; i < 10 && got.length < 3; i++) {
        await Future<void>.delayed(Duration.zero);
      }
      expect(got.last, 'in xyz pc2');
      expect(await sources.ensureTenant('XYZ'), isNotNull);
    });
  });

  group('khung chat phía khách qua cầu nối: gọi / họp như khách', () {
    late Harness h;
    late PartnerApi papi;
    late CallSource source;

    setUp(() {
      h = Harness();
      papi = PartnerApi();
      source = CallSource(id: partnerCallSourceId('abc'), me: cu, api: papi, customer: true, tenantCode: 'abc', config: const CallConfig(enabled: true, maxParticipants: 8));
      CallService.instance.debugUseController(h.controller);
      CallService.instance.debugUseExtraSources(FakeExtra([source]));
      ConnectGoiHop.partnerOverride = (code) => ConnectCustomerGoiHopApi(
        tenantCode: code,
        send: (method, path, {data, query}) async {
          if (path.endsWith('/meetings/config')) return {'enabled': true, 'groupCallsEnabled': true};
          if (path.endsWith('/meetings/mt-1')) return _meeting();
          if (path.endsWith('/me/call-prefs')) return {'micOn': true, 'cameraOn': false};
          throw const ConnectApiException(status: 404);
        },
      );
    });

    tearDown(() {
      CallService.instance.debugUseExtraSources(null);
      CallService.instance.debugUseController(null);
      ConnectGoiHop.reset();
      AuthProvider.instance = null;
    });

    for (final width in [320.0, 480.0]) {
      for (final scale in [1.3, 1.5]) {
        testWidgets('nút Gọi thoại / Gọi video (1-1 và nhóm) đi nguồn cầu nối, không tràn (rộng $width, chữ x$scale)', (tester) async {
          await setScreen(tester, width: width, height: 700);
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(tester.platformDispatcher.clearAllTestValues);
          AuthProvider.instance = TestAuth(staff: true);
          await tester.pumpWidget(MaterialApp(
            home: Scaffold(
              appBar: AppBar(
                title: const Text('Chị Hoa – Công ty ABC Logistics rất dài'),
                actions: [
                  ...partnerConnectCallActions(tenantCode: 'abc', conversationId: 'conv-abc-1', title: 'Chị Hoa', isGroup: false),
                  ...partnerConnectCallActions(tenantCode: 'abc', conversationId: 'grp-1', title: 'Nhóm', isGroup: true),
                ],
              ),
            ),
          ));
          await settle(tester);
          expect(find.byKey(const Key('connectCallAudio')), findsNWidgets(2));
          expect(tester.takeException(), isNull);
          await tester.tap(find.byKey(const Key('connectCallVideo')).first);
          await tester.pump();
          expect((h.controller.phase, h.controller.source.id, h.controller.me), (CallPhase.preview, 'partner:abc', cu));
          h.controller.cancelPreview();
          // Doanh nghiệp tắt gọi: ẩn nút.
          source.config = const CallConfig(enabled: false, maxParticipants: 8);
          CallService.instance.sourcesRevision.value++;
          await tester.pump();
          expect(find.byKey(const Key('connectCallAudio')), findsNothing);
        });
      }
    }

    test('"Họp online" ở menu ⋯ khi doanh nghiệp bật họp; vào phòng họp qua nguồn cầu nối (phiên nhân viên không đổi doanh nghiệp)', () async {
      AuthProvider.instance = TestAuth(staff: true);
      final actions = await partnerConnectMeetingActions(tenantCode: 'abc', conversationId: 'conv-abc-1', title: 'Chị Hoa');
      expect(actions.map((a) => a.label), ['Họp online']);
      h.controller.setConfig(const CallConfig(enabled: true, maxParticipants: 25));
      // Không cần BuildContext thật cho đường vào phòng: dùng một context rỗng của widget test là đủ; ở đây gọi qua CallService.
      final ok = await CallService.instance.openConnectMeeting('mt-1', 'Họp tiến độ', micOn: true, cameraOn: false, sourceId: source.id);
      expect(ok, isTrue);
      expect((h.controller.isMeeting, h.controller.source.id), (true, 'partner:abc'));
      await h.controller.confirmPreview(h.controller.prefs);
      expect(papi.joins, ['mt-1']);
      expect(h.api.calls, isEmpty);
    });

    testWidgets('joinConnectCustomerMeeting (phiên nhân viên, doanh nghiệp cầu nối): xem trước phòng họp ở nguồn cầu nối', (tester) async {
      AuthProvider.instance = TestAuth(staff: true);
      await tester.pumpWidget(MaterialApp(home: Builder(builder: (ctx) => Scaffold(body: TextButton(onPressed: () => joinConnectCustomerMeeting(ctx, tenantCode: 'ABC', meetingId: 'mt-1'), child: const Text('join'))))));
      await tester.tap(find.text('join'));
      await settle(tester);
      expect((h.controller.phase, h.controller.isMeeting, h.controller.source.id), (CallPhase.preview, true, 'partner:abc'));
    });

    test('ConnectGoiHop.customer(<mã-dn>) ở phiên nhân viên: cổng cầu nối (họp, thiết bị, người mời thêm)', () {
      AuthProvider.instance = TestAuth(staff: true);
      expect(ConnectGoiHop.customer('abc')?.tenantCode, 'abc');
      expect(ConnectServices.instance, isNotNull);
    });
  });
}
