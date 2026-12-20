import 'package:flutter/material.dart';
import '../../../data/models/hrm_personnel_decision_model.dart';
import '../../../../../core/i18n/app_i18n.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

class PersonnelDecisionCard extends StatelessWidget {
  final HrmPersonnelDecision decision;
  final VoidCallback onDetail;
  final VoidCallback? onEdit;
  final VoidCallback? onApprove;
  final VoidCallback? onReject;
  final VoidCallback? onCancel;
  final VoidCallback? onRetry;

  const PersonnelDecisionCard({
    super.key,
    required this.decision,
    required this.onDetail,
    this.onEdit,
    this.onApprove,
    this.onReject,
    this.onCancel,
    this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: WebPalette.neutral200),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 4,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header: Số quyết định + Loại + Trạng thái
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: WebPalette.neutral100Xeff6ff,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: WebPalette.info200Xbfdbfe),
                  ),
                  child: Text(
                    decision.decisionNo,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: WebPalette.info600X1d4ed8,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                  decoration: BoxDecoration(
                    color: WebPalette.neutral100,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    decision.typeLabel,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: WebPalette.neutral700,
                    ),
                  ),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: decision.statusBgColor,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: decision.statusColor.withValues(alpha: 0.3)),
                  ),
                  child: Text(
                    decision.statusLabel,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: decision.statusColor,
                    ),
                  ),
                ),
              ],
            ),
          ),

          const Divider(height: 1, color: WebPalette.neutral100),

          // Body: Nhân viên & Thông tin thay đổi
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Employee info & Effective date
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: WebPalette.neutral50,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: WebPalette.neutral200),
                      ),
                      child: const Icon(LucideIcons.user, size: 18, color: WebPalette.neutral600),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            decision.peopleText,
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.bold,
                              color: WebPalette.neutral900,
                            ),
                          ),
                          if (decision.employeeCode != null && decision.employeeCode!.isNotEmpty)
                            Text(
                              decision.employeeCode!,
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 11,
                                color: WebPalette.neutral500,
                              ),
                            ),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          'hrm_decisions.field_effective_date'.tr(),
                          style: TextStyle(fontSize: 10, color: WebPalette.neutral400),
                        ),
                        Text(
                          decision.effectiveDate.length >= 10
                              ? '${decision.effectiveDate.substring(8, 10)}/${decision.effectiveDate.substring(5, 7)}/${decision.effectiveDate.substring(0, 4)}'
                              : decision.effectiveDate,
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: WebPalette.neutral800,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),

                const SizedBox(height: 10),

                // Change Summary Box
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    color: WebPalette.neutral50,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: WebPalette.neutral200),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'hrm_decisions.changes_from_to'.tr(),
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          color: WebPalette.neutral500,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        decision.changeSummary,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: WebPalette.info700X1e40af,
                          height: 1.35,
                        ),
                      ),
                      if (decision.reason.trim().isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          'hrm_decisions.reason_prefix'.tr(args: {'reason': decision.reason}),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11,
                            color: WebPalette.neutral600,
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),

          const Divider(height: 1, color: WebPalette.neutral100),

          // Actions Row
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            child: Row(
              children: [
                OutlinedButton.icon(
                  onPressed: onDetail,
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    side: const BorderSide(color: WebPalette.neutral300),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                  ),
                  icon: const Icon(LucideIcons.eye, size: 14, color: WebPalette.neutral700),
                  label: Text(
                    'hrm_decisions.card_detail'.tr(),
                    style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: WebPalette.neutral700),
                  ),
                ),
                const Spacer(),
                if (decision.canEdit && onEdit != null) ...[
                  OutlinedButton(
                    onPressed: onEdit,
                    style: OutlinedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      side: const BorderSide(color: WebPalette.neutral300),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                    ),
                    child: Text(
                      'hrm_decisions.card_edit'.tr(),
                      style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: WebPalette.neutral700),
                    ),
                  ),
                  const SizedBox(width: 6),
                ],
                if (decision.canApprove && onApprove != null) ...[
                  ElevatedButton(
                    onPressed: onApprove,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: WebPalette.success600X059669,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                    ),
                    child: Text(
                      'hrm_decisions.card_approve'.tr(),
                      style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold),
                    ),
                  ),
                  const SizedBox(width: 6),
                ],
                if (decision.canApprove && onReject != null) ...[
                  OutlinedButton(
                    onPressed: onReject,
                    style: OutlinedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      side: const BorderSide(color: WebPalette.danger200Xfca5a5),
                      foregroundColor: WebPalette.danger500,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                    ),
                    child: Text(
                      'common.reject'.tr(),
                      style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold),
                    ),
                  ),
                  const SizedBox(width: 6),
                ],
                if (decision.canCancel && onCancel != null) ...[
                  OutlinedButton(
                    onPressed: onCancel,
                    style: OutlinedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      side: const BorderSide(color: WebPalette.danger200Xfca5a5),
                      backgroundColor: WebPalette.danger50Xfef2f2,
                      foregroundColor: WebPalette.danger500,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                    ),
                    child: Text(
                      'common.cancel'.tr(),
                      style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: WebPalette.danger500),
                    ),
                  ),
                ],
                if (decision.canRetry && onRetry != null) ...[
                  ElevatedButton(
                    onPressed: onRetry,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: WebPalette.warning600Xd97706,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                    ),
                    child: Text(
                      'hrm_decisions.card_retry'.tr(),
                      style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
