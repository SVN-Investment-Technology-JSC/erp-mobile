import 'package:flutter/material.dart';

import '../../../../../core/i18n/app_i18n.dart';
import '../../../../../core/theme/colors.dart';
import '../../../../../core/utils/app_toast.dart';
import '../../../data/services/maintenance_incident_api.dart';
import '../../../data/services/maintenance_occurrence_api.dart';
import '../../../domain/maintenance_occurrence.dart';
import '../../../domain/maintenance_plan.dart';
import '../../screens/maintenance_matrix_asset_screen.dart';
import '../maintenance_matrix_controller.dart';
import '../maintenance_ui.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Ma trận bảo trì (web `MaintenanceMatrixBoard`) gọn cho điện thoại: mỗi thiết bị một thẻ, chạm ô chu kỳ để bật hoặc
/// tắt (bản nháp), "Lưu thay đổi" ghi một lần; chạm thẻ mở chi tiết thiết bị (ưu tiên, người phụ trách, quy trình,
/// Bảo trì ngay, gỡ khỏi ma trận, đầu việc trong Kho, phiếu gần đây). Không có nhập/xuất Excel và gán lịch hàng loạt.
class MaintenanceMatrixTabView extends StatefulWidget {
  final MaintMatrix? matrix;
  final List<MaintFrequency> frequencies;
  final List<MaintenanceMember> members;
  final Map<String, String> unitNames;
  final bool canManage;
  final bool canDelete;
  final Future<void> Function() onRefresh;

  /// Mở lịch sử bảo trì của riêng một thiết bị.
  final void Function(String assetCode) onOpenAssetHistory;
  final void Function(MaintOccurrence occurrence) onOpenOccurrence;

  const MaintenanceMatrixTabView({
    super.key,
    required this.matrix,
    required this.frequencies,
    required this.members,
    required this.unitNames,
    required this.canManage,
    required this.canDelete,
    required this.onRefresh,
    required this.onOpenAssetHistory,
    required this.onOpenOccurrence,
  });

  @override
  State<MaintenanceMatrixTabView> createState() => _MaintenanceMatrixTabViewState();
}

class _MaintenanceMatrixTabViewState extends State<MaintenanceMatrixTabView> {
  static const _pageStep = 20;

  final _api = MaintenanceOccurrenceApi.instance;
  final _ctrl = MatrixDraftController();
  String _query = '';
  String _status = 'all';
  String _priority = 'all';
  String _unit = 'all';
  int _shown = _pageStep;
  bool _busy = false;

  List<MaintMatrixRow> get _rows => widget.matrix?.rows ?? const [];

  @override
  void initState() {
    super.initState();
    _ctrl.sync(_rows);
  }

  @override
  void didUpdateWidget(covariant MaintenanceMatrixTabView old) {
    super.didUpdateWidget(old);
    if (old.matrix != widget.matrix) {
      _ctrl.sync(_rows);
      // Màn chi tiết thiết bị (route khác) cũng nghe bản nháp: báo sau khung hình, không báo giữa lúc dựng.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _ctrl.touch();
      });
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  String _err(Object e, String fallbackKey) => e is MaintApiException && (e.message ?? '').isNotEmpty ? e.message! : fallbackKey.tr();

  Future<void> _refresh() async {
    try {
      await widget.onRefresh();
    } catch (_) {}
  }

  /// Lưu các thiết bị đã sửa; không lưu lịch gắn quy trình đã ngừng dùng (sinh phiếu ra là lỗi ngay).
  Future<void> _save(List<MaintMatrixRow> rows) async {
    if (rows.isEmpty || _busy) return;
    for (final row in rows) {
      final d = _ctrl.draftOf(row);
      if (d.frequencies.isEmpty) continue;
      final problem = describeProcedureChoice(d.procedureDefinitionId.isEmpty ? null : d.procedureDefinitionId, widget.matrix?.procedureCatalog ?? const []);
      if (problem != null) {
        AppToast.error(context, '${row.asset.name.isEmpty ? row.asset.code : row.asset.name}: ${maintTx(problem)}');
        return;
      }
    }
    setState(() => _busy = true);
    try {
      final entries = [
        for (final row in rows)
          buildMatrixEntry(
            row.asset.code,
            _ctrl.draftOf(row),
            assigneeName: widget.members.where((m) => m.userId == _ctrl.draftOf(row).assigneeId).firstOrNull?.displayName,
          ),
      ];
      final r = await _api.saveMatrix(entries);
      if (!mounted) return;
      if (r.created + r.reactivated + r.paused + r.updated == 0) {
        AppToast.success(context, 'maintenance.plan.mx_saved_none'.tr());
      } else {
        AppToast.success(context, 'maintenance.plan.mx_saved'.tr(args: {'n': rows.length}));
      }
    } catch (e) {
      if (mounted) AppToast.error(context, _err(e, 'maintenance.plan.mx_err_save'));
    }
    await _refresh();
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _runNow(MaintMatrixRow row) async {
    final ok = await confirmMaintenance(
      context,
      title: 'maintenance.plan.mx_run_title'.tr(args: {'asset': row.asset.name}),
      message: 'maintenance.plan.mx_run_desc'.tr(),
      confirmLabel: 'maintenance.plan.act_run'.tr(),
    );
    if (!ok || !mounted) return;
    try {
      final n = await _api.runNow(row.asset.code);
      if (!mounted) return;
      if (n > 0) {
        AppToast.success(context, 'maintenance.plan.run_ok'.tr(args: {'n': n}));
      } else {
        AppToast.error(context, 'maintenance.plan.run_none'.tr());
      }
    } catch (e) {
      if (mounted) AppToast.error(context, _err(e, 'maintenance.plan.err_run'));
    }
    await _refresh();
  }

  Future<bool> _remove(MaintMatrixRow row) async {
    final ok = await confirmMaintenance(
      context,
      title: 'maintenance.plan.mx_remove_title'.tr(args: {'asset': row.asset.name}),
      message: 'maintenance.plan.mx_remove_desc'.tr(),
      confirmLabel: 'maintenance.plan.mx_remove_confirm'.tr(),
      danger: true,
    );
    if (!ok || !mounted) return false;
    try {
      await _api.removeFromMatrix(row.asset.code);
      if (mounted) AppToast.success(context, 'maintenance.plan.mx_removed'.tr());
      await _refresh();
      return true;
    } catch (e) {
      if (mounted) AppToast.error(context, _err(e, 'maintenance.plan.mx_err_remove'));
      return false;
    }
  }

  Future<void> _changeStart(MaintMatrixRow row, String frequency) async {
    final current = _ctrl.draftOf(row).startDates[frequency];
    final d = await showDatePicker(
      context: context,
      initialDate: isValidDayISO(current) ? DateTime.parse(current!) : DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
      helpText: 'maintenance.plan.mx_first_due'.tr(),
    );
    if (d != null) _ctrl.mutate(row, (x) => x.copyWith(startDates: {...x.startDates, frequency: todayLocalISO(d)}));
  }

  Future<void> _addAsset() async {
    final matrix = widget.matrix;
    if (matrix == null) return;
    final onMatrix = matrix.rows.map((r) => r.asset.code).toSet();
    final options = [
      for (final a in matrix.availableAssets)
        if (!onMatrix.contains(a.code))
          MaintOption(
            a.code,
            '${a.code} - ${a.name}',
            subtitle: [
              (a.orgUnitId != null || a.parentCode != null) ? 'maintenance.plan.mx_asset_running'.tr() : 'maintenance.plan.mx_asset_stock'.tr(),
              if (a.orgUnitId != null && widget.unitNames[a.orgUnitId] != null) widget.unitNames[a.orgUnitId]!,
            ].join(' · '),
          ),
    ];
    final picked = await showMaintenanceOptionPicker(
      context,
      title: 'maintenance.plan.mx_add_title'.tr(),
      options: options,
      searchHint: 'maintenance.plan.pick_asset_search'.tr(),
    );
    if (picked == null || picked.value.isEmpty || !mounted) return;
    setState(() => _busy = true);
    // Thêm thiết bị vào ma trận = tạo ngay một lịch tạm dừng (nháp), chưa bật chu kỳ nào (web `addAssetToMatrix`).
    try {
      await _api.createSchedule(buildCreateScheduleBody(
        assetCode: picked.value,
        frequency: selectableFrequencies(widget.frequencies).first.code,
        startDate: todayLocalISO(),
        priority: 'Normal',
        activate: false,
      ));
      if (mounted) AppToast.success(context, 'maintenance.plan.mx_added'.tr());
    } catch (e) {
      if (mounted) AppToast.error(context, _err(e, 'maintenance.plan.mx_err_add'));
    }
    await _refresh();
    if (mounted) setState(() => _busy = false);
  }

  void _openAsset(MaintMatrixRow row) {
    final code = row.asset.code;
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => MaintenanceMatrixAssetScreen(
        controller: _ctrl,
        rowOf: () => _rows.where((r) => r.asset.code == code).firstOrNull,
        assetCode: code,
        unitName: row.asset.orgUnitId == null ? null : widget.unitNames[row.asset.orgUnitId],
        frequencies: widget.frequencies,
        procedureCatalog: widget.matrix?.procedureCatalog ?? const [],
        members: widget.members,
        canManage: widget.canManage,
        canDelete: widget.canDelete,
        actions: MatrixAssetActions(
          save: _save,
          runNow: _runNow,
          remove: _remove,
          openHistory: widget.onOpenAssetHistory,
          changeStart: _changeStart,
          openOccurrence: widget.onOpenOccurrence,
        ),
      ),
    ));
  }

  Future<bool> _confirmLeave() => confirmMaintenance(
        context,
        title: 'maintenance.plan.mx_leave_title'.tr(),
        message: 'maintenance.plan.mx_leave_desc'.tr(),
        confirmLabel: 'maintenance.plan.mx_leave_confirm'.tr(),
        danger: true,
      );

  @override
  Widget build(BuildContext context) {
    final matrix = widget.matrix;
    if (matrix == null) return const Center(child: CircularProgressIndicator());
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, _) {
        final rows = matrix.rows;
        final dirtyRows = _ctrl.dirtyRows(rows);
        final q = maintNormalize(_query.trim());
        final filtered = rows.where((row) {
          if (q.isNotEmpty && !maintNormalize('${row.asset.name} ${row.asset.code}').contains(q)) return false;
          if (_unit != 'all' && row.asset.orgUnitId != _unit) return false;
          final d = _ctrl.draftOf(row);
          if (_priority != 'all' && d.priority != _priority) return false;
          return switch (_status) {
            'idle' => isIdleDraft(d),
            'paused' => row.pausedReason != null,
            'unsaved' => _ctrl.isDirty(row),
            _ => true,
          };
        }).toList();
        final shown = filtered.take(_shown).toList();
        final unitIds = <String>{for (final r in rows) if (r.asset.orgUnitId != null) r.asset.orgUnitId!};
        final dirty = dirtyRows.isNotEmpty;

        return PopScope(
          canPop: !dirty,
          onPopInvokedWithResult: (didPop, _) async {
            if (didPop) return;
            final leave = await _confirmLeave();
            if (leave && context.mounted) Navigator.of(context).pop();
          },
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: MaintSearchField(hint: 'maintenance.plan.mx_search'.tr(), onChanged: (v) => setState(() {
                    _query = v;
                    _shown = _pageStep;
                  })),
            ),
            Expanded(
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
                children: [
                  Text('maintenance.plan.mx_title'.tr(), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: WebPalette.neutral900)),
                  const SizedBox(height: 4),
                  Text('maintenance.plan.mx_intro'.tr(), style: const TextStyle(fontSize: 12.5, color: AppColors.slate500, height: 1.4)),
                  const SizedBox(height: 12),
                  if (!matrix.assetDirectoryAvailable)
                    Container(
                      width: double.infinity,
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(color: WebPalette.primary50, borderRadius: BorderRadius.circular(10), border: Border.all(color: WebPalette.primary300Xfde68a)),
                      child: Text('maintenance.plan.mx_no_directory'.tr(), style: const TextStyle(fontSize: 12.5, color: WebPalette.warning800X92400e, height: 1.35)),
                    ),
                  MaintChoiceChips(
                    options: [
                      (value: 'all', label: 'maintenance.plan.mx_filter_all'.tr()),
                      (value: 'idle', label: 'maintenance.plan.mx_filter_idle'.tr()),
                      (value: 'paused', label: 'maintenance.plan.mx_filter_paused'.tr()),
                      (value: 'unsaved', label: 'maintenance.plan.mx_filter_unsaved'.tr()),
                    ],
                    value: _status,
                    onChanged: (v) => setState(() {
                      _status = v;
                      _shown = _pageStep;
                    }),
                  ),
                  const SizedBox(height: 10),
                  Row(children: [
                    Expanded(
                      child: MaintDropdown(
                        value: _priority,
                        options: [
                          (value: 'all', label: 'maintenance.plan.priority_all'.tr()),
                          (value: 'High', label: maintPriorityLabel('High')),
                          (value: 'Normal', label: maintPriorityLabel('Normal')),
                          (value: 'Low', label: maintPriorityLabel('Low')),
                        ],
                        onChanged: (v) => setState(() {
                          _priority = v;
                          _shown = _pageStep;
                        }),
                      ),
                    ),
                    if (unitIds.isNotEmpty) ...[
                      const SizedBox(width: 8),
                      Expanded(
                        child: MaintDropdown(
                          value: _unit,
                          options: [
                            (value: 'all', label: 'maintenance.plan.mx_unit_all'.tr()),
                            for (final id in unitIds) (value: id, label: widget.unitNames[id] ?? id),
                          ],
                          onChanged: (v) => setState(() {
                            _unit = v;
                            _shown = _pageStep;
                          }),
                        ),
                      ),
                    ],
                  ]),
                  if (widget.canManage) ...[
                    const SizedBox(height: 10),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: OutlinedButton.icon(
                        onPressed: _busy || matrix.availableAssets.isEmpty ? null : _addAsset,
                        icon: const Icon(LucideIcons.plus, size: 18),
                        label: Text('maintenance.plan.mx_add_btn'.tr()),
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  if (_busy) const Padding(padding: EdgeInsets.only(bottom: 10), child: LinearProgressIndicator(minHeight: 2)),
                  if (shown.isEmpty)
                    MaintEmpty(
                      icon: LucideIcons.grid2x2X,
                      text: rows.isEmpty
                          ? (widget.canManage ? 'maintenance.plan.mx_empty_manage'.tr() : 'maintenance.plan.mx_empty_view'.tr())
                          : 'maintenance.plan.mx_no_match'.tr(),
                    )
                  else
                    for (final row in shown) _card(row),
                  if (filtered.length > shown.length)
                    Center(
                      child: TextButton(
                        onPressed: () => setState(() => _shown += _pageStep),
                        child: Text('maintenance.plan.mx_more'.tr(args: {'n': filtered.length - shown.length})),
                      ),
                    ),
                  const SizedBox(height: 4),
                  Text('maintenance.plan.mx_showing'.tr(args: {'n': shown.length, 'total': rows.length}),
                      textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, color: AppColors.slate500)),
                ],
              ),
            ),
            if (dirty && widget.canManage)
              Material(
                elevation: 8,
                color: Colors.white,
                child: SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(children: [
                      OutlinedButton(onPressed: _busy ? null : () => _ctrl.discard(dirtyRows), child: Text('maintenance.plan.mx_discard'.tr())),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton(
                          style: FilledButton.styleFrom(backgroundColor: maintBlue, foregroundColor: Colors.white),
                          onPressed: _busy ? null : () => _save(dirtyRows),
                          child: Text(_busy ? 'maintenance.plan.mx_saving'.tr() : 'maintenance.plan.mx_save_all'.tr(args: {'n': dirtyRows.length})),
                        ),
                      ),
                    ]),
                  ),
                ),
              ),
          ]),
        );
      },
    );
  }

  Widget _card(MaintMatrixRow row) {
    final d = _ctrl.draftOf(row);
    final dirty = _ctrl.isDirty(row);
    final lookup = makeFrequencyLookup(widget.frequencies);
    final unit = row.asset.orgUnitId == null ? null : widget.unitNames[row.asset.orgUnitId];
    final paused = matrixPausedReasonText(row.pausedReason);
    final choices = selectableFrequencies(widget.frequencies);
    final extra = [for (final c in d.frequencies) if (!choices.any((f) => f.code == c)) c];
    final assignee = widget.members.where((m) => m.userId == d.assigneeId).firstOrNull?.displayName ??
        (d.assigneeId == (row.assigneeId ?? '') ? row.assigneeName : null);
    final editable = widget.canManage && !_busy;

    return MaintCard(
      onTap: () => _openAsset(row),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(row.asset.name, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.bold, color: WebPalette.neutral900)),
              Text([row.asset.code, ?unit].join(' · '),
                  style: const TextStyle(fontSize: 11.5, color: AppColors.slate500)),
            ]),
          ),
          if (dirty) MaintPill('maintenance.plan.mx_unsaved'.tr(), maintAmber),
          const Icon(LucideIcons.chevronRight, size: 20, color: AppColors.slate400),
        ]),
        const SizedBox(height: 10),
        Wrap(spacing: 6, runSpacing: 4, children: [
          for (final f in choices) _freqChip(row, d, f.code, f.label, editable),
          for (final c in extra) _freqChip(row, d, c, lookup(c).label, editable),
        ]),
        const SizedBox(height: 8),
        Wrap(spacing: 12, runSpacing: 4, children: [
          MaintPill(maintPriorityLabel(d.priority), maintPriorityColor(d.priority)),
          Row(mainAxisSize: MainAxisSize.min, children: [
            const Icon(LucideIcons.user, size: 14, color: AppColors.slate400),
            const SizedBox(width: 3),
            Text(assignee ?? 'maintenance.occ.unassigned'.tr(), style: const TextStyle(fontSize: 12, color: AppColors.slate600)),
          ]),
        ]),
        if (paused != null)
          Padding(padding: const EdgeInsets.only(top: 6), child: Text(maintTx(paused), style: const TextStyle(fontSize: 11.5, color: maintAmber, fontWeight: FontWeight.w600))),
      ]),
    );
  }

  Widget _freqChip(MaintMatrixRow row, MaintDraft d, String code, String label, bool editable) {
    final on = d.frequencies.contains(code);
    final due = row.cells[code]?.nextDueAt;
    final dueText = on && due != null ? formatMaintenanceDate(due, withTime: false) : null;
    return GestureDetector(
      onTap: editable ? () => _ctrl.mutate(row, (x) => x.toggle(code, todayLocalISO())) : null,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
          color: on ? WebPalette.success50Xecfdf5 : WebPalette.neutral50,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: on ? WebPalette.success500X10b981 : maintBorder),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(on ? LucideIcons.circleCheck : LucideIcons.circle, size: 15, color: on ? WebPalette.success600X059669 : AppColors.slate400),
          const SizedBox(width: 4),
          Text(label, style: TextStyle(fontSize: 12, fontWeight: on ? FontWeight.bold : FontWeight.normal, color: on ? WebPalette.success800X065f46 : AppColors.slate600)),
          if (dueText != null) ...[
            const SizedBox(width: 5),
            Text(dueText, style: const TextStyle(fontSize: 10.5, color: AppColors.slate500)),
          ],
        ]),
      ),
    );
  }
}
