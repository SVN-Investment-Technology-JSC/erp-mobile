import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/assistant/data/models/assistant_insight_models.dart';
import 'package:power_quality_analysis/features/auth/presentation/providers/auth_provider.dart';
import 'package:power_quality_analysis/features/chat/data/models/chat_models.dart';
import 'package:power_quality_analysis/features/chat/presentation/providers/chat_provider.dart';
import 'package:power_quality_analysis/features/chat/presentation/screens/chat_thread_screen.dart';
import 'package:power_quality_analysis/features/chat/presentation/thread/chat_thread_backend.dart';
import 'package:power_quality_analysis/features/chat/presentation/thread/chat_unread_summary.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

const _long = 'Anh chị kiểm tra giúp em tiến độ lắp đặt tủ điện ở công trình, khách hỏi lịch nghiệm thu tuần sau';

ChatMessage _msg(int i, {String sender = 'u2', String kind = 'text', bool deleted = false, String? body}) {
  final at = DateTime.utc(2026, 12, 29, 8).add(Duration(minutes: i)).toIso8601String();
  return ChatMessage(id: 'm$i', conversationId: 'conv', senderId: sender, kind: kind, body: body ?? '$_long ($i)', isDeleted: deleted, createdAt: at, updatedAt: at);
}

/// 40 tin, trang 12 tin; tin của mình xen kẽ (không tính chưa đọc).
class _Backend extends ChatThreadBackend {
  _Backend({required this.kind, required this.unread, this.supported = true}) {
    all = [for (var i = 0; i < 40; i++) _msg(i, sender: i % 5 == 0 ? 'me' : 'u2')];
  }

  final String kind;
  final int unread;
  final bool supported;
  late List<ChatMessage> all;
  int olderCalls = 0;

  @override
  bool get supportsUnreadSummary => supported;

  @override
  ChatConversation get conversation =>
      ChatConversation(id: 'conv', kind: kind, title: 'Nhóm kỹ thuật', memberIds: const ['me', 'u2'], memberCount: 2, createdAt: '', unreadCount: unread);

  ChatMessagePageData _page(int end) {
    final start = end - 12 < 0 ? 0 : end - 12;
    return ChatMessagePageData(messages: all.sublist(start, end), members: const [], hasMore: start > 0);
  }

  @override
  bool get tombstoneOnRecall => true;
  @override
  bool get supportsMentionAll => true;
  @override
  Future<ChatMessagePageData?> loadLatest() async => _page(all.length);
  @override
  Future<ChatMessagePageData?> loadOlder(String beforeId) async {
    olderCalls++;
    return _page(all.indexWhere((m) => m.id == beforeId));
  }

  @override
  Future<ChatSendResult> send({required String body, required List<String> mentions, String? replyToId, String? replyToAttachmentId, required List<String> attachmentIds, required String clientId}) async =>
      const ChatSendResult(errorMessage: 'x');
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
  VoidCallback subscribe(ChatThreadListener l) => () {};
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

Future<void> _settle(WidgetTester tester, {int frames = 14}) async {
  for (var i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 60));
  }
}

Future<void> _open(WidgetTester tester, _Backend backend, {double width = 390, double scale = 1.0}) async {
  tester.view.physicalSize = Size(width, 780);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await tester.pumpWidget(MultiProvider(
    providers: [
      ChangeNotifierProvider<AuthProvider>.value(value: _Auth()),
      ChangeNotifierProvider<ChatProvider>.value(value: _Chat()),
    ],
    child: MaterialApp(home: ChatThreadScreen(key: UniqueKey(), conversation: backend.conversation, title: 'Nhóm kỹ thuật', backend: backend)),
  ));
  await _settle(tester);
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ChatUnreadSummaryGate.enabledOverride = () async => true;
  });
  tearDown(ChatUnreadSummaryGate.reset);

  group('lấy phần chưa đọc (như web)', () {
    test('đếm lùi tin chữ chưa thu hồi của người khác; trang đầu thiếu thì tải lùi; bỏ tin không tóm tắt được', () async {
      final b = _Backend(kind: 'group', unread: 20);
      final first = (await b.loadLatest())!;
      final list = await loadChatUnread(first: first.messages, hasMore: first.hasMore, loadOlder: b.loadOlder, count: 20, me: 'me', summarizable: b.unreadSummarizable);
      expect(b.olderCalls, greaterThan(0));
      expect(list.where((m) => m.senderId != 'me').length, 20);
      expect(list.last.id, 'm39');
      // Tin đầu tiên trong phần chưa đọc là tin chưa đọc thứ 20 tính từ cuối.
      final others = b.all.where((m) => m.senderId != 'me').toList();
      expect(list.first.id, others[others.length - 20].id);
      expect(chatFirstUnreadIndex([_msg(1, kind: 'system'), _msg(2, deleted: true), _msg(3)], 2, 'me'), -1);
      expect(chatMaskLongNumbers('STK 0123456789123 nhé'), 'STK 01…23 nhé');
    });
  });

  group('thẻ "Tóm tắt N tin chưa đọc" ở đầu khung', () {
    testWidgets('cuộc nhóm từ 15 tin chưa đọc: có thẻ; ít hơn / khung không hỗ trợ / chưa bật Trợ lý: không có', (tester) async {
      await _open(tester, _Backend(kind: 'group', unread: 20));
      expect(find.text('Tóm tắt 20 tin chưa đọc'), findsOneWidget);
      await _open(tester, _Backend(kind: 'group', unread: 14));
      expect(find.byKey(const Key('chatUnreadSummary')), findsNothing);
      await _open(tester, _Backend(kind: 'direct', unread: 30, supported: false));
      expect(find.byKey(const Key('chatUnreadSummary')), findsNothing);
      ChatUnreadSummaryGate.enabledOverride = () async => false;
      await _open(tester, _Backend(kind: 'group', unread: 30));
      expect(find.byKey(const Key('chatUnreadSummary')), findsNothing);
    });

    for (final width in [320.0, 480.0]) {
      for (final scale in [1.3, 1.5]) {
        testWidgets('bấm: Đang tóm tắt… → kết quả + việc còn chờ (bấm tới tin); lỗi thì báo + Thử lại; đóng (rộng $width, chữ x$scale)', (tester) async {
          tester.view.physicalSize = Size(width, 780);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.reset);
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          final notes = [for (var i = 0; i < 20; i++) AssistantSummaryNote(at: DateTime.utc(2026, 12, 29, 8, i), by: 'Lan', text: '$_long $i')];
          var fail = true;
          List<AssistantSummaryNote>? sent;
          final opened = <int>[];
          await tester.pumpWidget(MaterialApp(
            home: Scaffold(
              body: Column(children: [
                ChatUnreadSummaryCard(
                  count: 20,
                  subject: 'Nhóm kỹ thuật',
                  notes: notes,
                  onOpenNote: opened.add,
                  summarize: (subject, list) async {
                    await Future<void>.delayed(const Duration(milliseconds: 100));
                    sent = list;
                    if (fail) return null;
                    return const AssistantSummaryReady('Nhóm bàn lịch nghiệm thu tủ điện tuần sau; khách cần xác nhận ngày.', [AssistantSummaryPoint('Chốt ngày nghiệm thu với khách', 3)]);
                  },
                ),
              ]),
            ),
          ));
          await tester.tap(find.byKey(const Key('chatUnreadSummaryAsk')));
          await tester.pump();
          expect(find.text('Đang tóm tắt…'), findsOneWidget);
          await tester.pump(const Duration(milliseconds: 150));
          expect(find.byKey(const Key('chatUnreadSummaryFailed')), findsOneWidget);
          expect(tester.takeException(), isNull);
          fail = false;
          await tester.tap(find.byKey(const Key('chatUnreadSummaryRetry')));
          await tester.pump(const Duration(milliseconds: 150));
          expect(sent, hasLength(20));
          expect(find.byKey(const Key('chatUnreadSummaryText')), findsOneWidget);
          expect(find.text('Còn chờ 1'), findsOneWidget);
          expect(tester.takeException(), isNull);
          await tester.tap(find.byKey(const Key('chatUnreadSummaryPoint_3')));
          expect(opened, [3]);
          await tester.tap(find.byKey(const Key('chatUnreadSummaryClose')));
          await tester.pump();
          expect(find.byKey(const Key('chatUnreadSummary')), findsNothing);
        });
      }
    }

    testWidgets('trong khung chat: không tràn ở 320 px chữ x1.5', (tester) async {
      await _open(tester, _Backend(kind: 'group', unread: 25), width: 320, scale: 1.5);
      expect(find.text('Tóm tắt 25 tin chưa đọc'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
