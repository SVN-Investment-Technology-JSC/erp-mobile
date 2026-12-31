import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/auth/presentation/providers/auth_provider.dart';
import 'package:power_quality_analysis/features/chat/data/models/chat_models.dart';
import 'package:power_quality_analysis/features/chat/data/services/chat_message_actions_api.dart';
import 'package:power_quality_analysis/features/chat/presentation/providers/chat_provider.dart';
import 'package:power_quality_analysis/features/chat/presentation/screens/chat_saved_messages_screen.dart';
import 'package:power_quality_analysis/features/chat/presentation/screens/chat_thread_screen.dart';
import 'package:power_quality_analysis/features/chat/presentation/thread/chat_message_menu.dart';
import 'package:power_quality_analysis/features/chat/presentation/thread/chat_saved_internal.dart';
import 'package:power_quality_analysis/features/chat/presentation/thread/chat_thread_backend.dart';
import 'package:power_quality_analysis/features/chat/presentation/thread/chat_thread_parts.dart';
import 'package:power_quality_analysis/features/chat/presentation/thread/core_chat_thread_backend.dart';
import 'package:power_quality_analysis/features/chat/presentation/widgets/components/chat_conversation_actions.dart';
import 'package:power_quality_analysis/features/chat/presentation/widgets/components/chat_internal_view.dart' show ChatListMoreButton;
import 'package:provider/provider.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Máy chủ giả cho API thao tác tin (ghi lại mọi lời gọi; trả theo `METHOD path`, thiếu là 404 như máy chủ cũ).
class _Server implements HttpClientAdapter {
  _Server([Map<String, (int, Object?)>? routes]) : routes = routes ?? {};
  final Map<String, (int, Object?)> routes;
  final calls = <String>[];
  final queries = <Map<String, dynamic>>[];

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    calls.add('${options.method} ${options.path}');
    queries.add(Map.of(options.queryParameters));
    final (status, data) = routes['${options.method} ${options.path}'] ?? (404, {'message': 'Not Found'});
    return ResponseBody.fromString(data == null ? '' : jsonEncode(data), status, headers: {
      Headers.contentTypeHeader: ['application/json'],
    });
  }

  @override
  void close({bool force = false}) {}
}

ChatMessageActionsApi _api(_Server server) =>
    ChatMessageActionsApi(Dio(BaseOptions(baseUrl: 'http://x.invalid'))..httpClientAdapter = server);

class _FakeAuth extends AuthProvider {
  @override
  Future<void> init() async {}
  @override
  String? get userId => 'me';
}

class _FakeChat extends ChatProvider {
  _FakeChat({this.seeded = const []});
  final List<ChatConversation> seeded;
  int conversationLoads = 0;

  @override
  void init() {}
  @override
  Future<void> loadPeople({bool force = false}) async {}
  @override
  Future<void> loadPresence({bool silent = false}) async {}
  @override
  Future<void> loadAliases() async {}
  @override
  Future<void> loadConversations({bool silent = false}) async => conversationLoads++;
  @override
  Future<void> loadUnreadCount({bool notify = true}) async {}
  @override
  List<ChatConversation> get conversations => seeded;
}

ChatMessage _m(String id, String sender, String body, {DateTime? at, bool deleted = false, List<ChatAttachment> attachments = const [], bool? saved}) {
  final t = (at ?? DateTime.now().toUtc()).toIso8601String();
  return ChatMessage(
    id: id,
    conversationId: 'c1',
    senderId: sender,
    body: body,
    isDeleted: deleted,
    attachments: attachments,
    createdAt: t,
    updatedAt: t,
    saved: saved,
  );
}

/// Nguồn chat NỘI BỘ thật (`CoreChatThreadBackend`: khả năng menu, lưu/xoá phía tôi/chưa đọc qua API), chỉ thay phần tải tin + realtime.
class _InternalBackend extends CoreChatThreadBackend {
  _InternalBackend({required super.chat, required List<ChatMessage> messages, required super.messageActions})
    : _messages = messages,
      super(conversation: ChatConversation(id: 'c1', kind: 'direct', title: 'Lan', peerUserId: 'u2', memberIds: const ['me', 'u2'], createdAt: ''));

  final List<ChatMessage> _messages;
  final calls = <String>[];

  @override
  ChatMessagePageData? cachedPage() => null;
  @override
  Future<ChatMessagePageData> fetchPage({String? before}) async =>
      before != null ? ChatMessagePageData(messages: [], members: []) : ChatMessagePageData(messages: List.of(_messages), members: const [], hasMore: false);
  @override
  void markRead(String lastMessageId) {}
  @override
  VoidCallback subscribe(ChatThreadListener listener) => () {};
  @override
  void emitTyping(bool typing) {}
  @override
  Future<bool> remove(String messageId) async {
    calls.add('remove:$messageId');
    return true;
  }
}

Future<void> _pumpThread(WidgetTester tester, ChatThreadBackend backend, {_FakeChat? chat, double width = 420, double height = 1000}) async {
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthProvider>.value(value: _FakeAuth()),
        ChangeNotifierProvider<ChatProvider>.value(value: chat ?? _FakeChat()),
      ],
      child: MaterialApp(
        home: Builder(
          builder: (ctx) => Scaffold(
            body: TextButton(
              key: const Key('openThread'),
              onPressed: () => Navigator.of(ctx).push(MaterialPageRoute<void>(builder: (_) => ChatThreadScreen(conversation: backend.conversation, title: 'Lan', backend: backend))),
              child: const Text('mở'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.byKey(const Key('openThread')));
  await tester.pumpAndSettle();
}

/// Mã các mục của menu tin đang mở, theo thứ tự trên màn.
List<String> _menuIds(WidgetTester tester) => [
  for (final w in tester.widgetList<InkWell>(find.descendant(of: find.byKey(const Key('msgMenu')), matching: find.byType(InkWell))))
    if (w.key is ValueKey<String>) (w.key! as ValueKey<String>).value.replaceFirst('msgMenu-', ''),
];

Future<void> _closeMenu(WidgetTester tester) async {
  await tester.tapAt(const Offset(5, 5));
  await tester.pumpAndSettle();
}

void main() {
  group('menu tin nhắn dùng chung (§2)', () {
    ChatMessageMenuItems full({bool pinned = false, bool saved = false, bool recallable = true}) => ChatMessageMenuItems(
      onReact: (_) {},
      onReply: () {},
      replyLabel: 'Trả lời ảnh này',
      onForward: () {},
      onCopy: () {},
      onDownload: () {},
      downloadLabel: 'Tải xuống tất cả (2 tệp)',
      onShare: () {},
      pinned: pinned,
      onTogglePin: () {},
      saved: saved,
      onToggleSave: () {},
      onRemind: () {},
      onMarkUnread: () {},
      onEdit: () {},
      onSetGroupAvatar: () {},
      extras: [ChatMenuExtraItem(key: 'work', icon: '⚡', label: 'Biến thành…', onTap: () {})],
      onRecall: () {},
      recallable: recallable,
      recallNote: chatRecallWindowText(15),
      onHide: () {},
    );

    test('đủ mục: đúng thứ tự và chữ của spec, nhóm đỏ sau vạch ngăn', () {
      expect(chatMessageMenuLabels(full()), [
        'Trả lời ảnh này',
        'Chuyển tiếp',
        'Sao chép',
        'Tải xuống tất cả (2 tệp)',
        'Chia sẻ tệp',
        'Ghim tin nhắn',
        'Lưu tin nhắn',
        'Nhắc hẹn',
        'Đánh dấu chưa đọc',
        'Sửa tin',
        'Đặt làm ảnh nhóm',
        'Biến thành…',
        'Thu hồi',
        'Xoá chỉ ở phía tôi',
      ]);
      final rows = chatMessageMenuRows(full());
      expect(rows.danger.map((r) => r.id), ['recall', 'hide']);
      expect(rows.danger.every((r) => r.danger), isTrue);
      expect(chatMessageMenuLabels(full(pinned: true, saved: true)), containsAllInOrder(['Bỏ ghim tin nhắn', 'Bỏ lưu tin nhắn']));
    });

    test('mục không có hàm thì ẨN, thứ tự các mục còn lại giữ nguyên; thu hồi quá hạn mờ + "Quá hạn"', () {
      final some = ChatMessageMenuItems(onReply: () {}, onCopy: () {}, onMarkUnread: () {}, onHide: () {});
      expect(chatMessageMenuLabels(some), ['Trả lời', 'Sao chép', 'Đánh dấu chưa đọc', 'Xoá chỉ ở phía tôi']);
      final late = chatMessageMenuRows(full(recallable: false)).danger.first;
      expect(late.disabled, isTrue);
      expect(late.note, 'Quá hạn');
      expect(chatMessageMenuHasContent(const ChatMessageMenuItems()), isFalse);
    });

    Future<void> openMenu(WidgetTester tester, ChatMessageMenuItems items, {ThemeData? theme, double width = 400, double scale = 1}) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(MaterialApp(
        theme: theme,
        home: MediaQuery(
          data: MediaQueryData(size: Size(width, 900), textScaler: TextScaler.linear(scale)),
          child: Scaffold(body: Builder(builder: (ctx) => TextButton(onPressed: () => showChatMessageMenu(ctx, items), child: const Text('mở')))),
        ),
      ));
      await tester.tap(find.text('mở'));
      await tester.pumpAndSettle();
    }

    testWidgets('theo màu của ứng dụng (sáng/tối), hàng cảm xúc thích → giận ở đầu', (tester) async {
      final dark = ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: Colors.amber, brightness: Brightness.dark));
      await openMenu(tester, full(), theme: dark);
      final box = tester.widget<Container>(find.byKey(const Key('msgMenu'))).decoration! as BoxDecoration;
      expect(box.color, dark.colorScheme.surface);
      final label = tester.widget<Text>(find.text('Chuyển tiếp'));
      expect(label.style!.color, dark.colorScheme.onSurface);
      expect(tester.widget<Text>(find.text('Thu hồi')).style!.color, dark.colorScheme.error);
      final reactions = tester.widgetList<GestureDetector>(find.descendant(of: find.byKey(const Key('msgMenu-reactions')), matching: find.byType(GestureDetector)));
      expect([for (final g in reactions) (g.key! as ValueKey<String>).value], [for (final r in ['like', 'love', 'haha', 'wow', 'sad', 'angry']) 'msgMenu-react-$r']);
    });

    testWidgets('thu hồi quá hạn: bấm không chạy, có dòng ghi hạn', (tester) async {
      var recalled = false;
      await openMenu(tester, ChatMessageMenuItems(onRecall: () => recalled = true, recallable: false, recallNote: chatRecallWindowText(15), onHide: () {}));
      expect(find.text('Quá hạn'), findsOneWidget);
      expect(find.text('Thu hồi trong 15 phút sau khi gửi.'), findsOneWidget);
      await tester.tap(find.text('Thu hồi'));
      await tester.pumpAndSettle();
      expect(recalled, isFalse);
      expect(find.byKey(const Key('msgMenu')), findsOneWidget, reason: 'menu vẫn mở');
    });

    testWidgets('320 px, chữ 2.0: đủ mục không tràn', (tester) async {
      await openMenu(tester, full(recallable: false), width: 320, scale: 2);
      expect(tester.takeException(), isNull);
      expect(find.text('Xoá chỉ ở phía tôi'), findsOneWidget);
    });
  });

  group('dòng trạng thái tin của mình (§3)', () {
    final msg = _m('m', 'me', 'x', at: DateTime.utc(2026, 12, 30, 8));

    test('đã gửi / đã nhận / đã xem; người ẩn "Đã xem" chỉ tính là đã nhận', () {
      expect(chatOwnStatusOf(msg, [ChatMember(userId: 'u2')], 'me').status, ChatOwnStatus.sent);
      expect(chatOwnStatusOf(msg, [ChatMember(userId: 'u2', lastDeliveredAt: '2026-12-30T08:00:05Z')], 'me').status, ChatOwnStatus.delivered);
      final seen = chatOwnStatusOf(msg, [ChatMember(userId: 'u2', lastReadAt: '2026-12-30T08:01:00Z'), ChatMember(userId: 'me', lastReadAt: '2026-12-30T09:00:00Z')], 'me');
      expect(seen.status, ChatOwnStatus.seen);
      expect(seen.readers, ['u2']);
      final hidden = chatOwnStatusOf(msg, [ChatMember(userId: 'u2', lastReadAt: '2026-12-30T08:01:00Z')], 'me', showsReadReceipt: (_) => false);
      expect(hidden.status, ChatOwnStatus.delivered);
    });

    testWidgets('chữ từng trạng thái; đã xem tối đa 4 ảnh + "+N"; gửi lỗi có Gửi lại', (tester) async {
      Future<void> line(ChatOwnStatusLine w) => tester.pumpWidget(MaterialApp(home: Scaffold(body: Center(child: w))));
      await line(const ChatOwnStatusLine(status: ChatOwnStatus.sending));
      expect(find.text('Đang gửi'), findsOneWidget);
      var retried = false;
      await line(ChatOwnStatusLine(status: ChatOwnStatus.failed, onRetry: () => retried = true, onDiscard: () {}));
      expect(find.text('Gửi lỗi'), findsOneWidget);
      await tester.tap(find.text('Gửi lại'));
      expect(retried, isTrue);
      expect(find.byKey(const Key('ownStatusCheck')), findsNothing);
      await line(const ChatOwnStatusLine(status: ChatOwnStatus.sent));
      expect(find.text('Đã gửi'), findsOneWidget);
      expect(find.byKey(const Key('ownStatusCheck')), findsOneWidget, reason: 'một dấu ✓, không ✓✓');
      await line(const ChatOwnStatusLine(status: ChatOwnStatus.delivered));
      expect(find.text('Đã nhận'), findsOneWidget);
      expect(find.byKey(const Key('ownStatusCheck')), findsOneWidget);
      await line(const ChatOwnStatusLine(status: ChatOwnStatus.seen, readers: ['a', 'b', 'c', 'd', 'e', 'f']));
      expect(find.text('Đã xem'), findsOneWidget);
      expect(find.byKey(const Key('ownStatusCheck')), findsOneWidget);
      expect(find.text('+2'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 30)); // ảnh đại diện có hẹn giờ tải ảnh
    });
  });

  group('chữ tin thu hồi, gợi ý ô soạn (§3, §5)', () {
    test('thu hồi của mình / người khác / bị gỡ / tự xoá', () {
      expect(chatRecalledText(_m('a', 'me', '', deleted: true), isMe: true), 'Bạn đã thu hồi một tin nhắn');
      expect(chatRecalledText(_m('a', 'u2', '', deleted: true), isMe: false), 'Tin nhắn đã được thu hồi');
      expect(chatRecalledText(_m('a', 'u2', kChatModeratedText, deleted: true), isMe: false), 'Tin nhắn đã bị gỡ');
      expect(chatRecalledText(_m('a', 'u2', kChatAutoDeletedText, deleted: true), isMe: true), 'Tin nhắn đã tự xoá');
    });

    test('gợi ý ô soạn: "Nhập tin nhắn tới {tên}", đang sửa "Sửa tin nhắn…"', () {
      expect(chatComposerHint('Nhóm dự án ABC'), 'Nhập tin nhắn tới Nhóm dự án ABC');
      expect(chatComposerHint('Lan', editing: true), 'Sửa tin nhắn…');
      expect(chatComposerHint('  '), 'Nhập tin nhắn');
    });
  });

  group('menu một hội thoại ở danh sách (§4)', () {
    List<String> labels(({List<ConversationMenuRow> main, List<ConversationMenuRow> danger}) r) => [for (final x in [...r.main, ...r.danger]) x.label];

    test('1-1: ghim, chưa đọc, tên gợi nhớ, thêm vào nhóm, tắt thông báo, ẩn | xoá lịch sử, xoá hội thoại', () {
      expect(labels(conversationMenuRows(isUnread: false, isPinned: false, isMuted: false, canSetAlias: true, canAddToGroup: true, canClearHistory: true)), [
        'Ghim hội thoại',
        'Đánh dấu chưa đọc',
        'Đổi tên gợi nhớ',
        'Thêm vào nhóm',
        'Tắt thông báo',
        'Ẩn trò chuyện',
        'Xoá lịch sử trò chuyện',
        'Xoá hội thoại',
      ]);
    });

    test('nhóm (trưởng nhóm, đang ghim / chưa đọc / tắt thông báo): đổi tên nhóm, rời, giải tán; nhóm đỏ đúng thứ tự', () {
      final r = conversationMenuRows(isUnread: true, isPinned: true, isMuted: true, muteNote: 'đến 14:30', canRenameGroup: true, canClearHistory: true, canLeaveGroup: true, canDissolveGroup: true);
      expect(labels(r), [
        'Bỏ ghim hội thoại',
        'Đánh dấu đã đọc',
        'Đổi tên nhóm',
        'Bật thông báo',
        'Ẩn trò chuyện',
        'Xoá lịch sử trò chuyện',
        'Rời nhóm',
        'Giải tán nhóm',
        'Xoá hội thoại',
      ]);
      expect(r.danger.every((x) => x.danger), isTrue);
      expect(r.main.firstWhere((x) => x.action == ConversationMenuAction.toggleMute).note, 'đến 14:30');
    });

    testWidgets('mục riêng của nhân viên nằm SAU "Ẩn trò chuyện", TRƯỚC nhóm đỏ', (tester) async {
      tester.view.physicalSize = const Size(400, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (ctx) => TextButton(
              onPressed: () => showMessengerConversationMenuWith<String>(
                context: ctx,
                title: 'Khách A',
                isUnread: false,
                isPinned: false,
                isMuted: false,
                canSetAlias: true,
                canClearHistory: true,
                extras: const [ConversationMenuExtra(value: 'share', icon: LucideIcons.share2, label: 'Chia sẻ khách', key: Key('staffAction_share'))],
                extrasTitle: 'Phụ trách & chia sẻ',
              ),
              child: const Text('mở'),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('mở'));
      await tester.pumpAndSettle();
      double y(String key) => tester.getTopLeft(find.byKey(Key(key))).dy;
      expect(y('convMenu_togglePin'), lessThan(y('convMenu_toggleRead')));
      expect(y('convMenu_toggleMute'), lessThan(y('convMenu_hide')));
      expect(y('convMenu_hide'), lessThan(y('staffAction_share')));
      expect(y('staffAction_share'), lessThan(y('convMenu_clearHistory')));
      expect(y('convMenu_clearHistory'), lessThan(y('convMenu_delete')));
    });
  });

  group('API thao tác tin chat nội bộ', () {
    test('đúng đường dẫn / phương thức / tham số; đọc kết quả', () async {
      final server = _Server({
        'POST /api/platform/v1/chat/messages/m%201/hide': (204, null),
        'PUT /api/platform/v1/chat/messages/m1/save': (200, {'messageId': 'm1', 'saved': true, 'savedAt': '2026-12-30T08:00:00Z'}),
        'DELETE /api/platform/v1/chat/messages/m1/save': (200, {'messageId': 'm1', 'saved': false, 'savedAt': null}),
        'POST /api/platform/v1/chat/messages/m1/unread': (200, {'conversationId': 'c1', 'unreadCount': 3}),
        'GET /api/platform/v1/chat/saved-messages': (200, {
          'items': [
            {
              'message': {'id': 'm9', 'conversationId': 'c2', 'senderId': 'u2', 'body': 'Hợp đồng', 'createdAt': '2026-12-29T08:00:00Z', 'updatedAt': '2026-12-29T08:00:00Z', 'saved': true},
              'conversationId': 'c2',
              'conversationTitle': 'Nhóm kho',
              'savedAt': '2026-12-30T07:00:00Z',
            },
          ],
          'hasMore': true,
          'nextBefore': 'cur-1',
        }),
      });
      final api = _api(server);
      await api.hide('m 1');
      expect(await api.setSaved('m1', true), isTrue);
      expect(await api.setSaved('m1', false), isFalse);
      expect(await api.markUnread('m1'), 3);
      final page = await api.savedMessages(conversationId: 'c2', before: 'cur-0', limit: 20);
      expect(server.calls, [
        'POST /api/platform/v1/chat/messages/m%201/hide',
        'PUT /api/platform/v1/chat/messages/m1/save',
        'DELETE /api/platform/v1/chat/messages/m1/save',
        'POST /api/platform/v1/chat/messages/m1/unread',
        'GET /api/platform/v1/chat/saved-messages',
      ]);
      expect(server.queries.last, {'conversationId': 'c2', 'before': 'cur-0', 'limit': 20});
      expect(page.items.single.message.saved, isTrue);
      expect(page.items.single.conversationTitle, 'Nhóm kho');
      expect(page.hasMore, isTrue);
      expect(page.nextBefore, 'cur-1');
      expect(ChatMessage.fromJson({'id': 'x'}).saved, isNull, reason: 'máy chủ cũ không gửi "saved"');
    });

    test('máy chủ cũ (404/503): lời nhắn ngắn tiếng Việt, không vỡ; câu 4xx của máy chủ giữ nguyên', () async {
      final server = _Server({
        'POST /api/platform/v1/chat/messages/m1/unread': (503, {'message': 'Service Unavailable'}),
        'PUT /api/platform/v1/chat/messages/m2/save': (409, {'message': 'Đã đạt giới hạn 500 tin đã lưu.'}),
      });
      final api = _api(server);
      await expectLater(api.hide('m1'), throwsA(isA<ChatActionException>().having((e) => e.message, 'message', 'Máy chủ chưa hỗ trợ tính năng này.')));
      await expectLater(api.markUnread('m1'), throwsA(isA<ChatActionException>().having((e) => e.status, 'status', 503)));
      await expectLater(api.setSaved('m2', true), throwsA(isA<ChatActionException>().having((e) => e.message, 'message', 'Đã đạt giới hạn 500 tin đã lưu.')));
    });
  });

  group('Tin nhắn đã lưu (§6)', () {
    testWidgets('danh sách mới lưu trước; bấm một tin trả đúng hội thoại + tin; bỏ lưu', (tester) async {
      final server = _Server({
        'GET /api/platform/v1/chat/saved-messages': (200, {
          'items': [
            {
              'message': {'id': 'm9', 'conversationId': 'c2', 'senderId': 'u2', 'body': 'Hợp đồng ký rồi', 'createdAt': '2026-12-29T08:00:00Z', 'updatedAt': '2026-12-29T08:00:00Z'},
              'conversationId': 'c2',
              'savedAt': '2026-12-30T07:00:00Z',
            },
            {
              'message': {'id': 'm8', 'conversationId': 'c1', 'senderId': 'me', 'body': 'Ghi nhớ', 'createdAt': '2026-12-28T08:00:00Z', 'updatedAt': '2026-12-28T08:00:00Z'},
              'conversationId': 'c1',
              'conversationTitle': 'Lan',
              'savedAt': '2026-12-30T08:00:00Z',
            },
          ],
          'hasMore': false,
        }),
        'DELETE /api/platform/v1/chat/messages/m8/save': (200, {'messageId': 'm8', 'saved': false}),
      });
      final chat = _FakeChat(seeded: [ChatConversation(id: 'c2', kind: 'group', title: 'Nhóm kho', createdAt: '')]);
      ChatConversation? opened;
      String? openedAt;
      await tester.pumpWidget(MultiProvider(
        providers: [ChangeNotifierProvider<ChatProvider>.value(value: chat)],
        child: MaterialApp(
          home: Builder(
            builder: (ctx) => Scaffold(
              body: TextButton(
                onPressed: () => openInternalSavedMessages(
                  ctx,
                  myUserId: 'me',
                  api: _api(server),
                  fetchConversation: (_) async => null,
                  open: (_, conv, title, messageId) async {
                    opened = conv;
                    openedAt = messageId;
                  },
                ),
                child: const Text('mở'),
              ),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('mở'));
      await tester.pumpAndSettle();
      expect(find.text('Tin nhắn đã lưu'), findsOneWidget);
      // Mới lưu trước: m8 (08:00) rồi m9 (07:00); tên hội thoại tra từ danh sách khi máy chủ không gửi.
      expect(tester.getTopLeft(find.byKey(const Key('saved-m8'))).dy, lessThan(tester.getTopLeft(find.byKey(const Key('saved-m9'))).dy));
      expect(find.textContaining('Nhóm kho'), findsOneWidget);
      expect(find.textContaining('Bạn'), findsOneWidget);
      await tester.tap(find.byKey(const Key('unsave-m8')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('saved-m8')), findsNothing);
      expect(server.calls, contains('DELETE /api/platform/v1/chat/messages/m8/save'));
      await tester.tap(find.text('Hợp đồng ký rồi'));
      await tester.pumpAndSettle();
      expect(find.text('Tin nhắn đã lưu'), findsNothing);
      expect(opened?.id, 'c2');
      expect(openedAt, 'm9');
    });

    testWidgets('menu "⋯" đầu danh sách chat nội bộ: Tin nhắn đã lưu · Cài đặt chat', (tester) async {
      var saved = 0;
      var settings = 0;
      await tester.pumpWidget(MaterialApp(home: Scaffold(appBar: AppBar(actions: [ChatListMoreButton(onSaved: () => saved++, onSettings: () => settings++)]))));
      await tester.tap(find.byKey(const Key('chatListMoreButton')));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(find.text('Tin nhắn đã lưu')).dy, lessThan(tester.getTopLeft(find.text('Cài đặt chat')).dy));
      await tester.tap(find.text('Tin nhắn đã lưu'));
      await tester.pumpAndSettle();
      expect((saved, settings), (1, 0));
    });

    testWidgets('máy chủ cũ: báo lỗi ngắn trong màn, không vỡ', (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: ChatSavedMessagesScreen(sources: [InternalChatSavedSource(api: _api(_Server()), myUserId: 'me', titleOf: (_) => '', senderNameOf: (_) => '')]),
      ));
      await tester.pumpAndSettle();
      expect(find.text('Máy chủ chưa hỗ trợ tính năng này.'), findsOneWidget);
    });
  });

  group('khung chat nội bộ dùng menu chung', () {
    testWidgets('tin người khác: đủ mục chat nội bộ có (lưu, chưa đọc, xoá phía tôi); tin mình: thêm sửa + thu hồi; tin thu hồi: chỉ xoá phía tôi', (tester) async {
      final now = DateTime.now().toUtc();
      final backend = _InternalBackend(
        chat: _FakeChat(),
        messageActions: _api(_Server()),
        messages: [
          _m('m1', 'u2', 'Chào em', at: now.subtract(const Duration(hours: 2))),
          _m('m0', 'u2', '', at: now.subtract(const Duration(hours: 1)), deleted: true),
          _m('m2', 'me', 'Dạ em chào anh', at: now.subtract(const Duration(minutes: 1))),
        ],
      );
      await _pumpThread(tester, backend);
      expect(find.text('Nhập tin nhắn tới Lan'), findsOneWidget);
      expect(find.text('Tin nhắn đã được thu hồi'), findsOneWidget);

      await tester.longPress(find.text('Chào em'));
      await tester.pumpAndSettle();
      expect(_menuIds(tester), ['reply', 'forward', 'copy', 'pin', 'save', 'remind', 'unread', 'hide']);
      await _closeMenu(tester);

      await tester.tap(find.byKey(const Key('msgMore-m2')));
      await tester.pumpAndSettle();
      expect(_menuIds(tester), ['reply', 'forward', 'copy', 'pin', 'save', 'remind', 'unread', 'edit', 'recall', 'hide']);
      await _closeMenu(tester);

      await tester.longPress(find.byKey(const Key('recalled-m0')));
      await tester.pumpAndSettle();
      expect(_menuIds(tester), ['hide']);
      expect(find.byKey(const Key('msgMenu-reactions')), findsNothing);
      await _closeMenu(tester);
      // Dòng trạng thái chỉ dưới tin cuối của mình.
      expect(find.byKey(const Key('ownStatus-m2')), findsOneWidget);
      expect(find.text('Đã gửi'), findsOneWidget);
    });

    testWidgets('lưu tin (PUT save) → "Bỏ lưu tin nhắn"; xoá phía tôi hỏi lại rồi gọi hide; viền vàng khi mở menu', (tester) async {
      final server = _Server({
        'PUT /api/platform/v1/chat/messages/m1/save': (200, {'messageId': 'm1', 'saved': true, 'savedAt': '2026-12-30T08:00:00Z'}),
        'POST /api/platform/v1/chat/messages/m1/hide': (204, null),
      });
      final backend = _InternalBackend(chat: _FakeChat(), messageActions: _api(server), messages: [_m('m1', 'u2', 'Chào em')]);
      await _pumpThread(tester, backend);
      await tester.longPress(find.text('Chào em'));
      await tester.pumpAndSettle();
      final bubble = find.ancestor(of: find.text('Chào em'), matching: find.byType(Container)).first;
      expect(((tester.widget<Container>(bubble).decoration as BoxDecoration?)?.border as Border?)?.top.width, 3, reason: 'viền vàng khi menu mở');
      await tester.tap(find.text('Lưu tin nhắn'));
      await tester.pumpAndSettle();
      expect(server.calls, ['PUT /api/platform/v1/chat/messages/m1/save']);
      expect(find.text('Đã lưu tin nhắn.'), findsOneWidget);

      await tester.longPress(find.text('Chào em'));
      await tester.pumpAndSettle();
      expect(find.text('Bỏ lưu tin nhắn'), findsOneWidget);
      await tester.tap(find.text('Xoá chỉ ở phía tôi'));
      await tester.pumpAndSettle();
      expect(find.text('Xoá tin nhắn ở phía bạn?'), findsOneWidget);
      expect(find.text('Tin chỉ mất ở phía bạn, người khác vẫn thấy.'), findsOneWidget);
      await tester.tap(find.byKey(const Key('msgConfirm')));
      await tester.pumpAndSettle();
      expect(server.calls.last, 'POST /api/platform/v1/chat/messages/m1/hide');
      expect(find.text('Chào em'), findsNothing);
    });

    testWidgets('máy chủ cũ 404: "Đánh dấu chưa đọc" báo lỗi ngắn, không đóng khung; tin đã lưu theo "saved" của máy chủ', (tester) async {
      final backend = _InternalBackend(chat: _FakeChat(), messageActions: _api(_Server()), messages: [_m('m1', 'u2', 'Chào em', saved: true)]);
      await _pumpThread(tester, backend);
      await tester.longPress(find.text('Chào em'));
      await tester.pumpAndSettle();
      expect(find.text('Bỏ lưu tin nhắn'), findsOneWidget);
      await tester.tap(find.text('Đánh dấu chưa đọc'));
      await tester.pumpAndSettle();
      expect(find.text('Máy chủ chưa hỗ trợ tính năng này.'), findsOneWidget);
      expect(find.byType(ChatThreadScreen), findsOneWidget);
    });

    testWidgets('đánh dấu chưa đọc thành công: đóng khung, danh sách tải lại', (tester) async {
      final chat = _FakeChat();
      final server = _Server({'POST /api/platform/v1/chat/messages/m1/unread': (200, {'conversationId': 'c1', 'unreadCount': 1})});
      final backend = _InternalBackend(chat: chat, messageActions: _api(server), messages: [_m('m1', 'u2', 'Chào em')]);
      await _pumpThread(tester, backend);
      await tester.longPress(find.text('Chào em'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Đánh dấu chưa đọc'));
      await tester.pumpAndSettle();
      expect(find.byType(ChatThreadScreen), findsNothing);
      expect(chat.conversationLoads, greaterThan(0));
    });

    testWidgets('thu hồi: hộp xác nhận theo chuẩn, tin của mình hiện "Bạn đã thu hồi một tin nhắn"', (tester) async {
      final backend = _InternalBackend(chat: _FakeChat(), messageActions: _api(_Server()), messages: [_m('m2', 'me', 'Gửi nhầm')]);
      await _pumpThread(tester, backend);
      await tester.longPress(find.text('Gửi nhầm'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Thu hồi'));
      await tester.pumpAndSettle();
      expect(find.text('Thu hồi tin nhắn?'), findsOneWidget);
      backend._messages[0] = _m('m2', 'me', '', deleted: true);
      await tester.tap(find.byKey(const Key('msgConfirm')));
      await tester.pumpAndSettle();
      expect(backend.calls, ['remove:m2']);
      expect(find.text('Bạn đã thu hồi một tin nhắn'), findsOneWidget);
    });

    testWidgets('320 px, chữ 2.0: khung chat + menu không tràn', (tester) async {
      final backend = _InternalBackend(chat: _FakeChat(), messageActions: _api(_Server()), messages: [_m('m2', 'me', 'Một tin khá dài để thử xuống dòng ở màn hẹp')]);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await _pumpThread(tester, backend, width: 320, height: 800);
      await tester.tap(find.byKey(const Key('msgMore-m2')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('msgMenu')), findsOneWidget);
    });
  });
}
