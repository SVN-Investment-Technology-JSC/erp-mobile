import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/chat/data/models/chat_models.dart';
import 'package:power_quality_analysis/features/chat/data/services/chat_list_tab_memory.dart';
import 'package:power_quality_analysis/features/chat/presentation/screens/communication_hub_screen.dart';
import 'package:power_quality_analysis/features/connect/data/api/connect_http.dart';
import 'package:power_quality_analysis/features/connect/data/connect_inbox_access.dart';
import 'package:power_quality_analysis/features/connect/data/mock/mock_connect_partner.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_partner.dart';
import 'package:power_quality_analysis/features/connect/personal/data/personal_space_controller.dart';
import 'package:power_quality_analysis/features/connect/personal/presentation/personal_profile.dart';
import 'package:power_quality_analysis/features/connect/personal/presentation/staff_feed.dart';
import 'package:power_quality_analysis/features/notifications/data/services/notification_target.dart';
import 'package:power_quality_analysis/features/social/presentation/screens/social_post_screen.dart';

import 'connect_test_support.dart';

Map<String, dynamic> _post(String id, {String author = 'pa-lan', String name = 'Trần Thị Lan', String body = 'Cuối tuần đi Đà Lạt nè'}) => {
  'id': id,
  'author': {'id': author, 'name': name},
  'kind': 'post',
  'bodyHtml': '<p>$body</p>',
  'visibility': 'company',
  'pinned': false,
  'attachments': <Object>[],
  'mentions': <Object>[],
  'mentionsAll': false,
  'reactionCounts': {'like': 1},
  'reactionTotal': 1,
  'commentCount': 0,
  'publishedAt': DateTime.now().subtract(const Duration(hours: 1)).toUtc().toIso8601String(),
  'capabilities': {'canEdit': false, 'canDelete': false, 'canComment': true},
};

/// Cầu nối giả của Nhật ký nhân viên: `partner/ca-nhan/personal/social/*` (ghi lại từng lời gọi).
class _Bridge {
  _Bridge() {
    repo.tenantList = const [ConnectPartnerTenant(tenantCode: 'ca-nhan', tenantName: 'Cá nhân', customerId: 'pa-me')];
    repo.personalHandler = (method, path, {data, query}) async {
      calls.add('$method $path');
      final fail = failWith;
      if (fail != null) throw fail;
      if (path == 'personal/social/feed') return {'items': posts, 'nextCursor': null};
      if (path == 'personal/social/bookmarks') return {'items': <Object>[], 'nextCursor': null};
      if (path == 'personal/social/people') return {'items': <Object>[]};
      if (path == 'personal/social/me') return {'user': {'id': 'pa-me', 'name': 'Nguyễn Văn Nhân'}};
      // Trang cá nhân qua cầu nối (mục 14): chính mình / bạn; ảnh bìa multipart.
      if (path == 'personal/profiles/me') return {'id': 'pa-me', 'displayName': 'Nguyễn Văn Nhân', 'relation': 'self', 'coverVersion': 0};
      if (path == 'personal/profiles/pa-lan') return {'id': 'pa-lan', 'displayName': 'Trần Thị Lan', 'relation': 'friend', 'conversationId': 'pc-lan', 'bio': 'Xin chào', 'coverVersion': 0};
      if (method == 'POST' && path == 'personal/profile/cover') {
        uploads.add(data);
        return {'profile': {'id': 'pa-me', 'displayName': 'Nguyễn Văn Nhân', 'relation': 'self', 'coverUrl': 'https://kho.test/bia.jpg', 'coverVersion': 1}, 'postToFeed': true};
      }
      if (method == 'POST' && path == 'personal/social/posts') {
        final body = Map<String, dynamic>.from(data as Map);
        bodies.add(body);
        final p = {..._post('sp-new', author: 'pa-me', name: 'Nguyễn Văn Nhân', body: 'Bài mới'), 'visibility': body['visibility'], 'capabilities': {'canEdit': true, 'canDelete': true, 'canComment': true}};
        posts.insert(0, p);
        return p;
      }
      final one = RegExp(r'^personal/social/posts/([^/]+)$').firstMatch(path);
      if (one != null) return posts.firstWhere((p) => p['id'] == one.group(1), orElse: () => throw const ConnectApiException(status: 404, code: 'POST_NOT_FOUND'));
      if (RegExp(r'^personal/social/posts/[^/]+/comments$').hasMatch(path)) return {'items': <Object>[], 'nextCursor': null};
      throw const ConnectApiException(status: 404, code: 'NOT_FOUND');
    };
  }

  final MockConnectPartnerRepository repo = MockConnectPartnerRepository();
  final List<String> calls = [];
  final List<Map<String, dynamic>> bodies = [];
  final List<Object?> uploads = [];
  final List<Map<String, dynamic>> posts = [_post('sp-lan')];
  ConnectApiException? failWith;

  PersonalSpaceController controller() => PersonalSpaceController.bridge(partner: () => repo);
}

void main() {
  connectTestSetUpAll();

  setUp(() async {
    await setUpConnectEnv();
    ConnectInboxAccess.resetCache();
    ChatListTabMemory.resetForTest();
    StaffFeedAccess.resetCache();
    StaffFeedSpace.reset();
  });

  group('hợp đồng', () {
    test('cầu nối cho đường Nhật ký / sinh nhật của vùng Cá nhân; doanh nghiệp khác thì không', () {
      expect(connectPartnerRouteAllowed('personal/social/feed', tenantCode: 'ca-nhan'), isTrue);
      expect(connectPartnerRouteAllowed('personal/social/posts/sp-1/comments', tenantCode: 'ca-nhan'), isTrue);
      expect(connectPartnerRouteAllowed('personal/birthdays', tenantCode: 'ca-nhan'), isTrue);
      expect(connectPartnerRouteAllowed('personal/social/feed', tenantCode: 'savina'), isFalse);
      expect(connectPartnerRouteAllowed('personal/social/../x', tenantCode: 'ca-nhan'), isFalse);
    });

    test('capabilities.staffFeed: true mới có tab; vắng / false / phiên khách thì không; nhớ 10 phút', () async {
      var asked = 0;
      var answer = <String, dynamic>{'enabled': true, 'staffFeed': true};
      StaffFeedAccess.debugCapabilities = () async {
        asked++;
        return answer;
      };
      final staff = TestAuth(staff: true);
      expect(StaffFeedAccess.cached(staff), isNull);
      expect(await StaffFeedAccess.resolve(staff), isTrue);
      expect(StaffFeedAccess.cached(staff), isTrue);
      answer = {'enabled': true};
      expect(await StaffFeedAccess.resolve(staff), isTrue, reason: 'còn trong 10 phút');
      expect(asked, 1);
      expect(await StaffFeedAccess.resolve(staff, force: true), isFalse, reason: 'máy chủ cũ không có trường');
      StaffFeedAccess.markOff(staff);
      expect(StaffFeedAccess.cached(staff), isFalse);
      expect(await StaffFeedAccess.resolve(TestAuth()), isFalse, reason: 'không phải nhân viên đăng nhập');
      expect(asked, 2);
    });

    test('thông báo Nhật ký (connect.staff.notice, personal_social): mở đúng bài / bình luận, không nhầm sang chat', () {
      NotificationTarget r(Map<String, dynamic> d) => NotificationTargetResolver.resolve(d);
      final base = {'module': 'chat', 'category': 'customer-chat', 'sourceType': 'connect_staff_notice', 'conversationId': 'sp-1', 'kind': 'personal_social'};
      final withComment = r({...base, 'deepLink': '/dashboard#nhat-ky/sp-1/binh-luan/sc-9'});
      expect((withComment.kind, withComment.id, withComment.commentId), (NotificationTargetKind.staffFeed, 'sp-1', 'sc-9'));
      final post = r({...base, 'deepLink': '/dashboard#nhat-ky/sp-1'});
      expect((post.kind, post.id, post.commentId), (NotificationTargetKind.staffFeed, 'sp-1', null));
      expect(r({'deepLink': '/dashboard#nhat-ky'}).id, isNull);
      expect(r({...base, 'deepLink': ''}).kind, NotificationTargetKind.staffFeed, reason: 'thiếu link: theo kind');
      expect(r({'module': 'chat', 'conversationId': 'c-1', 'deepLink': '/dashboard#chat/c-1'}).kind, NotificationTargetKind.coreChat);
    });
  });

  group('tab Nhật ký ở khu Chat', () {
    final chats = [ChatConversation(id: 'd-lan', kind: 'direct', title: 'Trần Thị Lan', createdAt: '2026-11-01T00:00:00Z', lastMessageAt: '2026-12-19T08:00:00Z')];

    Future<_Bridge> pumpHub(WidgetTester tester, {bool on = true, double width = 360}) async {
      await setScreen(tester, width: width, height: 800);
      final bridge = _Bridge();
      StaffFeedSpace.debugController = bridge.controller();
      addTearDown(StaffFeedSpace.debugController!.dispose);
      StaffFeedAccess.debugCapabilities = () async => {'enabled': true, 'staffFeed': on};
      await tester.pumpWidget(wrapApp(
        auth: TestAuth(staff: true),
        chat: SeededChatProvider(seededConversations: chats, seededUnread: 0),
        home: const CommunicationHubScreen(debugWorkView: Center(child: Text('CONG-VIEC')), debugSkipWorkUnread: true),
      ));
      await settle(tester, frames: 10);
      return bridge;
    }

    Future<void> openFeed(WidgetTester tester) async {
      // Chữ test rộng hơn chữ thật: hàng tab có thể phải cuộn.
      await tester.ensureVisible(find.byKey(const Key('chatListTab_feed')));
      await settle(tester, frames: 4);
      await tester.tap(find.byKey(const Key('chatListTab_feed')));
      await settle(tester, frames: 15);
    }

    testWidgets('công ty bật: có tab "Nhật ký" (icon module.feed) sau Công việc; bảng tin qua cầu nối; ô soạn "Nhật ký cá nhân · Bạn bè"', (tester) async {
      final bridge = await pumpHub(tester);
      expect(find.byKey(const Key('chatListTabText_feed')), findsOneWidget);
      expect(find.text('Nhật ký'), findsOneWidget);
      await openFeed(tester);
      expect(find.byKey(const Key('staffFeedTab')), findsOneWidget);
      expect(find.text('Nhật ký cá nhân'), findsOneWidget, reason: 'hàng đầu của tab');
      expect(find.byKey(const Key('socialPost_sp-lan')), findsOneWidget);
      expect(bridge.calls, contains('GET personal/social/feed'));
      expect(bridge.repo.calls, contains('call ca-nhan GET personal/social/feed'), reason: 'đi cầu nối partner/ca-nhan bằng phiên ERP');

      await tester.tap(find.byKey(const Key('socialComposeOpen')));
      await settle(tester, frames: 10);
      expect(find.text('Nhật ký cá nhân · Bạn bè'), findsOneWidget);
      await tester.tap(find.byKey(const Key('socialAudience_private')));
      await settle(tester);
      expect(find.text('Nhật ký cá nhân · Chỉ mình tôi'), findsOneWidget);
      await tester.tap(find.byKey(const Key('socialAudience_company')));
      await tester.enterText(find.byKey(const Key('socialComposeBody')), 'Bài mới');
      await tester.tap(find.byKey(const Key('socialComposeSubmit')));
      await settle(tester, frames: 15);
      expect(bridge.calls, contains('POST personal/social/posts'));
      expect(bridge.bodies.single['visibility'], 'company');
      expect(find.byKey(const Key('socialPost_sp-new')), findsOneWidget);
    });

    testWidgets('trang cá nhân qua cầu nối: bấm tên tác giả → profiles/pa-lan; trang của mình chỉ đổi ảnh bìa (ảnh đại diện theo ERP), có ô "Đăng lên Nhật ký"', (tester) async {
      final bridge = await pumpHub(tester, width: 390);
      await openFeed(tester);
      await tester.tap(find.byKey(const Key('socialAuthorName_sp-lan')));
      await settle(tester, frames: 15);
      expect(find.byKey(const Key('personalProfile')), findsOneWidget);
      expect(bridge.repo.calls, contains('call ca-nhan GET personal/profiles/pa-lan'));
      expect(find.text('Xin chào'), findsOneWidget);
      expect(bridge.calls, contains('GET personal/social/feed'));
      await tester.tap(find.byKey(const Key('profileBack')));
      await settle(tester, frames: 10);

      PersonalProfileScreen.pickCover = (context, {required camera}) async => (bytes: Uint8List.fromList([0xFF, 0xD8, 0xFF, 1]), name: 'bia.jpg', type: 'image/jpeg');
      addTearDown(() => PersonalProfileScreen.pickCover = (context, {required camera}) async => null);
      await tester.tap(find.byKey(const Key('socialComposerAvatar')));
      await settle(tester, frames: 15);
      expect(bridge.repo.calls, contains('call ca-nhan GET personal/profiles/me'));
      expect(find.byKey(const Key('profileCoverChange')), findsOneWidget);
      await tester.tap(find.byKey(const Key('profileAvatar')));
      await settle(tester);
      expect(find.byKey(const Key('cxPhotoCamera')), findsNothing, reason: 'ảnh đại diện nhân viên theo hồ sơ ERP');
      await tester.tap(find.byKey(const Key('profileCoverChange')));
      await settle(tester);
      expect(find.byKey(const Key('photoPostToFeed')), findsOneWidget);
      await tester.tap(find.byKey(const Key('cxPhotoLibrary')));
      await settle(tester, frames: 10);
      final form = bridge.uploads.single as FormData;
      expect({for (final f in form.fields) f.key: f.value}['postToFeed'], 'true');
      expect(form.files.single.key, 'file');
      expect(find.byKey(const Key('profileCover')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('màn 320: bốn tab vừa một hàng, không tràn', (tester) async {
      await pumpHub(tester, width: 320);
      for (final t in ['internal', 'work', 'feed']) {
        expect(find.byKey(Key('chatListTab_$t')), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('capabilities.staffFeed false: không có tab', (tester) async {
      await pumpHub(tester, on: false);
      expect(find.byKey(const Key('chatListTab_feed')), findsNothing);
    });

    testWidgets('công ty tắt giữa chừng (404 feature_disabled): "Nhật ký đang tắt", không nút thử lại, bỏ tab', (tester) async {
      final bridge = await pumpHub(tester);
      bridge.failWith = const ConnectApiException(status: 404, code: 'feature_disabled', message: 'Nhật ký chưa bật cho công ty của bạn.');
      await openFeed(tester);
      expect(find.text('Nhật ký đang tắt'), findsOneWidget);
      expect(find.byKey(const Key('socialFeedRetry')), findsNothing);
      expect(StaffFeedAccess.cached(TestAuth(staff: true)), isFalse);
      expect(find.byKey(const Key('chatListTab_feed')), findsOneWidget, reason: 'đang xem thì giữ tab');
      await tester.ensureVisible(find.byKey(const Key('chatListTab_internal')));
      await settle(tester, frames: 4);
      await tester.tap(find.byKey(const Key('chatListTab_internal')));
      await settle(tester, frames: 20);
      expect(find.byKey(const Key('chatListTab_feed')), findsNothing, reason: 'rời tab thì bỏ');
      expect(find.byKey(const Key('chatListTab_internal')), findsOneWidget);
    });

    testWidgets('đã nghỉ việc (403 staff_left): báo ngắn, không thử lại', (tester) async {
      final bridge = await pumpHub(tester);
      bridge.failWith = const ConnectApiException(status: 403, code: 'staff_left', message: 'Bạn đã nghỉ việc.');
      await openFeed(tester);
      expect(find.text('Tài khoản đã nghỉ việc'), findsOneWidget);
      expect(find.byKey(const Key('socialFeedRetry')), findsNothing);
    });

    testWidgets('bấm thông báo: mở trang bài Nhật ký qua cầu nối', (tester) async {
      await setScreen(tester, width: 360, height: 800);
      final bridge = _Bridge();
      StaffFeedSpace.debugController = bridge.controller();
      addTearDown(StaffFeedSpace.debugController!.dispose);
      final auth = TestAuth(staff: true);
      await tester.pumpWidget(wrapApp(auth: auth, home: Builder(builder: (ctx) => TextButton(onPressed: () => openStaffFeedPost(ctx, 'sp-lan', commentId: 'sc-1', auth: auth), child: const Text('MO')))));
      await tester.tap(find.text('MO'));
      await settle(tester, frames: 15);
      expect(find.byType(SocialPostScreen), findsOneWidget);
      expect(bridge.calls, contains('GET personal/social/posts/sp-lan'));
    });
  });
}
