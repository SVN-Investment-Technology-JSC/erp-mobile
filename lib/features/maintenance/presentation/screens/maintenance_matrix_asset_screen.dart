import 'package:flutter/material.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../../../core/theme/colors.dart';
import '../../data/services/maintenance_incident_api.dart';
import '../../data/services/maintenance_occurrence_api.dart';
import '../../domain/maintenance_occurrence.dart';
import '../../domain/maintenance_plan.dart';
import '../widgets/dialogs/maintenance_occurrence_dialogs.dart' show pickMaintenanceAssignee;
import '../widgets/maintenance_matrix_controller.dart';
import '../widgets/maintenance_ui.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Các thao tác của một thiết bị trên ma trận mà màn chi tiết nhờ danh sách thực hiện (để nạp lại đúng một chỗ).
class MatrixAssetActions {
  final Future<void> Function(List<MaintMatrixRow> rows) save;
  final Future<void> Function(MaintMatrixRow row) runNow;
  final Future<bool> Function(MaintMatrixRow row) remove;
  final void Function(String assetCode) openHistory;
  final void Function(MaintMatrixRow row, String frequency) changeStart;
  final void Function(MaintOccurrence occurrence) openOccurrence;

  const MatrixAssetActions({
    required this.save,
    required this.runNow,
    required this.remove,
    required this.openHistory,
    required this.changeStart,
    required this.openOccurrence,
  });
}

/// Chi tiết một thiết bị trên ma trận (web `MatrixAssetDrawer` cộng các ô sửa của hàng): chu kỳ đang bật, ưu tiên,
/// người phụ trách, quy trình, Bảo trì ngay, gỡ khỏi ma trận, đầu việc khai báo trong Kho, phiếu gần đây.
class MaintenanceMatrixAssetScreen extends StatefulWidget {
  final MatrixDraftController controller;
  final MaintMatrixRow? Function() rowOf;
  final String assetCode;
  final String? unitName;
  final List<MaintFrequency> frequencies;
  final List<MaintProcedureEntry> procedureCatalog;
  final List<MaintenanceMember> members;
  final bool canManage;
  final bool canDelete;
  final MatrixAssetActions actions;

  const MaintenanceMatrixAssetScreen({
    super.key,
    required this.controller,
    required this.rowOf,
    required this.assetCode,
    required this.unitName,
    required this.frequencies,
    required this.procedureCatalog,
    required this.members,
    required this.canManage,
    required this.canDelete,
    required this.actions,
  });

  @override
  State<MaintenanceMatrixAssetScreen> createState() => _MaintenanceMatrixAssetScreenState();
}

class _MaintenanceMatrixAssetScreenState extends State<MaintenanceMatrixAssetScreen> {
  final _api = MaintenanceOccurrenceApi.instance;
  bool _busy = false;
  List<Map<String, dynamic>>? _tasks;
  bool _tasksFailed = false;
  MaintHistoryPage? _history;
  bool _historyFailed = false;

  @override
  void initState() {
    super.initState();
    _loadSide();
  }

  Future<void> _loadSide() async {
    _api.assetTasks(widget.assetCode).then((v) {
      if (mounted) setState(() => _tasks = v);
    }).catchError((_) {
      if (mounted) setState(() => _tasksFailed = true);
    });
    _api.history(MaintHistoryFilter(assetCode: widget.assetCode, limit: 10)).then((v) {
      if (mounted) setState(() => _history = v);
    }).catchError((_) {
      if (mounted) setState(() => _historyFailed = true);
    });
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickAssignee(MaintMatrixRow row, MaintDraft draft) async {
    final picked = await pickMaintenanceAssignee(context, members: widget.members, currentId: draft.assigneeId.isEmpty ? null : draft.assigneeId);
    if (picked != null) widget.controller.mutate(row, (d) => d.copyWith(assigneeId: picked.userId));
  }

  Future<void> _pickProcedure(MaintMatrixRow row, MaintDraft draft) async {
    final picked = await showMaintenanceOptionPicker(
      context,
      title: 'maintenance.plan.mx_f_procedure'.tr(),
      options: [for (final p in publishedProcedures(widget.procedureCatalog)) MaintOption(p.definitionId, p.label)],
      currentValue: draft.procedureDefinitionId,
      clearLabel: 'maintenance.plan.mx_procedure_none'.tr(),
    );
    if (picked != null) widget.controller.mutate(row, (d) => d.copyWith(procedureDefinitionId: picked.value));
  }

  Future<void> _remove(MaintMatrixRow row) async {
    final ok = await widget.actions.remove(row);
    if (ok && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final row = widget.rowOf();
        if (row == null) {
          return Scaffold(
            appBar: AppBar(title: Text(widget.assetCode)),
            body: Center(child: Text('maintenance.plan.mx_gone'.tr())),
          );
        }
        final ctrl = widget.controller;
        final draft = ctrl.draftOf(row);
        final dirty = ctrl.isDirty(row);
        final lookup = makeFrequencyLookup(widget.frequencies);
        final editable = widget.canManage && !_busy;
        final procUsable = isProcedureUsable(draft.procedureDefinitionId, widget.procedureCatalog);
        final procEntry = procUsable ? widget.procedureCatalog.firstWhere((p) => p.definitionId == draft.procedureDefinitionId) : null;
        final assignee = widget.members.where((m) => m.userId == draft.assigneeId).firstOrNull?.displayName ??
            (draft.assigneeId == (row.assigneeId ?? '') ? row.assigneeName : null);
        final paused = matrixPausedReasonText(row.pausedReason);
        final active = [
          for (final f in selectableFrequencies(widget.frequencies).followedBy([
            for (final c in row.cells.keys)
              if (!widget.frequencies.any((o) => o.code == c)) MaintFrequency(code: c, label: lookup(c).label, intervalUnit: lookup(c).unit ?? 'month', intervalCount: lookup(c).count ?? 1, sortOrder: 99),
          ]))
            if (row.cells.containsKey(f.code)) f,
        ];

        return Scaffold(
          backgroundColor: WebPalette.neutral50,
          appBar: AppBar(
            backgroundColor: AppColors.slate900,
            foregroundColor: Colors.white,
            elevation: 0,
            title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(row.asset.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              Text([row.asset.code, if (widget.unitName != null) widget.unitName!].join(' · '),
                  style: const TextStyle(fontSize: 11, color: AppColors.slate400)),
            ]),
          ),
          body: ListView(padding: const EdgeInsets.all(16), children: [
            if (paused != null)
              Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: WebPalette.primary50, borderRadius: BorderRadius.circular(10), border: Border.all(color: WebPalette.primary300Xfde68a)),
                child: Text(maintTx(paused), style: const TextStyle(fontSize: 12.5, color: WebPalette.warning800X92400e)),
              ),
            MaintCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _title('maintenance.plan.mx_active_title'.tr()),
                const SizedBox(height: 4),
                Text('maintenance.plan.mx_active_hint'.tr(), style: const TextStyle(fontSize: 11.5, color: AppColors.slate500, height: 1.35)),
                const SizedBox(height: 8),
                if (active.isEmpty)
                  Text('maintenance.plan.mx_active_empty'.tr(), style: const TextStyle(fontSize: 13, color: AppColors.slate500))
                else
                  for (final f in active)
                    _activeRow(f, row.cells[f.code]!, lookup(f.code)),
              ]),
            ),
            MaintCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _title('maintenance.plan.mx_setup_title'.tr()),
                const SizedBox(height: 10),
                Text('maintenance.plan.mx_f_frequencies'.tr(), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.slate700)),
                const SizedBox(height: 6),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final f in selectableFrequencies(widget.frequencies))
                    FilterChip(
                      label: Text(f.label, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: draft.frequencies.contains(f.code) ? maintBlue : AppColors.slate600)),
                      selected: draft.frequencies.contains(f.code),
                      selectedColor: WebPalette.info100Xdbeafe,
                      checkmarkColor: maintBlue,
                      onSelected: editable ? (_) => ctrl.mutate(row, (d) => d.toggle(f.code, todayLocalISO())) : null,
                    ),
                ]),
                for (final f in draft.frequencies.where((c) => draft.startDates.containsKey(c) && !row.cells.containsKey(c)))
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: InkWell(
                      onTap: editable ? () => widget.actions.changeStart(row, f) : null,
                      child: Row(children: [
                        const Icon(LucideIcons.calendar, size: 16, color: AppColors.slate500),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            '${lookup(f).label}: ${'maintenance.plan.mx_first_due'.tr()} ${_dmy(draft.startDates[f]!)}',
                            style: const TextStyle(fontSize: 12.5, color: AppColors.slate700),
                          ),
                        ),
                        if (editable) const Icon(LucideIcons.calendarCog, size: 18, color: maintBlue),
                      ]),
                    ),
                  ),
                const SizedBox(height: 14),
                Text('maintenance.plan.f_priority'.tr(), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.slate700)),
                const SizedBox(height: 6),
                Wrap(spacing: 6, children: [
                  for (final p in const ['High', 'Normal', 'Low'])
                    ChoiceChip(
                      label: Text(maintPriorityLabel(p),
                          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: p == draft.priority ? Colors.white : AppColors.slate700)),
                      selected: p == draft.priority,
                      selectedColor: maintPriorityColor(p),
                      showCheckmark: false,
                      onSelected: editable ? (_) => ctrl.mutate(row, (d) => d.copyWith(priority: p)) : null,
                    ),
                ]),
                const SizedBox(height: 14),
                MaintPickerField(
                  label: 'maintenance.plan.f_assignee'.tr(),
                  value: assignee,
                  placeholder: 'maintenance.plan.assignee_none'.tr(),
                  enabled: editable && widget.members.isNotEmpty,
                  onTap: () => _pickAssignee(row, draft),
                ),
                const SizedBox(height: 14),
                MaintPickerField(
                  label: 'maintenance.plan.mx_f_procedure'.tr(),
                  value: procEntry?.label,
                  placeholder: draft.procedureDefinitionId.isNotEmpty && !procUsable
                      ? 'maintenance.plan.procedure_repick'.tr()
                      : 'maintenance.plan.mx_procedure_none'.tr(),
                  error: draft.procedureDefinitionId.isNotEmpty && !procUsable ? 'maintenance.plan.mx_procedure_old'.tr() : null,
                  enabled: editable,
                  onTap: () => _pickProcedure(row, draft),
                ),
                if (widget.canManage) ...[
                  const SizedBox(height: 14),
                  Row(children: [
                    if (dirty)
                      Expanded(
                        child: OutlinedButton(
                          onPressed: _busy ? null : () => ctrl.discard([row]),
                          child: Text('maintenance.plan.mx_discard'.tr()),
                        ),
                      ),
                    if (dirty) const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: FilledButton(
                        style: FilledButton.styleFrom(backgroundColor: maintBlue, foregroundColor: Colors.white),
                        onPressed: (!dirty || _busy) ? null : () => _run(() => widget.actions.save([row])),
                        child: Text(dirty ? 'maintenance.plan.mx_save_one'.tr() : 'maintenance.plan.mx_no_change'.tr()),
                      ),
                    ),
                  ]),
                ],
              ]),
            ),
            if (widget.canManage)
              MaintCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  _title('maintenance.plan.mx_actions_title'.tr()),
                  const SizedBox(height: 8),
                  Row(children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _busy ? null : () => _run(() => widget.actions.runNow(row)),
                        icon: const Icon(LucideIcons.circlePlay, size: 18),
                        label: Text('maintenance.plan.act_run'.tr()),
                      ),
                    ),
                    if (widget.canDelete) ...[
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(foregroundColor: maintRed),
                          onPressed: _busy ? null : () => _remove(row),
                          icon: const Icon(LucideIcons.trash2, size: 18),
                          label: Text('maintenance.plan.mx_remove'.tr()),
                        ),
                      ),
                    ],
                  ]),
                  if (dirty)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text('maintenance.plan.mx_run_unsaved'.tr(), style: const TextStyle(fontSize: 11.5, color: maintAmber)),
                    ),
                ]),
              ),
            MaintCard(child: _tasksSection(row)),
            MaintCard(child: _historySection()),
          ]),
        );
      },
    );
  }

  Widget _title(String t) => Text(t, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: WebPalette.neutral900));

  String _dmy(String iso) => iso.length >= 10 ? '${iso.substring(8, 10)}/${iso.substring(5, 7)}/${iso.substring(0, 4)}' : iso;

  Widget _activeRow(MaintFrequency f, MaintMatrixCell cell, MaintFrequencyInfo info) {
    final due = cell.nextDueAt == null ? null : DateTime.tryParse(cell.nextDueAt!)?.toLocal();
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(color: AppColors.slate100, borderRadius: BorderRadius.circular(8)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(info.cycle == null ? f.label : '${f.label} · ${maintTx(info.cycle!)}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
        if (due != null)
          Text('maintenance.plan.mx_next_due'.tr(args: {'date': formatMaintenanceDate(due.toIso8601String(), withTime: false)}),
              style: const TextStyle(fontSize: 12, color: AppColors.slate600)),
        if (cell.status != 'active')
          Text('maintenance.plan.status_paused'.tr(), style: const TextStyle(fontSize: 11.5, color: maintAmber)),
      ]),
    );
  }

  Widget _tasksSection(MaintMatrixRow row) {
    final tasks = _tasks;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _title(tasks == null ? 'maintenance.plan.mx_tasks_title'.tr() : 'maintenance.plan.mx_tasks_title_n'.tr(args: {'n': tasks.length})),
      const SizedBox(height: 8),
      if (_tasksFailed)
        Text('maintenance.plan.mx_tasks_fail'.tr(), style: const TextStyle(fontSize: 12.5, color: maintRed))
      else if (tasks == null)
        const Padding(padding: EdgeInsets.all(8), child: Center(child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))))
      else if (tasks.isEmpty)
        Text('maintenance.plan.mx_tasks_empty'.tr(), style: const TextStyle(fontSize: 12.5, color: AppColors.slate500))
      else ...[
        for (var i = 0; i < tasks.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox(width: 24, child: Text('${i + 1}.', style: const TextStyle(fontSize: 12.5, color: AppColors.slate500))),
              Expanded(child: Text(_taskLabel(tasks[i], i), style: const TextStyle(fontSize: 13, color: WebPalette.neutral800))),
              if (tasks[i]['durationMinutes'] is num && (tasks[i]['durationMinutes'] as num) > 0)
                Text('maintenance.plan.mx_minutes'.tr(args: {'n': (tasks[i]['durationMinutes'] as num).toInt()}),
                    style: const TextStyle(fontSize: 11.5, color: AppColors.slate500)),
            ]),
          ),
        const SizedBox(height: 2),
        Text('maintenance.plan.mx_tasks_note'.tr(), style: const TextStyle(fontSize: 11.5, color: AppColors.slate500)),
      ],
    ]);
  }

  /// Đầu việc từ Kho không có kiểu chặt, nên chấp nhận vài cách đặt tên (web `taskLabel`).
  String _taskLabel(Map<String, dynamic> e, int i) {
    for (final k in const ['name', 'title', 'step', 'label']) {
      final v = e[k];
      if (v is String && v.trim().isNotEmpty) return v.trim();
    }
    return 'maintenance.plan.mx_task_n'.tr(args: {'n': i + 1});
  }

  Widget _historySection() {
    final page = _history;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(child: _title('maintenance.plan.mx_recent_title'.tr())),
        TextButton(onPressed: () => widget.actions.openHistory(widget.assetCode), child: Text('maintenance.plan.mx_all_history'.tr())),
      ]),
      if (_historyFailed)
        Text('maintenance.plan.mx_recent_fail'.tr(), style: const TextStyle(fontSize: 12.5, color: maintRed))
      else if (page == null)
        const Padding(padding: EdgeInsets.all(8), child: Center(child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))))
      else if (page.items.isEmpty)
        Text('maintenance.plan.mx_recent_empty'.tr(), style: const TextStyle(fontSize: 12.5, color: AppColors.slate500))
      else
        for (final item in page.items)
          Builder(builder: (context) {
            final o = MaintOccurrence.fromJson(item);
            final when = o.completedAt != null
                ? 'maintenance.plan.mx_done_on'.tr(args: {'date': formatMaintenanceDate(o.completedAt, withTime: false)})
                : 'maintenance.plan.mx_due_on'.tr(args: {'date': formatMaintenanceDate(o.dueAt, withTime: false)});
            return InkWell(
              onTap: () => widget.actions.openOccurrence(o),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(o.title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                      Text(when, style: const TextStyle(fontSize: 11.5, color: AppColors.slate500)),
                    ]),
                  ),
                  MaintPill(
                    const {'planned', 'in_progress', 'dispatch_pending', 'generated', 'completed', 'failed', 'blocked'}.contains(o.status)
                        ? 'maintenance.occ.status_${o.status}'.tr()
                        : o.status,
                    o.status == 'completed' ? maintGreen : (o.status == 'failed' || o.status == 'blocked' ? maintRed : maintBlue),
                  ),
                ]),
              ),
            );
          }),
    ]);
  }
}
