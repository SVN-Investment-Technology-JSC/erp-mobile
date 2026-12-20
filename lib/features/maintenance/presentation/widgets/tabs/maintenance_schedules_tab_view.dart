import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';
import 'package:flutter/material.dart';

import '../../../../../core/i18n/app_i18n.dart';
import '../../../../../core/theme/colors.dart';
import '../../../../../core/utils/app_toast.dart';
import '../../../data/services/maintenance_incident_api.dart';
import '../../../data/services/maintenance_occurrence_api.dart';
import '../../../domain/maintenance_plan.dart';
import '../dialogs/maintenance_schedule_sheets.dart';
import '../maintenance_ui.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Lịch bảo trì (web `MaintenanceSchedulesTable`): danh sách lịch định kỳ theo thiết bị, tìm và lọc, tạo, sửa,
/// tạm dừng / chạy lại, bỏ qua kỳ tới, bảo trì ngay, xoá lịch chưa sinh phiếu.
class MaintenanceSchedulesTabView extends StatefulWidget {
  final List<MaintSchedule> schedules;

  /// Tên thiết bị và danh sách thiết bị chọn được (từ ma trận); chưa có thì chỉ hiện mã.
  final MaintMatrix? matrix;
  final List<MaintFrequency> frequencies;
  final List<MaintProcedureEntry> procedureCatalog;
  final List<MaintenanceMember> members;
  final bool canManage;
  final bool canDelete;

  /// Nạp lại dữ liệu sau mỗi thao tác.
  final Future<void> Function() onRefresh;

  const MaintenanceSchedulesTabView({
    super.key,
    required this.schedules,
    required this.matrix,
    required this.frequencies,
    required this.procedureCatalog,
    required this.members,
    required this.canManage,
    required this.canDelete,
    required this.onRefresh,
  });

  @override
  State<MaintenanceSchedulesTabView> createState() => _MaintenanceSchedulesTabViewState();
}

class _MaintenanceSchedulesTabViewState extends State<MaintenanceSchedulesTabView> {
  final _api = MaintenanceOccurrenceApi.instance;
  String _query = '';
  String _status = 'all';
  String _priority = 'all';
  bool _busy = false;

  late MaintFrequencyInfo Function(String) _lookup = makeFrequencyLookup(widget.frequencies);

  @override
  void didUpdateWidget(covariant MaintenanceSchedulesTabView old) {
    super.didUpdateWidget(old);
    if (old.frequencies != widget.frequencies) _lookup = makeFrequencyLookup(widget.frequencies);
  }

  Map<String, String> get _assetNames => widget.matrix?.assetNames ?? const {};

  String _assetName(MaintSchedule s) => _assetNames[s.assetCode] ?? s.assetCode;

  List<({MaintSchedule schedule, String assetName, String health})> get _rows => [
        for (final s in widget.schedules)
          (schedule: s, assetName: _assetName(s), health: procedureHealth(s, widget.procedureCatalog)),
      ];

  Future<void> _guard(Future<void> Function() action, String failKey) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } catch (e) {
      if (mounted) AppToast.error(context, e is MaintApiException && (e.message ?? '').isNotEmpty ? e.message! : failKey.tr());
    }
    try {
      await widget.onRefresh();
    } catch (_) {}
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _create({String? assetCode}) async {
    final matrix = widget.matrix;
    final ok = await showMaintenanceScheduleCreateSheet(
      context,
      assets: matrix?.scheduleAssets ?? const [],
      assetDirectoryAvailable: matrix?.assetDirectoryAvailable ?? false,
      frequencies: widget.frequencies,
      schedules: widget.schedules,
      procedureCatalog: widget.procedureCatalog,
      members: widget.members,
      initialAssetCode: assetCode,
    );
    if (ok && mounted) {
      AppToast.success(context, 'maintenance.plan.created_ok'.tr());
      await widget.onRefresh();
    }
  }

  Future<void> _edit(MaintSchedule s) async {
    final ok = await showMaintenanceScheduleEditSheet(
      context,
      schedule: s,
      assetName: _assetName(s),
      frequencies: widget.frequencies,
      procedureCatalog: widget.procedureCatalog,
      members: widget.members,
    );
    if (ok && mounted) {
      AppToast.success(context, 'maintenance.plan.updated_ok'.tr());
      await widget.onRefresh();
    }
  }

  Future<void> _pause(MaintSchedule s) async {
    final ok = await confirmMaintenance(
      context,
      title: 'maintenance.plan.pause_title'.tr(args: {'asset': _assetName(s)}),
      message: 'maintenance.plan.pause_desc'.tr(),
      confirmLabel: 'maintenance.plan.act_pause'.tr(),
    );
    if (!ok) return;
    await _guard(() async {
      await _api.updateSchedule(s.id, {'status': 'paused'});
      if (mounted) AppToast.success(context, 'maintenance.plan.paused_ok'.tr());
    }, 'maintenance.plan.err_update');
  }

  Future<void> _resume(MaintSchedule s) async {
    // Quy trình hỏng mà bật lại thì lịch sinh phiếu ra là lỗi: bắt chọn lại quy trình trước (máy chủ không chặn chỗ này).
    if (needsProcedureRepick(procedureHealth(s, widget.procedureCatalog))) {
      await _edit(s);
      return;
    }
    await _guard(() async {
      await _api.updateSchedule(s.id, {'status': 'active'});
      if (mounted) AppToast.success(context, 'maintenance.plan.resumed_ok'.tr());
    }, 'maintenance.plan.err_update');
  }

  Future<void> _skip(MaintSchedule s) async {
    final ok = await confirmMaintenance(
      context,
      title: 'maintenance.plan.skip_title'.tr(args: {'asset': _assetName(s)}),
      message: 'maintenance.plan.skip_desc'.tr(),
      confirmLabel: 'maintenance.plan.act_skip'.tr(),
    );
    if (!ok) return;
    await _guard(() async {
      await _api.skipNext(s.id);
      if (mounted) AppToast.success(context, 'maintenance.plan.skipped_ok'.tr());
    }, 'maintenance.plan.err_skip');
  }

  Future<void> _runNow(MaintSchedule s) async {
    final ok = await confirmMaintenance(
      context,
      title: 'maintenance.plan.run_title'.tr(args: {'asset': _assetName(s)}),
      message: 'maintenance.plan.run_desc'.tr(args: {'freq': _lookup(s.frequency).label}),
      confirmLabel: 'maintenance.plan.act_run'.tr(),
    );
    if (!ok) return;
    await _guard(() async {
      final n = await _api.runNow(s.assetCode, frequency: s.frequency);
      if (!mounted) return;
      if (n > 0) {
        AppToast.success(context, 'maintenance.plan.run_ok'.tr(args: {'n': n}));
      } else {
        AppToast.error(context, 'maintenance.plan.run_none'.tr());
      }
    }, 'maintenance.plan.err_run');
  }

  Future<void> _delete(MaintSchedule s) async {
    final ok = await confirmMaintenance(
      context,
      title: 'maintenance.plan.delete_title'.tr(args: {'asset': _assetName(s)}),
      message: 'maintenance.plan.delete_desc'.tr(),
      confirmLabel: 'maintenance.plan.act_delete'.tr(),
      danger: true,
    );
    if (!ok) return;
    await _guard(() async {
      await _api.deleteSchedule(s.id);
      if (mounted) AppToast.success(context, 'maintenance.plan.deleted_ok'.tr());
    }, 'maintenance.plan.err_delete');
  }

  Future<void> _openActions(MaintSchedule s) async {
    final health = procedureHealth(s, widget.procedureCatalog);
    final action = await showAppModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text('${_assetName(s)} · ${_lookup(s.frequency).label}',
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
            ),
          ),
          ListTile(leading: const Icon(LucideIcons.pencil), title: Text('maintenance.plan.act_edit'.tr()), onTap: () => Navigator.pop(ctx, 'edit')),
          if (s.isActive) ...[
            ListTile(leading: const Icon(LucideIcons.circlePlay), title: Text('maintenance.plan.act_run'.tr()), onTap: () => Navigator.pop(ctx, 'run')),
            ListTile(leading: const Icon(LucideIcons.skipForward), title: Text('maintenance.plan.act_skip'.tr()), onTap: () => Navigator.pop(ctx, 'skip')),
            ListTile(leading: const Icon(LucideIcons.circlePause), title: Text('maintenance.plan.act_pause'.tr()), onTap: () => Navigator.pop(ctx, 'pause')),
          ] else
            ListTile(
              leading: const Icon(LucideIcons.play),
              title: Text(needsProcedureRepick(health)
                  ? 'maintenance.plan.act_repick'.tr()
                  : (s.status == 'draft' ? 'maintenance.plan.act_activate'.tr() : 'maintenance.plan.act_resume'.tr())),
              onTap: () => Navigator.pop(ctx, 'resume'),
            ),
          if (widget.canDelete)
            ListTile(
              leading: const Icon(LucideIcons.trash2, color: maintRed),
              title: Text('maintenance.plan.act_delete'.tr(), style: const TextStyle(color: maintRed)),
              onTap: () => Navigator.pop(ctx, 'delete'),
            ),
        ]),
      ),
    );
    if (action == null || !mounted) return;
    switch (action) {
      case 'edit':
        await _edit(s);
      case 'run':
        await _runNow(s);
      case 'skip':
        await _skip(s);
      case 'pause':
        await _pause(s);
      case 'resume':
        await _resume(s);
      case 'delete':
        await _delete(s);
    }
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    final counts = {'all': rows.length, 'active': 0, 'paused': 0, 'draft': 0, 'attention': 0};
    for (final r in rows) {
      counts[r.schedule.status] = (counts[r.schedule.status] ?? 0) + 1;
      if (hasProcedureProblem(r.health)) counts['attention'] = counts['attention']! + 1;
    }
    final q = maintNormalize(_query.trim());
    final visible = rows.where((r) {
      final s = r.schedule;
      if (_status == 'attention' ? !hasProcedureProblem(r.health) : (_status != 'all' && s.status != _status)) return false;
      if (_priority != 'all' && s.priority != _priority) return false;
      return q.isEmpty || maintNormalize(scheduleSearchText(s, r.assetName)).contains(q);
    }).toList();
    final repickable = rows.where((r) => needsProcedureRepick(r.health)).length;
    final moduleOff = rows.where((r) => r.health == 'module_off').length;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: MaintSearchField(hint: 'maintenance.plan.sched_search'.tr(), onChanged: (v) => setState(() => _query = v)),
        ),
        Expanded(
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
            children: [
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('maintenance.plan.sched_title'.tr(),
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: WebPalette.neutral900)),
              const SizedBox(height: 2),
              Text(
                widget.schedules.isEmpty
                    ? 'maintenance.plan.sched_sub_empty'.tr()
                    : 'maintenance.plan.sched_sub'.tr(args: {'a': counts['active'], 'p': counts['paused'], 'd': counts['draft']}),
                style: const TextStyle(fontSize: 12.5, color: AppColors.slate500),
              ),
            ]),
          ),
          if (widget.canManage)
            FilledButton.icon(
              onPressed: _busy ? null : () => _create(),
              icon: const Icon(LucideIcons.plus, size: 18),
              label: Text('maintenance.plan.create_btn'.tr(), style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold)),
              style: FilledButton.styleFrom(
                backgroundColor: maintBlue,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
            ),
        ]),
        const SizedBox(height: 12),
        if (repickable > 0 || moduleOff > 0)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: WebPalette.danger50Xfef2f2, borderRadius: BorderRadius.circular(10), border: Border.all(color: WebPalette.danger100Xfecaca)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (repickable > 0)
                Text('maintenance.plan.alert_repick'.tr(args: {'n': repickable}), style: const TextStyle(fontSize: 12.5, color: WebPalette.danger800X7f1d1d, height: 1.35)),
              if (moduleOff > 0)
                Text('maintenance.plan.alert_module_off'.tr(args: {'n': moduleOff}), style: const TextStyle(fontSize: 12.5, color: WebPalette.danger800X7f1d1d, height: 1.35)),
            ]),
          ),
        MaintChoiceChips(
          options: [
            (value: 'all', label: '${'maintenance.plan.chip_all'.tr()} (${counts['all']})'),
            (value: 'active', label: '${'maintenance.plan.status_running'.tr()} (${counts['active']})'),
            (value: 'paused', label: '${'maintenance.plan.status_paused'.tr()} (${counts['paused']})'),
            (value: 'draft', label: '${'maintenance.plan.status_draft'.tr()} (${counts['draft']})'),
            if (counts['attention']! > 0) (value: 'attention', label: '${'maintenance.plan.chip_attention'.tr()} (${counts['attention']})'),
          ],
          value: _status,
          onChanged: (v) => setState(() => _status = v),
        ),
        const SizedBox(height: 10),
        MaintDropdown(
          value: _priority,
          options: [
            (value: 'all', label: 'maintenance.plan.priority_all'.tr()),
            (value: 'High', label: maintPriorityLabel('High')),
            (value: 'Normal', label: maintPriorityLabel('Normal')),
            (value: 'Low', label: maintPriorityLabel('Low')),
          ],
          onChanged: (v) => setState(() => _priority = v),
        ),
        const SizedBox(height: 14),
        if (_busy) const Padding(padding: EdgeInsets.only(bottom: 10), child: LinearProgressIndicator(minHeight: 2)),
        if (visible.isEmpty)
          MaintEmpty(
            icon: LucideIcons.calendar,
            text: widget.schedules.isEmpty ? 'maintenance.plan.sched_empty'.tr() : 'maintenance.plan.sched_no_match'.tr(),
            action: widget.schedules.isEmpty && widget.canManage
                ? FilledButton(
                    onPressed: () => _create(),
                    style: FilledButton.styleFrom(backgroundColor: maintBlue, foregroundColor: Colors.white),
                    child: Text('maintenance.plan.create_btn'.tr()),
                  )
                : null,
          )
        else
          for (final r in visible) _card(r.schedule, r.assetName, r.health),
        const SizedBox(height: 4),
        Text('maintenance.plan.sched_showing'.tr(args: {'n': visible.length, 'total': widget.schedules.length}),
            textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, color: AppColors.slate500)),
      ],
    ),
        ),
      ],
    );
  }

  Widget _card(MaintSchedule s, String assetName, String health) {
    final info = _lookup(s.frequency);
    final status = describeScheduleStatus(s, health);
    final due = describeScheduleDue(s, DateTime.now());
    final statusColor = switch (status.tone) { 'running' => maintGreen, 'paused' => maintAmber, _ => AppColors.slate500 };
    final dueColor = switch (due.tone) { 'late' => maintRed, 'soon' => maintAmber, 'muted' => AppColors.slate500, _ => WebPalette.neutral700 };
    final problem = describeProcedureProblem(health);
    final procName = s.procedureDefinitionName ?? s.procedureDefinitionCode;

    return MaintCard(
      onTap: widget.canManage ? () => _openActions(s) : null,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(assetName, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.bold, color: WebPalette.neutral900)),
              if (assetName != s.assetCode)
                Text(s.assetCode, style: const TextStyle(fontSize: 11.5, color: AppColors.slate500, fontFamily: 'monospace')),
            ]),
          ),
          MaintPill(maintTx(status.label), statusColor),
          if (widget.canManage) const Icon(LucideIcons.ellipsisVertical, size: 18, color: AppColors.slate400),
        ]),
        if (status.note != null)
          Padding(padding: const EdgeInsets.only(top: 6), child: Text(maintTx(status.note!), style: const TextStyle(fontSize: 11.5, color: AppColors.slate500, height: 1.35))),
        const SizedBox(height: 8),
        Wrap(spacing: 14, runSpacing: 4, children: [
          _meta(LucideIcons.repeat, info.cycle == null ? info.label : '${info.label} · ${maintTx(info.cycle!)}'),
          _meta(LucideIcons.calendar, due.date == null ? maintTx(due.text) : '${maintTx(due.text)} · ${due.date}', color: dueColor, bold: true),
        ]),
        if (!info.known || !info.active)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(info.known ? 'maintenance.plan.freq_off'.tr() : 'maintenance.plan.freq_unknown'.tr(), style: const TextStyle(fontSize: 11.5, color: maintAmber)),
          ),
        const SizedBox(height: 4),
        Wrap(spacing: 14, runSpacing: 4, children: [
          _meta(LucideIcons.network, procName ?? 'maintenance.plan.procedure_unattached'.tr()),
          _meta(LucideIcons.user, s.assigneeName ?? 'maintenance.occ.unassigned'.tr()),
        ]),
        if (problem != null)
          Padding(padding: const EdgeInsets.only(top: 6), child: Text(maintTx(problem), style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: maintRed))),
        const SizedBox(height: 8),
        MaintPill(maintPriorityLabel(s.priority), maintPriorityColor(s.priority)),
      ]),
    );
  }

  Widget _meta(IconData icon, String text, {Color color = AppColors.slate600, bool bold = false}) => Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 14, color: AppColors.slate400),
        const SizedBox(width: 4),
        Flexible(child: Text(text, style: TextStyle(fontSize: 12, color: color, fontWeight: bold ? FontWeight.w600 : FontWeight.normal))),
      ]);
}
