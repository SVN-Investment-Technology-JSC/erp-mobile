import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/chat/data/models/chat_models.dart';
import 'package:power_quality_analysis/features/connect/data/connect_chat_mapper.dart';
import 'package:power_quality_analysis/features/connect/data/account/connect_settings_api.dart';
import 'package:power_quality_analysis/features/connect/data/api/connect_parsers.dart';
import 'package:power_quality_analysis/features/connect/data/mock/mock_connect_backend.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_models.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_partner.dart';
import 'package:power_quality_analysis/features/connect/personal/data/personal_contact_sync.dart';
import 'package:power_quality_analysis/features/connect/personal/data/personal_space_controller.dart';
import 'package:power_quality_analysis/features/connect/personal/domain/personal_models.dart';
import 'package:power_quality_analysis/features/connect/personal/presentation/personal_profile.dart';
import 'package:power_quality_analysis/features/connect/presentation/settings/customer_profile_page.dart';
import 'package:power_quality_analysis/features/connect/presentation/shell/customer_shell.dart';
import 'package:power_quality_analysis/features/social/presentation/screens/social_post_screen.dart';

import 'connect_test_support.dart';
import 'fake_connect_server.dart';
import 'personal_social_support.dart';
import 'personal_test_support.dart';

const _p = '/api/connect/v1/personal';

/// Ảnh JPG nhỏ (đủ đầu tệp để nhận diện kiểu).
final Uint8List _jpeg = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 1, 2, 3, 4]);

void main() {
  connectTestSetUpAll();

  Future<({PersonalSpaceController controller, FakeConnectServer server, FakeSocial social, MockConnectBackend backend})> pumpShell(
    WidgetTester tester, {
    double width = 360,
    double height = 1000,
  }) async {
    final backend = await setUpConnectEnv();
    final p = personalTestController(backend);
    p.server.reply('POST $_p/session', {
      ...personalSessionJson(),
      'settings': {'callsEnabled': false, 'filesAutoDelete': false, 'socialEnabled': true},
    });
    final fake = FakeSocial(p.server);
    PersonalContactBook.status = () async => PersonalBookAccess.denied;
    addTearDown(PersonalContactBook.reset);
    await setScreen(tester, width: width, height: height);
    final auth = TestAuth();
    await auth.addWalletSession(kTestSession);
    await tester.pumpWidget(wrapApp(auth: auth, home: CustomerShell(personal: p.controller)));
    await settle(tester, frames: 12);
    return (controller: p.controller, server: p.server, social: fake, backend: backend);
  }

  Future<void> openProfileFromContacts(WidgetTester tester, String id) async {
    await tester.tap(find.byKey(const Key('customerTab_contacts')));
    await settle(tester, frames: 10);
    await tester.tap(find.byKey(Key('contactMenu_$id')));
    await settle(tester);
    await tester.tap(find.byKey(const Key('contactMenuDiary')));
    await settle(tester, frames: 12);
  }

  group('hợp đồng', () {
    test('PersonalProfile: quan hệ, ảnh bìa kèm v=, người lạ không bio / ảnh bìa', () {
      final p = PersonalProfile.tryParse({
        'id': 'pa-lan',
        'displayName': 'Lan',
        'relation': 'friend',
        'conversationId': 'pc-lan',
        'bio': 'Xin chào',
        'coverUrl': 'https://kho.test/bia.jpg?sig=1',
        'coverVersion': 3,
      })!;
      expect(p.relation, PersonalProfileRelation.friend);
      expect(p.coverSrc, 'https://kho.test/bia.jpg?sig=1&v=3');
      final s = PersonalProfile.tryParse({'id': 'pa-x', 'displayName': 'X', 'relation': 'weird'})!;
      expect(s.relation, PersonalProfileRelation.none, reason: 'giá trị lạ = người lạ');
      expect(s.coverSrc, isNull);
      expect(PersonalProfile.tryParse({'displayName': 'thiếu id'}), isNull);
    });

    test('tin social_post: parser giữ socialPost, mapper ra kind social_post; thẻ bị giới hạn bỏ đoạn trích', () {
      final m = parseMessage({
        'id': 'm1',
        'conversationId': 'pc-lan',
        'senderId': 'pa-me',
        'kind': 'social_post',
        'body': 'Bài viết của Lan',
        'createdAt': '2027-01-02T01:00:00Z',
        'socialPost': {'postId': 'sp-1', 'authorId': 'pa-lan', 'authorName': 'Lan', 'excerpt': 'bí mật', 'restricted': true, 'hasMedia': true, 'createdAt': '2027-01-01T00:00:00Z'},
      });
      expect(m.socialPost?['postId'], 'sp-1');
      final chat = connectMessageToChat(m);
      expect(chat.kind, kChatSocialPostKind);
      final card = ConnectSocialPostCard.tryParse(chat.socialPost)!;
      expect(card.restricted, isTrue);
      expect(card.excerpt, isNull, reason: 'bị giới hạn: không hiện đoạn trích');
      expect(card.hasMedia, isTrue);
      expect(card.title, 'Bài viết của Lan');
      expect(socialPostCardTitle('  '), 'Bài viết của một người bạn');
    });

    test('cầu nối nhân viên cho qua trang cá nhân / ảnh bìa / chia sẻ bài (chỉ vùng Cá nhân)', () {
      for (final path in ['personal/profile', 'personal/profile/cover', 'personal/profiles/me', 'personal/profiles/pa-lan', 'personal/share-post']) {
        expect(connectPartnerRouteAllowed(path, tenantCode: 'ca-nhan'), isTrue, reason: path);
        expect(connectPartnerRouteAllowed(path, tenantCode: 'demo'), isFalse, reason: 'doanh nghiệp: $path');
      }
      expect(connectPartnerRouteAllowed('personal/profiles/a/b', tenantCode: 'ca-nhan'), isFalse);
    });

    test('kiểu ảnh bìa theo nội dung: JPG / PNG / WebP', () {
      expect(personalImageType(_jpeg), 'image/jpeg');
      expect(personalImageType([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]), 'image/png');
      expect(personalImageType([0x52, 0x49, 0x46, 0x46, 0, 0, 0, 0, 0x57, 0x45, 0x42, 0x50]), 'image/webp');
      expect(personalImageType([1, 2, 3]), isNull);
    });
  });

  testWidgets('Danh bạ › "Xem nhật ký" mở trang cá nhân của bạn: ảnh bìa, tên, giới thiệu, Nhắn tin; bài của người đó, không ô đăng', (tester) async {
    final s = await pumpShell(tester);
    await openProfileFromContacts(tester, 'pa-lan');
    expect(find.byKey(const Key('personalProfile')), findsOneWidget);
    expect(s.server.requests.any((r) => r.method == 'GET' && r.path == '$_p/profiles/pa-lan'), isTrue);
    expect(find.byKey(const Key('profileCover')), findsOneWidget, reason: 'bạn bè thấy ảnh bìa');
    expect(tester.widget<Text>(find.byKey(const Key('profileName'))).data, 'Trần Thị Lan');
    expect(find.text('Sống chậm lại một chút'), findsOneWidget);
    expect(find.byKey(const Key('profileMessage')), findsOneWidget);
    expect(find.byKey(const Key('profileAddFriend')), findsNothing);
    expect(find.byKey(const Key('profileEditBio')), findsNothing);
    expect(find.byKey(const Key('profileCoverChange')), findsNothing, reason: 'trang người khác không đổi ảnh bìa');
    expect(s.server.requests.any((r) => r.path == '$kSocialPath/feed' && r.uri.queryParameters['authorId'] == 'pa-lan'), isTrue);
    expect(find.text('Cuối tuần đi Đà Lạt nè'), findsOneWidget);
    expect(find.byKey(const Key('socialComposerCard')), findsNothing);

    // Nhắn tin: chat 1-1 đã có (conversationId) → mở thẳng khung chat.
    await tester.tap(find.byKey(const Key('profileMessage')));
    await settle(tester, frames: 12);
    expect(find.byKey(const Key('chatThreadHeader')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('người lạ: chỉ tên + ảnh, Nhắn tin + Kết bạn → POST friends/requests {accountId} → Huỷ lời mời', (tester) async {
    final s = await pumpShell(tester);
    await tester.tap(find.byKey(const Key('customerTab_feed')));
    await settle(tester, frames: 10);
    // Bài của người lạ hiện trong bảng tin (bình luận ở bài bạn chung): bấm tên mở trang của họ.
    s.social.posts.add({...s.social.posts.first, 'id': 'sp-la', 'author': socialUser('pa-la', 'Ngô Minh Khoa'), 'bodyHtml': '<p>Chào cả nhà</p>'});
    await tester.drag(find.byKey(const Key('socialFeedList')), const Offset(0, 300));
    await settle(tester, frames: 12);
    await tester.tap(find.byKey(const Key('socialAuthorName_sp-la')));
    await settle(tester, frames: 12);
    expect(find.byKey(const Key('personalProfile')), findsOneWidget);
    expect(find.byKey(const Key('profileCoverDefault')), findsOneWidget, reason: 'người lạ: ảnh bìa mặc định');
    expect(find.byKey(const Key('profileBio')), findsNothing);
    expect(find.byKey(const Key('profileMessage')), findsOneWidget);
    await tester.tap(find.byKey(const Key('profileAddFriend')));
    await settle(tester, frames: 8);
    final req = s.server.requests.lastWhere((r) => r.method == 'POST' && r.path == '$_p/friends/requests');
    expect((req.body as Map)['accountId'], 'pa-la');
    expect(find.byKey(const Key('profileCancelRequest')), findsOneWidget);
    expect(find.byKey(const Key('profileAddFriend')), findsNothing);
    await tester.tap(find.byKey(const Key('profileCancelRequest')));
    await settle(tester, frames: 8);
    expect(s.server.requests.any((r) => r.method == 'DELETE' && r.path == '$_p/friends/requests/rq-new'), isTrue);
    expect(find.byKey(const Key('profileAddFriend')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('họ mời mình: Từ chối / Đồng ý trên trang; Đồng ý → POST accept', (tester) async {
    final s = await pumpShell(tester);
    final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
    unawaited(openPersonalProfile(nav.context, s.controller, 'pa-old', name: 'Bạn Cũ'));
    await settle(tester, frames: 12);
    expect(find.byKey(const Key('profileDecline')), findsOneWidget);
    await tester.tap(find.byKey(const Key('profileAccept')));
    await settle(tester, frames: 10);
    expect(s.server.requests.any((r) => r.method == 'POST' && r.path == '$_p/friends/requests/rq-1/accept'), isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('trang của mình (Cài đặt › Trang cá nhân): sửa giới thiệu (PATCH bio), ô đăng bài; ảnh bìa có ô "Đăng lên Nhật ký"', (tester) async {
    final s = await pumpShell(tester, height: 1100);
    PersonalProfileScreen.pickCover = (context, {required camera}) async => (bytes: _jpeg, name: 'bia.jpg', type: 'image/jpeg');
    addTearDown(() => PersonalProfileScreen.pickCover = (context, {required camera}) async => null);
    await tester.tap(find.byKey(const Key('customerTab_settings')));
    await settle(tester, frames: 10);
    await tester.tap(find.byKey(const Key('cxSet_myProfile')));
    await settle(tester, frames: 12);
    expect(s.server.requests.any((r) => r.path == '$_p/profiles/me'), isTrue);
    expect(find.byKey(const Key('socialComposerCard')), findsOneWidget, reason: 'trang của mình có ô đăng bài');
    expect(find.text('Thích đi phượt'), findsOneWidget);

    await tester.tap(find.byKey(const Key('profileEditBio')));
    await settle(tester);
    await tester.enterText(find.byKey(const Key('profileBioField')), '  Đi   đâu cũng được  ');
    await tester.tap(find.byKey(const Key('profileBioSave')));
    await settle(tester, frames: 8);
    final patch = s.server.requests.lastWhere((r) => r.method == 'PATCH' && r.path == '$_p/profile');
    expect((patch.body as Map)['bio'], 'Đi đâu cũng được', reason: 'gộp khoảng trắng');
    expect(find.text('Đi đâu cũng được'), findsOneWidget);

    // Ảnh bìa: ô "Đăng lên Nhật ký" mặc định bật; tắt đi → gửi postToFeed=false.
    await tester.tap(find.byKey(const Key('profileCoverChange')));
    await settle(tester);
    final toggle = tester.widget<SwitchListTile>(find.byKey(const Key('photoPostToFeed')));
    expect(toggle.value, isTrue);
    expect(find.byKey(const Key('cxPhotoRemove')), findsNothing, reason: 'chưa có ảnh bìa thì không có Xoá');
    await tester.tap(find.byKey(const Key('photoPostToFeed')));
    await settle(tester);
    await tester.tap(find.byKey(const Key('cxPhotoLibrary')));
    await settle(tester, frames: 10);
    final up = s.server.requests.lastWhere((r) => r.method == 'POST' && r.path == '$_p/profile/cover');
    final form = utf8.decode((up.body as List).cast<int>(), allowMalformed: true);
    expect(form, contains('name="postToFeed"'));
    expect(RegExp(r'name="postToFeed"\r\n\r\nfalse').hasMatch(form), isTrue);
    expect(form, contains('name="file"; filename="bia.jpg"'));
    expect(find.byKey(const Key('profileCover')), findsOneWidget, reason: 'ảnh bìa mới');

    // Có ảnh bìa: Xoá ảnh bìa → DELETE.
    await tester.tap(find.byKey(const Key('profileCoverChange')));
    await settle(tester);
    await tester.tap(find.byKey(const Key('cxPhotoRemove')));
    await settle(tester, frames: 8);
    expect(s.server.requests.any((r) => r.method == 'DELETE' && r.path == '$_p/profile/cover'), isTrue);
    expect(find.byKey(const Key('profileCoverDefault')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('ảnh bìa: mặc định bật "Đăng lên Nhật ký" → postToFeed=true', (tester) async {
    final s = await pumpShell(tester);
    PersonalProfileScreen.pickCover = (context, {required camera}) async => (bytes: _jpeg, name: 'bia.jpg', type: 'image/jpeg');
    addTearDown(() => PersonalProfileScreen.pickCover = (context, {required camera}) async => null);
    final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
    unawaited(openPersonalProfile(nav.context, s.controller, 'me'));
    await settle(tester, frames: 12);
    await tester.tap(find.byKey(const Key('profileCoverChange')));
    await settle(tester);
    await tester.tap(find.byKey(const Key('cxPhotoCamera')));
    await settle(tester, frames: 10);
    final up = s.server.requests.lastWhere((r) => r.method == 'POST' && r.path == '$_p/profile/cover');
    expect(RegExp(r'name="postToFeed"\r\n\r\ntrue').hasMatch(utf8.decode((up.body as List).cast<int>(), allowMalformed: true)), isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('trang của mình: bấm ảnh đại diện → bảng có ô "Đăng lên Nhật ký" → tắt → uploadAvatar(postToFeed: false)', (tester) async {
    final s = await pumpShell(tester);
    final settings = MockConnectSettingsApi();
    ConnectSettingsApis.debugOverride = settings;
    addTearDown(() => ConnectSettingsApis.debugOverride = null);
    final pick = CustomerProfilePage.pickPhoto;
    final crop = CustomerProfilePage.cropPhoto;
    CustomerProfilePage.pickPhoto = (_, {required camera}) async => _jpeg;
    CustomerProfilePage.cropPhoto = (_, src) async => src;
    addTearDown(() {
      CustomerProfilePage.pickPhoto = pick;
      CustomerProfilePage.cropPhoto = crop;
    });
    final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
    unawaited(openPersonalProfile(nav.context, s.controller, 'me'));
    await settle(tester, frames: 12);
    await tester.tap(find.byKey(const Key('profileAvatar')));
    await settle(tester);
    expect(tester.widget<SwitchListTile>(find.byKey(const Key('photoPostToFeed'))).value, isTrue);
    await tester.tap(find.byKey(const Key('photoPostToFeed')));
    await settle(tester);
    await tester.tap(find.byKey(const Key('cxPhotoLibrary')));
    await settle(tester, frames: 10);
    expect(settings.calls, contains('uploadAvatar'));
    expect(settings.lastAvatarPostToFeed, isFalse);
    expect(s.server.requests.where((r) => r.path == '$_p/profiles/me').length, greaterThanOrEqualTo(2), reason: 'đọc lại trang sau khi đổi ảnh');
    expect(tester.takeException(), isNull);
  });

  testWidgets('menu bài › Chia sẻ → chọn chat → POST share-post {postId, conversationId} → "Đã chia sẻ"', (tester) async {
    final s = await pumpShell(tester);
    await tester.tap(find.byKey(const Key('customerTab_feed')));
    await settle(tester, frames: 10);
    await tester.tap(find.byKey(const Key('socialPostMenuButton_sp-lan')));
    await settle(tester);
    await tester.tap(find.byKey(const Key('socialPostMenu_share')));
    await settle(tester, frames: 10);
    expect(find.byKey(const Key('shareSheet')), findsOneWidget);
    expect(find.byKey(const Key('share_pc-lan')), findsOneWidget);
    expect(find.byKey(const Key('share_pg-lop')), findsOneWidget, reason: 'nhóm cá nhân cũng chia sẻ được');
    await tester.enterText(find.byKey(const Key('shareSearch')), 'lop');
    await settle(tester);
    expect(find.byKey(const Key('share_pc-lan')), findsNothing, reason: 'tìm không dấu');
    await tester.tap(find.byKey(const Key('share_pg-lop')));
    await settle(tester, frames: 10);
    final share = s.server.requests.lastWhere((r) => r.method == 'POST' && r.path == '$_p/share-post');
    expect((share.body as Map)['postId'], 'sp-lan');
    expect((share.body as Map)['conversationId'], 'pg-lop');
    expect(find.byKey(const Key('shareSheet')), findsNothing);
    expect(find.text('Đã chia sẻ'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('thẻ bài được chia sẻ trong chat: tên + đoạn trích; bị giới hạn → "Bài viết của <tên>"; bấm mở bài, 404 → "Bài viết không còn xem được"', (tester) async {
    final s = await pumpShell(tester);
    final t = s.backend.tenant('ca-nhan');
    final at = DateTime.now().toUtc();
    t.messages['pc-lan']!.addAll([
      ConnectMessage(
        id: 'pm-share-1',
        conversationId: 'pc-lan',
        senderId: 'pa-lan',
        body: 'Bài viết của Trần Thị Lan',
        createdAt: at,
        socialPost: const {'postId': 'sp-lan', 'authorId': 'pa-lan', 'authorName': 'Trần Thị Lan', 'excerpt': 'Cuối tuần đi Đà Lạt nè', 'restricted': false, 'hasMedia': true},
      ),
      ConnectMessage(
        id: 'pm-share-2',
        conversationId: 'pc-lan',
        senderId: 'pa-lan',
        body: 'Bài viết của Lê Tuấn',
        createdAt: at.add(const Duration(seconds: 1)),
        socialPost: const {'postId': 'sp-da-xoa', 'authorId': 'pa-tuan', 'authorName': 'Lê Tuấn', 'excerpt': null, 'restricted': true, 'hasMedia': false},
      ),
    ]);
    await tester.tap(find.byKey(const Key('thread_ca-nhan/pc-lan')));
    await settle(tester, frames: 12);
    expect(find.byKey(const Key('sharedPost-pm-share-1')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('sharedPost-pm-share-1')), matching: find.text('Cuối tuần đi Đà Lạt nè')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('sharedPost-pm-share-2')), matching: find.text('Bài viết của Lê Tuấn')), findsOneWidget);

    await tester.tap(find.descendant(of: find.byKey(const Key('sharedPost-pm-share-1')), matching: find.byKey(const Key('sharedPostOpen'))));
    await settle(tester, frames: 12);
    expect(find.byType(SocialPostScreen), findsOneWidget);
    expect(s.server.requests.any((r) => r.method == 'GET' && r.path == '$kSocialPath/posts/sp-lan'), isTrue);
    expect(find.text('Cuối tuần đi Đà Lạt nè'), findsWidgets);
    await tester.pageBack();
    await settle(tester, frames: 10);

    await tester.tap(find.descendant(of: find.byKey(const Key('sharedPost-pm-share-2')), matching: find.byKey(const Key('sharedPostOpen'))));
    await settle(tester, frames: 12);
    expect(find.text('Bài viết không còn xem được'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('màn Tuỳ chọn chat 1-1 người quen: "Trang cá nhân" mở trang của người đó', (tester) async {
    final s = await pumpShell(tester, height: 1400);
    await tester.tap(find.byKey(const Key('thread_ca-nhan/pc-lan')));
    await settle(tester, frames: 12);
    await tester.tap(find.byKey(const Key('chatThreadHeader')));
    await settle(tester, frames: 12);
    await tester.tap(find.byKey(const Key('quickProfile')));
    await settle(tester, frames: 12);
    expect(find.byKey(const Key('personalProfile')), findsOneWidget);
    expect(s.server.requests.any((r) => r.path == '$_p/profiles/pa-lan'), isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tin chia sẻ bài: không có Sửa / Chuyển tiếp / Sao chép trong menu nhấn giữ', (tester) async {
    final s = await pumpShell(tester);
    s.backend.tenant('ca-nhan').messages['pc-lan']!.add(
      ConnectMessage(
        id: 'pm-share-me',
        conversationId: 'pc-lan',
        senderId: 'pa-me',
        body: 'Bài viết của Trần Thị Lan',
        createdAt: DateTime.now().toUtc(),
        socialPost: const {'postId': 'sp-lan', 'authorId': 'pa-lan', 'authorName': 'Trần Thị Lan', 'excerpt': 'Cuối tuần đi Đà Lạt nè'},
      ),
    );
    await tester.tap(find.byKey(const Key('thread_ca-nhan/pc-lan')));
    await settle(tester, frames: 12);
    await tester.longPress(find.byKey(const Key('sharedPost-pm-share-me')));
    await settle(tester, frames: 8);
    expect(find.text('Sửa tin'), findsNothing);
    expect(find.text('Chuyển tiếp'), findsNothing);
    expect(find.text('Sao chép'), findsNothing);
    expect(find.text('Thu hồi'), findsOneWidget, reason: 'thu hồi như tin thường');
    expect(tester.takeException(), isNull);
  });

  for (final w in [320.0, 480.0]) {
    for (final scale in [1.0, 1.3]) {
      testWidgets('${w.toInt()}px chữ ${scale}x: trang của mình / bạn / người lạ, bảng chia sẻ không tràn', (tester) async {
        final s = await pumpShell(tester, width: w, height: 760);
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearAllTestValues);
        final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
        for (final id in ['me', 'pa-lan', 'pa-la', 'pa-old', 'pa-tuan']) {
          unawaited(openPersonalProfile(nav.context, s.controller, id));
          await settle(tester, frames: 12);
          expect(tester.takeException(), isNull, reason: id);
          nav.pop();
          await settle(tester, frames: 6);
        }
      });
    }
  }
}
