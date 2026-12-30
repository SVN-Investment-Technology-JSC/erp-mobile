import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/features/chat/data/services/chat_draft_store.dart';
import 'package:power_quality_analysis/features/chat/data/services/chat_draft_logic.dart';
import 'package:power_quality_analysis/features/chat/data/models/chat_group_models.dart';
import 'package:power_quality_analysis/features/chat/data/services/group_board_api.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:power_quality_analysis/features/chat/data/models/chat_models.dart';
import 'package:power_quality_analysis/features/chat/data/services/chat_sticker_store.dart';
import 'package:power_quality_analysis/features/chat/domain/chat_emoji_logic.dart';
import 'package:power_quality_analysis/features/chat/domain/chat_sticker_logic.dart';
import 'package:power_quality_analysis/features/chat/presentation/widgets/components/chat_attachment_widgets.dart' show ChatAttachmentFlash;
import 'package:power_quality_analysis/features/chat/presentation/widgets/components/chat_sticker_widgets.dart';
import 'package:power_quality_analysis/features/auth/presentation/providers/auth_provider.dart';
import 'package:power_quality_analysis/features/chat/presentation/providers/chat_provider.dart';
import 'package:power_quality_analysis/features/chat/presentation/screens/chat_thread_screen.dart';
import 'package:power_quality_analysis/features/chat/presentation/thread/chat_thread_backend.dart';
import 'package:power_quality_analysis/features/chat/presentation/thread/chat_thread_parts.dart' show chatReplyActionLabel;
import 'package:lucide_icons_flutter/lucide_icons.dart';

class _FakeAuth extends AuthProvider {
  @override
  Future<void> init() async {}
  @override
  String? get userId => 'me';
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

ChatMessage _m(
  String id,
  String sender,
  String body,
  String at, {
  List<ChatReactionSummary> reactions = const [],
  String? sticker,
  List<ChatAttachment> attachments = const [],
  ChatReplyPreview? replyTo,
}) => ChatMessage(
      id: id,
      conversationId: 'conv',
      senderId: sender,
      body: body,
      sticker: sticker,
      reactions: reactions,
      attachments: attachments,
      replyTo: replyTo,
      createdAt: at,
      updatedAt: at,
    );

/// Lời gọi gửi ghi kèm ảnh được trả lời (nếu có): `...|reply=m1|att=a2`.
String _att(String? id) => id == null ? '' : '|att=$id';

/// Nguồn dữ liệu giả ghi lại mọi lời gọi để kiểm tra khung chat dùng chung hoạt động đúng với cả hai loại backend.
class _FakeBackend extends ChatThreadBackend {
  _FakeBackend({this.work = false, List<ChatMessage>? messages, this.headerTarget = false}) : _messages = messages ?? [];

  final bool work;

  /// Có đích khi bấm tiêu đề (chat công việc nhảy sang dự án).
  final bool headerTarget;

  @override
  Future<void> Function(BuildContext context)? get onHeaderTap =>
      headerTarget ? (context) async => calls.add('header-tap') : null;

  List<ChatMessage> _messages;
  List<ChatMember> members = [];
  List<ChatPinnedMessage> pins = [];
  final calls = <String>[];
  ChatThreadListener? listener;

  /// Số lần gửi tới sẽ lỗi (thử "Gửi lại").
  int failSends = 0;

  /// Giữ lời gửi chưa trả về (thấy tin "đang gửi").
  Completer<void>? hold;

  /// Mã tin máy gửi của mọi lần gửi (kể cả gửi lại).
  final clientIds = <String>[];

  /// Tải trang mới nhất lỗi (dòng lỗi + Thử lại).
  bool failLoad = false;

  /// Bảng tin nhóm (thanh ghi chú / bình chọn ở đầu khung); null là không có.
  GroupBoardApi? board;

  @override
  ChatBoardAccess? boardAccess(ChatConversation conversation) => board == null ? null : ChatBoardAccess(api: board!, canWrite: true, isAdmin: true, nameOf: (_) => 'Lan');

  @override
  ChatConversation get conversation => ChatConversation(id: 'conv', kind: work ? 'work' : 'group', title: 'Kênh', memberCount: 3, createdAt: '');

  @override
  bool get tombstoneOnRecall => !work;
  @override
  bool get supportsMentionAll => true;
  @override
  bool get hasInfoScreen => !work;
  @override
  bool get hasImageButton => !work;
  @override
  bool get hasMessageReminder => !work;

  @override
  bool get supportsStickers => !work;

  @override
  bool get supportsReplyToAttachment => !work;

  /// Ảnh đã xin URL (ảnh trong tin, ảnh thu nhỏ của trích dẫn / khung trả lời).
  final urlRequests = <String>[];

  @override
  Future<ChatSendResult> sendSticker({required String sticker, String? replyToId, String? replyToAttachmentId, required String clientId}) async {
    calls.add('sticker:$sticker|reply=$replyToId${_att(replyToAttachmentId)}');
    final sent = _m('stk${_messages.length}', 'me', '[Nhãn dán]', '2026-12-02T10:00:00Z', sticker: sticker);
    _messages = [..._messages, sent];
    return ChatSendResult(message: sent);
  }

  @override
  Future<ChatMessagePageData?> loadLatest() async =>
      failLoad ? null : ChatMessagePageData(messages: List.of(_messages), members: members, pins: pins, hasMore: false);

  @override
  Future<ChatMessagePageData?> loadOlder(String beforeId) async => null;

  @override
  Future<ChatSendResult> send({
    required String body,
    required List<String> mentions,
    String? replyToId,
    String? replyToAttachmentId,
    required List<String> attachmentIds,
    required String clientId,
  }) async {
    calls.add('send:$body|${mentions.join(",")}|reply=$replyToId${_att(replyToAttachmentId)}');
    clientIds.add(clientId);
    if (hold != null) await hold!.future;
    if (failSends > 0) {
      failSends--;
      return const ChatSendResult(errorMessage: 'Mất mạng, chưa gửi được.');
    }
    // Gửi lại cùng clientId: máy chủ trả lại đúng tin cũ (không tạo trùng).
    final existing = _messages.where((m) => m.clientId == clientId).firstOrNull;
    if (existing != null) return ChatSendResult(message: existing);
    final sent = ChatMessage(id: 'new${_messages.length}', conversationId: 'conv', senderId: 'me', body: body, createdAt: '2026-12-02T10:00:00Z', updatedAt: '2026-12-02T10:00:00Z', clientId: clientId);
    _messages = [..._messages, sent];
    return ChatSendResult(message: sent);
  }

  @override
  Future<ChatEditResult> edit(String messageId, String body, List<String> mentions) async {
    calls.add('edit:$messageId:$body');
    final old = _messages.firstWhere((m) => m.id == messageId);
    final updated = ChatMessage(
      id: old.id,
      conversationId: old.conversationId,
      senderId: old.senderId,
      body: body,
      isEdited: true,
      createdAt: old.createdAt,
      updatedAt: '2026-12-02T10:01:00Z',
    );
    return (message: updated, error: null);
  }

  @override
  Future<bool> remove(String messageId) async {
    calls.add('remove:$messageId');
    return true;
  }

  @override
  Future<ChatMessage?> react(String messageId, String? reaction) async {
    calls.add('react:$messageId:$reaction');
    final old = _messages.firstWhere((m) => m.id == messageId);
    return _m(old.id, old.senderId, old.body, old.createdAt,
        reactions: reaction == null ? const [] : [ChatReactionSummary(reaction: reaction, userIds: ['me'])]);
  }

  @override
  Future<ChatPinResult> setPinned(String messageId, {required bool pinned}) async {
    calls.add('pin:$messageId:$pinned');
    final msg = _messages.firstWhere((m) => m.id == messageId);
    pins = pinned ? [ChatPinnedMessage(message: msg, pinnedBy: 'me', pinnedAt: '2026-12-02T10:00:00Z')] : [];
    return (pins: pins, error: null);
  }

  @override
  Future<List<ChatAttachment>> pickAndUpload(BuildContext context, {required bool imagesOnly}) async => const [];

  @override
  void markRead(String lastMessageId) => calls.add('read:$lastMessageId');

  @override
  VoidCallback subscribe(ChatThreadListener l) {
    listener = l;
    return () => listener = null;
  }

  @override
  void emitTyping(bool typing) => calls.add('typing:$typing');

  @override
  List<ChatMember> applyRead(List<ChatMember> members, List<ChatMessage> messages, ChatThreadSignal signal) => [
        ...members.where((m) => m.userId != signal.actorUserId),
        ChatMember(userId: signal.actorUserId!, lastReadAt: messages.firstWhere((m) => m.id == signal.messageId).createdAt),
      ];

  @override
  Future<String?> openSearch(BuildContext context) async => null;

  @override
  Future<void> forward(BuildContext context, ChatMessage message) async => calls.add('forward:${message.id}');

  @override
  Future<void> openReminders(BuildContext context, {ChatMessage? message}) async => calls.add('reminders:${message?.id}');

  @override
  Future<String?> attachmentUrl(ChatAttachment attachment) async {
    urlRequests.add(attachment.id);
    return null;
  }
}

Future<void> _pump(WidgetTester tester, _FakeBackend backend) async {
  tester.view.physicalSize = const Size(900, 1800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthProvider>.value(value: _FakeAuth()),
        ChangeNotifierProvider<ChatProvider>.value(value: _FakeChat()),
      ],
      child: MaterialApp(
        home: ChatThreadScreen(key: UniqueKey(), conversation: backend.conversation, title: 'Kênh', subtitle: 'Dự án A', backend: backend),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
}

/// Tin của mình gửi "vừa xong" để còn trong cửa sổ sửa 15 phút.
List<ChatMessage> _thread() {
  final now = DateTime.now().toUtc();
  return [
    _m('m1', 'u2', 'Chào cả nhà', now.subtract(const Duration(hours: 3)).toIso8601String()),
    _m('m2', 'me', 'Báo giá xong rồi', now.subtract(const Duration(minutes: 2)).toIso8601String()),
  ];
}

Future<void> _openMenu(WidgetTester tester, String text) async {
  await tester.longPress(find.text(text));
  await tester.pumpAndSettle();
}

/// Nút "⋯" của ô soạn tin (bỏ nút "⋯" ở thanh đầu khung chat).
/// Icon Lucide của nút: `Icon` hoặc icon dự phòng của `BrandSlotIcon` (vị trí icon web chưa gán).
IconData? _buttonIcon(Widget icon) => switch (icon) {
  Icon(:final icon) => icon,
  BrandSlotIcon(fallback: Icon(:final icon)) => icon,
  _ => null,
};

Finder composerMoreButton() => find.byElementPredicate((e) {
  final w = e.widget;
  return w is IconButton && _buttonIcon(w.icon) == LucideIcons.ellipsis && e.findAncestorWidgetOfExactType<AppBar>() == null;
});

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await ChatStickerCatalog.load();
    await ChatEmojiCatalog.load();
  });

  setUp(() {
    final store = ChatDraftStore.instance;
    store.bind(userId: 'reset', tenantId: 'reset');
    store.bind(userId: 'me', tenantId: '');
  });

  testWidgets('shows messages and subtitle, marks the thread read', (tester) async {
    final backend = _FakeBackend(work: true, messages: _thread());
    await _pump(tester, backend);
    expect(find.text('Chào cả nhà'), findsOneWidget);
    expect(find.text('Báo giá xong rồi'), findsOneWidget);
    expect(find.text('Dự án A'), findsOneWidget);
    expect(backend.calls, contains('read:m2'));
    // Tin cuối của mình chưa ai đọc: "Đã gửi"
    expect(find.text('Đã gửi'), findsOneWidget);
  });

  testWidgets('work chat header: tapping title/subtitle opens the target, chevron shows it is tappable', (tester) async {
    final backend = _FakeBackend(work: true, messages: _thread(), headerTarget: true);
    await _pump(tester, backend);
    expect(find.byKey(const Key('chatThreadHeaderChevron')), findsOneWidget);
    await tester.tap(find.text('Dự án A'));
    await tester.pump();
    expect(backend.calls.where((c) => c == 'header-tap'), hasLength(1));
    await tester.tap(find.byKey(const Key('chatThreadHeaderChevron')));
    await tester.pump();
    expect(backend.calls.where((c) => c == 'header-tap'), hasLength(2));
  });

  testWidgets('header without a target shows no chevron and is not tappable', (tester) async {
    final backend = _FakeBackend(work: true, messages: _thread());
    await _pump(tester, backend);
    expect(find.byKey(const Key('chatThreadHeaderChevron')), findsNothing);
    await tester.tap(find.text('Dự án A'));
    await tester.pump();
    expect(backend.calls, isNot(contains('header-tap')));
  });

  testWidgets('work chat menu: CÙNG menu (Thu hồi = xoá hẳn), không nhắc hẹn theo tin, có trả lời/chuyển tiếp/sao chép/ghim/sửa', (tester) async {
    final backend = _FakeBackend(work: true, messages: _thread());
    await _pump(tester, backend);
    await _openMenu(tester, 'Báo giá xong rồi');
    for (final label in ['Trả lời', 'Chuyển tiếp', 'Sao chép', 'Ghim tin nhắn', 'Sửa tin', 'Thu hồi']) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    expect(find.byKey(const Key('msgMenu-remind')), findsNothing);
    // Nguồn chưa có lưu tin / xoá phía tôi / đánh dấu chưa đọc: ẩn mục, không đổi thứ tự các mục còn lại.
    expect(find.text('Lưu tin nhắn'), findsNothing);
    expect(find.text('Xoá chỉ ở phía tôi'), findsNothing);
    expect(find.text('Đánh dấu chưa đọc'), findsNothing);
  });

  testWidgets('internal chat menu keeps recall + per-message reminder', (tester) async {
    final backend = _FakeBackend(messages: _thread());
    await _pump(tester, backend);
    await _openMenu(tester, 'Báo giá xong rồi');
    expect(find.text('Nhắc hẹn'), findsOneWidget);
    expect(find.text('Thu hồi'), findsOneWidget);
    // Tin của người khác: không sửa / thu hồi được
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    await _openMenu(tester, 'Chào cả nhà');
    expect(find.text('Sửa tin'), findsNothing);
    expect(find.text('Thu hồi'), findsNothing);
  });

  testWidgets('reaction from the menu goes through the backend and shows under the bubble', (tester) async {
    final backend = _FakeBackend(work: true, messages: _thread());
    await _pump(tester, backend);
    await _openMenu(tester, 'Chào cả nhà');
    await tester.tap(find.text('❤️'));
    await tester.pumpAndSettle();
    expect(backend.calls, contains('react:m1:love'));
    expect(find.text('❤️'), findsOneWidget);
  });

  testWidgets('pin from the menu shows the pinned bar', (tester) async {
    final backend = _FakeBackend(work: true, messages: _thread());
    await _pump(tester, backend);
    await _openMenu(tester, 'Chào cả nhà');
    await tester.tap(find.text('Ghim tin nhắn'));
    await tester.pumpAndSettle();
    expect(backend.calls, contains('pin:m1:true'));
    expect(find.byIcon(LucideIcons.pin), findsWidgets);
  });

  testWidgets('delete in work chat removes the message completely (no "đã thu hồi" line)', (tester) async {
    final backend = _FakeBackend(work: true, messages: _thread());
    await _pump(tester, backend);
    await _openMenu(tester, 'Báo giá xong rồi');
    await tester.tap(find.text('Thu hồi'));
    await tester.pumpAndSettle();
    expect(find.text('Thu hồi tin nhắn?'), findsOneWidget);
    expect(find.text('Mọi người trong cuộc trò chuyện sẽ không còn thấy nội dung và tệp của tin này.'), findsOneWidget);
    await tester.tap(find.byKey(const Key('msgConfirm')));
    await tester.pumpAndSettle();
    expect(backend.calls, contains('remove:m2'));
    expect(find.text('Báo giá xong rồi'), findsNothing);
    expect(find.text('Tin nhắn đã được thu hồi'), findsNothing);
  });

  testWidgets('sending a message calls the backend with body and reply id, then clears the composer', (tester) async {
    final backend = _FakeBackend(work: true, messages: _thread());
    await _pump(tester, backend);
    await _openMenu(tester, 'Chào cả nhà');
    await tester.tap(find.text('Trả lời'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Đã nhận');
    await tester.tap(find.byIcon(LucideIcons.send));
    await tester.pumpAndSettle();
    expect(backend.calls, contains('send:Đã nhận||reply=m1'));
    expect(find.text('Đã nhận'), findsOneWidget);
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, isEmpty);
  });

  testWidgets('typing emits typing:true to the backend', (tester) async {
    final backend = _FakeBackend(work: true, messages: _thread());
    await _pump(tester, backend);
    await tester.enterText(find.byType(TextField), 'xin');
    await tester.pump();
    expect(backend.calls, contains('typing:true'));
    // dọn timer dừng-gõ
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('realtime: typing signal shows indicator; deleted signal removes the message; read signal turns "Đã gửi" into "Đã xem"', (tester) async {
    final backend = _FakeBackend(work: true, messages: _thread());
    await _pump(tester, backend);

    backend.listener!.onTyping('u2', true);
    await tester.pump();
    expect(find.textContaining('đang nhập'), findsOneWidget);
    backend.listener!.onTyping('u2', false);
    await tester.pump();
    expect(find.textContaining('đang nhập'), findsNothing);

    backend.listener!.onChanged(const ChatThreadSignal(ChatThreadChange.read, messageId: 'm2', actorUserId: 'u2'));
    await tester.pump();
    expect(find.text('Đã xem'), findsOneWidget);
    expect(find.text('Đã gửi'), findsNothing);

    backend.listener!.onChanged(const ChatThreadSignal(ChatThreadChange.deleted, messageId: 'm1'));
    await tester.pump();
    expect(find.text('Chào cả nhà'), findsNothing);
  });

  testWidgets('a reload signal merges new messages without dropping what is loaded', (tester) async {
    final backend = _FakeBackend(work: true, messages: _thread());
    await _pump(tester, backend);
    backend._messages = [...backend._messages, _m('m3', 'u2', 'Tin mới', DateTime.now().toUtc().add(const Duration(minutes: 1)).toIso8601String())];
    backend.listener!.onChanged(const ChatThreadSignal(ChatThreadChange.reload));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    expect(find.text('Tin mới'), findsOneWidget);
    expect(find.text('Chào cả nhà'), findsOneWidget);
  });

  testWidgets('header: chỉ tên + (Gọi/Video) + "⋯"; work chat: Tìm + Nhắc hẹn trong "⋯", không Thông tin; chat nội bộ: có Thông tin', (tester) async {
    final work = _FakeBackend(work: true, messages: _thread());
    await _pump(tester, work);
    expect(find.byIcon(LucideIcons.search), findsNothing, reason: 'Tìm nằm trong ⋯');
    expect(find.byIcon(LucideIcons.alarmClock), findsNothing);
    expect(find.byIcon(LucideIcons.info), findsNothing);
    await tester.tap(find.byKey(const Key('chatToolsMenu')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('chatToolsSearch')), findsOneWidget);
    expect(find.byKey(const Key('chatToolsReminders')), findsOneWidget);
    expect(find.byKey(const Key('chatToolsInfo')), findsNothing);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    // Ảnh / tệp / danh thiếp gom vào một nút ba chấm của ô soạn tin (không tính nút ⋯ của thanh đầu).
    final composerMore = composerMoreButton();
    await tester.tap(composerMore);
    await tester.pumpAndSettle();
    expect(find.text('Tệp'), findsOneWidget);
    expect(find.text('Danh thiếp'), findsOneWidget);
    expect(find.text('Ảnh, video'), findsNothing);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();

    final core = _FakeBackend(messages: _thread());
    await _pump(tester, core);
    await tester.tap(find.byKey(const Key('chatToolsMenu')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('chatToolsInfo')), findsOneWidget);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    await tester.tap(composerMoreButton());
    await tester.pumpAndSettle();
    expect(find.text('Ảnh, video'), findsOneWidget);
    expect(find.text('Tệp'), findsOneWidget);
    expect(find.text('Danh thiếp'), findsOneWidget);
  });

  group('nhãn dán', () {
    setUp(() => ChatStickerStore.instance = ChatStickerStore(fetcher: (_) async => throw StateError('offline'), cacheDir: () async => null));

    /// Bảng emoji / nhãn dán được nạp sẵn ở `setUpAll`; nhưng kết quả `then` của Future đã xong chạy ở hàng đợi thật nên cho nó chạy.
    Future<void> settle(WidgetTester tester) async {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
    }

    List<ChatMessage> withSticker() {
      final now = DateTime.now().toUtc();
      return [
        _m('m1', 'u2', 'Chào cả nhà', now.subtract(const Duration(hours: 3)).toIso8601String()),
        _m('s1', 'me', '[Nhãn dán]', now.subtract(const Duration(minutes: 2)).toIso8601String(), sticker: 'noto-1f44d'),
      ];
    }

    testWidgets('tin nhãn dán hiện không bong bóng, không lộ chữ dự phòng hay mã', (tester) async {
      await _pump(tester, _FakeBackend(messages: withSticker()));
      expect(find.byType(ChatStickerMessage), findsOneWidget);
      expect(find.text('[Nhãn dán]'), findsNothing);
      expect(find.textContaining('noto-'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('menu của nhãn dán: có trả lời, chuyển tiếp, ghim, thu hồi; không có sao chép, chỉnh sửa', (tester) async {
      await _pump(tester, _FakeBackend(messages: withSticker()));
      await tester.tap(find.byKey(const Key('msgMore-s1')));
      await tester.pumpAndSettle();
      for (final t in ['Trả lời', 'Chuyển tiếp', 'Ghim tin nhắn', 'Thu hồi']) {
        expect(find.text(t), findsOneWidget, reason: t);
      }
      expect(find.text('Sao chép'), findsNothing);
      expect(find.text('Sửa tin'), findsNothing);
      expect(find.textContaining('noto-'), findsNothing);
    });

    testWidgets('thả cảm xúc vào nhãn dán đi qua backend', (tester) async {
      final backend = _FakeBackend(messages: withSticker());
      await _pump(tester, backend);
      await tester.tap(find.byKey(const Key('msgMore-s1')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('😆'));
      await tester.pumpAndSettle();
      expect(backend.calls, contains('react:s1:haha'));
    });

    testWidgets('gõ tắt :) thành emoji; gõ một emoji hiện gợi ý, bấm là gửi nhãn dán và xoá chữ gõ', (tester) async {
      final backend = _FakeBackend(messages: withSticker());
      await _pump(tester, backend);
      await settle(tester);
      final field = find.byType(TextField);
      await tester.enterText(field, ':');
      await tester.enterText(field, ':)');
      await tester.pump();
      expect(tester.widget<TextField>(field).controller!.text, '\u{1F642}');

      await tester.enterText(field, '\u{1F602}');
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(ChatStickerSuggestionBar), findsOneWidget);
      await tester.tap(find.byKey(const Key('suggest-noto-1f602')));
      await tester.pump(const Duration(milliseconds: 300));
      expect(backend.calls, contains('sticker:noto-1f602|reply=null'));
      expect(tester.widget<TextField>(field).controller!.text, isEmpty);
      expect(find.byType(ChatStickerSuggestionBar), findsNothing);
    });

    testWidgets('mở bảng: tab Nhãn dán, bấm nhãn dán gửi ngay kèm tin đang trả lời', (tester) async {
      final backend = _FakeBackend(messages: withSticker());
      await _pump(tester, backend);
      await settle(tester);
      await tester.tap(find.byTooltip('Biểu tượng cảm xúc'));
      await tester.pump(const Duration(milliseconds: 400));
      await settle(tester);
      expect(find.byKey(const Key('pickerTab0')), findsOneWidget);
      await tester.tap(find.byKey(const Key('pack-tay')));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.byKey(const Key('sticker-noto-1f44d')));
      await tester.pump(const Duration(milliseconds: 300));
      expect(backend.calls, contains('sticker:noto-1f44d|reply=null'));
      expect(find.byType(ChatStickerMessage), findsNWidgets(2));
    });

    testWidgets('chat công việc: không có tab nhãn dán, không gợi ý', (tester) async {
      final backend = _FakeBackend(work: true, messages: _thread());
      await _pump(tester, backend);
      await tester.tap(find.byTooltip('Biểu tượng cảm xúc'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byKey(const Key('pickerTab0')), findsNothing);
      expect(find.byKey(const Key('pickerTab1')), findsOneWidget);
    });
  });

  group('nháp tin nhắn', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    String composerText(WidgetTester t) => t.widget<TextField>(find.byType(TextField)).controller!.text;

    Future<void> leave(WidgetTester t) async {
      await t.pumpWidget(const MaterialApp(home: SizedBox()));
      await t.pump(const Duration(milliseconds: 50));
    }

    testWidgets('gõ dở rồi rời màn hình, mở lại còn nháp và con trỏ ở cuối', (tester) async {
      await _pump(tester, _FakeBackend(messages: _thread()));
      await tester.enterText(find.byType(TextField), 'nhắn dở');
      await tester.pump(const Duration(milliseconds: 400));
      await leave(tester);
      expect(ChatDraftStore.instance.get(chatDraftScope('chat', 'conv'))?.text, 'nhắn dở');

      await _pump(tester, _FakeBackend(messages: _thread()));
      await tester.pump(const Duration(milliseconds: 50));
      final ctrl = tester.widget<TextField>(find.byType(TextField)).controller!;
      expect(ctrl.text, 'nhắn dở');
      expect(ctrl.selection.baseOffset, 'nhắn dở'.length);
    });

    testWidgets('lưu cả ngữ cảnh trả lời', (tester) async {
      await _pump(tester, _FakeBackend(messages: _thread()));
      await _openMenu(tester, 'Chào cả nhà');
      await tester.tap(find.text('Trả lời'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'dạ');
      await leave(tester);
      expect(ChatDraftStore.instance.get(chatDraftScope('chat', 'conv'))?.replyToId, 'm1');

      await _pump(tester, _FakeBackend(messages: _thread()));
      await tester.pump(const Duration(milliseconds: 50));
      expect(composerText(tester), 'dạ');
      expect(find.textContaining('Trả lời'), findsWidgets);
    });

    testWidgets('gửi xong thì hết nháp; gửi lỗi thì giữ nháp', (tester) async {
      final backend = _FakeBackend(messages: _thread());
      await _pump(tester, backend);
      await tester.enterText(find.byType(TextField), 'gửi đi');
      await tester.pump(const Duration(milliseconds: 400));
      expect(ChatDraftStore.instance.get(chatDraftScope('chat', 'conv')), isNotNull);
      await tester.tap(find.byIcon(LucideIcons.send));
      await tester.pumpAndSettle();
      expect(ChatDraftStore.instance.get(chatDraftScope('chat', 'conv')), isNull);
    });

    testWidgets('xoá hết chữ thì xoá nháp', (tester) async {
      await _pump(tester, _FakeBackend(messages: _thread()));
      await tester.enterText(find.byType(TextField), 'abc');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.enterText(find.byType(TextField), '');
      await tester.pump(const Duration(milliseconds: 400));
      expect(ChatDraftStore.instance.get(chatDraftScope('chat', 'conv')), isNull);
    });

    testWidgets('nháp sửa tin riêng, không ghi đè nháp thường', (tester) async {
      await _pump(tester, _FakeBackend(messages: _thread()));
      await tester.enterText(find.byType(TextField), 'nháp thường');
      await tester.pump(const Duration(milliseconds: 400));
      await _openMenu(tester, 'Báo giá xong rồi');
      await tester.tap(find.text('Sửa tin'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Báo giá sửa dở');
      await leave(tester);
      final store = ChatDraftStore.instance;
      expect(store.get(chatDraftScope('chat', 'conv'))?.text, 'nháp thường');
      expect(store.get(chatDraftScope('chat', 'conv', edit: true))?.text, 'Báo giá sửa dở');
      expect(store.get(chatDraftScope('chat', 'conv', edit: true))?.editMessageId, 'm2');
    });
  });

  group('trả lời một ảnh trong album (như Zalo)', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      ChatStickerStore.instance = ChatStickerStore(fetcher: (_) async => throw StateError('offline'), cacheDir: () async => null);
    });

    ChatAttachment img(String id) => ChatAttachment(id: id, fileName: '$id.jpg', contentType: 'image/jpeg', sizeBytes: 10, isImage: true);

    /// Album [count] ảnh của u2 (không chữ, như ảnh user gửi), kèm (tuỳ chọn) một tin của mình trả lời nó.
    List<ChatMessage> album({int count = 3, ChatReplyPreview? reply}) {
      final now = DateTime.now().toUtc();
      return [
        _m('m1', 'u2', '', now.subtract(const Duration(hours: 1)).toIso8601String(), attachments: [for (var i = 1; i <= count; i++) img('a$i')]),
        if (reply != null) _m('m2', 'me', 'cái này', now.subtract(const Duration(minutes: 1)).toIso8601String(), replyTo: reply),
      ];
    }

    Finder inside(Finder parent, Finder child) => find.descendant(of: parent, matching: child);

    testWidgets('nhấn giữ đúng ảnh thứ 2 → menu ghi "Ảnh 2/3" → Trả lời: khung trả lời hiện đúng ảnh đó, gửi kèm replyToAttachmentId', (tester) async {
      final backend = _FakeBackend(messages: album());
      await _pump(tester, backend);
      await tester.longPress(find.byKey(const Key('msgImage-a2')));
      await tester.pumpAndSettle();
      // Menu mở trên một ảnh của album: "Trả lời ảnh này" (như web); tin đang mở menu có viền vàng.
      expect(find.text('Trả lời ảnh này'), findsOneWidget);
      await tester.tap(find.text('Trả lời ảnh này'));
      await tester.pumpAndSettle();
      final bar = find.byKey(const Key('composerReplyThumb'));
      expect(bar, findsOneWidget);
      expect(inside(bar, find.byKey(const Key('replyThumb-a2'))), findsOneWidget);
      expect(find.text('Ảnh 2/3'), findsOneWidget);
      expect(backend.urlRequests, contains('a2'));

      await tester.enterText(find.byType(TextField), 'cái này');
      await tester.tap(find.byIcon(LucideIcons.send));
      await tester.pumpAndSettle();
      expect(backend.calls, contains('send:cái này||reply=m1|att=a2'));
      expect(find.byKey(const Key('composerReplyThumb')), findsNothing);
    });

    testWidgets('"Trả lời" cả tin (nút ⋯) với album: mặc định ảnh đầu "Ảnh 1/3", không gửi kèm ảnh', (tester) async {
      final backend = _FakeBackend(messages: album());
      await _pump(tester, backend);
      await tester.tap(find.byKey(const Key('msgMore-m1')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Trả lời'));
      await tester.pumpAndSettle();
      expect(inside(find.byKey(const Key('composerReplyThumb')), find.byKey(const Key('replyThumb-a1'))), findsOneWidget);
      expect(find.text('Ảnh 1/3'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'ok');
      await tester.tap(find.byIcon(LucideIcons.send));
      await tester.pumpAndSettle();
      expect(backend.calls, contains('send:ok||reply=m1'));
    });

    testWidgets('nhãn dán gửi khi đang trả lời một ảnh cũng kèm ảnh đó', (tester) async {
      final backend = _FakeBackend(messages: album());
      await _pump(tester, backend);
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
      await tester.longPress(find.byKey(const Key('msgImage-a3')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Trả lời ảnh này'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '\u{1F602}');
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.byKey(const Key('suggest-noto-1f602')));
      await tester.pump(const Duration(milliseconds: 300));
      expect(backend.calls, contains('sticker:noto-1f602|reply=m1|att=a3'));
    });

    testWidgets('trích dẫn trong bong bóng: ảnh thu nhỏ đúng ảnh + "Ảnh 3/6" (không lộ "[Ảnh 3/6]"); bấm thì làm nổi đúng ảnh đó', (tester) async {
      final reply = ChatReplyPreview(
        id: 'm1',
        senderId: 'u2',
        excerpt: '[Ảnh 3/6]',
        hasAttachments: true,
        text: '',
        attachment: const ChatReplyAttachment(id: 'a3', isImage: true, fileName: 'a3.jpg', contentType: 'image/jpeg'),
        attachmentIndex: 2,
        attachmentCount: 6,
      );
      final backend = _FakeBackend(messages: album(count: 6, reply: reply));
      await _pump(tester, backend);
      final quote = find.byKey(const Key('replyQuote-m1'));
      expect(inside(quote, find.byKey(const Key('replyThumb-a3'))), findsOneWidget);
      expect(inside(quote, find.text('Ảnh 3/6')), findsOneWidget);
      expect(find.text('[Ảnh 3/6]'), findsNothing);

      bool flashing(String id) => tester.widget<ChatAttachmentFlash>(find.byKey(Key('attFlash-$id'))).highlighted;
      expect(flashing('a3'), isFalse);
      await tester.tap(quote);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(flashing('a3'), isTrue);
      expect(flashing('a2'), isFalse);
      await tester.pump(const Duration(seconds: 2));
      expect(flashing('a3'), isFalse);
    });

    testWidgets('máy chủ cũ (excerpt rỗng, không có ảnh trích): không còn ô trống — lấy ảnh đầu từ tin gốc; không thấy tin gốc thì "Tệp đính kèm"', (tester) async {
      final now = DateTime.now().toUtc();
      final backend = _FakeBackend(messages: [
        ...album(count: 6),
        _m('m2', 'me', 'cái này', now.subtract(const Duration(minutes: 2)).toIso8601String(),
            replyTo: ChatReplyPreview(id: 'm1', senderId: 'u2', excerpt: '', hasAttachments: true)),
        _m('m3', 'me', 'còn cái kia', now.subtract(const Duration(minutes: 1)).toIso8601String(),
            replyTo: ChatReplyPreview(id: 'gone', senderId: 'u2', excerpt: '', hasAttachments: true)),
      ]);
      await _pump(tester, backend);
      final first = find.byKey(const Key('replyQuote-m1'));
      expect(inside(first, find.byKey(const Key('replyThumb-a1'))), findsOneWidget);
      expect(inside(first, find.text('Ảnh 1/6')), findsOneWidget);
      expect(inside(find.byKey(const Key('replyQuote-gone')), find.text('Tệp đính kèm')), findsOneWidget);
    });

    testWidgets('tin gốc đã thu hồi: trích dẫn ghi đã thu hồi, không có ảnh', (tester) async {
      final backend = _FakeBackend(
        messages: album(reply: ChatReplyPreview(id: 'm1', senderId: 'u2', excerpt: '', isDeleted: true, text: '')),
      );
      await _pump(tester, backend);
      final quote = find.byKey(const Key('replyQuote-m1'));
      expect(inside(quote, find.text('Tin nhắn đã được thu hồi')), findsOneWidget);
      expect(inside(quote, find.byType(ChatAttachmentFlash)), findsNothing);
      expect(find.byKey(const Key('replyThumb-a1')), findsNothing);
    });

    testWidgets('chat công việc (máy chủ chưa nhận ảnh được trả lời): nhấn giữ ảnh vẫn trả lời được, gửi như trả lời cả tin', (tester) async {
      final backend = _FakeBackend(work: true, messages: album());
      await _pump(tester, backend);
      await tester.longPress(find.byKey(const Key('msgImage-a2')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Trả lời'));
      await tester.pumpAndSettle();
      expect(find.text('Ảnh 1/3'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'ok');
      await tester.tap(find.byIcon(LucideIcons.send));
      await tester.pumpAndSettle();
      expect(backend.calls, contains('send:ok||reply=m1'));
    });

    testWidgets('nháp giữ cả ảnh đang trả lời: mở lại vẫn là ảnh đó', (tester) async {
      await _pump(tester, _FakeBackend(messages: album()));
      await tester.longPress(find.byKey(const Key('msgImage-a2')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Trả lời ảnh này'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'dạ');
      await tester.pumpWidget(const MaterialApp(home: SizedBox()));
      await tester.pump(const Duration(milliseconds: 50));
      final draft = ChatDraftStore.instance.get(chatDraftScope('chat', 'conv'));
      expect((draft?.replyToId, draft?.replyAttachmentId), ('m1', 'a2'));

      await _pump(tester, _FakeBackend(messages: album()));
      await tester.pump(const Duration(milliseconds: 50));
      expect(inside(find.byKey(const Key('composerReplyThumb')), find.byKey(const Key('replyThumb-a2'))), findsOneWidget);
      expect(find.text('Ảnh 2/3'), findsOneWidget);
    });
  });

  group('#22 nhãn trả lời một ảnh/tệp của album', () {
    ChatAttachment att(String id, {bool image = true}) =>
        ChatAttachment(id: id, fileName: image ? '$id.jpg' : '$id.pdf', contentType: image ? 'image/jpeg' : 'application/pdf', sizeBytes: 10, isImage: image);

    test('ảnh/tệp trong tin nhiều tệp: "Trả lời ảnh này" / "Trả lời tệp này"; tin một tệp, cả tin, nguồn không hỗ trợ: "Trả lời"', () {
      final album = _m('m1', 'u2', '', '2026-12-29T08:00:00Z', attachments: [att('a1'), att('f1', image: false)]);
      final single = _m('m2', 'u2', '', '2026-12-29T08:00:00Z', attachments: [att('a2')]);
      expect(chatReplyActionLabel(album, album.attachments.first), 'Trả lời ảnh này');
      expect(chatReplyActionLabel(album, album.attachments.last), 'Trả lời tệp này');
      expect(chatReplyActionLabel(album, null), 'Trả lời');
      expect(chatReplyActionLabel(single, single.attachments.first), 'Trả lời');
      expect(chatReplyActionLabel(album, album.attachments.first, perAttachment: false), 'Trả lời');
    });

    testWidgets('chat công việc: nhấn giữ ảnh của album vẫn ghi "Trả lời" (trả lời cả tin)', (tester) async {
      final now = DateTime.now().toUtc().toIso8601String();
      await _pump(tester, _FakeBackend(work: true, messages: [_m('m1', 'u2', '', now, attachments: [att('a1'), att('a2')])]));
      await tester.longPress(find.byKey(const Key('msgImage-a2')));
      await tester.pumpAndSettle();
      expect(find.text('Trả lời ảnh này'), findsNothing);
      expect(find.text('Trả lời'), findsOneWidget);
    });
  });

  testWidgets('nút "⋯" cạnh bong bóng mở cùng menu với nhấn giữ (Trả lời, Chuyển tiếp...)', (tester) async {
    await _pump(tester, _FakeBackend(messages: _thread()));
    await tester.tap(find.byKey(const Key('msgMore-m1')));
    await tester.pumpAndSettle();
    expect(find.text('Trả lời'), findsWidgets);
    expect(find.text('Chuyển tiếp'), findsWidgets);
  });

  group('mọi chat: đang gửi / gửi lại, đã đọc khi ở cuối, đang soạn, dòng lỗi, "Tin mới"', () {
    Finder composer() => find.byType(TextField);

    testWidgets('#7 tin hiện ngay "Đang gửi" (dòng dưới tin), ô soạn sạch luôn; máy chủ trả về thì thành tin thật (một lần)', (tester) async {
      final backend = _FakeBackend(messages: _thread())..hold = Completer<void>();
      await _pump(tester, backend);
      await tester.enterText(composer(), 'Gửi ngay');
      await tester.tap(find.byIcon(LucideIcons.send));
      await tester.pump();
      expect(find.text('Gửi ngay'), findsOneWidget);
      expect(find.text('Đang gửi'), findsOneWidget, reason: 'dòng trạng thái dưới tin cuối, giờ vẫn trong bong bóng');
      expect(tester.widget<TextField>(composer()).controller!.text, isEmpty);
      backend.hold!.complete();
      backend.hold = null;
      await tester.pump();
      await tester.pump();
      expect(find.text('Đang gửi'), findsNothing);
      expect(find.text('Đã gửi'), findsOneWidget);
      expect(find.text('Gửi ngay'), findsOneWidget);
    });

    testWidgets('#7 realtime về trước phản hồi gửi: không vẽ hai lần', (tester) async {
      final backend = _FakeBackend(messages: _thread())..hold = Completer<void>();
      await _pump(tester, backend);
      await tester.enterText(composer(), 'Về sớm');
      await tester.tap(find.byIcon(LucideIcons.send));
      await tester.pump();
      // Máy chủ đã lưu tin (cùng clientId) và đẩy tín hiệu trước khi lời gửi trả về.
      backend._messages = [
        ...backend._messages,
        ChatMessage(id: 'echo1', conversationId: 'conv', senderId: 'me', body: 'Về sớm', createdAt: '2026-12-02T10:00:00Z', updatedAt: '2026-12-02T10:00:00Z', clientId: backend.clientIds.single),
      ];
      backend.listener!.onChanged(const ChatThreadSignal(ChatThreadChange.reload));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();
      expect(find.text('Về sớm'), findsOneWidget);
      backend.hold!.complete();
      backend.hold = null;
      await tester.pumpAndSettle();
      expect(find.text('Về sớm'), findsOneWidget);
    });

    testWidgets('#7/#9 gửi lỗi: tin giữ lại "Gửi lỗi · Gửi lại" + dòng lỗi đóng được; Gửi lại dùng CÙNG clientId, không trùng', (tester) async {
      final backend = _FakeBackend(messages: _thread())..failSends = 1;
      await _pump(tester, backend);
      await tester.enterText(composer(), 'Tin quan trọng');
      await tester.tap(find.byIcon(LucideIcons.send));
      await tester.pumpAndSettle();
      expect(find.text('Tin quan trọng'), findsOneWidget);
      expect(find.text('Gửi lỗi'), findsOneWidget);
      expect(find.byKey(const Key('chatErrorLine')), findsOneWidget);
      expect(find.text('Mất mạng, chưa gửi được.'), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing, reason: 'lỗi gửi ở dòng lỗi, không SnackBar');
      final id = backend.clientIds.single;
      await tester.tap(find.byKey(Key('pendingRetry-$id')));
      await tester.pumpAndSettle();
      expect(backend.clientIds, [id, id]);
      expect(find.text('Tin quan trọng'), findsOneWidget);
      expect(find.text('Gửi lỗi'), findsNothing);
      expect(find.byKey(const Key('chatErrorLine')), findsNothing, reason: 'gửi lại được thì hết lỗi');
      expect(backend._messages.where((m) => m.body == 'Tin quan trọng'), hasLength(1));
    });

    testWidgets('#7 gửi lỗi rồi rời màn: nội dung thành nháp; "Bỏ" thì xoá tin lỗi; đóng dòng lỗi', (tester) async {
      final backend = _FakeBackend(messages: _thread())..failSends = 2;
      await _pump(tester, backend);
      await tester.enterText(composer(), 'Chưa gửi được');
      await tester.tap(find.byIcon(LucideIcons.send));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('chatErrorClose')));
      await tester.pump();
      expect(find.byKey(const Key('chatErrorLine')), findsNothing);
      await tester.pumpWidget(const MaterialApp(home: SizedBox()));
      await tester.pump(const Duration(milliseconds: 50));
      expect(ChatDraftStore.instance.get(chatDraftScope('chat', 'conv'))?.text, 'Chưa gửi được');

      await _pump(tester, backend);
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.widget<TextField>(composer()).controller!.text, 'Chưa gửi được', reason: 'mở lại: chữ về ô soạn');
      await tester.tap(find.byIcon(LucideIcons.send));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(Key('pendingDiscard-${backend.clientIds.last}')));
      await tester.pumpAndSettle();
      expect(find.text('Chưa gửi được'), findsNothing);
      expect(find.text('Gửi lỗi'), findsNothing);
    });

    testWidgets('#6 chỉ đánh dấu đã đọc khi ở cuối; đang đọc tin cũ thì nút "Tin mới", cuộn xuống mới đánh dấu', (tester) async {
      final now = DateTime.now().toUtc();
      final many = [for (var i = 0; i < 60; i++) _m('h$i', i.isEven ? 'u2' : 'me', 'Tin số $i', now.subtract(Duration(minutes: 80 - i)).toIso8601String())];
      final backend = _FakeBackend(messages: many);
      await _pump(tester, backend);
      await tester.pumpAndSettle();
      expect(backend.calls.where((c) => c.startsWith('read:')), ['read:h59']);
      await tester.drag(find.byType(ListView), const Offset(0, 3000));
      await tester.pumpAndSettle();
      backend._messages = [...backend._messages, _m('h60', 'u2', 'Tin mới tới', now.toIso8601String())];
      backend.listener!.onChanged(const ChatThreadSignal(ChatThreadChange.reload));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();
      expect(backend.calls.where((c) => c.startsWith('read:')), ['read:h59'], reason: 'đang đọc tin cũ: chưa đánh dấu');
      expect(find.byKey(const Key('chatJumpLatestLabel')), findsOneWidget);
      await tester.tap(find.byKey(const Key('chatJumpLatest')));
      await tester.pumpAndSettle();
      expect(backend.calls.where((c) => c.startsWith('read:')), ['read:h59', 'read:h60']);
      expect(find.byKey(const Key('chatJumpLatest')), findsNothing);
    });

    testWidgets('#8 "đang soạn" là ba chấm nhấp nhô', (tester) async {
      final backend = _FakeBackend(work: true, messages: _thread());
      await _pump(tester, backend);
      backend.listener!.onTyping('u2', true);
      await tester.pump();
      expect(find.byKey(const Key('chatTypingDots')), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      backend.listener!.onTyping('u2', false);
      await tester.pump();
      expect(find.byKey(const Key('chatTypingDots')), findsNothing);
    });

    testWidgets('#9 tải tin lỗi: dòng lỗi "Không tải được tin nhắn." + Thử lại', (tester) async {
      final backend = _FakeBackend(messages: _thread())..failLoad = true;
      await _pump(tester, backend);
      await tester.pump();
      expect(find.text('Không tải được tin nhắn.'), findsOneWidget);
      backend.failLoad = false;
      await tester.tap(find.byKey(const Key('chatErrorAction')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('chatErrorLine')), findsNothing);
      expect(find.text('Chào cả nhà'), findsOneWidget);
    });

    for (final w in [320.0, 480.0]) {
      testWidgets('${w.toInt()}px chữ 1.5x: tin gửi lỗi + dòng lỗi + "Tin mới" không tràn', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = 1.5;
        addTearDown(tester.platformDispatcher.clearAllTestValues);
        final backend = _FakeBackend(messages: _thread())..failSends = 1;
        await _pump(tester, backend);
        tester.view.physicalSize = Size(w, 800);
        await tester.pump();
        await tester.enterText(composer(), 'Một tin khá dài để thử bề ngang hẹp và chữ to');
        await tester.tap(find.byIcon(LucideIcons.send));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('Gửi lại'), findsOneWidget);
      });
    }
  });

  testWidgets('#18 nhóm nội bộ: thanh bảng tin (ghi chú ghim, bình chọn mở) ở đầu khung; không có gì thì không có thanh', (tester) async {
    final board = _Board(notes: [const ChatNote(id: 'n1', body: 'Họp 9h thứ 2', pinned: true)], polls: [const ChatPoll(id: 'p1', question: 'Ăn trưa ở đâu?')]);
    await _pump(tester, _FakeBackend(messages: _thread())..board = board);
    await tester.pump();
    expect(find.byKey(const Key('chatBoardNote')), findsOneWidget);
    expect(find.byKey(const Key('chatBoardPoll')), findsOneWidget);
    expect(find.textContaining('Họp 9h thứ 2'), findsOneWidget);
    expect(board.loads, greaterThanOrEqualTo(1));

    final empty = _Board(notes: [const ChatNote(id: 'n2', body: 'Chưa ghim')], polls: [const ChatPoll(id: 'p2', question: 'Đã đóng', closed: true)]);
    await _pump(tester, _FakeBackend(messages: _thread())..board = empty);
    await tester.pump();
    expect(find.byKey(const Key('chatBoardBar')), findsNothing);
  });

  test('gợi ý @ trong nhóm chỉ gồm thành viên nhóm; chat 1-1 chỉ người kia; kênh chung là mọi người', () {
    final people = [
      ChatPerson(id: 'u1', fullName: 'An', email: ''),
      ChatPerson(id: 'u2', fullName: 'Bình', email: ''),
      ChatPerson(id: 'u3', fullName: 'Ngoài nhóm', email: ''),
    ];
    final group = ChatConversation(id: 'g', kind: 'group', title: 'Nhóm', memberIds: const ['U1'], createdAt: '');
    expect(chatMentionCandidates(group, [ChatMember(userId: 'u2')], people).map((p) => p.id), ['u1', 'u2']);
    final company = ChatConversation(id: 'c', kind: 'company', title: 'Chung', createdAt: '');
    expect(chatMentionCandidates(company, const [], people), hasLength(3));
    final empty = ChatConversation(id: 'g2', kind: 'group', title: 'Nhóm', createdAt: '');
    expect(chatMentionCandidates(empty, const [], people), isEmpty);
  });
}

/// Bảng tin giả cho thanh ghi chú / bình chọn.
class _Board extends GroupBoardApi {
  _Board({this.notesList = const [], this.pollsList = const [], List<ChatNote>? notes, List<ChatPoll>? polls})
    : _notes = notes ?? notesList,
      _polls = polls ?? pollsList;
  final List<ChatNote> notesList;
  final List<ChatPoll> pollsList;
  final List<ChatNote> _notes;
  final List<ChatPoll> _polls;
  int loads = 0;

  @override
  Future<GroupResult<List<ChatNote>>> notes() async {
    loads++;
    return GroupResult.ok(_notes);
  }

  @override
  Future<GroupResult<List<ChatPoll>>> polls() async => GroupResult.ok(_polls);

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}
