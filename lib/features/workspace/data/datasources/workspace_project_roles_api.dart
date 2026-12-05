import 'workspace_api_base.dart';

/// Một vai trò trong dự án do tenant định nghĩa (web `ProjectRoleDefinition`).
class ProjectRoleDefinition {
  final String key;
  final String name;
  final List<String> permissions;
  final bool isSystem;
  final bool locked;
  final int sortOrder;

  const ProjectRoleDefinition({
    required this.key,
    required this.name,
    this.permissions = const [],
    this.isSystem = false,
    this.locked = false,
    this.sortOrder = 0,
  });

  factory ProjectRoleDefinition.fromJson(Map<String, dynamic> json) => ProjectRoleDefinition(
        key: json['key']?.toString() ?? '',
        name: json['name']?.toString() ?? '',
        permissions: json['permissions'] is List
            ? (json['permissions'] as List).map((e) => e.toString()).toList()
            : const [],
        isSystem: json['isSystem'] == true,
        locked: json['locked'] == true,
        sortOrder: (json['sortOrder'] as num?)?.toInt() ?? 0,
      );
}

/// Danh sách vai trò dự án của tenant (web `listProjectRoles` / `useProjectRoles`), tải một lần mỗi phiên app.
class WorkspaceProjectRolesApi extends WorkspaceApiBase {
  static List<ProjectRoleDefinition>? _cache;

  /// Nhãn mặc định khi máy chủ chưa trả vai trò (web `ROLE_LABELS`).
  static const Map<String, String> defaultLabels = {
    'owner': 'Chủ nhiệm',
    'manager': 'Quản lý',
    'member': 'Thành viên',
    'viewer': 'Người xem',
  };

  /// Vai trò xếp theo `sortOrder`; lỗi hoặc máy chủ cũ thì rỗng (nơi dùng rơi về 4 vai mặc định).
  Future<List<ProjectRoleDefinition>> list({bool refresh = false}) async {
    if (!refresh && _cache != null) return _cache!;
    final res = await send(
      'GET',
      '${WorkspaceApiBase.root}/project-roles',
      parse: (data) => WorkspaceApiBase.itemsOf(data)
          .map(ProjectRoleDefinition.fromJson)
          .where((r) => r.key.isNotEmpty)
          .toList()
        ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder)),
    );
    if (!res.ok) return _cache ?? const [];
    _cache = res.data ?? const [];
    return _cache!;
  }

  /// Tên vai: theo tenant, rồi nhãn mặc định, rồi chính khoá (web `labelOf`).
  static String labelOf(String? key, List<ProjectRoleDefinition> roles) {
    if (key == null || key.isEmpty) return '—';
    for (final r in roles) {
      if (r.key == key && r.name.isNotEmpty) return r.name;
    }
    return defaultLabels[key] ?? key;
  }
}
