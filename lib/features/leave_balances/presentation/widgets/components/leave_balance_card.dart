import 'package:flutter/material.dart';
import '../../../../../core/i18n/app_i18n.dart';
import '../../../data/models/hrm_leave_balance_models.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

Widget buildLeaveStatCell(String label, String value, {Color? color}) {
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: const TextStyle(fontSize: 9.5, color: WebPalette.neutral500)),
      Text(
        value,
        style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: color ?? WebPalette.neutral900),
      ),
    ],
  );
}

class EmployeeLeaveBalanceCard extends StatelessWidget {
  final HrmLeaveBalanceItem row;
  final VoidCallback onTap;
  final String Function(double) formatNumber;

  const EmployeeLeaveBalanceCard({
    super.key,
    required this.row,
    required this.onTap,
    required this.formatNumber,
  });

  @override
  Widget build(BuildContext context) {
    final state = row.balanceState;
    Color stateTextColor;
    Color stateBgColor;

    if (state == 'models.leave.available'.tr()) {
      stateTextColor = WebPalette.success700X047857;
      stateBgColor = WebPalette.success100Xd1fae5;
    } else if (state == 'models.leave.advanced'.tr()) {
      stateTextColor = WebPalette.info600X1d4ed8;
      stateBgColor = WebPalette.info100Xdbeafe;
    } else if (state == 'models.leave.exhausted'.tr()) {
      stateTextColor = WebPalette.warning700Xb45309;
      stateBgColor = WebPalette.primary100Xfef3c7;
    } else if (state == 'models.leave.over_balance'.tr()) {
      stateTextColor = WebPalette.danger600Xb91c1c;
      stateBgColor = WebPalette.danger50Xfee2e2;
    } else if (state == 'models.leave.no_contract'.tr()) {
      stateTextColor = WebPalette.warning700Xb45309;
      stateBgColor = WebPalette.primary50;
    } else {
      stateTextColor = WebPalette.neutral600;
      stateBgColor = WebPalette.neutral100;
    }

    final deptName = (row.department ?? '').trim().isNotEmpty ? row.department!.trim() : 'leave.card.no_department'.tr();

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: WebPalette.neutral200),
        boxShadow: const [
          BoxShadow(
            color: WebPalette.neutral900A06,
            blurRadius: 4,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Row 1: Avatar, Name, Code, Department, Status Badge
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CircleAvatar(
                    radius: 18,
                    backgroundColor: WebPalette.neutral900,
                    child: Text(
                      row.avatarInitials,
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.white),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                row.employeeName,
                                style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                              decoration: BoxDecoration(
                                color: WebPalette.neutral100,
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                row.employeeCode,
                                style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: WebPalette.neutral600),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Row(
                          children: [
                            const Icon(LucideIcons.building2, size: 12, color: WebPalette.neutral500),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                deptName,
                                style: const TextStyle(fontSize: 11, color: WebPalette.neutral500),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                    decoration: BoxDecoration(
                      color: stateBgColor,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: stateTextColor.withValues(alpha: 0.3)),
                    ),
                    child: Text(
                      state,
                      style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: stateTextColor),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              // Row 2: Metrics Strip
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: WebPalette.neutral50,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  alignment: WrapAlignment.spaceBetween,
                  children: [
                    buildLeaveStatCell('leave.card.entitlement'.tr(), formatNumber(row.totalEntitlement)),
                    buildLeaveStatCell('leave.card.seniority'.tr(), '+${formatNumber(row.seniority)}', color: WebPalette.success600X059669),
                    buildLeaveStatCell('leave.card.carryover_short'.tr(), formatNumber(row.carryover)),
                    buildLeaveStatCell('leave.card.used'.tr(), formatNumber(row.used), color: WebPalette.danger500),
                    // Remaining Days Box
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text('leave.card.remaining'.tr(), style: TextStyle(fontSize: 10, color: WebPalette.neutral500)),
                        Text(
                          'leave.days_changed'.tr(args: {'days': formatNumber(row.remaining)}),
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w900,
                            color: row.remaining > 0
                                ? WebPalette.success600X059669
                                : (row.remaining == 0 ? WebPalette.warning600Xd97706 : WebPalette.danger500),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(width: 4),
                    const Icon(LucideIcons.chevronRight, size: 18, color: WebPalette.neutral400),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
