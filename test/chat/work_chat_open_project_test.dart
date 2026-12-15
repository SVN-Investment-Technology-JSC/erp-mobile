import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/chat/presentation/thread/work_chat_thread_backend.dart';
import 'package:power_quality_analysis/features/workspace/data/models/workspace_models.dart';
import 'package:power_quality_analysis/features/workspace/data/services/workspace_service.dart';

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
