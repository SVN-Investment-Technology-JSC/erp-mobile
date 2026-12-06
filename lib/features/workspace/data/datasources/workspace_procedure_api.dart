import '../../domain/procedure_actions_model.dart';
import 'workspace_api_base.dart';

/// Gửi / đổi quy trình từ công việc (web `requestWorkItemProcedure`, `changeWorkItemProcedure`) và đọc phần phụ trợ:
/// yêu cầu đang chờ, cài đặt "Công việc gắn quy trình", danh sách quy trình mở được.
class WorkspaceProcedureApi extends WorkspaceApiBase {
  static dynamic _unwrap(dynamic data) => data is Map && data['data'] is Map ? data['data'] : data;

  /// POST /work-items/:id/procedure-request (202): ghi yêu cầu, module Quy trình tự mở hồ sơ rồi báo về.
  Future<WorkspaceApiResult<ProcedureRequestState>> request(String workItemId, String definitionId) => send(
        'POST',
        '${WorkspaceApiBase.root}/work-items/$workItemId/procedure-request',
        body: {'definitionId': definitionId},
        parse: _parseRequest,
      );

  /// POST /work-items/:id/procedure/change: xoá hồ sơ mở nhầm, mở hồ sơ mới theo quy trình khác; công việc giữ nguyên.
  Future<WorkspaceApiResult<ProcedureRequestState>> change(String workItemId, String definitionId) => send(
        'POST',
        '${WorkspaceApiBase.root}/work-items/$workItemId/procedure/change',
        body: {'definitionId': definitionId},
        parse: _parseRequest,
      );

  /// Yêu cầu mở hồ sơ của một công việc, lấy từ cây công việc của dự án (`procedureRequests`); `null` nếu chưa có.
  Future<WorkspaceApiResult<ProcedureRequestState?>> requestOf(String projectId, String workItemId) => send(
        'GET',
        '${WorkspaceApiBase.root}/projects/$projectId/work-items',
        parse: (data) {
          final map = _unwrap(data);
          final list = map is Map ? map['procedureRequests'] : null;
          if (list is! List) return null;
          for (final r in list) {
            if (r is Map && r['workItemId']?.toString() == workItemId) {
              return ProcedureRequestState.fromJson(Map<String, dynamic>.from(r));
            }
          }
          return null;
        },
      );

  /// GET /project-archive-settings: cài đặt trạng thái cho nút Tạo / Đổi quy trình.
  Future<WorkspaceApiResult<ProcedureGateSettings>> gateSettings() => send(
        'GET',
        '${WorkspaceApiBase.root}/project-archive-settings',
        parse: ProcedureGateSettings.fromJson,
      );

  static ProcedureRequestState _parseRequest(dynamic data) {
    final map = _unwrap(data);
    return map is Map
        ? ProcedureRequestState.fromJson(Map<String, dynamic>.from(map))
        : const ProcedureRequestState(status: 'pending', definitionId: '');
  }
}
