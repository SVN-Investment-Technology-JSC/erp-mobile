import '../../data/models/hrm_models.dart';
import 'approval_progress_logic.dart';

/// Quyền duyệt của người dùng hiện tại, đọc từ `HrmCapabilities` (tách ra để kiểm thử).
typedef ApprovalCaps = ({String? userId, bool approveAll, bool approve, bool loaded});

/// Đơn có đủ điều kiện để tôi duyệt không (đang chờ, đủ quyền, đúng QLTT). Chưa nạp được quyền thì chỉ xét "đang chờ"
/// (máy chủ đã giới hạn danh sách theo phạm vi duyệt của người dùng bằng `forApproval=1`).
bool canDecideRequest(HrmRequestItem r, ApprovalCaps caps) {
  if (!caps.loaded) return r.status == HrmRequestStatus.pending;
  return r.canCurrentUserApprove(currentUserId: caps.userId, hasApproveAll: caps.approveAll, hasApprove: caps.approve);
}

/// Danh sách đơn thật sự cần tôi xử lý (thẻ "Đơn từ" ở Trang chủ, số đếm): bỏ đơn tôi đã duyệt phần mình
/// (`myPartDone`) và đơn vừa duyệt trong phiên ([hiddenKeys]).
List<HrmRequestItem> requestsNeedingMyAction(
  Iterable<HrmRequestItem> all, {
  required Map<String, DirectApprovalSummary> direct,
  required Set<String> hiddenKeys,
  required ApprovalCaps caps,
}) =>
    filterNeedMyAction<HrmRequestItem>(all, (r) {
      final key = directApprovalKey(r.apiKind, r.id);
      return (
        isPending: r.status == HrmRequestStatus.pending,
        canDecide: canDecideRequest(r, caps),
        myPartDone: direct[key]?.myPartDone ?? false,
        hiddenLocally: hiddenKeys.contains(key),
      );
    });
