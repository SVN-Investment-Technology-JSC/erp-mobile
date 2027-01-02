import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/core/i18n/app_i18n.dart';
import 'package:power_quality_analysis/core/network/api_client_helper.dart';
import 'package:power_quality_analysis/core/storage/secure_key_value_store.dart';
import 'package:power_quality_analysis/core/storage/session_vault.dart';
import 'package:power_quality_analysis/features/auth/presentation/providers/auth_provider.dart';
import 'package:power_quality_analysis/features/chat/data/services/chat_list_tab_memory.dart';
import 'package:power_quality_analysis/features/chat/presentation/providers/chat_provider.dart';
import 'package:power_quality_analysis/features/connect/data/api/connect_http.dart';
import 'package:power_quality_analysis/features/connect/data/api/connect_partner_api.dart';
import 'package:power_quality_analysis/features/connect/data/api/connect_realtime.dart';
import 'package:power_quality_analysis/features/connect/data/api/staff_connect_api.dart';
import 'package:power_quality_analysis/features/connect/data/connect_link_router.dart';
import 'package:power_quality_analysis/features/connect/data/connect_partner_push.dart';
import 'package:power_quality_analysis/features/connect/data/connect_services.dart';
import 'package:power_quality_analysis/features/connect/data/mock/mock_connect_partner.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_links.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_models.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_partner.dart';
import 'package:power_quality_analysis/features/connect/presentation/auth/connect_qr_scanner.dart';
import 'package:power_quality_analysis/features/connect/presentation/chat_list/connect_chat_list.dart';
import 'package:power_quality_analysis/features/connect/presentation/partner/connect_partner_join.dart';

import 'package:provider/provider.dart';

import 'connect_test_support.dart';
import 'fake_connect_server.dart';

const _root = '/api/platform/v1/connect/partner';

Map<String, dynamic> _conv(String id, {String? title, String kind = 'direct', bool main = false, int unread = 0, String? lastAt, String? sender, String tenant = 'cty-b', String customerId = 'cu-b1'}) => {
  'id': id,
  'kind': kind,
  'title': title,
  'people': [
    {'id': customerId, 'type': 'customer', 'displayName': 'Tôi ERP'},
    {'id': 'st-b1', 'type': 'staff', 'displayName': 'Chị Hoa – B'},
  ],
  'unreadCount': unread,
  'lastMessageAt': lastAt,
  'lastMessage': lastAt == null ? null : {'id': 'm-$id', 'senderId': sender ?? 'st-b1', 'excerpt': 'Xin chào', 'kind': 'text', 'createdAt': lastAt},
  'isMainChannel': main,
  'tenantCode': tenant,
  'tenantName': 'Công ty B',
  'customerId': customerId,
};

Map<String, dynamic> _message(String id, String sender) => {
  'id': id, 'conversationId': 'c1', 'senderId': sender, 'kind': 'text', 'body': 'hi', 'mentions': [], 'replyTo': null, 'attachments': [], 'reactions': [],
  'systemEvent': null, 'clientId': 'cl-1', 'isEdited': false, 'isDeleted': false, 'createdAt': '2026-12-29T09:00:00Z', 'updatedAt': '2026-12-29T09:00:00Z', 'senderType': 'customer', 'seq': 1,
};

/// Nguồn tín hiệu giả của socket nhân viên.
class _Signals {
  final List<void Function(Map<String, dynamic>)> handlers = [];
  VoidCallback source(void Function(Map<String, dynamic> data) onData) {
    handlers.add(onData);
    return () => handlers.remove(onData);
  }

  void fire(Map<String, dynamic> data) {
    for (final h in List.of(handlers)) {
      h(data);
    }
  }
}

void main() {
  connectTestSetUpAll();

  group('đọc link / mã mời', () {
    test('link cổng khách, ?v=qr, đường tương đối, savinaerp, trang ERP nhận lời mời, mã gõ tay', () {
      final a = parseConnectInviteInput('https://connect.svndts.com/cty-b/moi/AbCd1234')!;
      expect((a.tenantCode, a.kind, a.invitationCode, a.via), ('cty-b', 'moi', 'AbCd1234', 'link'));
      final qr = parseConnectInviteInput(' https://connect.svndts.com/Cty-B/chung/QR123456?v=qr ')!;
      expect((qr.tenantCode, qr.kind, qr.via), ('cty-b', 'chung', 'qr'));
      expect(parseConnectInviteInput('cty-b/nhom/GRP12345')!.kind, 'nhom');
      expect(parseConnectInviteInput('savinaerp://connect/cty-b/moi/AbCd1234')!.tenantCode, 'cty-b');
      final erp = parseConnectInviteInput('https://erp.svndts.com/connect/nhan-loi-moi#cty-b/nhom/GRP12345/qr')!;
      expect((erp.tenantCode, erp.kind, erp.via), ('cty-b', 'nhom', 'qr'));
      final short = parseConnectInviteInput('abc 7k2q')!;
      expect((short.tenantCode, short.invitationCode, short.via, short.isShortCode), (null, 'ABC-7K2Q', 'code', true));
      expect(short.toJoinBody(), {'invitationCode': 'ABC-7K2Q', 'via': 'code'}, reason: 'mã gõ tay: bỏ tenantCode, máy chủ tự tra');
      for (final bad in ['', 'https://connect.svndts.com/cty-b/abc/X1234567', 'cty-b/moi', 'xin chào', 'https://connect.svndts.com/cty-b/moi/a', 'ABC-1O2I']) {
        expect(parseConnectInviteInput(bad), isNull, reason: bad);
      }
    });

    test('đường cầu nối: chỉ route khách trong danh sách (không đơn hàng, đăng nhập, Cá nhân, gọi; không "..")', () {
      for (final ok in ['chat/conversations', 'chat/conversations/c1/messages', 'me', 'devices/remove', 'groups', 'groups/new-options', 'colleague-invites/options', 'colleagues']) {
        expect(connectPartnerRouteAllowed(ok), isTrue, reason: ok);
      }
      for (final no in ['orders', 'auth/login', 'account/me', 'personal/friends', 'calls/start', 'chat/../orders', 'chat//x', '']) {
        expect(connectPartnerRouteAllowed(no), isFalse, reason: no);
      }
    });

    test('mã dòng p~<mã-dn>~<id>', () {
      expect(connectPartnerItemId('cty-b', 'c1'), 'p~cty-b~c1');
      expect(parseConnectPartnerItemId('p~cty-b~c1'), (tenantCode: 'cty-b', conversationId: 'c1'));
      expect(parseConnectPartnerItemId('c1'), isNull);
    });
  });

  group('cầu nối API (phiên nhân viên)', () {
    late FakeConnectServer erp;
    late _Signals signals;
    late List<(String, Object)> emitted;
    late ApiConnectPartnerRepository repo;
    var now = DateTime(2026, 12, 29, 9);

    setUp(() {
      erp = FakeConnectServer();
      signals = _Signals();
      emitted = [];
      now = DateTime(2026, 12, 29, 9);
      repo = ApiConnectPartnerRepository(StaffConnectApi(dio: erp.dio('https://erp.test')), signals: signals.source, typing: signals.source, emitter: (e, d) => emitted.add((e, d)), now: () => now);
    });

    test('preview / join: đúng đường dẫn + thân; vào xong gửi connect.partner.refresh (tối đa 1 lần / 5 giây)', () async {
      erp.reply('GET $_root/preview', {
        'tenantCode': 'cty-b', 'tenantName': 'Công ty B', 'member': false, 'displayName': 'Nguyễn An',
        'invitation': {'kind': 'tenant', 'label': 'Link chung', 'inviterName': 'Chị Hoa', 'requireApproval': false},
      });
      final p = await repo.preview('cty-b', 'AbCd1234');
      expect(erp.requests.last.uri.queryParameters, {'tenantCode': 'cty-b', 'invitationCode': 'AbCd1234'});
      expect((p.tenantName, p.displayName, p.canJoin, p.member), ('Công ty B', 'Nguyễn An', true, false));

      erp.reply('POST $_root/join', {'tenantCode': 'cty-b', 'tenantName': 'Công ty B', 'conversationId': 'c1', 'directConversationId': 'c1', 'pending': false, 'pendingKind': null, 'customerId': 'cu-b1', 'created': true});
      final r = await repo.join(const ConnectPartnerInvite(tenantCode: 'cty-b', kind: 'chung', invitationCode: 'QR123456', via: 'qr'));
      expect(erp.requests.last.body, {'tenantCode': 'cty-b', 'invitationCode': 'QR123456', 'via': 'qr'});
      expect((r.openConversationId, r.customerId, r.created), ('c1', 'cu-b1', true));
      expect(repo.knownTenant('cty-b')?.customerId, 'cu-b1');
      await repo.join(const ConnectPartnerInvite(invitationCode: 'ABC-7K2Q', via: 'code'));
      expect(erp.requests.last.body, {'invitationCode': 'ABC-7K2Q', 'via': 'code'});
      expect(emitted.where((e) => e.$1 == connectPartnerRefreshEvent).length, 1, reason: 'hai lần vào trong 5 giây: một tín hiệu');
      now = now.add(const Duration(seconds: 6));
      await repo.join(const ConnectPartnerInvite(invitationCode: 'ABC-7K2Q', via: 'code'));
      expect(emitted.where((e) => e.$1 == connectPartnerRefreshEvent).length, 2);
    });

    test('join chờ duyệt (đồng nghiệp) và lỗi 409 own_company giữ câu máy chủ', () async {
      erp.reply('POST $_root/join', {'tenantCode': 'cty-b', 'tenantName': 'Công ty B', 'conversationId': null, 'directConversationId': null, 'pending': true, 'pendingKind': 'colleague', 'customerId': 'cu-b1', 'created': true});
      final r = await repo.join(const ConnectPartnerInvite(tenantCode: 'cty-b', kind: 'moi', invitationCode: 'COL12345'));
      expect((r.openConversationId, r.pendingText), (null, 'Đang chờ Công ty B duyệt.'));
      erp.reply('POST $_root/join', {'statusCode': 409, 'code': 'own_company', 'message': 'Đây là công ty của bạn.'}, status: 409);
      await expectLater(
        repo.join(const ConnectPartnerInvite(tenantCode: 'cty-a', kind: 'moi', invitationCode: 'OWN12345')),
        throwsA(isA<ConnectApiException>().having((e) => e.code, 'code', ConnectPartnerErrors.ownCompany).having((e) => connectPartnerErrorText(e, 'x'), 'text', 'Đây là công ty của bạn.')),
      );
    });

    test('tenants nhớ 30 giây; conversations gộp DTO khách + doanh nghiệp, selfId = mã khách ở doanh nghiệp đó', () async {
      erp.reply('GET $_root/tenants', {'tenants': [{'tenantCode': 'cty-b', 'tenantName': 'Công ty B', 'logoUrl': null, 'unread': 2, 'customerId': 'cu-b1'}]});
      expect((await repo.tenants()).single.customerId, 'cu-b1');
      await repo.tenants();
      expect(erp.requests.where((r) => r.path == '$_root/tenants').length, 1);
      now = now.add(const Duration(seconds: 31));
      await repo.tenants();
      expect(erp.requests.where((r) => r.path == '$_root/tenants').length, 2);

      erp.reply('GET $_root/conversations', {
        'items': [
          _conv('c1', main: true, unread: 2, lastAt: '2026-12-29T08:00:00Z', sender: 'cu-b1'),
          _conv('g1', kind: 'group', title: 'Dự án kho', lastAt: '2026-12-28T08:00:00Z'),
        ],
        'unreadTotal': 2,
        'tenants': [{'tenantCode': 'cty-b', 'tenantName': 'Công ty B', 'logoUrl': null, 'unread': 2, 'customerId': 'cu-b1'}],
      });
      final list = await repo.conversations();
      expect(list.items.map((i) => (i.itemId, i.title)), [('p~cty-b~c1', 'Chị Hoa – B'), ('p~cty-b~g1', 'Dự án kho')], reason: 'tên NGƯỜI máy chủ đặt sẵn, không còn kênh chính mang tên doanh nghiệp');
      expect(list.items.first.customerId, 'cu-b1');
      expect(list.items.first.conversation.lastMessage?.senderId, 'cu-b1');
      expect(list.unreadTotal, 2);
    });

    test('khung chat phía khách: đi partner/<mã-dn>/<đường khách>, không header/thẻ khách; route ngoài danh sách không ra mạng', () async {
      erp.reply('GET $_root/tenants', {'tenants': [{'tenantCode': 'cty-b', 'tenantName': 'Công ty B', 'unread': 0, 'customerId': 'cu-b1'}]});
      await repo.tenants();
      final chat = repo.chatFor('cty-b');
      expect(chat.capabilities.calls, isFalse, reason: 'gọi / họp chưa có qua cầu nối');
      erp.reply('GET $_root/cty-b/chat/conversations', {'items': [_conv('c1', main: true)]});
      final convs = await chat.listConversations();
      expect(convs.single.id, 'c1');
      erp.reply('POST $_root/cty-b/chat/conversations/c1/messages', _message('m1', 'cu-b1'));
      await chat.sendMessage(conversationId: 'c1', body: 'hi', clientId: 'cl-1');
      erp.reply('POST $_root/cty-b/chat/conversations/c1/read', {});
      await chat.markRead('c1', 'm1');
      expect(erp.requests.map((r) => r.path), containsAllInOrder(['$_root/cty-b/chat/conversations', '$_root/cty-b/chat/conversations/c1/messages', '$_root/cty-b/chat/conversations/c1/read']));
      for (final r in erp.requests) {
        expect(r.uri.host, 'erp.test', reason: 'không gọi cổng khách');
        expect(r.header('x-connect-client'), isNull, reason: 'không phải máy khách của khách');
        expect(r.header('authorization'), isNull, reason: 'Dio test không qua ApiClientHelper: không có thẻ nào do cầu nối tự thêm');
      }
      final before = erp.requests.length;
      await expectLater(repo.call('cty-b', 'GET', 'orders'), throwsA(isA<ConnectApiException>().having((e) => e.status, 'status', 404)));
      expect(erp.requests.length, before);
    });

    test('realtime: connect.customer.changed / connect.typing của socket nhân viên → sự kiện của khung; gõ gửi kèm tenantCode', () async {
      final chat = repo.chatFor('cty-b');
      final events = <ConnectEvent>[];
      final sub = chat.events().listen(events.add);
      signals.fire({'conversationId': 'c1', 'messageId': 'm9', 'change': 'message', 'actorType': 'staff', 'actorId': null});
      await Future<void>.delayed(Duration.zero);
      expect(events.where((e) => e.kind == ConnectEventKind.message && e.conversationId == 'c1' && e.tenantCode == 'cty-b'), isNotEmpty);
      await chat.sendTyping('c1', true);
      expect(emitted.last.$1, connectTypingEvent);
      expect(emitted.last.$2, {'conversationId': 'c1', 'tenantCode': 'cty-b'});
      final changes = <void>[];
      final s2 = repo.changes().listen(changes.add);
      signals.fire({'conversationId': 'c2', 'change': 'message'});
      await Future<void>.delayed(Duration.zero);
      expect(changes, isNotEmpty);
      await sub.cancel();
      await s2.cancel();
      expect(signals.handlers, isEmpty, reason: 'huỷ nghe khi hết người nghe');
    });

    test('push: đăng ký / gỡ FCM theo từng doanh nghiệp, không gửi token VoIP', () async {
      erp.reply('POST $_root/cty-b/devices', {});
      erp.reply('POST $_root/cty-b/devices/remove', {});
      await repo.registerDevice('cty-b', token: 'fcm-1', platform: 'android');
      expect(erp.requests.last.body, {'kind': 'fcm', 'token': 'fcm-1', 'platform': 'android'});
      await repo.unregisterDevice('cty-b', token: 'fcm-1');
      expect(erp.requests.last.path, '$_root/cty-b/devices/remove');
      expect(erp.requests.last.body, {'kind': 'fcm', 'token': 'fcm-1'});
    });

    test('ConnectPartnerPush: đăng ký mọi doanh nghiệp, vào doanh nghiệp mới thì đăng ký ngay, đăng xuất gỡ đúng các nơi đã đăng ký', () async {
      final mock = MockConnectPartnerRepository()..tenantList = [const ConnectPartnerTenant(tenantCode: 'cty-b', tenantName: 'B', customerId: 'cu-b1'), const ConnectPartnerTenant(tenantCode: 'cty-c', tenantName: 'C', customerId: 'cu-c1')];
      final push = ConnectPartnerPush(repository: () => mock, platform: 'ios');
      await push.registerTenant('cty-x');
      expect(mock.registered, isEmpty, reason: 'chưa có token');
      await push.registerAll('tok-1');
      expect(mock.registered.map((r) => r.tenantCode), ['cty-b', 'cty-c']);
      await push.registerTenant('CTY-D');
      expect(mock.registered.last, (tenantCode: 'cty-d', token: 'tok-1'));
      await push.unregisterAll();
      expect(mock.unregistered.map((r) => r.tenantCode).toSet(), {'cty-b', 'cty-c', 'cty-d'});
      expect(push.registered, isEmpty);
    });
  });

  test('Bearer JWT nhân viên qua ApiClientHelper (không thẻ khách, không cổng khách)', () async {
    await setUpConnectEnv();
    SessionVault.resetForTest(InMemorySecureKeyValueStore());
    await SessionVault.writeCookies('ep_access=staff.jwt.token; ep_csrf=csrf-1');
    TestAuth(staff: true);
    final erp = FakeConnectServer();
    final dio = Dio(BaseOptions(baseUrl: 'https://erp.test', validateStatus: (s) => s != null && s >= 200 && s < 300));
    ApiClientHelper.configureDio(dio);
    dio.httpClientAdapter = erp;
    final repo = ApiConnectPartnerRepository(StaffConnectApi(dio: dio), signals: _Signals().source, emitter: (_, _) {});
    erp.reply('GET $_root/cty-b/chat/conversations', {'items': []});
    await repo.chatFor('cty-b').listConversations();
    final r = erp.requests.single;
    expect(r.path, '$_root/cty-b/chat/conversations');
    expect(r.header('authorization'), 'Bearer staff.jwt.token');
    expect(r.header('x-connect-client'), isNull);
  });

  group('link / thông báo khi đang là nhân viên', () {
    setUp(() async {
      await setUpConnectEnv();
      ConnectLinkInbox.take();
      ConnectPartnerLinkInbox.take();
    });

    test('link mời / QR → vào bằng tài khoản ERP (không lối khách); trang ERP nhận lời mời; push của doanh nghiệp khác → mở khung phía khách', () {
      final staff = TestAuth(staff: true);
      expect(ConnectLinkRouter.handleIncomingLink('https://connect.svndts.com/cty-b/moi/AbCd1234', auth: staff), isTrue);
      expect(ConnectLinkInbox.pending.value, isNull);
      var t = ConnectPartnerLinkInbox.take()!;
      expect((t.invite!.tenantCode, t.invite!.kind, t.invite!.invitationCode, t.invite!.via), ('cty-b', 'moi', 'AbCd1234', 'link'));
      ConnectLinkRouter.handleIncomingLink('https://connect.svndts.com/cty-b/nhom/GRP12345?v=qr', auth: staff);
      t = ConnectPartnerLinkInbox.take()!;
      expect((t.invite!.kind, t.invite!.via), ('nhom', 'qr'));
      expect(ConnectLinkRouter.handleIncomingLink('https://erp.svndts.com/connect/nhan-loi-moi#cty-b/chung/QR123456/qr', auth: staff), isTrue);
      t = ConnectPartnerLinkInbox.take()!;
      expect((t.invite!.kind, t.invite!.via), ('chung', 'qr'));
      ConnectLinkRouter.handleIncomingLink('https://connect.svndts.com/ghep/QR1', auth: staff);
      expect(ConnectPartnerLinkInbox.pending.value, isNull, reason: 'QR ghép máy của khách: bỏ');
      expect(ConnectLinkRouter.handlePushData({'type': 'connect.message', 'tenantCode': 'CTY-B', 'conversationId': 'c1', 'deepLink': '/cty-b/chat/c1'}, auth: staff), isTrue);
      t = ConnectPartnerLinkInbox.take()!;
      expect((t.isInvite, t.tenantCode, t.conversationId), (false, 'cty-b', 'c1'));
    });

    test('chưa đăng nhập: trang ERP nhận lời mời giữ chờ đăng nhập; phiên khách: bỏ', () async {
      expect(ConnectLinkRouter.handleIncomingLink('/connect/nhan-loi-moi#cty-b/moi/AbCd1234', auth: TestAuth()), isTrue);
      expect(ConnectPartnerLinkInbox.take()?.invite?.tenantCode, 'cty-b');
      final customer = TestAuth();
      await customer.addWalletSession(kTestSession);
      ConnectLinkRouter.handleIncomingLink('https://erp.svndts.com/connect/nhan-loi-moi#cty-b/moi/AbCd1234', auth: customer);
      expect(ConnectPartnerLinkInbox.pending.value, isNull);
    });

    testWidgets('ConnectPartnerLinkHost: link mời → "Tham gia <DN>" → vào → mở hội thoại; link mời rơi vào hộp lối khách cũng được nhận', (tester) async {
      await setScreen(tester, width: 360, height: 760);
      final backend = await setUpConnectEnv();
      final mock = MockConnectPartnerRepository(backend: backend)
        ..previewResult = const ConnectPartnerPreview(tenantCode: 'abc', tenantName: 'ABC Logistics', hasInvitation: true, displayName: 'Nguyễn An')
        ..joinResult = ConnectPartnerJoinResult(tenantCode: 'abc', tenantName: 'ABC Logistics', conversationId: 'conv-abc-1', customerId: backend.tenant('abc').meId, created: true);
      ConnectPartnerLinkHost.repository = mock;
      final key = GlobalKey<NavigatorState>();
      ConnectPartnerLinkHost.install(key);
      addTearDown(() {
        ConnectPartnerLinkHost.uninstall();
        ConnectPartnerLinkHost.repository = null;
      });
      final auth = TestAuth(staff: true);
      await tester.pumpWidget(_appWithNavigator(key, auth, const Scaffold(body: Text('home'))));
      await settle(tester);
      // Mở nguội lúc chưa đọc xong phiên: link rơi vào hộp lối khách → hoá ra là nhân viên → nhận về lối tài khoản ERP.
      ConnectLinkInbox.pending.value = ConnectLink.tryParse('https://connect.svndts.com/abc/chung/QR123456?v=qr');
      ConnectPartnerLinkHost.flush();
      await settle(tester);
      expect(ConnectLinkInbox.pending.value, isNull);
      expect(find.text('Tham gia ABC Logistics'), findsOneWidget);
      expect(find.text('Bằng tài khoản ERP: Nguyễn An'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byKey(const Key('partnerJoinConfirm')));
      await settle(tester, frames: 12);
      expect(mock.joined.single.toJoinBody(), {'tenantCode': 'abc', 'invitationCode': 'QR123456', 'via': 'qr'});
      expect(mock.calls, contains('conversation abc conv-abc-1'));
      expect(ChatListTabMemory.selected.value, ChatListTab.customers);
      expect(find.byKey(const Key('partnerJoinSheet')), findsNothing);
    });
  });

  group('ô "Tham gia" và "Nhập link mời" ở màn hẹp, chữ to', () {
    for (final width in [320.0, 480.0]) {
      testWidgets('xem trước → Tham gia; lời mời hết hạn → chỉ Đóng (rộng $width, chữ x1.6)', (tester) async {
        await setScreen(tester, width: width, height: 640);
        final mock = MockConnectPartnerRepository()
          ..previewResult = const ConnectPartnerPreview(tenantCode: 'cty-b', tenantName: 'Công ty Cổ phần Thương mại Dịch vụ Bình Minh Phương Nam', hasInvitation: true, displayName: 'Nguyễn Văn An Khang')
          ..joinResult = const ConnectPartnerJoinResult(tenantCode: 'cty-b', tenantName: 'Công ty B', conversationId: null, directConversationId: null, pending: true, pendingKind: 'colleague', customerId: 'cu-b1');
        ConnectPartnerJoinResult? result;
        await tester.pumpWidget(_scaledApp(
          1.6,
          Builder(builder: (context) => Scaffold(body: TextButton(onPressed: () async => result = await showConnectPartnerJoinSheet(context, const ConnectPartnerInvite(tenantCode: 'cty-b', kind: 'moi', invitationCode: 'COL12345'), repository: mock), child: const Text('open')))),
        ));
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Tham gia Công ty Cổ phần'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.tap(find.byKey(const Key('partnerJoinConfirm')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('partnerJoinPending')), findsOneWidget, reason: 'chờ duyệt: báo ngay trong ô');
        expect(find.text('Đang chờ Công ty B duyệt.'), findsOneWidget);
        expect(find.byKey(const Key('partnerJoinConfirm')), findsNothing);
        expect(tester.takeException(), isNull);
        await tester.tap(find.byKey(const Key('partnerJoinCancel')));
        await tester.pumpAndSettle();
        expect(result?.pending, isTrue);

        mock.previewResult = const ConnectPartnerPreview(tenantCode: 'cty-b', tenantName: 'Công ty B', hasInvitation: false, member: false);
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('partnerJoinExpired')), findsOneWidget);
        expect(find.byKey(const Key('partnerJoinConfirm')), findsNothing);
        expect(find.text('Đóng'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('"Nhập link mời": sai dạng báo lỗi, mã gõ tay vào thẳng, quét QR điền link (rộng $width, chữ x1.6)', (tester) async {
        await setScreen(tester, width: width, height: 640);
        final mock = MockConnectPartnerRepository()..joinResult = const ConnectPartnerJoinResult(tenantCode: 'cty-b', tenantName: 'Công ty B', conversationId: 'c1', customerId: 'cu-b1');
        ConnectPartnerJoinResult? result;
        await tester.pumpWidget(_scaledApp(
          1.6,
          Builder(builder: (context) => Scaffold(body: TextButton(onPressed: () async => result = await showConnectPartnerJoinDialog(context, repository: mock, scanner: _FakeScanner('https://connect.svndts.com/cty-b/moi/AbCd1234')), child: const Text('open')))),
        ));
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        expect(find.text('Nhập link mời'), findsOneWidget);
        expect(tester.widget<FilledButton>(find.byKey(const Key('partnerJoinDialogSubmit'))).onPressed, isNull, reason: 'trống: chưa bấm được');
        await tester.enterText(find.byKey(const Key('partnerJoinInput')), 'xin chào');
        await tester.pump();
        await tester.tap(find.byKey(const Key('partnerJoinDialogSubmit')));
        await tester.pumpAndSettle();
        expect(find.text('Link hoặc mã mời không đúng.'), findsOneWidget);
        expect(mock.joined, isEmpty);
        expect(tester.takeException(), isNull);
        await tester.enterText(find.byKey(const Key('partnerJoinInput')), 'abc-7k2q');
        await tester.pump();
        await tester.tap(find.byKey(const Key('partnerJoinDialogSubmit')));
        await tester.pumpAndSettle();
        expect(mock.joined.single.toJoinBody(), {'invitationCode': 'ABC-7K2Q', 'via': 'code'});
        expect(result?.openConversationId, 'c1');

        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('partnerJoinScan')));
        await tester.pumpAndSettle();
        expect(mock.joined.last.toJoinBody(), {'tenantCode': 'cty-b', 'invitationCode': 'AbCd1234', 'via': 'link'});
        expect(find.byKey(const Key('partnerJoinDialog')), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('tab Khách hàng gộp hội thoại ở doanh nghiệp khác', () {
    test('gộp + xếp chung (ghim, mới nhất), tìm theo tên / doanh nghiệp, số chưa đọc cộng cả hai', () {
      final staffItem = ConnectInboxItem(
        conversation: ConnectConversation(id: 's1', kind: ConnectConversationKind.direct, title: 'Chị Lan', participants: const [], lastMessageAt: DateTime.utc(2026, 12, 29, 7), unreadCount: 1),
        status: ConnectInboxStatus.open,
      );
      const tenant = ConnectPartnerTenant(tenantCode: 'cty-b', tenantName: 'Công ty Bình Minh', customerId: 'cu-b1');
      final p1 = ConnectPartnerConversation(conversation: ConnectConversation(id: 'c1', kind: ConnectConversationKind.direct, title: 'Chị Hoa', participants: const [], isMainChannel: true, lastMessageAt: DateTime.utc(2026, 12, 29, 8), unreadCount: 2), tenant: tenant);
      final p2 = ConnectPartnerConversation(conversation: ConnectConversation(id: 'g1', kind: ConnectConversationKind.group, title: 'Dự án kho', participants: const [], pinned: true, pinnedAt: DateTime.utc(2026, 12, 1)), tenant: tenant);
      final merged = mergeConnectChatEntries([staffItem], [p1, p2]);
      expect(merged.map((e) => e.key), ['p~cty-b~g1', 'p~cty-b~c1', 's1']);
      expect(mergeConnectChatEntries([staffItem], [p1, p2], query: 'binh minh').map((e) => e.key), ['p~cty-b~g1', 'p~cty-b~c1'], reason: 'tìm theo tên doanh nghiệp (bỏ dấu)');
      expect(p1.title, 'Chị Hoa', reason: 'tên người (máy chủ đặt sẵn), không còn kênh chính mang tên doanh nghiệp');
      expect(connectChatListUnread([staffItem]) + connectPartnerListUnread([p1, p2]), 3);
    });

    test('bộ điều khiển: không có quyền Khách hàng nhưng là khách ở doanh nghiệp khác → bật (chỉ phần đó); tín hiệu connect.customer.changed tải lại', () async {
      final backend = await setUpConnectEnv();
      final mock = ConnectServices.instance.partner as MockConnectPartnerRepository;
      mock.tenantList = [ConnectPartnerTenant(tenantCode: 'abc', tenantName: 'ABC Logistics', customerId: backend.tenant('abc').meId)];
      final controller = ConnectChatListController(pollInterval: const Duration(hours: 1));
      final auth = TestAuth(staff: true);
      await controller.start(auth);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect((controller.enabled, controller.staffEnabled, controller.canInvite), (true, false, false));
      expect(controller.partners.map((p) => p.itemId), contains('p~abc~conv-abc-1'));
      expect(controller.visibleItems, isEmpty);
      expect(controller.scopes.length, 1, reason: 'chỉ "Của tôi": không thanh bộ lọc');
      final before = mock.calls.where((c) => c == 'conversations').length;
      mock.emitChange();
      await Future<void>.delayed(const Duration(milliseconds: 1500));
      expect(mock.calls.where((c) => c == 'conversations').length, greaterThan(before));
      controller.dispose();

      // Không là khách ở đâu, không quyền, công ty chưa bật Connect: không bật.
      mock.tenantList = [];
      backend.featureEnabled = false;
      final none = ConnectChatListController(pollInterval: const Duration(hours: 1));
      await none.start(TestAuth(staff: true));
      expect(none.enabled, isFalse);
      none.dispose();

      // Công ty bật Connect: MỌI nhân viên có tab Khách hàng (chat người quen, nút Danh bạ) dù chưa là khách ở đâu.
      backend.featureEnabled = true;
      final personal = ConnectChatListController(pollInterval: const Duration(hours: 1));
      await personal.start(TestAuth(staff: true));
      expect((personal.enabled, personal.staffEnabled), (true, false));
      personal.dispose();
    });

    testWidgets('nhân viên KHÔNG có quyền Khách hàng nhưng là khách ở doanh nghiệp khác: tab có dòng phía khách, không nhãn, menu ⋯ chỉ "Nhập link mời"', (tester) async {
      await setScreen(tester, width: 320, height: 760);
      final backend = await setUpConnectEnv();
      final mock = ConnectServices.instance.partner as MockConnectPartnerRepository;
      mock.tenantList = [ConnectPartnerTenant(tenantCode: 'abc', tenantName: 'ABC Logistics', customerId: backend.tenant('abc').meId)];
      final auth = TestAuth(staff: true);

      await pumpStaffCustomers(tester, auth);
      final row = find.byKey(const Key('partnerChatRow_p~abc~conv-abc-1'));
      expect(row, findsOneWidget);
      expect(find.descendant(of: row, matching: find.text('ABC Logistics')), findsNothing, reason: '1-1 hiện tên nhân viên, không nhãn doanh nghiệp');
      expect(find.descendant(of: row, matching: find.text('Khách')), findsNothing);
      expect(find.byKey(const Key('chatInviteCustomerButton')), findsNothing);
      await tester.tap(find.byKey(const Key('customerToolsButton')));
      await settle(tester);
      expect(find.byKey(const Key('customerTool_join')), findsOneWidget);
      expect(find.byKey(const Key('customerTool_directory')), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byKey(const Key('customerTool_join')));
      await settle(tester);
      expect(find.byKey(const Key('partnerJoinDialog')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('nhân viên có quyền: dòng khách công ty mình + dòng phía khách lẫn nhau; mục "Nhập link mời" ở cuối menu ⋯', (tester) async {
      await setScreen(tester, width: 360, height: 760);
      final backend = await setUpConnectEnv();
      final mock = ConnectServices.instance.partner as MockConnectPartnerRepository;
      mock.tenantList = [ConnectPartnerTenant(tenantCode: 'abc', tenantName: 'ABC Logistics', customerId: backend.tenant('abc').meId)];
      final auth = TestAuth(staff: true, grants: {'connect.inbox.view', 'connect.invite.manage'});
      await pumpStaffCustomers(tester, auth, frames: 14);
      expect(find.byKey(const Key('partnerChatRow_p~abc~conv-abc-1')), findsOneWidget);
      expect(find.byKey(const Key('chatCustomersList')), findsOneWidget);
      await tester.tap(find.byKey(const Key('customerToolsButton')));
      await settle(tester);
      expect(find.byKey(const Key('customerTool_directory')), findsOneWidget);
      expect(find.byKey(const Key('customerTool_join')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}

class _FakeScanner implements ConnectQrScanner {
  _FakeScanner(this.value);
  final String value;
  @override
  Future<String?> scan(BuildContext context, {required String title, required String hint}) async => value;
}

/// App có [key] cho Navigator (như `appNavigatorKey` của main) và provider như [wrapApp].
Widget _appWithNavigator(GlobalKey<NavigatorState> key, AuthProvider auth, Widget home) => MultiProvider(
  providers: [
    ChangeNotifierProvider<AuthProvider>.value(value: auth),
    ChangeNotifierProvider<ChatProvider>.value(value: FakeChatProvider()),
    ChangeNotifierProvider<AppI18n>.value(value: AppI18n.instance),
  ],
  child: MaterialApp(navigatorKey: key, home: home),
);

/// MaterialApp chữ to cho MỌI tuyến (ô, màn đẩy lên).
Widget _scaledApp(double scale, Widget home) => MaterialApp(
  builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)), child: child!),
  home: home,
);
