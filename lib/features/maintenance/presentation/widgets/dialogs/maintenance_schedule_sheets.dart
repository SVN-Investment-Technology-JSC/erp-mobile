import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';
import 'package:flutter/material.dart';

import '../../../../../core/i18n/app_i18n.dart';
import '../../../../../core/theme/colors.dart';
import '../../../data/services/maintenance_incident_api.dart';
import '../../../data/services/maintenance_occurrence_api.dart';
import '../../../domain/maintenance_occurrence.dart' show MaintText;
import '../../../domain/maintenance_plan.dart';
import '../maintenance_ui.dart';
import 'maintenance_occurrence_dialogs.dart' show pickMaintenanceAssignee;
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Mở khung biểu mẫu kéo lên từ dưới màn hình, cao gần hết màn.
Future<T?> _showFormSheet<T>(BuildContext context, WidgetBuilder builder) => showAppModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: builder,
    );

/// Tạo lịch bảo trì (web `ScheduleCreateDialog`). Trả `true` khi đã tạo.
Future<bool> showMaintenanceScheduleCreateSheet(
  BuildContext context, {
  required List<MaintMatrixAsset> assets,
  required bool assetDirectoryAvailable,
  required List<MaintFrequency> frequencies,
  required List<MaintSchedule> schedules,
  required List<MaintProcedureEntry> procedureCatalog,
  required List<MaintenanceMember> members,
  String? initialAssetCode,
}) async {
  final ok = await _showFormSheet<bool>(
    context,
    (_) => _ScheduleCreateForm(
      assets: assets,
      assetDirectoryAvailable: assetDirectoryAvailable,
      frequencies: frequencies,
      schedules: schedules,
      procedureCatalog: procedureCatalog,
      members: members,
      initialAssetCode: initialAssetCode,
    ),
  );
  return ok == true;
}

/// Sửa lịch bảo trì (web `ScheduleEditDialog`): ưu tiên, quy trình, người phụ trách, chạy lại. Trả `true` khi đã lưu.
Future<bool> showMaintenanceScheduleEditSheet(
  BuildContext context, {
  required MaintSchedule schedule,
  required String assetName,
  required List<MaintFrequency> frequencies,
  required List<MaintProcedureEntry> procedureCatalog,
  required List<MaintenanceMember> members,
}) async {
  final ok = await _showFormSheet<bool>(
    context,
    (_) => _ScheduleEditForm(
      schedule: schedule,
      assetName: assetName,
      frequencies: frequencies,
      procedureCatalog: procedureCatalog,
      members: members,
    ),
  );
  return ok == true;
}

Widget _sheetHeader(BuildContext context, String title, String? subtitle) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 8, 6),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: WebPalette.neutral900)),
            if (subtitle != null)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(subtitle, style: const TextStyle(fontSize: 12, color: AppColors.slate500)),
              ),
          ]),
        ),
        IconButton(onPressed: () => Navigator.pop(context, false), icon: const Icon(LucideIcons.x)),
      ]),
    );

Widget _label(String text) =>
    Text(text, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.slate700));

Widget _priorityChooser(String value, ValueChanged<String> onChanged, {bool enabled = true}) => Wrap(
      spacing: 6,
      children: [
        for (final p in const ['High', 'Normal', 'Low'])
          ChoiceChip(
            label: Text(maintPriorityLabel(p),
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: p == value ? Colors.white : AppColors.slate700)),
            selected: p == value,
            selectedColor: maintPriorityColor(p),
            showCheckmark: false,
            onSelected: enabled ? (_) => onChanged(p) : null,
          ),
      ],
    );

String _dmy(String iso) => iso.length >= 10 ? '${iso.substring(8, 10)}/${iso.substring(5, 7)}/${iso.substring(0, 4)}' : iso;

// ---------------------------------------------------------------- Tạo lịch

class _ScheduleCreateForm extends StatefulWidget {
  final List<MaintMatrixAsset> assets;
  final bool assetDirectoryAvailable;
  final List<MaintFrequency> frequencies;
  final List<MaintSchedule> schedules;
  final List<MaintProcedureEntry> procedureCatalog;
  final List<MaintenanceMember> members;
  final String? initialAssetCode;

  const _ScheduleCreateForm({
    required this.assets,
    required this.assetDirectoryAvailable,
    required this.frequencies,
    required this.schedules,
    required this.procedureCatalog,
    required this.members,
    this.initialAssetCode,
  });

  @override
  State<_ScheduleCreateForm> createState() => _ScheduleCreateFormState();
}

class _ScheduleCreateFormState extends State<_ScheduleCreateForm> {
  final _api = MaintenanceOccurrenceApi.instance;
  late final List<MaintFrequency> _choices = selectableFrequencies(widget.frequencies);
  late final MaintFrequencyInfo Function(String) _lookup = makeFrequencyLookup(widget.frequencies);

  late String _assetCode = widget.initialAssetCode ?? '';
  late String _frequency = _choices.first.code;
  late String _startDate = todayLocalISO();
  String _procedureId = '';
  String _assigneeId = '';
  String _priority = 'Normal';
  bool _activate = true;
  bool _submitted = false;
  bool _busy = false;
  String? _serverError;

  MaintScheduleErrors get _errors => validateScheduleDraft(
        assetCode: _assetCode,
        frequency: _frequency,
        startDate: _startDate,
        procedureDefinitionId: _procedureId,
        assetCodes: widget.assets.map((a) => a.code).toSet(),
        activeFrequencies: _choices.map((c) => c.code).toSet(),
        frequencyLabel: (c) => _lookup(c).label,
        schedules: widget.schedules,
        procedureCatalog: widget.procedureCatalog,
      );

  String? _err(String key) {
    // Trùng lịch hiện ngay khi chọn đủ thiết bị và tần suất; các lỗi còn lại đợi tới lần bấm lưu đầu tiên.
    final shown = _submitted || (key == 'frequency' && _assetCode.isNotEmpty) || key == 'procedure';
    final e = _errors[key];
    return shown && e != null ? maintTx(e) : null;
  }

  MaintFrequency get _picked => _choices.firstWhere((c) => c.code == _frequency, orElse: () => _choices.first);

  Future<void> _pickAsset() async {
    final sorted = widget.assets;
    final picked = await showMaintenanceOptionPicker(
      context,
      title: 'maintenance.plan.f_asset'.tr(),
      options: [for (final a in sorted) MaintOption(a.code, '${a.name} (${a.code})')],
      currentValue: _assetCode,
      searchHint: 'maintenance.plan.pick_asset_search'.tr(),
    );
    if (picked != null) setState(() => _assetCode = picked.value);
  }

  Future<void> _pickProcedure() async {
    final published = publishedProcedures(widget.procedureCatalog);
    final picked = await showMaintenanceOptionPicker(
      context,
      title: 'maintenance.plan.f_procedure'.tr(),
      options: [for (final p in published) MaintOption(p.definitionId, p.label)],
      currentValue: _procedureId,
      clearLabel: 'maintenance.plan.procedure_none'.tr(),
    );
    if (picked != null) setState(() => _procedureId = picked.value);
  }

  Future<void> _pickAssignee() async {
    final picked = await pickMaintenanceAssignee(context, members: widget.members, currentId: _assigneeId.isEmpty ? null : _assigneeId);
    if (picked != null) setState(() => _assigneeId = picked.userId);
  }

  Future<void> _pickDate() async {
    final current = isValidDayISO(_startDate) ? DateTime.parse(_startDate) : DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
      helpText: 'maintenance.plan.f_start'.tr(),
    );
    if (d != null) setState(() => _startDate = todayLocalISO(d));
  }

  Future<void> _submit() async {
    setState(() {
      _submitted = true;
      _serverError = null;
    });
    if (_errors.isNotEmpty) return;
    final member = widget.members.where((m) => m.userId == _assigneeId).firstOrNull;
    setState(() => _busy = true);
    try {
      await _api.createSchedule(buildCreateScheduleBody(
        assetCode: _assetCode,
        frequency: _frequency,
        startDate: _startDate,
        priority: _priority,
        activate: _activate,
        procedureDefinitionId: _procedureId,
        assigneeId: member?.userId,
        assigneeName: member?.displayName,
      ));
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _serverError = e is MaintApiException && (e.message ?? '').isNotEmpty ? e.message : 'maintenance.plan.err_create'.tr();
      });
    }
  }

  String get _startHint {
    if (!_activate) return 'maintenance.plan.start_hint_draft'.tr();
    final p = _picked;
    if (!isValidDayISO(_startDate)) return 'maintenance.plan.start_hint'.tr();
    final today = todayLocalISO();
    final first = firstDueOnOrAfter(_startDate, p.intervalUnit, p.intervalCount, today) ?? _startDate;
    final dates = upcomingDueDates(first, p.intervalUnit, p.intervalCount, anchorDay: anchorDayOf(_startDate));
    if (dates.length < 3) return 'maintenance.plan.start_hint'.tr();
    final base = 'maintenance.plan.start_preview'.tr(args: {'a': _dmy(dates[0]), 'b': _dmy(dates[1]), 'c': _dmy(dates[2])});
    if (_startDate.compareTo(today) < 0) {
      return '$base ${'maintenance.plan.start_past'.tr(args: {'first': _dmy(first)})}';
    }
    return base;
  }

  @override
  Widget build(BuildContext context) {
    final assetName = widget.assets.where((a) => a.code == _assetCode).firstOrNull?.name;
    final own = widget.schedules.where((s) => s.assetCode == _assetCode).toList();
    final procedureLabel = widget.procedureCatalog.where((p) => p.definitionId == _procedureId).firstOrNull?.label;
    final assignee = widget.members.where((m) => m.userId == _assigneeId).firstOrNull?.displayName;
    final published = publishedProcedures(widget.procedureCatalog);

    String? assetHint;
    if (assetName != null) {
      assetHint = own.isEmpty
          ? 'maintenance.plan.asset_no_schedule'.tr(args: {'name': assetName})
          : 'maintenance.plan.asset_has_schedules'.tr(args: {
              'name': assetName,
              'n': own.length,
              'list': own
                  .map((s) =>
                      '${_lookup(s.frequency).label} (${s.status == 'active' ? 'maintenance.plan.status_running'.tr() : s.status == 'paused' ? 'maintenance.plan.status_paused'.tr() : 'maintenance.plan.status_draft'.tr()})'.toLowerCase())
                  .join(', '),
            });
    } else if (!widget.assetDirectoryAvailable) {
      assetHint = 'maintenance.plan.asset_no_directory'.tr();
    }

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Column(children: [
        _sheetHeader(context, 'maintenance.plan.create_title'.tr(), 'maintenance.plan.create_sub'.tr()),
        const Divider(height: 1),
        Expanded(
          child: ListView(padding: const EdgeInsets.all(16), children: [
            MaintPickerField(
              label: '${'maintenance.plan.f_asset'.tr()} *',
              value: assetName == null ? null : '$assetName ($_assetCode)',
              placeholder: 'maintenance.plan.asset_placeholder'.tr(),
              error: _err('asset'),
              hint: assetHint,
              enabled: !_busy,
              onTap: _pickAsset,
            ),
            const SizedBox(height: 14),
            _label('${'maintenance.plan.f_frequency'.tr()} *'),
            const SizedBox(height: 6),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final c in _choices)
                ChoiceChip(
                  label: Text(c.label,
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: c.code == _frequency ? Colors.white : AppColors.slate700)),
                  selected: c.code == _frequency,
                  selectedColor: maintBlue,
                  showCheckmark: false,
                  onSelected: _busy ? null : (_) => setState(() => _frequency = c.code),
                ),
            ]),
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                _err('frequency') ?? '${maintTx(describeCycle(_picked.intervalUnit, _picked.intervalCount))}.',
                style: TextStyle(fontSize: 11.5, color: _err('frequency') != null ? maintRed : AppColors.slate500),
              ),
            ),
            const SizedBox(height: 14),
            _label('maintenance.plan.f_priority'.tr()),
            const SizedBox(height: 6),
            _priorityChooser(_priority, (p) => setState(() => _priority = p), enabled: !_busy),
            const SizedBox(height: 14),
            MaintPickerField(
              label: '${'maintenance.plan.f_start'.tr()} *',
              value: isValidDayISO(_startDate) ? _dmy(_startDate) : null,
              placeholder: 'maintenance.plan.start_placeholder'.tr(),
              error: _err('startDate'),
              hint: _startHint,
              enabled: !_busy,
              onTap: _pickDate,
            ),
            const SizedBox(height: 14),
            MaintPickerField(
              label: 'maintenance.plan.f_procedure'.tr(),
              value: procedureLabel,
              placeholder: published.isEmpty ? 'maintenance.plan.procedure_empty'.tr() : 'maintenance.plan.procedure_placeholder'.tr(),
              error: _err('procedure'),
              hint: published.isEmpty
                  ? 'maintenance.plan.procedure_hint_none_published'.tr()
                  : (_procedureId.isNotEmpty ? 'maintenance.plan.procedure_hint_on'.tr() : 'maintenance.plan.procedure_hint_off'.tr()),
              enabled: !_busy && published.isNotEmpty,
              onTap: _pickProcedure,
            ),
            const SizedBox(height: 14),
            MaintPickerField(
              label: 'maintenance.plan.f_assignee'.tr(),
              value: assignee,
              placeholder: 'maintenance.plan.assignee_placeholder'.tr(),
              hint: 'maintenance.plan.assignee_hint'.tr(),
              enabled: !_busy && widget.members.isNotEmpty,
              onTap: _pickAssignee,
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _activate,
              onChanged: _busy ? null : (v) => setState(() => _activate = v),
              title: Text('maintenance.plan.activate_title'.tr(), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
              subtitle: Text('maintenance.plan.activate_hint'.tr(), style: const TextStyle(fontSize: 12)),
            ),
            if (_serverError != null)
              Container(
                margin: const EdgeInsets.only(top: 8),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: WebPalette.danger50Xfef2f2, borderRadius: BorderRadius.circular(8), border: Border.all(color: WebPalette.danger100Xfecaca)),
                child: Text(_serverError!, style: const TextStyle(fontSize: 12.5, color: maintRed)),
              ),
          ]),
        ),
        const Divider(height: 1),
        Padding(
          padding: const EdgeInsets.all(12),
          child: Row(children: [
            Expanded(child: OutlinedButton(onPressed: _busy ? null : () => Navigator.pop(context, false), child: Text('maintenance.occ.cancel'.tr()))),
            const SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: FilledButton(
                style: FilledButton.styleFrom(backgroundColor: maintBlue, foregroundColor: Colors.white),
                onPressed: _busy ? null : _submit,
                child: _busy
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : Text('maintenance.plan.create_submit'.tr()),
              ),
            ),
          ]),
        ),
      ]),
    );
  }
}

// ---------------------------------------------------------------- Sửa lịch

class _ScheduleEditForm extends StatefulWidget {
  final MaintSchedule schedule;
  final String assetName;
  final List<MaintFrequency> frequencies;
  final List<MaintProcedureEntry> procedureCatalog;
  final List<MaintenanceMember> members;

  const _ScheduleEditForm({
    required this.schedule,
    required this.assetName,
    required this.frequencies,
    required this.procedureCatalog,
    required this.members,
  });

  @override
  State<_ScheduleEditForm> createState() => _ScheduleEditFormState();
}

class _ScheduleEditFormState extends State<_ScheduleEditForm> {
  final _api = MaintenanceOccurrenceApi.instance;
  late String _priority = widget.schedule.priority;
  late String _procedureId = widget.schedule.procedureDefinitionId ?? '';
  late String _assigneeId = widget.schedule.assigneeId ?? '';
  bool _resume = false;
  bool _busy = false;
  String? _serverError;

  MaintSchedule get _s => widget.schedule;

  Map<String, dynamic> get _patch => buildSchedulePatch(
        _s,
        priority: _priority,
        procedureDefinitionId: _procedureId,
        assigneeId: _assigneeId,
        resume: _resume,
        memberName: (id) => widget.members.where((m) => m.userId == id).firstOrNull?.displayName,
      );

  /// Quy trình đang chọn không dùng được: chỉ chặn khi người dùng đổi sang nó hoặc muốn chạy lại với nó.
  MaintText? get _choiceProblem => (_procedureId.isNotEmpty && (_procedureId != (_s.procedureDefinitionId ?? '') || _resume))
      ? describeProcedureChoice(_procedureId, widget.procedureCatalog)
      : null;

  Future<void> _pickProcedure() async {
    final picked = await showMaintenanceOptionPicker(
      context,
      title: 'maintenance.plan.f_procedure'.tr(),
      options: [for (final p in publishedProcedures(widget.procedureCatalog)) MaintOption(p.definitionId, p.label)],
      currentValue: _procedureId,
      clearLabel: 'maintenance.plan.procedure_none_attach'.tr(),
    );
    if (picked != null) setState(() => _procedureId = picked.value);
  }

  Future<void> _pickAssignee() async {
    final picked = await pickMaintenanceAssignee(context, members: widget.members, currentId: _assigneeId.isEmpty ? null : _assigneeId);
    if (picked != null) setState(() => _assigneeId = picked.userId);
  }

  Future<void> _submit() async {
    final patch = _patch;
    if (patch.isEmpty || _choiceProblem != null) return;
    setState(() {
      _busy = true;
      _serverError = null;
    });
    try {
      await _api.updateSchedule(_s.id, patch);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _serverError = e is MaintApiException && (e.message ?? '').isNotEmpty ? e.message : 'maintenance.plan.err_update'.tr();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final info = makeFrequencyLookup(widget.frequencies)(_s.frequency);
    final health = procedureHealth(_s, widget.procedureCatalog);
    final dirty = _patch.isNotEmpty;
    final notRunning = _s.status != 'active';
    final usable = isProcedureUsable(_procedureId, widget.procedureCatalog);
    final procedureLabel = usable ? widget.procedureCatalog.firstWhere((p) => p.definitionId == _procedureId).label : null;
    final assignee = widget.members.where((m) => m.userId == _assigneeId).firstOrNull?.displayName ?? (_assigneeId == _s.assigneeId ? _s.assigneeName : null);
    final problem = _choiceProblem;
    final startIso = _s.startDate.length >= 10 ? _s.startDate.substring(0, 10) : '';

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Column(children: [
        _sheetHeader(context, 'maintenance.plan.edit_title'.tr(), '${widget.assetName} · ${_s.assetCode} · ${_s.code}'),
        const Divider(height: 1),
        Expanded(
          child: ListView(padding: const EdgeInsets.all(16), children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: AppColors.slate100, borderRadius: BorderRadius.circular(8)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _fixed('maintenance.plan.f_frequency'.tr(), info.cycle == null ? info.label : '${info.label} · ${maintTx(info.cycle!).toLowerCase()}'),
                const SizedBox(height: 6),
                _fixed('maintenance.plan.f_start'.tr(), isValidDayISO(startIso) ? _dmy(startIso) : '—'),
                const SizedBox(height: 8),
                Text('maintenance.plan.edit_fixed_note'.tr(), style: const TextStyle(fontSize: 11.5, color: AppColors.slate500, height: 1.35)),
              ]),
            ),
            if (needsProcedureRepick(health)) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: WebPalette.danger50Xfef2f2, borderRadius: BorderRadius.circular(8), border: Border.all(color: WebPalette.danger100Xfecaca)),
                child: Text(
                  health == 'archived' ? 'maintenance.plan.edit_repick_archived'.tr() : 'maintenance.plan.edit_repick_missing'.tr(),
                  style: const TextStyle(fontSize: 12.5, color: maintRed, height: 1.35),
                ),
              ),
            ],
            const SizedBox(height: 14),
            MaintPickerField(
              label: 'maintenance.plan.f_procedure'.tr(),
              value: procedureLabel,
              placeholder: _procedureId.isNotEmpty && !usable ? 'maintenance.plan.procedure_repick'.tr() : 'maintenance.plan.procedure_none_attach'.tr(),
              error: problem == null ? null : maintTx(problem),
              hint: _procedureId.isNotEmpty ? 'maintenance.plan.procedure_hint_on'.tr() : 'maintenance.plan.procedure_hint_off_edit'.tr(),
              enabled: !_busy,
              onTap: _pickProcedure,
            ),
            const SizedBox(height: 14),
            MaintPickerField(
              label: 'maintenance.plan.f_assignee'.tr(),
              value: assignee,
              placeholder: 'maintenance.plan.assignee_none'.tr(),
              hint: 'maintenance.plan.assignee_hint_edit'.tr(),
              enabled: !_busy && widget.members.isNotEmpty,
              onTap: _pickAssignee,
            ),
            const SizedBox(height: 14),
            _label('maintenance.plan.f_priority'.tr()),
            const SizedBox(height: 6),
            _priorityChooser(_priority, (p) => setState(() => _priority = p), enabled: !_busy),
            if (notRunning)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _resume,
                onChanged: _busy ? null : (v) => setState(() => _resume = v),
                title: Text(_s.status == 'draft' ? 'maintenance.plan.resume_draft'.tr() : 'maintenance.plan.resume_paused'.tr(),
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                subtitle: Text('maintenance.plan.resume_hint'.tr(), style: const TextStyle(fontSize: 12)),
              ),
            if (_serverError != null)
              Container(
                margin: const EdgeInsets.only(top: 8),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: WebPalette.danger50Xfef2f2, borderRadius: BorderRadius.circular(8), border: Border.all(color: WebPalette.danger100Xfecaca)),
                child: Text(_serverError!, style: const TextStyle(fontSize: 12.5, color: maintRed)),
              ),
          ]),
        ),
        const Divider(height: 1),
        Padding(
          padding: const EdgeInsets.all(12),
          child: Row(children: [
            Expanded(child: OutlinedButton(onPressed: _busy ? null : () => Navigator.pop(context, false), child: Text('maintenance.occ.cancel'.tr()))),
            const SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: FilledButton(
                style: FilledButton.styleFrom(backgroundColor: maintBlue, foregroundColor: Colors.white),
                onPressed: (_busy || !dirty || problem != null) ? null : _submit,
                child: _busy
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : Text('maintenance.plan.edit_submit'.tr()),
              ),
            ),
          ]),
        ),
      ]),
    );
  }

  Widget _fixed(String k, String v) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(width: 100, child: Text(k, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.slate500))),
        Expanded(child: Text(v, style: const TextStyle(fontSize: 13, color: WebPalette.neutral900))),
      ]);
}
