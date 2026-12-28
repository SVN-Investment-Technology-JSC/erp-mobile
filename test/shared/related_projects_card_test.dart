import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/workspace/data/datasources/workspace_api_base.dart';
import 'package:power_quality_analysis/features/workspace/data/datasources/workspace_related_objects_api.dart';
import 'package:power_quality_analysis/features/workspace/domain/models/related_object_models.dart';
import 'package:power_quality_analysis/shared/widgets/related_projects_card.dart';

class _FakeApi extends WorkspaceRelatedObjectsApi {
  _FakeApi(this.result);
  final WorkspaceApiResult<List<RelatedPlacement>> result;
  final calls = <String>[];

  @override
  Future<WorkspaceApiResult<List<RelatedPlacement>>> listByObject(String kind, String objectId) async {
    calls.add('$kind:$objectId');
    return result;
  }
}

Widget _host(Widget child) => MaterialApp(home: Scaffold(body: SingleChildScrollView(child: child)));

void main() {
  test('đường dẫn mở dự án / công việc cùng dạng web', () {
    const project = RelatedPlacement(id: 'l1', entityType: 'project', entityId: 'p1', projectId: 'p1', projectCode: 'DA01', projectName: 'A');
    const item = RelatedPlacement(id: 'l2', entityType: 'work_item', entityId: 'w 1', projectId: 'p1', projectCode: 'DA01', projectName: 'A');
    expect(project.webLink, '/modules/workspace?project=p1#projects/project/p1');
    expect(item.webLink, '/modules/workspace?project=p1#projects/work-item/w%201');
    expect(RelatedPlacement.fromJson({'id': 'x', 'entityType': 'work_item', 'entityId': 'w', 'projectId': 'p', 'projectCode': 'C', 'projectName': 'N', 'entityLabel': 'Lấy mẫu'}).entityLabel, 'Lấy mẫu');
  });

  testWidgets('hiện dự án và công việc đã gắn hồ sơ', (tester) async {
    final api = _FakeApi(const WorkspaceApiResult.success([
      RelatedPlacement(id: 'l1', entityType: 'project', entityId: 'p1', projectId: 'p1', projectCode: 'DA01', projectName: 'Thí nghiệm A'),
      RelatedPlacement(id: 'l2', entityType: 'work_item', entityId: 'w1', entityLabel: 'Lấy mẫu dầu', projectId: 'p2', projectCode: 'DA02', projectName: 'Lọc dầu'),
    ]));
    await tester.pumpWidget(_host(RelatedProjectsCard(kind: 'crm.customer', objectId: 'c1', api: api)));
    await tester.pumpAndSettle();
    expect(api.calls, ['crm.customer:c1']);
    expect(find.text('Dự án liên quan'), findsOneWidget);
    expect(find.text('DA01 · Thí nghiệm A'), findsOneWidget);
    expect(find.text('Lấy mẫu dầu'), findsOneWidget);
  });

  testWidgets('chưa có liên kết hoặc không dùng được Dự án: không vẽ gì', (tester) async {
    for (final result in [
      const WorkspaceApiResult<List<RelatedPlacement>>.success([]),
      const WorkspaceApiResult<List<RelatedPlacement>>.failure('Không có quyền', statusCode: 403),
    ]) {
      await tester.pumpWidget(_host(RelatedProjectsCard(kind: 'finance.payment', objectId: 'v1', api: _FakeApi(result))));
      await tester.pumpAndSettle();
      expect(find.text('Dự án liên quan'), findsNothing);
    }
  });
}
