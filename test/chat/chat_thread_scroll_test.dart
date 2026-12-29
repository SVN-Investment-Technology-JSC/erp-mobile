import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/auth/presentation/providers/auth_provider.dart';
import 'package:power_quality_analysis/features/chat/data/models/chat_models.dart';
import 'package:power_quality_analysis/features/chat/data/services/chat_draft_store.dart';
import 'package:power_quality_analysis/features/chat/domain/chat_emoji_logic.dart';
import 'package:power_quality_analysis/features/chat/domain/chat_sticker_logic.dart';
import 'package:power_quality_analysis/features/chat/presentation/providers/chat_provider.dart';
import 'package:power_quality_analysis/features/chat/presentation/screens/chat_thread_screen.dart';
import 'package:power_quality_analysis/features/chat/presentation/thread/chat_thread_backend.dart';
import 'package:provider/provider.dart';

/// "Tin mới tự cuộn xuống" ở khung chat NỘI BỘ (cùng khung với chat khách): 1-1 và nhóm ≥ 40 tin.
/// - Đang ở cuối, tin mới tới (chữ, ảnh): xuống cuối, tin mới hiện đủ.
/// - Đang cuộn lên đọc tin cũ: không giật xuống, hiện nút "Tin mới" (↓); bấm thì xuống cuối.
/// - Mở thanh "Trả lời" hoặc bàn phím: tin cuối vẫn hiện.

class _Auth extends AuthProvider {
  @override
  Future<void> init() async {}
  @override
  String? get userId => 'me';
}

class _Chat extends ChatProvider {
  @override
  void init() {}
  @override
  Future<void> loadPeople({bool force = false}) async {}
  @override
  Future<void> loadPresence({bool silent = false}) async {}
  @override
  Future<void> loadConversations({bool silent = false}) async {}
}

ChatMessage _msg(int i, {String? sender, List<ChatAttachment> attachments = const []}) {
  final at = DateTime.utc(2026, 12, 29, 8).add(Duration(minutes: i)).toIso8601String();
  return ChatMessage(
    id: 'm$i',
    conversationId: 'conv',
    senderId: sender ?? (i.isEven ? 'u2' : 'me'),
    body: attachments.isEmpty ? 'Tin số $i: nội dung đủ dài để chiếm một dòng trong khung chat nội bộ' : '',
    attachments: attachments,
    createdAt: at,
    updatedAt: at,
  );
}

class _Backend extends ChatThreadBackend {
  _Backend({required this.kind, required int count}) : messages = [for (var i = 0; i < count; i++) _msg(i)];

  final String kind;
  List<ChatMessage> messages;
  ChatThreadListener? listener;

  /// Tin mới tới (realtime báo "có thay đổi" → khung chat tải lại trang mới nhất).
  void receive(ChatMessage m) {
    messages = [...messages, m];
    listener?.onChanged(ChatThreadSignal(ChatThreadChange.reload, messageId: m.id, actorUserId: m.senderId));
  }

  @override
  ChatConversation get conversation =>
      ChatConversation(id: 'conv', kind: kind, title: kind == 'group' ? 'Nhóm kỹ thuật' : null, peerUserId: kind == 'direct' ? 'u2' : null, memberIds: const ['me', 'u2', 'u3'], memberCount: 3, createdAt: '');

  @override
  bool get tombstoneOnRecall => true;
  @override
  bool get supportsMentionAll => kind == 'group';
  @override
  Future<ChatMessagePageData?> loadLatest() async => ChatMessagePageData(messages: List.of(messages), members: const [], pins: const [], hasMore: false);
  @override
  Future<ChatMessagePageData?> loadOlder(String beforeId) async => null;
  @override
  Future<ChatSendResult> send({required String body, required List<String> mentions, String? replyToId, String? replyToAttachmentId, required List<String> attachmentIds, required String clientId}) async {
    final m = ChatMessage(id: 'sent${messages.length}', conversationId: 'conv', senderId: 'me', body: body, createdAt: DateTime.now().toUtc().toIso8601String(), updatedAt: DateTime.now().toUtc().toIso8601String(), clientId: clientId);
    messages = [...messages, m];
    return ChatSendResult(message: m);
  }

  @override
  Future<ChatEditResult> edit(String messageId, String body, List<String> mentions) async => (message: null, error: 'x');
  @override
  Future<bool> remove(String messageId) async => true;
  @override
  Future<ChatMessage?> react(String messageId, String? reaction) async => null;
  @override
  Future<ChatPinResult> setPinned(String messageId, {required bool pinned}) async => (pins: null, error: 'x');
  @override
  Future<List<ChatAttachment>> pickAndUpload(BuildContext context, {required bool imagesOnly}) async => const [];
  @override
  void markRead(String lastMessageId) {}
  @override
  VoidCallback subscribe(ChatThreadListener l) {
    listener = l;
    return () => listener = null;
  }

  @override
  void emitTyping(bool typing) {}
  @override
  Future<String?> openSearch(BuildContext context) async => null;
  @override
  Future<void> forward(BuildContext context, ChatMessage message) async {}
  @override
  Future<void> openReminders(BuildContext context, {ChatMessage? message}) async {}
  @override
  Future<String?> attachmentUrl(ChatAttachment attachment) async => null;
}

Future<_Backend> _open(WidgetTester tester, String kind, {double width = 390, double scale = 1.0}) async {
  tester.view.physicalSize = Size(width, 780);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final backend = _Backend(kind: kind, count: 45);
  await tester.pumpWidget(MultiProvider(
    providers: [
      ChangeNotifierProvider<AuthProvider>.value(value: _Auth()),
      ChangeNotifierProvider<ChatProvider>.value(value: _Chat()),
    ],
    child: MaterialApp(home: ChatThreadScreen(conversation: backend.conversation, title: kind == 'group' ? 'Nhóm kỹ thuật' : 'Lan', backend: backend)),
  ));
  await _settle(tester);
  return backend;
}

Future<void> _settle(WidgetTester tester, {int frames = 14}) async {
  for (var i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 60));
  }
}

ScrollPosition _pos(WidgetTester tester) => tester.state<ScrollableState>(find.descendant(of: find.byType(ChatThreadScreen), matching: find.byType(Scrollable)).first).position;

void _expectAtBottom(WidgetTester tester, String why) {
  final p = _pos(tester);
  expect(p.maxScrollExtent - p.pixels, lessThan(1.0), reason: why);
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await ChatStickerCatalog.load();
    await ChatEmojiCatalog.load();
  });
  setUp(() {
    ChatDraftStore.instance.bind(userId: 'reset', tenantId: 'reset');
    ChatDraftStore.instance.bind(userId: 'me', tenantId: '');
  });

  for (final kind in ['direct', 'group']) {
    final label = kind == 'direct' ? '1-1' : 'nhóm';

    testWidgets('$label: đang ở cuối, tin chữ rồi tin ảnh tới → xuống cuối, tin mới hiện đủ', (tester) async {
      final b = await _open(tester, kind);
      _expectAtBottom(tester, 'mở khung: ở cuối');
      b.receive(_msg(45, sender: 'u2'));
      await _settle(tester);
      expect(find.textContaining('Tin số 45'), findsOneWidget);
      _expectAtBottom(tester, 'tin chữ mới hiện đủ');
      b.receive(_msg(46, sender: 'u2', attachments: [ChatAttachment(id: 'img-1', fileName: 'anh.jpg', contentType: 'image/jpeg', sizeBytes: 100, isImage: true)]));
      await _settle(tester);
      expect(find.byKey(const Key('msgImage-img-1')), findsOneWidget);
      _expectAtBottom(tester, 'tin ảnh mới hiện đủ');
      expect(tester.takeException(), isNull);
    });

    testWidgets('$label: đang cuộn lên đọc tin cũ → không giật xuống, hiện nút "Tin mới"; bấm thì xuống cuối', (tester) async {
      final b = await _open(tester, kind);
      final p = _pos(tester);
      p.jumpTo(p.maxScrollExtent - 900);
      await _settle(tester, frames: 4);
      final before = _pos(tester).pixels;
      b.receive(_msg(45, sender: 'u2'));
      await _settle(tester);
      expect(_pos(tester).pixels, closeTo(before, 1.0), reason: 'không kéo người đang đọc tin cũ xuống cuối');
      expect(find.byKey(const Key('chatJumpLatest')), findsOneWidget);
      expect(find.text('Tin mới'), findsOneWidget);
      await tester.tap(find.byKey(const Key('chatJumpLatest')));
      await _settle(tester);
      _expectAtBottom(tester, 'bấm "Tin mới" thì xuống cuối');
      expect(find.byKey(const Key('chatJumpLatest')), findsNothing);
    });

    for (final width in [320.0, 480.0]) {
      testWidgets('$label: mở thanh "Trả lời" rồi bàn phím → tin cuối vẫn hiện (rộng $width, chữ x1.5)', (tester) async {
        await _open(tester, kind, width: width, scale: 1.5);
        _expectAtBottom(tester, 'mở khung');
        await tester.longPress(find.textContaining('Tin số 44'));
        await _settle(tester, frames: 6);
        await tester.tap(find.text('Trả lời').first);
        await _settle(tester, frames: 8);
        expect(find.textContaining('Trả lời '), findsWidgets);
        _expectAtBottom(tester, 'thanh Trả lời hiện: khung tin thấp lại thì bám cuối');
        tester.view.viewInsets = const FakeViewPadding(bottom: 300);
        await _settle(tester, frames: 8);
        _expectAtBottom(tester, 'bàn phím mở: vẫn ở cuối');
        expect(tester.takeException(), isNull);
      });
    }
  }
}
