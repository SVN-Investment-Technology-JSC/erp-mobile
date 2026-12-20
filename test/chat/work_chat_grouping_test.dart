import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/chat/data/services/work_chat_filter_memory.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:power_quality_analysis/features/chat/presentation/thread/work_chat_grouping.dart';
import 'package:power_quality_analysis/features/chat/presentation/widgets/components/workspace_chat_inbox_view.dart';
import 'package:power_quality_analysis/features/workspace/data/datasources/workspace_api_base.dart';
import 'package:power_quality_analysis/features/workspace/data/datasources/workspace_chat_inbox_api.dart';

WorkspaceChatInboxItem ch(
  String id, {
  String project = 'P1',
  String code = '',
  String title = 'Việc',
  String kind = 'work_item',
  String at = '2026-12-01T10:00:00Z',
  int unread = 0,
  bool muted = false,
  bool markedUnread = false,
  String? pinnedAt,
  String body = 'xin chào',
  String? alias,
}) =>
    WorkspaceChatInboxItem(
      channelId: 'c-$id',
      kind: kind,
      workItemId: id,
      workItemCode: code,
      workItemTitle: title,
      projectId: project,
      projectCode: 'DA-$project',
      projectName: 'Dự án $project',
      lastMessageBody: body,
      lastMessageSenderId: 'u1',
      lastMessageAt: at,
      unread: unread,
      muted: muted,
      markedUnread: markedUnread,
      pinnedAt: pinnedAt,
      alias: alias,
    );

String name(String id) => 'An';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    WorkChatFilterMemory.resetForTest();
  });

  group('gom theo dự án', () {
    test('200 kênh của 50 dự án thành 50 dòng', () {
      final items = [
        for (var p = 0; p < 50; p++) ...[
          ch('g$p', project: 'P$p', kind: 'project'),
          for (var w = 0; w < 4; w++) ch('w$p-$w', project: 'P$p', code: 'CV$w'),
        ],
      ];
      final groups = groupWorkChatByProject(items);
      expect(groups, hasLength(50));
      expect(groups.first.channels, hasLength(5));
      expect(groups.first.workItemCount, 4);
    });

    test('tổng chưa đọc dự án = cộng các kênh; đánh dấu chưa đọc tính 1', () {
      final g = groupWorkChatByProject([
        ch('a', code: 'CV1', unread: 3),
        ch('b', code: 'CV2', unread: 2),
        ch('c', code: 'CV3', markedUnread: true),
        ch('d', code: 'CV4'),
      ]).single;
      expect(g.unread, 6);
      expect(g.hasUnread, isTrue);
      expect(g.allUnreadMuted, isFalse);
    });

    test('huy hiệu xám khi mọi kênh chưa đọc đều tắt tiếng', () {
      final g = groupWorkChatByProject([ch('a', unread: 2, muted: true), ch('b')]).single;
      expect(g.allUnreadMuted, isTrue);
    });

    test('dự án nhảy lên theo tin mới nhất của bất kỳ kênh con; dự án có kênh ghim đứng đầu', () {
      final groups = groupWorkChatByProject([
        ch('a', project: 'A', at: '2026-12-01T09:00:00Z'),
        ch('b', project: 'B', at: '2026-12-01T08:00:00Z'),
        ch('b2', project: 'B', at: '2026-12-02T08:00:00Z'),
        ch('c', project: 'C', at: '2026-11-01T08:00:00Z', pinnedAt: '2026-11-02T00:00:00Z'),
      ]);
      expect(groups.map((g) => g.projectId), ['C', 'B', 'A']);
    });

    test('trong dự án: Trao đổi chung trước, rồi ghim, rồi mới nhất', () {
      final g = groupWorkChatByProject([
        ch('w1', at: '2026-12-03T00:00:00Z'),
        ch('w2', at: '2026-12-01T00:00:00Z', pinnedAt: '2026-12-01T00:00:00Z'),
        ch('gen', kind: 'project', at: '2026-11-01T00:00:00Z'),
        ch('w3', at: '2026-12-02T00:00:00Z'),
      ]).single;
      expect(g.channels.map((c) => c.workItemId), ['gen', 'w2', 'w1', 'w3']);
    });

    test('xem trước dòng dự án kèm mã công việc của tin mới nhất', () {
      final g = groupWorkChatByProject([
        ch('a', code: 'CV005', body: 'báo giá xong', at: '2026-12-05T00:00:00Z'),
        ch('gen', kind: 'project', body: 'cũ', at: '2026-12-01T00:00:00Z'),
      ]).single;
      expect(workChatGroupPreview(g, name), 'CV005 · An: báo giá xong');
      final onlyGeneral = groupWorkChatByProject([ch('gen', kind: 'project', body: 'chào')]).single;
      expect(workChatGroupPreview(onlyGeneral, name), 'An: chào');
    });

    test('tiêu đề kênh trong dự án', () {
      expect(workChatChannelTitle(ch('g', kind: 'project')), 'Trao đổi chung');
      expect(workChatChannelTitle(ch('a', code: 'CV5', title: 'Báo giá')), 'CV5 · Báo giá');
      expect(workChatChannelTitle(ch('a', code: 'CV5', title: 'Báo giá', alias: 'Giá')), 'Giá');
    });

    test('tìm dự án chứa kênh (cho liên kết sâu) và làm phẳng khi bung', () {
      final groups = groupWorkChatByProject([ch('a', project: 'A'), ch('b', project: 'B')]);
      expect(workChatGroupOfChannel(groups, 'B')?.projectId, 'B');
      expect(workChatGroupOfChannel(groups, 'zzz'), isNull);
      expect(flattenWorkChatRows(groups, {}), hasLength(2));
      expect(flattenWorkChatRows(groups, {'A'}), hasLength(3));
    });
  });

  group('màn hình', () {
    Future<void> pump(WidgetTester tester, FakeApi api, {void Function(WorkspaceChatInboxItem)? onOpen, Future<void> Function(String)? onProject, Future<void> Function(WorkspaceChatInboxItem)? onWork, double scale = 1, Size size = const Size(390, 800)}) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(size: size, textScaler: TextScaler.linear(scale)),
            child: Scaffold(
              body: WorkspaceChatInboxView(api: api, openChannelOverride: (i) async => onOpen?.call(i), openProjectOverride: onProject, openWorkItemOverride: onWork),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    final items = [
      ch('gen', kind: 'project', body: 'chung', at: '2026-12-01T00:00:00Z'),
      ch('w1', code: 'CV001', title: 'Báo giá', unread: 2, at: '2026-12-02T00:00:00Z'),
      ch('w2', code: 'CV002', title: 'Hợp đồng', unread: 1, at: '2026-12-03T00:00:00Z'),
      ch('x1', project: 'P2', code: 'CV010', title: 'Khảo sát', at: '2026-11-01T00:00:00Z'),
    ];

    testWidgets('một dòng mỗi dự án, tổng chưa đọc, bung ra thấy việc con kèm huy hiệu riêng', (tester) async {
      await pump(tester, FakeApi(items));
      expect(find.byKey(const Key('workChatProject-P1')), findsOneWidget);
      expect(find.byKey(const Key('workChatProject-P2')), findsOneWidget);
      expect(find.byKey(const Key('workChatChannel-w1')), findsNothing);
      // tổng 3 ở dòng dự án
      expect(find.descendant(of: find.byKey(const Key('workChatProject-P1')), matching: find.text('3')), findsOneWidget);
      await tester.tap(find.byKey(const Key('workChatProject-P1')));
      await tester.pumpAndSettle();
      expect(find.text('Trao đổi chung'), findsOneWidget);
      expect(find.descendant(of: find.byKey(const Key('workChatChannel-w1')), matching: find.text('2')), findsOneWidget);
      expect(find.descendant(of: find.byKey(const Key('workChatChannel-w2')), matching: find.text('1')), findsOneWidget);
    });

    testWidgets('dùng chat-inbox/groups khi máy chủ có: tổng chưa đọc theo máy chủ, không gọi đường phẳng', (tester) async {
      final api = ServerGroupsApi(items, serverUnread: {'P1': 7});
      await pump(tester, api);
      expect(find.byKey(const Key('workChatProject-P2')), findsOneWidget);
      expect(find.descendant(of: find.byKey(const Key('workChatProject-P1')), matching: find.text('7')), findsOneWidget);
      expect(api.flatCalls, 0);
      await tester.tap(find.byKey(const Key('workChatProject-P1')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('workChatChannel-w1')), findsOneWidget);
    });

    testWidgets('dòng dự án chỉ có mã · tên, không có xem trước tin; xem trước chỉ ở dòng việc con khi bung', (tester) async {
      await pump(tester, FakeApi(items));
      expect(find.text('DA-P1 · Dự án P1'), findsOneWidget);
      expect(find.textContaining('xin chào'), findsNothing);
      expect(find.textContaining(RegExp(r'\d+ công việc')), findsNothing);
      await tester.tap(find.byKey(const Key('workChatProject-P1')));
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: find.byKey(const Key('workChatChannel-w1')), matching: find.textContaining('xin chào')),
        findsOneWidget,
      );
    });

    testWidgets('kích thước giữ như dòng chat công việc cũ: tên ngắn không nới chiều cao, chữ 13.5', (tester) async {
      await pump(tester, FakeApi(items));
      final h = tester.getSize(find.byKey(const Key('workChatProject-P1'))).height;
      expect(h, lessThanOrEqualTo(62)); // avatar 40 + padding dọc 10×2 + viền
      final t = tester.widget<Text>(find.text('DA-P1 · Dự án P1'));
      expect(t.style?.fontSize, 13.5);
      await tester.tap(find.byKey(const Key('workChatProject-P1')));
      await tester.pumpAndSettle();
      expect(tester.getSize(find.byKey(const Key('workChatChannel-w1'))).height, lessThanOrEqualTo(72));
    });

    testWidgets('"Xem chi tiết dự án" mở trang DỰ ÁN (dòng dự án và dòng Trao đổi chung); việc con mở chi tiết công việc', (tester) async {
      final projects = <String>[];
      final works = <String>[];
      await pump(tester, FakeApi(items), onProject: (id) async => projects.add(id), onWork: (i) async => works.add(i.workItemId));
      // 1) nhấn giữ dòng dự án
      await tester.longPress(find.byKey(const Key('workChatProject-P1')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Xem chi tiết dự án'));
      await tester.pumpAndSettle();
      expect(projects, ['P1']);
      // 2) nhấn giữ dòng "Trao đổi chung" bên trong
      await tester.tap(find.byKey(const Key('workChatProject-P1')));
      await tester.pumpAndSettle();
      await tester.longPress(find.byKey(const Key('workChatChannel-gen')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Xem chi tiết dự án'));
      await tester.pumpAndSettle();
      expect(projects, ['P1', 'P1']);
      // 3) việc con → chi tiết công việc, không đụng tới trang dự án
      await tester.longPress(find.byKey(const Key('workChatChannel-w1')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Xem chi tiết công việc'));
      await tester.pumpAndSettle();
      expect(works, ['w1']);
      expect(projects.length, 2);
    });

    testWidgets('chạm dòng dự án bung luôn việc con (không cần chạm mũi tên)', (tester) async {
      await pump(tester, FakeApi(items));
      await tester.tap(find.text('DA-P1 · Dự án P1'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('workChatChannel-w1')), findsOneWidget);
    });

    testWidgets('tên dự án dài hiện đủ nhiều dòng, 320px chữ to không tràn', (tester) async {
      final long = [
        WorkspaceChatInboxItem(
          channelId: 'c1',
          kind: 'work_item',
          workItemId: 'wl',
          workItemCode: 'CV1',
          workItemTitle: 'Việc',
          projectId: 'PL',
          projectCode: 'DA-PL',
          projectName: 'Dự án cải tạo mở rộng nhà máy sản xuất phụ tùng ô tô giai đoạn hai khu công nghiệp phía Nam',
          lastMessageBody: 'Nội dung tin nhắn khá dài để kiểm tra xem dòng xem trước có bị cắt cụt vô lý hay không khi màn hình hẹp',
          lastMessageSenderId: 'u1',
          lastMessageAt: '2026-12-01T10:00:00Z',
          unread: 1,
        ),
      ];
      await pump(tester, FakeApi(long), scale: 1.6, size: const Size(320, 800));
      expect(tester.takeException(), isNull);
      final title = tester.widget<Text>(find.textContaining('Dự án cải tạo').first);
      expect(title.maxLines, greaterThanOrEqualTo(2));
    });

    testWidgets('nhấn giữ: dòng dự án ra menu dự án, dòng việc con ra menu công việc (không lẫn cấp)', (tester) async {
      await pump(tester, FakeApi(items));
      await tester.longPress(find.byKey(const Key('workChatProject-P1')));
      await tester.pumpAndSettle();
      expect(find.text('Xem chi tiết dự án'), findsOneWidget);
      expect(find.text('Đánh dấu đọc cả dự án'), findsOneWidget);
      expect(find.text('Tắt thông báo cả dự án'), findsOneWidget);
      expect(find.text('Ghim hội thoại'), findsNothing);
      await tester.tapAt(const Offset(5, 5)); // đóng menu
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('workChatProject-P1')));
      await tester.pumpAndSettle();
      await tester.longPress(find.byKey(const Key('workChatChannel-w1')));
      await tester.pumpAndSettle();
      expect(find.text('Xem chi tiết công việc'), findsOneWidget);
      expect(find.text('Đánh dấu đã đọc'), findsOneWidget);
      expect(find.text('Ghim hội thoại'), findsOneWidget);
      expect(find.text('Đánh dấu đọc cả dự án'), findsNothing);
    });

    testWidgets('bấm việc con mở đúng kênh', (tester) async {
      WorkspaceChatInboxItem? opened;
      await pump(tester, FakeApi(items), onOpen: (i) => opened = i);
      await tester.tap(find.byKey(const Key('workChatProject-P1')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('workChatChannel-w2')));
      await tester.pumpAndSettle();
      expect(opened?.workItemId, 'w2');
    });

    testWidgets('đang tìm kiếm thì tự bung dự án có kết quả', (tester) async {
      await pump(tester, FakeApi(items));
      await tester.enterText(find.byType(TextField), 'Báo');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('workChatChannel-w1')), findsOneWidget);
    });

    testWidgets('máy 320px chữ 1.6 không tràn', (tester) async {
      await pump(tester, FakeApi(items), scale: 1.6, size: const Size(320, 700));
      await tester.tap(find.byKey(const Key('workChatProject-P1')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('tải đủ nhiều trang để tổng chưa đọc dự án đúng', (tester) async {
      final many = [
        for (var i = 0; i < 120; i++) ch('m$i', project: 'P1', code: 'CV$i', unread: 1, at: '2026-12-01T00:${(i % 60).toString().padLeft(2, '0')}:00Z'),
      ];
      await pump(tester, FakeApi(many));
      expect(find.descendant(of: find.byKey(const Key('workChatProject-P1')), matching: find.text('99+')), findsOneWidget);
    });
  });
}

class FakeApi extends WorkspaceChatInboxApi {
  FakeApi(this.all);
  final List<WorkspaceChatInboxItem> all;

  @override
  Future<WorkspaceApiResult<WorkspaceChatInboxPage>> loadInbox({
    String? before,
    int? page,
    int limit = 25,
    String? q,
    String? filter,
    String? projectId,
  }) async {
    var list = all.where((i) {
      if (q != null && q.trim().isNotEmpty) {
        final needle = q.toLowerCase();
        if (!('${i.workItemTitle} ${i.projectName} ${i.workItemCode}'.toLowerCase().contains(needle))) return false;
      }
      return true;
    }).toList();
    final p = page ?? 1;
    final start = (p - 1) * limit;
    final slice = list.skip(start).take(limit).toList();
    return WorkspaceApiResult.success(
      WorkspaceChatInboxPage(items: slice, hasMore: start + limit < list.length, page: p, total: list.length, pageSize: limit),
    );
  }

  /// Mặc định giả lập máy chủ cũ chưa có `chat-inbox/groups` (404) → màn hình quay về đường phẳng.
  @override
  Future<WorkspaceApiResult<WorkspaceChatInboxGroupPage>> loadInboxGroups({
    int page = 1,
    int limit = 20,
    String? q,
    String? filter,
    String? projectId,
  }) async =>
      const WorkspaceApiResult.failure('404', statusCode: 404);

  @override
  Future<WorkspaceApiResult<WorkspaceChatInboxUnread>> loadUnread() async =>
      const WorkspaceApiResult.success(WorkspaceChatInboxUnread(total: 3));

  @override
  Future<WorkspaceApiResult<List<WorkspaceChatInboxProject>>> loadInboxProjects() async =>
      const WorkspaceApiResult.success(<WorkspaceChatInboxProject>[]);
}

/// Máy chủ có `chat-inbox/groups`: trả nhóm đã gom, tổng chưa đọc do máy chủ tính.
class ServerGroupsApi extends FakeApi {
  ServerGroupsApi(super.all, {this.serverUnread = const {}});
  final Map<String, int> serverUnread;
  int flatCalls = 0;

  @override
  Future<WorkspaceApiResult<WorkspaceChatInboxPage>> loadInbox({
    String? before,
    int? page,
    int limit = 25,
    String? q,
    String? filter,
    String? projectId,
  }) {
    flatCalls++;
    return super.loadInbox(before: before, page: page, limit: limit, q: q, filter: filter, projectId: projectId);
  }

  @override
  Future<WorkspaceApiResult<WorkspaceChatInboxGroupPage>> loadInboxGroups({
    int page = 1,
    int limit = 20,
    String? q,
    String? filter,
    String? projectId,
  }) async {
    final groups = groupWorkChatByProject(all);
    final slice = groups.skip((page - 1) * limit).take(limit).toList();
    return WorkspaceApiResult.success(
      WorkspaceChatInboxGroupPage(
        page: page,
        hasMore: page * limit < groups.length,
        groups: [
          for (final g in slice)
            WorkspaceChatInboxGroup(
              projectId: g.projectId,
              projectCode: g.projectCode,
              projectName: g.projectName,
              unread: serverUnread[g.projectId] ?? g.unread,
              lastChannelId: g.latest.workItemId,
              lastChannelKind: g.latest.kind,
              general: g.channels.where((c) => c.isProject).firstOrNull,
              items: g.channels.where((c) => !c.isProject).toList(),
            ),
        ],
      ),
    );
  }
}
