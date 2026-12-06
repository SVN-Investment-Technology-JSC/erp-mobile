import 'package:flutter/material.dart';
import '../../../../../core/i18n/app_i18n.dart';
import '../../../data/models/procedure_models.dart';

/// Tiến độ từng pha/người trong một bước (đồng bộ Web `StepPeopleProgress`).
class ProcedureStepPeopleProgress extends StatelessWidget {
  final ProcedureInstance instance;
  final ProcedureInstanceStep step;

  const ProcedureStepPeopleProgress({
    super.key,
    required this.instance,
    required this.step,
  });

  static const _stageOrder = ['S', 'R', 'E', 'C', 'A'];
  static const _stageActions = {'complete', 'approve', 'reject', 'return', 'withdraw'};

  @override
  Widget build(BuildContext context) {
    final stages = _stageOrder.where((r) => step.assignments.any((a) => a.role == r)).toList();
    if (stages.length <= 1) return const SizedBox.shrink();

    final isCurrentStep = step.id == instance.currentStepId;
    final currentStage = isCurrentStep
        ? (instance.authorization?.currentRoleStage ?? step.currentRoleStage)
        : null;
    final currentIdx = currentStage != null ? stages.indexOf(currentStage) : -1;

    final stepActivities = instance.activity
        .where((a) => a.stepInstanceId == step.id && _stageActions.contains(a.action))
        .toList();

    return Container(
      margin: const EdgeInsets.only(top: 6, bottom: 4),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Wrap(
        spacing: 8,
        runSpacing: 6,
        children: stages.asMap().entries.map((entry) {
          final idx = entry.key;
          final role = entry.value;
          final names = step.assignments
              .where((a) => a.role == role)
              .map((a) => a.subjectLabel?.trim() ?? '')
              .where((s) => s.isNotEmpty)
              .toSet()
              .toList();
          final labelText = names.isEmpty
              ? role
              : (names.length <= 2 ? names.join(', ') : '${names.take(2).join(', ')} +${names.length - 2}');

          String status = 'pending';
          if (step.isCompleted) {
            status = 'done';
          } else if (isCurrentStep && currentIdx >= 0) {
            if (idx < currentIdx) {
              status = 'done';
            } else if (idx == currentIdx) {
              status = 'waiting';
            } else {
              status = 'pending';
            }
          } else if (step.status == 'rejected' && stepActivities.any((a) => a.action == 'reject')) {
            status = 'rejected';
          }

          Color dotColor = const Color(0xFF94A3B8);
          Color bgColor = Colors.white;
          IconData? icon;
          if (status == 'done') {
            dotColor = const Color(0xFF10B981);
            bgColor = const Color(0xFFECFDF5);
            icon = Icons.check;
          } else if (status == 'waiting') {
            dotColor = const Color(0xFFF59E0B);
            bgColor = const Color(0xFFFFFBEB);
            icon = Icons.schedule;
          } else if (status == 'rejected') {
            dotColor = const Color(0xFFEF4444);
            bgColor = const Color(0xFFFEF2F2);
            icon = Icons.close;
          }

          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: dotColor.withValues(alpha: 0.4)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null)
                  Icon(icon, size: 11, color: dotColor)
                else
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
                  ),
                const SizedBox(width: 4),
                Text(
                  '$role · $labelText',
                  style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                ),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }
}

/// Thẻ quyết định rẽ nhánh trên dòng tiến trình (đồng bộ Web `DecisionCard`).
class ProcedureDecisionCard extends StatelessWidget {
  final ProcedureGatewayDecision decision;

  const ProcedureDecisionCard({super.key, required this.decision});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFEFF6FF),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFBFDBFE)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.alt_route_rounded, size: 16, color: Color(0xFF2563EB)),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  decision.gatewayName.isNotEmpty
                      ? decision.gatewayName
                      : 'procedure.detail.decision_title'.tr(),
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF1E3A8A)),
                ),
                if (decision.chosenBranchLabel.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    '→ ${decision.chosenBranchLabel}',
                    style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: Color(0xFF1D4ED8)),
                  ),
                ],
                if (decision.reason != null && decision.reason!.trim().isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    decision.reason!.trim(),
                    style: const TextStyle(fontSize: 11, color: Color(0xFF475569)),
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
