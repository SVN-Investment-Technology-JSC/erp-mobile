import '../../domain/project_involvement.dart';
import 'workspace_api_base.dart';

/// Dữ liệu về người xem để lọc danh sách dự án theo vai trò (web `useMyProjectLoad` + `viewerUnitIds`).
class WorkspaceProjectLoadApi extends WorkspaceApiBase {
  /// GET /my-work/project-load: số việc còn mở của chính người gọi theo dự án.
  Future<WorkspaceApiResult<Map<String, ProjectWorkLoad>>> loadMine() => send(
        'GET',
        '${WorkspaceApiBase.root}/my-work/project-load',
        parse: workLoadByProject,
      );

  /// GET /directory: các đơn vị của người xem (kèm đơn vị con). `null` khi danh bạ thiếu cây cơ cấu.
  Future<WorkspaceApiResult<Set<String>?>> loadViewerUnitIds(String userId) => send(
        'GET',
        '${WorkspaceApiBase.root}/directory',
        parse: (data) => parseViewerUnitIds(data, userId),
      );

  /// GET /directory: đơn vị của người xem (kèm đơn vị con) và cả cây đơn vị, để điều kiện "Phòng ban phụ trách" của tab tự
  /// tạo gồm cả đơn vị con như web.
  Future<WorkspaceApiResult<ViewerDirectory>> loadViewerDirectory(String userId) => send(
        'GET',
        '${WorkspaceApiBase.root}/directory',
        parse: (data) => ViewerDirectory(unitIds: parseViewerUnitIds(data, userId), nodes: parseOrgNodes(data) ?? const []),
      );

  /// GET /directory: các node cơ cấu của người xem (cho quy trình khởi tạo được).
  Future<WorkspaceApiResult<Set<String>>> loadViewerOrgNodeIds(String userId) => send(
        'GET',
        '${WorkspaceApiBase.root}/directory',
        parse: (data) => parseViewerOrgNodeIds(data, userId),
      );
}

/// `orgNodeIds` (chức danh và đơn vị cha) của người xem trong danh bạ, để đối chiếu phân vai S của module Quy trình.
Set<String> parseViewerOrgNodeIds(dynamic data, String userId) {
  final map = data is Map ? (data['data'] is Map ? data['data'] as Map : data) : null;
  final people = map?['people'];
  final ids = <String>{};
  if (people is List) {
    for (final p in people) {
      if (p is Map && p['userId']?.toString() == userId && p['orgNodeIds'] is List) {
        ids.addAll((p['orgNodeIds'] as List).map((e) => e.toString()));
      }
    }
  }
  return ids;
}

/// Đơn vị của người xem và cây cơ cấu (từ `GET /directory`).
class ViewerDirectory {
  /// `null` khi danh bạ thiếu cây cơ cấu.
  final Set<String>? unitIds;
  final List<OrgNode> nodes;

  const ViewerDirectory({this.unitIds, this.nodes = const []});
}

/// Các node cơ cấu trong phản hồi danh bạ; `null` khi không có cây.
List<OrgNode>? parseOrgNodes(dynamic data) {
  final map = data is Map ? (data['data'] is Map ? data['data'] as Map : data) : null;
  final rawNodes = map?['orgNodes'];
  if (rawNodes is! List) return null;
  final nodes = <OrgNode>[];
  for (final raw in rawNodes) {
    if (raw is! Map) continue;
    final id = raw['id']?.toString() ?? '';
    if (id.isEmpty) continue;
    final parent = raw['parentId']?.toString();
    nodes.add(OrgNode(
      id: id,
      parentId: parent == null || parent.isEmpty ? null : parent,
      isUnit: raw['kind'] == 'unit',
      name: raw['name']?.toString(),
    ));
  }
  return nodes;
}

/// Tách cây cơ cấu và `orgNodeIds` của người xem trong phản hồi danh bạ (hàm thuần để kiểm thử).
Set<String>? parseViewerUnitIds(dynamic data, String userId) {
  final map = data is Map ? (data['data'] is Map ? data['data'] as Map : data) : null;
  if (map == null) return null;
  final nodes = parseOrgNodes(data);
  if (nodes == null) return null;
  final ids = <String>[];
  final people = map['people'];
  if (people is List) {
    for (final p in people) {
      if (p is Map && p['userId']?.toString() == userId && p['orgNodeIds'] is List) {
        ids.addAll((p['orgNodeIds'] as List).map((e) => e.toString()));
      }
    }
  }
  return viewerUnitIds(nodes, ids);
}
