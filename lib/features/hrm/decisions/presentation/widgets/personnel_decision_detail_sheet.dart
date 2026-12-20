import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';
import 'package:flutter/material.dart';
import '../../../data/models/hrm_personnel_decision_model.dart';
import '../../../../../core/utils/user_resolver.dart';
import '../../../../../core/i18n/app_i18n.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

class PersonnelDecisionDetailSheet extends StatefulWidget {
  final HrmPersonnelDecision decision;
  final VoidCallback? onEdit;
  final VoidCallback? onApprove;
  final VoidCallback? onReject;
  final VoidCallback? onCancel;
  final VoidCallback? onRetry;

  const PersonnelDecisionDetailSheet({
    super.key,
    required this.decision,
    this.onEdit,
    this.onApprove,
    this.onReject,
    this.onCancel,
    this.onRetry,
  });

  static void show(
    BuildContext context, {
    required HrmPersonnelDecision decision,
    VoidCallback? onEdit,
    VoidCallback? onApprove,
    VoidCallback? onReject,
    VoidCallback? onCancel,
    VoidCallback? onRetry,
  }) {
    showAppModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => PersonnelDecisionDetailSheet(
        decision: decision,
        onEdit: onEdit,
        onApprove: onApprove,
        onReject: onReject,
        onCancel: onCancel,
        onRetry: onRetry,
      ),
    );
  }

  @override
  State<PersonnelDecisionDetailSheet> createState() => _PersonnelDecisionDetailSheetState();
}

class _PersonnelDecisionDetailSheetState extends State<PersonnelDecisionDetailSheet> {
  @override
  void initState() {
    super.initState();
    UserResolver.ensureLoaded().then((_) {
      if (mounted) setState(() {});
    });
  }

  String _resolveUserName(String? id, String? name, String? email) {
    if (name != null && name.trim().isNotEmpty && name != 'Người dùng') {
      if (email != null && email.trim().isNotEmpty && email != name) {
        return '$name ($email)';
      }
      return name;
    }
    if (email != null && email.trim().isNotEmpty) {
      return email;
    }
    return UserResolver.resolve(id);
  }

  /// Các bước áp dụng theo loại quyết định (khóa trong appliedSteps, nhãn).
  List<MapEntry<String, String>> _steps(HrmPersonnelDecision d) {
    if (d.isMemberType) {
      return d.payrollMode == 'PAYROLL' ? [MapEntry('payroll', 'hrm_decisions.step_payroll'.tr())] : [];
    }
    if (d.isTermination) {
      return [
        MapEntry('core', 'hrm_decisions.step_core'.tr()),
        MapEntry('contract', 'hrm_decisions.step_contract'.tr()),
        MapEntry('employee', 'hrm_decisions.step_employee'.tr()),
      ];
    }
    return [
      if (d.decisionType != 'SALARY_ADJUST') MapEntry('core', 'hrm_decisions.step_core'.tr()),
      MapEntry('salary', 'hrm_decisions.step_salary'.tr()),
      if (d.allowanceChanges.isNotEmpty) MapEntry('allowance', 'hrm_decisions.step_allowance'.tr()),
    ];
  }

  String _formatMoney(double? val) {
    if (val == null) return '----';
    return '${val.toInt().toString().replaceAllMapped(RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'), (m) => '${m[1]}.')} đ';
  }

  String _formatDate(String? iso) {
    if (iso == null || iso.isEmpty) return '----';
    if (iso.length >= 10) {
      return '${iso.substring(8, 10)}/${iso.substring(5, 7)}/${iso.substring(0, 4)}';
    }
    return iso;
  }

  @override
  Widget build(BuildContext context) {
    final decision = widget.decision;
    final onEdit = widget.onEdit;
    final onApprove = widget.onApprove;
    final onReject = widget.onReject;
    final onCancel = widget.onCancel;
    final onRetry = widget.onRetry;

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.88,
      ),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        children: [
          // Drag handle
          Center(
            child: Container(
              margin: const EdgeInsets.only(top: 10, bottom: 6),
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: WebPalette.neutral300,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),

          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: WebPalette.neutral100Xeff6ff,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(LucideIcons.fileText, color: WebPalette.info500, size: 20),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            decision.decisionNo,
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                              color: WebPalette.info800X1e3a8a,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(
                              color: decision.statusBgColor,
                              borderRadius: BorderRadius.circular(5),
                              border: Border.all(color: decision.statusColor.withValues(alpha: 0.3)),
                            ),
                            child: Text(
                              decision.statusLabel,
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.bold,
                                color: decision.statusColor,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'hrm_decisions.detail_title'.tr(args: {'type': decision.typeLabel.toLowerCase()}),
                        style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral500),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(LucideIcons.x, size: 20, color: WebPalette.neutral500),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                ),
              ],
            ),
          ),

          const Divider(height: 1, color: WebPalette.neutral200),

          // Scrollable Content
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 1. NHÂN VIÊN & HIỆU LỰC
                  _buildSectionHeader('hrm_decisions.sec_employee'.tr()),
                  _buildCard([
                    _buildDataRow('hrm_decisions.row_employee'.tr(), decision.peopleText),
                    if (!decision.isMemberType)
                      _buildDataRow('hrm_decisions.row_employee_code'.tr(), decision.employeeCode ?? '----'),
                    _buildDataRow('hrm_decisions.row_type'.tr(), decision.typeLabel, valueColor: WebPalette.info500),
                    if (decision.formLabel != null) _buildDataRow('hrm_decisions.row_form'.tr(), decision.formLabel!),
                    if (decision.payrollModeLabel != null)
                      _buildDataRow('hrm_decisions.row_payment'.tr(), decision.payrollModeLabel!),
                    if (decision.totalAmount != null)
                      _buildDataRow('hrm_decisions.row_total'.tr(), _formatMoney(decision.totalAmount),
                          valueColor: WebPalette.success600X059669),
                    _buildDataRow('hrm_decisions.row_effective_date'.tr(), _formatDate(decision.effectiveDate), isLast: true),
                  ]),
                  const SizedBox(height: 14),

                  // Khen thưởng / kỷ luật: danh sách người và số tiền từng người.
                  if (decision.isMemberType) ...[
                    _buildSectionHeader('hrm_decisions.sec_members'.tr()),
                    _buildCard([
                      for (var i = 0; i < decision.members.length; i++)
                        _buildDataRow(
                          [
                            decision.members[i].employeeName ?? '----',
                            if ((decision.members[i].employeeCode ?? '').isNotEmpty) decision.members[i].employeeCode!,
                          ].join(' · '),
                          decision.members[i].amount != null ? _formatMoney(decision.members[i].amount) : '----',
                          isLast: i == decision.members.length - 1,
                        ),
                    ]),
                    const SizedBox(height: 14),
                  ],

                  // Chấm dứt HĐLĐ: hệ quả khi có hiệu lực.
                  if (decision.isTermination) ...[
                    _buildSectionHeader('hrm_decisions.sec_termination'.tr()),
                    _buildCard([
                      _buildDataRow('hrm_decisions.row_position'.tr(), decision.fromPositionName ?? '----'),
                      _buildDataRow('hrm_decisions.row_unit'.tr(), decision.fromUnitName ?? '----'),
                      Padding(
                        padding: const EdgeInsets.all(12),
                        child: Text(
                          'hrm_decisions.termination_effect'.tr(),
                          style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral700, height: 1.4),
                        ),
                      ),
                    ]),
                    const SizedBox(height: 14),
                  ],

                  // 2. THAY ĐỔI VỊ TRÍ & ĐƠN VỊ
                  if (!decision.isMemberType && !decision.isTermination) ...[
                  _buildSectionHeader('hrm_decisions.sec_position'.tr()),
                  _buildCard([
                    _buildComparisonRow(
                      label: 'hrm_decisions.row_position'.tr(),
                      before: decision.fromPositionName ?? '----',
                      after: decision.toPositionName ?? '----',
                    ),
                    _buildComparisonRow(
                      label: 'hrm_decisions.row_unit'.tr(),
                      before: decision.fromUnitName ?? '----',
                      after: decision.toUnitName ?? '----',
                    ),
                    _buildComparisonRow(
                      label: 'hrm_decisions.row_manager'.tr(),
                      before: decision.fromManagerName ?? '----',
                      after: decision.toManagerName ?? 'hrm_decisions.none'.tr(),
                      isLast: true,
                    ),
                  ]),
                  const SizedBox(height: 14),

                  ],

                  // 3. THAY ĐỔI LƯƠNG
                  if (!decision.isMemberType && !decision.isTermination) ...[
                  _buildSectionHeader('hrm_decisions.sec_salary'.tr()),
                  _buildCard([
                    _buildDataRow('hrm_decisions.row_salary_changed'.tr(), decision.salaryChanged ? 'hrm_decisions.salary_adjusted'.tr() : 'hrm_decisions.salary_unchanged'.tr(),
                        valueColor: decision.salaryChanged ? WebPalette.success600X059669 : WebPalette.neutral500),
                    if (decision.salaryChanged) ...[
                      _buildComparisonRow(
                        label: 'hrm_decisions.row_base_salary'.tr(),
                        before: _formatMoney(decision.fromBaseSalary),
                        after: _formatMoney(decision.toBaseSalary),
                      ),
                    ],
                  ]),
                  const SizedBox(height: 14),
                  ],

                  // Thay đổi phụ cấp kèm quyết định.
                  if (decision.allowanceChanges.isNotEmpty) ...[
                    _buildSectionHeader('hrm_decisions.sec_allowances'.tr()),
                    _buildCard([
                      for (var i = 0; i < decision.allowanceChanges.length; i++)
                        _buildComparisonRow(
                          label: decision.allowanceChanges[i].payItemName ?? '----',
                          before: decision.allowanceChanges[i].fromAmount != null
                              ? _formatMoney(decision.allowanceChanges[i].fromAmount)
                              : 'hrm_decisions.allowance_none'.tr(),
                          after: decision.allowanceChanges[i].toAmount != null
                              ? _formatMoney(decision.allowanceChanges[i].toAmount)
                              : 'hrm_decisions.allowance_removed'.tr(),
                          isLast: i == decision.allowanceChanges.length - 1,
                        ),
                    ]),
                    const SizedBox(height: 14),
                  ],

                  // 4. LÝ DO & CĂN CỨ
                  _buildSectionHeader('hrm_decisions.sec_reason'.tr()),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: WebPalette.neutral50,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: WebPalette.neutral200),
                    ),
                    child: Text(
                      decision.reason.trim().isNotEmpty ? decision.reason : 'hrm_decisions.no_reason_note'.tr(),
                      style: const TextStyle(fontSize: 12, color: WebPalette.neutral700, height: 1.4),
                    ),
                  ),
                  const SizedBox(height: 14),

                  // 5. TIẾN TRÌNH ÁP DỤNG
                  _buildSectionHeader('hrm_decisions.sec_progress'.tr()),
                  _buildCard([
                    for (var i = 0; i < _steps(decision).length; i++)
                      _buildStepRow(
                        _steps(decision)[i].value,
                        decision.appliedSteps[_steps(decision)[i].key] == true || decision.status == 'APPLIED',
                        isLast: i == _steps(decision).length - 1,
                      ),
                  ]),
                  const SizedBox(height: 14),

                  // 6. NHẬT KÝ & DUYỆT
                  _buildSectionHeader('hrm_decisions.sec_timeline'.tr()),
                  _buildCard([
                    if (decision.createdBy != null)
                      _buildDataRow(
                        'hrm_decisions.row_created_by'.tr(),
                        _resolveUserName(decision.createdBy, decision.createdByName, decision.createdByEmail),
                      ),
                    _buildDataRow('hrm_decisions.row_created_at'.tr(), _formatDate(decision.createdAt)),
                    if (decision.approvedBy != null)
                      _buildDataRow(
                        'hrm_decisions.row_approved_by'.tr(),
                        _resolveUserName(decision.approvedBy, decision.approvedByName, decision.approvedByEmail),
                      ),
                    if (decision.approvedAt != null) _buildDataRow('hrm_decisions.row_approved_at'.tr(), _formatDate(decision.approvedAt)),
                    if (decision.appliedAt != null) _buildDataRow('hrm_decisions.row_applied_at'.tr(), _formatDate(decision.appliedAt)),
                    if (decision.rejectedReason != null && decision.rejectedReason!.isNotEmpty)
                      _buildDataRow('hrm_decisions.row_rejected_reason'.tr(), decision.rejectedReason!, valueColor: WebPalette.danger500),
                  ]),
                  const SizedBox(height: 20),
                ],
              ),
            ),
          ),

          // Footer Action Bar
          Container(
            padding: EdgeInsets.fromLTRB(16, 12, 16, MediaQuery.of(context).padding.bottom + 12),
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(top: BorderSide(color: WebPalette.neutral200)),
            ),
            child: Row(
              children: [
                if (decision.canEdit && onEdit != null) ...[
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () {
                        Navigator.pop(context);
                        onEdit.call();
                      },
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        side: const BorderSide(color: WebPalette.neutral300),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      child: Text('common.edit'.tr(), style: TextStyle(fontWeight: FontWeight.bold)),
                    ),
                  ),
                  const SizedBox(width: 10),
                ],
                if (decision.canApprove && onReject != null) ...[
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () {
                        Navigator.pop(context);
                        onReject.call();
                      },
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        side: const BorderSide(color: WebPalette.danger200Xfca5a5),
                        foregroundColor: WebPalette.danger500,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      child: Text('common.reject'.tr(), style: TextStyle(fontWeight: FontWeight.bold)),
                    ),
                  ),
                  const SizedBox(width: 10),
                ],
                if (decision.canApprove && onApprove != null) ...[
                  Expanded(
                    flex: 2,
                    child: ElevatedButton(
                      onPressed: () {
                        Navigator.pop(context);
                        onApprove.call();
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: WebPalette.success600X059669,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      child: Text('hrm_decisions.approve_apply'.tr(), style: TextStyle(fontWeight: FontWeight.bold)),
                    ),
                  ),
                ],
                if (decision.canCancel && onCancel != null) ...[
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () {
                        Navigator.pop(context);
                        onCancel.call();
                      },
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        side: const BorderSide(color: WebPalette.danger200Xfca5a5),
                        backgroundColor: WebPalette.danger50Xfef2f2,
                        foregroundColor: WebPalette.danger500,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      child: Text('hrm_decisions.cancel_decision'.tr(), style: TextStyle(fontWeight: FontWeight.bold, color: WebPalette.danger500)),
                    ),
                  ),
                ],
                if (decision.canRetry && onRetry != null) ...[
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () {
                        Navigator.pop(context);
                        onRetry.call();
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: WebPalette.warning600Xd97706,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      child: Text('hrm_decisions.retry_apply'.tr(), style: TextStyle(fontWeight: FontWeight.bold)),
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

  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6, left: 2),
      child: Text(
        title,
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.5,
          color: WebPalette.neutral500,
        ),
      ),
    );
  }

  Widget _buildCard(List<Widget> children) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: WebPalette.neutral200),
      ),
      child: Column(children: children),
    );
  }

  Widget _buildDataRow(String label, String value, {Color? valueColor, bool isLast = false}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        border: isLast ? null : const Border(bottom: BorderSide(color: WebPalette.neutral100)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral500)),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.bold,
                color: valueColor ?? WebPalette.neutral900,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildComparisonRow({
    required String label,
    required String before,
    required String after,
    bool isLast = false,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        border: isLast ? null : const Border(bottom: BorderSide(color: WebPalette.neutral100)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 100,
            child: Text(label, style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral500)),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  before,
                  style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral500),
                ),
                const SizedBox(height: 1),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(LucideIcons.arrowRight, size: 12, color: WebPalette.info500),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        after,
                        textAlign: TextAlign.right,
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: WebPalette.info600X1d4ed8),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStepRow(String label, bool isApplied, {bool isLast = false}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        border: isLast ? null : const Border(bottom: BorderSide(color: WebPalette.neutral100)),
      ),
      child: Row(
        children: [
          Icon(
            isApplied ? LucideIcons.circleCheck : LucideIcons.circle,
            size: 16,
            color: isApplied ? WebPalette.success600X059669 : WebPalette.neutral400,
          ),
          const SizedBox(width: 8),
          Text(label, style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral700)),
          const Spacer(),
          Text(
            isApplied ? 'hrm_decisions.step_done'.tr() : 'hrm_decisions.step_not_applied'.tr(),
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.bold,
              color: isApplied ? WebPalette.success600X059669 : WebPalette.neutral400,
            ),
          ),
        ],
      ),
    );
  }
}
