import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/workspace/data/datasources/workspace_api_base.dart';
import 'package:power_quality_analysis/features/workspace/data/datasources/workspace_user_settings_api.dart';
import 'package:power_quality_analysis/features/workspace/data/models/workspace_models.dart';
import 'package:power_quality_analysis/features/workspace/domain/models/workspace_report_models.dart';
import 'package:power_quality_analysis/features/workspace/domain/project_tabs.dart';
import 'package:power_quality_analysis/features/workspace/domain/repositories/i_workspace_repository.dart';
import 'package:power_quality_analysis/features/workspace/presentation/controllers/workspace_controller.dart';
import 'package:power_quality_analysis/features/workspace/presentation/widgets/tabs/workspace_projects_tab_view.dart';

/// Máy chủ giả: chỉ có danh sách lưu trữ (tải khi cần), tổng lưu trữ (đếm tab) và danh mục cho điều kiện.
class _Repository implements IWorkspaceRepository {
  final List<ProjectItem> archived;
  final List<String> calls = [];
  _Repository(this.archived);

  @override
  Future<List<ProjectItem>> getProjects({
    Map<String, String>? customerMap,
    String? search,
    String? status,
    String? projectType,
    String? archived,
    int? page,
    int? pageSize,
  }) async {
    calls.add('getProjects $archived');
    return archived == 'only' ? this.archived : const [];
  }

  @override
  Future<int?> countProjects({String? status, String? archived}) async {
    calls.add('count $archived ${status ?? ''}');
    return this.archived.where((p) => status == null || p.status == status).length;
  }

  @override
  Future<List<String>> getProjectGroups() async => ['Nhóm A'];

  @override
  Future<List<TagItem>> getWorkspaceTags() async => const [TagItem(id: 'tag-1', name: 'Gấp')];

  @override
  Future<WorkspaceDirectoryResponse?> getDirectory() async => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class _Settings extends WorkspaceUserSettingsApi {
  _Settings(this.result, {this.saveResult});
  final WorkspaceApiResult<ProjectTabConfig?> result;
  final WorkspaceApiResult<ProjectTabConfig?>? saveResult;
  final List<Map<String, dynamic>> saved = [];

  @override
  Future<WorkspaceApiResult<ProjectTabConfig?>> loadProjectTabs() async => result;

  @override
  Future<WorkspaceApiResult<ProjectTabConfig?>> saveProjectTabs(ProjectTabConfig config) async {
    saved.add(config.toJson());
    return saveResult ?? WorkspaceApiResult.success(config);
  }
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

final _open = [
  _p('a', 'Cầu Long Biên', role: 'manager'),
  _p('b', 'Đường cao tốc', status: 'planning', role: 'member'),
];
final _archived = [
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

class _Harness {
  final WorkspaceController controller;
  final _Repository repository;
  final _Settings settings;
  _Harness(this.controller, this.repository, this.settings);
}

Future<_Harness> _pump(
  WidgetTester tester,
  WorkspaceApiResult<ProjectTabConfig?> settings, {
  double width = 360,
  double height = 800,
  double textScale = 1,
  List<ProjectItem>? projects,
  WorkspaceApiResult<ProjectTabConfig?>? saveResult,
}) async {
  WorkspaceController.clearCache();
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final repository = _Repository(_archived);
  final api = _Settings(settings, saveResult: saveResult);
  final controller = WorkspaceController(repository: repository, initialTab: 2, settingsApi: api);
  controller.debugSetProjects(projects ?? _open);
  await controller.loadProjectTabs();
  await tester.pumpWidget(MaterialApp(
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
      child: child!,
    ),
    home: Scaffold(
      body: ListenableBuilder(
        listenable: controller,
        builder: (context, _) => WorkspaceProjectsTabView(controller: controller, onProjectTap: (_) {}),
      ),
    ),
  ));
  await tester.pumpAndSettle();
  return _Harness(controller, repository, api);
}

List<String> _stripLabels(WidgetTester tester) {
  final strip = find.byKey(const Key('project-tab-strip'));
  return tester
      .widgetList<Text>(find.descendant(of: strip, matching: find.byType(Text)))
      .map((t) => t.data ?? '')
      .toList();
}

Future<void> _openCustomize(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('project-tabs-customize')));
  await tester.pumpAndSettle();
  expect(find.byKey(const ValueKey('project-tabs-sheet')), findsOneWidget);
}

void main() {
  testWidgets('thanh tab theo cấu hình server; không tải dự án lưu trữ chỉ để đếm', (tester) async {
    // 480px: dòng dự án (mã, trạng thái, tiến độ) vẽ bằng phông kiểm thử rộng hơn phông thật nên cần chỗ.
    final h = await _pump(tester, WorkspaceApiResult.success(_saved), width: 480);
    // Tab ghim trên web hiện trên app cùng thứ tự; số lưu trữ lấy từ tổng của máy chủ.
    final labels = _stripLabels(tester);
    expect(labels.first, 'Đang làm 2');
    expect(labels, containsAllInOrder(['Lưu trữ 1', 'Tất cả 3', 'Có chữ cầu']));
    expect(labels.where((l) => l.startsWith('Hoàn thành')), isEmpty);
    expect(h.repository.calls, contains('count only '));
    expect(h.repository.calls.where((c) => c.startsWith('getProjects')), isEmpty);

    // Mặc định "Đang làm": dự án đã lưu trữ không có.
    expect(find.text('Trạm biến áp'), findsNothing);
    expect(find.text('Cầu Long Biên'), findsOneWidget);

    // Mở "Lưu trữ": lúc này mới tải danh sách lưu trữ; số mọi tab đếm trên máy như web.
    await tester.ensureVisible(find.byKey(const ValueKey('project-tab-archived')));
    await tester.tap(find.byKey(const ValueKey('project-tab-archived')));
    await tester.pumpAndSettle();
    expect(h.repository.calls.where((c) => c == 'getProjects only').length, 1);
    expect(find.text('Trạm biến áp'), findsOneWidget);
    expect(find.text('Cầu Long Biên'), findsNothing);
    expect(_stripLabels(tester), containsAllInOrder(['Bạn quản trị 1', 'Bạn thực hiện 1', 'Có chữ cầu 1']));

    // Tab tự tạo: chỉ dự án thoả điều kiện "tên chứa cầu" (bỏ dấu).
    await tester.ensureVisible(find.byKey(const ValueKey('project-tab-custom-cau')));
    await tester.tap(find.byKey(const ValueKey('project-tab-custom-cau')));
    await tester.pumpAndSettle();
    expect(h.controller.activeProjectTab.id, 'custom-cau');
    expect(find.text('Cầu Long Biên'), findsOneWidget);
    expect(find.text('Đường cao tốc'), findsNothing);
  });

  testWidgets('server cũ / lỗi: dùng bộ tab mặc định như web', (tester) async {
    await _pump(tester, const WorkspaceApiResult.failure('Cannot GET', statusCode: 404), width: 480);
    expect(_stripLabels(tester), ['Đang làm 2', 'Lưu trữ 1', 'Tất cả 3', 'Bạn quản trị', 'Bạn thực hiện']);
  });

  testWidgets('màn hẹp 320px, chữ 1.3: thanh tab cuộn ngang, không tràn; tab cuối vẫn chọn được', (tester) async {
    final h = await _pump(tester, WorkspaceApiResult.success(_saved), width: 320, textScale: 1.3, projects: const []);
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.byKey(const ValueKey('project-tab-custom-cau')));
    await tester.tap(find.byKey(const ValueKey('project-tab-custom-cau')));
    await tester.pumpAndSettle();
    expect(h.controller.activeProjectTab.id, 'custom-cau');
    await _openCustomize(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Thêm tab: ghim và lưu ngay lên máy chủ (cùng khoá với web), chọn tab mới, đóng cửa sổ', (tester) async {
    final h = await _pump(tester, WorkspaceApiResult.success(_saved), width: 400, height: 900);
    await _openCustomize(tester);
    await tester.tap(find.byKey(const ValueKey('project-tabs-add')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('project-tab-name')), 'Cầu của tôi');
    // Điều kiện: Tên dự án chứa "long".
    await tester.tap(find.byKey(const ValueKey('project-tab-add-group')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('tab-field-name')));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Nhập chữ'), 'long');
    await tester.tap(find.byKey(const ValueKey('project-tab-form-submit')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('project-tabs-sheet')), findsNothing);
    final saved = h.settings.saved.single;
    final custom = (saved['custom'] as List).last as Map;
    expect(custom['name'], 'Cầu của tôi');
    expect(custom['role'], 'manage');
    expect(custom['groups'], [
      [
        {'field': 'name', 'text': 'long'},
      ],
    ]);
    final id = custom['id'] as String;
    // Ghim ngay sau tab đang bật cuối cùng ("Có chữ cầu").
    final enabled = saved['enabled'] as List;
    expect(enabled.last, id);
    final order = saved['order'] as List;
    expect(order.indexOf(id), order.indexOf('custom-cau') + 1);
    expect(h.controller.activeProjectTab.id, id);
    expect(_stripLabels(tester).last, startsWith('Cầu của tôi'));
    expect(find.text('Cầu Long Biên'), findsOneWidget);
  });

  testWidgets('bỏ ghim, xoá, Cập nhật: lưu một lần; đóng khi còn sửa dở thì hỏi', (tester) async {
    final h = await _pump(tester, WorkspaceApiResult.success(_saved), width: 400, height: 900);
    await _openCustomize(tester);
    await tester.tap(find.byKey(const ValueKey('project-tab-pin-archived')));
    await tester.pump();
    // Đóng khi còn sửa dở: hỏi lại, chọn ở lại.
    await tester.tap(find.byTooltip('Đóng'));
    await tester.pumpAndSettle();
    expect(find.text('Bỏ thay đổi?'), findsOneWidget);
    await tester.tap(find.text('Ở lại'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('project-tabs-sheet')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('project-tab-delete-custom-cau')));
    await tester.pump();
    expect(h.settings.saved, isEmpty);
    await tester.tap(find.byKey(const ValueKey('project-tabs-commit')));
    await tester.pumpAndSettle();

    final saved = h.settings.saved.single;
    expect(saved['enabled'], isNot(contains('archived')));
    expect(saved['custom'], isEmpty);
    expect(find.byKey(const ValueKey('project-tabs-sheet')), findsNothing);
    final labels = _stripLabels(tester);
    expect(labels.where((l) => l.startsWith('Lưu trữ') || l.startsWith('Có chữ cầu')), isEmpty);
  });

  testWidgets('Sửa tab tự tạo: đổi tên lưu ngay, cửa sổ vẫn mở', (tester) async {
    final h = await _pump(tester, WorkspaceApiResult.success(_saved), width: 400, height: 900);
    await _openCustomize(tester);
    await tester.tap(find.byKey(const ValueKey('project-tab-edit-custom-cau')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('project-tab-name')), 'Cầu đường');
    await tester.tap(find.byKey(const ValueKey('project-tab-form-submit')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('project-tabs-sheet')), findsOneWidget);
    final custom = (h.settings.saved.single['custom'] as List).single as Map;
    expect(custom['name'], 'Cầu đường');
    expect(custom['groups'], isNotEmpty);
    expect(h.controller.projectTabs.firstWhere((t) => t.id == 'custom-cau').title, 'Cầu đường');
  });

  testWidgets('lưu lỗi mạng: tab vẫn đổi trên app, báo lỗi, lần đọc sau gửi lại', (tester) async {
    final h = await _pump(
      tester,
      WorkspaceApiResult.success(_saved),
      width: 400,
      height: 900,
      saveResult: const WorkspaceApiResult.failure(null),
    );
    await _openCustomize(tester);
    await tester.tap(find.byKey(const ValueKey('project-tab-pin-archived')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('project-tabs-commit')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Chưa lưu được tab'), findsOneWidget);
    expect(h.controller.projectTabs.firstWhere((t) => t.id == 'archived').enabled, isFalse);
    await h.controller.loadProjectTabs();
    expect(h.settings.saved.length, 2);
    expect(h.controller.projectTabs.firstWhere((t) => t.id == 'archived').enabled, isFalse);
  });
}
