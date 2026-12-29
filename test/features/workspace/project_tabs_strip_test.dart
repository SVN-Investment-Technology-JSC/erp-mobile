import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/workspace/data/datasources/workspace_api_base.dart';
import 'package:power_quality_analysis/features/workspace/data/datasources/workspace_user_settings_api.dart';
import 'package:power_quality_analysis/features/workspace/data/models/workspace_models.dart';
import 'package:power_quality_analysis/features/workspace/domain/project_tabs.dart';
import 'package:power_quality_analysis/features/workspace/domain/repositories/i_workspace_repository.dart';
import 'package:power_quality_analysis/features/workspace/presentation/controllers/workspace_controller.dart';
import 'package:power_quality_analysis/features/workspace/presentation/widgets/tabs/workspace_projects_tab_view.dart';

class _NoRepository implements IWorkspaceRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class _Settings extends WorkspaceUserSettingsApi {
  _Settings(this.result);
  final WorkspaceApiResult<ProjectTabConfig?> result;
  @override
  Future<WorkspaceApiResult<ProjectTabConfig?>> loadProjectTabs() async => result;
}

ProjectItem _p(String id, String name, {String status = 'active', String? role, DateTime? archivedAt}) => ProjectItem(
      id: id,
      code: id.toUpperCase(),
      name: name,
      status: status,
      myRole: role,
      archivedAt: archivedAt,
      projectType: 'Nhóm A',
    );

final _projects = [
  _p('a', 'Cầu Long Biên', role: 'manager'),
  _p('b', 'Đường cao tốc', status: 'planning', role: 'member'),
  _p('c', 'Trạm biến áp', status: 'completed', archivedAt: DateTime(2026, 11, 1)),
];

/// Cấu hình người dùng lưu ở server (tuỳ chỉnh trên web): một tab tự tạo vừa thêm, đã ghim sau "Bạn thực hiện".
final _saved = ProjectTabConfig.parse({
  'order': ['active', 'archived', 'all', 'manage', 'do', 'custom-cau', 'status.completed'],
  'enabled': ['active', 'archived', 'all', 'manage', 'do', 'custom-cau'],
  'known': [for (final p in kProjectTabPresets) p.id],
  'custom': [
    {
      'id': 'custom-cau',
      'name': 'Có chữ cầu',
      'role': 'any',
      'status': 'any',
      'groups': [
        [
          {'field': 'name', 'text': 'cau'},
        ],
      ],
    },
  ],
});

Future<WorkspaceController> _pump(
  WidgetTester tester,
  WorkspaceApiResult<ProjectTabConfig?> settings, {
  double width = 360,
  List<ProjectItem>? projects,
}) async {
  WorkspaceController.clearCache();
  tester.view.physicalSize = Size(width, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final controller = WorkspaceController(repository: _NoRepository(), initialTab: 2, settingsApi: _Settings(settings));
  controller.debugSetProjects(projects ?? _projects);
  await controller.loadProjectTabs();
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: ListenableBuilder(
        listenable: controller,
        builder: (context, _) => WorkspaceProjectsTabView(controller: controller, onProjectTap: (_) {}),
      ),
    ),
  ));
  await tester.pumpAndSettle();
  return controller;
}

List<String> _stripLabels(WidgetTester tester) {
  final strip = find.byKey(const Key('project-tab-strip'));
  return tester
      .widgetList<Text>(find.descendant(of: strip, matching: find.byType(Text)))
      .map((t) => t.data ?? '')
      .toList();
}

void main() {
  testWidgets('thanh tab theo cấu hình server: tab đang bật đúng thứ tự, kèm số, tab tự tạo lọc theo điều kiện', (tester) async {
    // 480px: dòng dự án (mã, trạng thái, tiến độ) vẽ bằng phông kiểm thử rộng hơn phông thật nên cần chỗ.
    final controller = await _pump(tester, WorkspaceApiResult.success(_saved), width: 480);
    // Tab ghim trên web hiện trên app cùng thứ tự; tab đang tắt ("Hoàn thành") không hiện.
    final labels = _stripLabels(tester);
    expect(labels.first, 'Đang làm 2');
    expect(labels, containsAllInOrder(['Lưu trữ 1', 'Tất cả 3', 'Bạn quản trị 1', 'Bạn thực hiện 1', 'Có chữ cầu 1']));
    expect(labels.where((l) => l.startsWith('Hoàn thành')), isEmpty);

    // Mặc định "Đang làm": dự án đã lưu trữ không có.
    expect(find.text('Trạm biến áp'), findsNothing);
    expect(find.text('Cầu Long Biên'), findsOneWidget);

    // Chọn tab tự tạo: chỉ dự án thoả điều kiện "tên chứa cầu" (bỏ dấu).
    await tester.ensureVisible(find.byKey(const ValueKey('project-tab-custom-cau')));
    await tester.tap(find.byKey(const ValueKey('project-tab-custom-cau')));
    await tester.pumpAndSettle();
    expect(controller.activeProjectTab.id, 'custom-cau');
    expect(find.text('Cầu Long Biên'), findsOneWidget);
    expect(find.text('Đường cao tốc'), findsNothing);

    // "Lưu trữ": chỉ dự án đã lưu trữ.
    await tester.ensureVisible(find.byKey(const ValueKey('project-tab-archived')));
    await tester.tap(find.byKey(const ValueKey('project-tab-archived')));
    await tester.pumpAndSettle();
    expect(find.text('Trạm biến áp'), findsOneWidget);
    expect(find.text('Cầu Long Biên'), findsNothing);
  });

  testWidgets('server cũ / lỗi: dùng bộ tab mặc định như web', (tester) async {
    await _pump(tester, const WorkspaceApiResult.failure('Cannot GET', statusCode: 404), width: 480);
    expect(_stripLabels(tester), ['Đang làm 2', 'Lưu trữ 1', 'Tất cả 3', 'Bạn quản trị 1', 'Bạn thực hiện 1']);
  });

  testWidgets('màn hẹp 320px: thanh tab cuộn ngang, không tràn; tab cuối vẫn chọn được', (tester) async {
    final controller = await _pump(tester, WorkspaceApiResult.success(_saved), width: 320, projects: const []);
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.byKey(const ValueKey('project-tab-custom-cau')));
    await tester.tap(find.byKey(const ValueKey('project-tab-custom-cau')));
    await tester.pumpAndSettle();
    expect(controller.activeProjectTab.id, 'custom-cau');
    expect(tester.takeException(), isNull);
  });
}
