import 'package:power_quality_analysis/features/workspace/data/datasources/workspace_project_load_api.dart';
import 'package:power_quality_analysis/features/workspace/data/models/workspace_models.dart';
import 'package:power_quality_analysis/features/workspace/domain/project_involvement.dart';
import 'package:flutter_test/flutter_test.dart';

ProjectItem _project(String id, {String? role, List<String> perms = const [], String? owner, String? unit}) => ProjectItem(
      id: id,
      code: id,
      name: id,
      status: 'active',
      myRole: role,
      myPermissions: perms,
      ownerUserId: owner,
      orgUnitId: unit,
    );

void main() {
  group('projectRoleKind', () {
    test('chủ nhiệm luôn là quản trị', () {
      expect(projectRoleKind(_project('a', role: 'viewer', owner: 'u1'), 'u1'), 'manage');
    });
    test('vai hệ thống theo tên', () {
      expect(projectRoleKind(_project('a', role: 'owner'), 'u1'), 'manage');
      expect(projectRoleKind(_project('a', role: 'manager'), 'u1'), 'manage');
      expect(projectRoleKind(_project('a', role: 'member'), 'u1'), 'do');
      expect(projectRoleKind(_project('a', role: 'viewer'), 'u1'), 'follow');
    });
    test('vai tenant theo quyền', () {
      expect(projectRoleKind(_project('a', role: 'x', perms: ['project.manage_members']), 'u1'), 'manage');
      expect(projectRoleKind(_project('a', role: 'x', perms: ['project.update_related']), 'u1'), 'do');
      expect(projectRoleKind(_project('a', role: 'x', perms: ['project.read']), 'u1'), 'follow');
    });
    test('không phải thành viên thì không thuộc vai nào', () {
      expect(projectRoleKind(_project('a'), 'u1'), isNull);
    });
  });

  group('matchesProjectRole', () {
    final load = {'a': const ProjectWorkLoad(open: 2, notStarted: 1), 'b': const ProjectWorkLoad(open: 0)};
    test('thực hiện gồm cả dự án có việc còn mở được giao', () {
      expect(matchesProjectRole(_project('a', role: 'viewer'), 'do', userId: 'u', load: load), isTrue);
      expect(matchesProjectRole(_project('b', role: 'viewer'), 'do', userId: 'u', load: load), isFalse);
    });
    test('chờ bạn cần có việc chưa bắt đầu; chưa tải thì không khớp', () {
      expect(matchesProjectRole(_project('a'), 'pending', userId: 'u', load: load), isTrue);
      expect(matchesProjectRole(_project('b'), 'pending', userId: 'u', load: load), isFalse);
      expect(matchesProjectRole(_project('a'), 'pending', userId: 'u'), isFalse);
    });
    test('phòng ban bạn theo đơn vị kèm đơn vị con', () {
      final p = _project('a', unit: 'child');
      expect(matchesProjectRole(p, 'dept', userId: 'u', unitIds: {'child'}), isTrue);
      expect(matchesProjectRole(p, 'dept', userId: 'u', unitIds: {'other'}), isFalse);
      expect(matchesProjectRole(p, 'dept', userId: 'u'), isFalse);
    });
    test('any luôn khớp', () {
      expect(matchesProjectRole(_project('a'), 'any', userId: null), isTrue);
    });
  });

  test('workLoadByProject đọc items, bỏ dòng thiếu id', () {
    final map = workLoadByProject({
      'items': [
        {'projectId': 'p1', 'open': 3, 'notStarted': 2, 'overdue': 1},
        {'open': 9},
      ],
    });
    expect(map.keys, ['p1']);
    expect(map['p1']!.notStarted, 2);
    expect(workLoadByProject(null), isEmpty);
  });

  test('viewerUnitIds: chức danh lấy đơn vị cha, kèm đơn vị con', () {
    final nodes = [
      const OrgNode(id: 'root', isUnit: true),
      const OrgNode(id: 'dept', parentId: 'root', isUnit: true),
      const OrgNode(id: 'sub', parentId: 'dept', isUnit: true),
      const OrgNode(id: 'pos', parentId: 'dept', isUnit: false),
    ];
    expect(viewerUnitIds(nodes, ['pos']), {'dept', 'sub'});
    expect(viewerUnitIds(nodes, ['zzz']), isEmpty);
  });

  test('parseViewerUnitIds đọc danh bạ; thiếu orgNodes thì null', () {
    final data = {
      'people': [
        {'userId': 'u1', 'orgNodeIds': ['pos']},
      ],
      'orgNodes': [
        {'id': 'dept', 'kind': 'unit'},
        {'id': 'pos', 'parentId': 'dept', 'kind': 'position'},
      ],
    };
    expect(parseViewerUnitIds(data, 'u1'), {'dept'});
    expect(parseViewerUnitIds({'people': []}, 'u1'), isNull);
  });
}
