import 'package:flutter/material.dart';
import '../../../../../core/i18n/app_i18n.dart';
import '../../../data/models/procedure_models.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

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
        color: WebPalette.neutral50,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: WebPalette.neutral200),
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

          Color dotColor = WebPalette.neutral400;
          Color bgColor = Colors.white;
          IconData? icon;
          if (status == 'done') {
            dotColor = WebPalette.success500X10b981;
            bgColor = WebPalette.success50Xecfdf5;
            icon = LucideIcons.check;
          } else if (status == 'waiting') {
            dotColor = WebPalette.warning500;
            bgColor = WebPalette.primary50;
            icon = LucideIcons.clock;
          } else if (status == 'rejected') {
            dotColor = WebPalette.danger400Xef4444;
            bgColor = WebPalette.danger50Xfef2f2;
            icon = LucideIcons.x;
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
                  style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: WebPalette.neutral700),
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
        color: WebPalette.neutral100Xeff6ff,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: WebPalette.info200Xbfdbfe),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(LucideIcons.workflow, size: 16, color: WebPalette.info500),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  decision.gatewayName.isNotEmpty
                      ? decision.gatewayName
                      : 'procedure.detail.decision_title'.tr(),
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: WebPalette.info800X1e3a8a),
                ),
                if (decision.chosenBranchLabel.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    '→ ${decision.chosenBranchLabel}',
                    style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: WebPalette.info600X1d4ed8),
                  ),
                ],
                if (decision.reason != null && decision.reason!.trim().isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    decision.reason!.trim(),
                    style: const TextStyle(fontSize: 11, color: WebPalette.neutral600),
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
