import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/features/auth/presentation/providers/auth_provider.dart';
import 'package:power_quality_analysis/features/chat/data/models/chat_models.dart';
import 'package:power_quality_analysis/features/chat/data/services/chat_draft_store.dart';
import 'package:power_quality_analysis/features/chat/data/services/chat_message_actions_api.dart';
import 'package:power_quality_analysis/features/chat/presentation/providers/chat_provider.dart';
import 'package:power_quality_analysis/features/chat/presentation/screens/chat_thread_screen.dart';
import 'package:power_quality_analysis/features/chat/presentation/thread/chat_thread_backend.dart';
import 'package:power_quality_analysis/features/chat/presentation/thread/core_chat_thread_backend.dart';
import 'package:power_quality_analysis/features/chat/presentation/widgets/components/chat_conversation_actions.dart';
import 'package:power_quality_analysis/features/connect/data/connect_chat_mapper.dart';
import 'package:power_quality_analysis/features/connect/data/connect_services.dart';
import 'package:power_quality_analysis/features/connect/data/mock/mock_connect_backend.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_models.dart';
import 'package:power_quality_analysis/features/connect/presentation/chat/connect_chat_thread_backend.dart';
import 'package:power_quality_analysis/features/connect/presentation/chat/connect_composer_triggers.dart';
import 'package:power_quality_analysis/features/connect/presentation/chat/connect_conversation_menu.dart';
import 'package:power_quality_analysis/features/connect/presentation/shell/customer_shell.dart';
import 'package:provider/provider.dart';

import 'connect_test_support.dart';

class _MeAuth extends AuthProvider {
  @override
  Future<void> init() async {}
  @override
  String? get userId => 'me';
}

/// Nguồn chat NỘI BỘ thật (khả năng menu của `CoreChatThreadBackend`), chỉ thay phần tải tin + realtime.
class _InternalBackend extends CoreChatThreadBackend {
  _InternalBackend({required super.chat, required this.messages})
    : super(
        conversation: ChatConversation(id: 'c1', kind: 'direct', title: 'Lan', peerUserId: 'u2', memberIds: const ['me', 'u2'], createdAt: ''),
        messageActions: ChatMessageActionsApi(Dio(BaseOptions(baseUrl: 'http://x.invalid'))),
      );

  final List<ChatMessage> messages;

  @override
  ChatMessagePageData? cachedPage() => null;
  @override
  Future<ChatMessagePageData> fetchPage({String? before}) async =>
      before != null ? ChatMessagePageData(messages: [], members: []) : ChatMessagePageData(messages: List.of(messages), members: const [], hasMore: false);
  @override
  void markRead(String lastMessageId) {}
  @override
  VoidCallback subscribe(ChatThreadListener listener) => () {};
  @override
  void emitTyping(bool typing) {}
}

/// Mã các mục của menu tin đang mở, theo thứ tự trên màn.
List<String> _menuIds(WidgetTester tester) => [
  for (final w in tester.widgetList<InkWell>(find.descendant(of: find.byKey(const Key('msgMenu')), matching: find.byType(InkWell))))
    if (w.key is ValueKey<String>) (w.key! as ValueKey<String>).value.replaceFirst('msgMenu-', ''),
];

void main() {
  connectTestSetUpAll();

  late MockConnectBackend backend;

  setUp(() async {
    backend = await setUpConnectEnv();
    ChatDraftStore.instance.bind(userId: 'reset', tenantId: 'reset');
    ConnectComposerTriggers.reset();
  });

  Future<void> openConnect(WidgetTester tester, String conversationId) async {
    await setScreen(tester, width: 420, height: 1100);
    final repo = ConnectServices.instance.customerChat;
    final conv = (await repo.listConversations()).firstWhere((c) => c.id == conversationId);
    final auth = TestAuth();
    await auth.addWalletSession(kTestSession);
    final be = ConnectChatThreadBackend(repository: repo, conversationId: conv.id, title: conv.title, selfId: 'cust-1', participants: conv.participants, isGroup: conv.isGroup);
    await tester.pumpWidget(wrapApp(auth: auth, home: ChatThreadScreen(key: UniqueKey(), conversation: connectConversationToChat(conv), title: conv.title, backend: be)));
    await tester.pumpAndSettle();
  }

  Future<void> openInternal(WidgetTester tester, List<ChatMessage> messages) async {
    await setScreen(tester, width: 420, height: 1100);
    final chat = FakeChatProvider();
    await tester.pumpWidget(MultiProvider(
      key: UniqueKey(),
      providers: [
        ChangeNotifierProvider<AuthProvider>.value(value: _MeAuth()),
        ChangeNotifierProvider<ChatProvider>.value(value: chat),
      ],
      child: MaterialApp(home: ChatThreadScreen(key: UniqueKey(), conversation: ChatConversation(id: 'c1', kind: 'direct', title: 'Lan', createdAt: ''), title: 'Lan', backend: _InternalBackend(chat: chat, messages: messages))),
    ));
    await tester.pumpAndSettle();
  }

  Future<void> closeMenu(WidgetTester tester) async {
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
  }

  ChatMessage msg(String id, String sender, String body, DateTime at, {bool deleted = false}) =>
      ChatMessage(id: id, conversationId: 'c1', senderId: sender, body: body, isDeleted: deleted, createdAt: at.toIso8601String(), updatedAt: at.toIso8601String());

  testWidgets('CÙNG một menu tin cho chat nội bộ và kênh khách (tin người khác, tin của mình, tin đã thu hồi): mục, thứ tự, chữ', (tester) async {
    // Kênh khách (khách, nhóm): tin của người khác, rồi tin mình vừa gửi.
    await openConnect(tester, 'conv-group');
    await tester.longPress(find.text('Mai mấy giờ giao hàng vậy anh?'));
    await tester.pumpAndSettle();
    final connectOther = _menuIds(tester);
    final connectOtherLabels = [for (final id in connectOther) tester.widget<Text>(find.descendant(of: find.byKey(Key('msgMenu-$id')), matching: find.byType(Text)).first).data];
    expect(find.byKey(const Key('msgMenu-reactions')), findsOneWidget);
    await closeMenu(tester);
    await tester.enterText(find.byType(TextField).last, 'Tin vừa gửi');
    await tester.tap(find.byIcon(LucideIcons.send));
    await tester.pumpAndSettle();
    await tester.longPress(find.text('Tin vừa gửi'));
    await tester.pumpAndSettle();
    final connectOwn = _menuIds(tester);
    await closeMenu(tester);

    // Chat nội bộ (1-1): cùng loại tin.
    final now = DateTime.now().toUtc();
    await openInternal(tester, [
      msg('a1', 'u2', 'Tin của người khác', now.subtract(const Duration(hours: 1))),
      msg('a0', 'u2', '', now.subtract(const Duration(minutes: 30)), deleted: true),
      msg('a2', 'me', 'Tin của mình', now.subtract(const Duration(minutes: 1))),
    ]);
    await tester.longPress(find.text('Tin của người khác'));
    await tester.pumpAndSettle();
    final internalOther = _menuIds(tester);
    final internalOtherLabels = [for (final id in internalOther) tester.widget<Text>(find.descendant(of: find.byKey(Key('msgMenu-$id')), matching: find.byType(Text)).first).data];
    expect(find.byKey(const Key('msgMenu-reactions')), findsOneWidget);
    await closeMenu(tester);
    await tester.longPress(find.text('Tin của mình'));
    await tester.pumpAndSettle();
    final internalOwn = _menuIds(tester);
    await closeMenu(tester);
    await tester.longPress(find.byKey(const Key('recalled-a0')));
    await tester.pumpAndSettle();
    final internalRecalled = _menuIds(tester);

    expect(internalOther, ['reply', 'forward', 'copy', 'pin', 'save', 'remind', 'unread', 'hide']);
    expect(connectOther, internalOther);
    expect(connectOtherLabels, internalOtherLabels);
    expect(internalOwn, ['reply', 'forward', 'copy', 'pin', 'save', 'remind', 'unread', 'edit', 'recall', 'hide']);
    expect(connectOwn, internalOwn);
    expect(internalRecalled, ['hide']);
  });

  testWidgets('kênh khách: tin đã thu hồi chỉ còn "Xoá chỉ ở phía tôi"; giờ trong bong bóng, không có ✔; chữ thu hồi như chat nội bộ', (tester) async {
    final t = backend.tenant('demo');
    final m = t.messages['conv-group']!.first;
    t.messages['conv-group']![0] = ConnectMessage(id: m.id, conversationId: m.conversationId, senderId: m.senderId, body: '', createdAt: m.createdAt, isDeleted: true);
    await openConnect(tester, 'conv-group');
    expect(find.text('Tin nhắn đã được thu hồi'), findsOneWidget);
    expect(find.textContaining('✔'), findsNothing);
    await tester.longPress(find.byKey(Key('recalled-${m.id}')));
    await tester.pumpAndSettle();
    expect(_menuIds(tester), ['hide']);
  });

  group('menu hội thoại ở danh sách (§4): cùng bộ dựng cho chat nội bộ và kênh khách', () {
    List<String> labelsOf(ConnectMenuSpec s) => [
      for (final r in () {
        final rows = conversationMenuRows(
          isUnread: s.isUnread,
          isPinned: s.isPinned,
          isMuted: s.isMuted,
          canSetAlias: s.canSetAlias,
          canRenameGroup: s.canRenameGroup,
          canAddToGroup: s.canAddToGroup,
          canClearHistory: s.canClearHistory,
          canLeaveGroup: s.canLeaveGroup,
          canDissolveGroup: s.canDissolveGroup,
        );
        return [...rows.main, ...rows.danger];
      }())
        r.label,
    ];

    test('khách 1-1, khách trong nhóm (phó nhóm), trưởng nhóm, nhân viên 1-1 với khách', () {
      const direct = ConnectConversation(id: 'd', kind: ConnectConversationKind.direct, title: 'An', participants: [], unreadCount: 1);
      expect(labelsOf(connectConversationMenuSpec(direct, staffSide: false)), [
        'Ghim hội thoại',
        'Đánh dấu đã đọc',
        'Đổi tên gợi nhớ',
        'Tắt thông báo',
        'Ẩn trò chuyện',
        'Xoá lịch sử trò chuyện',
        'Xoá hội thoại',
      ]);
      const group = ConnectConversation(id: 'g', kind: ConnectConversationKind.group, title: 'Nhóm', participants: [], canLeave: true, myRole: ConnectRole.deputy);
      expect(labelsOf(connectConversationMenuSpec(group, staffSide: false)), [
        'Ghim hội thoại',
        'Đánh dấu chưa đọc',
        'Đổi tên nhóm',
        'Tắt thông báo',
        'Ẩn trò chuyện',
        'Xoá lịch sử trò chuyện',
        'Rời nhóm',
        'Xoá hội thoại',
      ]);
      const owner = ConnectConversation(id: 'g', kind: ConnectConversationKind.group, title: 'Nhóm', participants: [], canLeave: true, myRole: ConnectRole.owner);
      expect(labelsOf(connectConversationMenuSpec(owner, staffSide: false)), containsAllInOrder(['Rời nhóm', 'Giải tán nhóm', 'Xoá hội thoại']));
      expect(labelsOf(connectConversationMenuSpec(owner, staffSide: false, groupManage: false)), isNot(contains('Giải tán nhóm')));
      expect(labelsOf(connectConversationMenuSpec(direct, staffSide: true, canAddToGroup: true)), containsAllInOrder(['Đổi tên gợi nhớ', 'Thêm vào nhóm', 'Tắt thông báo']));
    });

    testWidgets('khách: vuốt trái dòng hội thoại lộ "Xoá" (như chat nội bộ), bấm hỏi lại rồi xoá phía mình', (tester) async {
      await setScreen(tester, width: 400, height: 900);
      final auth = TestAuth();
      await auth.addWalletSession(kTestSession);
      await tester.pumpWidget(wrapApp(auth: auth, home: const CustomerShell(initialTab: CustomerTab.chat)));
      await settle(tester, frames: 10);
      final row = find.byKey(const Key('thread_demo/conv-direct'));
      expect(row, findsOneWidget);
      await tester.drag(row, const Offset(-160, 0));
      await settle(tester);
      expect(find.byKey(const Key('swipeDelete-demo/conv-direct')), findsOneWidget);
      await tester.tap(find.byKey(const Key('swipeDelete-demo/conv-direct')));
      await settle(tester);
      expect(find.text('Xoá hội thoại?'), findsOneWidget);
      await tester.tap(find.byKey(const Key('confirmDeleteConversation')));
      await settle(tester, frames: 12);
      expect(backend.calls, contains(contains('delete')));
    });

    testWidgets('khách: menu nhấn giữ nhóm có Xoá lịch sử / Rời nhóm, thứ tự như chat nội bộ', (tester) async {
      await setScreen(tester, width: 400, height: 1200);
      final auth = TestAuth();
      await auth.addWalletSession(kTestSession);
      await tester.pumpWidget(wrapApp(auth: auth, home: const CustomerShell(initialTab: CustomerTab.chat)));
      await settle(tester, frames: 10);
      await tester.longPress(find.byKey(const Key('thread_demo/conv-group')));
      await settle(tester);
      double y(String key) => tester.getTopLeft(find.byKey(Key(key))).dy;
      for (final pair in [
        ('convMenu_togglePin', 'convMenu_toggleRead'),
        ('convMenu_toggleRead', 'convMenu_renameGroup'),
        ('convMenu_renameGroup', 'convMenu_toggleMute'),
        ('convMenu_toggleMute', 'convMenu_hide'),
        ('convMenu_hide', 'convMenu_clearHistory'),
        ('convMenu_clearHistory', 'convMenu_leave'),
        ('convMenu_leave', 'convMenu_delete'),
      ]) {
        expect(y(pair.$1), lessThan(y(pair.$2)), reason: '${pair.$1} trước ${pair.$2}');
      }
      expect(find.byKey(const Key('convMenu_dissolve')), findsNothing, reason: 'phó nhóm không giải tán');
      await tester.tap(find.byKey(const Key('convMenu_leave')));
      await settle(tester);
      await tester.tap(find.byKey(const Key('confirmLeave')));
      await settle(tester, frames: 12);
      expect(backend.calls, contains(contains('leave')));
    });
  });
}
