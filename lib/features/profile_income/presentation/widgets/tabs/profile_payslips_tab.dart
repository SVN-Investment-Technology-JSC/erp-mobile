import 'package:flutter/material.dart';
import '../../../../payroll/widgets/payslip_item_card.dart';
import '../../../../hrm/presentation/widgets/dialogs/hrm_payslip_modals.dart';
import '../../../../../shared/widgets/empty_state_view.dart';
import '../../../../../core/i18n/app_i18n.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

class ProfilePayslipsTabContent extends StatelessWidget {
  final List<dynamic> payslips;
  final String userFullName;
  final String userEmail;
  final String employeeCode;
  final String department;
  final String position;
  final String statusLabel;
  final Future<void> Function() onRefresh;

  const ProfilePayslipsTabContent({
    super.key,
    required this.payslips,
    required this.userFullName,
    required this.userEmail,
    required this.employeeCode,
    required this.department,
    required this.position,
    required this.statusLabel,
    required this.onRefresh,
  });

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        physics: const AlwaysScrollableScrollPhysics(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 1. Page Header Card (Matching Web 1:1)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: WebPalette.neutral200),
              ),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: WebPalette.neutral100Xeff6ff,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    alignment: Alignment.center,
                    child: const Icon(LucideIcons.receiptText, size: 22, color: WebPalette.info500),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'profile.payslips.title'.tr(),
                          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'profile.payslips.subtitle'.tr(),
                          style: const TextStyle(fontSize: 11, color: WebPalette.neutral500, height: 1.3),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // 2. Section Header: KỲ NHẬN LƯƠNG (N)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: WebPalette.neutral200),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'profile.payslips.periods_header'.tr(args: {'count': payslips.length}),
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: WebPalette.neutral600, letterSpacing: 0.5),
                  ),
                  InkWell(
                    onTap: onRefresh,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(LucideIcons.refreshCw, size: 14, color: WebPalette.info500),
                        const SizedBox(width: 4),
                        Text('common.refresh'.tr(), style: const TextStyle(fontSize: 11, color: WebPalette.info500, fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            if (payslips.isEmpty)
              EmptyStateView(
                icon: LucideIcons.receiptText,
                title: 'profile.payslips.empty_title'.tr(),
                subtitle: 'profile.payslips.empty_subtitle'.tr(),
              )
            else
              ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: payslips.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (context, idx) {
                  final item = payslips[idx];
                  return PayslipItemCard(
                    item: item,
                    userName: userFullName,
                    employeeCode: employeeCode,
                    department: department,
                    position: position,
                    onRefresh: onRefresh,
                  );
                },
              ),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  static void showPayslipDetailModal(
    BuildContext context,
    Map<String, dynamic> item,
    String userFullName,
    String employeeCode,
    String department,
    String position,
  ) {
    HrmPayslipModals.showPayslipBreakdownSheet(
      context,
      item,
      profile: {
        'fullName': userFullName,
        'code': employeeCode,
        'department': department,
        'position': position,
      },
    );
  }
}
