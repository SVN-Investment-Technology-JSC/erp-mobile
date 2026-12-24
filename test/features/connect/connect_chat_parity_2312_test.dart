import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/chat/presentation/screens/chat_thread_screen.dart';
import 'package:power_quality_analysis/features/chat/presentation/thread/chat_thread_backend.dart';
import 'package:power_quality_analysis/features/chat/presentation/widgets/components/chat_composer_extras.dart';
import 'package:power_quality_analysis/features/chat/presentation/widgets/components/chat_internal_view.dart';
import 'package:power_quality_analysis/features/chat/presentation/widgets/sheets/group_board_screens.dart';
import 'package:power_quality_analysis/features/connect/data/api/api_connect_repositories.dart';
import 'package:power_quality_analysis/features/connect/data/api/connect_http.dart';
import 'package:power_quality_analysis/features/connect/data/api/connect_parsers.dart';
import 'package:power_quality_analysis/features/connect/data/api/connect_realtime.dart';
import 'package:power_quality_analysis/features/connect/data/api/staff_connect_api.dart';
import 'package:power_quality_analysis/features/connect/data/connect_chat_mapper.dart';
import 'package:power_quality_analysis/features/connect/data/connect_group_link_store.dart';
import 'package:power_quality_analysis/features/connect/data/connect_services.dart';
import 'package:power_quality_analysis/features/connect/data/mock/mock_connect_backend.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_models.dart';
import 'package:power_quality_analysis/features/connect/presentation/chat/connect_chat_thread_backend.dart';
import 'package:power_quality_analysis/features/connect/presentation/chat/connect_conversation_menu.dart';
import 'package:power_quality_analysis/features/connect/presentation/chat/connect_direct_info_screen.dart';
import 'package:power_quality_analysis/features/connect/presentation/shell/customer_shell.dart';
import 'package:power_quality_analysis/features/connect/presentation/chat/connect_group_info_screen.dart';
import 'package:power_quality_analysis/features/connect/presentation/chat_list/connect_chat_list.dart';
import 'package:power_quality_analysis/features/connect/presentation/connect_list_tile.dart';

import 'connect_test_support.dart';

/// Transport giả ghi lại lời gọi chat kênh khách và tín hiệu socket đã gửi.
class _FakeTransport implements ConnectChatTransport {
  _FakeTransport({this.staffSide = true});
  @override
  final bool staffSide;
  final calls = <(String, String, Object?)>[];
  final emitted = <(String, Object)>[];
  final Map<String, Object? Function(Object? data)> replies = {};
  final _events = StreamController<ConnectEvent>.broadcast();

  @override
  Future<dynamic> call(String method, String path, {Object? data, Map<String, dynamic>? query}) async {
    calls.add((method, path, data));
    final r = replies['$method $path'];
    if (r == null) return <String, dynamic>{};
    return r(data);
  }

  @override
  Future<void> putSigned(String url, List<int> bytes, Map<String, String> headers) async {}
  @override
  String get selfId => 'me';
  @override
  Stream<ConnectEvent> events() => _events.stream;
  @override
  void emit(String event, Object data) => emitted.add((event, data));

  void push(ConnectEvent e) => _events.add(e);
}

Map<String, dynamic> _conv({String id = 'c1', String kind = 'direct', Map<String, dynamic> extra = const {}}) => {
  'id': id,
  'kind': kind,
  'title': kind == 'group' ? 'Nhóm A' : null,
  'people': [
    {'id': 'me', 'type': 'staff', 'displayName': 'Tôi'},
    {'id': 'k1', 'type': 'customer', 'displayName': 'Khách Một'},
  ],
  'myRole': kind == 'group' ? 'owner' : null,
  ...extra,
};

void main() {
  group('mô hình + phân tích', () {
    test('hội thoại mang tên gợi nhớ, tắt thông báo có hạn, ghim, giải tán, ảnh nhóm, thiết lập nhóm', () {
      final c = parseConversation(
        _conv(extra: {'alias': 'Anh Một (kho)', 'muted': true, 'mutedUntil': '2030-01-01T08:00:00Z', 'pinnedAt': '2026-12-20T01:00:00Z', 'avatarVersion': 3}),
        selfId: 'me',
      );
      expect(c.title, 'Khách Một');
      expect(c.displayTitle, 'Anh Một (kho)');
      expect(c.pinned, isTrue);
      expect(c.pinnedAt, DateTime.utc(2026, 12, 20, 1));
      expect(c.isMutedAt(DateTime.utc(2029)), isTrue);
      expect(c.isMutedAt(DateTime.utc(2031)), isFalse, reason: 'tắt có hạn hết hạn thì coi như bật lại');
      expect(c.avatarVersion, 3);

      final g = parseConversation(
        _conv(kind: 'group', extra: {'alias': 'không dùng', 'dissolvedAt': '2026-12-22T00:00:00Z', 'groupSettings': {'membersPost': false, 'joinApproval': true}}),
        selfId: 'me',
      );
      expect(g.displayTitle, 'Nhóm A', reason: 'nhóm không dùng tên gợi nhớ');
      expect(g.isDissolved, isTrue);
      expect((g.groupSettings.membersPost, g.groupSettings.joinApproval, g.groupSettings.membersEditInfo), (false, true, true));
      expect(connectMayPost(ConnectRole.member, g.groupSettings), isFalse);
      expect(connectMayPost(ConnectRole.deputy, g.groupSettings), isTrue);

      final page = parsePage({'conversation': _conv(kind: 'group', extra: {'dissolvedAt': '2026-12-22T00:00:00Z'}), 'messages': []}, selfId: 'me');
      expect(page.conversation?.isDissolved, isTrue);
    });

    test('link mời nhóm còn hiệu lực: lọc đúng nhóm, bỏ link hết hạn/thu hồi, lấy mới nhất; chữ link từ bộ nhớ máy', () {
      final rows = [
        {'id': 'i1', 'kind': 'group', 'groupConversationId': 'g1', 'state': 'active', 'codeHint': 'AAAA', 'createdAt': '2026-12-01T00:00:00Z', 'expiresAt': '2030-01-01T00:00:00Z'},
        {'id': 'i2', 'kind': 'group', 'groupConversationId': 'g1', 'state': 'active', 'codeHint': 'BBBB', 'createdAt': '2026-12-10T00:00:00Z', 'expiresAt': '2030-01-01T00:00:00Z'},
        {'id': 'i3', 'kind': 'group', 'groupConversationId': 'g1', 'state': 'revoked', 'createdAt': '2026-12-20T00:00:00Z'},
        {'id': 'i4', 'kind': 'group', 'groupConversationId': 'g2', 'state': 'active', 'createdAt': '2026-12-21T00:00:00Z'},
        {'id': 'i5', 'kind': 'tenant', 'groupConversationId': null, 'state': 'active'},
        {'id': 'i6', 'kind': 'group', 'groupConversationId': 'g1', 'state': 'active', 'createdAt': '2026-12-22T00:00:00Z', 'expiresAt': '2026-12-22T01:00:00Z'},
      ];
      final found = parseActiveGroupInvite(rows, 'g1', linkOf: (id) => id == 'i2' ? 'https://x/abc/nhom/CODE' : null, now: DateTime.utc(2026, 12, 23));
      expect((found?.id, found?.hint, found?.link), ('i2', 'BBBB', 'https://x/abc/nhom/CODE'));
      expect(parseActiveGroupInvite({'items': rows}, 'g3'), isNull);
    });

    test('tín hiệu "đang nhập" nhận cả dạng bao thư và mã khách (`customerId`)', () {
      final e = connectEventFromSignal(connectTypingEvent, [
        {'event': 'connect.typing', 'data': {'conversationId': 'c1', 'customerId': 'k1', 'typing': true}},
      ])!;
      expect((e.kind, e.conversationId, e.participantId, e.typing), (ConnectEventKind.typing, 'c1', 'k1', true));
    });

    test('tín hiệu "đang nhập" theo `ConnectTypingSignal` của máy chủ: khách, nhân viên có tên, nhân viên khách chưa biết (actorId null)', () {
      ConnectEvent of(Map<String, dynamic> data) => connectEventFromSignal(connectTypingEvent, [
        {'event': 'connect.typing', 'data': data},
      ])!;
      var e = of({'conversationId': 'c1', 'actorType': 'customer', 'actorId': 'k1', 'customerId': 'k1', 'name': 'Khách Một', 'typing': true});
      expect((e.participantId, e.actorType, e.actorName), ('k1', 'customer', 'Khách Một'));
      e = of({'conversationId': 'c1', 'actorType': 'staff', 'actorId': 's1', 'customerId': null, 'name': 'Chị Lan', 'typing': true});
      expect((e.participantId, e.actorType, e.actorName), ('s1', 'staff', 'Chị Lan'));
      e = of({'conversationId': 'c1', 'actorType': 'staff', 'actorId': null, 'customerId': null, 'name': '', 'typing': true});
      expect((e.participantId, e.actorType, e.actorName), (null, 'staff', null), reason: 'không lộ ai: không lấy mã từ trường khác');
      e = of({'conversationId': 'c1', 'customerId': 'k2', 'name': '', 'typing': true});
      expect((e.participantId, e.actorType), ('k2', 'customer'), reason: 'máy chủ cũ: người gõ là khách');
    });

    test('tin hệ thống giải tán nhóm: xem trước không kèm "Bạn:"; thiếu câu thì dựng theo `systemEvent`', () {
      final g = parseConversation(
        _conv(id: 'g1', kind: 'group', extra: {
          'lastMessage': {'id': 'm9', 'senderId': 'me', 'kind': 'system', 'excerpt': 'Tôi đã giải tán nhóm', 'systemEvent': {'type': 'group.dissolved'}, 'createdAt': '2026-12-23T00:00:00Z'},
          'dissolvedAt': '2026-12-23T00:00:00Z',
        }),
        selfId: 'me',
      );
      expect(g.lastMessage?.isSystem, isTrue);
      expect(connectPreviewText(g, selfId: 'me'), 'Tôi đã giải tán nhóm');
      final m = parseMessage({'id': 'm9', 'senderId': 'k1', 'kind': 'system', 'body': '', 'systemEvent': {'type': connectGroupDissolvedSystemEvent}, 'createdAt': '2026-12-23T00:00:00Z'});
      expect((m.isSystem, m.body), (true, 'Nhóm đã được giải tán'));
      expect(connectMessageToChat(m).kind, 'system');
    });

    test('lỗi máy chủ: 4xx và 503 (tính năng chưa sẵn sàng) hiện đúng câu máy chủ; 500/mạng hiện câu chung', () {
      expect(ConnectConversationActions.errorText(const ConnectApiException(status: 409, message: 'Bạn đang là trưởng nhóm: hãy nhường quyền')), 'Bạn đang là trưởng nhóm: hãy nhường quyền');
      expect(ConnectConversationActions.errorText(const ConnectApiException(status: 503, message: 'Tính năng này chưa sẵn sàng')), 'Tính năng này chưa sẵn sàng');
      expect(ConnectConversationActions.errorText(const ConnectApiException(status: 500, message: 'lỗi nội bộ')), isNot('lỗi nội bộ'));
      expect(ConnectConversationActions.errorText(const ConnectApiException(network: true, message: 'x')), isNot('x'));
    });

    test('xếp danh sách khách: ghim lên đầu (ghim sau đứng trên), còn lại theo tin mới nhất; tìm theo tên gợi nhớ; chưa đọc bỏ hội thoại đang tắt', () {
      ConnectInboxItem item(String id, {DateTime? at, DateTime? createdAt, DateTime? pinnedAt, String? alias, bool muted = false, DateTime? mutedUntil, int unread = 0}) => ConnectInboxItem(
        conversation: ConnectConversation(
          id: id,
          kind: ConnectConversationKind.direct,
          title: 'Khách $id',
          participants: const [],
          lastMessageAt: at,
          createdAt: createdAt,
          pinned: pinnedAt != null,
          pinnedAt: pinnedAt,
          alias: alias,
          muted: muted,
          mutedUntil: mutedUntil,
          unreadCount: unread,
        ),
        status: ConnectInboxStatus.open,
      );
      final list = [
        item('a', at: DateTime.utc(2026, 12, 23, 9)),
        item('b', at: DateTime.utc(2026, 12, 1), pinnedAt: DateTime.utc(2026, 12, 2)),
        item('c', at: DateTime.utc(2026, 12, 23, 10)),
        item('d', at: DateTime.utc(2026, 11, 1), pinnedAt: DateTime.utc(2026, 12, 5)),
      ];
      expect([for (final i in sortConnectChatItemsByLatest(list)) i.conversation.id], ['d', 'b', 'c', 'a']);
      // Khách chưa mở link mời (chưa có tin, chưa vào): lấy lúc mời làm mốc, xếp đúng chỗ theo thời gian chứ không dồn xuống cuối.
      final moi = [
        item('tho', at: DateTime.utc(2026, 12, 20, 5)),
        item('moi-1619', createdAt: DateTime.utc(2026, 12, 24, 9, 19)),
        item('demo', at: DateTime.utc(2026, 12, 24, 9, 40)),
        item('moi-cu', createdAt: DateTime.utc(2026, 12, 22, 3)),
      ];
      expect([for (final i in sortConnectChatItemsByLatest(moi)) i.conversation.id], ['demo', 'moi-1619', 'moi-cu', 'tho']);
      expect(connectChatListMatches(item('x', alias: 'Chị Lan kế toán'), 'lan ke toan'), isTrue);
      final now = DateTime.utc(2026, 12, 23, 12);
      expect(
        connectChatListUnread([
          item('m1', unread: 2, muted: true),
          item('m2', unread: 3, muted: true, mutedUntil: DateTime.utc(2026, 12, 23, 11)),
          item('m3', unread: 4, muted: true, mutedUntil: DateTime.utc(2026, 12, 24)),
          item('m4', unread: 1),
        ], now: now),
        4,
        reason: 'm2 hết hạn tắt nên tính lại (3) + m4 (1)',
      );
    });

    test('mục menu nhấn giữ như chat nội bộ: tên gợi nhớ chỉ 1-1; đổi tên nhóm theo quyền; thêm vào nhóm chỉ nhân viên 1-1; nhóm giải tán không đổi tên', () {
      final now = DateTime.utc(2026, 12, 23, 12);
      final direct = ConnectConversation(id: 'd', kind: ConnectConversationKind.direct, title: 'Khách', participants: const [], unreadCount: 2, muted: true, mutedUntil: DateTime.utc(2026, 12, 23, 14, 30));
      var s = connectConversationMenuSpec(direct, staffSide: true, canAddToGroup: true, now: now);
      expect((s.isUnread, s.isMuted, s.canSetAlias, s.canRenameGroup, s.canAddToGroup), (true, true, true, false, true));
      expect(s.muteNote, startsWith('đến '));
      s = connectConversationMenuSpec(direct, staffSide: false, canAddToGroup: true, now: now);
      expect(s.canAddToGroup, isFalse, reason: 'khách không thêm người vào nhóm');

      const locked = ConnectConversation(id: 'g', kind: ConnectConversationKind.group, title: 'Nhóm', participants: [], groupSettings: ConnectGroupSettings(membersEditInfo: false));
      expect(connectConversationMenuSpec(locked, staffSide: false).canRenameGroup, isFalse);
      expect(connectConversationMenuSpec(locked.copyWith(myRole: ConnectRole.deputy), staffSide: false).canRenameGroup, isTrue);
      expect(connectConversationMenuSpec(locked.copyWith(myRole: ConnectRole.owner, dissolvedAt: now), staffSide: false).canRenameGroup, isFalse);
      expect(connectConversationMenuSpec(locked, staffSide: false).canSetAlias, isFalse);
    });
  });

  group('API (nhân viên + khách cùng hợp đồng)', () {
    test('PATCH hội thoại: tắt có hạn, tên gợi nhớ (rỗng = xoá, cắt 60); xoá lịch sử, xoá phía mình, rời nhóm (cả nhân viên), giải tán, đọc hết', () async {
      final t = _FakeTransport();
      final repo = ApiConnectChatRepository(t, linkStore: ConnectGroupLinkStore(persist: false));
      final until = DateTime.utc(2026, 12, 24, 1);
      await repo.setConversationMuted('c1', true, until: until);
      await repo.setConversationMuted('c1', true);
      await repo.setConversationMuted('c1', false, until: until);
      await repo.setConversationAlias('c1', '  Chị Lan  ');
      await repo.setConversationAlias('c1', '   ');
      await repo.setConversationAlias('c1', 'x' * 80);
      await repo.clearConversationHistory('c1');
      await repo.deleteConversation('c1');
      await repo.leaveGroup('g1');
      await repo.dissolveGroup('g1');
      await repo.markAllRead();
      expect(t.calls.map((c) => '${c.$1} ${c.$2}'), [
        'PATCH chat/conversations/c1',
        'PATCH chat/conversations/c1',
        'PATCH chat/conversations/c1',
        'PATCH chat/conversations/c1',
        'PATCH chat/conversations/c1',
        'PATCH chat/conversations/c1',
        'POST chat/conversations/c1/clear',
        'POST chat/conversations/c1/delete',
        'POST chat/conversations/g1/leave',
        'POST chat/conversations/g1/dissolve',
        'POST chat/conversations/read-all',
      ]);
      expect(t.calls[0].$3, {'muted': true, 'mutedUntil': '2026-12-24T01:00:00.000Z'});
      expect(t.calls[1].$3, {'muted': true});
      expect(t.calls[2].$3, {'muted': false});
      expect(t.calls[3].$3, {'alias': 'Chị Lan'});
      expect(t.calls[4].$3, {'alias': null});
      expect((t.calls[5].$3 as Map)['alias'], hasLength(60));
    });

    test('nhóm: thiết lập, duyệt / từ chối người xin vào, ảnh nhóm, vai trò + yêu cầu từ group-info', () async {
      final t = _FakeTransport();
      final repo = ApiConnectChatRepository(t, linkStore: ConnectGroupLinkStore(persist: false));
      t.replies['PATCH chat/conversations/g1/group-settings'] = (_) => {'membersEditInfo': true, 'membersPin': false, 'membersPost': true, 'joinApproval': true};
      t.replies['PUT chat/conversations/g1/group-avatar'] = (_) => {'avatarVersion': 4};
      t.replies['GET chat/conversations/g1/group-avatar'] = (_) => {'url': 'https://s3/x.jpg', 'version': 4};
      t.replies['GET chat/conversations/g1'] = (_) => _conv(id: 'g1', kind: 'group', extra: {'avatarVersion': 4});
      t.replies['GET chat/conversations/g1/group-info'] = (_) => {
        'settings': {'joinApproval': true},
        'members': [
          {'userId': 'me', 'type': 'staff', 'role': 'owner'},
          {'userId': 'k1', 'type': 'customer', 'role': 'deputy'},
        ],
        'joinRequests': [
          {'userId': 'k9', 'name': 'Khách Chín', 'requestedAt': '2026-12-23T00:00:00Z'},
        ],
        'canManage': true,
        'isOwner': true,
      };
      t.replies['GET invitations'] = (_) => [];
      final s = await repo.updateGroupSettings('g1', {'membersPin': false});
      expect((s.membersPin, s.joinApproval), (false, true));
      await repo.decideJoinRequest('g1', 'k9', approve: true);
      await repo.decideJoinRequest('g1', 'k8', approve: false);
      expect(await repo.setGroupAvatar('g1', 'att-1'), 4);
      expect(await repo.groupAvatarUrl('g1'), 'https://s3/x.jpg');
      await repo.groupAvatarUrl('g1');
      expect(t.calls.where((c) => c.$1 == 'GET' && c.$2 == 'chat/conversations/g1/group-avatar'), hasLength(1), reason: 'URL ảnh được nhớ ngắn hạn');
      await repo.removeGroupAvatar('g1');
      final info = await repo.getGroup('g1');
      expect((info.myRole, info.settings.joinApproval, info.avatarVersion), (ConnectRole.owner, true, 4));
      expect(info.members.firstWhere((m) => m.id == 'k1').role, ConnectRole.deputy);
      expect([for (final r in info.joinRequests) (r.participantId, r.name)], [('k9', 'Khách Chín')]);
      final paths = t.calls.map((c) => '${c.$1} ${c.$2}').toList();
      expect(paths, containsAll(['POST chat/conversations/g1/join-requests/k9/approve', 'POST chat/conversations/g1/join-requests/k8/reject', 'DELETE chat/conversations/g1/group-avatar']));
      expect(t.calls.firstWhere((c) => c.$2 == 'chat/conversations/g1/group-avatar' && c.$1 == 'PUT').$3, {'attachmentId': 'att-1'});
    });

    test('giải tán chỉ trưởng nhóm THẬT: nhân viên quản lý nhóm (group-info isOwner) vẫn đổi vai trò được nhưng không thấy nút giải tán', () async {
      final t = _FakeTransport();
      final repo = ApiConnectChatRepository(t, linkStore: ConnectGroupLinkStore(persist: false));
      t.replies['GET invitations'] = (_) => [];
      t.replies['GET chat/conversations/g1'] = (_) => {
        ..._conv(id: 'g1', kind: 'group'),
        'myRole': null,
        'people': [
          {'id': 'own', 'type': 'staff', 'displayName': 'Trưởng nhóm'},
          {'id': 'k1', 'type': 'customer', 'displayName': 'Khách Một'},
        ],
      };
      t.replies['GET chat/conversations/g1/group-info'] = (_) => {
        'settings': {},
        'members': [
          {'userId': 'own', 'type': 'staff', 'role': 'owner'},
          {'userId': 'k1', 'type': 'customer', 'role': 'member'},
        ],
        'joinRequests': [],
        'canManage': true,
        'isOwner': true,
      };
      var info = await repo.getGroup('g1');
      expect((info.myRole, info.isOwner, info.canManage, info.canDissolve), (ConnectRole.owner, true, true, false));
      t.replies['GET chat/conversations/g1/group-info'] = (_) => {
        'settings': {},
        'members': [
          {'userId': 'me', 'type': 'staff', 'role': 'owner'},
        ],
        'canManage': true,
        'isOwner': true,
      };
      info = await repo.getGroup('g1');
      expect(info.canDissolve, isTrue);
    });

    test('bớt thành viên nhóm gửi đúng loại (nhân viên / khách) như `PATCH groups/:id removeMembers`', () async {
      final t = _FakeTransport();
      final repo = ApiConnectChatRepository(t, linkStore: ConnectGroupLinkStore(persist: false));
      await repo.removeGroupMember('g1', 's2', isStaff: true);
      await repo.removeGroupMember('g1', 'k1');
      expect(t.calls.map((c) => '${c.$1} ${c.$2}'), ['PATCH groups/g1', 'PATCH groups/g1']);
      expect(t.calls[0].$3, {'removeMembers': [{'type': 'staff', 'id': 's2'}]});
      expect(t.calls[1].$3, {'removeMembers': [{'type': 'customer', 'id': 'k1'}]});
    });

    test('khung chat khách: "đang nhập" của nhân viên hiện tên (thành viên đúng loại hoặc tên máy chủ gửi), ẩn danh -> "Đang soạn tin", bỏ tín hiệu của mình', () async {
      final t = _FakeTransport(staffSide: false);
      final repo = ApiConnectChatRepository(t, linkStore: ConnectGroupLinkStore(persist: false));
      final b = ConnectChatThreadBackend(
        repository: repo,
        conversationId: 'c1',
        title: 'Chị Lan',
        selfId: 'me',
        participants: const [ConnectParticipant(id: 's1', displayName: 'Chị Lan', isStaff: true)],
      );
      final got = <String>[];
      final off = b.subscribe(ChatThreadListener(onChanged: (_) {}, onTyping: (uid, typing) => got.add(uid), onReconnected: () {}));
      t.push(const ConnectEvent(ConnectEventKind.typing, conversationId: 'c1', participantId: 's1', typing: true, actorType: 'staff', actorName: 'Lan'));
      t.push(const ConnectEvent(ConnectEventKind.typing, conversationId: 'c1', typing: true, actorType: 'staff'));
      t.push(const ConnectEvent(ConnectEventKind.typing, conversationId: 'c1', participantId: 's2', typing: true, actorType: 'staff', actorName: 'Anh Tuấn'));
      t.push(const ConnectEvent(ConnectEventKind.typing, conversationId: 'c1', participantId: 'me', typing: true, actorType: 'customer'));
      t.push(const ConnectEvent(ConnectEventKind.typing, conversationId: 'c2', participantId: 's1', typing: true, actorType: 'staff'));
      await Future<void>.delayed(Duration.zero);
      expect(got, ['s1', connectAnonymousTypingId, 's2']);
      expect((b.typingNameOf('s1'), b.typingNameOf(connectAnonymousTypingId), b.typingNameOf('s2')), ('Chị Lan', '', 'Anh Tuấn'));
      off();
      b.dispose();
    });

    test('link mời nhóm được nhớ: tạo xong mở lại vẫn thấy (GET invitations + bộ nhớ máy); tạo ở máy khác chỉ biết đuôi; thu hồi mọi link còn hiệu lực', () async {
      final t = _FakeTransport();
      final store = ConnectGroupLinkStore(persist: false);
      t.replies['POST invitations'] = (_) => {'invitation': {'id': 'inv-1'}, 'path': '/demo/nhom/SECRET'};
      t.replies['GET chat/conversations/g1'] = (_) => _conv(id: 'g1', kind: 'group');
      var rows = <Map<String, dynamic>>[];
      t.replies['GET invitations'] = (_) => rows;
      final link = await ApiConnectChatRepository(t, linkStore: store).createGroupInviteLink('g1');
      expect(link, endsWith('/demo/nhom/SECRET'));
      rows = [
        {'id': 'inv-1', 'kind': 'group', 'groupConversationId': 'g1', 'state': 'active', 'codeHint': 'CRET', 'createdAt': '2026-12-23T00:00:00Z'},
      ];
      // Repository mới (mở lại app) dùng chung bộ nhớ máy.
      var info = await ApiConnectChatRepository(t, linkStore: store).getGroup('g1');
      expect((info.invite?.id, info.inviteLink), ('inv-1', link));
      rows = [
        {'id': 'inv-2', 'kind': 'group', 'groupConversationId': 'g1', 'state': 'active', 'codeHint': 'ZZZZ', 'createdAt': '2026-12-23T05:00:00Z'},
        {'id': 'inv-1', 'kind': 'group', 'groupConversationId': 'g1', 'state': 'active', 'codeHint': 'CRET', 'createdAt': '2026-12-23T00:00:00Z'},
      ];
      info = await ApiConnectChatRepository(t, linkStore: store).getGroup('g1');
      expect((info.invite?.id, info.invite?.hint, info.inviteLink), ('inv-2', 'ZZZZ', null), reason: 'link tạo ở máy khác: không có chữ link');
      await ApiConnectChatRepository(t, linkStore: store).revokeGroupInviteLink('g1');
      expect(t.calls.where((c) => c.$1 == 'DELETE').map((c) => c.$2).toSet(), {'invitations/inv-2', 'invitations/inv-1'});
      expect(await store.latestFor('g1'), isNull);
    });

    test('khách không có link nhóm: không gọi GET invitations', () async {
      final t = _FakeTransport(staffSide: false);
      t.replies['GET chat/conversations/g1'] = (_) => _conv(id: 'g1', kind: 'group');
      final info = await ApiConnectChatRepository(t, linkStore: ConnectGroupLinkStore(persist: false)).getGroup('g1');
      expect(info.invite, isNull);
      expect(t.calls.where((c) => c.$2 == 'invitations'), isEmpty);
    });

    test('bảng tin nhóm: ghi chú (mảng trần) và bình chọn qua route kênh khách; lỗi 4xx giữ câu của máy chủ; không có xoá bình chọn', () async {
      final t = _FakeTransport();
      final repo = ApiConnectChatRepository(t, linkStore: ConnectGroupLinkStore(persist: false));
      t.replies['GET chat/conversations/g1/group-notes'] = (_) => [
        {'id': 'n1', 'title': 'Lịch giao', 'body': 'Thứ 2', 'pinned': true, 'createdBy': 'k1', 'createdAt': '2026-12-23T00:00:00Z', 'updatedBy': 'k1', 'updatedAt': '2026-12-23T00:00:00Z'},
      ];
      t.replies['POST chat/conversations/g1/polls'] = (d) => {'id': 'p1', 'question': (d as Map)['question'], 'options': [for (final (i, o) in (d['options'] as List).indexed) {'id': 'o$i', 'label': o}]};
      t.replies['PUT chat/conversations/g1/polls/p1/votes'] = (_) => throw const ConnectApiException(status: 409, message: 'Bình chọn đã đóng.');
      final board = repo.groupBoard('g1');
      final notes = await board.notes();
      expect((notes.ok, notes.data?.single.title, notes.data?.single.pinned), (true, 'Lịch giao', true));
      final poll = await board.createPoll(question: 'Giờ họp?', options: ['8h', '9h'], endsAt: DateTime.utc(2026, 12, 30));
      expect(poll.data?.options.map((o) => o.label), ['8h', '9h']);
      expect((t.calls.last.$3 as Map)['endsAt'], '2026-12-30T00:00:00.000Z');
      final vote = await board.vote('p1', ['o0']);
      expect((vote.ok, vote.error), (false, 'Bình chọn đã đóng.'));
      expect(board.canDeletePoll, isFalse);
      await board.updateNote('n1', pinned: false);
      expect(t.calls.last.$3, {'pinned': false});
    });

    test('"đang nhập" gửi qua socket `connect.typing {conversationId}` (nhân viên và khách), không gửi "thôi nhập"', () async {
      for (final staff in [true, false]) {
        final t = _FakeTransport(staffSide: staff);
        final repo = ApiConnectChatRepository(t, linkStore: ConnectGroupLinkStore(persist: false));
        await repo.sendTyping('c1', true);
        await repo.sendTyping('c1', false);
        expect(t.emitted, hasLength(1));
        expect(t.emitted.single.$1, 'connect.typing');
        expect(t.emitted.single.$2, {'conversationId': 'c1'});
      }
      final sent = <(String, Object)>[];
      final staffT = StaffChatTransport(StaffConnectApi(dio: Dio()), selfIdProvider: () => 'u1', signals: (_) => () {}, emitter: (e, d) => sent.add((e, d)));
      await ApiConnectChatRepository(staffT, linkStore: ConnectGroupLinkStore(persist: false)).sendTyping('c9', true);
      expect(sent.single.$1, 'connect.typing');
      expect(sent.single.$2, {'conversationId': 'c9'});
    });

    test('nhân viên nghe "đang nhập" của khách từ socket ERP; danh sách không tải lại vì "đang nhập"', () async {
      void Function(Map<String, dynamic>)? typing;
      final t = StaffChatTransport(StaffConnectApi(dio: Dio()), selfIdProvider: () => 'u1', signals: (_) => () {}, typingSignals: (onData) {
        typing = onData;
        return () => typing = null;
      });
      final got = <ConnectEvent>[];
      final sub = t.events().listen(got.add);
      typing!({'conversationId': 'c1', 'customerId': 'k1', 'typing': true});
      await Future<void>.delayed(Duration.zero);
      expect((got.single.kind, got.single.participantId), (ConnectEventKind.typing, 'k1'));
      await sub.cancel();
      expect(typing, isNull, reason: 'hết người nghe thì bỏ nghe');
    });
  });

  group('giao diện', () {
    connectTestSetUpAll();
    late MockConnectBackend backend;
    setUp(() async => backend = await setUpConnectEnv());

    /// Đưa mục vào giữa màn (không nằm dưới thanh tiêu đề / mép dưới) rồi bấm.
    Future<void> tapCentered(WidgetTester tester, String key) async {
      await Scrollable.ensureVisible(tester.element(find.byKey(Key(key))), alignment: 0.5);
      await settle(tester);
      await tester.tap(find.byKey(Key(key)));
      await settle(tester);
    }

    testWidgets('nhân viên nhấn giữ dòng khách: menu như chat nội bộ + nhóm "Phụ trách & chia sẻ" trong cùng bảng; ghim -> có biểu tượng ghim, lên đầu', (tester) async {
      await setScreen(tester, width: 400, height: 900);
      final auth = TestAuth(staff: true, grants: {'connect.inbox.view', 'connect.inbox.manage', 'connect.invite.manage'});
      await tester.pumpWidget(wrapApp(auth: auth, home: const Scaffold(body: ChatInternalView())));
      await settle(tester, frames: 10);
      await tester.tap(find.byKey(const Key('chatListTab_customers')));
      await settle(tester);
      expect(find.byKey(const Key('connectChatPinned_conv-direct')), findsNothing);
      await tester.longPress(find.byKey(const Key('connectChatRow_conv-direct')));
      await settle(tester, frames: 10);
      expect(find.byKey(const Key('staffActionsSheet')), findsOneWidget);
      for (final k in ['convMenu_toggleRead', 'convMenu_togglePin', 'convMenu_toggleMute', 'convMenu_setAlias', 'convMenu_hide', 'convMenu_delete', 'staffAction_share', 'staffAction_info']) {
        expect(find.byKey(Key(k)), findsOneWidget, reason: k);
      }
      expect(find.text('Ghim hội thoại'), findsOneWidget, reason: 'cùng chữ với chat nội bộ');
      await tester.tap(find.byKey(const Key('convMenu_togglePin')));
      await settle(tester, frames: 12);
      expect(backend.tenant('demo').inbox['conv-direct']!.conversation.pinned, isTrue);
      expect(find.byKey(const Key('connectChatPinned_conv-direct')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('tắt thông báo có hạn từ menu nhấn giữ: chọn "Trong 1 giờ" -> gửi hạn; dòng có biểu tượng chuông tắt', (tester) async {
      await setScreen(tester, width: 400, height: 900);
      final auth = TestAuth(staff: true, grants: {'connect.inbox.view', 'connect.inbox.manage'});
      await tester.pumpWidget(wrapApp(auth: auth, home: const Scaffold(body: ChatInternalView())));
      await settle(tester, frames: 10);
      await tester.tap(find.byKey(const Key('chatListTab_customers')));
      await settle(tester);
      await tester.longPress(find.byKey(const Key('connectChatRow_conv-direct')));
      await settle(tester, frames: 10);
      await tester.tap(find.byKey(const Key('convMenu_toggleMute')));
      await settle(tester);
      await tester.tap(find.text('Trong 1 giờ'));
      await settle(tester, frames: 12);
      final c = backend.tenant('demo').inbox['conv-direct']!.conversation;
      expect(c.muted, isTrue);
      expect(c.mutedUntil!.difference(DateTime.now()).inMinutes, inInclusiveRange(55, 61));
      expect(find.byKey(const Key('connectChatMuted_conv-direct')), findsOneWidget);
    });

    testWidgets('thông tin nhóm (trưởng nhóm): Quản lý nhóm, Bảng tin (ghi chú dùng màn chung), giải tán có hỏi lại -> khung chat chỉ đọc', (tester) async {
      await setScreen(tester, width: 400, height: 1200);
      final s = ConnectServices.instance;
      var closed = false;
      await tester.pumpWidget(wrapApp(
        auth: TestAuth(staff: true, grants: {'connect.inbox.view', 'connect.inbox.manage'}),
        home: Builder(
          builder: (ctx) => Scaffold(
            body: TextButton(
              key: const Key('go'),
              onPressed: () async {
                closed = await Navigator.of(ctx).push<bool>(
                      MaterialPageRoute(builder: (_) => ConnectGroupInfoScreen(repository: s.staffChat, conversationId: 'conv-group', selfId: MockConnectBackend.staffId)),
                    ) ==
                    true;
              },
              child: const Text('go'),
            ),
          ),
        ),
      ));
      await tester.tap(find.byKey(const Key('go')));
      await settle(tester);
      expect(find.byKey(const Key('quickManage')), findsOneWidget);
      expect(find.byKey(const Key('quickMute')), findsOneWidget);
      if (find.byKey(const Key('infoNotes')).evaluate().isEmpty) await tapCentered(tester, 'infoBoard-toggle');
      await tapCentered(tester, 'infoNotes');
      expect(find.byType(GroupNotesScreen), findsOneWidget);
      Navigator.of(tester.element(find.byType(GroupNotesScreen))).pop();
      await settle(tester);

      await tapCentered(tester, 'infoDissolve');
      await tester.tap(find.byKey(const Key('confirmDissolve')));
      await settle(tester, frames: 12);
      expect(closed, isTrue);
      expect(backend.tenant('demo').conversations['conv-group']!.isDissolved, isTrue);

      // Mở lại khung chat nhóm đã giải tán: ô soạn bị khoá kèm lời báo.
      final b = ConnectChatThreadBackend(repository: s.staffChat, conversationId: 'conv-group', title: 'Nhóm', selfId: MockConnectBackend.staffId, isGroup: true, initialConversation: backend.tenant('demo').conversations['conv-group']);
      expect(b.composerLockedReason, isNotNull);
      b.dispose();
    });

    testWidgets('khách: nhấn giữ hội thoại là menu như chat nội bộ; đặt tên gợi nhớ hiện ở danh sách; bấm tên đầu khung 1-1 mở Thông tin hội thoại', (tester) async {
      await setScreen(tester, width: 400, height: 900);
      final auth = TestAuth();
      await auth.addWalletSession(kTestSession);
      await tester.pumpWidget(wrapApp(auth: auth, home: const CustomerShell()));
      await settle(tester, frames: 10);
      await tester.longPress(find.byKey(const Key('thread_demo/conv-direct')));
      await settle(tester);
      for (final k in ['convMenu_toggleRead', 'convMenu_togglePin', 'convMenu_toggleMute', 'convMenu_setAlias', 'convMenu_hide', 'convMenu_delete']) {
        expect(find.byKey(Key(k)), findsOneWidget, reason: k);
      }
      expect(find.byKey(const Key('convMenu_addToGroup')), findsNothing, reason: 'khách không thêm người vào nhóm');
      await tester.tap(find.byKey(const Key('convMenu_setAlias')));
      await settle(tester);
      await tester.enterText(find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField)), 'Anh An kho');
      await tester.tap(find.text('Lưu'));
      await settle(tester, frames: 12);
      expect(backend.tenant('demo').conversations['conv-direct']!.alias, 'Anh An kho');
      expect(find.descendant(of: find.byKey(const Key('thread_demo/conv-direct')), matching: find.text('Anh An kho')), findsOneWidget);

      await tester.tap(find.byKey(const Key('thread_demo/conv-direct')));
      await settle(tester, frames: 12);
      expect(find.byType(ChatThreadScreen), findsOneWidget);
      await tester.tap(find.byKey(const Key('chatThreadHeader')));
      await settle(tester, frames: 10);
      expect(find.byType(ConnectDirectInfoScreen), findsOneWidget);
      expect(find.byKey(const Key('infoMedia')), findsOneWidget);
      await tester.tap(find.byKey(const Key('quickPin')));
      await settle(tester, frames: 10);
      expect(backend.tenant('demo').conversations['conv-direct']!.pinned, isTrue);
      expect(tester.takeException(), isNull);
    });

    testWidgets('dòng "đang nhập": có tên -> "<tên> đang nhập..."; nhân viên ẩn danh -> "Đang soạn tin..."', (tester) async {
      Future<void> show(List<String> names) => tester.pumpWidget(MaterialApp(home: Scaffold(body: ChatTypingIndicatorBar(typingNames: names))));
      await show(['Chị Lan']);
      expect(find.text('Chị Lan đang nhập...'), findsOneWidget);
      await show(['']);
      expect(find.text('Đang soạn tin...'), findsOneWidget);
      await show(['Chị Lan', '']);
      expect(find.text('Chị Lan và 1 người khác đang nhập...'), findsOneWidget);
      await show(['Chị Lan', 'Anh Tuấn']);
      expect(find.text('Chị Lan và Anh Tuấn đang nhập...'), findsOneWidget);
    });

    testWidgets('khung chat: nhóm đã giải tán khoá ô soạn; đổi tên gợi nhớ cập nhật đầu khung', (tester) async {
      await setScreen(tester, width: 400, height: 800);
      final s = ConnectServices.instance;
      final c = backend.tenant('demo').conversations['conv-direct']!;
      final b = ConnectChatThreadBackend(repository: s.staffChat, conversationId: c.id, title: 'Phạm Quốc Khách', selfId: MockConnectBackend.staffId, participants: c.participants, initialConversation: c);
      await tester.pumpWidget(wrapApp(
        auth: TestAuth(staff: true, grants: {'connect.inbox.view'}),
        home: ChatThreadScreen(conversation: connectConversationToChat(c), title: 'Phạm Quốc Khách', backend: b, toolsInMenu: true),
      ));
      await settle(tester, frames: 10);
      expect(find.byKey(const Key('chatComposerLocked')), findsNothing);
      b.applyConversation(c.copyWith(alias: 'Chị Khách VIP'));
      await settle(tester);
      expect(find.text('Chị Khách VIP'), findsWidgets);
      b.applyConversation(const ConnectConversation(id: 'conv-direct', kind: ConnectConversationKind.group, title: 'Nhóm cũ', participants: []).copyWith(dissolvedAt: DateTime.now()));
      await settle(tester);
      expect(find.byKey(const Key('chatComposerLocked')), findsOneWidget);
    });
  });
}
