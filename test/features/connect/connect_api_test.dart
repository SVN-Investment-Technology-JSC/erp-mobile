import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/connect/data/api/api_connect_repositories.dart';
import 'package:power_quality_analysis/features/connect/data/api/connect_api_client.dart';
import 'package:power_quality_analysis/features/connect/data/api/connect_http.dart';
import 'package:power_quality_analysis/features/connect/data/api/connect_realtime.dart';
import 'package:power_quality_analysis/features/connect/data/api/staff_connect_api.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_models.dart';

import 'connect_test_support.dart';
import 'fake_connect_server.dart';

const _base = 'https://connect.test';

class _Access implements ConnectSessionAccess {
  _Access(this.current);
  CustomerSession? current;
  int refreshCalls = 0;
  Future<CustomerSession?> Function(CustomerSession)? onRefresh;

  @override
  CustomerSession? get active => current;

  @override
  Future<CustomerSession?> refresh(CustomerSession expired) async {
    refreshCalls++;
    final next = onRefresh == null ? null : await onRefresh!(expired);
    current = next;
    return next;
  }
}

Map<String, dynamic> _sessionJson({String tenant = 'ABC', String access = 'cx1.new', String refresh = 'r.new', bool verified = false, String? joined}) => {
  'profile': {'id': 'acc-1', 'verification': verified ? 'verified' : 'guest', 'displayName': 'Chị Lan', 'tenantCode': tenant, 'tenantName': 'Công ty ABC', 'logoUrl': null, 'phoneMasked': ''},
  'csrfToken': 'csrf',
  'accessToken': access,
  'refreshToken': refresh,
  'accessExpiresAt': '2026-12-17T10:00:00Z',
  'joinedConversationId': joined,
};

Map<String, dynamic> _msg(String id, String sender, String body, {Map<String, dynamic>? reply, List<Map<String, dynamic>> reactions = const []}) => {
  'id': id, 'conversationId': 'c1', 'senderId': sender, 'kind': 'text', 'body': body, 'mentions': [], 'replyTo': reply, 'attachments': [], 'reactions': reactions,
  'systemEvent': null, 'clientId': null, 'isEdited': false, 'isDeleted': false, 'createdAt': '2026-12-16T09:00:00Z', 'updatedAt': '2026-12-16T09:00:00Z',
  'senderType': sender == 'acc-1' ? 'customer' : 'staff', 'senderName': 'x', 'seq': 1,
};

void main() {
  connectTestSetUpAll();
  late FakeConnectServer server;
  late _Access access;
  late ConnectApiClient client;
  const session = CustomerSession(accountId: 'acc-1', displayName: 'Chị Lan', tenantCode: 'abc', tenantName: 'Công ty ABC', accessToken: 'cx1.old', refreshToken: 'r.old');

  setUp(() {
    server = FakeConnectServer();
    access = _Access(session);
    client = ConnectApiClient(access: access, dio: server.dio(_base), uploadDio: server.dio('https://files.test'));
  });

  group('đăng nhập / ví phiên', () {
    test('guest/start: đường dẫn, header mobile, KHÔNG Bearer/cookie; đọc thẻ doanh nghiệp', () async {
      server.reply('POST /api/connect/v1/guest/start', _sessionJson(joined: 'c9'));
      final s = await ApiConnectAuthRepository(client).startWithInvite(tenantCode: 'abc', inviteCode: 'KH1', displayName: ' Chị Lan ');
      final r = server.requests.single;
      expect(r.uri.host, 'connect.test');
      expect(r.header('x-connect-client'), 'mobile');
      expect(r.header('authorization'), isNull);
      expect(r.header('cookie'), isNull);
      expect(r.body, {'tenantCode': 'abc', 'invitationCode': 'KH1', 'displayName': 'Chị Lan', 'platform': r.body['platform']});
      expect(s.tenantCode, 'abc');
      expect(s.accessToken, 'cx1.new');
      expect(s.refreshToken, 'r.new');
      expect(s.joinedConversationId, 'c9');
      expect(s.verified, isFalse);
    });

    test('portal + lời mời: tên khách điền sẵn; mã sai -> lỗi CHUNG', () async {
      server.reply('GET /api/connect/v1/portal/abc', {'tenantCode': 'ABC', 'tenantName': 'Công ty ABC', 'logoUrl': null, 'channels': {'zalo': true}, 'invitation': {'kind': 'tenant', 'label': 'x', 'inviteeName': 'Anh Bình'}});
      final repo = ApiConnectAuthRepository(client);
      final p = await repo.resolveInvite('abc', inviteCode: 'KH1');
      expect(server.requests.single.uri.queryParameters['invitation'], 'KH1');
      expect(p.inviteeName, 'Anh Bình');
      expect(p.tenant.name, 'Công ty ABC');
      expect((await repo.loginOptions(tenantCode: 'abc')).phoneVerificationAvailable, isTrue);
      server.reply('GET /api/connect/v1/portal/abc', {'tenantCode': 'ABC', 'tenantName': 'Công ty ABC', 'channels': {'zalo': false}, 'invitation': null});
      await expectLater(repo.resolveInvite('abc', inviteCode: 'het-han'), throwsA(isA<ConnectAuthException>().having((e) => e.error, 'error', ConnectAuthError.invalidRequest)));
      expect((await repo.loginOptions(tenantCode: 'abc')).phoneVerificationAvailable, isFalse, reason: 'OA chưa cấu hình thì ẩn xác minh số');
      expect((await repo.loginOptions()).phoneVerificationAvailable, isFalse);
    });

    test('Bearer thẻ doanh nghiệp + 401 -> làm mới MỘT lần rồi gọi lại với thẻ mới', () async {
      server.on('GET /api/connect/v1/chat/unread', (r) => r.header('authorization') == 'Bearer cx1.old' ? const FakeReply(401, {'statusCode': 401, 'code': 'unauthorized', 'message': 'Hết hạn'}) : const FakeReply(200, {'unreadTotal': 3, 'conversations': []}));
      access.onRefresh = (s) async => s.copyWith(accessToken: 'cx1.fresh', refreshToken: 'r.fresh');
      final counts = await ApiConnectAuthRepository(client).unreadCounts([session]);
      expect(counts, {'abc': 3});
      expect(access.refreshCalls, 1);
      final gets = server.requests.where((r) => r.path.endsWith('/unread')).toList();
      expect(gets.map((r) => r.header('authorization')), ['Bearer cx1.old', 'Bearer cx1.fresh']);
      expect(gets.every((r) => r.header('x-connect-client') == 'mobile'), isTrue);
      expect(gets.every((r) => r.header('x-connect-csrf') == null && r.header('cookie') == null), isTrue, reason: 'Bearer miễn CSRF, không gửi cookie');
    });

    test('làm mới thất bại -> ném 401 cho tầng trên (không lặp vô hạn); nhiều lời gọi 401 cùng lúc chỉ làm mới một lần', () async {
      server.reply('GET /api/connect/v1/me', {'statusCode': 401, 'code': 'unauthorized', 'message': 'x'}, status: 401);
      access.onRefresh = (s) async => null;
      final futures = [for (var i = 0; i < 3; i++) client.call('GET', '/api/connect/v1/me').then<Object?>((v) => v, onError: (e) => e)];
      final results = await Future.wait(futures);
      expect(results.every((e) => e is ConnectApiException && e.unauthorized), isTrue);
      expect(access.refreshCalls, 1, reason: 'single-flight');
    });

    test('refreshSession: gửi refreshToken, không Bearer; thẻ hết hạn/bị thu hồi -> null', () async {
      server.reply('POST /api/connect/v1/auth/refresh', _sessionJson(access: 'cx1.2', refresh: 'r.2'));
      final repo = ApiConnectAuthRepository(client);
      final fresh = await repo.refreshSession(session);
      expect(fresh!.accessToken, 'cx1.2');
      expect(server.requests.single.body, {'refreshToken': 'r.old'});
      expect(server.requests.single.header('authorization'), isNull);
      server.reply('POST /api/connect/v1/auth/refresh', {'statusCode': 401}, status: 401);
      expect(await repo.refreshSession(session), isNull);
    });

    test('lỗi mạng và 429 được đổi sang lỗi đăng nhập chung', () async {
      final repo = ApiConnectAuthRepository(client);
      server.offline = true;
      await expectLater(repo.startWithInvite(tenantCode: 'abc', inviteCode: 'x', displayName: 'A'), throwsA(isA<ConnectAuthException>().having((e) => e.error, 'e', ConnectAuthError.network)));
      server.offline = false;
      server.reply('POST /api/connect/v1/auth/otp/request', {'statusCode': 429, 'message': 'Quá nhiều'}, status: 429);
      await expectLater(repo.requestLoginOtp(phone: '0901234567'), throwsA(isA<ConnectAuthException>().having((e) => e.error, 'e', ConnectAuthError.rateLimited)));
      server.reply('POST /api/connect/v1/auth/otp/request', {'requestId': 'rq1', 'expiresInSeconds': 300, 'resendAfterSeconds': 30});
      final c = await repo.requestLoginOtp(phone: '0901234567');
      expect((c.id, c.maskedTarget, c.resendAfter.inSeconds), ('rq1', '09******67', 30));
      server.reply('POST /api/connect/v1/auth/otp/verify', {'statusCode': 400, 'message': 'sai'}, status: 400);
      await expectLater(repo.confirmLoginOtp(challengeId: 'rq1', code: '000000'), throwsA(isA<ConnectAuthException>().having((e) => e.error, 'e', ConnectAuthError.otpRejected)));
    });

    test('OTP đăng nhập thành công: thẻ danh tính + doanh nghiệp; đổi thẻ theo doanh nghiệp bằng Bearer danh tính', () async {
      server.reply('POST /api/connect/v1/auth/otp/verify', {
        'identity': {'id': 'id-1', 'displayName': 'Lan', 'phoneMasked': '09***67'}, 'csrfToken': 'c', 'accessToken': 'cid1.a', 'refreshToken': 'r.id', 'accessExpiresAt': '2026-12-17T10:00:00Z',
        'tenants': [{'tenantCode': 'ABC', 'tenantName': 'Công ty ABC', 'logoUrl': null, 'unread': 2}, {'tenantCode': 'xyz', 'tenantName': 'XYZ', 'logoUrl': null, 'unread': 0}],
        'pendingInvitation': null, 'session': null,
      });
      final repo = ApiConnectAuthRepository(client);
      await repo.requestLoginOtp(phone: '0901234567').catchError((_) => throw 'x').then((_) {}, onError: (_) {});
      final id = await repo.confirmLoginOtp(challengeId: 'rq1', code: '123456');
      expect(id.accessToken, 'cid1.a');
      expect(id.workspaces.map((w) => (w.tenantCode, w.unreadCount)), [('abc', 2), ('xyz', 0)]);
      server.reply('POST /api/connect/v1/identity/tenants/abc/token', _sessionJson(verified: true));
      final s = await repo.openVerifiedWorkspace(id, 'abc');
      final req = server.requests.last;
      expect(req.header('authorization'), 'Bearer cid1.a');
      expect(s.verified, isTrue);
    });

    test('ghép thiết bị: start -> QR /ghep/<mã>; poll claim; máy cũ xem + duyệt bằng Bearer', () async {
      server.reply('POST /api/connect/v1/pairing/start', {'pairingId': 'p1', 'code': 'ABCD2345', 'pollSecret': 'sec', 'expiresInSeconds': 120});
      final repo = ApiConnectAuthRepository(client);
      final req = await repo.startDeviceLogin(deviceName: 'Máy mới');
      expect(req.link, 'https://connect.svndts.com/ghep/ABCD2345');
      expect(server.requests.last.header('authorization'), isNull);

      server.reply('POST /api/connect/v1/pairing/claim', {'status': 'pending'});
      expect((await repo.pollDeviceLogin('p1')).state, ConnectDeviceLoginState.pending);
      expect(server.requests.last.body, {'pairingId': 'p1', 'pollSecret': 'sec'});
      server.reply('POST /api/connect/v1/pairing/claim', {'status': 'approved', 'session': _sessionJson()});
      final st = await repo.pollDeviceLogin('p1');
      expect(st.state, ConnectDeviceLoginState.approved);
      expect(st.sessions.single.accessToken, 'cx1.new');
      server.reply('POST /api/connect/v1/pairing/claim', {'status': 'denied'});
      expect((await repo.pollDeviceLogin('p1')).state, ConnectDeviceLoginState.expired, reason: 'đã nhận thì bí mật bị bỏ');

      server.reply('GET /api/connect/v1/pairing/ABCD2345', {'deviceName': 'Máy mới', 'userAgent': 'x', 'expiresAt': '2026-12-17T10:00:00Z'});
      server.reply('POST /api/connect/v1/pairing/ABCD2345/approve', null, status: 204);
      final prev = await repo.previewDeviceLogin(session, 'https://connect.svndts.com/ghep/ABCD2345');
      expect(prev.deviceName, 'Máy mới');
      await repo.answerDeviceLogin(session, 'abcd-2345', approve: true);
      expect(server.requests.last.path, '/api/connect/v1/pairing/ABCD2345/approve');
      expect(server.requests.last.header('authorization'), 'Bearer cx1.old');
    });

    test('thiết bị: danh sách phiên + thu hồi từ xa; đăng ký push dùng token FCM', () async {
      server.reply('GET /api/connect/v1/sessions', [{'id': 's1', 'platform': 'android', 'userAgent': 'x', 'createdAt': '2026-12-01T00:00:00Z', 'lastUsedAt': '2026-12-16T00:00:00Z', 'current': true}, {'id': 's2', 'platform': 'web', 'userAgent': 'x', 'createdAt': '2026-12-01T00:00:00Z', 'lastUsedAt': '2026-12-15T00:00:00Z', 'current': false}]);
      server.reply('DELETE /api/connect/v1/sessions/s2', null, status: 204);
      final repo = ApiConnectAuthRepository(client);
      final devices = await repo.listDevices(session);
      expect(devices.map((d) => (d.id, d.current)), [('s1', true), ('s2', false)]);
      await repo.revokeDevice(session, 's2');
      expect(server.requests.last.method, 'DELETE');

      server.reply('POST /api/connect/v1/devices', null, status: 204);
      server.reply('POST /api/connect/v1/devices/remove', null, status: 204);
      final push = ApiConnectPushRepository(client);
      await push.registerDevice(token: 'fcm-1', platform: 'android', deviceId: 'd');
      expect(server.requests.last.body, {'kind': 'fcm', 'platform': 'android', 'token': 'fcm-1'});
      await push.unregisterDevice(deviceId: 'd', token: 'fcm-1');
      expect(server.requests.last.path, '/api/connect/v1/devices/remove');
    });

    test('đăng xuất thẻ doanh nghiệp: POST auth/logout kèm Bearer; lỗi mạng bị bỏ qua', () async {
      server.reply('POST /api/connect/v1/auth/logout', null, status: 204);
      final repo = ApiConnectAuthRepository(client);
      await repo.leaveWorkspace(session);
      expect(server.requests.last.header('authorization'), 'Bearer cx1.old');
      server.offline = true;
      await repo.leaveWorkspace(session);
    });
  });

  group('chat khách', () {
    ApiConnectChatRepository repoOf() => ApiConnectChatRepository(CustomerChatTransport(client));

    test('danh sách hội thoại: 1-1 lấy tên người kia, nhóm lấy tiêu đề; chưa đọc; ghim/tắt tiếng', () async {
      server.reply('GET /api/connect/v1/chat/conversations', {
        'unreadTotal': 2,
        'items': [
          {'id': 'c1', 'kind': 'direct', 'title': null, 'peerUserId': 's1', 'memberIds': ['acc-1', 's1'], 'memberCount': 2, 'myRole': 'member', 'muted': true, 'pinnedAt': '2026-12-16T00:00:00Z', 'markedUnread': false, 'unreadCount': 2, 'unreadMentionCount': 0,
            'lastMessage': {'id': 'm1', 'senderId': 's1', 'kind': 'text', 'excerpt': 'Chào chị', 'attachmentCount': 0, 'hasImage': false, 'isDeleted': false, 'createdAt': '2026-12-16T09:00:00Z'}, 'lastMessageAt': '2026-12-16T09:00:00Z', 'createdAt': '2026-12-01T00:00:00Z',
            'people': [{'id': 'acc-1', 'type': 'customer', 'displayName': 'Chị Lan'}, {'id': 's1', 'type': 'staff', 'displayName': 'Nguyễn An'}]},
          {'id': 'g1', 'kind': 'group', 'title': 'Nhóm dự án', 'memberIds': [], 'memberCount': 3, 'myRole': 'deputy', 'muted': false, 'unreadCount': 0, 'unreadMentionCount': 0, 'lastMessage': null, 'lastMessageAt': null, 'createdAt': '2026-12-01T00:00:00Z', 'people': []},
        ],
      });
      final list = await repoOf().listConversations();
      expect(server.requests.single.path, '/api/connect/v1/chat/conversations');
      expect(list.map((c) => c.title), ['Nguyễn An', 'Nhóm dự án']);
      expect((list[0].unreadCount, list[0].pinned, list[0].muted, list[0].lastMessage!.body), (2, true, true, 'Chào chị'));
      expect(list[1].isGroup, isTrue);
      expect(list[1].myRole, ConnectRole.deputy);
    });

    test('trang tin: trả lời, cảm xúc, ghim, mốc đã đọc, người; tải thêm gửi before + limit', () async {
      server.reply('GET /api/connect/v1/chat/conversations/c1/messages', {
        'conversation': {'id': 'c1', 'kind': 'direct', 'people': []}, 'hasMore': true,
        'messages': [_msg('m1', 's1', 'Chào chị'), _msg('m2', 'acc-1', 'Dạ', reply: {'id': 'm1', 'senderId': 's1', 'excerpt': 'Chào chị', 'isDeleted': false, 'hasAttachments': false}, reactions: [{'reaction': 'love', 'userIds': ['s1']}])],
        'members': [{'userId': 's1', 'role': 'owner', 'lastReadAt': '2026-12-16T09:30:00Z', 'lastDeliveredAt': null}],
        'people': [{'id': 's1', 'type': 'staff', 'displayName': 'Nguyễn An'}, {'id': 'acc-1', 'type': 'customer', 'displayName': 'Chị Lan'}],
        'pins': [{'message': _msg('m1', 's1', 'Chào chị'), 'pinnedBy': 's1', 'pinnedAt': '2026-12-16T09:10:00Z'}],
      });
      final page = await repoOf().loadMessages('c1', beforeId: 'm0');
      expect(server.requests.single.uri.queryParameters, {'limit': '30', 'before': 'm0'});
      expect(page.hasMore, isTrue);
      expect(page.messages[1].replyTo!.excerpt, 'Chào chị');
      expect(page.messages[1].reactions['love'], ['s1']);
      expect(page.pins.single.message.id, 'm1');
      expect(page.participants.firstWhere((p) => p.id == 's1').isStaff, isTrue);
      expect(page.participants.firstWhere((p) => p.id == 's1').role, ConnectRole.owner);
      expect(page.readMarkers.single.lastReadAt, isNotNull);
    });

    test('gửi, sửa, thu hồi, cảm xúc, ghim, chuyển tiếp, đã đọc, tìm: đúng đường dẫn + thân + Bearer', () async {
      final repo = repoOf();
      server.reply('POST /api/connect/v1/chat/conversations/c1/messages', {'message': _msg('m9', 'acc-1', 'Xin chào'), 'droppedMentions': []});
      final m = await repo.sendMessage(conversationId: 'c1', body: 'Xin chào', clientId: 'cid-1', replyToId: 'm1', mentions: const ['s1']);
      expect(m.id, 'm9');
      expect(server.requests.last.body, {'body': 'Xin chào', 'clientId': 'cid-1', 'replyToId': 'm1', 'mentions': ['s1']});

      server.reply('PATCH /api/connect/v1/chat/messages/m9', _msg('m9', 'acc-1', 'Sửa'));
      await repo.editMessage('m9', 'Sửa');
      expect(server.requests.last.body, {'body': 'Sửa'});
      server.reply('DELETE /api/connect/v1/chat/messages/m9', null, status: 204);
      await repo.recallMessage('m9');
      server.reply('PUT /api/connect/v1/chat/messages/m9/reaction', _msg('m9', 'acc-1', 'x'));
      await repo.reactToMessage('m9', 'like');
      expect(server.requests.last.body, {'reaction': 'like'});
      server.reply('PUT /api/connect/v1/chat/messages/m9/pin', {'pins': [{'message': _msg('m9', 'acc-1', 'x'), 'pinnedBy': 'acc-1', 'pinnedAt': '2026-12-16T09:10:00Z'}]});
      expect((await repo.setMessagePinned('c1', 'm9', true)).single.message.id, 'm9');
      server.reply('DELETE /api/connect/v1/chat/messages/m9/pin', {'pins': []});
      expect(await repo.setMessagePinned('c1', 'm9', false), isEmpty);
      server.reply('POST /api/connect/v1/chat/messages/m9/forward', {'messages': []});
      await repo.forwardMessage('m9', ['c2']);
      expect(server.requests.last.body, {'conversationIds': ['c2']});
      server.reply('POST /api/connect/v1/chat/conversations/c1/read', {'lastReadSeq': 5});
      await repo.markRead('c1', 'm9');
      server.reply('GET /api/connect/v1/chat/conversations/c1/messages/search', {'messages': [_msg('m1', 's1', 'Chào chị')], 'hasMore': false});
      expect((await repo.searchMessages('c1', 'chào')).messages.single.body, 'Chào chị');
      expect(server.requests.last.uri.queryParameters['q'], 'chào');
      server.reply('PATCH /api/connect/v1/chat/conversations/c1', _msg('x', 'x', 'x'));
      await repo.setConversationPinned('c1', true);
      expect(server.requests.last.body, {'pinned': true});
      await repo.hideConversation('c1');
      expect(server.requests.last.body, {'hidden': true});
      expect(server.requests.where((r) => r.uri.host == 'connect.test').every((r) => r.header('authorization') == 'Bearer cx1.old'), isTrue);
    });

    test('tệp: xin URL ký -> PUT lên kho KHÔNG kèm thẻ khách -> complete -> lấy URL tải', () async {
      server.reply('POST /api/connect/v1/chat/attachments/uploads', {'attachment': {'id': 'a1', 'fileName': 'anh.png', 'contentType': 'image/png', 'sizeBytes': 3, 'isImage': true}, 'uploadUrl': 'https://files.test/bucket/key?sig=1', 'uploadHeaders': {'x-amz-meta': 'v'}});
      server.reply('PUT /bucket/key', null, status: 200);
      server.reply('POST /api/connect/v1/chat/attachments/a1/complete', {'id': 'a1'});
      final att = await repoOf().uploadAttachment(conversationId: 'c1', bytes: const [1, 2, 3], fileName: 'anh.png', contentType: 'image/png');
      expect(att.isImage, isTrue);
      final put = server.requests.firstWhere((r) => r.method == 'PUT');
      expect(put.uri.host, 'files.test');
      expect(put.header('authorization'), isNull, reason: 'URL ký của kho tệp không nhận thẻ khách');
      expect(put.header('x-amz-meta'), 'v');
      expect(put.header('content-type'), 'image/png');
      expect(server.requests.map((r) => r.path), containsAllInOrder(['/api/connect/v1/chat/attachments/uploads', '/bucket/key', '/api/connect/v1/chat/attachments/a1/complete']));
      server.reply('GET /api/connect/v1/chat/attachments/a1/url', {'url': 'https://files.test/d?x', 'expiresAt': '2026-12-16T10:00:00Z'});
      expect(await repoOf().attachmentUrl('a1', download: true), 'https://files.test/d?x');
      expect(server.requests.last.uri.queryParameters['download'], 'true');
    });

    test('chức năng backend chưa có: ẩn qua capabilities, gọi thì ném ConnectApiNotReady (không crash, không gọi mạng)', () async {
      final repo = repoOf();
      expect(repo.capabilities.reminders, isFalse);
      expect(repo.capabilities.stickers, isFalse);
      expect(repo.capabilities.location, isFalse);
      expect(repo.capabilities.groupManage, isFalse);
      await expectLater(repo.createReminder('c1', title: 't', remindAt: DateTime.now()), throwsA(isA<ConnectApiNotReady>()));
      await expectLater(repo.renameGroup('g1', 'x'), throwsA(isA<ConnectApiNotReady>()));
      expect(server.requests, isEmpty);
    });

    test('tuỳ chọn kênh thông báo của khách: GET/PUT me/notifications; Zalo chỉ khi đã xác minh số', () async {
      server.reply('GET /api/connect/v1/me', {'id': 'acc-1', 'displayName': 'Chị Lan'});
      server.reply('GET /api/connect/v1/me/notifications', {'browser': true, 'app': true, 'zalo': true});
      final repo = ApiConnectAuthRepository(client);
      final guest = await repo.getProfile(session);
      expect(guest.channels, {ConnectNotifyChannel.app}, reason: 'chưa xác minh thì không có Zalo');
      final verified = await repo.getProfile(session.copyWith(verified: true));
      expect(verified.channels, {ConnectNotifyChannel.app, ConnectNotifyChannel.zalo});
      server.reply('PUT /api/connect/v1/me/notifications', {'browser': true, 'app': false, 'zalo': true});
      final updated = await repo.setNotificationChannels(session.copyWith(verified: true), {ConnectNotifyChannel.zalo});
      expect(server.requests.last.body, {'app': false, 'zalo': true});
      expect(updated.channels, {ConnectNotifyChannel.zalo});
    });

    test('thông báo trong app dựng từ hội thoại còn chưa đọc; đánh dấu đã đọc = read-all', () async {
      server.reply('GET /api/connect/v1/chat/conversations', {'unreadTotal': 1, 'items': [
        {'id': 'c1', 'kind': 'group', 'title': 'Nhóm', 'unreadCount': 1, 'lastMessage': {'id': 'm', 'senderId': 's', 'kind': 'text', 'excerpt': 'Họp lúc 9h', 'attachmentCount': 0, 'hasImage': false, 'isDeleted': false, 'createdAt': '2026-12-16T09:00:00Z'}, 'lastMessageAt': '2026-12-16T09:00:00Z', 'people': []},
        {'id': 'c2', 'kind': 'group', 'title': 'Đã đọc', 'unreadCount': 0, 'lastMessage': null, 'people': []},
      ]});
      final repo = repoOf();
      final n = await repo.listNotifications();
      expect(n.single.body, 'Họp lúc 9h');
      expect(n.single.conversationId, 'c1');
      server.reply('POST /api/connect/v1/chat/conversations/read-all', {});
      await repo.markNotificationsRead();
      expect(server.requests.last.path, '/api/connect/v1/chat/conversations/read-all');
    });
  });

  group('nhân viên', () {
    late FakeConnectServer erp;
    late StaffConnectApi api;

    setUp(() {
      erp = FakeConnectServer();
      api = StaffConnectApi(dio: erp.dio('https://erp.test'));
    });

    test('hộp thư: capabilities + lọc + phân công + trạng thái + nhãn (tên -> id) + ghi chú nội bộ', () async {
      final inbox = ApiConnectInboxRepository(api, selfIdProvider: () => 'staff-9');
      erp.reply('GET /api/platform/v1/connect/capabilities', {'enabled': true, 'canView': true, 'canInvite': true});
      expect(await inbox.isFeatureEnabled(), isTrue);
      erp.reply('GET /api/platform/v1/connect/capabilities', {'enabled': false, 'canView': true});
      expect(await inbox.isFeatureEnabled(), isFalse, reason: 'server chưa bật tính năng');

      erp.reply('GET /api/platform/v1/connect/labels', [{'id': 'l1', 'name': 'VIP', 'color': '#f00'}, {'id': 'l2', 'name': 'Khiếu nại', 'color': '#00f'}]);
      expect(await inbox.listLabels(), ['VIP', 'Khiếu nại']);
      erp.reply('GET /api/platform/v1/connect/chat/conversations', {'unreadTotal': 1, 'items': [
        {'id': 'c1', 'kind': 'direct', 'title': null, 'memberIds': [], 'unreadCount': 1, 'lastMessageAt': null, 'lastMessage': null, 'people': [{'id': 'cu1', 'type': 'customer', 'displayName': 'Chị Lan'}, {'id': 'staff-9', 'type': 'staff', 'displayName': 'Tôi'}],
          'status': 'pending', 'assignedUserId': 'staff-9', 'assignedName': 'Tôi', 'labels': [{'id': 'l1', 'name': 'VIP', 'color': '#f00'}],
          'customer': {'id': 'cu1', 'displayName': 'Chị Lan', 'phone': '0901234567', 'status': 'active', 'phoneVerified': false, 'verification': 'guest', 'pending': true, 'reach': {'app': false, 'browser': true, 'zalo': false, 'joined': true, 'lastSeenAt': '2026-12-16T08:00:00Z'}, 'shareLevel': 'unit', 'ownerUserId': 'staff-9', 'ownerName': 'Tôi', 'canShare': true, 'createdAt': '2026-12-01T00:00:00Z', 'lastSeenAt': null}},
      ]});
      final list = await inbox.listConversations(filter: const ConnectInboxFilter(status: ConnectInboxStatus.pending, onlyMine: true, label: 'VIP', query: 'lan'));
      final q = erp.requests.last.uri.queryParameters;
      expect(q, {'status': 'pending', 'assignee': 'me', 'label': 'l1', 'q': 'lan'});
      final item = list.single;
      expect(item.status, ConnectInboxStatus.pending);
      expect(item.assigneeName, 'Tôi');
      expect(item.labels, ['VIP']);
      expect(item.conversation.title, 'Chị Lan', reason: 'tên người kia (khách)');
      expect(item.customer!.reach.browser, isTrue);
      expect(item.customer!.reach.canNotify, isTrue);
      expect(item.customer!.shareLevel, ConnectShareLevel.unit);
      expect(item.customer!.canShare, isTrue);

      erp.reply('PUT /api/platform/v1/connect/conversations/c1/assignee', {});
      await inbox.assign('c1', null);
      expect(erp.requests.last.body, {'userId': null});
      erp.reply('PUT /api/platform/v1/connect/conversations/c1/status', {});
      await inbox.setStatus('c1', ConnectInboxStatus.resolved);
      expect(erp.requests.last.body, {'status': 'resolved'});
      erp.reply('PUT /api/platform/v1/connect/conversations/c1/labels', {});
      await inbox.setLabels('c1', ['Khiếu nại', 'VIP']);
      expect(erp.requests.last.body, {'labelIds': ['l2', 'l1']});
      erp.reply('POST /api/platform/v1/connect/conversations/c1/notes', {'id': 'n1', 'authorUserId': 'u', 'authorName': 'Tôi', 'body': 'Gọi lại', 'createdAt': '2026-12-16T09:00:00Z'});
      expect((await inbox.addNote('c1', 'Gọi lại')).body, 'Gọi lại');
      expect(erp.requests.every((r) => r.uri.host == 'erp.test'), isTrue);
    });

    test('mời khách: tạo lời mời cá nhân + link; QR chung chỉ khi có quyền; Zalo tự động khoá', () async {
      final invite = ApiConnectInviteRepository(api);
      erp.reply('POST /api/platform/v1/connect/invitations', {'invitation': {'id': 'i1', 'inviteeName': 'Anh Bình', 'inviteePhone': '0987654321', 'expiresAt': '2026-12-23T00:00:00Z'}, 'code': 'KH123', 'path': '/abc/moi/KH123'});
      final inv = await invite.createInvite(name: ' Anh Bình ', phone: '0987654321');
      expect(erp.requests.last.body, {'kind': 'tenant', 'inviteeName': 'Anh Bình', 'inviteePhone': '0987654321', 'expiresInHours': 168});
      expect(inv.link, 'https://connect.svndts.com/abc/moi/KH123');
      expect(await invite.isZaloAutoAvailable(), isFalse);
      await expectLater(invite.sendInviteViaZalo('i1'), throwsA(isA<ConnectApiNotReady>()));
      erp.reply('GET /api/platform/v1/connect/capabilities', {'enabled': true, 'canView': true, 'canInvite': false});
      expect((await ApiConnectInviteRepository(api).orgInvite()).enabled, isFalse);
      erp.reply('GET /api/platform/v1/connect/capabilities', {'enabled': true, 'canView': true, 'canInvite': true});
      erp.reply('POST /api/platform/v1/connect/invitations', {'invitation': {'id': 'i2'}, 'code': 'C', 'path': '/abc/chung/C'});
      final org = await ApiConnectInviteRepository(api).orgInvite();
      expect(org.link, 'https://connect.svndts.com/abc/chung/C');
      expect(erp.requests.last.body['shared'], true);
    });

    test('danh bạ khách: tìm + nút hiện theo capabilities THẬT của máy chủ', () async {
      final dir = ApiConnectDirectoryRepository(api);
      expect(dir.caps.create, isFalse, reason: 'chưa tải capabilities thì khoá hết');
      erp.reply('GET /api/platform/v1/connect/customers', [{'id': 'cu1', 'displayName': 'Chị Lan', 'phone': '0901', 'status': 'active', 'phoneVerified': true, 'verification': 'verified', 'pending': false, 'reach': {'app': true, 'browser': false, 'zalo': true, 'joined': true, 'lastSeenAt': null}, 'shareLevel': 'private', 'ownerUserId': 'u1', 'ownerName': 'An', 'canShare': false, 'createdAt': 'x', 'lastSeenAt': null}]);
      final list = await dir.listCustomers(query: 'lan');
      expect(erp.requests.last.uri.queryParameters, {'q': 'lan'});
      expect(list.single.verified, isTrue);
      expect(list.single.ownerName, 'An');

      erp.reply('GET /api/platform/v1/connect/capabilities', {'enabled': true, 'canView': true, 'canManage': true, 'canInvite': true, 'canManageGroups': false, 'canMessageAnyCustomer': false});
      await dir.refreshCaps();
      expect((dir.caps.create, dir.caps.message, dir.caps.share, dir.caps.transfer, dir.caps.group), (true, true, true, true, false));
      erp.reply('GET /api/platform/v1/connect/capabilities', {'enabled': true, 'canView': true, 'canManage': false, 'canInvite': false, 'canMessageAnyCustomer': true});
      await dir.refreshCaps();
      expect((dir.caps.create, dir.caps.message, dir.caps.share), (false, true, false), reason: 'chỉ có quyền nhắn riêng ngoài phạm vi');
      erp.reply('GET /api/platform/v1/connect/capabilities', {'enabled': false, 'canView': true, 'canManage': true, 'canInvite': true});
      await dir.refreshCaps();
      expect(dir.caps.create, isFalse, reason: 'tính năng chưa bật cho công ty');
    });

    test('tạo khách trước, nhắn tin, gửi lại link: đúng đường dẫn + thân, link cá nhân', () async {
      final dir = ApiConnectDirectoryRepository(api);
      erp.reply('POST /api/platform/v1/connect/customers', {
        'customer': {'id': 'cu9', 'displayName': 'Anh Hùng', 'phone': '0911', 'status': 'active', 'phoneVerified': false, 'verification': 'guest', 'pending': true, 'reach': {'app': false, 'browser': false, 'zalo': false, 'joined': false, 'lastSeenAt': null}, 'shareLevel': 'private', 'ownerUserId': 'u1', 'ownerName': 'An', 'canShare': true},
        'conversationId': 'c9', 'code': 'KH9', 'path': '/abc/moi/KH9', 'messageSent': true,
      });
      final created = await dir.createCustomer(name: ' Anh Hùng ', phone: '0911', firstMessage: 'Chào anh');
      expect(erp.requests.last.body, {'displayName': 'Anh Hùng', 'phone': '0911', 'firstMessage': 'Chào anh'});
      expect(created.link, 'https://connect.svndts.com/abc/moi/KH9');
      expect((created.conversationId, created.customer.pending, created.customer.canShare), ('c9', true, true));

      erp.reply('POST /api/platform/v1/connect/customers/cu9/conversation', {'id': 'c9', 'kind': 'direct', 'people': []});
      expect(await dir.messageCustomer('cu9'), 'c9');
      expect(await dir.messagePrivately('cu9'), 'c9');
      erp.reply('POST /api/platform/v1/connect/customers/cu9/link', {'code': 'NEW', 'path': '/abc/moi/NEW'});
      expect(await dir.resendLink('cu9'), 'https://connect.svndts.com/abc/moi/NEW');
    });

    test('giao trao đổi, mời đồng nghiệp, chuyển phụ trách, mức chia sẻ: mỗi thao tác MỘT lời gọi đúng route', () async {
      final dir = ApiConnectDirectoryRepository(api);
      erp.reply('POST /api/platform/v1/connect/customers/cu1/shares', {});
      await dir.share('cu1', userIds: ['u2', 'u3'], note: 'Nhờ anh xem', expiresInHours: 48);
      expect(erp.requests.last.body, {'userIds': ['u2', 'u3'], 'note': 'Nhờ anh xem', 'expiresInHours': 48});
      erp.reply('POST /api/platform/v1/connect/conversations/c1/colleagues', {});
      await dir.inviteColleagues('c1', userIds: ['u2']);
      expect(erp.requests.last.body, {'userIds': ['u2']});
      erp.reply('PUT /api/platform/v1/connect/customers/cu1/share-level', null, status: 204);
      await dir.setShareLevel('cu1', ConnectShareLevel.unit);
      expect(erp.requests.last.body, {'level': 'unit'});
      erp.reply('POST /api/platform/v1/connect/customers/cu1/conversation', {'id': 'c1'});
      erp.reply('PUT /api/platform/v1/connect/conversations/c1/assignee', {});
      await dir.transferOwner('cu1', 'u5');
      expect(erp.requests.map((r) => r.toString()).toList().sublist(erp.requests.length - 2), ['POST /api/platform/v1/connect/customers/cu1/conversation', 'PUT /api/platform/v1/connect/conversations/c1/assignee']);
      expect(erp.requests.last.body, {'userId': 'u5'});
      // Chưa đủ quyền: máy chủ từ chối thì lỗi nổi lên cho giao diện báo.
      erp.reply('POST /api/platform/v1/connect/customers/cu2/shares', {'statusCode': 403, 'message': 'Không đủ quyền'}, status: 403);
      await expectLater(dir.share('cu2', userIds: ['u2']), throwsA(isA<ConnectApiException>().having((e) => e.status, 'status', 403)));
      expect(erp.requests.every((r) => r.uri.host == 'erp.test'), isTrue);
    });

    test('tạo nhóm từ danh bạ: POST groups với khách + nhân viên; thêm vào nhóm bằng PATCH groups', () async {
      final dir = ApiConnectDirectoryRepository(api);
      erp.reply('POST /api/platform/v1/connect/groups', {'id': 'g1'});
      expect(await dir.createGroup(title: 'Nhóm A', customerIds: ['cu1'], staffIds: ['u1']), 'g1');
      expect(erp.requests.last.body, {'title': 'Nhóm A', 'staffUserIds': ['u1'], 'customerIds': ['cu1']});
      final chat = ApiConnectChatRepository(StaffChatTransport(api, selfIdProvider: () => 'u1'));
      erp.reply('PATCH /api/platform/v1/connect/groups/g1', {});
      await chat.addGroupMembers('g1', ['cu2']);
      expect(erp.requests.last.body, {'addCustomerIds': ['cu2']});
    });

    test('chat nhân viên đi đường /api/platform/v1/connect/chat (không phải /api/connect/v1)', () async {
      final repo = ApiConnectChatRepository(StaffChatTransport(api, selfIdProvider: () => 'staff-9'));
      erp.reply('POST /api/platform/v1/connect/chat/conversations/c1/messages', {'message': _msg('m1', 'staff-9', 'Chào chị')});
      await repo.sendMessage(conversationId: 'c1', body: 'Chào chị', clientId: 'x');
      expect(erp.requests.last.path, '/api/platform/v1/connect/chat/conversations/c1/messages');
      erp.reply('PATCH /api/platform/v1/connect/groups/g1', {});
      await repo.renameGroup('g1', 'Tên mới');
      expect(erp.requests.last.body, {'title': 'Tên mới'});
      expect(repo.capabilities.groupManage, isTrue, reason: 'nhân viên quản lý nhóm qua groups');
    });
  });

  test('realtime: tín hiệu chỉ mang id được đổi thành sự kiện; tin/đã đọc/đang nhập', () {
    var e = connectEventFromSignal('connect.customer.changed', {'conversationId': 'c1', 'messageId': 'm1', 'change': 'message', 'actorType': 'staff', 'actorId': 's1'}, tenantCode: 'abc')!;
    expect((e.kind, e.conversationId, e.messageId, e.tenantCode), (ConnectEventKind.message, 'c1', 'm1', 'abc'));
    e = connectEventFromSignal('connect.customer.changed', {'conversationId': 'c1', 'change': 'read', 'actorId': 's1'})!;
    expect(e.kind, ConnectEventKind.read);
    e = connectEventFromSignal('connect.customer.changed', {'conversationId': 'c1', 'change': 'members'})!;
    expect(e.kind, ConnectEventKind.conversation);
    e = connectEventFromSignal('connect.typing', {'conversationId': 'c1', 'actorId': 's1', 'typing': true})!;
    expect((e.kind, e.participantId, e.typing), (ConnectEventKind.typing, 's1', true));
    expect(connectEventFromSignal('connect.customer.changed', {'change': 'message'}), isNull);
    expect(connectEventFromSignal('khac', {'conversationId': 'c1'}), isNull);
  });
}
