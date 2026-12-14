import '../../domain/models/finance_models.dart';

/// Thao tác trên màn chi tiết phiếu (web `voucher-detail-screen.tsx`, dải nút `actionBar`).
enum FinanceVoucherAction {
  editSourced,
  returnSource,
  post,
  takeOver,
  unpostSource,
  retryReversal,
  edit,
  submit,
  approve,
  reject,
  retryProcedure,
  linkProject,
  editApproved,
  duplicate,
  cancel,
  reverse,
  delete,
}

/// Các thao tác được hiện, đúng thứ tự nút của web và chỉ theo `voucher.permissions` do server tính.
/// [canDuplicate] = người xem được lập loại phiếu này (web: Nhân bản khi `capabilities.<kind>.create`).
///
/// Web gộp "xoá phiếu chưa ghi sổ" và "đảo phiếu đã ghi sổ" vào một nút Huỷ (`canCancel`); hai nút riêng chỉ hiện khi
/// server không cho Huỷ (phòng trường hợp quyền tính khác), để không có hai nút làm cùng một việc.
List<FinanceVoucherAction> financeVoucherActions(FinanceVoucher v, {required bool canDuplicate}) {
  final can = v.permissions;
  final s = can.sourced;
  return [
    if (s.canEditSourced) FinanceVoucherAction.editSourced,
    if (s.canReturnSource) FinanceVoucherAction.returnSource,
    if (s.canPost) FinanceVoucherAction.post,
    if (s.canTakeOver) FinanceVoucherAction.takeOver,
    if (s.canUnpost) FinanceVoucherAction.unpostSource,
    if (s.canRetryReversal) FinanceVoucherAction.retryReversal,
    if (can.canEdit) FinanceVoucherAction.edit,
    if (can.canSubmit) FinanceVoucherAction.submit,
    if (can.canApprove) FinanceVoucherAction.approve,
    if (can.canReject) FinanceVoucherAction.reject,
    if (can.canRetryProcedure) FinanceVoucherAction.retryProcedure,
    if (can.canLinkProject) FinanceVoucherAction.linkProject,
    if (can.canEditApproved) FinanceVoucherAction.editApproved,
    if (canDuplicate) FinanceVoucherAction.duplicate,
    if (can.canCancel) FinanceVoucherAction.cancel,
    if (!can.canCancel && can.canReverse) FinanceVoucherAction.reverse,
    if (!can.canCancel && can.canDelete) FinanceVoucherAction.delete,
  ];
}

/// Lý do chưa "Duyệt ghi sổ" được (web: nút mờ kèm giải thích) — chỉ khi có lý do và không có nút Duyệt / Ghi sổ.
String? financeApproveBlockedReason(FinanceVoucher v) {
  final reason = v.permissions.approveBlockedReason?.trim();
  if (reason == null || reason.isEmpty) return null;
  if (v.permissions.canApprove || v.permissions.sourced.canPost) return null;
  return reason;
}

/// Hiện nút "Bổ sung thông tin" ở khung báo thiếu trường (web `canFill`).
bool financeCanFillMissing(FinanceVoucher v) => v.permissions.canEdit || v.permissions.sourced.canEditSourced;

/// Vì sao phiếu không chọn được để duyệt hàng loạt (web `bulkApproveBlockReason`); null = chọn được.
/// Chỉ chặn điều biết chắc từ danh sách; điều kiện máy chủ kiểm (tự duyệt, khoá sổ, số dư...) thì phiếu vẫn chọn được
/// và bị bỏ qua kèm lý do khi duyệt.
enum FinanceBulkBlock { posted, procedure, missingFields }

FinanceBulkBlock? financeBulkApproveBlock(FinanceVoucherSummary row) {
  if (row.status == FinanceVoucherStatus.approved || row.status == FinanceVoucherStatus.cancelled) {
    return FinanceBulkBlock.posted;
  }
  if (row.status == FinanceVoucherStatus.pending && row.approvalMode == FinanceApprovalMode.procedure) {
    return FinanceBulkBlock.procedure;
  }
  if (row.missingFields.isNotEmpty) return FinanceBulkBlock.missingFields;
  return null;
}

/// Giá trị điền sẵn ở form SỬA phiếu sinh từ quy trình (web `procedureVoucherPrefill`): chỉ ô còn trống, chỉ khi mặc định của
/// tenant còn hiệu lực (lý do đúng loại và còn dùng, tài khoản còn dùng). Phiếu chuyển tiền không có lý do nên không điền.
({String? reasonId, String? accountId}) procedureVoucherPrefill(
  FinanceVoucherKind kind, {
  required String currentReasonId,
  required String currentAccountId,
  required FinanceProcedureVoucherDefaults? defaults,
  required FinanceCatalogs? catalogs,
  required List<FinanceAccount> accounts,
}) {
  if (defaults == null || kind == FinanceVoucherKind.transfer) return (reasonId: null, accountId: null);
  final payment = kind == FinanceVoucherKind.payment;
  final reasonId = payment ? defaults.expenseReasonId : defaults.incomeReasonId;
  final accountId = payment ? defaults.expenseAccountId : defaults.incomeAccountId;
  final reasonOk = currentReasonId.isEmpty &&
      reasonId != null &&
      (catalogs?.reasons.any((r) => r.id == reasonId && r.isActive && r.kind == kind) ?? false);
  final accountOk = currentAccountId.isEmpty && accountId != null && accounts.any((a) => a.id == accountId && a.isActive);
  return (reasonId: reasonOk ? reasonId : null, accountId: accountOk ? accountId : null);
}
