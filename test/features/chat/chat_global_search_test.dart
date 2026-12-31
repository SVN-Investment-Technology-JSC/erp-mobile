import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/core/i18n/app_i18n.dart';
import 'package:power_quality_analysis/features/auth/presentation/providers/auth_provider.dart';
import 'package:power_quality_analysis/features/chat/data/models/chat_models.dart';
import 'package:power_quality_analysis/features/chat/data/services/chat_message_actions_api.dart';
import 'package:power_quality_analysis/features/chat/data/services/chat_search_api.dart';
import 'package:power_quality_analysis/features/chat/presentation/providers/chat_provider.dart';
import 'package:power_quality_analysis/features/chat/presentation/screens/chat_my_groups_screen.dart';
import 'package:power_quality_analysis/features/chat/presentation/widgets/components/chat_global_search_view.dart';
import 'package:power_quality_analysis/features/chat/presentation/widgets/components/chat_internal_view.dart';
import 'package:power_quality_analysis/shared/utils/search_highlight.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Máy chủ giả: [handler] trả (mã, JSON) theo yêu cầu, hoặc ném lỗi (mất mạng); ghi lại mọi yêu cầu.
class _Server implements HttpClientAdapter {
  _Server(this.handler);
  final (int, Object?) Function(RequestOptions o) handler;
  final requests = <RequestOptions>[];

  List<RequestOptions> to(String suffix) => requests.where((r) => r.path.endsWith(suffix)).toList();

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    requests.add(options);
    final (status, data) = handler(options);
    return ResponseBody.fromString(data == null ? '' : jsonEncode(data), status, headers: {
      Headers.contentTypeHeader: ['application/json'],
    });
  }

  @override
  void close({bool force = false}) {}
}

ChatSearchApi _api(_Server s) => ChatSearchApi(Dio(BaseOptions(baseUrl: 'http://x.invalid'))..httpClientAdapter = s);

class _FakeAuth extends AuthProvider {
  @override
  Future<void> init() async {}
  @override
  String? get userId => 'me';
  @override
  String? get tenantId => 't1';
}

final _people = [
  ChatPerson(id: 'u1', fullName: 'Nguyễn Văn Thông', email: 'thong@svn.vn'),
  ChatPerson(id: 'u2', fullName: 'Trần Đức', email: 'duc@svn.vn'),
  ChatPerson(id: 'me', fullName: 'Tôi Thông Báo', email: 'me@svn.vn'),
];

class _FakeChat extends ChatProvider {
  _FakeChat({this.seeded = const []});
  final List<ChatConversation> seeded;

  @override
  void init() {}
  @override
  Future<void> loadPeople({bool force = false}) async {}
  @override
  Future<void> loadAliases() async {}
  @override
  Future<void> loadPresence({bool silent = false}) async {}
  @override
  Future<void> loadConversations({bool silent = false}) async {}
  @override
  Future<void> loadUnreadCount({bool notify = true}) async {}
  @override
  List<ChatConversation> get conversations => seeded;
  @override
  List<ChatPerson> get people => _people;
  @override
  ChatPerson? personById(String? userId) => _people.where((p) => p.id == userId).firstOrNull;
}

Map<String, Object?> _conv(String id, String kind, {String? title, String? peer, int members = 3}) => {
  'id': id,
  'kind': kind,
  'title': title,
  'peerUserId': peer,
  'memberIds': const <String>[],
  'memberCount': members,
  'unreadCount': 0,
  'unreadMentionCount': 0,
  'createdAt': '2026-01-01T00:00:00Z',
};

Map<String, Object?> _hit(String id, String conv, String sender, String body, {String at = '2026-12-30T08:15:00Z'}) => {
  'conversationId': conv,
  'message': {'id': id, 'conversationId': conv, 'senderId': sender, 'kind': 'text', 'body': body, 'createdAt': at, 'updatedAt': at},
};

final _groupsBody = {
  'groups': [
    _conv('g1', 'group', title: 'Thông báo chung', members: 12),
    _conv('g2', 'group', title: 'Nhóm Kỹ thuật', members: 5),
    _conv('g3', 'group', title: 'Đội điện', members: 7),
  ],
  'hiddenIds': ['g2'],
};

/// Máy chủ "đủ" cho tìm "thong bao": 4 tin (còn trang sau) + 1 tin trang 2, 1 tệp, 3 nhóm, cuộc 1-1 d1 hỏi riêng.
(int, Object?) _fullHandler(RequestOptions o) {
  final p = o.path;
  if (p.endsWith('/search/messages')) {
    if (o.queryParameters['before'] == 'm4') {
      return (200, {'hits': [_hit('m5', 'g1', 'u2', 'thông báo cũ nhất', at: '2025-03-02T01:00:00Z')], 'hasMore': false, 'nextBefore': null});
    }
    return (200, {
      'hits': [
        _hit('m1', 'g1', 'u1', 'Mọi người đọc thông báo nghỉ Tết nhé'),
        _hit('m2', 'd1', 'me', 'Đã gửi Thông Báo cho anh'),
        _hit('m3', 'g1', 'u2', 'thong bao lich hop'),
        _hit('m4', 'g3', 'u2', 'Có thông báo mới'),
      ],
      'hasMore': true,
      'nextBefore': 'm4',
    });
  }
  if (p.endsWith('/search/files')) {
    return (200, {
      'hits': [
        {
          'conversationId': 'g1',
          'messageId': 'm9',
          'senderId': 'u2',
          'createdAt': '2026-12-29T02:00:00Z',
          'attachment': {'id': 'a1', 'fileName': 'Thong-bao-nghi-Tet.pdf', 'contentType': 'application/pdf', 'sizeBytes': 123456},
        },
      ],
      'hasMore': false,
    });
  }
  if (p.endsWith('/groups')) return (200, _groupsBody);
  if (p.endsWith('/conversations/d1')) return (200, {'conversation': _conv('d1', 'direct', peer: 'u1', members: 2)});
  return (404, {'message': 'Not Found'});
}

List<TextSpan> _spans(WidgetTester t) {
  final out = <TextSpan>[];
  for (final rt in t.widgetList<RichText>(find.byType(RichText))) {
    rt.text.visitChildren((s) {
      if (s is TextSpan) out.add(s);
      return true;
    });
  }
  return out;
}

bool _isHighlighted(WidgetTester t, String text) => _spans(t).any((s) => s.text == text && s.style?.fontWeight == FontWeight.w800);

Future<void> _pumpList(WidgetTester tester, _Server server, {double width = 420, double height = 1000, double textScale = 1}) async {
  SharedPreferences.setMockInitialValues({});
  await tester.runAsync(AppI18n.instance.init);
  tester.view.physicalSize = Size(width, height);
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
        builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)), child: child!),
        home: Scaffold(body: ChatInternalView(searchApi: _api(server))),
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 50));
}

Finder get _listSearchField => find.descendant(of: find.byKey(const Key('chatInternalSearchBar')), matching: find.byType(TextField));

void main() {
  group('tìm không dấu + tô chữ khớp (hàm chung)', () {
    test('gõ không dấu ra có dấu, đ → d, dấu tổ hợp, nhiều từ', () {
      expect(containsFolded('Thông báo nghỉ Tết', 'thong bao'), isTrue);
      expect(containsFolded('Đội điện', 'doi dien'), isTrue);
      expect(containsFolded('Đội điện', 'doi nuoc'), isFalse);
      expect(foldedMatchRanges('Mọi người đọc Thông Báo nhé', 'thong bao'), [(14, 23)]);
      expect(foldedMatchRanges('Trần Đức', 'duc'), [(5, 8)]);
      // Chữ gõ dạng tổ hợp (o + dấu mũ): đoạn khớp gồm cả dấu đứng sau.
      const nfd = 'thông bao';
      final r = foldedMatchRanges(nfd, 'thong');
      expect(r, [(0, 6)]);
      expect(nfd.substring(r.first.$1, r.first.$2), 'thông');
      // Cả cụm không có: tô từng từ.
      expect(foldedMatchRanges('báo cáo thông tin', 'thong bao'), [(0, 3), (8, 13)]);
      expect(foldedMatchRanges('abc', ''), isEmpty);
    });

    test('đoạn trích dài: cắt phía trước, giữ chữ khớp', () {
      final text = '${'Nội dung rất dài ' * 6}cuối cùng là thông báo';
      final s = searchSnippet(text, 'thong bao');
      expect(s.startsWith('…'), isTrue);
      expect(s.endsWith('thông báo'), isTrue);
      expect(searchSnippet('Ngắn\nthông báo', 'thong bao'), 'Ngắn thông báo');
    });
  });

  group('API tìm của chat nội bộ', () {
    test('tin nhắn: gửi q/before/limit, đọc hits + nextBefore; dưới 2 ký tự không gọi', () async {
      final server = _Server(_fullHandler);
      final api = _api(server);
      expect((await api.messages(' a ')).hits, isEmpty);
      expect(server.requests, isEmpty);
      final page = await api.messages(' thong bao ', before: 'm0', limit: 20);
      final q = server.requests.single;
      expect(q.path, '/api/platform/v1/chat/search/messages');
      expect(q.queryParameters, {'q': 'thong bao', 'before': 'm0', 'limit': 20});
      expect(page.hits.map((h) => h.message.id), ['m1', 'm2', 'm3', 'm4']);
      expect(page.hits[1].conversationId, 'd1');
      expect((page.hasMore, page.nextBefore), (true, 'm4'));
    });

    test('tệp và nhóm của tôi (kể cả nhóm đã ẩn)', () async {
      final api = _api(_Server(_fullHandler));
      final files = await api.files('thong bao', limit: 50);
      expect(files.hits.single.attachment.fileName, 'Thong-bao-nghi-Tet.pdf');
      expect(files.hits.single.messageId, 'm9');
      final groups = await api.groups();
      expect(groups.groups.map((g) => g.id), ['g1', 'g2', 'g3']);
      expect(groups.hiddenIds, {'g2'});
    });

    test('lỗi: máy chủ cũ / mất mạng ra câu ngắn', () async {
      final old = _api(_Server((_) => (404, {'message': 'Not Found'})));
      await expectLater(old.messages('thong'), throwsA(isA<ChatActionException>().having((e) => e.message, 'message', 'Máy chủ chưa hỗ trợ tính năng này.')));
      final down = _api(_Server((o) => throw DioException(requestOptions: o, type: DioExceptionType.connectionError)));
      await expectLater(down.groups(), throwsA(isA<ChatActionException>().having((e) => e.message, 'message', 'Mất kết nối, thử lại sau.')));
    });
  });

  group('danh sách chat nội bộ: tìm kiểu Zalo', () {
    testWidgets('gõ "thong bao": tab Tất cả · Liên hệ · Tin nhắn · File, tô chữ khớp, xem tất cả + tải trang sau', (tester) async {
      final server = _Server(_fullHandler);
      await _pumpList(tester, server);
      await tester.enterText(_listSearchField, 'thong bao');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      // Chưa đủ 300 ms: chưa hỏi máy chủ.
      expect(server.to('/search/messages'), isEmpty);
      await tester.pump(const Duration(milliseconds: 150));
      await tester.pumpAndSettle();

      for (final t in ['Tất cả', 'Liên hệ', 'Tin nhắn', 'File']) {
        expect(find.descendant(of: find.byKey(const Key('chatSearchTabs')), matching: find.text(t)), findsOneWidget);
      }
      expect(server.to('/search/messages').single.queryParameters['q'], 'thong bao');
      expect(server.to('/search/files').single.queryParameters['q'], 'thong bao');
      // Liên hệ: nhóm khớp tên (lọc tại máy, không dấu), không tính chính mình.
      expect(find.text('Liên hệ (1)'), findsOneWidget);
      expect(find.byKey(const Key('chatSearchGroup_g1')), findsOneWidget);
      expect(find.byKey(const Key('chatSearchPerson_me')), findsNothing);
      // Tin nhắn: 3 dòng + "Xem tất cả", số có "+" khi còn trang sau.
      expect(find.text('Tin nhắn (4+)'), findsOneWidget);
      expect(find.byKey(const Key('chatSearchMessage_m1')), findsOneWidget);
      expect(find.byKey(const Key('chatSearchMessage_m4')), findsNothing);
      expect(_isHighlighted(tester, 'thông báo'), isTrue);
      expect(_isHighlighted(tester, 'Thông Báo'), isTrue);
      // Cuộc 1-1 không có trong danh sách: hỏi riêng để có tên người kia.
      expect(find.descendant(of: find.byKey(const Key('chatSearchMessage_m2')), matching: find.text('Nguyễn Văn Thông')), findsOneWidget);
      expect(find.text('File (1)'), findsOneWidget);
      expect(find.byKey(const Key('chatSearchFile_a1')), findsOneWidget);
      expect(find.textContaining('120.6 KB · Trần Đức', findRichText: true), findsOneWidget);

      await tester.tap(find.byKey(const Key('chatSearchSeeAll_2')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('chatSearchMessages')), findsOneWidget);
      expect(find.byKey(const Key('chatSearchMessage_m4')), findsOneWidget);
      // Cuối danh sách: tải trang cũ hơn bằng before = nextBefore.
      expect(server.to('/search/messages').last.queryParameters['before'], 'm4');
      expect(find.byKey(const Key('chatSearchMessage_m5')), findsOneWidget);
      expect(find.text('02/03/2025'), findsOneWidget);
    });

    testWidgets('gõ tìm: con trỏ GIỮ ở ô tìm khi kết quả hiện ra và khi gõ tiếp (không nhảy xuống kết quả)', (tester) async {
      final server = _Server(_fullHandler);
      await _pumpList(tester, server);
      bool searchHasFocus() {
        final editable = tester.widget<EditableText>(find.descendant(of: _listSearchField, matching: find.byType(EditableText)));
        return editable.focusNode.hasPrimaryFocus;
      }
      for (final q in ['t', 'th', 'thong', 'thong bao']) {
        await tester.enterText(_listSearchField, q);
        // Không dùng pumpAndSettle: ô đang giữ con trỏ thì con trỏ nhấp nháy mãi (đúng là điều cần kiểm).
        for (var i = 0; i < 8; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(searchHasFocus(), isTrue, reason: 'sau khi gõ "$q" và kết quả hiện ra');
      }
      expect(find.byKey(const Key('chatSearchTabs')), findsOneWidget);
      // Đổi tab kết quả là thao tác của người dùng: không đòi giữ con trỏ. Gõ tiếp vẫn vào đúng ô.
    });

    testWidgets('gõ tiếp trong 300 ms: chỉ hỏi máy chủ một lần với chữ cuối', (tester) async {
      final server = _Server(_fullHandler);
      await _pumpList(tester, server);
      await tester.enterText(_listSearchField, 'th');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));
      await tester.enterText(_listSearchField, 'thong');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 320));
      await tester.pumpAndSettle();
      expect(server.to('/search/messages').map((r) => r.queryParameters['q']), ['thong']);
      // Một ký tự: về danh sách cũ, không tìm máy chủ.
      await tester.enterText(_listSearchField, 'z');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('chatGlobalSearch')), findsNothing);
      expect(server.to('/search/messages'), hasLength(1));
    });

    testWidgets('mất mạng: báo lỗi + "Thử lại"; không có gì: "Không tìm thấy kết quả"', (tester) async {
      var down = true;
      final server = _Server((o) {
        if (o.path.endsWith('/search/messages') && down) throw DioException(requestOptions: o, type: DioExceptionType.connectionError);
        if (o.path.contains('/search/')) return (200, {'hits': const [], 'hasMore': false});
        return (200, {'groups': const [], 'hiddenIds': const []});
      });
      await _pumpList(tester, server);
      await tester.enterText(_listSearchField, 'zzqq');
      await tester.pump(const Duration(milliseconds: 320));
      await tester.pumpAndSettle();
      expect(find.text('Mất kết nối, thử lại sau.'), findsOneWidget);
      expect(find.byKey(const Key('chatSearchRetry')), findsOneWidget);

      down = false;
      await tester.tap(find.byKey(const Key('chatSearchRetry')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('chatSearchError')), findsNothing);
      expect(find.text('Không tìm thấy kết quả'), findsOneWidget);
      expect(server.to('/search/messages'), hasLength(2));
    });

    testWidgets('màn 320 px, chữ x1.5: kết quả không vỡ', (tester) async {
      await _pumpList(tester, _Server(_fullHandler), width: 320, height: 640, textScale: 1.5);
      await tester.enterText(_listSearchField, 'thong bao');
      await tester.pump(const Duration(milliseconds: 320));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('chatGlobalSearch')), findsOneWidget);
      // Chữ to: hàng tab cuộn ngang được, tab "File" vẫn tới được.
      await tester.ensureVisible(find.text('File'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('File'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('chatSearchFile_a1')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('bấm kết quả mở đúng hội thoại, cuộn tới tin', () {
    testWidgets('tin, tệp, nhóm, cuộc phải hỏi riêng', (tester) async {
      final server = _Server(_fullHandler);
      final opened = <String>[];
      final groupsData = ChatMyGroups(
        groups: [for (final g in _groupsBody['groups']! as List) ChatConversation.fromJson(g as Map<String, dynamic>)],
        hiddenIds: const {'g2'},
      );
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AuthProvider>.value(value: _FakeAuth()),
            ChangeNotifierProvider<ChatProvider>.value(value: _FakeChat()),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: ChatGlobalSearchView(
                query: 'thong bao',
                api: _api(server),
                groups: groupsData.groups,
                hiddenGroupIds: groupsData.hiddenIds,
                debounce: Duration.zero,
                onOpenPerson: (p) => opened.add('person:${p.id}'),
                onOpenThread: (c, title, messageId) => opened.add('${c.id}|$title|$messageId'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('chatSearchMessage_m1')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('chatSearchMessage_m2')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('chatSearchFile_a1')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('chatSearchGroup_g1')));
      await tester.pumpAndSettle();
      expect(opened, [
        'g1|Thông báo chung|m1',
        'd1|Nguyễn Văn Thông|m2',
        'g1|Thông báo chung|m9',
        'g1|Thông báo chung|null',
      ]);
      expect(server.to('/conversations/d1'), hasLength(1));
    });

    testWidgets('Liên hệ: người khớp tên không dấu, bấm mở chat 1-1; cuộc 1-1 với người ngoài danh bạ vẫn tìm được', (tester) async {
      final opened = <String>[];
      final orphan = ChatConversation(id: 'd9', kind: 'direct', title: 'Phạm Đức (đã nghỉ)', peerUserId: 'old', createdAt: '');
      final known = ChatConversation(id: 'd1', kind: 'direct', title: 'Trần Đức', peerUserId: 'u2', createdAt: '');
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AuthProvider>.value(value: _FakeAuth()),
            ChangeNotifierProvider<ChatProvider>.value(value: _FakeChat(seeded: [orphan, known])),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: ChatGlobalSearchView(
                query: 'duc',
                api: _api(_Server((_) => (200, {'hits': const [], 'hasMore': false}))),
                debounce: Duration.zero,
                onOpenPerson: (p) => opened.add(p.id),
                onOpenThread: (c, _, _) => opened.add(c.id),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Liên hệ'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('chatSearchContacts')), findsOneWidget);
      expect(_isHighlighted(tester, 'Đức'), isTrue);
      // Người trong danh bạ chỉ một dòng (không lặp thêm dòng cuộc 1-1 của họ).
      expect(find.byKey(const Key('chatSearchGroup_d1')), findsNothing);
      await tester.tap(find.byKey(const Key('chatSearchPerson_u2')));
      await tester.tap(find.byKey(const Key('chatSearchGroup_d9')));
      expect(opened, ['u2', 'd9']);
    });
  });

  group('Nhóm của tôi', () {
    testWidgets('menu ⋯ hiện "Nhóm của tôi (N)", mở màn: số nhóm, nhãn "Đã ẩn", tìm không dấu', (tester) async {
      final server = _Server(_fullHandler);
      await _pumpList(tester, server);
      await tester.tap(find.byKey(const Key('chatListMoreButton')));
      await tester.pumpAndSettle();
      expect(server.to('/groups'), hasLength(1));
      expect(find.text('Nhóm của tôi (3)'), findsOneWidget);
      expect(tester.getTopLeft(find.text('Nhóm của tôi (3)')).dy, lessThan(tester.getTopLeft(find.text('Tin nhắn đã lưu')).dy));

      await tester.tap(find.text('Nhóm của tôi (3)'));
      await tester.pumpAndSettle();
      expect(find.byType(ChatMyGroupsScreen), findsOneWidget);
      expect(find.text('Nhóm của tôi (3)'), findsOneWidget);
      expect(find.byKey(const Key('myGroupHidden_g2')), findsOneWidget);
      expect(find.byKey(const Key('myGroupHidden_g1')), findsNothing);
      expect(find.text('12 thành viên'), findsOneWidget);

      await tester.enterText(find.byKey(const Key('myGroupsSearch')), 'ky thuat');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('myGroup_g2')), findsOneWidget);
      expect(find.byKey(const Key('myGroup_g1')), findsNothing);
      expect(_isHighlighted(tester, 'Kỹ thuật'), isTrue);
      await tester.enterText(find.byKey(const Key('myGroupsSearch')), 'khong co');
      await tester.pumpAndSettle();
      expect(find.text('Không tìm thấy nhóm'), findsOneWidget);
    });

    testWidgets('lỗi tải có "Thử lại"; bấm nhóm mở khung chat; 320 px chữ x1.5 không vỡ', (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var down = true;
      final server = _Server((o) {
        if (down) throw DioException(requestOptions: o, type: DioExceptionType.connectionError);
        return (200, _groupsBody);
      });
      final opened = <String>[];
      ChatMyGroups? loaded;
      await tester.pumpWidget(
        MultiProvider(
          providers: [ChangeNotifierProvider<ChatProvider>.value(value: _FakeChat())],
          child: MaterialApp(
            builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.5)), child: child!),
            home: ChatMyGroupsScreen(
              api: _api(server),
              onLoaded: (d) => loaded = d,
              open: (_, g, title) async => opened.add('${g.id}|$title'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Mất kết nối, thử lại sau.'), findsOneWidget);
      down = false;
      await tester.tap(find.byKey(const Key('myGroupsRetry')));
      await tester.pumpAndSettle();
      expect(loaded?.groups, hasLength(3));
      expect(find.text('Nhóm của tôi (3)'), findsOneWidget);
      await tester.tap(find.byKey(const Key('myGroup_g3')));
      await tester.pumpAndSettle();
      expect(opened, ['g3|Đội điện']);
      expect(tester.takeException(), isNull);
    });

    testWidgets('nút ⋯: số nhóm đổi khi menu đang mở', (tester) async {
      final count = ValueNotifier<int?>(null);
      var groups = 0;
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          appBar: AppBar(actions: [
            ChatListMoreButton(onSaved: () {}, onSettings: () {}, onMyGroups: () => groups++, myGroupsCount: count, onOpened: () => count.value = 7),
          ]),
        ),
      ));
      await tester.tap(find.byKey(const Key('chatListMoreButton')));
      await tester.pumpAndSettle();
      expect(find.text('Nhóm của tôi (7)'), findsOneWidget);
      await tester.tap(find.text('Nhóm của tôi (7)'));
      await tester.pumpAndSettle();
      expect(groups, 1);
    });
  });
}
