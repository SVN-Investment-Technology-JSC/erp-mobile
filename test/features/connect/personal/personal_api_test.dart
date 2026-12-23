import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/connect/data/api/connect_http.dart';
import 'package:power_quality_analysis/features/connect/personal/data/personal_space_controller.dart';
import 'package:power_quality_analysis/features/connect/personal/domain/personal_models.dart';
import 'package:power_quality_analysis/features/connect/personal/presentation/personal_thread.dart';

import '../connect_test_support.dart';
import '../fake_connect_server.dart';

const _base = 'https://connect.test';

Map<String, dynamic> _sessionJson() => {
      'profile': {'id': 'acc-1', 'displayName': 'Chị Lan', 'tenantCode': 'ca-nhan', 'tenantName': 'Cá nhân'},
      'accessToken': 'cx1.personal',
      'refreshToken': 'r.personal',
      'accessExpiresAt': '2099-01-01T00:00:00Z',
    };

PersonalSpaceController _controller(FakeConnectServer server) => PersonalSpaceController(
      dio: server.dio(_base),
      accountTokenProvider: () => 'cid1.account',
    );

void main() {
  connectTestSetUpAll();
  late FakeConnectServer server;

  setUp(() {
    server = FakeConnectServer();
    PersonalSpaceController.instance = null;
  });

  group('phiên cá nhân', () {
    test('đổi thẻ tài khoản lấy thẻ cá nhân → sẵn sàng', () async {
      server.reply('POST /api/connect/v1/personal/session', _sessionJson());
      final c = _controller(server);
      final ok = await c.ensureSession();
      expect(ok, true);
      expect(c.state, PersonalSpaceState.ready);
      expect(c.session?.tenantCode, 'ca-nhan');
      expect(c.session?.accessToken, 'cx1.personal');
      // Gửi kèm thẻ tài khoản.
      final req = server.requests.firstWhere((r) => r.path.endsWith('/personal/session'));
      expect(req.header('authorization'), 'Bearer cid1.account');
      c.dispose();
    });

    test('503 personal_not_ready → trạng thái Chưa bật', () async {
      server.reply('POST /api/connect/v1/personal/session', {'code': 'personal_not_ready'}, status: 503);
      final c = _controller(server);
      expect(await c.ensureSession(), false);
      expect(c.state, PersonalSpaceState.notReady);
      c.dispose();
    });

    test('404 personal_disabled → trạng thái Đã tắt', () async {
      server.reply('POST /api/connect/v1/personal/session', {'code': 'personal_disabled'}, status: 404);
      final c = _controller(server);
      expect(await c.ensureSession(), false);
      expect(c.state, PersonalSpaceState.disabled);
      c.dispose();
    });

    test('thiếu thẻ tài khoản → lỗi (không gọi máy chủ)', () async {
      final c = PersonalSpaceController(dio: server.dio(_base), accountTokenProvider: () => null);
      expect(await c.ensureSession(), false);
      expect(c.state, PersonalSpaceState.error);
      expect(server.requests, isEmpty);
      c.dispose();
    });
  });

  group('trang chính & bạn bè', () {
    test('home trả nhóm + chat bạn bè + lời mời đang chờ', () async {
      server.reply('POST /api/connect/v1/personal/session', _sessionJson());
      server.reply('GET /api/connect/v1/personal/home', {
        'items': [
          {'conversationId': 'g1', 'title': 'Lớp 12A – K2005', 'kind': 'group', 'memberCount': 32, 'upcomingEvent': 'Gặp mặt lớp 24/2', 'unreadCount': 9},
          {'conversationId': 'd1', 'title': 'Hội bóng đá', 'kind': 'direct', 'lastText': 'Sân 5h chiều nha', 'lastSenderName': 'Tuấn'},
        ],
        'incomingRequests': [
          {'id': 'req-1', 'displayName': 'Minh'},
        ],
      });
      final c = _controller(server);
      await c.loadHome();
      expect(c.home!.items.length, 2);
      final group = c.home!.items.first;
      expect(group.isGroup, true);
      expect(group.memberCount, 32);
      expect(group.upcomingEvent, 'Gặp mặt lớp 24/2');
      expect(group.unreadCount, 9);
      expect(c.incomingCount, 1);
      c.dispose();
    });

    test('kết bạn theo số: sent / 404 chung / 409 đang chặn', () async {
      server.reply('POST /api/connect/v1/personal/session', _sessionJson());
      final c = _controller(server);
      await c.ensureSession();

      server.reply('POST /api/connect/v1/personal/friends/requests', {'status': 'sent'});
      expect((await c.api.addFriendByPhone('0903000111')).status, AddFriendStatus.sent);

      server.reply('POST /api/connect/v1/personal/friends/requests', {'code': 'not_found'}, status: 404);
      expect((await c.api.addFriendByPhone('0903000111')).status, AddFriendStatus.notFound);

      server.reply('POST /api/connect/v1/personal/friends/requests', {'code': 'blocked'}, status: 409);
      expect((await c.api.addFriendByPhone('0903000111')).status, AddFriendStatus.blockedByMe);
      c.dispose();
    });

    test('link kết bạn có path /ca-nhan/moi/<mã>', () async {
      server.reply('POST /api/connect/v1/personal/session', _sessionJson());
      server.reply('POST /api/connect/v1/personal/friends/invite-link', {'code': 'L12A-5Q9X', 'maxUses': 50});
      final c = _controller(server);
      await c.ensureSession();
      final link = await c.api.createFriendInviteLink(maxUses: 50);
      expect(link.path, '/ca-nhan/moi/L12A-5Q9X');
      c.dispose();
    });
  });

  group('nhật ký', () {
    test('tải feed + thích', () async {
      server.reply('POST /api/connect/v1/personal/session', _sessionJson());
      server.reply('GET /api/connect/v1/personal/diary', {
        'items': [
          {'id': 'p1', 'authorName': 'Lan', 'body': 'Xin chào', 'visibility': 'community', 'likeCount': 2, 'liked': false},
        ],
      });
      final c = _controller(server);
      await c.ensureSession();
      final page = await c.api.diary(scope: 'feed');
      expect(page.items.single.visibility, DiaryVisibility.community);

      server.reply('PUT /api/connect/v1/personal/diary/p1/like', {'id': 'p1', 'authorName': 'Lan', 'body': 'Xin chào', 'visibility': 'community', 'likeCount': 3, 'liked': true});
      final liked = await c.api.likeDiary('p1', true);
      expect(liked.liked, true);
      expect(liked.likeCount, 3);
      c.dispose();
    });
  });

  group('lời mời (màn 21)', () {
    test('xem trước null khi 404; nhận lời mời nhóm chờ duyệt', () async {
      final c = _controller(server);
      server.reply('GET /api/connect/v1/personal/invite-preview', {'code': 'nope'}, status: 404);
      expect(await c.previewInvite('nope'), isNull);

      server.reply('GET /api/connect/v1/personal/invite-preview', {'kind': 'group', 'title': 'Lớp 12A', 'memberCount': 32, 'inviterName': 'Hùng', 'code': 'L12A'});
      final preview = await c.previewInvite('L12A');
      expect(preview!.kind, PersonalInviteKind.group);
      expect(preview.title, 'Lớp 12A');

      server.reply('POST /api/connect/v1/personal/session', _sessionJson());
      server.reply('POST /api/connect/v1/personal/invites/accept', {'kind': 'group', 'conversationId': 'g1', 'pending': true});
      final res = await c.acceptInvite('L12A');
      expect(res.pending, true);
      expect(res.conversationId, 'g1');
      c.dispose();
    });
  });

  group('tệp chỉ lưu điện thoại', () {
    test('410 relay_expired → câu "chỉ còn trên máy người nhận"', () {
      const err = ConnectApiException(status: 410, code: 'relay_expired');
      expect(personalAttachmentErrorText(err), kPersonalRelayExpiredText);
      // Lỗi khác không áp câu này.
      expect(personalAttachmentErrorText(const ConnectApiException(status: 404)), isNull);
    });
  });

  group('deep link cá nhân', () {
    test('nhận biết tenant cá nhân', () {
      expect(PersonalSpaceController.isPersonalTenant('ca-nhan'), true);
      expect(PersonalSpaceController.isPersonalTenant('CA-NHAN'), true);
      expect(PersonalSpaceController.isPersonalTenant('poso'), false);
    });
  });
}
