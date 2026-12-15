import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/chat/presentation/thread/work_chat_thread_backend.dart';
import 'package:power_quality_analysis/features/workspace/data/models/workspace_models.dart';
import 'package:power_quality_analysis/features/workspace/data/services/workspace_service.dart';
import 'package:power_quality_analysis/features/workspace/presentation/widgets/sheets/workspace_sheet_registry.dart';

class _Service extends WorkspaceService {
  _Service({this.throwError = false});
  final bool throwError;
  final asked = <String>[];

  @override
  Future<ProjectItem?> getProjectDetail(String id, {Map<String, String>? customerMap}) async {
    asked.add(id);
    if (throwError) throw Exception('403');
    return null; // không có quyền / đã xoá
  }
}

WorkChatThreadBackend _backend(WorkChatChannel channel, {WorkChatProjectOpener? opener}) =>
    WorkChatThreadBackend(channel: channel, workspace: _Service(), projectOpener: opener);

Future<BuildContext> _pumpHost(WidgetTester tester) async {
  late BuildContext ctx;
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (c) {
            ctx = c;
            return const SizedBox();
          },
        ),
      ),
    ),
  );
  return ctx;
}

/// Một lớp giả lập sheet đã đăng ký (sheet dự án hoặc chi tiết công việc) trong sổ.
class _Registered extends StatefulWidget {
  const _Registered({required this.label, this.projectId, this.taskId, this.onFocus});
  final String label;
  final String? projectId;
  final String? taskId;
  final void Function(String? taskId)? onFocus;

  @override
  State<_Registered> createState() => _RegisteredState();
}

class _RegisteredState extends State<_Registered> {
  VoidCallback? _off;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context)!;
    _off ??= widget.projectId != null
        ? WorkspaceSheetRegistry.registerProject(widget.projectId!, route, (t) => widget.onFocus?.call(t))
        : WorkspaceSheetRegistry.registerTask(() => widget.taskId!, route);
  }

  @override
  void dispose() {
    _off?.call();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(body: Text(widget.label));
}

Future<BuildContext> _push(WidgetTester tester, NavigatorState nav, Widget page) async {
  late BuildContext ctx;
  nav.push(MaterialPageRoute<void>(builder: (c) {
    ctx = c;
    return page;
  }));
  await tester.pumpAndSettle();
  return ctx;
}

void main() {
  group('mở từ chính sheet dự án: không chồng sheet mới', () {
    testWidgets('sheet dự án đang mở bên dưới: đóng khung trao đổi, quay về sheet đó và mở công việc', (tester) async {
      final ctx = await _pumpHost(tester);
      final nav = Navigator.of(ctx);
      final focused = <String?>[];
      await _push(tester, nav, _Registered(label: 'Dự án', projectId: 'p-9', onFocus: focused.add));
      final chatCtx = await _push(tester, nav, const Scaffold(body: Text('Trao đổi')));
      final service = _Service();
      await openWorkChatProjectDetail(chatCtx, projectId: 'p-9', workspace: service, taskId: 'wi-1');
      await tester.pumpAndSettle();
      expect(find.text('Trao đổi'), findsNothing);
      expect(find.text('Dự án'), findsOneWidget);
      expect(focused, ['wi-1']);
      expect(service.asked, isEmpty, reason: 'không tải lại dự án, không mở sheet mới');
    });

    testWidgets('chi tiết công việc đó đang mở phía trên sheet dự án: chỉ quay lại chi tiết công việc', (tester) async {
      final ctx = await _pumpHost(tester);
      final nav = Navigator.of(ctx);
      final focused = <String?>[];
      await _push(tester, nav, _Registered(label: 'Dự án', projectId: 'p-9', onFocus: focused.add));
      await _push(tester, nav, const _Registered(label: 'Chi tiết WI-1', taskId: 'wi-1'));
      final chatCtx = await _push(tester, nav, const Scaffold(body: Text('Trao đổi')));
      await openWorkChatProjectDetail(chatCtx, projectId: 'p-9', workspace: _Service(), taskId: 'wi-1');
      await tester.pumpAndSettle();
      expect(find.text('Chi tiết WI-1'), findsOneWidget);
      expect(find.text('Trao đổi'), findsNothing);
      expect(focused, isEmpty);
    });

    testWidgets('sheet đang mở là dự án khác: không quay về, mở dự án được hỏi như thường', (tester) async {
      final ctx = await _pumpHost(tester);
      final nav = Navigator.of(ctx);
      await _push(tester, nav, const _Registered(label: 'Dự án khác', projectId: 'p-1'));
      final chatCtx = await _push(tester, nav, const Scaffold(body: Text('Trao đổi')));
      final service = _Service();
      await openWorkChatProjectDetail(chatCtx, projectId: 'p-9', workspace: service, taskId: 'wi-1');
      await tester.pump();
      expect(service.asked, ['p-9']);
      expect(find.text('Trao đổi'), findsOneWidget);
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
    });
  });

  group('trao đổi công việc: bấm tiêu đề để mở dự án', () {
    test('công việc thuộc dự án: bấm được, mở đúng dự án và mở luôn công việc đó', () async {
      final opened = <String>[];
      final b = _backend(
        const WorkChatChannel(entityType: 'work_item', entityId: 'wi-1', projectId: 'p-9', title: 'Làm móng'),
        opener: (_, id, taskId) async => opened.add('$id/$taskId'),
      );
      expect(b.onHeaderTap, isNotNull);
      await b.onHeaderTap!(FakeBuildContext.instance);
      expect(opened, ['p-9/wi-1']);
void main() {
  group('trao đổi công việc: bấm tiêu đề để mở dự án', () {
    test('công việc thuộc dự án: bấm được, mở đúng id dự án (không phải id công việc)', () async {
      final opened = <String>[];
      final b = _backend(
        const WorkChatChannel(entityType: 'work_item', entityId: 'wi-1', projectId: 'p-9', title: 'Làm móng'),
        opener: (_, id) async => opened.add(id),
      );
      expect(b.onHeaderTap, isNotNull);
      await b.onHeaderTap!(FakeBuildContext.instance);
      expect(opened, ['p-9']);
    });

    test('kênh Trao đổi chung của dự án: mở dự án bằng id dự án', () async {
      final opened = <String>[];
      final b = _backend(
        const WorkChatChannel(entityType: 'project', entityId: 'p-3', projectId: 'p-3', title: 'Trao đổi chung'),
        opener: (_, id, taskId) async => opened.add('$id/$taskId'),
      );
      await b.onHeaderTap!(FakeBuildContext.instance);
      expect(opened, ['p-3/null']);
        opener: (_, id) async => opened.add(id),
      );
      await b.onHeaderTap!(FakeBuildContext.instance);
      expect(opened, ['p-3']);
    });

    test('công việc lẻ không thuộc dự án: tiêu đề không bấm được', () {
      final b = _backend(const WorkChatChannel(entityType: 'work_item', entityId: 'wi-2', projectId: '', title: 'Việc lẻ'));
      expect(b.onHeaderTap, isNull);
    });

    testWidgets('không có quyền xem / dự án đã xoá: báo gọn, không văng lỗi', (tester) async {
      final ctx = await _pumpHost(tester);
      final service = _Service();
      await openWorkChatProjectDetail(ctx, projectId: 'p-9', workspace: service);
      await tester.pump();
      expect(service.asked, ['p-9']);
      expect(find.textContaining('Không mở được dự án'), findsOneWidget);
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
    });

    testWidgets('máy chủ báo lỗi (ném ngoại lệ): vẫn chỉ báo toast', (tester) async {
      final ctx = await _pumpHost(tester);
      await openWorkChatProjectDetail(ctx, projectId: 'p-9', workspace: _Service(throwError: true));
      await tester.pump();
      expect(find.textContaining('Không mở được dự án'), findsOneWidget);
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
    });
  });
}

/// Ngữ cảnh giả cho opener thay thế (opener trong test không dùng ngữ cảnh).
class FakeBuildContext {
  FakeBuildContext._();
  static final BuildContext instance = _Ctx();
}

class _Ctx implements BuildContext {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}
