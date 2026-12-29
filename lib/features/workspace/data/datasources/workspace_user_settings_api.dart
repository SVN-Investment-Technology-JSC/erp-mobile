import '../../domain/project_tabs.dart';
import 'workspace_api_base.dart';

/// Tuỳ chọn riêng của người đang đăng nhập (web `GET /me/settings/:key`), hiện có tab Danh sách dự án.
class WorkspaceUserSettingsApi extends WorkspaceApiBase {
  /// Cấu hình tab Danh sách dự án; thành công mà `data` rỗng là người dùng chưa tuỳ chỉnh (dùng bộ tab mặc định).
  Future<WorkspaceApiResult<ProjectTabConfig?>> loadProjectTabs() => send(
        'GET',
        '${WorkspaceApiBase.root}/me/settings/$kProjectTabsSettingKey',
        parse: parseProjectTabSetting,
      );

  /// Lưu cấu hình tab (thân `{ value }`, như web `saveProjectTabSetting`); máy chủ kiểm dạng và cỡ rồi trả bản đã chuẩn hoá.
  Future<WorkspaceApiResult<ProjectTabConfig?>> saveProjectTabs(ProjectTabConfig config) => send(
        'PUT',
        '${WorkspaceApiBase.root}/me/settings/$kProjectTabsSettingKey',
        body: {'value': config.toJson()},
        parse: parseProjectTabSetting,
      );
}

/// Đọc phản hồi `{ key, value, updatedAt }` (có thể bọc trong `data`); `value` sai dạng hay rỗng thì `null`.
ProjectTabConfig? parseProjectTabSetting(dynamic data) {
  final map = data is Map ? (data['data'] is Map ? data['data'] as Map : data) : null;
  return ProjectTabConfig.parse(map?['value']);
}
