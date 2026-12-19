import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../../../../../core/i18n/app_i18n.dart';
import '../../../../../core/services/module_business_service.dart';
import '../../../../auth/presentation/providers/auth_provider.dart';
import '../../../data/models/procedure_models.dart';
import '../../../utils/procedure_wbs_logic.dart';
import '../../services/procedure_extras_api.dart';
import '../../services/procedure_runtime_api.dart';
import '../sheets/procedure_wbs_editor_sheet.dart';
import 'procedure_option_picker.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Phân rã công việc (WBS) của vai E trên điện thoại, như `SubtaskPanel` của web: nạp đầu việc từ thiết bị,
/// tự nhập / sửa (tên, trọng số, người nhận, vật tư, song song hay tuần tự), chọn thiết bị, hoàn tất / bỏ
/// đầu việc, đính kèm bằng chứng và tạo đơn vật tư gộp cho cả bước.
class ProcedureWbsSection extends StatefulWidget {
  final ProcedureInstance instance;
  final ProcedureInstanceStep step;
  final ModuleBusinessService service;
  final List<ProcedureAttachment> attachments;
  final bool busy;
  final ValueChanged<ProcedureInstance> onInstanceChanged;
  final void Function(String message, {bool isError}) onNotice;
  final Future<void> Function() onAttachmentsChanged;

  const ProcedureWbsSection({
    super.key,
    required this.instance,
    required this.step,
    required this.service,
    required this.attachments,
    required this.busy,
    required this.onInstanceChanged,
    required this.onNotice,
    required this.onAttachmentsChanged,
  });

  @override
  State<ProcedureWbsSection> createState() => _ProcedureWbsSectionState();
}

class _ProcedureWbsSectionState extends State<ProcedureWbsSection> {
  bool? _open;
  bool _working = false;
  String? _workingKey;
  bool _catalogsLoaded = false;
  List<ProcedureAssetOption> _assets = const [];
  List<ProcedureMaterialOption> _materials = const [];
  List<ProcedureAssigneeOption> _assignees = const [];
  List<ProcedureDefinition> _definitions = const [];

  ProcedureRaciAssignment? get _eAssignment => widget.step.assignments.where((a) => a.role == 'E').firstOrNull;

  List<ProcedureSubtaskItem> get _subtasks => widget.instance.subtasks
      .where((s) => s.stepInstanceId == null || s.stepInstanceId == widget.step.id)
      .toList()
    ..sort((a, b) => a.order.compareTo(b.order));

  bool get _canManage => widget.instance.authorization?.canManageSubtasks == true;

  Set<String> get _mine {
    final ids = widget.instance.authorization?.mySubtaskIds.toSet() ?? <String>{};
    final me = AuthProvider.instance?.userId ?? '';
    if (me.isNotEmpty) {
      for (final s in _subtasks) {
        if (s.assigneeId == me) ids.add(s.id);
      }
    }
    return ids;
  }

  bool get _isCurrent => widget.step.isCurrent;

  static String _n(double v) => v == v.truncateToDouble() ? v.toStringAsFixed(0) : v.toString();

  Future<void> _ensureCatalogs() async {
    if (_catalogsLoaded || !_canManage) return;
    _catalogsLoaded = true;
    final dio = widget.service.dio;
    final results = await Future.wait([
      ProcedureExtrasApi.loadAssetCatalog(dio),
      ProcedureExtrasApi.loadMaterialCatalog(dio),
      widget.service.getProcedureOrganizationContext(),
    ]);
    if (!mounted) return;
    final org = results[2] as Map<String, dynamic>?;
    final members = ((org?['members'] as List?) ?? const []).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    final units = ((org?['units'] as List?) ?? const []).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    final e = _eAssignment;
    setState(() {
      _assets = results[0] as List<ProcedureAssetOption>;
      _materials = results[1] as List<ProcedureMaterialOption>;
      _assignees = ProcedureWbsLogic.assigneeOptions(
        units: units,
        members: members,
        eSubjectType: e?.subjectType,
        eSubjectId: e?.subjectId,
        actorId: AuthProvider.instance?.userId,
      );
    });
  }

  Future<void> _run(String key, Future<ProcedureActionResult> Function() action, {String? success}) async {
    if (_working) return;
    setState(() {
      _working = true;
      _workingKey = key;
    });
    final res = await action();
    if (!mounted) return;
    setState(() {
      _working = false;
      _workingKey = null;
    });
    if (res.isSuccess) {
      widget.onInstanceChanged(res.instance!);
      if (success != null) widget.onNotice(success);
    } else {
      widget.onNotice(res.errorMessage ?? 'procedure.action.failed'.tr(), isError: true);
    }
  }

  Future<void> _seed() => _run(
        'subtasks',
        () => ProcedureExtrasApi.setSubtasks(widget.service.dio, instanceId: widget.instance.id),
        success: 'procedure.wbs.seeded'.tr(),
      );

  Future<void> _openEditor() async {
    await _ensureCatalogs();
    if (!mounted) return;
    final template = _eAssignment?.eTaskTemplate ?? const <Map<String, dynamic>>[];
    final result = await showProcedureWbsEditor(
      context,
      stepName: '${widget.step.name} (${'procedure.wbs.step_n'.tr(args: {'order': widget.step.order})})',
      initial: ProcedureWbsLogic.initialDraft(existing: _subtasks, template: template),
      initialMode: widget.step.subtaskExecutionMode,
      assignees: _assignees,
      materials: _materials,
    );
    if (result == null || !mounted) return;
    await _run(
      'subtasks',
      () => ProcedureExtrasApi.setSubtasks(
        widget.service.dio,
        instanceId: widget.instance.id,
        items: result.items,
        executionMode: result.executionMode,
      ),
      success: 'procedure.wbs.saved'.tr(),
    );
  }

  Future<void> _pickAsset() async {
    await _ensureCatalogs();
    if (!mounted) return;
    final result = await showProcedureOptionPicker<String>(
      context,
      title: 'procedure.wbs.pick_asset'.tr(),
      selected: widget.instance.assetCode,
      emptyText: 'procedure.wbs.no_assets'.tr(),
      options: [
        for (final a in _assets)
          ProcedureOption(
            value: a.code,
            label: '${a.name} (${a.code})',
            subtitle: a.taskCount > 0 ? 'procedure.wbs.asset_tasks'.tr(args: {'count': a.taskCount}) : null,
          ),
      ],
    );
    final code = result?.value;
    if (code == null || code == widget.instance.assetCode) return;
    await _run(
      'asset',
      () => ProcedureExtrasApi.setAsset(widget.service.dio, instanceId: widget.instance.id, assetCode: code),
      success: 'procedure.wbs.asset_set'.tr(),
    );
  }

  Future<void> _complete(ProcedureSubtaskItem item) => _run(
        'done:${item.id}',
        () => ProcedureRuntimeApi.completeSubtask(widget.service.dio, instanceId: widget.instance.id, subtaskId: item.id),
      );

  Future<void> _cancel(ProcedureSubtaskItem item) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('procedure.wbs.cancel_title'.tr()),
        content: Text('procedure.wbs.cancel_confirm'.tr(args: {'name': item.title})),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('common.cancel'.tr())),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text('procedure.wbs.cancel_do'.tr(), style: const TextStyle(color: WebPalette.danger500))),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await _run('cancel:${item.id}', () => ProcedureRuntimeApi.cancelSubtask(widget.service.dio, instanceId: widget.instance.id, subtaskId: item.id));
  }

  Future<void> _attach(ProcedureSubtaskItem item) async {
    if (_working) return;
    try {
      final file = await FilePicker.pickFile(type: FileType.any);
      if (file == null || !mounted) return;
      setState(() {
        _working = true;
        _workingKey = 'upload:${item.id}';
      });
      final bytes = await file.readAsBytes();
      final res = await ProcedureRuntimeApi.uploadAttachment(
        widget.service.dio,
        instanceId: widget.instance.id,
        fileName: file.name,
        contentType: ProcedureRuntimeApi.resolveContentType(file.name),
        bytes: bytes,
        subtaskId: item.id,
      );
      if (!mounted) return;
      setState(() {
        _working = false;
        _workingKey = null;
      });
      if (res.attachment != null) {
        await widget.onAttachmentsChanged();
        widget.onNotice('procedure.detail.upload_success'.tr(args: {'name': file.name}));
      } else {
        widget.onNotice(res.error ?? 'procedure.detail.upload_failed'.tr(), isError: true);
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _working = false;
          _workingKey = null;
        });
        widget.onNotice('procedure.detail.upload_failed'.tr(), isError: true);
      }
    }
  }

  Future<void> _order(List<ProcedureMaterialDemand> remaining) async {
    await _ensureCatalogs();
    if (_definitions.isEmpty) {
      try {
        final workspace = ModuleBusinessService.cachedProcedureWorkspace ?? await widget.service.getProcedureWorkspace();
        _definitions = workspace.definitions.where((d) => d.status == 'published').toList();
      } catch (_) {}
    }
    if (!mounted) return;
    final outcome = await showAppModalBottomSheet<_OrderChoice>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (_) => _MaterialOrderSheet(remaining: remaining, definitions: _definitions),
    );
    if (outcome == null || !mounted) return;
    setState(() {
      _working = true;
      _workingKey = 'materials';
    });
    final res = await ProcedureExtrasApi.requestMaterials(
      widget.service.dio,
      instanceId: widget.instance.id,
      materials: outcome.lines,
      issueDefinitionId: outcome.issueDefinitionId,
      purchaseDefinitionId: outcome.purchaseDefinitionId,
    );
    if (!mounted) return;
    setState(() {
      _working = false;
      _workingKey = null;
    });
    if (!res.isSuccess) {
      widget.onNotice(res.errorMessage ?? 'procedure.action.failed'.tr(), isError: true);
      return;
    }
    if (res.instance != null) widget.onInstanceChanged(res.instance!);
    widget.onNotice(res.openedCodes.isEmpty ? 'procedure.wbs.order_done'.tr() : 'procedure.wbs.order_opened'.tr(args: {'codes': res.openedCodes.join(', ')}));
  }

  @override
  Widget build(BuildContext context) {
    final subtasks = _subtasks;
    final template = _eAssignment?.eTaskTemplate ?? const <Map<String, dynamic>>[];
    final hasE = _eAssignment != null;
    final mine = _mine;
    // Như web `showWbs`: vai E có ở bước và người xem quản lý phân rã hoặc được giao đầu việc;
    // bước đã qua chỉ hiện khi còn đầu việc để xem lại.
    final visible = (hasE && _isCurrent && (_canManage || mine.isNotEmpty)) || subtasks.isNotEmpty;
    if (!visible) return const SizedBox.shrink();

    final sequential = widget.step.subtaskExecutionMode == 'sequential';
    final resolved = subtasks.where((s) => s.isCompleted || s.isCancelled).length;
    final doneWeight = subtasks.where((s) => s.isCompleted).fold<double>(0, (sum, s) => sum + s.weight);
    final canEdit = _canManage && hasE && _isCurrent;
    final assigneeOnly = mine.isNotEmpty && !_canManage;
    final open = _open ?? (assigneeOnly || subtasks.isNotEmpty);
    if (open && canEdit) _ensureCatalogs();

    final pooled = ProcedureWbsLogic.pooledDemand(subtasks, _materials);
    final remaining = ProcedureWbsLogic.remainingDemand(pooled, widget.instance.materialOrders, _materials);
    final shortLines = remaining.where((l) => l.short > 0).toList();

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10), border: Border.all(color: WebPalette.neutral300)),
      child: Column(
        children: [
          InkWell(
            onTap: () => setState(() => _open = !open),
            borderRadius: BorderRadius.circular(10),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              child: Row(
                children: [
                  Container(
                    width: 18,
                    height: 18,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: WebPalette.info100Xdbeafe, borderRadius: BorderRadius.circular(4)),
                    child: const Text('E', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: WebPalette.info600X1d4ed8)),
                  ),
                  const SizedBox(width: 8),
                  Expanded(child: Text('procedure.detail.wbs_title'.tr(), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: WebPalette.neutral900))),
                  if (subtasks.isNotEmpty)
                    Text(
                      '(${sequential ? '${'procedure.wbs.sequential_short'.tr()} · ' : ''}$resolved/${subtasks.length} · ${(doneWeight * 100).round() / 100}%)',
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: WebPalette.info500),
                    ),
                  const SizedBox(width: 4),
                  Icon(open ? LucideIcons.chevronUp : LucideIcons.chevronDown, size: 16, color: WebPalette.neutral500),
                ],
              ),
            ),
          ),
          if (open) ...[
            const Divider(height: 1, color: WebPalette.neutral200),
            Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (hasE)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Text(
                        template.isNotEmpty
                            ? 'procedure.wbs.asset_template'.tr(args: {'asset': _eAssignment?.eAssetCode ?? widget.instance.assetCode ?? '', 'count': template.length})
                            : 'procedure.wbs.no_template'.tr(),
                        style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral500),
                      ),
                    ),
                  if (canEdit) _buildAssetPicker(),
                  if (subtasks.isEmpty && template.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (var i = 0; i < template.length; i++)
                            Text('${i + 1}. ${ProcedureWbsLogic.templateLabel(template[i], i)}', style: const TextStyle(fontSize: 12, color: WebPalette.neutral700)),
                        ],
                      ),
                    ),
                  if (subtasks.isEmpty && template.isEmpty && !canEdit)
                    Text('procedure.detail.wbs_empty'.tr(), style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral400)),
                  for (final item in subtasks) _buildSubtask(item, sequential, subtasks, mine),
                  if (canEdit && pooled.isNotEmpty) _buildMaterialBox(pooled, remaining, shortLines, subtasks.length),
                  if (canEdit) _buildEditActions(subtasks, template),
                  if (!_canManage && mine.isEmpty && hasE)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text('procedure.wbs.only_owner'.tr(), style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral500)),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildAssetPicker() {
    final code = widget.instance.assetCode;
    final name = code == null ? null : _assets.where((a) => a.code == code).firstOrNull?.name;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('procedure.wbs.asset_label'.tr(), style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: WebPalette.neutral700)),
          const SizedBox(height: 4),
          OutlinedButton.icon(
            onPressed: _working ? null : _pickAsset,
            icon: _workingKey == 'asset' ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(LucideIcons.factory, size: 16),
            label: Text(
              code == null ? 'procedure.wbs.pick_asset'.tr() : (name == null ? code : '$name ($code)'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12.5),
            ),
          ),
          if (code != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text('procedure.wbs.asset_change_hint'.tr(), style: const TextStyle(fontSize: 11, color: WebPalette.neutral500)),
            ),
        ],
      ),
    );
  }

  ProcedureSubtaskItem? _blockerOf(ProcedureSubtaskItem item, List<ProcedureSubtaskItem> all) {
    final earlier = all.where((c) => c.order < item.order && !c.isCompleted && !c.isCancelled).toList()..sort((a, b) => a.order.compareTo(b.order));
    return earlier.firstOrNull;
  }

  Widget _buildSubtask(ProcedureSubtaskItem st, bool sequential, List<ProcedureSubtaskItem> all, Set<String> mine) {
    final pending = !st.isCompleted && !st.isCancelled;
    final isMine = mine.contains(st.id);
    final blocker = sequential && pending ? _blockerOf(st, all) : null;
    final canFinish = (_canManage || isMine) && pending && blocker == null && _isCurrent;
    final evidence = widget.attachments.where((a) => a.subtaskId == st.id).toList();
    final bg = st.isCompleted ? WebPalette.neutral100Xf0fdf4 : (st.isCancelled ? WebPalette.neutral50 : WebPalette.primary50);
    final border = st.isCompleted ? WebPalette.success100Xbbf7d0 : (st.isCancelled ? WebPalette.neutral200 : WebPalette.primary300Xfde68a);
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8), border: Border.all(color: border)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                st.isCompleted ? LucideIcons.circleCheck : (st.isCancelled ? LucideIcons.circleX : LucideIcons.circle),
                size: 16,
                color: st.isCompleted ? WebPalette.success500 : (st.isCancelled ? WebPalette.neutral400 : WebPalette.warning600Xd97706),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${sequential ? '#${st.order} ' : ''}${st.title}',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: st.isCancelled ? WebPalette.neutral400 : WebPalette.neutral900,
                    decoration: st.isCancelled ? TextDecoration.lineThrough : null,
                  ),
                ),
              ),
              Text('${(st.weight * 100).round() / 100}%', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: WebPalette.neutral600)),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(left: 24, top: 2),
            child: Text(
              [
                (st.assigneeName ?? '').isNotEmpty ? st.assigneeName! : (st.assigneeId != null ? 'procedure.wbs.assigned'.tr() : 'procedure.wbs.unassigned_none'.tr()),
                if (isMine) 'procedure.wbs.mine'.tr(),
                if (blocker != null) 'procedure.wbs.waiting_for'.tr(args: {'name': blocker.title}),
                if (evidence.isNotEmpty) 'procedure.wbs.docs'.tr(args: {'count': evidence.length}),
              ].join(' · '),
              style: const TextStyle(fontSize: 10.5, color: WebPalette.neutral500),
            ),
          ),
          if (st.materials.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(left: 24, top: 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final line in st.materials) _materialLine(line),
                ],
              ),
            ),
          for (final file in evidence)
            Padding(
              padding: const EdgeInsets.only(left: 24, top: 4),
              child: InkWell(
                onTap: () => ProcedureRuntimeApi.openAttachmentPreview(context, widget.service.dio, instanceId: widget.instance.id, attachment: file),
                child: Row(
                  children: [
                    const Icon(LucideIcons.paperclip, size: 14, color: WebPalette.info500),
                    const SizedBox(width: 4),
                    Expanded(child: Text(file.fileName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, color: WebPalette.info500))),
                  ],
                ),
              ),
            ),
          if (canFinish)
            Padding(
              padding: const EdgeInsets.only(left: 18, top: 4),
              child: Wrap(
                spacing: 6,
                children: [
                  TextButton.icon(
                    onPressed: _working || widget.busy ? null : () => _attach(st),
                    icon: _workingKey == 'upload:${st.id}' ? const SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(LucideIcons.paperclip, size: 15),
                    label: Text('procedure.wbs.attach'.tr(), style: const TextStyle(fontSize: 12)),
                  ),
                  TextButton.icon(
                    onPressed: _working || widget.busy ? null : () => _complete(st),
                    icon: const Icon(LucideIcons.circleCheck, size: 15, color: WebPalette.success500),
                    label: Text('procedure.wbs.done'.tr(), style: const TextStyle(fontSize: 12, color: WebPalette.success500)),
                  ),
                  if (_canManage)
                    TextButton.icon(
                      onPressed: _working || widget.busy ? null : () => _cancel(st),
                      icon: const Icon(LucideIcons.x, size: 15, color: WebPalette.neutral400),
                      label: Text('procedure.wbs.skip'.tr(), style: const TextStyle(fontSize: 12, color: WebPalette.neutral500)),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _materialLine(ProcedureStepMaterial line) {
    final stock = _materials.where((c) => c.code == line.materialCode).firstOrNull;
    final short = stock?.available != null && stock!.available! < line.quantity;
    final need = _n(line.quantity);
    return Text(
      '${line.displayName}: ${'procedure.wbs.need'.tr(args: {'qty': need, 'unit': line.unit ?? ''})}'
      '${stock?.available != null ? ' · ${'procedure.wbs.stock_short'.tr(args: {'qty': _n(stock!.available!)})}' : ''}',
      style: TextStyle(fontSize: 11, color: short ? WebPalette.danger500 : WebPalette.neutral500, fontWeight: short ? FontWeight.w700 : FontWeight.normal),
    );
  }

  Widget _buildMaterialBox(List<ProcedureMaterialDemand> pooled, List<ProcedureMaterialDemand> remaining, List<ProcedureMaterialDemand> shortLines, int subtaskCount) {
    final orders = widget.instance.materialOrders;
    return Container(
      margin: const EdgeInsets.only(top: 6, bottom: 4),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(color: WebPalette.neutral50, borderRadius: BorderRadius.circular(8), border: Border.all(color: WebPalette.neutral200)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'procedure.wbs.pooled_title'.tr(args: {'codes': pooled.length, 'tasks': subtaskCount}),
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: WebPalette.neutral900),
          ),
          const SizedBox(height: 4),
          for (final line in pooled)
            Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: Text(
                '${line.displayName}: ${_n(line.quantity)} ${line.unit ?? ''}'
                '${line.available == null ? ' · ${'procedure.wbs.stock_unknown'.tr()}' : (line.short > 0 ? ' · ${'procedure.wbs.stock_short_lack'.tr(args: {'stock': _n(line.available!), 'lack': _n(line.short)})}' : ' · ${'procedure.wbs.stock_short'.tr(args: {'qty': _n(line.available!)})}')}',
                style: TextStyle(fontSize: 11.5, color: line.short > 0 ? WebPalette.danger500 : WebPalette.neutral600, fontWeight: line.short > 0 ? FontWeight.w700 : FontWeight.normal),
              ),
            ),
          const SizedBox(height: 6),
          if (remaining.isEmpty)
            Text('procedure.wbs.order_all_done'.tr(), style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral500))
          else
            ElevatedButton.icon(
              onPressed: _working ? null : () => _order(remaining),
              icon: _workingKey == 'materials' ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Icon(LucideIcons.shoppingCart, size: 16),
              label: Text(
                orders.isNotEmpty
                    ? 'procedure.wbs.order_more'.tr()
                    : (shortLines.isNotEmpty
                        ? 'procedure.wbs.order_mixed'.tr(args: {'enough': remaining.length - shortLines.length, 'short': shortLines.length})
                        : 'procedure.wbs.order_issue'.tr()),
                style: const TextStyle(fontSize: 12.5),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildEditActions(List<ProcedureSubtaskItem> subtasks, List<Map<String, dynamic>> template) {
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          if (subtasks.isEmpty && template.isNotEmpty)
            ElevatedButton(
              onPressed: _working ? null : _seed,
              child: Text('procedure.wbs.seed'.tr(args: {'count': template.length}), style: const TextStyle(fontSize: 12.5)),
            ),
          OutlinedButton.icon(
            onPressed: _working ? null : _openEditor,
            icon: _workingKey == 'subtasks' ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(LucideIcons.pencil, size: 16),
            label: Text(subtasks.isEmpty ? 'procedure.wbs.manual'.tr() : 'procedure.wbs.edit'.tr(), style: const TextStyle(fontSize: 12.5)),
          ),
        ],
      ),
    );
  }
}

class _OrderChoice {
  final List<({String materialCode, double quantity})> lines;
  final String? issueDefinitionId;
  final String? purchaseDefinitionId;

  const _OrderChoice({required this.lines, this.issueDefinitionId, this.purchaseDefinitionId});
}

/// Xác nhận tạo đơn vật tư cho phần còn lại: sửa số lượng, chọn quy trình mượn/xuất và (khi thiếu hàng) mua sắm.
class _MaterialOrderSheet extends StatefulWidget {
  final List<ProcedureMaterialDemand> remaining;
  final List<ProcedureDefinition> definitions;

  const _MaterialOrderSheet({required this.remaining, required this.definitions});

  @override
  State<_MaterialOrderSheet> createState() => _MaterialOrderSheetState();
}

class _MaterialOrderSheetState extends State<_MaterialOrderSheet> {
  late final Map<String, TextEditingController> _qty = {
    for (final l in widget.remaining) l.materialCode: TextEditingController(text: _fmt(l.quantity)),
  };
  String? _issueId;
  String? _purchaseId;

  static String _fmt(double v) => v == v.truncateToDouble() ? v.toStringAsFixed(0) : v.toString();

  @override
  void dispose() {
    for (final c in _qty.values) {
      c.dispose();
    }
    super.dispose();
  }

  bool get _anyShort => widget.remaining.any((l) => l.short > 0);

  Future<void> _pickDefinition(bool issue) async {
    final result = await showProcedureOptionPicker<String>(
      context,
      title: issue ? 'procedure.wbs.order_issue_def'.tr() : 'procedure.wbs.order_purchase_def'.tr(),
      selected: issue ? _issueId : _purchaseId,
      options: [for (final d in widget.definitions) ProcedureOption(value: d.id, label: d.name)],
      emptyText: 'procedure.wbs.order_no_defs'.tr(),
    );
    final id = result?.value;
    if (id == null) return;
    setState(() => issue ? _issueId = id : _purchaseId = id);
  }

  String _defName(String? id) => id == null ? 'procedure.wbs.order_pick_def'.tr() : (widget.definitions.where((d) => d.id == id).firstOrNull?.name ?? id);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 14, 16, 14 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('procedure.wbs.order_title'.tr(), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            for (final line in widget.remaining)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    Expanded(child: Text(line.displayName, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600))),
                    SizedBox(
                      width: 90,
                      child: TextField(
                        controller: _qty[line.materialCode],
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: InputDecoration(isDense: true, border: const OutlineInputBorder(), suffixText: line.unit ?? ''),
                      ),
                    ),
                  ],
                ),
              ),
            Text(
              _anyShort ? 'procedure.wbs.order_hint_two'.tr() : 'procedure.wbs.order_hint_one'.tr(),
              style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral500),
            ),
            const SizedBox(height: 8),
            Text('procedure.wbs.order_issue_def'.tr(), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
            OutlinedButton(onPressed: () => _pickDefinition(true), child: Align(alignment: Alignment.centerLeft, child: Text(_defName(_issueId), maxLines: 1, overflow: TextOverflow.ellipsis))),
            if (_anyShort) ...[
              const SizedBox(height: 8),
              Text('procedure.wbs.order_purchase_def'.tr(), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
              OutlinedButton(onPressed: () => _pickDefinition(false), child: Align(alignment: Alignment.centerLeft, child: Text(_defName(_purchaseId), maxLines: 1, overflow: TextOverflow.ellipsis))),
            ],
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(onPressed: () => Navigator.pop(context), child: Text('common.cancel'.tr())),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: () {
                    final lines = <({String materialCode, double quantity})>[
                      for (final l in widget.remaining)
                        (materialCode: l.materialCode, quantity: double.tryParse(_qty[l.materialCode]!.text.trim().replaceAll(',', '.')) ?? 0),
                    ].where((l) => l.quantity > 0).toList();
                    if (lines.isEmpty) return;
                    Navigator.pop(context, _OrderChoice(lines: lines, issueDefinitionId: _issueId, purchaseDefinitionId: _purchaseId));
                  },
                  child: Text('procedure.wbs.order_confirm'.tr()),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
