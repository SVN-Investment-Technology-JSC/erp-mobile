import '../../attendance/data/models/hrm_attendance_models.dart';
import '../../hrm/requests/presentation/widgets/hrm_request_formatters.dart';

/// Logic thuần cho đơn nhiều khoản (cùng một lần gửi): gom nhóm, tổng giờ, nhãn khoản.
///
/// Quy ước máy chủ (1:1 với web): khoản chính có `groupId == id`; các khoản bổ sung có `groupId` là id của khoản chính
/// và KHÔNG hiện thành dòng riêng. Duyệt, từ chối hoặc hủy khoản chính là tác động lên cả nhóm. Đơn tạo rời (không
/// `groupId`) giữ nguyên là từng đơn, không tự gộp theo ngày giờ.

/// Khoản bổ sung của đơn nhiều khoản (không phải khoản chính): không hiện thành dòng riêng.
bool isGroupFollower(String id, String? groupId) {
  final g = groupId?.trim() ?? '';
  return g.isNotEmpty && g != id;
}

/// Đọc `groupId`/`group_id` từ JSON của dòng đơn và cho biết dòng đó có phải khoản bổ sung không.
bool isGroupFollowerJson(Map<String, dynamic> item) {
  final id = item['id']?.toString() ?? '';
  final g = item['groupId']?.toString() ?? item['group_id']?.toString();
  return isGroupFollower(id, g);
}

/// Dữ liệu một khoảng làm thêm của đơn đang soạn (đã đổi sang UTC ISO).
class OtRangeDraft {
  final String fromAt;
  final String toAt;
  final String nextDayRest;
  const OtRangeDraft({required this.fromAt, required this.toAt, this.nextDayRest = 'NONE'});
}

/// Phần `extraRanges` gửi kèm khoảng chính khi đơn làm thêm có nhiều khoảng (`{fromAt,toAt,nextDayRest}`).
/// Chỉ có một khoảng thì trả null (không gửi `extraRanges`).
List<Map<String, dynamic>>? buildOtExtraRanges(List<OtRangeDraft> all) {
  if (all.length < 2) return null;
  return all
      .sublist(1)
      .map((r) => <String, dynamic>{
            'fromAt': r.fromAt,
            'toAt': r.toAt,
            'nextDayRest': const {'NONE', 'HALF', 'FULL'}.contains(r.nextDayRest) ? r.nextDayRest : 'NONE',
          })
      .toList();
}

/// Tóm tắt đơn làm thêm nhiều khoản từ `groupRanges` của khoản chính.
class OtGroupSummary {
  final int count;
  final double totalHours;
  final List<String> periods;
  const OtGroupSummary({required this.count, required this.totalHours, required this.periods});

  /// "Làm thêm giờ — 3 khoản · 24 giờ".
  String get title => 'Làm thêm giờ — $count khoản · ${formatOtHours(totalHours)}';
}

/// null khi không phải đơn nhiều khoản (dưới 2 khoản hoặc thiếu dữ liệu) để giao diện rơi về hiển thị từng đơn.
OtGroupSummary? summarizeOtGroup(List<HrmLeaveGroupRange>? ranges) {
  if (ranges == null || ranges.length < 2) return null;
  return OtGroupSummary(
    count: ranges.length,
    totalHours: ranges.fold<double>(0.0, (acc, r) => acc + r.hours),
    periods: ranges.map((r) => r.displayPeriod).toList(),
  );
}
