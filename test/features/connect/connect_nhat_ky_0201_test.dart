import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_links.dart';
import 'package:power_quality_analysis/features/connect/personal/data/personal_contact_sync.dart';
import 'package:power_quality_analysis/features/connect/personal/data/personal_space_controller.dart';
import 'package:power_quality_analysis/features/connect/presentation/customer/cx_theme.dart';
import 'package:power_quality_analysis/features/connect/presentation/shell/customer_shell.dart';
import 'package:power_quality_analysis/features/social/presentation/screens/social_post_screen.dart';
import 'package:power_quality_analysis/features/social/presentation/widgets/sheets/social_comments_sheet.dart';
import 'package:power_quality_analysis/features/social/presentation/widgets/sheets/social_create_post_sheet.dart';

import 'connect_test_support.dart';
import 'fake_connect_server.dart';
import 'personal_test_support.dart';

const _p = '/api/connect/v1/personal/social';

Map<String, dynamic> _user(String id, String name) => {'id': id, 'name': name};

/// Nhật ký giả của vùng Cá nhân (`personal/social/*`, docs/connect-mang-xa-hoi.md): bài, bình luận, cảm xúc, lưu bài, tải tệp.
class FakeSocial {
  FakeSocial(this.server) {
    _install();
  }

  final FakeConnectServer server;
  final List<Map<String, dynamic>> posts = [
    {
      'id': 'sp-lan',
      'author': _user('pa-lan', 'Trần Thị Lan'),
      'kind': 'post',
      'bodyHtml': '<p>Cuối tuần đi Đà Lạt nè</p>',
      'visibility': 'company',
      'pinned': false,
      'attachments': <Object>[],
      'mentions': <Object>[],
      'mentionsAll': false,
      'reactionCounts': {'like': 2},
      'reactionTotal': 2,
      'commentCount': 1,
      'publishedAt': DateTime.now().subtract(const Duration(hours: 2)).toUtc().toIso8601String(),
      'capabilities': {'canEdit': false, 'canDelete': false, 'canComment': true, 'canReport': true, 'canPin': true},
    },
  ];
  final Map<String, List<Map<String, dynamic>>> comments = {
    'sp-lan': [
      {
        'id': 'sc-1',
        'author': _user('pa-tuan', 'Lê Tuấn'),
        'body': 'Đẹp quá',
        'createdAt': DateTime.now().subtract(const Duration(hours: 1)).toUtc().toIso8601String(),
        'replyCount': 0,
        'capabilities': {'canDelete': false},
      },
    ],
  };
  int _seq = 0;

  void _registerPost(String id) {
    server.on('GET $_p/posts/$id', (_) {
      final post = posts.where((x) => x['id'] == id).firstOrNull;
      return post == null ? const FakeReply(404, {'statusCode': 404, 'code': 'POST_NOT_FOUND', 'message': 'Không thấy bài.'}) : FakeReply(200, post);
    });
    server.on('PUT $_p/posts/$id/reaction', (r) => const FakeReply(200, {'reactionCounts': {'like': 3}, 'reactionTotal': 3, 'myReaction': 'like'}));
    server.on('PUT $_p/posts/$id/bookmark', (r) => FakeReply(200, {'bookmarked': (r.body as Map)['bookmarked']}));
    server.on('GET $_p/posts/$id/comments', (r) {
      final parent = r.uri.queryParameters['parentId'];
      return FakeReply(200, {'items': [for (final c in comments[id] ?? const <Map<String, dynamic>>[]) if (c['parentId'] == parent) c], 'nextCursor': null});
    });
    server.on('POST $_p/posts/$id/comments', (r) {
      final body = r.body as Map;
      final c = {
        'id': 'sc-${++_seq}',
        'author': _user('pa-me', 'Phạm Quốc Khách'),
        'body': body['body'],
        'parentId': body['parentId'],
        'createdAt': DateTime.now().toUtc().toIso8601String(),
        'capabilities': {'canDelete': true, 'canEdit': true},
      };
      (comments[id] ??= []).add(c);
      return FakeReply(201, c);
    });
  }

  void _install() {
    for (final p in posts) {
      _registerPost(p['id'] as String);
    }
    server.on('GET $_p/feed', (r) {
      final author = r.uri.queryParameters['authorId'];
      return FakeReply(200, {'items': [for (final p in posts) if (author == null || (p['author'] as Map)['id'] == author) p], 'nextCursor': null});
    });
    server.on('GET $_p/bookmarks', (_) => const FakeReply(200, {'items': <Object>[], 'nextCursor': null}));
    server.on('GET $_p/people', (_) => FakeReply(200, {'items': [_user('pa-lan', 'Trần Thị Lan')]}));
    server.on('POST $_p/posts', (r) {
      final body = Map<String, dynamic>.from(r.body as Map);
      final id = 'sp-new-${++_seq}';
      final ids = (body['attachmentIds'] as List?)?.cast<String>() ?? const [];
      final post = {
        'id': id,
        'author': _user('pa-me', 'Phạm Quốc Khách'),
        'kind': 'post',
        'bodyHtml': body['bodyHtml'],
        'visibility': body['visibility'] ?? 'company',
        'attachments': [for (final a in ids) {'id': a, 'fileName': 'anh.jpg', 'contentType': 'image/jpeg', 'sizeBytes': 4, 'isImage': true, 'url': 'https://kho.test/xem/$a'}],
        'reactionCounts': <String, int>{},
        'reactionTotal': 0,
        'commentCount': 0,
        'publishedAt': DateTime.now().toUtc().toIso8601String(),
        'capabilities': {'canEdit': true, 'canDelete': true, 'canComment': true},
      };
      posts.insert(0, post);
      _registerPost(id);
      return FakeReply(201, post);
    });
    server.on('POST $_p/attachments/uploads', (r) {
      final id = 'att-${++_seq}';
      server.on('PUT /put/$id', (_) => const FakeReply(200));
      server.on('POST $_p/attachments/$id/complete', (_) => FakeReply(201, {'id': id, 'fileName': 'anh.jpg', 'contentType': 'image/jpeg', 'sizeBytes': 4, 'isImage': true}));
      return FakeReply(201, {'attachmentId': id, 'uploadUrl': 'https://kho.test/put/$id', 'expiresInSeconds': 600});
    });
  }
}

void main() {
  connectTestSetUpAll();

  Future<({PersonalSpaceController controller, FakeConnectServer server, FakeSocial social})> pumpShell(
    WidgetTester tester, {
    bool social = true,
    double height = 900,
    void Function(FakeConnectServer server)? beforePump,
  }) async {
    final backend = await setUpConnectEnv();
    final p = personalTestController(backend);
    p.server.reply('POST /api/connect/v1/personal/session', {
      ...personalSessionJson(),
      'settings': {'callsEnabled': false, 'filesAutoDelete': false, 'socialEnabled': social},
    });
    final fake = FakeSocial(p.server);
    beforePump?.call(p.server);
    PersonalContactBook.status = () async => PersonalBookAccess.denied;
    addTearDown(PersonalContactBook.reset);
    await setScreen(tester, width: 360, height: height);
    final auth = TestAuth();
    await auth.addWalletSession(kTestSession);
    await tester.pumpWidget(wrapApp(auth: auth, home: CustomerShell(personal: p.controller)));
    await settle(tester, frames: 12);
    return (controller: p.controller, server: p.server, social: fake);
  }

  testWidgets('thanh dưới: Chat | Danh bạ | Nhật ký | Cài đặt khi máy chủ bật Nhật ký; máy chủ cũ / tắt thì không có', (tester) async {
    await pumpShell(tester);
    final nav = find.byKey(const Key('customerNav'));
    final labels = ['Chat', 'Danh bạ', 'Nhật ký', 'Cài đặt'];
    final xs = [for (final l in labels) tester.getCenter(find.descendant(of: nav, matching: find.text(l))).dx];
    for (var i = 1; i < xs.length; i++) {
      expect(xs[i], greaterThan(xs[i - 1]), reason: labels[i]);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('Nhật ký tắt (socialEnabled vắng / false): không có tab', (tester) async {
    await pumpShell(tester, social: false);
    expect(find.byKey(const Key('customerTab_feed')), findsNothing);
    expect(find.byKey(const Key('customerTab_settings')), findsOneWidget);
  });

  testWidgets('tab Nhật ký: bảng tin qua personal/social/feed (thẻ cá nhân), không ghim / báo cáo, dòng phụ "Bạn bè"', (tester) async {
    final s = await pumpShell(tester);
    await tester.tap(find.byKey(const Key('customerTab_feed')));
    await settle(tester, frames: 10);
    expect(find.byKey(const Key('socialComposerCard')), findsOneWidget);
    expect(find.text('Cuối tuần đi Đà Lạt nè'), findsOneWidget);
    expect(find.textContaining('Bạn bè'), findsWidgets, reason: 'quyền xem của bài');
    final feed = s.server.requests.lastWhere((r) => r.path == '$_p/feed');
    expect(feed.header('authorization'), 'Bearer cx1.personal');
    expect(s.server.requests.any((r) => r.path.startsWith('/api/social/v1')), isFalse, reason: 'không gọi Mạng nội bộ của nhân viên');

    // Menu ⋯ của bài bạn bè: không Ghim, không Báo cáo vi phạm (máy chủ có gửi cờ cũng ẩn).
    await tester.tap(find.byIcon(LucideIcons.ellipsis).first);
    await settle(tester);
    expect(find.text('Ghim bài viết'), findsNothing);
    expect(find.text('Báo cáo vi phạm'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('đăng bài: chọn "Chỉ mình tôi", kèm ảnh (uploads → PUT kho → complete), gửi visibility private + attachmentIds', (tester) async {
    final s = await pumpShell(tester);
    final dir = Directory.systemTemp.createTempSync('nhat-ky');
    addTearDown(() => dir.deleteSync(recursive: true));
    final img = File('${dir.path}/anh.jpg')..writeAsBytesSync([1, 2, 3, 4]);
    SocialCreatePostSheet.pickMedia = ({required bool video}) async => [XFile(img.path, name: 'anh.jpg', mimeType: 'image/jpeg')];
    addTearDown(() => SocialCreatePostSheet.pickMedia = ({required bool video}) async => const []);

    await tester.tap(find.byKey(const Key('customerTab_feed')));
    await settle(tester, frames: 10);
    await tester.tap(find.byKey(const Key('socialComposeOpen')));
    await settle(tester, frames: 8);
    expect(find.byKey(const Key('socialAudience_company')), findsOneWidget);
    expect(find.text('Thông báo'), findsNothing, reason: 'không có loại bài Thông báo');
    expect(find.text('Chuyên mục'), findsNothing);
    await tester.tap(find.byKey(const Key('socialAudience_private')));
    await tester.enterText(find.byKey(const Key('socialComposeBody')), 'Ghi chú riêng');
    await settle(tester);
    // Màu nhấn theo vỏ khách (không xanh của Mạng nội bộ).
    final submit = tester.widget<FilledButton>(find.byKey(const Key('socialComposeSubmit')));
    expect(submit.style!.backgroundColor!.resolve(const {}), Cx.accent);
    final chip = tester.widget<ChoiceChip>(find.byKey(const Key('socialAudience_private')));
    expect(chip.selectedColor, Cx.tileBg);
    // Đọc tệp thật: chạy ngoài đồng hồ giả của test.
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const Key('socialComposeImage')));
      for (var i = 0; i < 20 && !s.server.requests.any((r) => r.path.endsWith('/complete')); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
    });
    await settle(tester, frames: 10);
    await tester.tap(find.byKey(const Key('socialComposeSubmit')));
    await settle(tester, frames: 10);

    final put = s.server.requests.where((r) => r.method == 'PUT' && r.path.startsWith('/put/'));
    expect(put, isNotEmpty, reason: 'PUT thẳng lên URL ký sẵn');
    final create = s.server.requests.lastWhere((r) => r.method == 'POST' && r.path == '$_p/posts');
    final body = create.body as Map;
    expect(body['visibility'], 'private');
    expect(body['attachmentIds'], isNotEmpty);
    expect(body.containsKey('topicIds'), isFalse);
    expect(find.text('Ghi chú riêng'), findsOneWidget, reason: 'bài mới lên đầu bảng tin');
    expect(find.textContaining('Chỉ mình tôi'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('bình luận: mở bảng bình luận, gửi bình luận mới qua personal/social/posts/:id/comments', (tester) async {
    final s = await pumpShell(tester, height: 1200);
    await tester.tap(find.byKey(const Key('customerTab_feed')));
    await settle(tester, frames: 10);
    await tester.tap(find.text('Bình luận').first);
    await settle(tester, frames: 10);
    expect(find.byType(SocialCommentsSheet), findsOneWidget);
    expect(find.textContaining('Đẹp quá', findRichText: true), findsOneWidget);
    expect((tester.widget<Container>(find.byKey(const Key('socialCommentSend'))).decoration! as BoxDecoration).color, Cx.accent, reason: 'nút gửi theo màu vỏ khách');
    await tester.enterText(find.descendant(of: find.byType(SocialCommentsSheet), matching: find.byType(TextField)).last, 'Cho đi với');
    await tester.tap(find.byIcon(LucideIcons.send));
    await settle(tester, frames: 10);
    expect(s.server.requests.any((r) => r.method == 'POST' && r.path == '$_p/posts/sp-lan/comments'), isTrue);
    expect(find.textContaining('Cho đi với', findRichText: true), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Danh bạ › ⋯ của một bạn › "Xem nhật ký": bảng tin authorId của người đó', (tester) async {
    final s = await pumpShell(tester);
    await tester.tap(find.byKey(const Key('customerTab_contacts')));
    await settle(tester, frames: 10);
    await tester.tap(find.byKey(const Key('contactMenu_pa-lan')));
    await settle(tester);
    await tester.tap(find.byKey(const Key('contactMenuDiary')));
    await settle(tester, frames: 10);
    expect(s.server.requests.any((r) => r.path == '$_p/feed' && r.uri.queryParameters['authorId'] == 'pa-lan'), isTrue);
    expect(find.text('Cuối tuần đi Đà Lạt nè'), findsOneWidget);
    expect(find.byKey(const Key('socialComposerCard')), findsNothing, reason: 'trang của người khác không có ô đăng bài');
    expect(tester.takeException(), isNull);
  });

  testWidgets('thông báo đẩy connect.social: mở trang bài, có commentId thì mở luôn bình luận', (tester) async {
    await pumpShell(tester);
    final link = ConnectLink.fromPushData({'type': 'connect.social', 'module': 'connect', 'tenantCode': 'ca-nhan', 'postId': 'sp-lan', 'commentId': 'sc-1', 'targetId': 'sp-lan'});
    expect(link?.isSocialPost, isTrue);
    expect(link?.socialCommentId, 'sc-1');
    ConnectLinkInbox.pending.value = link;
    await settle(tester, frames: 14);
    expect(find.byType(SocialPostScreen), findsOneWidget);
    expect(find.byType(SocialCommentsSheet), findsOneWidget);
    expect(find.textContaining('Đẹp quá', findRichText: true), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('liên kết /ca-nhan/nhat-ky/<bài>/binh-luan/<bình luận> và lỗi social_disabled / social_unavailable', () {
    final l = ConnectLink.tryParse('savinaerp://connect/ca-nhan/nhat-ky/sp-1/binh-luan/sc-9');
    expect(l?.socialPostId, 'sp-1');
    expect(l?.socialCommentId, 'sc-9');
    expect(l?.toWebLink(), endsWith('/ca-nhan/nhat-ky/sp-1/binh-luan/sc-9'));
    expect(ConnectLink.fromPushData({'type': 'connect.social'}), isNull, reason: 'thiếu postId');
  });

  testWidgets('máy chủ trả 403 social_disabled: ẩn tab Nhật ký; 503 social_unavailable: báo tạm thời, không đăng xuất', (tester) async {
    final s = await pumpShell(
      tester,
      beforePump: (server) => server.reply('GET $_p/feed', {'statusCode': 503, 'code': 'social_unavailable', 'message': 'Chưa nối được.'}, status: 503),
    );
    await tester.tap(find.byKey(const Key('customerTab_feed')));
    await settle(tester, frames: 10);
    expect(find.text('Nhật ký tạm thời chưa dùng được'), findsOneWidget);
    expect(find.byKey(const Key('customerNav')), findsOneWidget, reason: 'vẫn trong vỏ khách');

    s.server.reply('GET $_p/feed', {'statusCode': 403, 'code': 'social_disabled', 'message': 'Đã tắt.'}, status: 403);
    await tester.tap(find.byKey(const Key('socialFeedRetry')));
    await settle(tester, frames: 10);
    expect(find.byKey(const Key('customerTab_feed')), findsNothing, reason: 'Super admin tắt: ẩn tab');
    expect(find.byKey(const Key('convSearch')), findsOneWidget, reason: 'về Chat');
    expect(tester.takeException(), isNull);
  });

  for (final scale in [1.0, 1.3]) {
    testWidgets('320px chữ ${scale}x: bảng tin, ô soạn, bình luận không tràn', (tester) async {
      await pumpShell(tester);
      await setScreen(tester, width: 320, height: 720);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      await tester.tap(find.byKey(const Key('customerTab_feed')));
      await settle(tester, frames: 10);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byKey(const Key('socialComposeOpen')));
      await settle(tester, frames: 8);
      expect(find.byKey(const Key('socialAudience_private')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byKey(const Key('socialComposeClose')));
      await settle(tester, frames: 8);
      await tester.tap(find.text('Bình luận').first);
      await settle(tester, frames: 10);
      expect(tester.takeException(), isNull);
    });
  }
}
