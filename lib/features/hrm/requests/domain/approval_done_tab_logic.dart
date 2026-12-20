import '../../data/models/hrm_models.dart';

/// Thẻ "Đã xử lý" của màn Đơn từ cần xử lý, khớp tab "Đã xử lý" của web (`approvals-model.ts`: `isDone`, `canReverse`).
///
/// - Danh sách: mọi đơn KHÔNG còn chờ (đã duyệt, từ chối...) trong dữ liệu đã nạp. Dữ liệu đã nạp theo tháng đang chọn (giao
///   khoảng ngày áp dụng của đơn với tháng, giữ thêm đơn chờ các tháng) nên thẻ theo đúng tháng đang chọn như web, không
///   theo "tháng hiện tại" hay ngày duyệt.
/// - Thao tác (ở chi tiết đơn): "Hoàn duyệt" cho đơn đã duyệt thuộc nghỉ phép, làm thêm, công tác, giải trình công, tạm ứng
///   khi có quyền duyệt; "Chỉnh sửa" đơn đã duyệt do máy chủ quyết định (`edit-approved/capability`).
bool isDoneRequest(HrmRequestStatus status) =>
    status == HrmRequestStatus.approved || status == HrmRequestStatus.rejected || status == HrmRequestStatus.cancelled;

/// Loại đơn có nút "Hoàn duyệt" (web: LEAVE, OT, BUSINESS_TRIP, ATTENDANCE, ADVANCE).
const kReversibleRequestTypes = {
  HrmRequestType.leave,
  HrmRequestType.overtime,
  HrmRequestType.businessTrip,
  HrmRequestType.attendanceCorrection,
  HrmRequestType.advance,
};

/// Web `canReverse`: đơn đã duyệt, loại đơn hoàn duyệt được, người dùng có quyền duyệt. Máy chủ vẫn chặn khi kỳ lương đã chốt,
/// tháng công đã khóa, tạm ứng đã chi hoặc đơn ngoài phạm vi.
bool canReverseApproved({
  required HrmRequestStatus status,
  required HrmRequestType type,
  required bool canApprove,
}) =>
    status == HrmRequestStatus.approved && kReversibleRequestTypes.contains(type) && canApprove;

/// Tháng "MM/YYYY" cho chữ danh sách trống của web ("Không có đơn nào trong tháng 12/2026.") khi xem "Đã xử lý" theo tháng
/// mà không lọc gì; null thì dùng chữ trống chung.
String? doneEmptyMonthLabel({required DateTime? month, required bool filtering}) {
  if (month == null || filtering) return null;
  return '${month.month.toString().padLeft(2, '0')}/${month.year}';
}
