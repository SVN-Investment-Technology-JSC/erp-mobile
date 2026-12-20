import 'package:flutter/material.dart';
import '../../../../../core/i18n/app_i18n.dart';
import '../../../domain/models/correspondence_models.dart';
import '../../../utils/correspondence_flow_logic.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Ô chọn quy trình và xem trước các bước theo thứ tự đồng bộ 1:1 với Savina Web WorkflowPicker
class WorkflowPreviewView extends StatelessWidget {
  final CorrespondenceConfig config;
  final String direction;
  final String kind;
  /// Độ khẩn, độ mật đang chọn: quyết định quy trình tự chọn theo điều kiện và bước nào không áp dụng.
  final String urgency;
  final String confidentiality;
  final String selectedWorkflowId;
  final CorrespondenceDirectory directory;
  final ValueChanged<String> onWorkflowChanged;

  const WorkflowPreviewView({
    super.key,
    required this.config,
    required this.direction,
    required this.kind,
    this.urgency = '',
    this.confidentiality = '',
    required this.selectedWorkflowId,
    required this.directory,
    required this.onWorkflowChanged,
  });

  /// Quy trình tự chọn theo cấu hình (điều kiện, loại văn bản, mặc định) cho phân loại đang chọn.
  WorkflowModel? _autoWorkflow() => CorrespondenceFlowLogic.plannedWorkflow(
        config,
        direction,
        kind,
        urgency: urgency,
        confidentiality: confidentiality,
      );

  WorkflowModel? _resolvedWorkflow() => CorrespondenceFlowLogic.plannedWorkflow(
        config,
        direction,
        kind,
        urgency: urgency,
        confidentiality: confidentiality,
        workflowId: selectedWorkflowId,
      );

  @override
  Widget build(BuildContext context) {
    final usable = config.workflows.where((w) => w.isActive && w.direction == direction).toList();
    final auto = _autoWorkflow();
    final workflow = _resolvedWorkflow();
    final isExplicit = selectedWorkflowId.isNotEmpty;

    final startLabel = workflow?.startName?.trim().isNotEmpty == true
        ? workflow!.startName!.trim()
        : (direction == 'incoming' ? 'correspondence.workflow.start_incoming'.tr() : 'correspondence.workflow.start_outgoing'.tr());
    final endLabel = workflow?.endName?.trim().isNotEmpty == true
        ? workflow!.endName!.trim()
        : (direction == 'incoming' ? 'correspondence.workflow.end_incoming'.tr() : 'correspondence.workflow.end_outgoing'.tr());

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Label
        Text(
          'correspondence.workflow.label'.tr(),
          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: WebPalette.neutral700),
        ),
        const SizedBox(height: 6),

        // Dropdown Selector
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: WebPalette.neutral300),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              isExpanded: true,
              value: selectedWorkflowId.isNotEmpty ? selectedWorkflowId : null,
              hint: Row(
                children: [
                  const Icon(LucideIcons.search, size: 16, color: WebPalette.neutral400),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      auto != null ? 'correspondence.workflow.by_config'.tr(args: {'name': auto.name}) : 'correspondence.workflow.none_active'.tr(),
                      style: const TextStyle(fontSize: 13, color: WebPalette.neutral500),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              icon: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (selectedWorkflowId.isNotEmpty)
                    GestureDetector(
                      onTap: () => onWorkflowChanged(''),
                      child: const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 4),
                        child: Icon(LucideIcons.x, size: 16, color: WebPalette.neutral400),
                      ),
                    ),
                  const Icon(LucideIcons.chevronDown, size: 18, color: WebPalette.neutral500),
                ],
              ),
              items: usable.map((w) {
                return DropdownMenuItem<String>(
                  value: w.id,
                  child: Row(
                    children: [
                      const Icon(LucideIcons.network, size: 15, color: WebPalette.info700X0284c7),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          w.name,
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: WebPalette.neutral800),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
              onChanged: (val) => onWorkflowChanged(val ?? ''),
            ),
          ),
        ),
        const SizedBox(height: 4),

        // Hint Text
        Text(
          isExplicit
              ? 'correspondence.workflow.explicit_note'.tr()
              : 'correspondence.workflow.default_note'.tr(),
          style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral500),
        ),
        const SizedBox(height: 10),

        // Step Preview Box (Matching Web .workflowPreview 1:1)
        if (workflow != null)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: WebPalette.neutral50,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: WebPalette.neutral200),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Step 1: Start
                _buildStepItem(1, startLabel, 'correspondence.workflow.at_start'.tr()),
                const SizedBox(height: 8),

                // Intermediate Steps
                for (int i = 0; i < workflow.steps.length; i++) ...[
                  Builder(builder: (_) {
                    final step = workflow.steps[i];
                    final facts = LetterFacts(kind: kind, urgency: urgency, confidentiality: confidentiality);
                    final applies = CorrespondenceFlowLogic.stepApplies(step.condition, facts);
                    final conditional = CorrespondenceFlowLogic.conditionSet(step.condition);
                    final extra = [
                      if (conditional)
                        (step.condition?['skip'] == true
                            ? 'correspondence.workflow.skip_when_match'.tr()
                            : 'correspondence.workflow.only_when_match'.tr()),
                      if (!applies) 'correspondence.workflow.not_applied'.tr(),
                    ];
                    return Opacity(
                      opacity: applies ? 1 : 0.5,
                      child: _buildStepItem(
                        i + 2,
                        step.name,
                        [step.formatSubtitle(directory), ...extra].join(' · '),
                      ),
                    );
                  }),
                  const SizedBox(height: 8),
                ],

                // Step End
                _buildStepItem(workflow.steps.length + 2, endLabel, 'correspondence.workflow.at_end'.tr()),
              ],
            ),
          )
        else
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: WebPalette.primary50,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: WebPalette.primary300Xfde68a),
            ),
            child: Text(
              'correspondence.workflow.none_for_flow'.tr(),
              style: const TextStyle(fontSize: 12.5, color: WebPalette.warning700Xb45309),
            ),
          ),
      ],
    );
  }

  Widget _buildStepItem(int seq, String title, String subtitle) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '$seq. $title',
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: WebPalette.neutral800,
          ),
        ),
        const SizedBox(height: 2),
        Padding(
          padding: const EdgeInsets.only(left: 14),
          child: Text(
            subtitle,
            style: const TextStyle(
              fontSize: 12,
              color: WebPalette.neutral500,
              height: 1.3,
            ),
          ),
        ),
      ],
    );
  }
}
