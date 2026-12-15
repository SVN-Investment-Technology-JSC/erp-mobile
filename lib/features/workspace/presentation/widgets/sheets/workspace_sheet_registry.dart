import 'package:flutter/widgets.dart';

class _ProjectSheetEntry {
  final String projectId;
  final ModalRoute<dynamic> route;
  final void Function(String? taskId) focus;
  _ProjectSheetEntry(this.projectId, this.route, this.focus);
}

class _TaskSheetEntry {
  /// Id công việc đang hiện (sheet chi tiết đi được sang việc cha/con nên đọc lại mỗi lần).
  final String Function() taskId;
  final ModalRoute<dynamic> route;
  _TaskSheetEntry(this.taskId, this.route);
}

/// Sổ các sheet dự án / chi tiết công việc đang mở, để lối tắt (bấm tiêu đề khung trao đổi công việc) quay về sheet đã
/// mở thay vì chồng thêm một sheet dự án nữa.
class WorkspaceSheetRegistry {
  WorkspaceSheetRegistry._();

  static final List<_ProjectSheetEntry> _projects = [];
  static final List<_TaskSheetEntry> _tasks = [];

  /// Sheet dự án [projectId] đang ở [route]; [focus] mở công việc (null: chỉ về tab Công việc). Trả hàm huỷ đăng ký.
  static VoidCallback registerProject(String projectId, ModalRoute<dynamic> route, void Function(String? taskId) focus) {
    final entry = _ProjectSheetEntry(projectId, route, focus);
    _projects.add(entry);
    return () => _projects.remove(entry);
  }

  /// Sheet chi tiết công việc (đang hiện việc [taskId]) ở [route]. Trả hàm huỷ đăng ký.
  static VoidCallback registerTask(String Function() taskId, ModalRoute<dynamic> route) {
    final entry = _TaskSheetEntry(taskId, route);
    _tasks.add(entry);
    return () => _tasks.remove(entry);
  }

  /// Có sheet dự án [projectId] đang mở trong [navigator]: đóng các lớp phía trên để quay lại nó (hoặc quay lại sheet
  /// chi tiết của [taskId] nếu sheet đó nằm phía trên sheet dự án), rồi mở công việc [taskId] trong sheet dự án nếu cần.
  /// Không có sheet nào để quay về thì trả false (bên gọi tự mở sheet mới).
  static bool returnTo(NavigatorState navigator, {required String projectId, String? taskId}) {
    _ProjectSheetEntry? project;
    for (final e in _projects.reversed) {
      if (e.projectId == projectId && e.route.isActive && e.route.navigator == navigator) {
        project = e;
        break;
      }
    }
    if (project == null) return false;
    final target = project;
    final taskRoutes = <Route<dynamic>>{
      if (taskId != null && taskId.isNotEmpty)
        for (final t in _tasks)
          if (t.taskId() == taskId && t.route.isActive && t.route.navigator == navigator) t.route,
    };
    Route<dynamic>? stoppedAt;
    navigator.popUntil((route) {
      if (route == target.route || taskRoutes.contains(route)) {
        stoppedAt = route;
        return true;
      }
      return false;
    });
    if (stoppedAt == target.route) target.focus(taskId);
    return true;
  }
}
