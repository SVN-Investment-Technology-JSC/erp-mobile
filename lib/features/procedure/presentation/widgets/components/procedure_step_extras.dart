import 'package:flutter/material.dart';
import '../../../../../core/i18n/app_i18n.dart';
import '../../../data/models/procedure_models.dart';
import '../../../../auth/presentation/providers/auth_provider.dart';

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

/// Khung Phân rã công việc (WBS / Subtasks) cho vai E ngay trong bước hiện tại (đồng bộ Web `SubtaskPanel`).
class ProcedureSubtasksInlinePanel extends StatefulWidget {
  final ProcedureInstance instance;
  final ProcedureInstanceStep step;
  final bool busy;
  final Future<void> Function(String subtaskId) onCompleteSubtask;
  final Future<void> Function(String subtaskId) onCancelSubtask;

  const ProcedureSubtasksInlinePanel({
    super.key,
    required this.instance,
    required this.step,
    required this.busy,
    required this.onCompleteSubtask,
    required this.onCancelSubtask,
  });

  @override
  State<ProcedureSubtasksInlinePanel> createState() => _ProcedureSubtasksInlinePanelState();
}

class _ProcedureSubtasksInlinePanelState extends State<ProcedureSubtasksInlinePanel> {
  bool _open = true;

  @override
  Widget build(BuildContext context) {
    final stepSubtasks = widget.instance.subtasks
        .where((s) => s.stepInstanceId == null || s.stepInstanceId == widget.step.id)
        .toList()
      ..sort((a, b) => a.order.compareTo(b.order));

    final auth = widget.instance.authorization;
    final canManage = auth?.canManageSubtasks == true;
    final mySubtaskIds = auth?.mySubtaskIds.toSet() ?? <String>{};
    final currentUserId = AuthProvider.instance?.userId ?? '';

    if (stepSubtasks.isEmpty && !canManage) return const SizedBox.shrink();

    final resolvedCount = stepSubtasks.where((s) => s.isCompleted || s.isCancelled).length;
    final doneWeight = stepSubtasks
        .where((s) => s.isCompleted)
        .fold<double>(0, (sum, s) => sum + s.weight);

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFCBD5E1)),
      ),
      child: Column(
        children: [
          InkWell(
            onTap: () => setState(() => _open = !_open),
            borderRadius: BorderRadius.circular(10),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              child: Row(
                children: [
                  Container(
                    width: 18,
                    height: 18,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: const Color(0xFFDBEAFE),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: const Text('E', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF1D4ED8))),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'procedure.detail.wbs_title'.tr(),
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                    ),
                  ),
                  if (stepSubtasks.isNotEmpty)
                    Text(
                      '($resolvedCount/${stepSubtasks.length} · ${doneWeight.round()}%)',
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF2563EB)),
                    ),
                  const SizedBox(width: 4),
                  Icon(
                    _open ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
                    size: 16,
                    color: const Color(0xFF64748B),
                  ),
                ],
              ),
            ),
          ),
          if (_open) ...[
            const Divider(height: 1, color: Color(0xFFE2E8F0)),
            if (stepSubtasks.isEmpty)
              Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  'procedure.detail.wbs_empty'.tr(),
                  style: const TextStyle(fontSize: 11.5, color: Color(0xFF94A3B8)),
                ),
              )
            else
              Padding(
                padding: const EdgeInsets.all(10),
                child: Column(
                  children: stepSubtasks.map((st) {
                    final canActSubtask = !st.isCompleted &&
                        !st.isCancelled &&
                        (canManage ||
                            mySubtaskIds.contains(st.id) ||
                            (currentUserId.isNotEmpty && st.assigneeId == currentUserId));

                    return Container(
                      margin: const EdgeInsets.only(bottom: 6),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      decoration: BoxDecoration(
                        color: st.isCompleted
                            ? const Color(0xFFF0FDF4)
                            : (st.isCancelled ? const Color(0xFFF8FAFC) : const Color(0xFFFFFBEB)),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: st.isCompleted
                              ? const Color(0xFFBBF7D0)
                              : (st.isCancelled ? const Color(0xFFE2E8F0) : const Color(0xFFFDE68A)),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            st.isCompleted
                                ? Icons.check_circle
                                : (st.isCancelled ? Icons.cancel_outlined : Icons.radio_button_unchecked),
                            size: 16,
                            color: st.isCompleted
                                ? const Color(0xFF16A34A)
                                : (st.isCancelled ? const Color(0xFF94A3B8) : const Color(0xFFD97706)),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${st.order}. ${st.title}',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: st.isCancelled ? const Color(0xFF94A3B8) : const Color(0xFF0F172A),
                                    decoration: st.isCancelled ? TextDecoration.lineThrough : null,
                                  ),
                                ),
                                if (st.assigneeName != null && st.assigneeName!.isNotEmpty)
                                  Text(
                                    '${st.assigneeName} · ${st.weight.round()}%',
                                    style: const TextStyle(fontSize: 10.5, color: Color(0xFF64748B)),
                                  ),
                              ],
                            ),
                          ),
                          if (canActSubtask) ...[
                            IconButton(
                              icon: const Icon(Icons.check_circle_outline, size: 18, color: Color(0xFF16A34A)),
                              tooltip: 'procedure.action.complete'.tr(),
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(),
                              onPressed: widget.busy ? null : () => widget.onCompleteSubtask(st.id),
                            ),
                            if (canManage) ...[
                              const SizedBox(width: 8),
                              IconButton(
                                icon: const Icon(Icons.close, size: 16, color: Color(0xFF94A3B8)),
                                tooltip: 'procedure.status.cancelled'.tr(),
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(),
                                onPressed: widget.busy ? null : () => widget.onCancelSubtask(st.id),
                              ),
                            ],
                          ],
                        ],
                      ),
                    );
                  }).toList(),
                ),
              ),
          ],
        ],
      ),
    );
  }
}
