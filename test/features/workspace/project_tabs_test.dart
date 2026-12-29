import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/workspace/data/datasources/workspace_user_settings_api.dart';
import 'package:power_quality_analysis/features/workspace/data/models/workspace_models.dart';
import 'package:power_quality_analysis/features/workspace/domain/project_involvement.dart';
import 'package:power_quality_analysis/features/workspace/domain/project_tabs.dart';

ProjectItem _p(
  String id, {
  String name = '',
  String status = 'active',
  String? role,
  String? unit,
  DateTime? archivedAt,
  DateTime? createdAt,
  double progress = 0,
  List<String> tags = const [],
}) =>
    ProjectItem(
      id: id,
      code: id.toUpperCase(),
      name: name.isEmpty ? 'Dự án $id' : name,
      status: status,
      myRole: role,
      orgUnitId: unit,
      archivedAt: archivedAt,
      createdAt: createdAt,
      progressPercent: progress,
      tagIds: tags,
    );

List<String> _ids(Iterable<ProjectTab> tabs) => tabs.map((t) => t.id).toList();

void main() {
  group('đọc cấu hình tab từ server (cùng dạng với web)', () {
    test('sai dạng thì null (dùng bộ mặc định)', () {
      expect(ProjectTabConfig.parse(null), isNull);
      expect(ProjectTabConfig.parse('x'), isNull);
      expect(ProjectTabConfig.parse({'order': 'x', 'enabled': []}), isNull);
      expect(parseProjectTabSetting({'key': 'project-tabs', 'value': null, 'updatedAt': null}), isNull);
    });

    test('bỏ phần tử hỏng, cắt tên dài, đọc điều kiện', () {
      final config = parseProjectTabSetting({
        'key': 'project-tabs',
        'value': {
          'order': ['active', 1, '', 'custom-a'],
          'enabled': ['custom-a'],
          'known': [],
          'custom': [
            {
              'id': 'custom-a',
              'name': 'x' * 60,
              'role': 'manage',
              'status': 'open',
              'groups': [
                [
                  {'field': 'name', 'text': 'cầu'},
                  {'field': 'khong-co', 'text': 'x'},
                  {'field': 'status', 'values': []},
                ],
              ],
            },
            {'id': 'hong', 'name': 'Hỏng', 'role': 'nope', 'status': 'any'},
          ],
        },
      })!;
      expect(config.order, ['active', 'custom-a']);
      expect(config.custom, hasLength(1));
      expect(config.custom.first.name, hasLength(40));
      expect(config.custom.first.groups, hasLength(1));
      expect(config.custom.first.groups.first.map((c) => c.field), ['name']);
    });
  });

  group('ghép với bộ tab có sẵn', () {
    test('mặc định là bộ gọn như web', () {
      final tabs = resolveProjectTabs(null);
      expect(_ids(tabs.where((t) => t.enabled)), ['active', 'archived', 'all', 'manage', 'do']);
      expect(tabs.firstWhere((t) => t.id == 'do.active').title, 'Bạn thực hiện - Đang chạy');
      expect(tabs.firstWhere((t) => t.id == 'status.cancelled').title, 'Đã huỷ');
    });

    test('đúng thứ tự và trạng thái bật của người dùng; tab tự tạo vừa thêm (ghim) hiện ngay sau tab bật cuối', () {
      final tabs = resolveProjectTabs(ProjectTabConfig.parse({
        'order': ['active', 'archived', 'all', 'manage', 'do', 'custom-moi', 'status.planning'],
        'enabled': ['active', 'all', 'manage', 'do', 'custom-moi'],
        'known': [for (final p in kProjectTabPresets) p.id],
        'custom': [
          {'id': 'custom-moi', 'name': 'Tab mới', 'role': 'any', 'status': 'completed'},
        ],
      }));
      expect(_ids(tabs.where((t) => t.enabled)), ['active', 'all', 'manage', 'do', 'custom-moi']);
      expect(tabs.firstWhere((t) => t.id == 'custom-moi').title, 'Tab mới');
      // Tab cố định "Tất cả" luôn bật; tab không có trong thứ tự nối cuối.
      expect(tabs.length, kProjectTabPresets.length + 1);
    });

    test('tab có sẵn mới (chưa có trong known) bật theo mặc định của nó', () {
      final tabs = resolveProjectTabs(const ProjectTabConfig(order: ['all'], enabled: ['all'], known: ['all'], custom: []));
      expect(_ids(tabs.where((t) => t.enabled)), ['all', 'active', 'archived', 'manage', 'do']);
    });
  });

  group('lọc và đếm theo tab', () {
    final projects = [
      _p('a', name: 'Cầu Long Biên', role: 'manager', unit: 'u-con', tags: ['t1'], createdAt: DateTime.utc(2026, 12, 1, 3)),
      _p('b', name: 'Đường cao tốc', status: 'planning', role: 'member', progress: 60),
      _p('c', status: 'completed', role: 'viewer', archivedAt: DateTime(2026, 11, 1)),
      _p('d', status: 'cancelled'),
    ];
    const viewer = ProjectTabViewer(userId: 'me', load: {}, unitIds: {});

    ProjectTab tab(Map<String, dynamic> custom) => resolveProjectTabs(ProjectTabConfig.parse({
          'order': [],
          'enabled': [],
          'known': [],
          'custom': [custom],
        })).firstWhere((t) => t.id == custom['id']);

    List<String> matched(ProjectTab t, [ProjectTabViewer v = viewer]) =>
        projects.where((p) => matchesProjectTab(p, t, v)).map((p) => p.id).toList();

    test('tab có sẵn: trạng thái (Đang làm = chưa lưu trữ), vai trò', () {
      final byId = {for (final t in resolveProjectTabs(null)) t.id: t};
      expect(matched(byId['active']!), ['a', 'b', 'd']);
      expect(matched(byId['archived']!), ['c']);
      expect(matched(byId['all']!), ['a', 'b', 'c', 'd']);
      expect(matched(byId['manage']!), ['a']);
      expect(matched(byId['do']!), ['b']);
      expect(matched(byId['status.cancelled']!), ['d']);
    });

    test('điều kiện chữ bỏ dấu, nhiều nhóm là "hoặc", trong nhóm là "và"', () {
      final t = tab({
        'id': 'c1',
        'name': 'Cầu hoặc tiến độ',
        'role': 'any',
        'status': 'any',
        'groups': [
          [
            {'field': 'name', 'text': 'cau'},
          ],
          [
            {'field': 'progress', 'min': 50},
            {'field': 'status', 'values': ['planning']},
          ],
        ],
      });
      expect(matched(t), ['a', 'b']);
    });

    test('điều kiện ngày, nhãn, phòng ban (gồm đơn vị con)', () {
      expect(
        matched(tab({
          'id': 'c2',
          'name': 'Tạo tháng 12',
          'role': 'any',
          'status': 'any',
          'groups': [
            [
              {'field': 'createdAt', 'from': '2026-12-01', 'to': '2026-12-31'},
              {'field': 'tag', 'values': ['t1']},
            ],
          ],
        })),
        ['a'],
      );
      final dept = tab({
        'id': 'c3',
        'name': 'Phòng cha',
        'role': 'any',
        'status': 'any',
        'groups': [
          [
            {'field': 'orgUnit', 'values': ['u-cha']},
          ],
        ],
      });
      expect(matched(dept), isEmpty);
      final nodes = [const OrgNode(id: 'u-cha', isUnit: true), const OrgNode(id: 'u-con', parentId: 'u-cha', isUnit: true)];
      expect(matched(dept, ProjectTabViewer(userId: 'me', expandUnits: (ids) => withDescendantUnits(nodes, ids))), ['a']);
    });

    test('số đếm bằng số dòng lọc được, gồm cả tab tự tạo có điều kiện; tab thiếu dữ liệu người xem chưa có số', () {
      final custom = tab({
        'id': 'c4',
        'name': 'Thực hiện đang làm',
        'role': 'do',
        'status': 'open',
        'groups': [
          [
            {'field': 'name', 'text': 'đường'},
          ],
        ],
      });
      final tabs = [...resolveProjectTabs(null), custom];
      final counts = countProjectTabs(tabs, projects, viewer);
      for (final t in tabs) {
        expect(counts[t.id], projects.where((p) => matchesProjectTab(p, t, viewer)).length, reason: t.id);
      }
      expect(counts['c4'], 1);
      final early = countProjectTabs(tabs, projects, const ProjectTabViewer(userId: 'me'));
      expect(early.containsKey('dept'), isFalse);
      expect(early.containsKey('pending'), isFalse);
      expect(early['all'], 4);
    });
  });

  group('Tuỳ chỉnh tab trên app (như web)', () {
    const input = CustomTabInput(
      name: '  Có chữ cầu ',
      role: 'any',
      status: 'open',
      groups: [
        [ProjectTabCondition(field: 'name', text: 'cau'), ProjectTabCondition(field: 'code')],
      ],
    );

    test('thêm tab là ghim: bật, ngay sau tab đang bật cuối cùng', () {
      final tabs = resolveProjectTabs(null);
      final lastOn = tabs.lastIndexWhere((t) => t.enabled);
      final next = addCustomTab(tabs, input, 'custom-x');
      expect(next.indexWhere((t) => t.id == 'custom-x'), lastOn + 1);
      final added = next.firstWhere((t) => t.id == 'custom-x');
      expect(added.enabled, isTrue);
      expect(added.builtin, isFalse);
      expect(added.title, 'Có chữ cầu');
      // Điều kiện trống bị bỏ khi lưu.
      expect(added.groups.single.single.field, 'name');
    });

    test('lưu rồi đọc lại (cùng dạng JSON web đọc): giữ thứ tự, ghim, tab tự tạo, điều kiện', () {
      var tabs = addCustomTab(resolveProjectTabs(null), input, 'custom-x');
      tabs = toggleTab(tabs, 'archived');
      tabs = shiftTab(tabs, 'custom-x', -1);
      final json = configFromTabs(tabs).toJson();
      expect(json['known'], [for (final p in kProjectTabPresets) p.id]);
      expect((json['custom'] as List).single, {
        'id': 'custom-x',
        'name': 'Có chữ cầu',
        'role': 'any',
        'status': 'open',
        'groups': [
          [
            {'field': 'name', 'text': 'cau'},
          ],
        ],
      });
      final back = resolveProjectTabs(ProjectTabConfig.parse(json));
      expect(sameTabs(back, tabs), isTrue);
      expect(back.firstWhere((t) => t.id == 'archived').enabled, isFalse);
    });

    test('tab cố định không tắt được; xoá chỉ tab tự tạo', () {
      final tabs = addCustomTab(resolveProjectTabs(null), input, 'custom-x');
      expect(toggleTab(tabs, 'all').firstWhere((t) => t.id == 'all').enabled, isTrue);
      expect(removeCustomTab(tabs, 'active').length, tabs.length);
      expect(removeCustomTab(tabs, 'custom-x').any((t) => t.id == 'custom-x'), isFalse);
    });

    test('đổi tên / điều kiện giữ trạng thái ghim', () {
      var tabs = addCustomTab(resolveProjectTabs(null), input, 'custom-x');
      tabs = toggleTab(tabs, 'custom-x');
      tabs = updateCustomTab(tabs, 'custom-x', const CustomTabInput(name: 'Tên mới', role: 'manage', status: 'any'));
      final t = tabs.firstWhere((t) => t.id == 'custom-x');
      expect(t.title, 'Tên mới');
      expect(t.role, 'manage');
      expect(t.enabled, isFalse);
      expect(t.groups, isEmpty);
    });

    test('kéo thả: chỉ số kiểu ReorderableListView', () {
      final tabs = resolveProjectTabs(null).take(3).toList(); // active, archived, all
      expect(reorderTab(tabs, 0, 3).map((t) => t.id), ['archived', 'all', 'active']);
      expect(reorderTab(tabs, 2, 0).map((t) => t.id), ['all', 'active', 'archived']);
    });

    test('kiểm tra như web', () {
      final tabs = resolveProjectTabs(null);
      expect(validateCustomTab(const CustomTabInput(name: ' ', role: 'any', status: 'open'), tabs), 'Nhập tên tab.');
      expect(
        validateCustomTab(const CustomTabInput(name: 'X', role: 'any', status: 'any'), tabs),
        contains('trùng với "Tất cả"'),
      );
      expect(
        validateCustomTab(
          const CustomTabInput(name: 'X', role: 'any', status: 'any', groups: [
            [ProjectTabCondition(field: 'progress', min: 80, max: 20)],
          ]),
          tabs,
        ),
        contains('Tiến độ (%)'),
      );
      var many = tabs;
      for (var i = 0; i < kMaxCustomProjectTabs; i++) {
        many = addCustomTab(many, const CustomTabInput(name: 'T', role: 'manage', status: 'any'), 'custom-$i');
      }
      expect(validateCustomTab(const CustomTabInput(name: 'T', role: 'manage', status: 'any'), many), contains('Tối đa'));
      // Sửa tab có sẵn trong giới hạn vẫn được.
      expect(validateCustomTab(const CustomTabInput(name: 'T', role: 'manage', status: 'any'), many, exceptId: 'custom-0'), isNull);
      expect(newCustomTabId(many, seed: 35), 'custom-z');
      expect(suggestTabName('manage', 'completed'), 'Bạn quản trị - Hoàn thành');
    });

    test('chưa tải dự án lưu trữ: tab Đang làm đếm trên máy, tab trạng thái cộng tổng máy chủ, tab khác chưa có số', () {
      final open = [
        _p('a', role: 'manager'),
        _p('b', status: 'completed', role: 'member'),
      ];
      final tabs = [
        ...resolveProjectTabs(null).where((t) => ['active', 'archived', 'all', 'status.completed', 'manage', 'do'].contains(t.id)),
        const ProjectTab(id: 'custom-open', role: 'manage', status: 'open', builtin: false, label: 'Q'),
      ];
      final counts = countProjectTabsWithoutArchived(tabs, open, const ProjectTabViewer(), {'': 486, 'completed': 400});
      expect(counts['active'], 2);
      expect(counts['archived'], 486);
      expect(counts['all'], 488);
      expect(counts['status.completed'], 401);
      expect(counts['custom-open'], 1);
      // Vai trò mọi trạng thái: có thể gồm dự án lưu trữ, chưa đếm được.
      expect(counts.containsKey('manage'), isFalse);
      expect(counts.containsKey('do'), isFalse);
      expect(projectTabNeedsArchived(tabs.firstWhere((t) => t.id == 'active')), isFalse);
      expect(projectTabNeedsArchived(tabs.firstWhere((t) => t.id == 'manage')), isTrue);
    });
  });
}
