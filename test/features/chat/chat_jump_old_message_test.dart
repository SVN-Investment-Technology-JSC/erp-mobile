import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/core/i18n/app_i18n.dart';
import 'package:power_quality_analysis/features/auth/presentation/providers/auth_provider.dart';
import 'package:power_quality_analysis/features/chat/data/models/chat_models.dart';
import 'package:power_quality_analysis/features/chat/data/services/chat_message_actions_api.dart';
import 'package:power_quality_analysis/features/chat/presentation/providers/chat_provider.dart';
import 'package:power_quality_analysis/features/chat/presentation/screens/chat_thread_screen.dart';
import 'package:power_quality_analysis/features/chat/presentation/thread/chat_thread_backend.dart';
import 'package:power_quality_analysis/features/chat/presentation/thread/core_chat_thread_backend.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Bấm tin ghim "Tin ghim 1/5" / trích dẫn / kết quả tìm của tin CHƯA tải (nhóm đông, tin cũ hơn một trang): tải lùi từng trang tới khi gặp
/// như web `jumpTo`; trước đây chat nội bộ không có `loadAround` nên luôn báo "Không mở được tin nhắn này".

const int _pageSize = 30;

ChatMessage _m(int i, {String? id}) {
  final t = DateTime.utc(2026, 12, 1, 8).add(Duration(minutes: i)).toIso8601String();
  return ChatMessage(id: id ?? 'm${i.toString().padLeft(3, '0')}', conversationId: 'c1', senderId: i.isEven ? 'u2' : 'me', body: 'Tin số $i', createdAt: t, updatedAt: t);
}

/// Lịch sử [count] tin, trả theo trang [_pageSize] (cũ → mới) như máy chủ; ghi lại các mốc `before` được xin.
class _History {
  _History(this.count, {this.pins = const []});
  final int count;
  final List<ChatMessage> pins;
  final befores = <String?>[];
  late final List<ChatMessage> all = [for (var i = 0; i < count; i++) _m(i)];

  ChatMessagePageData page(String? before) {
    befores.add(before);
    final end = before == null ? all.length : all.indexWhere((m) => m.id == before);
    if (end < 0) return ChatMessagePageData(messages: [], members: []);
    final start = end - _pageSize < 0 ? 0 : end - _pageSize;
    return ChatMessagePageData(
      messages: all.sublist(start, end),
      members: const [],
      pins: [for (final p in pins) ChatPinnedMessage(message: p, pinnedBy: 'u2', pinnedAt: p.createdAt)],
      hasMore: start > 0,
    );
  }
}

class _Server implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async =>
      ResponseBody.fromString(jsonEncode({'message': 'Not Found'}), 404, headers: {
        Headers.contentTypeHeader: ['application/json'],
      });

  @override
  void close({bool force = false}) {}
}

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
  Future<void> loadAliases() async {}
  @override
  Future<void> loadConversations({bool silent = false}) async {}
  @override
  Future<void> loadUnreadCount({bool notify = true}) async {}
}

/// Nguồn chat NỘI BỘ thật ([CoreChatThreadBackend.loadAround] thật), chỉ thay phần tải trang + realtime.
class _GroupBackend extends CoreChatThreadBackend {
  _GroupBackend(this.history, {required super.chat})
    : super(
        conversation: ChatConversation(id: 'c1', kind: 'group', title: 'Nhóm 51 người', memberIds: const ['me', 'u2'], createdAt: ''),
        messageActions: ChatMessageActionsApi(Dio(BaseOptions(baseUrl: 'http://x.invalid'))..httpClientAdapter = _Server()),
      );
  final _History history;

  @override
  ChatMessagePageData? cachedPage() => null;
  @override
  Future<ChatMessagePageData> fetchPage({String? before}) async => history.page(before);
  @override
  void markRead(String lastMessageId) {}
  @override
  VoidCallback subscribe(ChatThreadListener listener) => () {};
  @override
  void emitTyping(bool typing) {}
}

Future<void> _open(WidgetTester tester, ChatThreadBackend backend) async {
  tester.view.physicalSize = const Size(400, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthProvider>.value(value: _FakeAuth()),
        ChangeNotifierProvider<ChatProvider>.value(value: _FakeChat()),
      ],
      child: MaterialApp(home: ChatThreadScreen(conversation: backend.conversation, title: 'Nhóm 51 người', backend: backend)),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await AppI18n.instance.init();
  });

  group('chatPageBackTo (như web jumpTo)', () {
    test('tin cũ hơn 3 trang: tải lùi từng trang tới khi gặp; trả mọi tin đã tải, còn tin cũ hơn thì hasMore', () async {
      final h = _History(200);
      final page = await chatPageBackTo('m075', fetch: (b) async => h.page(b));
      expect(page, isNotNull);
      expect(h.befores, [null, 'm170', 'm140', 'm110', 'm080'], reason: 'trang mới nhất rồi lùi từng trang');
      expect(page!.messages.map((m) => m.id), contains('m075'));
      expect(page.messages.first.id, 'm050');
      expect(page.messages.last.id, 'm199');
      expect(page.hasMore, isTrue);
    });

    test('khung đã có nhiều trang: tiếp từ tin cũ nhất đang có, không tải lại các trang giữa', () async {
      final h = _History(200);
      final page = await chatPageBackTo('m015', oldestLoadedId: 'm110', fetch: (b) async => h.page(b));
      expect(h.befores, [null, 'm110', 'm080', 'm050', 'm020']);
      expect(page!.messages.map((m) => m.id), containsAll(['m015', 'm000', 'm199']));
      expect(page.hasMore, isFalse, reason: 'đã tới tin đầu tiên');
    });

    test('tin mới hơn phần đang có: thấy ngay ở trang mới nhất', () async {
      final h = _History(200);
      final page = await chatPageBackTo('m199', oldestLoadedId: 'm100', fetch: (b) async => h.page(b));
      expect(h.befores, [null]);
      expect(page!.messages.any((m) => m.id == 'm199'), isTrue);
    });

    test('không có (đã thu hồi / trước mốc xoá hội thoại): null sau khi hết lịch sử; quá xa: dừng ở giới hạn trang; lỗi mạng: null', () async {
      final h = _History(100);
      expect(await chatPageBackTo('khong-co', fetch: (b) async => h.page(b)), isNull);
      expect(h.befores.length, 4, reason: '100 tin = 4 trang, hết thì dừng');
      final far = _History(2000);
      expect(await chatPageBackTo('m000', fetch: (b) async => far.page(b), maxPages: 5), isNull);
      expect(far.befores.length, 6);
      var n = 0;
      expect(await chatPageBackTo('m000', fetch: (b) async => n++ == 0 ? h.page(b) : null), isNull);
    });

    test('máy chủ trả lại cùng một trang: không lặp mãi', () async {
      final h = _History(100);
      var calls = 0;
      expect(await chatPageBackTo('m000', fetch: (b) async {
        calls++;
        return h.page(null);
      }), isNull);
      expect(calls, 2);
    });
  });

  group('chat nội bộ: bấm tin ghim của tin chưa tải', () {
    testWidgets('tin ghim cũ hơn 3 trang: tải lùi, mở được, không báo lỗi', (tester) async {
      final h = _History(120, pins: [_m(5)]);
      await _open(tester, _GroupBackend(h, chat: _FakeChat()));
      expect(find.text('Tin số 119'), findsOneWidget);
      expect(find.text('Tin số 5'), findsOneWidget, reason: 'nội dung tin ghim ở thanh ghim');
      final before = h.befores.length;
      await tester.tap(find.textContaining('Tin ghim'));
      await tester.pumpAndSettle();
      expect(h.befores.sublist(before).whereType<String>(), ['m090', 'm060', 'm030']);
      expect(find.textContaining('Không mở được tin nhắn này'), findsNothing);
      expect(find.text('Tin số 5', skipOffstage: false), findsNWidgets(2), reason: 'tin đã có trong khung (và ở thanh ghim)');
      expect(tester.takeException(), isNull);
    });

    testWidgets('tin không còn trong lịch sử: báo "Không mở được tin nhắn này"', (tester) async {
      // Tin ghim trỏ tới một tin không còn trong lịch sử người xem (trước mốc xoá hội thoại).
      final h = _History(60, pins: [_m(3, id: 'da-xoa')]);
      await _open(tester, _GroupBackend(h, chat: _FakeChat()));
      await tester.tap(find.textContaining('Tin ghim'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Không mở được tin nhắn này'), findsOneWidget);
    });
  });
}
