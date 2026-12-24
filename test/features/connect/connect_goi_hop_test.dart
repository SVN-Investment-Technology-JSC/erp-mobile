// web_theme_codemod: bỏ qua tệp (test so đúng mã màu xanh cố định của mẫu phía khách).
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/call/domain/call_accept_logic.dart';
import 'package:power_quality_analysis/features/call/domain/call_card_logic.dart';
import 'package:power_quality_analysis/features/call/domain/call_controller.dart';
import 'package:power_quality_analysis/features/call/domain/call_models.dart';
import 'package:power_quality_analysis/features/call/domain/call_push_logic.dart';
import 'package:power_quality_analysis/features/call/domain/call_room.dart';
import 'package:power_quality_analysis/features/call/presentation/call_service.dart';
import 'package:power_quality_analysis/features/call/presentation/screens/call_screen.dart';
import 'package:power_quality_analysis/features/chat/data/models/chat_models.dart';
import 'package:power_quality_analysis/features/connect/call/connect_call_api.dart';
import 'package:power_quality_analysis/features/connect/call/connect_call_prefs_section.dart';
import 'package:power_quality_analysis/features/connect/call/connect_customer_call_view.dart';
import 'package:power_quality_analysis/features/connect/call/connect_goi_hop.dart';
import 'package:power_quality_analysis/features/connect/call/connect_goi_hop_api.dart';
import 'package:power_quality_analysis/features/connect/call/connect_meeting_chat_card.dart';
import 'package:power_quality_analysis/features/connect/call/connect_meeting_room_view.dart';
import 'package:power_quality_analysis/features/connect/call/connect_meetings_screen.dart';
import 'package:power_quality_analysis/features/connect/call/connect_staff_goi_hop.dart';
import 'package:power_quality_analysis/features/connect/data/api/connect_http.dart';
import 'package:power_quality_analysis/features/connect/data/api/connect_parsers.dart';
import 'package:power_quality_analysis/features/connect/data/connect_chat_mapper.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_links.dart';

import '../call/call_connect_flow_test.dart' show CallFlow, ScriptRoom, connectOk;
import '../call/call_controller_test.dart' show FakeApi, me;
import 'connect_test_support.dart';

/// Trạng thái cuộc gọi Connect (khách [me] gọi doanh nghiệp), mặc định 1-1 với nhân viên "Chị Lan".
CallState connectState({bool group = false, Map<String, String> people = const {me: 'joined', 'staff-lan': 'joined'}, Map<String, String> names = const {'staff-lan': 'Chị Lan'}, String callId = 'c1'}) =>
    CallState.tryParse({
      'callId': callId,
      'media': 'audio',
      'initiatorId': me,
      'hostId': 'staff-lan',
      'mode': group ? 'room' : 'pair',
      'status': 'active',
      'participants': [for (final e in people.entries) {'userId': e.key, 'status': e.value}],
      'maxParticipants': 8,
      'startedAt': '2026-12-23T07:00:00Z',
      'answeredAt': '2026-12-23T07:00:05Z',
      'connect': {
        'conversationId': 'conv-1',
        'customerId': me,
        'customerName': 'Khách A',
        'staffName': group ? '' : 'Chị Lan',
        'callerType': 'customer',
        'tenantCode': 'abc',
        'businessName': 'ABC Logistics',
        'group': group,
        'conversationKind': group ? 'group' : 'direct',
        'customerIds': [me, if (group) 'cust-2'],
        'names': names,
      },
    })!;

Map<String, dynamic> meetingJson({String id = 'mt-1', String status = 'scheduled', String scheduledAt = '2026-12-23T07:00:00Z', String endAt = '2026-12-23T08:00:00Z', String joinPath = '/abc/hop/mt-1'}) => {
  'id': id,
  'conversationId': 'conv-1',
  'conversationTitle': 'ABC Logistics',
  'title': 'Review tiến độ dự án kho',
  'scheduledAt': scheduledAt,
  'endAt': endAt,
  'status': status,
  'live': false,
  'createdBy': {'type': 'staff', 'id': 's1', 'name': 'Chị Lan'},
  'participants': [
    {'type': 'staff', 'id': 's1', 'name': 'Chị Lan'},
  ],
  'participantCount': 5,
  'order': {'id': 'o1', 'code': 'DH-001'},
  'joinPath': joinPath,
  'copyLink': 'https://connect.svndts.com$joinPath',
  'canCancel': true,
  'lastSession': null,
};

/// Giờ Việt Nam 23/12/2026 10:00 (UTC 03:00).
final DateTime fixedNow = DateTime.utc(2026, 12, 23, 3);

class _Server {
  final List<String> sent = [];
  final Map<String, Object? Function(Object? data, Map<String, dynamic>? query)> routes = {};

  Future<dynamic> send(String method, String path, {Object? data, Map<String, dynamic>? query}) async {
    sent.add('$method $path${query == null || query.isEmpty ? '' : ' $query'}${data == null ? '' : ' $data'}');
    final r = routes['$method $path'];
    if (r == null) throw const ConnectApiException(status: 404, message: 'Không có');
    return r(data, query);
  }
}

class _MeetApi extends FakeApi {
  CallAck Function(int n)? joinAck;
  int joins = 0;

  @override
  Future<CallAck> joinMeeting(String code) async {
    calls.add('join:$code');
    joins++;
    return joinAck?.call(joins) ?? CallAck.fail('not_found', '');
  }
}

void main() {
  connectTestSetUpAll();
  tearDown(() {
    ConnectGoiHop.reset();
    ConnectNetworkType.override = null;
    CallService.instance.debugUseController(null);
  });

  group('hợp đồng W6 (logic thuần)', () {
    test('CallState: khối connect của cuộc nhóm (group, customerIds, names) và khách trong phòng họp (guests, connectGuests)', () {
      final s = connectState(group: true, names: {'staff-lan': 'Chị Lan', 'cust-2': 'Anh Tuấn'});
      expect(s.connect!.group, isTrue);
      expect(s.connect!.conversationKind, 'group');
      expect(s.connect!.isCustomer('CUST-2'), isTrue);
      expect(s.connect!.isCustomer('staff-lan'), isFalse);
      expect(s.connect!.nameOf('cust-2'), 'Anh Tuấn');
      final room = CallState.tryParse({
        'callId': 'r1',
        'status': 'active',
        'meeting': {'id': 'chat-meeting-1', 'code': '', 'title': 'Họp'},
        'guests': {me: 'Khách A', 'bad': ''},
        'connectGuests': [me],
      })!;
      expect(room.isMeeting, isTrue);
      expect(room.meetingCode, isNull, reason: 'khách không thấy mã link họp');
      expect(room.guests, {me: 'Khách A'});
      expect(room.connectGuests, [me]);
    });

    test('tiêu đề màn cuộc gọi của khách: "<nhân viên> – <doanh nghiệp>", cuộc nhóm "Cuộc gọi nhóm – <doanh nghiệp>"', () {
      expect(connectCallPeerTitle(connectState(), me), 'Chị Lan – ABC Logistics');
      expect(connectCallPeerTitle(connectState(group: true), me), 'Cuộc gọi nhóm – ABC Logistics');
      expect(connectCallInitials('Chị Lan'), 'CL');
      expect(connectCallInitials(''), '?');
    });

    test('"Cuộc gọi mã hoá · Wi-Fi tốt": chất lượng tệ nhất của LiveKit + loại mạng của máy', () {
      expect(connectCallQualityText([CallNetworkQuality.excellent, CallNetworkQuality.good], 'wifi'), 'Cuộc gọi mã hoá · Wi-Fi tốt');
      expect(connectCallQualityText([CallNetworkQuality.good, CallNetworkQuality.poor], 'mobile'), 'Cuộc gọi mã hoá · 4G/5G yếu');
      expect(connectCallQualityText([CallNetworkQuality.lost], null), 'Cuộc gọi mã hoá · Mạng mất kết nối');
      expect(connectCallQualityText(const [], 'ethernet'), 'Cuộc gọi mã hoá · Mạng dây');
    });

    test('cuộc họp: đọc ConnectMeetingView (mã phòng nội bộ của bản nhân viên), giờ theo mẫu, sắp diễn ra, kiểm giờ lên lịch', () {
      final m = ConnectMeetingView.tryParse(meetingJson())!;
      expect(m.participantCount, 5);
      expect(m.orderCode, 'DH-001');
      expect(m.staffMeetingCode, isNull);
      expect(ConnectMeetingView.tryParse(meetingJson(joinPath: '/meet/AbC123'))!.staffMeetingCode, 'AbC123');
      expect(formatConnectMeetingTime(m.scheduledAt, m.endAt, now: fixedNow), 'Hôm nay 14:00–15:00');
      expect(formatConnectMeetingTime(DateTime.utc(2026, 12, 24, 2, 30), DateTime.utc(2026, 12, 24, 3), now: fixedNow), 'Ngày mai 09:30–10:00');
      expect(formatConnectMeetingTime(DateTime.utc(2026, 12, 26, 7), DateTime.utc(2026, 12, 26, 8), now: fixedNow), 'Thứ 7, 26/12 14:00–15:00');
      final list = connectUpcomingMeetings([
        m,
        ConnectMeetingView.tryParse(meetingJson(id: 'x', status: 'cancelled'))!,
        ConnectMeetingView.tryParse(meetingJson(id: 'y', scheduledAt: '2026-12-22T07:00:00Z', endAt: '2026-12-22T08:00:00Z'))!,
      ], fixedNow);
      expect(list.map((e) => e.id), ['mt-1']);
      expect(connectMeetingScheduleError(fixedNow.subtract(const Duration(hours: 1)), fixedNow, 30), 'Giờ họp phải ở tương lai.');
      expect(connectMeetingScheduleError(fixedNow.add(const Duration(days: 31)), fixedNow, 30), 'Chỉ lên lịch được trong 30 ngày tới.');
      expect(connectMeetingScheduleError(fixedNow.add(const Duration(hours: 1)), fixedNow, 30), isNull);
      expect(connectDefaultMeetingStart(DateTime(2026, 12, 23, 10, 5)), DateTime(2026, 12, 23, 10, 30));
      expect(connectMeetingDurationLabel(90), '1 giờ 30 phút');
    });

    test('thẻ cuộc họp trong chat: systemEvent connect.meeting (mời / nhắc / huỷ / biên bản)', () {
      final ev = {
        'type': 'connect.meeting',
        'meeting': {
          'card': 'summary',
          'meetingId': 'mt-1',
          'title': 'Review',
          'scheduledAt': '2026-12-23T07:00:00Z',
          'endAt': '2026-12-23T08:00:00Z',
          'participantCount': 3,
          'createdByName': 'Chị Lan',
          'order': null,
          'session': {
            'startedAt': '2026-12-23T07:02:00Z',
            'endedAt': '2026-12-23T07:47:00Z',
            'durationMinutes': 45,
            'attendees': [
              {'type': 'staff', 'id': 's1', 'name': 'Lan'},
              {'type': 'customer', 'id': 'c1', 'name': 'Tuấn'},
            ],
            'minutes': 'Chốt tiến độ',
            'recordingUrl': 'http://x',
          },
        },
      };
      final meta = connectMeetingCardOf(ev)!;
      expect(connectMeetingCardHeading(meta), 'Biên bản họp');
      expect(connectMeetingSessionLine(meta), '14:02–14:47 · 45 phút · 2 người: Lan, Tuấn');
      expect(connectSafeHttps(meta.session!.recordingUrl), isNull, reason: 'chỉ nhận https');
      expect(meta.actionable(fixedNow), isFalse);
      expect(connectMeetingCardOf({'type': 'group.dissolved'}), isNull);
      final invited = connectMeetingCardOf({...ev, 'meeting': {...ev['meeting'] as Map, 'card': 'invited', 'session': null}})!;
      expect(connectMeetingCardHeading(invited), 'Mời họp online · Chị Lan');
      expect(invited.actionable(fixedNow), isTrue);
      // Tin hệ thống mang systemEvent đi tới khung chat dùng chung.
      final msg = connectMessageToChat(parseMessage({'id': 'm1', 'conversationId': 'conv-1', 'senderId': 'system', 'kind': 'system', 'body': '📹 Mời họp online', 'createdAt': '2026-12-23T03:00:00Z', 'systemEvent': ev}));
      expect(msg.kind, 'system');
      expect(msg.systemEvent!['type'], 'connect.meeting');
    });

    test('lịch sử gọi: dòng tổng và chữ từng dòng giống web', () {
      final page = ConnectCallLogPage.fromJson({
        'items': [
          {'id': 'l1', 'callId': 'c1', 'conversationId': 'conv-1', 'direction': 'inbound', 'media': 'audio', 'group': false, 'outcome': 'answered', 'durationSeconds': 192, 'staff': [{'id': 's1', 'name': 'Lan'}], 'customers': [], 'startedAt': '2026-12-23T03:00:00Z'},
          {'id': 'l2', 'callId': 'c2', 'conversationId': 'conv-1', 'direction': 'outbound', 'media': 'video', 'group': true, 'outcome': 'missed', 'durationSeconds': 0, 'staff': [], 'customers': [{'id': 'k1', 'name': 'Tuấn'}]},
        ],
        'summary': {'total': 12, 'answered': 10, 'missed': 2, 'totalSeconds': 3900},
        'nextBefore': 'cursor',
      });
      expect(connectCallLogSummaryText(page.summary), '12 cuộc · 1 giờ 05 phút · 2 nhỡ');
      expect(connectCallLogSummaryText(const ConnectCallLogSummary()), 'Chưa có cuộc gọi nào.');
      final a = connectCallLogText(page.items[0]);
      expect((a.title, a.detail, a.missed), ('Khách gọi đến · 3 phút 12 giây', 'Cuộc gọi thoại · Lan', false));
      final b = connectCallLogText(page.items[1]);
      expect((b.title, b.detail, b.missed), ('Cuộc gọi nhỡ · gọi khách', 'Cuộc gọi nhóm video · Khách: Tuấn', true));
      expect(page.nextBefore, 'cursor');
    });

    test('người mời thêm: bản của khách không có chức danh; enabled=false ẩn nút', () {
      final c = ConnectCallCandidates.fromJson({
        'enabled': true,
        'maxParticipants': 8,
        'staff': [{'type': 'staff', 'id': 's2', 'name': 'Anh Hùng', 'subtitle': null, 'member': true}],
        'customers': [{'type': 'customer', 'id': 'k2', 'name': 'Chị Mai', 'subtitle': null, 'member': true}, {'name': 'thiếu id'}],
      });
      expect(c.all.map((p) => p.id), ['k2', 's2']);
      expect(c.customers.single.isCustomer, isTrue);
      expect(ConnectCallCandidates.fromJson(null).enabled, isFalse);
    });

    test('thẻ cuộc gọi nhóm Connect: "Cuộc gọi nhóm · n người", "Không ai trả lời", "Cuộc gọi nhóm nhỡ"', () {
      final info = CallCardInfo.tryParse({
        'callId': 'c1', 'media': 'audio', 'mode': 'room', 'group': true, 'joinedCount': 3, 'names': {'s1': 'Lan', 'k1': 'Tuấn'},
        'initiatorId': 's1', 'answeredAt': '2026-12-23T03:00:00Z', 'durationSeconds': 312,
        'participants': [{'userId': 's1', 'status': 'left'}],
      })!;
      expect(info.connectGroup, isTrue);
      expect(info.joined, 3);
      expect(info.names['k1'], 'Tuấn');
      String t({required bool answered, required bool outgoing, String end = 'hangup'}) =>
          connectGroupCallCardText(media: CallMedia.audio, answered: answered, outgoing: outgoing, joinedCount: 3, durationSeconds: 312, endReason: end, durationText: '5 phút 12 giây').title;
      expect(t(answered: true, outgoing: false), 'Cuộc gọi nhóm · 3 người');
      expect(t(answered: false, outgoing: true), 'Không ai trả lời');
      expect(t(answered: false, outgoing: false), 'Cuộc gọi nhóm nhỡ');
      expect(t(answered: true, outgoing: true, end: 'join_timeout'), 'Không kết nối được');
    });

    test('chuông nhóm của khách (connect.call.incoming + group): "<người mời> mời bạn vào cuộc gọi nhóm", dòng phụ tên nhóm · doanh nghiệp', () {
      final p = CallPushIncoming.tryParse({
        'type': 'connect.call.incoming',
        'callId': 'c1',
        'conversationId': 'conv-1',
        'tenantCode': 'abc',
        'businessName': 'ABC Logistics',
        'media': 'audio',
        'fromName': 'Chị Lan',
        'group': true,
        'conversationTitle': 'Dự án kho',
        'ringTimeoutMs': 40000,
        'expiresAt': DateTime.now().toUtc().add(const Duration(seconds: 40)).toIso8601String(),
      })!;
      expect(p.isGroup, isTrue);
      expect(p.title, 'Chị Lan mời bạn vào cuộc gọi nhóm');
      expect(p.body, 'Cuộc gọi thoại nhóm · Dự án kho · ABC Logistics');
    });

    test('link phòng họp của khách /<mã-dn>/hop/<id>: nhận cả link đầy đủ và đường dẫn App Links', () {
      final full = ConnectLink.tryParse('https://connect.svndts.com/abc/hop/mt-1', connectHost: 'connect.svndts.com')!;
      expect((full.tenantCode, full.meetingId, full.isMeeting, full.isInvite), ('abc', 'mt-1', true, false));
      final path = ConnectLink.tryParsePath('/abc/hop/mt-1?x=1')!;
      expect(path.meetingId, 'mt-1');
      expect(ConnectLink.tryParse('savinaerp://connect/abc/hop/mt-1')!.meetingId, 'mt-1');
      expect(ConnectLink.tryParsePath('/abc/hop'), isNull);
      expect(ConnectLink(tenantCode: 'abc', meetingId: 'mt-1').toWebLink(), endsWith('/abc/hop/mt-1'));
    });
  });

  group('cổng REST', () {
    test('khách: meetings/config, danh sách theo hội thoại, Họp ngay (scheduledAt null), huỷ, call-prefs, call-candidates', () async {
      final s = _Server();
      s.routes['GET /api/connect/v1/meetings/config'] = (_, _) => {'enabled': true, 'customerCanCreate': true, 'maxScheduleDays': 7, 'defaultMinutes': 30, 'groupCallsEnabled': true, 'customerAddPeople': false};
      s.routes['GET /api/connect/v1/meetings'] = (_, q) => {'items': [meetingJson()]};
      s.routes['POST /api/connect/v1/meetings'] = (d, _) => meetingJson();
      s.routes['POST /api/connect/v1/meetings/mt-1/cancel'] = (_, _) => meetingJson(status: 'cancelled');
      s.routes['GET /api/connect/v1/me/call-prefs'] = (_, _) => {'micOn': false, 'ringEnabled': false};
      s.routes['PUT /api/connect/v1/me/call-prefs'] = (d, _) => {'ringEnabled': (d as Map)['ringEnabled']};
      s.routes['GET /api/connect/v1/chat/conversations/conv-1/call-candidates'] = (_, _) => {'enabled': true, 'maxParticipants': 4, 'staff': [], 'customers': []};
      final api = ConnectCustomerGoiHopApi(tenantCode: 'abc', send: s.send);
      final config = await api.config();
      expect((config.enabled, config.customerCanCreate, config.maxScheduleDays, config.groupCallsEnabled, config.customerAddPeople), (true, true, 7, true, false));
      expect((await api.list(conversationId: 'conv-1')).single.title, 'Review tiến độ dự án kho');
      await api.create(conversationId: 'conv-1', title: 'Họp', durationMinutes: 30);
      expect(s.sent.last, contains('scheduledAt: null'), reason: '"Họp ngay" gửi scheduledAt null');
      expect((await api.cancel('mt-1'))!.isCancelled, isTrue);
      final prefs = await api.prefs();
      expect((prefs.micOn, prefs.ringEnabled, prefs.speakerOn), (false, false, true));
      expect((await api.savePrefs({'ringEnabled': true})).ringEnabled, isTrue);
      expect((await api.candidates('conv-1')).maxParticipants, 4);
      expect(s.sent.any((x) => x.startsWith('GET /api/connect/v1/meetings {conversationId: conv-1}')), isTrue);
    });

    test('khách: lỗi đọc cấu hình / người mời → tắt (không ném)', () async {
      final api = ConnectCustomerGoiHopApi(tenantCode: 'abc', send: _Server().send);
      expect((await api.config()).enabled, isFalse);
      expect((await api.candidates('conv-1')).enabled, isFalse);
      expect((await api.prefs()).ringEnabled, isTrue);
    });

    test('nhân viên: call-settings, call-candidates?q (từ 2 ký tự), lịch sử gọi theo khách, mời họp với đồng nghiệp', () async {
      final s = _Server();
      s.routes['GET call-settings'] = (_, _) => {'groupCallsEnabled': false, 'groupCallMax': 99, 'meetingReminderMinutes': 15};
      s.routes['PUT call-settings'] = (d, _) => {'groupCallsEnabled': true};
      s.routes['GET chat/conversations/conv-1/call-candidates'] = (_, q) => {'enabled': true, 'staff': [], 'customers': []};
      s.routes['GET customers/k1/calls'] = (_, q) => {'items': [], 'summary': {'total': 0}, 'nextBefore': null};
      s.routes['POST chat/conversations/conv-1/meetings'] = (d, _) => meetingJson(joinPath: '/meet/AbC123');
      final api = ConnectStaffGoiHopApi(send: s.send);
      final settings = await api.settings();
      expect((settings.groupCallsEnabled, settings.groupCallMax), (false, 50), reason: 'kẹp vào giới hạn 2–50');
      expect((await api.saveSettings({'groupCallsEnabled': true})).groupCallsEnabled, isTrue);
      await api.candidates('conv-1', query: 'a');
      await api.candidates('conv-1', query: 'an');
      expect(s.sent.where((x) => x.startsWith('GET chat/conversations/conv-1/call-candidates')).toList(), [
        'GET chat/conversations/conv-1/call-candidates',
        'GET chat/conversations/conv-1/call-candidates {q: an}',
      ]);
      await api.callsOfCustomer('k1', limit: 5);
      expect(s.sent.last, 'GET customers/k1/calls {limit: 5}');
      final m = await api.createMeeting('conv-1', title: 'Họp', scheduledAt: DateTime.utc(2026, 12, 24, 2), durationMinutes: 60, staffUserIds: const ['s9']);
      expect(m.staffMeetingCode, 'AbC123');
      expect(s.sent.last, contains('staffUserIds: [s9]'));
      expect(s.sent.last, contains('scheduledAt: 2026-12-24T02:00:00.000Z'));
    });

    test('ConnectCustomerCallApi: "Thêm người" POST calls/:id/add {userIds, customerIds}; vào phòng họp POST calls/meetings/:id/join (thẻ giữ lại)', () async {
      final sent = <String>[];
      final api = ConnectCustomerCallApi(
        tenantCode: 'abc',
        tenants: () => const ['abc'],
        send: (t, method, path, {data}) async {
          sent.add('$t $method $path $data');
          if (path.endsWith('/add')) return {'ok': true, 'call': connectState(group: true).toJsonForTest()};
          if (path.contains('/meetings/mt-1/join')) {
            return {'ok': true, 'call': {'callId': 'room-9', 'status': 'active', 'meeting': {'id': 'x', 'code': '', 'title': 'Họp'}}, 'token': {'url': 'wss://lk', 'token': 'meet-token', 'identity': me, 'isHost': false}};
          }
          if (path.contains('/meetings/mt-2/join')) return {'ok': false, 'error': 'not_started', 'message': 'Cuộc họp chưa bắt đầu.'};
          throw const ConnectApiException(status: 404);
        },
      );
      final ack = await api.addPeople('c1', userIds: const ['s2'], customerIds: const ['k2']);
      expect(ack.ok, isTrue);
      expect(sent.single, 'abc POST /api/connect/v1/calls/c1/add {userIds: [s2], customerIds: [k2]}');
      expect((await api.addPeople('c1')).error, 'invalid');
      final join = await api.joinMeeting('mt-1');
      expect(join.call!.callId, 'room-9');
      expect((await api.token('room-9')).token, 'meet-token', reason: 'không xin lại thẻ');
      expect(ConnectCustomerCallApi.tenantOf('room-9'), 'abc');
      expect((await api.joinMeeting('mt-2')).error, 'not_started');
    });
  });

  group('màn cuộc gọi của khách (mẫu màn 13)', () {
    testWidgets('nền xanh đậm, "<nhân viên> – <doanh nghiệp>", "Đang gọi… mm:ss", "Cuộc gọi mã hoá · Wi-Fi tốt", 4 nút, nút đỏ, chân lịch sử gọi', (tester) async {
      ConnectNetworkType.override = () => Stream.value('wifi');
      final none = _Server();
      ConnectGoiHop.customerOverride = (code) => ConnectCustomerGoiHopApi(tenantCode: code, send: none.send);
      late CallFlow f;
      await tester.runAsync(() async {
        f = CallFlow(scripts: [connectOk])
          ..nextRemotes = [const CallParticipantView(identity: 'staff-lan', name: 'Lan', isLocal: false, micOn: true, micPublished: true, mediaConnected: true, audioReceiving: true, quality: CallNetworkQuality.good)];
        await f.startCall();
        f.controller.onState(connectState());
      });
      CallService.instance.debugUseController(f.controller, customer: true);
      await tester.pumpWidget(const MaterialApp(home: CallScreen()));
      await tester.pump();
      expect(find.byKey(const Key('connectCustomerCallView')), findsOneWidget);
      expect(find.text('Chị Lan – ABC Logistics'), findsOneWidget);
      expect(find.text('CL'), findsOneWidget, reason: 'ảnh đại diện tròn lớn');
      final status = tester.widget<Text>(find.byKey(const Key('connectCallStatus'))).data!;
      expect(status, startsWith('Đang gọi… '));
      expect(RegExp(r'\d\d:\d\d$').hasMatch(status), isTrue);
      expect(find.text('Cuộc gọi mã hoá · Wi-Fi tốt'), findsOneWidget);
      for (final label in ['Tắt tiếng', 'Loa ngoài', 'Video']) {
        expect(find.text(label), findsOneWidget);
      }
      expect(find.text('Thêm người'), findsNothing, reason: 'công ty chưa bật / chưa có cổng');
      expect(find.text('Lịch sử gọi được lưu vào hồ sơ khách hàng ERP'), findsOneWidget);
      final before = f.controller.prefs.speakerOn;
      await tester.tap(find.byKey(const Key('connectCallSpeaker')));
      await tester.pump();
      expect(f.controller.prefs.speakerOn, !before, reason: 'đổi loa thật của điện thoại');
      expect(f.room.speakerCalls.last, !before);
      final container = tester.widget<Container>(find.byKey(const Key('connectCustomerCallView')));
      expect(container.color!.toARGB32(), 0xFF1B1E24, reason: 'màn gọi của khách: nền tối trung tính (kiểu ERP)');
      final pill = tester.widgetList<Container>(find.descendant(of: find.byKey(const Key('connectCallSpeaker')), matching: find.byType(Container))).firstWhere((x) => x.decoration is BoxDecoration && (x.decoration as BoxDecoration).shape == BoxShape.circle);
      final on = f.controller.prefs.speakerOn;
      expect((pill.decoration as BoxDecoration).color!.toARGB32(), on ? 0xFFFFC90A : isNot(0xFFFFC90A), reason: 'nút đang bật nền màu nhấn của doanh nghiệp (ABC chưa chỉnh: mặc định ERP)');
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(() async {
        f.controller.dispose();
        await Future<void>.delayed(const Duration(milliseconds: 20));
      });
    });

    testWidgets('"👥 Thêm người": chọn người của hội thoại, mời bằng REST/socket với customerIds; cuộc từ 3 người hiện lưới', (tester) async {
      ConnectNetworkType.override = () => Stream.value(null);
      final s = _Server();
      s.routes['GET /api/connect/v1/chat/conversations/conv-1/call-candidates'] = (_, _) => {
        'enabled': true,
        'maxParticipants': 8,
        'staff': [{'id': 's2', 'name': 'Anh Hùng'}],
        'customers': [{'id': 'cust-2', 'name': 'Chị Mai'}],
      };
      ConnectGoiHop.customerOverride = (code) => ConnectCustomerGoiHopApi(tenantCode: code, send: s.send);
      late CallFlow f;
      await tester.runAsync(() async {
        f = CallFlow(scripts: [connectOk])..nextRemotes = [const CallParticipantView(identity: 'staff-lan', name: 'Lan', isLocal: false, micOn: true, mediaConnected: true, audioReceiving: true)];
        await f.startCall();
        f.controller.onState(connectState());
      });
      CallService.instance.debugUseController(f.controller, customer: true);
      await tester.pumpWidget(const MaterialApp(home: CallScreen()));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
      expect(find.text('Thêm người'), findsOneWidget);
      await tester.tap(find.byKey(const Key('connectCallAddPeople')));
      await tester.pumpAndSettle();
      expect(find.text('Khách trong cuộc trò chuyện'), findsOneWidget);
      expect(find.text('Chị Mai'), findsOneWidget);
      await tester.tap(find.byKey(const Key('connectAddPerson_cust-2')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('connectAddPeopleSubmit')));
      await tester.pumpAndSettle();
      expect(f.api.calls, contains('addPeople:|cust-2'));
      // Người thứ ba vào: lưới người tham gia.
      f.room.remotes = [
        const CallParticipantView(identity: 'staff-lan', name: 'Lan', isLocal: false, micOn: true, speaking: true, mediaConnected: true, audioReceiving: true),
        const CallParticipantView(identity: 'cust-2', name: 'Mai', isLocal: false, micOn: false, mediaConnected: true),
      ];
      f.controller.onState(connectState(group: true, people: {me: 'joined', 'staff-lan': 'joined', 'cust-2': 'joined'}, names: {'staff-lan': 'Chị Lan', 'cust-2': 'Chị Mai'}));
      f.room.handlers.onChange();
      await tester.pump();
      expect(find.byKey(const Key('connectTile_staff-lan')), findsOneWidget);
      expect(find.text('Chị Lan (đang nói)'), findsOneWidget);
      expect(find.text('Chị Mai'), findsOneWidget);
      expect(find.text('Bạn'), findsOneWidget);
      expect(find.text('Cuộc gọi nhóm – ABC Logistics'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(() async {
        f.controller.dispose();
        await Future<void>.delayed(const Duration(milliseconds: 20));
      });
    });
  });

  group('họp online của khách (mẫu màn 14)', () {
    testWidgets('trang Họp online: "Họp ngay", "Lên lịch họp", "Sắp diễn ra", thẻ [Tham gia] [Sao chép link]; Họp ngay tạo rồi vào phòng', (tester) async {
      await setScreen(tester, width: 400, height: 900);
      final s = _Server();
      s.routes['GET /api/connect/v1/meetings/config'] = (_, _) => {'enabled': true, 'customerCanCreate': true, 'maxScheduleDays': 30, 'defaultMinutes': 60};
      s.routes['GET /api/connect/v1/meetings'] = (_, _) => {'items': [meetingJson()]};
      s.routes['POST /api/connect/v1/meetings'] = (_, _) => meetingJson(id: 'mt-new');
      final joined = <String>[];
      final copied = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') copied.add((call.arguments as Map)['text'] as String);
        return null;
      });
      await tester.pumpWidget(MaterialApp(
        home: ConnectCustomerMeetingsScreen(
          tenantCode: 'abc',
          conversationId: 'conv-1',
          api: ConnectCustomerGoiHopApi(tenantCode: 'abc', send: s.send),
          now: () => fixedNow,
          onJoin: (m) async => joined.add(m.id),
        ),
      ));
      await tester.pumpAndSettle();
      expect(find.text('Họp online'), findsOneWidget);
      expect(find.text('Tạo'), findsOneWidget);
      expect(find.text('Họp ngay'), findsOneWidget);
      expect(find.text('Lên lịch họp'), findsOneWidget);
      expect(find.text('Sắp diễn ra'), findsOneWidget);
      expect(find.text('Review tiến độ dự án kho'), findsOneWidget);
      expect(find.text('Hôm nay 14:00–15:00 · 5 người tham gia'), findsOneWidget);
      expect(find.text('[Tham gia]'), findsOneWidget);
      expect(find.text('[Sao chép link]'), findsOneWidget);
      expect(find.text('Ghi hình, chia sẻ màn hình, biên bản họp tự gắn vào kênh/đơn hàng.'), findsOneWidget);
      await tester.tap(find.text('[Sao chép link]'));
      await tester.pump();
      expect(copied, ['https://connect.svndts.com/abc/hop/mt-1']);
      await tester.tap(find.text('[Tham gia]'));
      await tester.pump();
      expect(joined, ['mt-1']);
      await tester.tap(find.byKey(const Key('connectMeetNow')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('connectMeetingForm')), findsOneWidget);
      expect(find.text('Bắt đầu họp'), findsOneWidget);
      await tester.tap(find.byKey(const Key('connectMeetingSubmit')));
      await tester.pumpAndSettle();
      expect(s.sent.where((x) => x.startsWith('POST /api/connect/v1/meetings')).single, contains('scheduledAt: null'));
      expect(joined, ['mt-1', 'mt-new'], reason: 'Họp ngay: tạo xong vào phòng luôn');
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null);
    });

    testWidgets('công ty tắt khách tạo họp: không có Họp ngay / Lên lịch họp; lên lịch: giờ trong quá khứ bị chặn', (tester) async {
      await setScreen(tester, width: 400, height: 900);
      final s = _Server();
      s.routes['GET /api/connect/v1/meetings/config'] = (_, _) => {'enabled': true, 'customerCanCreate': false};
      s.routes['GET /api/connect/v1/meetings'] = (_, _) => {'items': []};
      await tester.pumpWidget(MaterialApp(home: ConnectCustomerMeetingsScreen(tenantCode: 'abc', conversationId: 'conv-1', api: ConnectCustomerGoiHopApi(tenantCode: 'abc', send: s.send), now: () => fixedNow)));
      await tester.pumpAndSettle();
      expect(find.text('Họp ngay'), findsNothing);
      expect(find.text('Tạo'), findsNothing);
      expect(find.text('Chưa có cuộc họp nào sắp diễn ra.'), findsOneWidget);
    });

    testWidgets('thẻ cuộc họp trong chat: "Mời họp online · <người mời>", giờ, [Tham gia] mở phòng', (tester) async {
      final joined = <String>[];
      final meta = connectMeetingCardOf({
        'type': 'connect.meeting',
        'meeting': {'card': 'invited', 'meetingId': 'mt-1', 'title': 'Review tiến độ dự án kho', 'scheduledAt': '2026-12-23T07:00:00Z', 'endAt': '2026-12-23T08:00:00Z', 'participantCount': 5, 'createdByName': 'Chị Lan'},
      })!;
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: ConnectMeetingChatCard(meta: meta, customerSide: true, now: () => fixedNow, onJoin: (m) async => joined.add(m.meetingId)))));
      expect(find.text('Mời họp online · Chị Lan'), findsOneWidget);
      expect(find.text('Hôm nay 14:00–15:00 · 5 người tham gia'), findsOneWidget);
      await tester.tap(find.text('[Tham gia]'));
      await tester.pump();
      expect(joined, ['mt-1']);
      // Tin không phải thẻ họp: khung chat vẽ dòng hệ thống như cũ.
      expect(connectMeetingChatCardFor(ChatMessage.fromJson({'id': 'x', 'conversationId': 'c', 'senderId': 's', 'kind': 'system', 'body': 'a', 'createdAt': '2026-12-23T03:00:00Z'})), isNull);
    });

    testWidgets('phòng họp: chờ nhân viên, rồi lưới "(đang nói)", nút micro / camera / trò chuyện / giơ tay / rời (không có chia sẻ màn hình)', (tester) async {
      final api = _MeetApi()..joinAck = (n) => n < 2 ? const CallAck.fail('not_started', '') : CallAck.ok(CallState.tryParse({
        'callId': 'room-1',
        'status': 'active',
        'hostId': 'staff-lan',
        'initiatorId': 'staff-lan',
        'mode': 'room',
        'meeting': {'id': 'chat-m', 'code': '', 'title': 'Review tiến độ dự án kho'},
        'participants': [{'userId': me, 'status': 'joined'}, {'userId': 'staff-lan', 'status': 'joined'}],
        'guests': {me: 'Khách A'},
        'connectGuests': [me],
      })!);
      late ScriptRoom room;
      final c = CallController(
        me: me,
        api: api,
        createRoom: (h) => room = ScriptRoom(h, 1, [], connectOk)..remotes = [const CallParticipantView(identity: 'staff-lan', name: 'Lan', isLocal: false, micOn: true, speaking: true, mediaConnected: true)],
        nameOf: (id) => id == 'staff-lan' ? 'Lan' : id,
        timings: const CallTimings(heartbeat: Duration(hours: 1), meetingWaitRetry: Duration(milliseconds: 30)),
      )..setConfig(const CallConfig(enabled: true, maxParticipants: 25));
      CallService.instance.debugUseController(c, customer: true);
      c.beginMeeting('mt-1', 'Review tiến độ dự án kho');
      late Future<void> joining;
      await tester.runAsync(() async {
        joining = c.confirmPreview(c.prefs);
        await Future<void>.delayed(const Duration(milliseconds: 5));
      });
      await tester.pumpWidget(const MaterialApp(home: CallScreen()));
      await tester.pump();
      expect(find.byKey(const Key('connectMeetingRoom')), findsOneWidget);
      expect(find.text('Đang chờ nhân viên vào phòng…'), findsOneWidget);
      await tester.runAsync(() async {
        await joining;
      });
      await tester.pump();
      expect(c.phase, CallPhase.inCall);
      expect(find.text('Trong phòng họp'), findsOneWidget);
      expect(find.text('Lan (đang nói)'), findsOneWidget);
      expect(find.text('Bạn'), findsOneWidget);
      for (final key in ['connectMeetingMic', 'connectMeetingCamera', 'connectMeetingChat', 'connectMeetingHand', 'connectMeetingLeave']) {
        expect(find.byKey(Key(key)), findsOneWidget, reason: key);
      }
      expect(find.byTooltip('Chia sẻ màn hình'), findsNothing);
      await tester.tap(find.byKey(const Key('connectMeetingHand')));
      await tester.pump();
      expect(c.chat.single.text, kConnectRaiseHandText, reason: 'giơ tay gửi qua chat của phòng như web');
      expect(find.text('✋'), findsOneWidget);
      expect(room.connected, isTrue);
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(() async {
        c.dispose();
        await Future<void>.delayed(const Duration(milliseconds: 20));
      });
    });
  });

  group('nhân viên + cài đặt', () {
    testWidgets('Lịch sử gọi trong thông tin khách: dòng tổng, dòng nhỡ, Xem thêm', (tester) async {
      final s = _Server();
      var page = 0;
      s.routes['GET customers/k1/calls'] = (_, q) {
        page++;
        return {
          'items': [
            {'id': 'l$page', 'callId': 'c', 'conversationId': 'conv-1', 'direction': 'inbound', 'media': 'audio', 'outcome': page == 1 ? 'answered' : 'missed', 'durationSeconds': 65, 'staff': [{'id': 's1', 'name': 'Lan'}]},
          ],
          'summary': {'total': 2, 'answered': 1, 'missed': 1, 'totalSeconds': 65},
          'nextBefore': page == 1 ? 'n1' : null,
        };
      };
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(child: ConnectCallHistorySection(customerId: 'k1', api: ConnectStaffGoiHopApi(send: s.send))))));
      await tester.pumpAndSettle();
      expect(find.text('2 cuộc · 1 phút 5 giây · 1 nhỡ'), findsOneWidget);
      expect(find.text('Khách gọi đến · 1 phút 5 giây'), findsOneWidget);
      await tester.tap(find.byKey(const Key('connectCallHistoryMore')));
      await tester.pumpAndSettle();
      expect(find.text('Cuộc gọi nhỡ · khách gọi đến'), findsOneWidget);
      expect(find.byKey(const Key('connectCallHistoryMore')), findsNothing);
      expect(s.sent.last, contains('before: n1'));
    });

    testWidgets('mời họp (nhân viên): Họp ngay tạo cuộc họp gắn hội thoại rồi mở phòng họp nội bộ /meet/<mã>', (tester) async {
      await setScreen(tester, width: 420, height: 1000);
      final s = _Server();
      s.routes['GET call-settings'] = (_, _) => {'meetingDefaultMinutes': 30};
      s.routes['GET chat/conversations/conv-1/meetings'] = (_, _) => {'items': []};
      s.routes['POST chat/conversations/conv-1/meetings'] = (_, _) => meetingJson(joinPath: '/meet/AbC123');
      final opened = <String>[];
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(body: ConnectStaffMeetingPanel(conversationId: 'conv-1', customerName: 'Chị Mai', api: ConnectStaffGoiHopApi(send: s.send), now: () => fixedNow, onOpenRoom: (code, _) async => opened.add(code))),
      ));
      await tester.pumpAndSettle();
      expect(find.text('Họp online với khách'), findsOneWidget);
      await tester.tap(find.byKey(const Key('connectMeetingSubmit')));
      await tester.pumpAndSettle();
      expect(s.sent.last, contains('title: Họp với Chị Mai'));
      expect(s.sent.last, contains('durationMinutes: 30'));
      expect(opened, ['AbC123']);
    });

    testWidgets('cài đặt cuộc gọi & họp online (nhân viên) và thiết bị mặc định của khách: đổi là lưu ngay', (tester) async {
      await setScreen(tester, width: 420, height: 1400);
      final s = _Server();
      s.routes['GET call-settings'] = (_, _) => {'groupCallsEnabled': true, 'customerAddPeople': true};
      s.routes['PUT call-settings'] = (d, _) => {'groupCallsEnabled': (d as Map)['groupCallsEnabled'] ?? true, 'customerAddPeople': true};
      s.routes['GET /api/connect/v1/me/call-prefs'] = (_, _) => {'ringEnabled': true};
      s.routes['PUT /api/connect/v1/me/call-prefs'] = (d, _) => throw const ConnectApiException(status: 500, message: 'Không lưu được.');
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: ListView(children: [
            ConnectStaffCallSettingsSection(api: ConnectStaffGoiHopApi(send: s.send)),
            ConnectCustomerCallPrefsSection(api: ConnectCustomerGoiHopApi(tenantCode: 'abc', send: s.send)),
          ]),
        ),
      ));
      await tester.pumpAndSettle();
      expect(find.text('Cuộc gọi & họp online'), findsOneWidget);
      await tester.tap(find.byKey(const Key('callSettingsGroup')));
      await tester.pumpAndSettle();
      expect(s.sent.where((x) => x.startsWith('PUT call-settings')).single, contains('groupCallsEnabled: false'));
      expect(tester.widget<SwitchListTile>(find.byKey(const Key('callSettingsCustomerAdd'))).onChanged, isNull, reason: 'tắt gọi nhóm thì khoá "Khách được Thêm người"');
      expect(find.text('Nhận cuộc gọi đến'), findsOneWidget);
      await tester.tap(find.byKey(const Key('callPrefsRing')));
      await tester.pumpAndSettle();
      expect(tester.widget<SwitchListTile>(find.byKey(const Key('callPrefsRing'))).value, isTrue, reason: 'lưu hỏng thì trả về giá trị cũ');
      expect(find.byKey(const Key('callPrefsError')), findsOneWidget);
    });
  });
}

extension on CallState {
  /// JSON tối thiểu để giả máy chủ trả lại trạng thái.
  Map<String, dynamic> toJsonForTest() => {
    'callId': callId,
    'status': status,
    'mode': mode,
    'media': media.wire,
    'initiatorId': initiatorId,
    'hostId': hostId,
    'participants': [for (final p in participants) {'userId': p.userId, 'status': p.status}],
  };
}
