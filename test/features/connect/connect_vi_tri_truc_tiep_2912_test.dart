import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/chat/data/models/chat_location.dart';
import 'package:power_quality_analysis/features/chat/data/models/chat_models.dart';
import 'package:power_quality_analysis/features/chat/data/services/chat_draft_store.dart';
import 'package:power_quality_analysis/features/chat/data/services/chat_service.dart' show LocationGone;
import 'package:power_quality_analysis/features/chat/data/services/live_location_service.dart';
import 'package:power_quality_analysis/features/chat/presentation/screens/chat_thread_screen.dart';
import 'package:power_quality_analysis/features/chat/presentation/widgets/components/chat_location_widgets.dart';
import 'package:power_quality_analysis/features/connect/data/api/api_connect_repositories.dart';
import 'package:power_quality_analysis/features/connect/data/api/connect_http.dart';
import 'package:power_quality_analysis/features/connect/data/api/connect_parsers.dart';
import 'package:power_quality_analysis/features/connect/data/api/connect_partner_api.dart';
import 'package:power_quality_analysis/features/connect/data/connect_chat_mapper.dart';
import 'package:power_quality_analysis/features/connect/data/connect_services.dart';
import 'package:power_quality_analysis/features/connect/data/mock/mock_connect_backend.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_models.dart';
import 'package:power_quality_analysis/features/connect/presentation/chat/connect_chat_thread_backend.dart';
import 'package:power_quality_analysis/features/connect/presentation/inbox/connect_staff_thread.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'connect_test_support.dart';
import 'recording_transport.dart';

class _Api implements LiveLocationApi {
  final List<String> updates = [];
  final List<String> stops = [];
  @override
  Future<bool?> update(String conversationId, String messageId, LiveFix fix) async {
    updates.add('$conversationId/$messageId');
    return true;
  }

  @override
  Future<void> stop(String conversationId, String messageId) async => stops.add('$conversationId/$messageId');
}

class _Source implements LivePositionSource {
  final StreamController<LiveFix> c = StreamController<LiveFix>.broadcast();
  @override
  Stream<LiveFix> watch() => c.stream;
}

Map<String, dynamic> _liveMessage({String? endedAt}) => {
  'id': 'm1',
  'conversationId': 'c1',
  'senderId': 'me',
  'kind': 'text',
  'body': 'Vị trí trực tiếp\nhttps://maps.google.com/?q=21,105',
  'createdAt': '2026-12-29T09:00:00Z',
  'location': {
    'lat': 21.0,
    'lng': 105.0,
    'startedAt': '2026-12-29T09:00:00Z',
    'updatedAt': '2026-12-29T09:05:00Z',
    'liveUntil': '2099-12-29T10:00:00Z',
    'endedAt': endedAt,
    'live': endedAt == null,
    'distanceMeters': 120,
  },
};

void main() {
  connectTestSetUpAll();

  group('API vị trí trực tiếp (svn-connect.md 4.3.6)', () {
    test('gửi liveMinutes; đọc khối ChatLocationMeta; cập nhật / dừng / hành trình đúng hậu tố', () async {
      final t = RecordingTransport()
        ..reply = (m, p) {
          if (p.endsWith('/messages') && m == 'POST') return {'message': _liveMessage()};
          if (p.endsWith('/location/stop')) return {'message': _liveMessage(endedAt: '2026-12-29T09:10:00Z')};
          if (p.endsWith('/location/trail')) {
            return {
              'points': [
                {'lat': 21.0, 'lng': 105.0, 'at': '2026-12-29T09:00:00Z'},
                {'lat': 21.001, 'lng': 105.001, 'at': '2026-12-29T09:01:00Z'},
              ],
              'location': _liveMessage()['location'],
            };
          }
          if (p.endsWith('/location')) return {'live': false};
          return null;
        };
      final repo = ApiConnectChatRepository(t);
      final sent = await repo.sendMessage(
        conversationId: 'c1',
        body: '',
        clientId: 'cl-1',
        location: const ConnectLocation(lat: 21, lng: 105, accuracy: 12, liveMinutes: 60),
      );
      expect((t.calls.last.data as Map)['location'], {'lat': 21.0, 'lng': 105.0, 'accuracy': 12.0, 'liveMinutes': 60});
      final chat = connectMessageToChat(sent);
      expect(chat.location!.isLiveShare, isTrue);
      expect(chat.location!.isLiveAt(DateTime.utc(2027)), isTrue);
      expect(chat.location!.distanceMeters, 120);

      expect(await repo.updateLiveLocation('c1', 'm1', lat: 21.1, lng: 105.1, accuracy: 5), isFalse, reason: 'live: false → app thôi gửi');
      expect((t.calls.last.method, t.calls.last.path), ('POST', 'chat/conversations/c1/messages/m1/location'));
      expect(t.calls.last.data, {'lat': 21.1, 'lng': 105.1, 'accuracy': 5.0});
      final stopped = await repo.stopLiveLocation('c1', 'm1');
      expect(t.calls.last.path, 'chat/conversations/c1/messages/m1/location/stop');
      expect(connectMessageToChat(stopped!).location!.endedAt, isNotNull);
      final trail = await repo.locationTrail('c1', 'm1');
      expect(t.calls.last.path, 'chat/conversations/c1/messages/m1/location/trail');
      expect(trail.points.length, 2);
    });

    test('tin cũ (chỉ lat/lng) vẫn là vị trí tĩnh', () {
      final m = connectMessageToChat(parseMessage({
        'id': 'm2',
        'conversationId': 'c1',
        'senderId': 's',
        'kind': 'text',
        'body': 'Vị trí',
        'createdAt': '2026-12-29T09:00:00Z',
        'location': {'lat': 1, 'lng': 2},
      }));
      expect(m.location!.isLiveShare, isFalse);
    });

    test('kênh gửi theo phía: nhân viên, khách, tài khoản ERP làm khách', () {
      expect(ApiConnectChatRepository(RecordingTransport(staffSide: true)).liveLocationChannel, 'connect:staff');
      final partner = PartnerChatTransport(
        tenantCode: 'cty-b',
        call: (method, path, {data, query}) async => null,
        selfIdProvider: () => 'cu-1',
        signals: (_) => () {},
        emitter: (_, _) {},
      );
      expect(ApiConnectChatRepository(partner).liveLocationChannel, 'connect:p:cty-b');
    });

    test('403 / 404 khi cập nhật = LocationGone (dừng theo dõi); lỗi mạng = thử lại', () async {
      final api = ConnectLiveLocationApi(ApiConnectChatRepository(_ThrowingTransport(403)));
      await expectLater(api.update('c', 'm', const LiveFix(1, 2, null)), throwsA(isA<LocationGone>()));
      final net = ConnectLiveLocationApi(ApiConnectChatRepository(_ThrowingTransport(null)));
      expect(await net.update('c', 'm', const LiveFix(1, 2, null)), isNull);
    });
  });

  group('LiveLocationService theo kênh', () {
    test('mỗi lần chia sẻ gửi qua đúng kênh; bản lưu cũ không có kênh là chat nội bộ', () async {
      SharedPreferences.setMockInitialValues({});
      final chat = _Api();
      final connect = _Api();
      final source = _Source();
      final svc = LiveLocationService(api: chat, source: source, sendEvery: const Duration(hours: 1));
      svc.registerChannel('connect:staff', connect);
      final until = DateTime.now().add(const Duration(minutes: 15));
      expect(svc.start(LiveShare(conversationId: 'c', messageId: 'm-c', liveUntil: until, channel: 'connect:staff')), isTrue);
      expect(svc.start(LiveShare(conversationId: 'i', messageId: 'm-i', liveUntil: until)), isTrue);
      source.c.add(const LiveFix(1, 2, 3));
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(connect.updates, ['c/m-c']);
      expect(chat.updates, ['i/m-i']);
      await svc.stop('m-c');
      expect(connect.stops, ['c/m-c']);
      expect(LiveShare.tryParse({'conversationId': 'a', 'messageId': 'b', 'liveUntil': until.toIso8601String()})!.channel, kLiveChatChannel);
      svc.dispose();
    });

    test('mở lại app: lần chia sẻ của kênh chưa đăng ký chờ, đăng ký kênh thì chạy tiếp', () async {
      final until = DateTime.now().add(const Duration(minutes: 30));
      SharedPreferences.setMockInitialValues({
        LiveLocationService.storageKey: '[{"conversationId":"c","messageId":"m","liveUntil":"${until.toUtc().toIso8601String()}","channel":"connect:c:cty-b"}]',
      });
      final svc = LiveLocationService(api: _Api(), source: _Source(), sendEvery: const Duration(hours: 1));
      await svc.resume();
      expect(svc.isSharing('m'), isFalse);
      expect(svc.pending.single.channel, 'connect:c:cty-b');
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(LiveLocationService.storageKey), contains('connect:c:cty-b'), reason: 'vẫn lưu để lần sau nối lại');
      svc.registerChannel('connect:c:cty-b', _Api());
      expect(svc.isSharing('m'), isTrue);
      expect(svc.pending, isEmpty);
      svc.dispose();
    });
  });

  group('giao diện', () {
    late MockConnectBackend backend;
    HttpOverrides? previous;

    setUp(() async {
      backend = await setUpConnectEnv();
      previous = HttpOverrides.current;
      HttpOverrides.global = RecordingHttpOverrides();
      ChatDraftStore.instance.bind(userId: 'reset', tenantId: 'reset');
    });
    tearDown(() {
      HttpOverrides.global = previous;
      ShareLocationSheet.debugLocate = null;
      LiveLocationService.instance.dispose();
    });

    for (final width in [320.0, 480.0]) {
      testWidgets('nhân viên chia sẻ trực tiếp 15 phút trong chat với khách (rộng $width, chữ x1.5)', (tester) async {
        await setScreen(tester, width: width, height: 900);
        tester.platformDispatcher.textScaleFactorTestValue = 1.5;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        ShareLocationSheet.debugLocate = () async => const DeviceFixLike.ok(21.0285, 105.8542, 10);
        final item = await ConnectServices.instance.inbox.conversation('conv-direct');
        await tester.pumpWidget(wrapApp(
          auth: TestAuth(staff: true, grants: {'connect.inbox.view', 'connect.inbox.manage'}),
          home: Builder(builder: (ctx) => Scaffold(body: TextButton(key: const Key('go'), onPressed: () => openConnectStaffThread(ctx, item), child: const Text('go')))),
        ));
        await tester.tap(find.byKey(const Key('go')));
        await settle(tester, frames: 12);
        expect(find.byType(ChatThreadScreen), findsOneWidget);
        // Nút "⋯" của ô soạn tin (nút "⋯" của thanh đầu là PopupMenuButton).
        await tester.tap(find.byElementPredicate((e) => e.widget is IconButton && (e.widget as IconButton).tooltip == 'Thêm' && e.findAncestorWidgetOfExactType<AppBar>() == null));
        await settle(tester);
        await tester.tap(find.text('Vị trí'));
        await settle(tester, frames: 8);
        // Chia sẻ trực tiếp không còn bị khoá ở chat với khách.
        await tester.ensureVisible(find.byKey(const Key('locModeLive')));
        await tester.tap(find.byKey(const Key('locModeLive')));
        await settle(tester, frames: 2);
        await tester.ensureVisible(find.byKey(const Key('locMin-15')));
        await tester.tap(find.byKey(const Key('locMin-15')));
        await settle(tester, frames: 2);
        expect(find.byKey(const Key('googleMap')), findsNothing, reason: 'chat với khách chỉ dùng OpenStreetMap');
        await tester.ensureVisible(find.byKey(const Key('locSend')));
        await tester.tap(find.byKey(const Key('locSend')));
        await settle(tester, frames: 12);
        final sent = backend.tenant('demo').messages['conv-direct']!.last;
        expect(sent.location!.meta!.liveUntil!.difference(sent.createdAt).inMinutes, inInclusiveRange(14, 15));
        expect(LiveLocationService.instance.isSharing(sent.id), isTrue);
        expect(LiveLocationService.instance.shares.single.channel, 'mock:staff:demo');
        // Thẻ vị trí của mình: Hành trình + Dừng chia sẻ.
        await tester.ensureVisible(find.byKey(Key('locStop-${sent.id}')));
        expect(find.byKey(Key('locTrail-${sent.id}')), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.tap(find.byKey(Key('locStop-${sent.id}')));
        await settle(tester, frames: 8);
        expect(LiveLocationService.instance.isSharing(sent.id), isFalse);
      });
    }

    testWidgets('thẻ vị trí của người khác: xem hành trình qua nguồn Connect, không có nút dừng', (tester) async {
      await setScreen(tester, width: 360, height: 800);
      final repo = ConnectServices.instance.staffChat;
      final now = DateTime.now();
      final meta = ChatLocation(lat: 21, lng: 105, startedAt: now, updatedAt: now, liveUntil: now.add(const Duration(hours: 1)), live: true);
      final msg = ChatMessage(id: 'mx', conversationId: 'conv-direct', senderId: 'cust-1', kind: 'text', body: 'Vị trí trực tiếp', createdAt: now.toIso8601String(), updatedAt: now.toIso8601String(), location: meta);
      var loaded = 0;
      final source = ChatLocationSource(
        api: ConnectLiveLocationApi(repo),
        trail: (c, m) async {
          loaded++;
          return ChatLocationTrail(points: [ChatLocationPoint(lat: 21, lng: 105, at: now)], location: meta);
        },
      );
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: Center(child: ChatLocationCard(message: msg, isMe: false, source: source)))));
      await tester.pump();
      expect(find.byKey(const Key('locStop-mx')), findsNothing);
      await tester.tap(find.byKey(const Key('locTrail-mx')));
      await settle(tester, frames: 6);
      expect(find.byType(LocationTrailScreen), findsOneWidget);
      expect(loaded, 1);
      expect(find.byKey(const Key('googleMap')), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });
}

class _ThrowingTransport extends RecordingTransport {
  _ThrowingTransport(this.status);
  final int? status;
  @override
  Future<dynamic> call(String method, String path, {Object? data, Map<String, dynamic>? query}) async =>
      throw status == null ? const ConnectApiException(network: true) : ConnectApiException(status: status);
}
