import 'package:flutter/material.dart';
import '../../../../core/i18n/app_i18n.dart';
import '../../domain/models/finance_models.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Nhãn và màu theo loại phiếu (web `finance-kinds.ts` + `finance-navigation.ts`), dịch qua `finance.kind.<kind>.*`.
///
/// Khoá có: list_title, create_title, singular, code_label, date_label, content_label, content_placeholder,
/// reason_label, account_label, counterparty_label, person_label, person_account_label, person_bank_label,
/// detail_title, line_placeholder, nav (tên ở menu).
extension FinanceKindLabels on FinanceVoucherKind {
  String get key => switch (this) {
        FinanceVoucherKind.receipt => 'receipt',
        FinanceVoucherKind.payment => 'payment',
        FinanceVoucherKind.transfer => 'transfer',
      };

  String label(String field) => 'finance.kind.$key.$field'.tr();

  /// "Phiếu thu" / "Phiếu chi" / "Lệnh chuyển tiền".
  String get name => 'finance.kind.$key.name'.tr();

  IconData get icon => switch (this) {
        FinanceVoucherKind.receipt => LucideIcons.arrowDownLeft,
        FinanceVoucherKind.payment => LucideIcons.arrowUpRight,
        FinanceVoucherKind.transfer => LucideIcons.arrowLeftRight,
      };

  /// Thu xanh lá, chi đỏ, chuyển tiền xanh dương (như web).
  Color get color => switch (this) {
        FinanceVoucherKind.receipt => WebPalette.success600X059669,
        FinanceVoucherKind.payment => WebPalette.danger500Xe11d48,
        FinanceVoucherKind.transfer => WebPalette.info700X0284c7,
      };

  Color get softColor => switch (this) {
        FinanceVoucherKind.receipt => WebPalette.success50Xecfdf5,
        FinanceVoucherKind.payment => WebPalette.danger50Xfff1f2,
        FinanceVoucherKind.transfer => WebPalette.neutral100Xf0f9ff,
      };
}

extension FinanceStatusLabels on FinanceVoucherStatus {
  /// Web `FINANCE_VOUCHER_STATUS_LABELS`: chỉ còn hai trạng thái hiển thị — nháp, chờ duyệt, bị từ chối đều là "Nháp";
  /// Đã duyệt; Đã huỷ.
  String get label => 'finance.status.${api.toLowerCase()}'.tr();

  /// Màu như web `FINANCE_STATUS_STYLE` (nháp/chờ duyệt/bị từ chối cùng màu xám).
  ({Color bg, Color fg, Color border}) get tone => switch (this) {
        FinanceVoucherStatus.draft ||
        FinanceVoucherStatus.pending ||
        FinanceVoucherStatus.rejected =>
          (bg: WebPalette.neutral100, fg: WebPalette.neutral700, border: WebPalette.neutral200),
        FinanceVoucherStatus.approved => (bg: WebPalette.success50Xecfdf5, fg: WebPalette.success800X065f46, border: WebPalette.success200Xa7f3d0),
        FinanceVoucherStatus.cancelled => (bg: WebPalette.neutral100, fg: WebPalette.neutral500, border: WebPalette.neutral200),
      };
}

extension FinanceAccountTypeLabels on FinanceAccountType {
  /// "Tài khoản ngân hàng" / "Quỹ tiền mặt".
  String get label => 'finance.account_type.${api.toLowerCase()}'.tr();

  /// Nhãn ngắn: "Ngân hàng" / "Tiền mặt".
  String get shortLabel => 'finance.account_type.${api.toLowerCase()}_short'.tr();

  IconData get icon => this == FinanceAccountType.cash ? LucideIcons.banknote : LucideIcons.landmark;
}

/// Câu báo thiếu (web `financeMissingFieldsMessage`): "Còn thiếu: Tài khoản chi, Lý do chi." — rỗng khi không thiếu gì.
String financeMissingFieldsMessage(FinanceVoucherKind kind, List<String> fields) {
  if (fields.isEmpty) return '';
  final labels = fields.map((f) {
    final key = financeRequiredFieldLabelKey(kind, f);
    return key == null ? f : key.tr();
  }).join(', ');
  return 'finance.required_field.missing'.tr(args: {'fields': labels});
}

/// Nhãn sự kiện lịch sử (web `FINANCE_VOUCHER_EVENT_LABELS`); không biết thì trả mã gốc.
String financeEventLabel(String action) {
  final key = 'finance.event.${action.toLowerCase()}';
  final text = key.tr();
  return text == key ? action : text;
}

/// Nhãn trạng thái dự án Workspace (web `PROJECT_STATUS_LABELS`); trạng thái lạ hoặc rỗng → null.
String? financeProjectStatusLabel(String status) =>
    const {'planning', 'active', 'on_hold', 'completed', 'cancelled'}.contains(status)
        ? 'finance.project_status.$status'.tr()
        : null;
