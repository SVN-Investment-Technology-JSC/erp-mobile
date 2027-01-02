import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/chat/data/services/chat_draft_store.dart';
import 'package:power_quality_analysis/features/chat/presentation/screens/chat_thread_screen.dart';
import 'package:power_quality_analysis/features/connect/data/api/api_connect_repositories.dart';
import 'package:power_quality_analysis/features/connect/data/api/connect_http.dart' show ConnectApiException;
import 'package:power_quality_analysis/features/connect/data/connect_inbox_access.dart';
import 'package:power_quality_analysis/features/connect/data/mock/mock_connect_backend.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_message_actions.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_models.dart';
import 'package:power_quality_analysis/features/connect/presentation/chat/connect_message_search.dart';
import 'package:power_quality_analysis/features/connect/presentation/shell/customer_shell.dart';

import 'connect_test_support.dart';
import 'recording_transport.dart';

/// Thao tác tin giả: ghi lại mốc `before` của từng lần tìm tin; trang 1 có 4 tin (còn trang sau, `nextBefore = m4`), trang 2 có 1 tin.
class _FakeActions implements ConnectMessageActions {
  _FakeActions({this.failFiles = false});
  final bool failFiles;
  final messageCalls = <String?>[];
  final fileCalls = <String>[];

  static final _t0 = DateTime.utc(2026, 12, 30, 8);

  static ConnectMessageSearchHit _hit(String id, String conv, String title, String sender, String body, {String? name, bool group = true, DateTime? at}) =>
      ConnectMessageSearchHit(
        message: ConnectMessage(id: id, conversationId: conv, senderId: sender, senderName: name, body: body, createdAt: at ?? _t0),
        conversation: ConnectMessageConversationRef(id: conv, title: title, isGroup: group),
      );

  @override
  Future<ConnectMessageSearchPage> searchAllMessages(String query, {String? before, int? limit}) async {
    messageCalls.add(before);
    if (before == 'm4') {
      return ConnectMessageSearchPage(hits: [_hit('m5', 'conv-group', 'Nhóm dự án ABC', 'staff-9', 'thông báo cũ nhất', name: 'Lê Văn Kho', at: DateTime.utc(2025, 3, 2, 1))]);
    }
    return ConnectMessageSearchPage(
      hits: [
        _hit('m1', 'conv-group', 'Nhóm dự án ABC', 'staff-9', 'Mọi người đọc thông báo nghỉ Tết nhé', name: 'Lê Văn Kho'),
        _hit('m2', 'conv-direct', 'Nguyễn Văn An', 'me', 'Đã gửi Thông Báo cho anh', group: false),
        _hit('m3', 'conv-group', 'Nhóm dự án ABC', 'staff-9', 'thong bao lich hop', name: 'Lê Văn Kho'),
        _hit('m4', 'conv-group', 'Nhóm dự án ABC', 'staff-9', 'Có thông báo mới', name: 'Lê Văn Kho'),
      ],
      hasMore: true,
      nextBefore: 'm4',
    );
  }

  @override
  Future<ConnectFileSearchPage> searchAllFiles(String query, {int? limit}) async {
    fileCalls.add(query);
    if (failFiles) throw const ConnectApiException(status: 404, message: 'Not Found');
    return ConnectFileSearchPage(hits: [
      ConnectFileSearchHit(
        conversation: const ConnectMessageConversationRef(id: 'conv-group', title: 'Nhóm dự án ABC', isGroup: true),
        messageId: 'm9',
        senderId: 'staff-9',
        senderType: ConnectSenderType.staff,
        senderName: 'Lê Văn Kho',
        createdAt: DateTime.utc(2026, 12, 29, 2),
        attachment: const ConnectAttachment(id: 'a1', fileName: 'Thong_Bao_Ford.docx', contentType: 'application/vnd.openxmlformats-officedocument.wordprocessingml.document', sizeBytes: 123456),
      ),
    ]);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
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

/// Ô tìm (TextField theo [finder]) còn giữ con trỏ không: gõ tìm thì con trỏ phải nằm yên ở ô, không nhảy xuống kết quả (góp ý 31/12).
bool _fieldHasFocus(WidgetTester tester, Finder finder) {
  final editable = tester.widget<EditableText>(find.descendant(of: finder, matching: find.byType(EditableText)).first);
  return editable.focusNode.hasPrimaryFocus;
}

Future<void> _typeKeepsFocus(WidgetTester tester, Finder field) async {
  for (final q in ['t', 'th', 'thong', 'thong bao']) {
    await tester.enterText(field, q);
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(_fieldHasFocus(tester, field), isTrue, reason: 'sau khi gõ "$q" và kết quả hiện ra');
  }
  expect(find.byKey(const Key('chatSearchTabs')), findsOneWidget);
}

void main() {
  connectTestSetUpAll();

  group('API tìm của kênh khách (hai phía cùng đường dẫn)', () {
    test('search/files: gửi q + limit, đọc tệp, người gửi, hội thoại; search: gửi before', () async {
      for (final staff in [false, true]) {
        final t = RecordingTransport(staffSide: staff);
        t.reply = (method, path) => path == 'chat/search/files'
            ? {
                'hits': [
                  {
                    'conversation': {'id': 'c1', 'kind': 'group', 'title': 'Nhóm Ford'},
                    'messageId': 'm9',
                    'senderId': 's1',
                    'senderType': 'staff',
                    'senderName': 'Lê Văn Kho',
                    'createdAt': '2026-12-29T02:00:00Z',
                    'attachment': {'id': 'a1', 'fileName': 'Thong_Bao_Ford.docx', 'contentType': 'application/msword', 'sizeBytes': 2048, 'isImage': false},
                  },
                ],
                'hasMore': true,
              }
            : {'hits': const [], 'hasMore': false, 'nextBefore': null};
        final repo = ApiConnectChatRepository(t);
        final files = await repo.searchAllFiles('thong bao', limit: 30);
        expect(t.calls.last.path, 'chat/search/files');
        expect(t.calls.last.query, {'q': 'thong bao', 'limit': '30'});
        final hit = files.hits.single;
        expect((hit.conversation.id, hit.conversation.title, hit.conversation.isGroup), ('c1', 'Nhóm Ford', true));
        expect((hit.messageId, hit.senderId, hit.senderType, hit.senderName), ('m9', 's1', ConnectSenderType.staff, 'Lê Văn Kho'));
        expect((hit.attachment.id, hit.attachment.fileName, hit.attachment.sizeBytes), ('a1', 'Thong_Bao_Ford.docx', 2048));
        expect(hit.createdAt, DateTime.utc(2026, 12, 29, 2));
        expect(files.hasMore, isTrue);

        await repo.searchAllMessages('thong bao', before: 'm4', limit: 20);
        expect(t.calls.last.path, 'chat/search');
        expect(t.calls.last.query, {'q': 'thong bao', 'before': 'm4', 'limit': '20'});
      }
    });

    test('tên tệp khớp không dấu theo từng từ', () {
      expect(connectFileNameMatches('Thong_Bao_Ford.docx', 'thong bao'), isTrue);
      expect(connectFileNameMatches('Thông-báo nghỉ Tết.pdf', 'Thông báo'), isTrue);
      expect(connectFileNameMatches('Bao_cao_thong_ke.xlsx', 'thong bao'), isTrue);
      expect(connectFileNameMatches('Báo giá.pdf', 'thong bao'), isFalse);
      expect(connectFileNameMatches('abc.pdf', '  '), isFalse);
    });
  });

  group('màn kết quả của kênh khách = màn của chat nội bộ', () {
    Future<(_FakeActions, List<String>)> pump(WidgetTester tester, {double width = 420, double textScale = 1, bool failFiles = false}) async {
      await setScreen(tester, width: width, height: 760);
      final actions = _FakeActions(failFiles: failFiles);
      final opened = <String>[];
      await tester.pumpWidget(MaterialApp(
        builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)), child: child!),
        home: Scaffold(
          body: ConnectChatSearchView(
            query: 'thong bao',
            debounce: Duration.zero,
            sources: [ConnectSearchSource(key: 'demo', actions: actions, meId: 'me', label: 'Công ty Demo')],
            contacts: [
              ChatSearchContact(
                key: const Key('chatSearchThread_conv-tb'),
                title: 'Thông báo chung',
                leading: const SizedBox(width: 40, height: 40),
                onTap: () => opened.add('thread:conv-tb'),
              ),
            ],
            onOpen: (s, conv, msg) => opened.add('${s.key}|$conv|$msg'),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      return (actions, opened);
    }

    for (final width in [320.0, 480.0]) {
      testWidgets('${width.toInt()}px: 4 tab, tô "Thông báo", Tất cả tối đa 3 dòng, Xem tất cả → tải trang sau bằng before, File, bấm mở đúng tin', (tester) async {
        final (actions, opened) = await pump(tester, width: width);
        for (final t in ['Tất cả', 'Liên hệ', 'Tin nhắn', 'File']) {
          expect(find.descendant(of: find.byKey(const Key('chatSearchTabs')), matching: find.text(t)), findsOneWidget);
        }
        expect(actions.messageCalls, [null]);
        expect(actions.fileCalls, ['thong bao']);
        // Liên hệ: hội thoại khớp do màn gọi lọc, tên tô chữ khớp không dấu.
        expect(find.text('Liên hệ (1)'), findsOneWidget);
        expect(_isHighlighted(tester, 'Thông báo'), isTrue);
        // Tin nhắn: 3 dòng + "Xem tất cả", "+" khi còn trang sau; dòng của mình ghi "Bạn".
        expect(find.text('Tin nhắn (4+)'), findsOneWidget);
        expect(find.byKey(const Key('chatSearchMessage_m3')), findsOneWidget);
        expect(find.byKey(const Key('chatSearchMessage_m4')), findsNothing);
        expect(_isHighlighted(tester, 'thông báo'), isTrue);
        expect(_isHighlighted(tester, 'Thông Báo'), isTrue);
        expect(_spans(tester).any((s) => s.text == 'Bạn: '), isTrue);
        expect(_spans(tester).any((s) => s.text == 'Lê Văn Kho: '), isTrue);
        // File: tên tô chữ khớp, dòng phụ = cỡ · người gửi · hội thoại · giờ.
        expect(find.text('File (1)'), findsOneWidget);
        expect(find.byKey(const Key('chatSearchFile_a1')), findsOneWidget);
        expect(find.textContaining('120.6 KB · Lê Văn Kho · Nhóm dự án ABC', findRichText: true), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.ensureVisible(find.byKey(const Key('chatSearchSeeAll_2')));
        await tester.tap(find.byKey(const Key('chatSearchSeeAll_2')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('chatSearchMessages')), findsOneWidget);
        await tester.scrollUntilVisible(find.byKey(const Key('chatSearchMessage_m5')), 200, scrollable: find.byType(Scrollable).last);
        await tester.pumpAndSettle();
        // Cuối danh sách: tải trang cũ hơn bằng before = nextBefore, hết trang thì dừng.
        expect(actions.messageCalls, [null, 'm4']);
        expect(find.byKey(const Key('chatSearchMessage_m5')), findsOneWidget);
        expect(find.text('02/03/2025'), findsOneWidget);
        await tester.tap(find.byKey(const Key('chatSearchMessage_m5')));
        await tester.pump();

        await tester.tap(find.descendant(of: find.byKey(const Key('chatSearchTabs')), matching: find.text('File')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('chatSearchFiles')), findsOneWidget);
        await tester.tap(find.byKey(const Key('chatSearchFile_a1')));
        await tester.pump();

        await tester.tap(find.descendant(of: find.byKey(const Key('chatSearchTabs')), matching: find.text('Liên hệ')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('chatSearchThread_conv-tb')));
        await tester.pump();
        expect(opened, ['demo|conv-group|m5', 'demo|conv-group|m9', 'thread:conv-tb']);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('320 px chữ x1.5: hàng tab cuộn ngang, không vỡ; máy chủ chưa có search/files: câu ngắn + "Thử lại"', (tester) async {
      final (actions, _) = await pump(tester, width: 320, textScale: 1.5, failFiles: true);
      expect(find.text('Máy chủ chưa hỗ trợ tính năng này.'), findsOneWidget);
      await tester.tap(find.byKey(const Key('chatSearchRetry')));
      await tester.pumpAndSettle();
      expect(actions.fileCalls, hasLength(2));
      final fileTab = find.descendant(of: find.byKey(const Key('chatSearchTabs')), matching: find.text('File'));
      await tester.ensureVisible(fileTab);
      await tester.pumpAndSettle();
      await tester.tap(fileTab);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('chatSearchFiles')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    test('nhiều doanh nghiệp: hỏi mọi nguồn, gộp mới → cũ; trang sau chỉ hỏi nguồn còn trang bằng mốc riêng; một nguồn lỗi vẫn có kết quả', () async {
      final a = _FakeActions();
      final b = _FakeActions(failFiles: true);
      final source = ConnectChatSearchSource(() => [
        ConnectSearchSource(key: 'demo', actions: a, meId: 'me', label: 'Công ty Demo'),
        ConnectSearchSource(key: 'abc', actions: b, meId: 'me', label: 'ABC Logistics'),
      ]);
      final first = await source.messages('thong bao', limit: 20);
      expect(first.hits, hasLength(8));
      expect(first.hasMore, isTrue);
      final second = await source.messages('thong bao', before: first.nextBefore, limit: 20);
      expect(a.messageCalls, [null, 'm4']);
      expect(b.messageCalls, [null, 'm4']);
      expect(second.hits.map((h) => (h.id, h.conversation.source)), unorderedEquals([('m5', 'demo'), ('m5', 'abc')]));
      expect(first.hits.first.createdAt!.isAfter(second.hits.first.createdAt!), isTrue);
      expect(second.hasMore, isFalse);
      // Một nguồn lỗi (máy chủ cũ): vẫn có tệp của nguồn kia.
      final files = await source.files('thong bao', limit: 50);
      expect(files.hits.single.conversation.source, 'demo');
    });
  });

  group('phía khách: tab Chat', () {
    testWidgets('gõ "thong bao": 4 tab, Liên hệ là hội thoại khớp, tin + tệp từ máy chủ, Xem tất cả tải trang sau, bấm tệp mở đúng tin', (tester) async {
      final backend = await setUpConnectEnv();
      ChatDraftStore.instance.bind(userId: 'reset', tenantId: 'reset');
      await setScreen(tester, width: 360, height: 900);
      final t = backend.tenant('demo');
      t.conversations['conv-group'] = t.conversations['conv-group']!.copyWith(title: 'Nhóm thông báo ABC');
      for (var i = 0; i < 22; i++) {
        backend.append('demo', 'conv-group', 'cust-2', 'Thông báo số $i');
      }
      final file = backend.append('demo', 'conv-direct', 'staff-1', 'Gửi chị tệp',
          files: const [ConnectAttachment(id: 'att-tb', fileName: 'Thong_Bao_Ford.docx', contentType: 'application/msword', sizeBytes: 2048)]);
      final auth = TestAuth();
      await auth.addWalletSession(kTestSession);
      await tester.pumpWidget(wrapApp(auth: auth, home: const CustomerShell(initialTab: CustomerTab.chat)));
      await settle(tester);

      await tester.enterText(find.byKey(const Key('convSearch')), 'thong bao');
      await tester.pump(const Duration(milliseconds: 400));
      await settle(tester);
      for (final label in ['Tất cả', 'Liên hệ', 'Tin nhắn', 'File']) {
        expect(find.descendant(of: find.byKey(const Key('chatSearchTabs')), matching: find.text(label)), findsOneWidget);
      }
      expect(find.byKey(const Key('chatSearchThread_demo/conv-group')), findsOneWidget);
      expect(_isHighlighted(tester, 'thông báo'), isTrue);
      expect(find.text('Tin nhắn (20+)'), findsOneWidget);
      expect(find.byKey(const Key('chatSearchFile_att-tb')), findsOneWidget);
      expect(backend.calls.where((c) => c == 'chat.customer.searchFiles'), hasLength(1));
      expect(tester.takeException(), isNull);

      await tester.ensureVisible(find.byKey(const Key('chatSearchSeeAll_2')));
      await tester.tap(find.byKey(const Key('chatSearchSeeAll_2')));
      await settle(tester, frames: 12);
      expect(backend.calls.where((c) => c == 'chat.customer.searchAll'), hasLength(1));
      await tester.fling(find.byKey(const Key('chatSearchMessages')), const Offset(0, -4000), 4000);
      await settle(tester, frames: 12);
      expect(backend.calls.where((c) => c == 'chat.customer.searchAll'), hasLength(2), reason: 'cuộn cuối: tải trang sau');
      await tester.fling(find.byKey(const Key('chatSearchMessages')), const Offset(0, -4000), 4000);
      await settle(tester, frames: 12);
      expect(find.byKey(const Key('chatSearchMoreLoading')), findsNothing, reason: 'hết trang');

      await tester.tap(find.descendant(of: find.byKey(const Key('chatSearchTabs')), matching: find.text('File')));
      await settle(tester, frames: 10);
      await tester.tap(find.byKey(const Key('chatSearchFile_att-tb')));
      await settle(tester, frames: 14);
      final screen = tester.widget<ChatThreadScreen>(find.byType(ChatThreadScreen));
      expect(screen.conversation.id, 'conv-direct');
      expect(screen.initialMessageId, file.id);
    });

    testWidgets('gõ tìm: con trỏ giữ ở ô tìm khi kết quả hiện ra và khi gõ tiếp', (tester) async {
      await setUpConnectEnv();
      ChatDraftStore.instance.bind(userId: 'reset', tenantId: 'reset');
      await setScreen(tester, width: 360, height: 900);
      final auth = TestAuth();
      await auth.addWalletSession(kTestSession);
      await tester.pumpWidget(wrapApp(auth: auth, home: const CustomerShell(initialTab: CustomerTab.chat)));
      await settle(tester);
      await _typeKeepsFocus(tester, find.byKey(const Key('convSearch')));
    });

    testWidgets('một ký tự: danh sách như cũ, không hỏi máy chủ', (tester) async {
      final backend = await setUpConnectEnv();
      await setScreen(tester, width: 320, height: 700);
      final auth = TestAuth();
      await auth.addWalletSession(kTestSession);
      await tester.pumpWidget(wrapApp(auth: auth, home: const CustomerShell(initialTab: CustomerTab.chat)));
      await settle(tester);
      await tester.enterText(find.byKey(const Key('convSearch')), 'n');
      await settle(tester, frames: 8);
      expect(find.byKey(const Key('chatGlobalSearch')), findsNothing);
      expect(backend.calls.where((c) => c.contains('search')), isEmpty);
    });
  });

  group('phía nhân viên: tab Khách hàng', () {
    testWidgets('gõ tìm: con trỏ giữ ở ô tìm của tab Khách hàng khi kết quả hiện ra và khi gõ tiếp', (tester) async {
      await setUpConnectEnv();
      ConnectInboxAccess.resetCache();
      await setScreen(tester, width: 390, height: 900);
      await pumpStaffCustomers(tester, TestAuth(staff: true, grants: {'connect.inbox.view'}));
      await _typeKeepsFocus(tester, find.descendant(of: find.byKey(const Key('chatInternalSearchBar')), matching: find.byType(TextField)));
    });

    testWidgets('gõ "thong bao": 4 tab, Liên hệ = khách khớp, tin + tệp của kênh khách, bấm tin / tệp mở khung chat khách tại tin', (tester) async {
      final backend = await setUpConnectEnv();
      ConnectInboxAccess.resetCache();
      await setScreen(tester, width: 390, height: 900);
      final t = backend.tenant('demo');
      t.inbox['conv-tb'] = ConnectInboxItem(
        conversation: const ConnectConversation(id: 'conv-tb', kind: ConnectConversationKind.direct, title: 'Thông Báo Khách', participants: []),
        status: ConnectInboxStatus.open,
        assigneeId: MockConnectBackend.staffId,
      );
      final msg = backend.append('demo', 'conv-direct', 'cust-1', 'Em gửi thông báo nghỉ Tết');
      final file = backend.append('demo', 'conv-direct', MockConnectBackend.staffId, '',
          files: const [ConnectAttachment(id: 'att-ford', fileName: 'Thong_Bao_Ford.docx', contentType: 'application/msword', sizeBytes: 123456)]);
      await pumpStaffCustomers(tester, TestAuth(staff: true, grants: {'connect.inbox.view'}));
      final field = find.descendant(of: find.byKey(const Key('chatInternalSearchBar')), matching: find.byType(TextField));
      await tester.enterText(field, 'thong bao');
      await settle(tester, frames: 10);

      for (final label in ['Tất cả', 'Liên hệ', 'Tin nhắn', 'File']) {
        expect(find.descendant(of: find.byKey(const Key('chatSearchTabs')), matching: find.text(label)), findsOneWidget);
      }
      expect(find.byKey(const Key('chatSearchThread_conv-tb')), findsOneWidget);
      expect(find.byKey(const Key('chatSearchThread_conv-direct')), findsNothing);
      expect(_isHighlighted(tester, 'Thông Báo'), isTrue);
      expect(find.byKey(Key('chatSearchMessage_${msg.id}')), findsOneWidget);
      expect(_isHighlighted(tester, 'thông báo'), isTrue);
      expect(find.byKey(const Key('chatSearchFile_att-ford')), findsOneWidget);
      // Tệp của chính mình: "Bạn".
      expect(find.textContaining('120.6 KB · Bạn', findRichText: true), findsOneWidget);
      expect(backend.calls, containsAll(['chat.staff.searchAll', 'chat.staff.searchFiles']));
      expect(tester.takeException(), isNull);

      await tester.tap(find.byKey(Key('chatSearchMessage_${msg.id}')));
      await settle(tester, frames: 14);
      var screen = tester.widget<ChatThreadScreen>(find.byType(ChatThreadScreen));
      expect((screen.conversation.id, screen.initialMessageId), ('conv-direct', msg.id));
      Navigator.of(tester.element(find.byType(ChatThreadScreen))).pop();
      await settle(tester, frames: 12);

      await tester.tap(find.descendant(of: find.byKey(const Key('chatSearchTabs')), matching: find.text('File')));
      await settle(tester, frames: 10);
      await tester.tap(find.byKey(const Key('chatSearchFile_att-ford')));
      await settle(tester, frames: 14);
      screen = tester.widget<ChatThreadScreen>(find.byType(ChatThreadScreen));
      expect((screen.conversation.id, screen.initialMessageId), ('conv-direct', file.id));
    });
  });
}
