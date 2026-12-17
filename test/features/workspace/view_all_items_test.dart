import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/workspace/data/models/workspace_models.dart';
import 'package:power_quality_analysis/features/workspace/domain/models/project_access.dart';
import 'package:power_quality_analysis/features/workspace/presentation/widgets/components/workspace_my_tasks_view.dart';

StandaloneTaskItem _task(String id, {bool notAssigned = false}) => StandaloneTaskItem(
      id: id,
      code: 'CV-$id',
      title: 'Việc $id',
      status: 'todo',
      priority: 'normal',
      assigneeUserId: 'u-khac',
      notAssignedToMe: notAssigned,
    );

void main() {
  group('quyền "xem tất cả công việc của dự án" (work_item.view_all_items)', () {
    test('cờ notAssignedToMe đọc từ JSON, thiếu thì là việc của tôi (server cũ)', () {
      final flagged = StandaloneTaskItem.fromJson({
        'id': 'a',
        'code': 'CV-1',
        'title': 'A',
        'status': 'todo',
        'priority': 'normal',
        'assigneeUserId': 'u2',
        'notAssignedToMe': true,
      });
      final plain = StandaloneTaskItem.fromJson({
        'id': 'b',
        'code': 'CV-2',
        'title': 'B',
        'status': 'todo',
        'priority': 'normal',
        'assigneeUserId': 'u1',
      });
      expect(flagged.notAssignedToMe, isTrue);
      expect(plain.notAssignedToMe, isFalse);
    });

    test('quyền tuỳ chọn mặc định tắt: không nằm trong quyền nền, không vai hệ thống nào tự có', () {
      expect(ProjectAccess.allPermissions, isNot(contains(ProjectAccess.viewAllItems)));
      for (final role in ProjectAccess.defaultRolePermissions.keys) {
        expect(ProjectAccess.defaultRolePermissions[role], isNot(contains(ProjectAccess.viewAllItems)), reason: role);
      }
      final withPerm = ProjectAccess.of(role: 'custom_gs', permissions: ['project.view_related', ProjectAccess.viewAllItems]);
      expect(withPerm.granted, contains(ProjectAccess.viewAllItems));
      // Chỉ xem: có quyền này vẫn không tự có quyền ghi.
      expect(withPerm.canWrite, isFalse);
      expect(withPerm.canManage, isFalse);
    });

    testWidgets('dòng việc không giao cho tôi có chip "Không giao cho tôi", việc của tôi thì không', (tester) async {
      final project = ProjectItem(
        id: 'p1',
        code: 'DA-1',
        name: 'Dự án một',
        status: 'active',
        tasks: [_task('mine'), _task('khac', notAssigned: true)],
        totalItems: 2,
      );
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: WorkspaceMyTasksView(projects: [project], tasks: const [], onRefresh: () {}),
        ),
      ));
      await tester.pumpAndSettle();
      // Nhóm ít dự án thường đã mở sẵn; chưa mở thì bấm tiêu đề dự án.
      if (find.textContaining('Việc khac', findRichText: true).evaluate().isEmpty) {
        await tester.tap(find.textContaining('Dự án một', findRichText: true).first);
        await tester.pumpAndSettle();
      }
      expect(find.byKey(const ValueKey('not-assigned-khac')), findsOneWidget);
      expect(find.byKey(const ValueKey('not-assigned-mine')), findsNothing);
      expect(find.text('Không giao cho tôi'), findsOneWidget);
    });
  });
}
