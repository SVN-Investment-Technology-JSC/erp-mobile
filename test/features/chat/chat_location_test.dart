import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/chat/data/models/chat_location.dart';
import 'package:power_quality_analysis/features/chat/data/models/chat_models.dart';
import 'package:power_quality_analysis/features/chat/data/services/chat_service.dart';
import 'package:power_quality_analysis/features/chat/data/services/live_location_service.dart';
import 'package:power_quality_analysis/features/chat/domain/chat_location_logic.dart';
import 'package:power_quality_analysis/features/chat/presentation/thread/chat_composer_menu_logic.dart';
import 'package:power_quality_analysis/features/chat/presentation/widgets/components/chat_location_widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeSource implements LivePositionSource {
  final controller = StreamController<LiveFix>.broadcast();

  @override
  Stream<LiveFix> watch() => controller.stream;
}

class _FakeApi implements LiveLocationApi {
  final updates = <String>[];
  final stops = <String>[];
  bool? result = true;
  Object? error;

  @override
  Future<bool?> update(String conversationId, String messageId, LiveFix fix) async {
    if (error != null) throw error!;
    updates.add('$messageId:${fix.lat.toStringAsFixed(4)},${fix.lng.toStringAsFixed(4)}');
    return result;
  }

  @override
  Future<void> stop(String conversationId, String messageId) async => stops.add(messageId);
}

ChatMessage _message({ChatLocation? location, String body = 'Vị trí: Kho A\nhttps://www.google.com/maps?q=10.000000,20.000000'}) => ChatMessage(
  id: 'm1',
  conversationId: 'c1',
  senderId: 'u1',
  body: body,
  location: location,
  createdAt: '2026-12-10T08:00:00.000Z',
  updatedAt: '2026-12-10T08:00:00.000Z',
);

ChatLocation _loc({DateTime? until, DateTime? ended, bool live = false, String? label = 'Kho A'}) => ChatLocation(
  lat: 10,
  lng: 20,
  accuracy: 12,
  label: label,
  startedAt: DateTime(2026, 12, 10, 8),
  updatedAt: DateTime(2026, 12, 10, 8, 5),
  liveUntil: until,
  endedAt: ended,
  live: live,
);

void main() {
  group('hình học và chữ hiển thị', () {
    test('projectLatLng: (0,0) ở giữa; kinh -180 là x=0; vĩ bắc nằm trên', () {
      final mid = projectLatLng(const LatLng(0, 0), 1);
      expect(mid.x, closeTo(kTileSize, 1e-6));
      expect(mid.y, closeTo(kTileSize, 1e-6));
      expect(projectLatLng(const LatLng(0, -180), 3).x, 0);
      expect(projectLatLng(const LatLng(60, 0), 2).y, lessThan(projectLatLng(const LatLng(0, 0), 2).y));
    });

    test('tilesForView phủ kín khung và có đúng địa chỉ ô trung tâm; pixelFor đặt tâm giữa khung', () {
      const view = MapView(center: LatLng(21.0285, 105.8542), zoom: 16, width: 300, height: 200);
      final tiles = tilesForView(view);
      final origin = projectLatLng(view.center, 16);
      final x = (origin.x / kTileSize).floor();
      final y = (origin.y / kTileSize).floor();
      expect(tiles.map((t) => t.url), contains('https://basemaps.cartocdn.com/rastertiles/voyager/16/$x/$y.png'));
      expect(tiles.map((t) => t.left).reduce((a, b) => a < b ? a : b), lessThanOrEqualTo(0));
      expect(tiles.map((t) => t.left + kTileSize).reduce((a, b) => a > b ? a : b), greaterThanOrEqualTo(300));
      final centre = pixelFor(view.center, view);
      expect(centre.x, 150);
      expect(centre.y, 100);
    });

    test('fitMapView: một điểm dùng mức phóng đơn; hai điểm xa nhau thu nhỏ vừa khung', () {
      expect(fitMapView(const [LatLng(10, 106)], 300, 200).zoom, 16);
      final near = fitMapView(const [LatLng(21.0285, 105.8542), LatLng(21.0295, 105.8552)], 300, 200);
      final far = fitMapView(const [LatLng(21.0285, 105.8542), LatLng(10.8231, 106.6297)], 300, 200);
      expect(far.zoom, lessThan(near.zoom));
      for (final p in const [LatLng(21.0285, 105.8542), LatLng(10.8231, 106.6297)]) {
        final px = pixelFor(p, far);
        expect(px.x, inInclusiveRange(0, 300));
        expect(px.y, inInclusiveRange(0, 200));
      }
    });

    test('simplifyPoints giữ đầu/cuối; formatDistance / formatDuration', () {
      final pts = List.generate(1000, (i) => i);
      final out = simplifyPoints(pts, max: 100);
      expect(out.length, 100);
      expect(out.first, 0);
      expect(out.last, 999);
      expect(formatDistance(850.4), '850 m');
      expect(formatDistance(2400), '2,4 km');
      expect(formatDistance(12340), '12 km');
      expect(formatDuration(20), 'dưới 1 phút');
      expect(formatDuration(80 * 60), '1 giờ 20 phút');
      expect(typedTextOfLocationMessage('Vị trí: Kho A\nhttps://x'), '');
      expect(typedTextOfLocationMessage('Tôi đang đến\nVị trí trực tiếp\nhttps://x'), 'Tôi đang đến');
      expect(googleMapsLink(const LatLng(21.0285, 105.8542)), 'https://www.google.com/maps?q=21.028500,105.854200');
    });
  });

  group('ChatLocation', () {
    test('đọc từ JSON máy chủ; thiếu toạ độ thì null', () {
      final loc = ChatLocation.tryParse({
        'lat': 21.0285,
        'lng': 105.8542,
        'accuracy': 12,
        'label': '  Kho A  ',
        'startedAt': '2026-12-10T08:00:00.000Z',
        'updatedAt': '2026-12-10T08:05:00.000Z',
        'liveUntil': '2026-12-10T09:00:00.000Z',
        'endedAt': null,
        'live': true,
        'distanceMeters': 1500,
      })!;
      expect(loc.label, 'Kho A');
      expect(loc.isLiveShare, isTrue);
      expect(loc.distanceMeters, 1500);
      expect(ChatLocation.tryParse({'lat': 1}), isNull);
      expect(ChatLocation.tryParse('x'), isNull);
    });

    test('trạng thái theo giờ: tĩnh / còn bao lâu / đã dừng / hết hạn', () {
      final now = DateTime(2026, 12, 10, 8, 10);
      expect(_loc().statusAt(now), 'Vị trí đã gửi');
      expect(_loc(until: DateTime(2026, 12, 10, 9), live: true).statusAt(now), 'Đang chia sẻ trực tiếp, còn 50 phút');
      expect(_loc(until: DateTime(2026, 12, 10, 9), ended: DateTime(2026, 12, 10, 8, 8)).statusAt(now), 'Đã dừng chia sẻ trực tiếp');
      expect(_loc(until: DateTime(2026, 12, 10, 8, 9)).statusAt(now), 'Đã hết thời gian chia sẻ trực tiếp');
      expect(_loc(until: DateTime(2026, 12, 10, 9)).isLiveAt(now), isTrue);
      expect(_loc(until: DateTime(2026, 12, 10, 8, 9)).isLiveAt(now), isFalse);
    });

    test('ChatMessage.fromJson đọc khối location; tin thường không có', () {
      final withLoc = ChatMessage.fromJson({'id': 'm', 'conversationId': 'c', 'senderId': 'u', 'body': 'x', 'createdAt': '', 'updatedAt': '', 'location': {'lat': 1, 'lng': 2}});
      expect(withLoc.location?.lat, 1);
      expect(ChatMessage.fromJson({'id': 'm', 'body': 'x'}).location, isNull);
    });

    test('menu ba chấm có mục Vị trí khi kênh hỗ trợ; không khi đang sửa tin', () {
      expect(composerMenuActions(hasImageButton: true, editing: false, hasLocation: true), [ChatComposerAction.camera, ChatComposerAction.image, ChatComposerAction.file, ChatComposerAction.contact, ChatComposerAction.location]);
      expect(composerMenuActions(hasImageButton: true, editing: false), isNot(contains(ChatComposerAction.location)));
      expect(composerMenuActions(hasImageButton: true, editing: true, hasLocation: true), isEmpty);
    });
  });

  group('LiveLocationService', () {
    late _FakeSource source;
    late _FakeApi api;
    late DateTime clock;
    late LiveLocationService service;
    final events = <LiveShareEvent>[];

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      source = _FakeSource();
      api = _FakeApi();
      clock = DateTime(2026, 12, 10, 8);
      events.clear();
      service = LiveLocationService(api: api, source: source, now: () => clock, sendEvery: const Duration(seconds: 15));
      service.events.listen(events.add);
    });

    LiveShare share({DateTime? until}) => LiveShare(conversationId: 'c1', messageId: 'm1', liveUntil: until ?? clock.add(const Duration(hours: 1)));

    test('vị trí đầu tiên gửi ngay; các điểm sau gửi theo nhịp 15 giây (điểm mới nhất)', () async {
      await Future(() {});
      expect(service.start(share()), isTrue);
      source.controller.add(const LiveFix(10, 20, 9));
      await Future<void>.delayed(Duration.zero);
      expect(api.updates, ['m1:10.0000,20.0000']);
      source.controller.add(const LiveFix(10.001, 20, 9));
      source.controller.add(const LiveFix(10.002, 20, 9));
      await Future<void>.delayed(Duration.zero);
      expect(api.updates, hasLength(1));
      await Future<void>.delayed(const Duration(seconds: 16));
      expect(api.updates.last, 'm1:10.0020,20.0000');
      await service.stop('m1');
    }, timeout: const Timeout(Duration(seconds: 30)));

    test('đã hết hạn thì không bắt đầu; bắt đầu lại cùng tin không nhân đôi', () {
      expect(service.start(share(until: clock.subtract(const Duration(minutes: 1)))), isFalse);
      expect(service.start(share()), isTrue);
      expect(service.start(share()), isTrue);
      expect(service.shares, hasLength(1));
      service.dispose();
    });

    test('dừng: báo máy chủ, ngừng theo dõi, không gửi thêm', () async {
      service.start(share());
      await service.stop('m1');
      await Future<void>.delayed(Duration.zero);
      expect(api.stops, ['m1']);
      expect(service.isSharing('m1'), isFalse);
      expect(events.last.stopReason, LiveStopReason.user);
      source.controller.add(const LiveFix(1, 2, null));
      await Future<void>.delayed(Duration.zero);
      expect(api.updates, isEmpty);
    });

    test('máy chủ báo hết hạn (false) thì dừng; tin không còn (LocationGone) thì dừng; lỗi mạng thì giữ', () async {
      service.start(share());
      api.result = false;
      source.controller.add(const LiveFix(1, 2, null));
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(events.last.stopReason, LiveStopReason.endedByServer);

      final gone = LiveLocationService(api: api..error = const LocationGone(), source: source, now: () => clock);
      gone.events.listen(events.add);
      gone.start(share());
      source.controller.add(const LiveFix(1, 2, null));
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(events.last.stopReason, LiveStopReason.gone);

      final flaky = LiveLocationService(api: api..error = StateError('mạng'), source: source, now: () => clock);
      flaky.start(share());
      source.controller.add(const LiveFix(1, 2, null));
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(flaky.isSharing('m1'), isTrue);
      flaky.dispose();
    });

    test('thiếu quyền vị trí: dừng và báo permissionDenied', () async {
      service.start(share());
      source.controller.addError(const LocationPermissionError());
      await Future<void>.delayed(Duration.zero);
      expect(events.last.stopReason, LiveStopReason.permissionDenied);
    });

    test('resume nối lại lần còn hạn đã lưu, bỏ lần hết hạn', () async {
      final live = share().toJson();
      final dead = LiveShare(conversationId: 'c2', messageId: 'm2', liveUntil: clock.subtract(const Duration(hours: 1))).toJson();
      SharedPreferences.setMockInitialValues({LiveLocationService.storageKey: '[${_json(live)},${_json(dead)}]'});
      await service.resume();
      expect(service.shares.map((s) => s.messageId), ['m1']);
      service.dispose();
    });
  });

  group('giao diện', () {
    setUp(() {
      LocationMapView.providerLoader = () async => 'osm';
      LocationMapView.headersLoader = () async => const {};
    });

    Widget host(Widget child) => MaterialApp(home: Scaffold(body: SingleChildScrollView(child: child)));
    Widget blank(PlacedTile tile) => const SizedBox.shrink();

    testWidgets('thẻ vị trí tĩnh của người khác: mô tả, trạng thái, Mở bản đồ + Chỉ đường, không có Hành trình/Dừng', (tester) async {
      await tester.pumpWidget(host(ChatLocationCard(message: _message(location: _loc()), isMe: false, now: () => DateTime(2026, 12, 10, 8, 10))));
      expect(find.text('Kho A'), findsOneWidget);
      expect(find.text('Vị trí đã gửi'), findsOneWidget);
      expect(find.byKey(const Key('locOpen-m1')), findsOneWidget);
      expect(find.byKey(const Key('locDirections-m1')), findsOneWidget);
      expect(find.byKey(const Key('locTrail-m1')), findsNothing);
      expect(find.byKey(const Key('locStop-m1')), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('chia sẻ trực tiếp của mình: có Hành trình và Dừng chia sẻ, không có Chỉ đường', (tester) async {
      final loc = _loc(until: DateTime(2026, 12, 10, 9), live: true, label: null);
      await tester.pumpWidget(host(ChatLocationCard(message: _message(location: loc), isMe: true, now: () => DateTime(2026, 12, 10, 8, 10))));
      expect(find.text('Vị trí trực tiếp'), findsOneWidget);
      expect(find.text('Đang chia sẻ trực tiếp, còn 50 phút'), findsOneWidget);
      expect(find.byKey(const Key('locTrail-m1')), findsOneWidget);
      expect(find.byKey(const Key('locStop-m1')), findsOneWidget);
      expect(find.byKey(const Key('locDirections-m1')), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('màn hành trình hiện quãng đường, thời gian, số điểm theo dữ liệu tải về', (tester) async {
      tester.view.physicalSize = const Size(800, 1800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final loc = ChatLocation(
        lat: 10,
        lng: 20,
        startedAt: DateTime.now().subtract(const Duration(minutes: 30)),
        updatedAt: DateTime.now(),
        liveUntil: DateTime.now().add(const Duration(hours: 1)),
        live: true,
        distanceMeters: 1500,
      );
      await tester.pumpWidget(MaterialApp(
        home: LocationTrailScreen(
          conversationId: 'c1',
          messageId: 'm1',
          initial: loc,
          realtime: false,
          loader: (c, m) async => ChatLocationTrail(
            points: [ChatLocationPoint(lat: 10, lng: 20, at: loc.startedAt), ChatLocationPoint(lat: 10.001, lng: 20.001, at: DateTime.now())],
            location: loc,
          ),
        ),
      ));
      await tester.pump(const Duration(milliseconds: 10));
      await tester.pump(const Duration(milliseconds: 10));
      expect(find.text('1,5 km'), findsOneWidget);
      expect(find.text('2'), findsOneWidget);
      expect(find.text('Quãng đường'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('hộp chia sẻ vị trí: gửi tĩnh kèm mô tả; chọn trực tiếp + 8 giờ', (tester) async {
      LocationShareChoice? picked;
      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async => picked = await showShareLocationSheet(context, allowLive: true, locate: () async => const DeviceFixLike.ok(21.0285, 105.8542, 18), tileBuilder: blank),
              child: const Text('mở'),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('mở'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('locLabel')), 'Cổng chính');
      await tester.tap(find.byKey(const Key('locSend')));
      await tester.pumpAndSettle();
      expect(picked?.label, 'Cổng chính');
      expect(picked?.liveMinutes, isNull);
      expect(picked?.lat, 21.0285);

      await tester.tap(find.text('mở'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('locModeLive')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('locMin-480')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('locSend')));
      await tester.pumpAndSettle();
      expect(picked?.liveMinutes, 480);
    });

    testWidgets('hộp chia sẻ vị trí: không lấy được vị trí thì báo lý do và khoá nút Gửi; cuộc chung không cho trực tiếp', (tester) async {
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: ShareLocationSheet(allowLive: false, locate: () async => const DeviceFixLike.failed('permissionDeniedForever'), tileBuilder: blank))));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('locError')), findsOneWidget);
      expect(find.textContaining('Cài đặt của điện thoại'), findsOneWidget);
      expect(tester.widget<FilledButton>(find.byKey(const Key('locSend'))).onPressed, isNull);

      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: ShareLocationSheet(key: UniqueKey(), allowLive: false, locate: () async => const DeviceFixLike.ok(1, 2, null), tileBuilder: blank))));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('locModeLive')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('locMin-60')), findsNothing);
    });
  });

  group('bản đồ kiểu Google qua máy chủ', () {
    tearDown(() {
      LocationMapView.providerLoader = () async => 'osm';
      LocationMapView.headersLoader = () async => const {};
    });

    test('đường ảnh: của tin (kích thước làm tròn, version) và quanh toạ độ; đổi scale giữ nguyên tham số khác', () {
      final path = Uri.parse(messageMapPath('c 1', 'm/1', 240.4, 140.6, '2026-12-10T08:00:00.000Z'));
      expect(path.path, '/api/platform/v1/chat/conversations/c%201/messages/m%2F1/map');
      expect(path.queryParameters, {'w': '240', 'h': '141', 'scale': '1', 'v': '2026-12-10T08:00:00.000Z'});
      final point = Uri.parse(pointMapPath(const LatLng(21.0285, 105.8542), 17, 300, 200));
      expect(point.path, '/api/platform/v1/chat/static-map');
      expect(point.queryParameters, containsPair('zoom', '17'));
      expect(Uri.parse(withMapScale(path.toString(), 2)).queryParameters, {'w': '240', 'h': '141', 'scale': '2', 'v': '2026-12-10T08:00:00.000Z'});
    });

    testWidgets('máy chủ báo google: dùng ảnh Google qua máy chủ kèm cookie phiên, không vẽ ô OpenStreetMap', (tester) async {
      LocationMapView.providerLoader = () async => 'google';
      LocationMapView.headersLoader = () async => const {'Cookie': 'ep_access=abc'};
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: LocationMapView(marker: const LatLng(10, 20), width: 240, height: 140, googlePath: messageMapPath('c1', 'm1', 240, 140, 'v1'), tileBuilder: (_) => const Text('OSM')),
        ),
      ));
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const Key('googleMap')), findsOneWidget);
      expect(find.text('OSM'), findsNothing);
      final image = tester.widget<Image>(find.byKey(const Key('googleMap')));
      final provider = image.image as NetworkImage;
      expect(provider.url, contains('/api/platform/v1/chat/conversations/c1/messages/m1/map'));
      expect(provider.headers, {'Cookie': 'ep_access=abc'});
    });

    testWidgets('ảnh Google lỗi tải (hết hạn mức, khoá sai, mất mạng): chuyển sang OpenStreetMap', (tester) async {
      LocationMapView.providerLoader = () async => 'google';
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: LocationMapView(marker: const LatLng(10, 20), width: 240, height: 140, googlePath: messageMapPath('c1', 'm1', 240, 140, 'v1'), tileBuilder: (_) => const Text('OSM')),
        ),
      ));
      // Trong môi trường thử nghiệm Image.network luôn lỗi: kiểm đường rơi về.
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }
      expect(find.byKey(const Key('googleMap')), findsNothing);
      expect(find.text('OSM'), findsWidgets);
    });

    testWidgets('máy chủ báo osm hoặc không có googlePath: vẽ ô OpenStreetMap', (tester) async {
      LocationMapView.providerLoader = () async => 'osm';
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Column(children: [
            LocationMapView(marker: const LatLng(10, 20), width: 240, height: 140, googlePath: messageMapPath('c1', 'm1', 240, 140, 'v1'), tileBuilder: (_) => const Text('OSM')),
            LocationMapView(marker: const LatLng(10, 20), width: 240, height: 140, tileBuilder: (_) => const Text('OSM2')),
          ]),
        ),
      ));
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const Key('googleMap')), findsNothing);
      expect(find.text('OSM'), findsWidgets);
      expect(find.text('OSM2'), findsWidgets);
    });
  });
}

String _json(Map<String, Object> value) => '{${value.entries.map((e) => '"${e.key}":"${e.value}"').join(',')}}';
