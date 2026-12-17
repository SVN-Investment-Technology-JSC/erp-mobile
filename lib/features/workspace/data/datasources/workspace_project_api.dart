import 'workspace_api_base.dart';

/// Số liệu tiến độ của dự án mà `ProjectItem` chưa mang (web project-progress-bar.tsx).
class ProjectProgressInfo {
  final double? expectedProgressPercent;
  final String? progressMethod;

  /// Mốc tạo dự án (ISO) cho dòng "Dự án được tạo" của tab Hoạt động.
  final String? createdAt;

  const ProjectProgressInfo({this.expectedProgressPercent, this.progressMethod, this.createdAt});
}

/// Một nhóm trong danh mục nhóm báo cáo của tenant (web `ProjectReportGroup`).
class ProjectReportGroupItem {
  final String id;
  final String name;
  const ProjectReportGroupItem({required this.id, required this.name});
}

/// Các lệnh cấp dự án của trang chi tiết dự án (web workspace-api.ts).
class WorkspaceProjectApi extends WorkspaceApiBase {
  /// GET /projects/:id — chỉ đọc tiến độ dự kiến, cách tính và ngày tạo.
  Future<WorkspaceApiResult<ProjectProgressInfo>> getProgressInfo(String projectId) {
    return send(
      'GET',
      '${WorkspaceApiBase.root}/projects/$projectId',
      parse: (data) {
        final map = data is Map ? (data['data'] is Map ? data['data'] as Map : data) : const {};
        final expected = map['expectedProgressPercent'];
        return ProjectProgressInfo(
          expectedProgressPercent: expected is num ? expected.toDouble() : double.tryParse('${expected ?? ''}'),
          progressMethod: map['progressMethod']?.toString(),
          createdAt: map['createdAt']?.toString(),
        );
      },
    );
  }

  /// PATCH /projects/:id `{status}` (web `updateProject(id, { status })`).
  Future<WorkspaceApiResult<bool>> updateStatus(String projectId, String status) {
    return send(
      'PATCH',
      '${WorkspaceApiBase.root}/projects/$projectId',
      body: {'status': status},
      parse: (_) => true,
    );
  }

  /// POST /projects/:id/unarchive (web `unarchiveProject`).
  Future<WorkspaceApiResult<bool>> unarchive(String projectId) {
    return send(
      'POST',
      '${WorkspaceApiBase.root}/projects/$projectId/unarchive',
      parse: (_) => true,
    );
  }

  /// GET /project-report-groups (web `listProjectReportGroups`): danh mục nhóm báo cáo, xếp theo thứ tự.
  Future<WorkspaceApiResult<List<ProjectReportGroupItem>>> listReportGroups() {
    return send(
      'GET',
      '${WorkspaceApiBase.root}/project-report-groups',
      parse: (data) => [
        for (final e in WorkspaceApiBase.itemsOf(data))
          if ((e['id']?.toString() ?? '').isNotEmpty) ProjectReportGroupItem(id: e['id'].toString(), name: e['name']?.toString() ?? ''),
      ],
    );
  }

  /// PUT /projects/:id/report-group `{reportGroupId}` (web `setProjectReportGroup`); `null` là bỏ nhóm.
  Future<WorkspaceApiResult<bool>> setReportGroup(String projectId, String? reportGroupId) {
    return send(
      'PUT',
      '${WorkspaceApiBase.root}/projects/${Uri.encodeComponent(projectId)}/report-group',
      body: {'reportGroupId': reportGroupId},
      parse: (_) => true,
    );
  }
}
