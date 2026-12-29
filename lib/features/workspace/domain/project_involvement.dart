import '../data/models/workspace_models.dart';

/// Vai trò của người xem trong danh sách dự án (web `project-list-tabs.ts`): `any` không xét.
const List<String> kProjectRoleFilters = ['any', 'manage', 'do', 'follow', 'dept', 'pending'];

/// Số việc còn mở của người xem trong một dự án (web `MyWorkProjectLoadEntry`).
class ProjectWorkLoad {
  final int open;
  final int notStarted;
  final int overdue;

  const ProjectWorkLoad({this.open = 0, this.notStarted = 0, this.overdue = 0});
}

/// Một node cây cơ cấu (web `DirectoryOrgNode`): đơn vị `unit` hoặc chức danh `position`.
class OrgNode {
  final String id;
  final String? parentId;
  final bool isUnit;

  /// Tên node (để chọn "Phòng ban phụ trách" trong điều kiện của tab tự tạo).
  final String? name;

  const OrgNode({required this.id, this.parentId, required this.isUnit, this.name});
}

/// Đổi phản hồi `GET /my-work/project-load` thành bản đồ theo id dự án (web `workLoadByProject`).
Map<String, ProjectWorkLoad> workLoadByProject(dynamic data) {
  final raw = data is Map ? (data['items'] ?? (data['data'] is Map ? (data['data'] as Map)['items'] : null)) : null;
  final result = <String, ProjectWorkLoad>{};
  if (raw is! List) return result;
  int n(dynamic v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}') ?? 0;
  for (final entry in raw) {
    if (entry is! Map) continue;
    final id = entry['projectId']?.toString() ?? '';
    if (id.isEmpty) continue;
    result[id] = ProjectWorkLoad(open: n(entry['open']), notStarted: n(entry['notStarted']), overdue: n(entry['overdue']));
  }
  return result;
}

/// Phân vai của người xem trong một dự án thành `manage` / `do` / `follow` (web `projectRoleKind`).
/// Vai hệ thống theo tên; vai tenant tự thêm theo quyền. Quản trị tenant không phải thành viên thì không thuộc vai nào.
String? projectRoleKind(ProjectItem project, String? userId) {
  if (userId != null && userId.isNotEmpty && project.ownerUserId == userId) return 'manage';
  final role = project.myRole;
  if (role == null || role.isEmpty) return null;
  if (role == 'owner' || role == 'manager') return 'manage';
  if (role == 'member') return 'do';
  if (role == 'viewer') return 'follow';
  final permissions = project.myPermissions;
  if (permissions.contains('project.update_all') || permissions.contains('project.manage_members')) return 'manage';
  if (permissions.contains('project.update_related')) return 'do';
  return 'follow';
}

/// Đơn vị `unitIds` cùng mọi đơn vị con cháu (web `withDescendantUnits`).
Set<String> withDescendantUnits(List<OrgNode> nodes, Iterable<String> unitIds) {
  final result = <String>{...unitIds};
  var grew = true;
  while (grew) {
    grew = false;
    for (final node in nodes) {
      final parent = node.parentId;
      if (parent != null && result.contains(parent) && !result.contains(node.id) && node.isUnit) {
        result.add(node.id);
        grew = true;
      }
    }
  }
  return result;
}

/// Đơn vị của người xem kèm đơn vị con (web `viewerUnitIds`): node là đơn vị thì lấy chính nó, là chức danh thì lấy đơn vị cha.
Set<String> viewerUnitIds(List<OrgNode> nodes, Iterable<String> orgNodeIds) {
  final byId = {for (final n in nodes) n.id: n};
  final units = <String>[];
  for (final id in orgNodeIds) {
    final node = byId[id];
    if (node == null) continue;
    if (node.isUnit) {
      units.add(node.id);
    } else {
      final parent = node.parentId == null ? null : byId[node.parentId];
      if (parent != null && parent.isUnit) units.add(parent.id);
    }
  }
  return withDescendantUnits(nodes, units);
}

/// Dự án có thoả vai trò `role` với người xem không (web `projectInvolvement`). `load` và `unitIds` là `null` khi chưa tải:
/// khi đó các vai phụ thuộc vào chúng không khớp dự án nào (không báo sai là có).
bool matchesProjectRole(
  ProjectItem project,
  String role, {
  required String? userId,
  Map<String, ProjectWorkLoad>? load,
  Set<String>? unitIds,
}) {
  switch (role) {
    case 'manage':
      return projectRoleKind(project, userId) == 'manage';
    case 'do':
      return projectRoleKind(project, userId) == 'do' || (load?[project.id]?.open ?? 0) > 0;
    case 'follow':
      return projectRoleKind(project, userId) == 'follow';
    case 'dept':
      final unit = project.orgUnitId;
      return unit != null && unit.isNotEmpty && (unitIds?.contains(unit) ?? false);
    case 'pending':
      return (load?[project.id]?.notStarted ?? 0) > 0;
    default:
      return true;
  }
}
