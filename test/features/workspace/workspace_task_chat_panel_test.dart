import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/workspace/data/models/workspace_models.dart';
import 'package:power_quality_analysis/features/workspace/data/services/workspace_service.dart';
import 'package:power_quality_analysis/features/workspace/presentation/widgets/sheets/workspace_task_chat_sheet.dart';

/// Trao đổi trong màn chi tiết công việc không tự vẽ bong bóng / ô soạn nữa: chỉ là lối vào khung chat dùng chung
/// (`ChatThreadScreen`) kèm tin mới nhất (chuẩn thao tác chat).
class _Service extends WorkspaceService {
  _Service(this.messages, {this.hasMore = false});
  final List<ProjectChatMessage> messages;
  final bool hasMore;
  final asked = <String>[];

  @override
  Future<ProjectChatThread> getChatThread(String entityType, String entityId, {String? before}) async {
    asked.add('$entityType:$entityId');
    return ProjectChatThread(messages: messages, hasMore: hasMore);
  }
}

StandaloneTaskItem _task() => const StandaloneTaskItem(
      id: 'w1',
      code: 'CV-1',
      title: 'Khảo sát',
      status: 'todo',
      priority: 'normal',
      assigneeUserId: 'u1',
      projectId: 'p1',
    );

ProjectChatMessage _message(String id, String body, {bool deleted = false, List<String> files = const []}) => ProjectChatMessage(
      id: id,
      body: body,
      createdBy: 'u2',
      createdAt: '2026-12-30T08:15:00Z',
      isDeleted: deleted,
      attachmentDocumentIds: files,
    );

Future<void> _pump(WidgetTester tester, _Service service) async {
  await tester.pumpWidget(MaterialApp(home: Scaffold(body: WorkspaceTaskChatPanel(key: UniqueKey(), task: _task(), service: service))));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('hiện số tin và tin mới nhất (bỏ tin đã xoá), không có ô soạn hay bong bóng riêng', (tester) async {
    final service = _Service([_message('a1', 'Đã khảo sát chưa?'), _message('a2', 'Xong rồi'), _message('a3', 'gone', deleted: true)]);
    await _pump(tester, service);
    expect(service.asked, ['work_item:w1']);
    expect(find.text('Trao đổi'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.textContaining('Xong rồi'), findsOneWidget);
    expect(find.textContaining('Đã khảo sát chưa?'), findsNothing);
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('chưa có tin thì báo gọn; tin chỉ có tệp hiện "[Tệp đính kèm]"; còn tin cũ thì số có dấu +', (tester) async {
    await _pump(tester, _Service(const []));
    expect(find.text('Chưa có tin nhắn'), findsOneWidget);
    await _pump(tester, _Service([_message('a1', '', files: ['d1'])], hasMore: true));
    expect(find.textContaining('[Tệp đính kèm]'), findsOneWidget);
    expect(find.text('1+'), findsOneWidget);
  });
}
