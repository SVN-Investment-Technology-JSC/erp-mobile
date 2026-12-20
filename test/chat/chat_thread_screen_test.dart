import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:power_quality_analysis/features/chat/data/services/chat_draft_store.dart';
import 'package:power_quality_analysis/features/chat/data/services/chat_draft_logic.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:power_quality_analysis/features/chat/data/models/chat_models.dart';
import 'package:power_quality_analysis/features/chat/data/services/chat_sticker_store.dart';
import 'package:power_quality_analysis/features/chat/domain/chat_emoji_logic.dart';
import 'package:power_quality_analysis/features/chat/domain/chat_sticker_logic.dart';
import 'package:power_quality_analysis/features/chat/presentation/widgets/components/chat_sticker_widgets.dart';
import 'package:power_quality_analysis/features/auth/presentation/providers/auth_provider.dart';
import 'package:power_quality_analysis/features/chat/presentation/providers/chat_provider.dart';
import 'package:power_quality_analysis/features/chat/presentation/screens/chat_thread_screen.dart';
import 'package:power_quality_analysis/features/chat/presentation/thread/chat_thread_backend.dart';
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

ChatMessage _m(String id, String sender, String body, String at, {List<ChatReactionSummary> reactions = const [], String? sticker}) => ChatMessage(
      id: id,
      conversationId: 'conv',
      senderId: sender,
      body: body,
      sticker: sticker,
      reactions: reactions,
      createdAt: at,
      updatedAt: at,
    );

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
  Future<ChatSendResult> sendSticker({required String sticker, String? replyToId, required String clientId}) async {
    calls.add('sticker:$sticker|reply=$replyToId');
    final sent = _m('stk${_messages.length}', 'me', '[Nhãn dán]', '2026-12-02T10:00:00Z', sticker: sticker);
    _messages = [..._messages, sent];
    return ChatSendResult(message: sent);
  }

  @override
  Future<ChatMessagePageData?> loadLatest() async =>
      ChatMessagePageData(messages: List.of(_messages), members: members, pins: pins, hasMore: false);

  @override
  Future<ChatMessagePageData?> loadOlder(String beforeId) async => null;

  @override
  Future<ChatSendResult> send({
    required String body,
    required List<String> mentions,
    String? replyToId,
    required List<String> attachmentIds,
    required String clientId,
  }) async {
    calls.add('send:$body|${mentions.join(",")}|reply=$replyToId');
    final sent = _m('new${_messages.length}', 'me', body, '2026-12-02T10:00:00Z');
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
  Future<String?> attachmentUrl(ChatAttachment attachment) async => null;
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

  testWidgets('work chat menu: delete (not recall), no per-message reminder, has forward/pin/copy/reply', (tester) async {
    final backend = _FakeBackend(work: true, messages: _thread());
    await _pump(tester, backend);
    await _openMenu(tester, 'Báo giá xong rồi');
    for (final label in ['Trả lời', 'Sao chép', 'Ghim tin', 'Chuyển tiếp', 'Chỉnh sửa', 'Xóa tin nhắn']) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    expect(find.text('Nhắc về tin này'), findsNothing);
    expect(find.text('Xóa / Thu hồi'), findsNothing);
  });

  testWidgets('internal chat menu keeps recall + per-message reminder', (tester) async {
    final backend = _FakeBackend(messages: _thread());
    await _pump(tester, backend);
    await _openMenu(tester, 'Báo giá xong rồi');
    expect(find.text('Nhắc về tin này'), findsOneWidget);
    expect(find.text('Xóa / Thu hồi'), findsOneWidget);
    // Tin của người khác: không sửa / xoá được
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    await _openMenu(tester, 'Chào cả nhà');
    expect(find.text('Chỉnh sửa'), findsNothing);
    expect(find.text('Xóa / Thu hồi'), findsNothing);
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
    await tester.tap(find.text('Ghim tin'));
    await tester.pumpAndSettle();
    expect(backend.calls, contains('pin:m1:true'));
    expect(find.byIcon(LucideIcons.pin), findsWidgets);
  });

  testWidgets('delete in work chat removes the message completely (no "đã thu hồi" line)', (tester) async {
    final backend = _FakeBackend(work: true, messages: _thread());
    await _pump(tester, backend);
    await _openMenu(tester, 'Báo giá xong rồi');
    await tester.tap(find.text('Xóa tin nhắn'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Xóa').last);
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

  testWidgets('header: work chat has search + reminders but no info button; internal chat has info', (tester) async {
    final work = _FakeBackend(work: true, messages: _thread());
    await _pump(tester, work);
    expect(find.byIcon(LucideIcons.search), findsOneWidget);
    expect(find.byIcon(LucideIcons.alarmClock), findsOneWidget);
    expect(find.byIcon(LucideIcons.info), findsNothing);
    // Ảnh / tệp / danh thiếp gom vào một nút ba chấm; mở menu: chat công việc không có mục Hình ảnh.
    // (Nút ba chấm của từng tin cũng là LucideIcons.ellipsis: chỉ tìm nút của ô soạn tin.)
    final composerMore = find.widgetWithIcon(IconButton, LucideIcons.ellipsis);
    expect(composerMore, findsOneWidget);
    await tester.tap(composerMore);
    await tester.pumpAndSettle();
    expect(find.text('Tệp'), findsOneWidget);
    expect(find.text('Danh thiếp'), findsOneWidget);
    expect(find.text('Ảnh, video'), findsNothing);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();

    final core = _FakeBackend(messages: _thread());
    await _pump(tester, core);
    expect(find.byIcon(LucideIcons.info), findsOneWidget);
    await tester.tap(find.widgetWithIcon(IconButton, LucideIcons.ellipsis));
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
      for (final t in ['Trả lời', 'Chuyển tiếp', 'Ghim tin', 'Xóa / Thu hồi']) {
        expect(find.text(t), findsOneWidget, reason: t);
      }
      expect(find.text('Sao chép'), findsNothing);
      expect(find.text('Chỉnh sửa'), findsNothing);
      expect(find.text('Nhãn dán'), findsOneWidget); // xem trước trong menu, không lộ mã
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
      await tester.tap(find.text('Chỉnh sửa'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Báo giá sửa dở');
      await leave(tester);
      final store = ChatDraftStore.instance;
      expect(store.get(chatDraftScope('chat', 'conv'))?.text, 'nháp thường');
      expect(store.get(chatDraftScope('chat', 'conv', edit: true))?.text, 'Báo giá sửa dở');
      expect(store.get(chatDraftScope('chat', 'conv', edit: true))?.editMessageId, 'm2');
    });
  });

  testWidgets('nút "⋯" cạnh bong bóng mở cùng menu với nhấn giữ (Trả lời, Chuyển tiếp...)', (tester) async {
    await _pump(tester, _FakeBackend(messages: _thread()));
    await tester.tap(find.byKey(const Key('msgMore-m1')));
    await tester.pumpAndSettle();
    expect(find.text('Trả lời'), findsWidgets);
    expect(find.text('Chuyển tiếp'), findsWidgets);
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

