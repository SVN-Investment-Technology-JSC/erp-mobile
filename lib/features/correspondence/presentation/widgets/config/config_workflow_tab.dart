import 'package:flutter/material.dart';
import '../../../../../core/i18n/app_i18n.dart';
import '../../../domain/models/correspondence_models.dart';
import '../../../domain/repositories/i_correspondence_repository.dart';
import '../../../utils/correspondence_config_logic.dart';
import '../../screens/correspondence_workflow_editor_screen.dart';
import '../../utils/correspondence_error.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Quy trình duyệt công văn đến và đi (web `WorkflowManager`): danh sách, thêm, sửa các bước, xoá.
class ConfigWorkflowTab extends StatelessWidget {
  final CorrespondenceConfig config;
  final CorrespondenceDirectory directory;
  final bool canConfigure;
  final Future<void> Function() onChanged;
  final ICorrespondenceRepository repository;

  const ConfigWorkflowTab({
    super.key,
    required this.config,
    required this.directory,
    required this.canConfigure,
    required this.onChanged,
    required this.repository,
  });

  Future<void> _open(BuildContext context, String direction, WorkflowModel? workflow) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => CorrespondenceWorkflowEditorScreen(
          direction: direction,
          workflow: workflow,
          directory: directory,
          catalog: config.catalog,
          repository: repository,
        ),
      ),
    );
    if (saved == true) await onChanged();
  }

  Future<void> _delete(BuildContext context, WorkflowModel w) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('correspondence.config.delete_item_title'.tr(args: {'name': w.name})),
        content: Text('correspondence.config.workflow_delete_note'.tr()),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('common.cancel'.tr())),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text('common.delete'.tr(), style: const TextStyle(color: WebPalette.danger500))),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    try {
      await repository.deleteWorkflow(w.id);
      await onChanged();
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(correspondenceErrorMessage(e, 'correspondence.config.delete_failed'.tr()))));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        for (final direction in const ['incoming', 'outgoing']) ...[
          Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 6),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    direction == 'incoming' ? 'correspondence.config.workflows_incoming'.tr() : 'correspondence.config.workflows_outgoing'.tr(),
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                  ),
                ),
                if (canConfigure) TextButton.icon(onPressed: () => _open(context, direction, null), icon: const Icon(LucideIcons.plus, size: 18), label: Text('common.add'.tr())),
              ],
            ),
          ),
          ..._list(context, direction),
        ],
      ],
    );
  }

  List<Widget> _list(BuildContext context, String direction) {
    final list = config.workflows.where((w) => w.direction == direction).toList();
    if (list.isEmpty) {
      return [Padding(padding: const EdgeInsets.all(12), child: Text('correspondence.config.empty_list'.tr(), style: const TextStyle(color: WebPalette.neutral400)))];
    }
    return [
      for (final w in list)
        Card(
          margin: const EdgeInsets.only(bottom: 8),
          child: InkWell(
            onTap: canConfigure ? () => _open(context, direction, w) : null,
            borderRadius: BorderRadius.circular(10),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(child: Text(w.name, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: w.isActive ? WebPalette.neutral900 : WebPalette.neutral400))),
                      if (w.isDefault) _badge('correspondence.config.workflow_default'.tr(), WebPalette.info600X1d4ed8),
                      if (!w.isActive) _badge('correspondence.config.inactive'.tr(), WebPalette.neutral500),
                      if (canConfigure) IconButton(icon: const Icon(LucideIcons.trash2, size: 18, color: WebPalette.danger500), onPressed: () => _delete(context, w)),
                    ],
                  ),
                  if ((w.description ?? '').isNotEmpty) Text(w.description!, style: const TextStyle(fontSize: 12, color: WebPalette.neutral500)),
                  const SizedBox(height: 4),
                  Text(
                    CorrespondenceConfigLogic.flowLabels(
                      direction: direction,
                      startName: w.startName ?? '',
                      endName: w.endName ?? '',
                      steps: w.steps.map((s) => s.raw).toList(),
                    ).join(' → '),
                    style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral700),
                  ),
                  if (CorrespondenceConfigLogic.conditionText(w.conditions, config.catalog).isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        '${'correspondence.config.applies_when'.tr()}: ${CorrespondenceConfigLogic.conditionText(w.conditions, config.catalog)}',
                        style: const TextStyle(fontSize: 11.5, color: WebPalette.info800X0369a1),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
    ];
  }

  Widget _badge(String text, Color color) => Container(
        margin: const EdgeInsets.only(left: 6),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(6)),
        child: Text(text, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: color)),
      );
}
