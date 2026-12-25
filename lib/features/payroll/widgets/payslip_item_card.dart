import 'package:flutter/material.dart';
import '../../../core/i18n/app_i18n.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/payslip_view.dart';
import '../../../core/services/pdf_export_service.dart';
import '../../../shared/widgets/app_card.dart';
import '../../../shared/widgets/app_status_badge.dart';
import '../../hrm/presentation/widgets/dialogs/hrm_payslip_modals.dart';
import '../../hrm/presentation/widgets/dialogs/payslip_feedback_sheet.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Card item displaying individual monthly payslip
class PayslipItemCard extends StatelessWidget {
  final Map<String, dynamic> item;
  final String userName;
  final String employeeCode;
  final String department;
  final String position;
  final VoidCallback? onRefresh;

  const PayslipItemCard({
    super.key,
    required this.item,
    required this.userName,
    required this.employeeCode,
    required this.department,
    required this.position,
    this.onRefresh,
  });

  @override
  Widget build(BuildContext context) {
    final snapshot = item['snapshotJson'] is Map ? item['snapshotJson'] as Map<String, dynamic> : null;
    final periodInfo = snapshot?['period'] as Map?;
    final totalInfo = snapshot?['total'] as Map?;

    final periodCode = periodInfo?['periodCode']?.toString() ?? item['periodCode']?.toString() ?? 'payroll_widgets.payslip.current_period'.tr();
    final fromDate = periodInfo?['fromDate']?.toString() ?? item['fromDate']?.toString() ?? '';
    final toDate = periodInfo?['toDate']?.toString() ?? item['toDate']?.toString() ?? '';
    final payslipNo = item['payslipNo']?.toString() ?? 'PL-${item['id'] ?? '001'}';
    final status = item['status']?.toString() ?? 'PAID';

    final netSalary = totalInfo?['net_salary'] ?? item['netSalary'] ?? item['net_salary'] ?? 0;
    final grossSalary = totalInfo?['gross_salary'] ?? item['baseSalary'] ?? item['base_salary'] ?? 0;
    // Phiếu điều chỉnh: tổng là số chênh lệch so với phiếu trước (có dấu).
    final isAdjustment = isAdjustmentPayslip(item);
    final totals = PayslipTotals.of(item);
    // Trao đổi với nhân sự trên phiếu: "Chờ nhân sự trả lời" / "Nhân sự đã trả lời".
    final feedbackStatus = payslipFeedbackStatusText(item);
    String money(dynamic value, num? signed) => isAdjustment
        ? '${signedMoney(signed ?? 0, (v) => Formatters.formatCurrency(v, showSymbol: false))} đ'
        : Formatters.formatCurrency(value);

    return AppCard(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Row 1: Header (Mã phiếu lương & Badge Trạng thái)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(7),
                      decoration: BoxDecoration(
                        color: AppColors.primaryLight,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(LucideIcons.receiptText, size: 18, color: AppColors.primary),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            payslipNo,
                            style: AppTextStyles.h3.copyWith(fontSize: 14.5),
                          ),
                          if (isAdjustment) ...[
                            const SizedBox(height: 2),
                            Text(
                              'hrm_modals.payslip.adjustment_badge'.tr(),
                              style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: WebPalette.warning700Xb45309),
                            ),
                          ],
                          const SizedBox(height: 2),
                          Text(
                            'payroll_widgets.payslip.period'.tr(args: {'code': periodCode, 'from': Formatters.formatDate(fromDate), 'to': Formatters.formatDate(toDate)}),
                            style: AppTextStyles.caption.copyWith(color: AppColors.slate500),
                          ),
                          if (feedbackStatus.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              feedbackStatus,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: item['feedback'] is Map && (item['feedback'] as Map)['status'] == 'OPEN'
                                    ? WebPalette.warning700Xb45309
                                    : WebPalette.success700X047857,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                flex: 0,
                child: AppStatusBadge(
                  status: status,
                  customLabel: status == 'PAID' ? 'payroll_widgets.payslip.paid'.tr() : 'payroll_widgets.payslip.pending'.tr(),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          const Divider(height: 1, color: AppColors.border),
          const SizedBox(height: 12),

          // Row 2: Gross & Net Breakdown
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isAdjustment ? 'hrm_modals.payslip.adjustment_gross_delta'.tr() : 'payroll_widgets.payslip.gross_income'.tr(),
                      style: AppTextStyles.caption,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      money(grossSalary, totals.gross),
                      style: AppTextStyles.h3.copyWith(fontSize: 14, color: AppColors.slate800),
                    ),
                  ],
                ),
              ),
              Container(width: 1, height: 32, color: AppColors.border),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isAdjustment ? 'hrm_modals.payslip.adjustment_net_delta'.tr() : 'payroll_widgets.payslip.net_pay'.tr(),
                      style: AppTextStyles.caption.copyWith(color: AppColors.primaryDark, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      money(netSalary, totals.net),
                      style: AppTextStyles.h2.copyWith(fontSize: 16, color: AppColors.primary),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Row 3: Action Buttons (Xem bảng kê + Xuất PDF)
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () {
                    HrmPayslipModals.showPayslipBreakdownSheet(
                      context,
                      item,
                      profile: {
                        'fullName': userName,
                        'code': employeeCode,
                        'department': department,
                        'position': position,
                      },
                    );
                  },
                  icon: const Icon(LucideIcons.eye, size: 15),
                  label: Text('payroll_widgets.payslip.view_breakdown'.tr(), style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.slate700,
                    side: const BorderSide(color: AppColors.slate300),
                    padding: const EdgeInsets.symmetric(vertical: 9),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: () {
                  PdfExportService.exportPayslipPdf(
                    payslip: item,
                    employeeName: userName,
                    employeeCode: employeeCode,
                    department: department,
                    position: position,
                  );
                },
                icon: const Icon(LucideIcons.fileText, size: 15, color: AppColors.primary),
                label: Text('payroll_widgets.payslip.print_pdf'.tr(), style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.primary)),
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: AppColors.primaryBorder),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
