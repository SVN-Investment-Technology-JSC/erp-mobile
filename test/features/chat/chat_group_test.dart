import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/chat/data/models/chat_group_models.dart';
import 'package:power_quality_analysis/features/chat/data/models/chat_models.dart';
import 'package:power_quality_analysis/features/chat/data/services/chat_group_service.dart';
import 'package:power_quality_analysis/features/chat/domain/chat_group_logic.dart';
import 'package:power_quality_analysis/features/chat/presentation/providers/chat_provider.dart';
import 'package:power_quality_analysis/features/notifications/data/services/notification_target.dart';
import 'package:power_quality_analysis/features/chat/presentation/widgets/components/chat_info_kit.dart';
import 'package:power_quality_analysis/features/chat/presentation/widgets/sheets/group_info_sheet.dart';
import 'package:power_quality_analysis/features/chat/presentation/widgets/sheets/group_manage_screen.dart';
import 'package:provider/provider.dart';

class _Req {
  final String method;
  final String path;
  final dynamic body;
  _Req(this.method, this.path, this.body);
}

/// Máy chủ giả: trả theo `routes` (khoá `METHOD path`), ghi lại mọi lệnh gọi.
class _FakeAdapter implements HttpClientAdapter {
  final requests = <_Req>[];
  final Map<String, (int, Object?)> routes;
  _FakeAdapter(this.routes);

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    requests.add(_Req(options.method, options.path, options.data));
    final hit = routes['${options.method} ${options.path}'];
    final (status, data) = hit ?? (404, {'message': 'Không tìm thấy'});
    return ResponseBody.fromString(
      jsonEncode(data),
      status,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

ChatGroupService _service(_FakeAdapter adapter) {
  final dio = Dio(BaseOptions(baseUrl: 'http://x.invalid', validateStatus: (s) => s != null && s >= 200 && s < 300))
    ..httpClientAdapter = adapter;
  return ChatGroupService.withDio(dio);
}

class _FakeChat extends ChatProvider {
  @override
  void init() {}
  @override
  Future<void> loadPeople({bool force = false}) async {}
  @override
  Future<void> loadPresence({bool silent = false}) async {}
  @override
  Future<void> loadConversations({bool silent = false}) async {}
}

const _root = '/api/platform/v1/chat/conversations';

Map<String, dynamic> _info({
  String myRole = 'owner',
  Map<String, dynamic>? settings,
  String? token,
  List<Map<String, dynamic>> requests = const [],
}) => {
  'settings': settings ?? {'membersEditInfo': true, 'membersPin': true, 'membersPost': true, 'joinApproval': false},
  'members': [
    {'userId': 'me', 'role': myRole, 'joinedAt': '2026-12-01T00:00:00Z'},
    {'userId': 'u2', 'role': 'deputy', 'joinedAt': '2026-12-01T00:00:00Z'},
    {'userId': 'u3', 'role': 'member', 'joinedAt': '2026-12-01T00:00:00Z'},
  ],
  'inviteToken': token,
  'joinRequests': requests,
};

Map<String, dynamic> _conv({String kind = 'group', String myRole = 'owner', bool muted = false, bool companyWide = false, bool canManage = false}) => {
  'id': 'c1',
  if (companyWide) 'companyWide': true,
  if (canManage) 'canManage': true,
  'kind': kind,
  'title': 'Nhóm thử',
  'peerUserId': kind == 'direct' ? 'u2' : null,
  'memberIds': ['me', 'u2', 'u3'],
  'memberCount': 3,
  'myRole': myRole,
  'muted': muted,
  'createdAt': '2026-12-01T00:00:00Z',
};

void main() {
  group('Mô hình quản lý nhóm', () {
    test('ChatGroupInfo đọc vai trò, thiết lập, link mời, yêu cầu chờ duyệt', () {
      final info = ChatGroupInfo.fromJson(
        _info(
          token: 'abcdefghijklmnop1234',
          settings: {'membersEditInfo': false, 'joinApproval': true},
          requests: [
            {'userId': 'u9', 'requestedBy': 'u3', 'requestedAt': '2026-12-02T00:00:00Z'},
          ],
        ),
      );
      expect(info.roleOf('ME'), 'owner');
      expect(info.roleOf('u2'), 'deputy');
      expect(info.roleOf('khong-co'), 'member');
      expect(info.settings.membersEditInfo, isFalse);
      expect(info.settings.membersPost, isTrue); // thiếu khoá → mặc định
      expect(info.settings.joinApproval, isTrue);
      expect(info.inviteToken, 'abcdefghijklmnop1234');
      expect(info.joinRequests.single.requestedBy, 'u3');
      expect(ChatGroupInfo.fromJson({'inviteToken': null}).inviteToken, isNull);
    });

    test('ChatConversation đọc myRole phó nhóm và groupSettings; máy chủ cũ thì mặc định', () {
      final conv = ChatConversation.fromJson({
        ..._conv(myRole: 'deputy'),
        'groupSettings': {'membersPost': false},
      });
      expect(conv.myRole, 'deputy');
      expect(conv.groupSettings.membersPost, isFalse);
      expect(conv.groupSettings.membersPin, isTrue);
      expect(ChatConversation.fromJson(_conv()).groupSettings.membersPost, isTrue);
    });

    test('ghi chú và bình chọn', () {
      final note = ChatNote.fromJson({'id': 'n1', 'title': '', 'body': 'Dòng đầu\nDòng sau', 'pinned': true});
      expect(note.heading, 'Dòng đầu');
      expect(note.pinned, isTrue);
      final poll = ChatPoll.fromJson({
        'id': 'p1',
        'question': 'Ăn gì?',
        'multiple': true,
        'anonymous': true,
        'closed': false,
        'voterCount': 2,
        'options': [
          {'id': 'o1', 'label': 'Phở', 'voteCount': 2, 'voterIds': [], 'voted': true},
          {'id': 'o2', 'label': 'Bún', 'voteCount': 0, 'voterIds': [], 'voted': false},
        ],
      });
      expect(poll.options, hasLength(2));
      expect(poll.myVotes, {'o1'});
      expect(poll.endsAt, isNull);
    });

    test('tin hệ thống mới khớp web', () {
      String? text(Map<String, dynamic> e) => formatChatSystemEvent(e, 'An', (id) => 'Bình');
      expect(text({'type': 'role.changed', 'userId': 'x', 'role': 'deputy'}), 'An đã bổ nhiệm Bình làm phó nhóm');
      expect(text({'type': 'role.changed', 'userId': 'x', 'role': 'member'}), 'An đã gỡ vai trò phó nhóm của Bình');
      expect(text({'type': 'owner.transferred', 'userId': 'x'}), 'An đã nhường quyền trưởng nhóm cho Bình');
      expect(text({'type': 'member.joined', 'viaLink': true}), 'An đã tham gia nhóm bằng liên kết');
      expect(text({'type': 'member.joined'}), 'An đã tham gia nhóm');
      expect(text({'type': 'note.created', 'title': 'Lịch họp'}), 'An đã tạo ghi chú "Lịch họp"');
      expect(text({'type': 'poll.created', 'question': 'Ăn gì?'}), 'An đã tạo bình chọn "Ăn gì?"');
    });

    test('liên kết mời', () {
      expect(chatInviteTokenFromLink('/dashboard#chat/join/abcdefghijklmnop1234'), 'abcdefghijklmnop1234');
      expect(chatInviteTokenFromLink('https://erp.svndts.com/dashboard#chat/join/AbC_def-ghijklmnop12'), 'AbC_def-ghijklmnop12');
      expect(chatInviteTokenFromLink('/dashboard#chat/c1'), isNull);
      expect(chatInviteTokenFromLink('/dashboard#chat/join/ngan'), isNull);
      expect(chatInviteLink('abc'), '/dashboard#chat/join/abc');
      // Liên kết mời không bị nhầm là hội thoại có mã "join".
      expect(NotificationTargetResolver.extractCoreChatId('/dashboard#chat/join/abcdefghijklmnop1234'), isNull);
      expect(NotificationTargetResolver.extractCoreChatId('/dashboard#chat/c1'), 'c1');
    });
  });

  group('Nhóm chung toàn công ty (companyWide)', () {
    test('đọc companyWide; cuộc company cũ và nhóm chung đều là cuộc chung, nhóm thường thì không', () {
      final company = ChatConversation.fromJson(_conv(companyWide: true));
      expect(company.kind, 'group');
      expect(company.companyWide, isTrue);
      expect(company.isCompanyWide, isTrue);
      expect(company.copyWith().companyWide, isTrue);
      expect(ChatConversation.fromJson(_conv()).isCompanyWide, isFalse);
      expect(ChatConversation.fromJson(_conv(kind: 'company')).isCompanyWide, isTrue);
    });

    test('vai trò hiệu lực: phó nhóm do máy chủ báo ở myRole chỉ áp cho nhóm chung', () {
      expect(chatEffectiveRole(listedRole: 'member', conversationRole: 'deputy', companyWide: true), 'deputy');
      expect(chatEffectiveRole(listedRole: 'member', conversationRole: 'deputy', companyWide: false), 'member');
      expect(chatEffectiveRole(listedRole: 'owner', conversationRole: 'owner', companyWide: true), 'owner');
      expect(chatEffectiveRole(listedRole: null, conversationRole: 'deputy', companyWide: true), 'deputy');
    });

    test('đổi tên/ảnh nhóm chung theo canManage, không theo thiết lập nhóm', () {
      const open = ChatGroupSettings();
      expect(chatMayEditGroupMeta(role: 'member', settings: open, companyWide: true, canManage: false), isFalse);
      expect(chatMayEditGroupMeta(role: 'deputy', settings: open, companyWide: true, canManage: false), isFalse);
      expect(chatMayEditGroupMeta(role: 'member', settings: open, companyWide: true, canManage: true), isTrue);
      expect(chatMayEditGroupMeta(role: 'member', settings: open, companyWide: false, canManage: false), isTrue);
    });
  });

  group('Quyền trong nhóm', () {
    const closed = ChatGroupSettings(membersEditInfo: false, membersPin: false, membersPost: false);
    test('trưởng/phó nhóm luôn được; thành viên theo thiết lập', () {
      for (final role in ['owner', 'deputy']) {
        expect(chatMayEditInfo(role, closed), isTrue);
        expect(chatMayPin(role, closed), isTrue);
        expect(chatMayPost(role, closed), isTrue);
      }
      expect(chatMayEditInfo('member', closed), isFalse);
      expect(chatMayPin('member', closed), isFalse);
      expect(chatMayPost('member', closed), isFalse);
      expect(chatMayPost('member', const ChatGroupSettings()), isTrue);
    });

    test('mời ra khỏi nhóm theo cấp bậc', () {
      expect(chatMayRemove('owner', 'deputy'), isTrue);
      expect(chatMayRemove('owner', 'member'), isTrue);
      expect(chatMayRemove('owner', 'owner'), isFalse);
      expect(chatMayRemove('deputy', 'member'), isTrue);
      expect(chatMayRemove('deputy', 'deputy'), isFalse);
      expect(chatMayRemove('deputy', 'owner'), isFalse);
      expect(chatMayRemove('member', 'member'), isFalse);
      expect(chatMayRemove(null, 'member'), isFalse);
    });

    test('nhãn vai trò và thứ tự', () {
      expect(chatRoleLabel('owner'), 'Trưởng nhóm');
      expect(chatRoleLabel('deputy'), 'Phó nhóm');
      expect(chatRoleLabel('member'), isNull);
      expect(chatRoleRank('owner') < chatRoleRank('deputy') && chatRoleRank('deputy') < chatRoleRank('member'), isTrue);
    });
  });

  group('ChatGroupService (cùng endpoint với web)', () {
    test('đúng đường dẫn, phương thức, nội dung', () async {
      final adapter = _FakeAdapter({
        'GET $_root/c1/group-info': (200, _info()),
        'PATCH $_root/c1/group-settings': (200, _info()),
        'PUT $_root/c1/members/u3/role': (200, _info()),
        'POST $_root/c1/transfer-owner': (200, _info()),
        'POST $_root/c1/invite': (200, _info(token: 'abcdefghijklmnop1234')),
        'DELETE $_root/c1/invite': (200, _info()),
        'POST $_root/c1/join-requests/u9/approve': (200, _info()),
        'DELETE $_root/c1/join-requests/u9': (200, _info()),
        'POST $_root/c1/dissolve': (204, null),
        'GET $_root/join/tok': (
          200,
          {'conversationId': 'c1', 'title': 'Nhóm', 'memberCount': 4, 'joined': false, 'pending': false, 'requiresApproval': true},
        ),
        'POST $_root/join/tok': (200, {'status': 'pending', 'conversation': null}),
        'GET $_root/c1/notes': (
          200,
          {
            'notes': [
              {'id': 'n1', 'body': 'x'},
            ],
          },
        ),
        'POST $_root/c1/notes': (201, {'id': 'n2', 'body': 'y'}),
        'PATCH $_root/c1/notes/n2': (200, {'id': 'n2', 'body': 'y', 'pinned': true}),
        'DELETE $_root/c1/notes/n2': (204, null),
        'GET $_root/c1/polls': (200, {'polls': []}),
        'POST $_root/c1/polls': (201, {'id': 'p1', 'question': 'q', 'options': []}),
        'PUT $_root/c1/polls/p1/votes': (200, {'id': 'p1', 'question': 'q', 'options': []}),
        'POST $_root/c1/polls/p1/options': (201, {'id': 'p1', 'question': 'q', 'options': []}),
        'POST $_root/c1/polls/p1/close': (200, {'id': 'p1', 'question': 'q', 'closed': true, 'options': []}),
        'DELETE $_root/c1/polls/p1': (204, null),
      });
      final s = _service(adapter);
      expect((await s.info('c1')).data!.members, hasLength(3));
      await s.updateSettings('c1', {'membersPost': false});
      await s.setRole('c1', 'u3', 'deputy');
      await s.transferOwner('c1', 'u2');
      expect((await s.createInvite('c1')).data!.inviteToken, 'abcdefghijklmnop1234');
      await s.revokeInvite('c1');
      await s.approveRequest('c1', 'u9');
      await s.rejectRequest('c1', 'u9');
      expect((await s.dissolve('c1')).ok, isTrue);
      expect((await s.joinPreview('tok')).data!.requiresApproval, isTrue);
      expect((await s.join('tok')).data!.status, 'pending');
      expect((await s.notes('c1')).data!.single.id, 'n1');
      await s.createNote('c1', title: 'T', body: 'y', pinned: true);
      expect((await s.updateNote('c1', 'n2', pinned: true)).data!.pinned, isTrue);
      await s.deleteNote('c1', 'n2');
      expect((await s.polls('c1')).data, isEmpty);
      await s.createPoll('c1', question: 'q', options: ['a', 'b'], multiple: true);
      await s.vote('c1', 'p1', ['o1']);
      await s.addOption('c1', 'p1', 'c');
      expect((await s.closePoll('c1', 'p1')).data!.closed, isTrue);
      await s.deletePoll('c1', 'p1');

      Object? body(String method, String path) => adapter.requests.firstWhere((r) => r.method == method && r.path == path).body;
      expect(body('PATCH', '$_root/c1/group-settings'), {'membersPost': false});
      expect(body('PUT', '$_root/c1/members/u3/role'), {'role': 'deputy'});
      expect(body('POST', '$_root/c1/transfer-owner'), {'userId': 'u2'});
      expect(body('PATCH', '$_root/c1/notes/n2'), {'pinned': true}); // chỉ gửi khoá cần đổi
      expect(body('PUT', '$_root/c1/polls/p1/votes'), {
        'optionIds': ['o1'],
      });
      expect((body('POST', '$_root/c1/polls') as Map)['multiple'], isTrue);
    });

    test('lỗi: lấy thông báo tiếng Việt của máy chủ, không ném', () async {
      final adapter = _FakeAdapter({
        'PATCH $_root/c1/group-settings': (403, {'message': 'Chỉ trưởng nhóm hoặc phó nhóm mới đổi thiết lập nhóm được.'}),
        'POST $_root/c1/notes': (
          503,
          {
            'message': ['Tính năng này chưa sẵn sàng.'],
          },
        ),
      });
      final s = _service(adapter);
      final a = await s.updateSettings('c1', {'membersPost': false});
      expect(a.ok, isFalse);
      expect(a.error, 'Chỉ trưởng nhóm hoặc phó nhóm mới đổi thiết lập nhóm được.');
      final b = await s.createNote('c1', body: 'x');
      expect(b.error, 'Tính năng này chưa sẵn sàng.');
      expect((await s.info('c1')).error, 'Không tìm thấy');
    });
  });

  group('Màn Thông tin hội thoại', () {
    Future<void> pumpInfo(
      WidgetTester tester, {
      required String kind,
      required String myRole,
      Map<String, dynamic>? info,
      bool companyWide = false,
      bool canManage = false,
    }) async {
      final adapter = _FakeAdapter({'GET $_root/c1/group-info': (200, info ?? _info(myRole: myRole))});
      ChatGroupService.instance = _service(adapter);
      final conv = ChatConversation.fromJson(_conv(kind: kind, myRole: myRole, companyWide: companyWide, canManage: canManage));
      await tester.pumpWidget(
        ChangeNotifierProvider<ChatProvider>(
          create: (_) => _FakeChat(),
          child: MaterialApp(
            home: GroupInfoSheet(
              conversationId: 'c1',
              initialTitle: 'Nhóm thử',
              members: const [],
              fallbackMemberIds: const ['me', 'u2', 'u3'],
              myUserId: 'me',
              conversation: conv,
              onRenamed: (_) {},
              onMembersChanged: () {},
              onLeftGroup: () {},
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }

    testWidgets('nhóm, trưởng nhóm: đủ hàng nút nhanh, mục theo thứ tự Zalo, Giải tán nhóm', (tester) async {
      await pumpInfo(tester, kind: 'group', myRole: 'owner');
      expect(find.text('Thông tin hội thoại'), findsOneWidget);
      expect(find.text('3 thành viên'), findsWidgets);
      // Dựng bằng bộ khối dùng chung với màn thông tin chat khách (SVN Connect).
      expect(find.byType(ChatInfoHero), findsOneWidget);
      expect(find.byType(ChatInfoQuickAction), findsNWidgets(4));
      expect(find.byType(ChatInfoCollapsible), findsWidgets);
      for (final key in ['quickMute', 'quickPin', 'quickAdd', 'quickManage']) {
        expect(find.byKey(Key(key)), findsOneWidget, reason: key);
      }
      expect(find.text('Tắt thông báo'), findsOneWidget);
      expect(find.text('Ghim hội thoại'), findsOneWidget);
      expect(find.text('Thành viên nhóm'), findsOneWidget);
      expect(find.text('Bảng tin nhóm'), findsOneWidget);
      expect(find.text('Danh sách nhắc hẹn'), findsOneWidget);
      expect(find.text('Ghi chú'), findsOneWidget);
      expect(find.text('Bình chọn'), findsOneWidget);
      expect(find.text('Ảnh/Video'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Giải tán nhóm'), 200, scrollable: find.byType(Scrollable).first);
      expect(find.text('Ẩn trò chuyện'), findsOneWidget);
      expect(find.text('Xóa lịch sử trò chuyện'), findsOneWidget);
      expect(find.text('Rời nhóm'), findsOneWidget);
      expect(find.text('Giải tán nhóm'), findsOneWidget);
    });

    testWidgets('thành viên thường: không có Quản lý nhóm, không có Giải tán nhóm; thu gọn Bảng tin nhóm', (tester) async {
      await pumpInfo(tester, kind: 'group', myRole: 'member');
      expect(find.byKey(const Key('quickManage')), findsNothing);
      expect(find.byKey(const Key('quickAdd')), findsOneWidget);
      expect(find.text('Ghi chú'), findsOneWidget);
      await tester.tap(find.byKey(const Key('infoBoard-toggle')));
      await tester.pump();
      expect(find.text('Ghi chú'), findsNothing);
      await tester.scrollUntilVisible(find.text('Rời nhóm'), 200, scrollable: find.byType(Scrollable).first);
      expect(find.text('Giải tán nhóm'), findsNothing);
    });

    testWidgets('phó nhóm có Quản lý nhóm nhưng không có Giải tán nhóm', (tester) async {
      await pumpInfo(
        tester,
        kind: 'group',
        myRole: 'deputy',
        info: _info(myRole: 'deputy'),
      );
      // Danh sách thành viên dựng myRole của "me" theo info: dùng deputy.
      expect(find.byKey(const Key('quickManage')), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Rời nhóm'), 200, scrollable: find.byType(Scrollable).first);
      expect(find.text('Giải tán nhóm'), findsNothing);
    });

    testWidgets('nhóm chung công ty: nhãn, không ghim; người có quyền (myRole deputy, danh sách ghi member) có Quản lý nhóm', (tester) async {
      await pumpInfo(tester, kind: 'group', myRole: 'deputy', info: _info(myRole: 'member'), companyWide: true, canManage: true);
      expect(find.text('Nhóm chung công ty · 3 thành viên'), findsOneWidget);
      expect(find.byKey(const Key('quickPin')), findsNothing);
      expect(find.byKey(const Key('quickAdd')), findsOneWidget);
      expect(find.byKey(const Key('quickManage')), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Rời nhóm'), 200, scrollable: find.byType(Scrollable).first);
      expect(find.text('Giải tán nhóm'), findsNothing);
    });

    testWidgets('nhóm chung công ty, thành viên thường: không đổi được tên dù thiết lập cho phép, không có Quản lý nhóm', (tester) async {
      await pumpInfo(tester, kind: 'group', myRole: 'member', info: _info(myRole: 'member'), companyWide: true);
      expect(find.byKey(const Key('quickManage')), findsNothing);
      final hero = tester.widget<ChatInfoHero>(find.byType(ChatInfoHero));
      expect(hero.titleEditable, isFalse);
      expect(hero.avatarEditable, isFalse);
    });

    testWidgets('chat 1-1: Tắt thông báo, Ghim hội thoại, Tạo nhóm trò chuyện; không có Thành viên/Ghi chú/Bình chọn', (tester) async {
      await pumpInfo(tester, kind: 'direct', myRole: 'member');
      expect(find.byKey(const Key('quickMute')), findsOneWidget);
      expect(find.byKey(const Key('quickPin')), findsOneWidget);
      expect(find.byKey(const Key('quickCreateGroup')), findsOneWidget);
      expect(find.text('Tạo nhóm trò chuyện'), findsOneWidget);
      expect(find.byKey(const Key('quickManage')), findsNothing);
      expect(find.byKey(const Key('quickAdd')), findsNothing);
      expect(find.text('Thành viên nhóm'), findsNothing);
      expect(find.text('Bình chọn'), findsNothing);
      expect(find.text('Danh sách nhắc hẹn'), findsOneWidget);
    });

    testWidgets('bấm Quản lý nhóm mở màn có các công tắc, link và yêu cầu chờ duyệt', (tester) async {
      await pumpInfo(
        tester,
        kind: 'group',
        myRole: 'owner',
        info: _info(
          token: 'abcdefghijklmnop1234',
          settings: {'membersEditInfo': true, 'membersPin': false, 'membersPost': true, 'joinApproval': true},
          requests: [
            {'userId': 'u9', 'requestedBy': 'u9', 'requestedAt': '2026-12-02T00:00:00Z'},
          ],
        ),
      );
      await tester.tap(find.byKey(const Key('quickManage')));
      await tester.pumpAndSettle();
      expect(find.byType(GroupManageScreen), findsOneWidget);
      expect(find.text('Quản lý nhóm'), findsWidgets);
      expect(find.text('Chế độ phê duyệt thành viên mới'), findsOneWidget);
      expect(find.byKey(const Key('joinRequest-u9')), findsOneWidget);
      expect(find.text('Duyệt'), findsOneWidget);
      expect(find.text('Từ chối'), findsOneWidget);
      expect(find.byKey(const Key('manageLinkText')), findsOneWidget);
      expect(find.textContaining('chat/join/abcdefghijklmnop1234'), findsWidgets);
      final pinSwitch = tester.widget<SwitchListTile>(find.byKey(const Key('managePin')));
      expect(pinSwitch.value, isFalse);
      await tester.scrollUntilVisible(find.text('Giải tán nhóm'), 200, scrollable: find.byType(Scrollable).first);
      expect(find.text('Chuyển quyền trưởng nhóm'), findsOneWidget);
    });

    testWidgets('Quản lý nhóm chung công ty: không có công tắc "đổi tên và ảnh nhóm" cho thành viên', (tester) async {
      await pumpInfo(tester, kind: 'group', myRole: 'owner', companyWide: true, canManage: true,
          info: _info(settings: {'membersEditInfo': true, 'membersPin': true, 'membersPost': true, 'joinApproval': true}));
      await tester.tap(find.byKey(const Key('quickManage')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('manageEditInfo')), findsNothing);
      expect(find.byKey(const Key('managePin')), findsOneWidget);
      expect(tester.widget<SwitchListTile>(find.byKey(const Key('manageApproval'))).value, isTrue);
      // Trưởng nhóm vẫn chuyển quyền được nhưng không giải tán được nhóm chung.
      await tester.scrollUntilVisible(find.byKey(const Key('manageTransfer')), 200, scrollable: find.byType(Scrollable).first);
      expect(find.byKey(const Key('manageDissolve')), findsNothing);
    });

    testWidgets('nhóm chung công ty, trưởng nhóm: không có "Giải tán nhóm" ở màn thông tin', (tester) async {
      await pumpInfo(tester, kind: 'group', myRole: 'owner', companyWide: true, canManage: true);
      await tester.scrollUntilVisible(find.text('Rời nhóm'), 200, scrollable: find.byType(Scrollable).first);
      expect(find.text('Giải tán nhóm'), findsNothing);
    });
  });
}
