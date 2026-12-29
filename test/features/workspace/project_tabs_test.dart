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
}
