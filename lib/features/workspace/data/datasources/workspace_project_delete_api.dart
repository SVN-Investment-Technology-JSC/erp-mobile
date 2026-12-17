import 'workspace_api_base.dart';

/// Một lý do chặn (hoặc cảnh báo) khi xoá dự án đã huỷ (web `ProjectDeletionIssue`).
class ProjectDeletionIssue {
  final String key;
  final String message;
  final int? count;

  const ProjectDeletionIssue({required this.key, required this.message, this.count});

  static List<ProjectDeletionIssue> listFrom(dynamic raw) {
    if (raw is! List) return const [];
    return [
      for (final e in raw.whereType<Map>())
        if ((e['message']?.toString() ?? '').isNotEmpty)
          ProjectDeletionIssue(
            key: e['key']?.toString() ?? '',
            message: e['message'].toString(),
            count: e['count'] is num ? (e['count'] as num).toInt() : null,
          ),
    ];
  }
}

/// Điều kiện xoá dự án đã huỷ (web `ProjectDeletionCheck`): lý do chặn, cảnh báo và hậu quả.
class ProjectDeletionCheck {
  final bool canDelete;
  final List<ProjectDeletionIssue> blockers;
  final List<ProjectDeletionIssue> warnings;
  final int workItemCount;
  final int memberCount;
  final int documentCount;

  const ProjectDeletionCheck({
    required this.canDelete,
    this.blockers = const [],
    this.warnings = const [],
    this.workItemCount = 0,
    this.memberCount = 0,
    this.documentCount = 0,
  });

  factory ProjectDeletionCheck.fromJson(Map<String, dynamic> json) {
    int count(String key) => json[key] is num ? (json[key] as num).toInt() : 0;
    return ProjectDeletionCheck(
      canDelete: json['canDelete'] == true,
      blockers: ProjectDeletionIssue.listFrom(json['blockers']),
      warnings: ProjectDeletionIssue.listFrom(json['warnings']),
      workItemCount: count('workItemCount'),
      memberCount: count('memberCount'),
      documentCount: count('documentCount'),
    );
  }
}

/// Xoá mềm dự án ĐÃ HUỶ (web workspace-api.ts `getProjectDeleteCheck` / `deleteProject`).
///
/// API này chưa có trên mọi máy chủ: bản cũ trả 404 cho `delete-check`, khi đó app ẩn mục "Xoá dự án".
class WorkspaceProjectDeleteApi extends WorkspaceApiBase {
  /// Máy chủ chưa có API xoá dự án (route không tồn tại): 404/405 từ `delete-check`.
  static bool isUnsupported(WorkspaceApiResult<Object?> result) =>
      !result.ok && (result.statusCode == 404 || result.statusCode == 405);

  /// Mã dự án gõ xác nhận khớp tuyệt đối (phân biệt hoa thường, bỏ khoảng trắng hai đầu), như web.
  static bool codeMatches(String typed, String code) => typed.trim() == code;

  /// Đủ điều kiện bấm "Xoá dự án": có lý do (>= 3 ký tự), gõ đúng mã, và không còn lý do bị chặn.
  static bool canSubmit({
    required ProjectDeletionCheck? check,
    required String reason,
    required String typedCode,
    required String code,
  }) =>
      check != null && check.canDelete && reason.trim().length >= 3 && codeMatches(typedCode, code);

  /// GET /projects/:id/delete-check.
  Future<WorkspaceApiResult<ProjectDeletionCheck>> check(String projectId) {
    return send(
      'GET',
      '${WorkspaceApiBase.root}/projects/${Uri.encodeComponent(projectId)}/delete-check',
      parse: (data) {
        final map = data is Map ? (data['data'] is Map ? data['data'] as Map : data) : const {};
        return ProjectDeletionCheck.fromJson(Map<String, dynamic>.from(map));
      },
    );
  }

  /// POST /projects/:id/delete `{reason, confirmCode}`. Bị chặn (409) thì `details.blockers` liệt kê từng lý do.
  Future<WorkspaceApiResult<bool>> delete(String projectId, {required String reason, required String confirmCode}) {
    return send(
      'POST',
      '${WorkspaceApiBase.root}/projects/${Uri.encodeComponent(projectId)}/delete',
      body: {'reason': reason.trim(), 'confirmCode': confirmCode.trim()},
      parse: (_) => true,
    );
  }

  /// Lý do chặn trong thân lỗi 409 của [delete] (rỗng nếu không có).
  static List<ProjectDeletionIssue> blockersOf(WorkspaceApiResult<Object?> result) {
    final details = result.details;
    return details is Map ? ProjectDeletionIssue.listFrom(details['blockers']) : const [];
  }
}
