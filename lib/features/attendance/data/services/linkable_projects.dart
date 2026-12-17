import '../../../workspace/data/models/workspace_models.dart';

/// Dự án gắn được vào đơn từ (web `packages/features/hrm/src/lib/workspace-projects.ts` `loadLinkableProjects`):
/// dự án người dùng tham gia (`canSubmit`) và đang THỰC HIỆN (`active`); hoàn thành, huỷ, tạm dừng, lập kế hoạch và đã lưu
/// trữ không hiện trong ô chọn. Sắp theo mã.
List<ProjectItem> filterLinkableProjects(Iterable<ProjectItem> projects) {
  final seen = <String>{};
  return projects.where((p) => p.status == 'active' && p.canSubmit && !p.isArchived && seen.add(p.id)).toList()
    ..sort((a, b) => a.code.compareTo(b.code));
}

/// Tên trạng thái dự án hiện cạnh dự án (web `PROJECT_STATUS_LABEL`); trạng thái lạ hiện nguyên mã. Chỉ để hiển thị.
String hrmProjectStatusLabel(String? status) {
  final code = (status ?? '').trim();
  const labels = {
    'planning': 'Đang lập kế hoạch',
    'active': 'Đang thực hiện',
    'on_hold': 'Tạm dừng',
    'completed': 'Hoàn thành',
    'cancelled': 'Đã huỷ',
  };
  return labels[code.toLowerCase()] ?? code;
}

/// Trạng thái đăng ký đơn sang Workspace (web `PROJECT_LINK_STATUS_LABEL`); mã lạ hiện nguyên mã.
String hrmProjectLinkStatusLabel(String? status) {
  final code = (status ?? '').trim();
  const labels = {
    'REGISTERING': 'Đang gửi sang Workspace',
    'REGISTERED': 'Đã ghi nhận',
    'LINKED': 'Đã ghi nhận',
    'REJECTED': 'Workspace từ chối',
  };
  return labels[code.toUpperCase()] ?? code;
}
