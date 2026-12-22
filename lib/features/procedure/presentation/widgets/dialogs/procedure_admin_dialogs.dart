import 'package:flutter/material.dart';
import '../../../../../core/i18n/app_i18n.dart';
import '../../../../workspace/presentation/widgets/searchable_dropdown_field.dart';
import '../../../data/models/procedure_models.dart';
import '../../../../../core/services/module_business_service.dart';
import '../../services/procedure_runtime_api.dart';
import '../../services/procedure_workspace_api.dart';
import '../../../utils/procedure_search_fields.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Hộp thoại chọn bước cần trả lại khi `authorization.returnTargetStepIds` có nhiều lựa chọn.
Future<String?> showProcedureReturnStepDialog({
  required BuildContext context,
  required ProcedureInstance instance,
  required List<String> targetStepIds,
}) async {
  final targetSteps = targetStepIds
      .map((id) => instance.steps.where((s) => s.id == id).firstOrNull)
      .whereType<ProcedureInstanceStep>()
      .toList()
    ..sort((a, b) => a.order.compareTo(b.order));

  if (targetSteps.isEmpty) return null;
  if (targetSteps.length == 1) return targetSteps.first.id;

  String selectedId = targetSteps.last.id;

  return showDialog<String>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setModalState) => AlertDialog(
        title: Text(
          'procedure.detail.return_step_title'.tr(),
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: WebPalette.warning600Xd97706),
        ),
        content: SizedBox(
          width: double.maxFinite,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'procedure.detail.return_step_subtitle'.tr(),
                style: const TextStyle(fontSize: 12.5, color: WebPalette.neutral600),
              ),
              const SizedBox(height: 10),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 260),
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: targetSteps.length,
                  itemBuilder: (_, index) {
                    final step = targetSteps[index];
                    final isSelected = selectedId == step.id;
                    return InkWell(
                      onTap: () => setModalState(() => selectedId = step.id),
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 6),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        decoration: BoxDecoration(
                          color: isSelected ? WebPalette.primary50 : WebPalette.neutral50,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: isSelected ? WebPalette.warning500 : WebPalette.neutral200,
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              isSelected ? LucideIcons.circleDot : LucideIcons.circle,
                              size: 18,
                              color: isSelected ? WebPalette.warning600Xd97706 : WebPalette.neutral400,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'procedure.detail.step_label'.tr(args: {'order': step.order, 'name': step.name}),
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                                  color: WebPalette.neutral900,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('common.close'.tr()),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: WebPalette.warning600Xd97706,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, selectedId),
            child: Text('procedure.action.return'.tr()),
          ),
        ],
      ),
    ),
  );
}

/// Hộp thoại "Đổi dự án / công việc" (đồng bộ 1:1 với Web `relinkProcedureWorkspace`).
Future<ProcedureInstance?> showProcedureRelinkDialog({
  required BuildContext context,
  required ProcedureInstance instance,
  required ModuleBusinessService service,
}) {
  return showDialog<ProcedureInstance?>(
    context: context,
    builder: (ctx) => _ProcedureRelinkDialog(instance: instance, service: service),
  );
}

class _ProcedureRelinkDialog extends StatefulWidget {
  final ProcedureInstance instance;
  final ModuleBusinessService service;

  const _ProcedureRelinkDialog({required this.instance, required this.service});

  @override
  State<_ProcedureRelinkDialog> createState() => _ProcedureRelinkDialogState();
}

class _ProcedureRelinkDialogState extends State<_ProcedureRelinkDialog> {
  List<ProcedureRelatedProject> _projects = [];
  List<ProcedureProjectWorkItemOption> _workItems = [];
  ProcedureRelatedProject? _selectedProject;
  String? _selectedParentId;
  bool _loadingProjects = true;
  bool _loadingWorkItems = false;
  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadProjects();
  }

  Future<void> _loadProjects() async {
    setState(() => _loadingProjects = true);
    try {
      final list = await ProcedureWorkspaceApi.loadRelatedProjects(widget.service.dio);
      if (!mounted) return;
      final currentPid = widget.instance.workspaceLink?.projectId ?? widget.instance.workspaceProjectId;
      final matched = currentPid != null
          ? list.where((p) => p.id == currentPid).firstOrNull
          : null;
      setState(() {
        _projects = list;
        _selectedProject = matched;
        _loadingProjects = false;
      });
      if (matched != null) {
        _loadWorkItems(matched.id);
      }
    } catch (_) {
      if (mounted) setState(() => _loadingProjects = false);
    }
  }

  Future<void> _loadWorkItems(String projectId) async {
    setState(() {
      _loadingWorkItems = true;
      _workItems = [];
      _selectedParentId = null;
    });
    try {
      final items = await ProcedureWorkspaceApi.loadProjectWorkItems(widget.service.dio, projectId);
      if (!mounted) return;
      setState(() {
        _workItems = items;
        _loadingWorkItems = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingWorkItems = false);
    }
  }

  Future<void> _submit() async {
    if (_selectedProject == null) {
      setState(() => _error = 'procedure.create.project_required_error'.tr());
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    final res = await ProcedureRuntimeApi.relinkWorkspace(
      widget.service.dio,
      instanceId: widget.instance.id,
      projectId: _selectedProject!.id,
      projectCode: _selectedProject!.code,
      parentId: _selectedParentId,
    );
    if (!mounted) return;
    setState(() => _submitting = false);
    if (res.isSuccess) {
      Navigator.pop(context, res.instance);
    } else {
      setState(() => _error = res.errorMessage ?? 'procedure.action.failed'.tr());
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        'procedure.detail.relink_title'.tr(),
        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
      ),
      content: SizedBox(
        width: double.maxFinite,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'procedure.create.related_project'.tr(),
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: WebPalette.neutral700),
            ),
            const SizedBox(height: 6),
            if (_loadingProjects)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
              )
            else
              SearchableDropdownField<ProcedureRelatedProject>(
                value: _selectedProject,
                items: _projects,
                itemLabel: (p) => '${p.code} · ${p.name}',
                searchFields: procedureProjectSearchFields,
                hintText: 'procedure.create.project_placeholder'.tr(),
                onChanged: (p) {
                  setState(() {
                    _selectedProject = p;
                    _error = null;
                  });
                  _loadWorkItems(p.id);
                },
              ),
            const SizedBox(height: 12),
            Text(
              'procedure.detail.relink_parent_work_item'.tr(),
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: WebPalette.neutral700),
            ),
            const SizedBox(height: 6),
            if (_loadingWorkItems)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: LinearProgressIndicator(minHeight: 2),
              )
            else
              SearchableDropdownField<String>(
                value: _selectedParentId,
                items: _workItems.map((w) => w.id).toList(),
                itemLabel: (id) {
                  final w = _workItems.where((x) => x.id == id).firstOrNull;
                  return w != null ? '${w.code.isNotEmpty ? '${w.code} · ' : ''}${w.title}' : id;
                },
                hintText: 'procedure.detail.relink_root_project'.tr(),
                onChanged: (id) => setState(() => _selectedParentId = id),
                onClear: () => setState(() => _selectedParentId = null),
              ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: WebPalette.danger50Xfef2f2,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: WebPalette.danger100Xfecaca),
                ),
                child: Text(_error!, style: const TextStyle(fontSize: 11.5, color: WebPalette.danger500)),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _submitting ? null : () => Navigator.pop(context),
          child: Text('common.close'.tr()),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: WebPalette.info500,
            foregroundColor: Colors.white,
          ),
          onPressed: _submitting ? null : _submit,
          child: _submitting
              ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              : Text('procedure.detail.relink_confirm'.tr()),
        ),
      ],
    );
  }
}

/// Hộp thoại "Huỷ hiệu lực" hồ sơ đã hoàn thành (đồng bộ 1:1 với Web `reverseProcedureInstance`).
Future<ProcedureInstance?> showProcedureReverseDialog({
  required BuildContext context,
  required ProcedureInstance instance,
  required ModuleBusinessService service,
}) {
  return showDialog<ProcedureInstance?>(
    context: context,
    builder: (ctx) => _ProcedureReverseDialog(instance: instance, service: service),
  );
}

class _ProcedureReverseDialog extends StatefulWidget {
  final ProcedureInstance instance;
  final ModuleBusinessService service;

  const _ProcedureReverseDialog({required this.instance, required this.service});

  @override
  State<_ProcedureReverseDialog> createState() => _ProcedureReverseDialogState();
}

class _ProcedureReverseDialogState extends State<_ProcedureReverseDialog> {
  final _reasonCtrl = TextEditingController();
  bool _createAdjustment = false;
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _reasonCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final reason = _reasonCtrl.text.trim();
    if (reason.isEmpty) {
      setState(() => _error = 'procedure.detail.reverse_reason_required'.tr());
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    final res = await ProcedureRuntimeApi.reverseInstance(
      widget.service.dio,
      instanceId: widget.instance.id,
      reason: reason,
      createAdjustment: _createAdjustment,
    );
    if (!mounted) return;
    setState(() => _submitting = false);
    if (res.isSuccess) {
      Navigator.pop(context, res.instance);
    } else {
      setState(() => _error = res.errorMessage ?? 'procedure.action.failed'.tr());
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        'procedure.detail.reverse_title'.tr(),
        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: WebPalette.danger500),
      ),
      content: SizedBox(
        width: double.maxFinite,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'procedure.detail.reverse_warning'.tr(),
              style: const TextStyle(fontSize: 12.5, color: WebPalette.neutral600),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _reasonCtrl,
              maxLines: 3,
              decoration: InputDecoration(
                hintText: 'procedure.detail.reverse_reason_hint'.tr(),
                hintStyle: const TextStyle(fontSize: 12, color: WebPalette.neutral400),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                contentPadding: const EdgeInsets.all(10),
              ),
            ),
            const SizedBox(height: 8),
            CheckboxListTile(
              value: _createAdjustment,
              dense: true,
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: Text(
                'procedure.detail.reverse_create_adjustment'.tr(),
                style: const TextStyle(fontSize: 12, color: WebPalette.neutral700),
              ),
              onChanged: _submitting ? null : (v) => setState(() => _createAdjustment = v == true),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: const TextStyle(fontSize: 11.5, color: WebPalette.danger500)),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _submitting ? null : () => Navigator.pop(context),
          child: Text('common.close'.tr()),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: WebPalette.danger500,
            foregroundColor: Colors.white,
          ),
          onPressed: _submitting ? null : _submit,
          child: _submitting
              ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              : Text('procedure.detail.reverse_confirm'.tr()),
        ),
      ],
    );
  }
}
