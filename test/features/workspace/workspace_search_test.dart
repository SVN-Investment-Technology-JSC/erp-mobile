import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/workspace/data/models/workspace_models.dart';
import 'package:power_quality_analysis/features/workspace/domain/workspace_search.dart';
import 'package:power_quality_analysis/features/workspace/presentation/widgets/components/workspace_my_tasks_view.dart';
import 'package:power_quality_analysis/shared/utils/search_match.dart';

ProjectItem _project(String id, String code, String name, {List<StandaloneTaskItem> tasks = const []}) =>
    ProjectItem(id: id, code: code, name: name, status: 'active', tasks: tasks, totalItems: tasks.length);

StandaloneTaskItem _task(String id, String code, String title) => StandaloneTaskItem(
      id: id,
      code: code,
      title: title,
      status: 'todo',
      priority: 'normal',
      assigneeUserId: 'u1',
    );

void main() {
  group('ô tìm Dự án: khớp đầu từ, gõ có dấu thì so dấu, mã khớp mọi đoạn, liên quan nhất lên đầu', () {
    final projects = [
      _project('1', 'DA-2023-07', 'Phòng Kinh doanh không dùng'),
      _project('2', 'DA-2024-01', 'Nhà máy Hồng Phong'),
      _project('3', 'DA-2024-02', 'Kho hông sau'),
      _project('4', 'DA-2025-03', 'Hồng Phong'),
    ];

    List<String> names(String query) =>
        rankBySearch(projects, compileSearch(query), projectSearchFields).map((p) => p.name).toList();

    test('"hong phong" không ra "Phòng ... không ..."; tên trùng hẳn lên đầu', () {
      expect(names('hong phong'), ['Hồng Phong', 'Nhà máy Hồng Phong']);
      expect(names('hồng phong'), ['Hồng Phong', 'Nhà máy Hồng Phong']);
    });

    test('gõ có dấu "hồng" không khớp "hông"; không dấu thì khớp cả hai', () {
      expect(names('hồng'), isNot(contains('Kho hông sau')));
      expect(names('hong'), containsAll(['Kho hông sau', 'Hồng Phong', 'Nhà máy Hồng Phong']));
    });

    test('mã khớp bất kỳ đoạn nào: "024" ra các dự án DA-2024-…', () {
      expect(names('024'), ['Nhà máy Hồng Phong', 'Kho hông sau']);
    });
  });

  group('ô tìm Công việc', () {
    final project = _project('p', 'DA-2024-01', 'Nhà máy Hồng Phong');

    test('việc ngoài dự án: tiêu đề khớp đầu từ, mã khớp mọi đoạn', () {
      final search = compileSearch('hong')!;
      expect(searchMatches(search, taskSearchFields(_task('a', 'CV-1', 'Họp phòng kỹ thuật'))), isFalse);
      expect(searchMatches(search, taskSearchFields(_task('b', 'CV-2', 'Kiểm tra trạm Hồng Lĩnh'))), isTrue);
      expect(searchMatches(compileSearch('V-2')!, taskSearchFields(_task('b', 'CV-2', 'X'))), isTrue);
    });

    test('việc trong dự án: gõ tên/mã dự án thì ra việc của dự án đó, tiêu đề vẫn xếp trước', () {
      final inTitle = _task('t1', 'CV-9', 'Bảo trì Hồng Phong');
      final other = _task('t2', 'CV-8', 'Lắp tủ điện');
      final search = compileSearch('hong phong')!;
      expect(searchMatches(search, taskSearchFields(other)), isFalse);
      expect(searchMatches(search, taskSearchFields(other, project: project)), isTrue);
      expect(
        rankBySearch([other, inTitle], search, (t) => taskSearchFields(t, project: project)).map((t) => t.id),
        ['t1', 't2'],
      );
      expect(searchMatches(compileSearch('2024')!, taskSearchFields(other, project: project)), isTrue);
    });
  });

  testWidgets('Công việc của tôi: gõ "hong phong" chỉ còn dự án Hồng Phong, không ra "Phòng ... không ..."', (tester) async {
    final projects = [
      _project('p1', 'DA-1', 'Phòng Kinh doanh không dùng', tasks: [_task('a', 'CV-1', 'Họp phòng')]),
      _project('p2', 'DA-2', 'Nhà máy Hồng Phong', tasks: [_task('b', 'CV-2', 'Lắp tủ điện')]),
    ];
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: WorkspaceMyTasksView(projects: projects, tasks: const [], onRefresh: () {})),
    ));
    await tester.pumpAndSettle();
    expect(find.text('2 dự án'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, 'hong phong');
    await tester.pumpAndSettle();
    expect(find.text('1 dự án'), findsOneWidget);
    expect(find.textContaining('Nhà máy Hồng Phong', findRichText: true), findsWidgets);
    expect(find.textContaining('Phòng Kinh doanh', findRichText: true), findsNothing);
  });
}
