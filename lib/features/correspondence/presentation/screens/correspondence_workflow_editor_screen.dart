import 'package:flutter/material.dart';
import '../../../../core/i18n/app_i18n.dart';
import '../../domain/models/correspondence_models.dart';
import '../../domain/repositories/i_correspondence_repository.dart';
import '../../utils/correspondence_config_logic.dart';
import '../utils/correspondence_error.dart';
import '../widgets/config/config_fields.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Thêm / sửa một quy trình duyệt công văn (web `WorkflowDialog`): tên, điều kiện áp dụng, ô đầu, các bước ở giữa
/// (phòng ban xử lý, văn thư kiểm tra, lãnh đạo duyệt / bút phê) và ô cuối. Giữ nguyên mọi trường lạ của bước khi lưu.
class CorrespondenceWorkflowEditorScreen extends StatefulWidget {
  final String direction;
  final WorkflowModel? workflow;
  final CorrespondenceDirectory directory;
  final List<CatalogItem> catalog;
  final ICorrespondenceRepository repository;

  const CorrespondenceWorkflowEditorScreen({
    super.key,
    required this.direction,
    required this.workflow,
    required this.directory,
    required this.catalog,
    required this.repository,
  });

  @override
  State<CorrespondenceWorkflowEditorScreen> createState() => _CorrespondenceWorkflowEditorScreenState();
}

class _CorrespondenceWorkflowEditorScreenState extends State<CorrespondenceWorkflowEditorScreen> {
  late final TextEditingController _name;
  late final TextEditingController _description;
  late final TextEditingController _startName;
  late final TextEditingController _endName;
  late bool _isActive;
  late bool _isDefault;
  late bool _autoStart;
  late bool _autoEnd;
  late bool _archive;
  Map<String, dynamic>? _endActor;
  late Map<String, dynamic> _conditions;
  late List<Map<String, dynamic>> _steps;
  late final String _initialJson;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final w = widget.workflow;
    _name = TextEditingController(text: w?.name ?? '');
    _description = TextEditingController(text: w?.description ?? '');
    _startName = TextEditingController(text: w?.startName ?? '');
    _endName = TextEditingController(text: w?.endName ?? '');
    _isActive = w?.isActive ?? true;
    _isDefault = w?.isDefault ?? false;
    _autoStart = w?.autoStart ?? false;
    _autoEnd = w?.autoEnd ?? false;
    _archive = w?.archive ?? true;
    _endActor = w?.raw['endActor'] is Map ? Map<String, dynamic>.from(w!.raw['endActor'] as Map) : null;
    _conditions = w?.conditions != null ? Map<String, dynamic>.from(w!.conditions!) : <String, dynamic>{};
    _steps = w != null ? w.steps.map((s) => Map<String, dynamic>.from(s.raw)).toList() : CorrespondenceConfigLogic.starterSteps(widget.direction);
    _initialJson = _body().toString();
  }

  @override
  void dispose() {
    for (final c in [_name, _description, _startName, _endName]) {
      c.dispose();
    }
    super.dispose();
  }

  Map<String, dynamic> _body() => CorrespondenceConfigLogic.workflowBody({
        'name': _name.text,
        'description': _description.text,
        'isActive': _isActive,
        'isDefault': _isDefault,
        'startName': _startName.text,
        'endName': _endName.text,
        'autoStart': _autoStart,
        'endActor': _endActor,
        'autoEnd': _autoEnd,
        'archive': _archive,
        'conditions': _conditions,
        'steps': _steps,
      }, widget.direction);

  bool get _dirty => _body().toString() != _initialJson;
  bool get _valid => _name.text.trim().isNotEmpty && _steps.every((s) => (s['name'] ?? '').toString().trim().isNotEmpty);

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.repository.saveWorkflow(widget.workflow?.id, _body());
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = correspondenceErrorMessage(e, 'correspondence.config.workflow_save_failed'.tr());
        });
      }
    }
  }

  Future<bool> _confirmLeave() async {
    if (!_dirty || _busy) return true;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('correspondence.config.discard_title'.tr()),
        content: Text('correspondence.config.discard_note'.tr()),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('correspondence.config.keep_editing'.tr())),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text('correspondence.config.discard'.tr(), style: const TextStyle(color: WebPalette.danger500))),
        ],
      ),
    );
    return ok == true;
  }

  List<ConfigOption> get _unitOptions => [for (final u in widget.directory.units) ConfigOption(u.id, u.name, u.path)];
  List<ConfigOption> get _positionOptions => [
        for (final p in widget.directory.positions) ConfigOption(p.id, p.name, p.holderNames.isEmpty ? 'correspondence.config.position_empty'.tr() : p.holderNames.join(', ')),
      ];
  List<ConfigOption> get _peopleOptions => [for (final p in widget.directory.people) ConfigOption(p.userId, p.name, p.department)];

  void _patchStep(int index, Map<String, dynamic> patch, {List<String> remove = const []}) {
    setState(() {
      final step = {..._steps[index], ...patch};
      for (final key in remove) {
        step.remove(key);
      }
      _steps[index] = step;
    });
  }

  void _moveStep(int index, int delta) {
    final target = index + delta;
    if (target < 0 || target >= _steps.length) return;
    setState(() {
      final step = _steps.removeAt(index);
      _steps.insert(target, step);
    });
  }

  @override
  Widget build(BuildContext context) {
    final incoming = widget.direction == 'incoming';
    final labels = CorrespondenceConfigLogic.flowLabels(direction: widget.direction, startName: _startName.text, endName: _endName.text, steps: _steps);
    return PopScope(
      canPop: !_dirty || _busy,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final leave = await _confirmLeave();
        if (leave && context.mounted) Navigator.pop(context);
      },
      child: Scaffold(
        backgroundColor: WebPalette.neutral50,
        appBar: AppBar(
          title: Text(
            '${widget.workflow == null ? 'common.add'.tr() : 'common.edit'.tr()} ${incoming ? 'correspondence.config.workflow_incoming_noun'.tr() : 'correspondence.config.workflow_outgoing_noun'.tr()}',
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
          ),
          actions: [
            TextButton(
              onPressed: _dirty && _valid && !_busy ? _save : null,
              child: _busy ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : Text('common.save'.tr(), style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.all(12),
          children: [
            TextField(
              controller: _name,
              maxLength: 160,
              enabled: !_busy,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(labelText: '${'correspondence.config.workflow_name'.tr()} *', isDense: true, counterText: '', border: const OutlineInputBorder()),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _description,
              maxLength: 2000,
              maxLines: 2,
              enabled: !_busy,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(labelText: 'correspondence.config.description'.tr(), isDense: true, counterText: '', border: const OutlineInputBorder()),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text('correspondence.config.active'.tr(), style: const TextStyle(fontSize: 13)),
              value: _isActive,
              onChanged: _busy ? null : (v) => setState(() => _isActive = v),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text(
                'correspondence.config.workflow_default_note'.tr(args: {'noun': incoming ? 'correspondence.config.register_incoming_noun'.tr() : 'correspondence.config.register_outgoing_noun'.tr()}),
                style: const TextStyle(fontSize: 13),
              ),
              value: _isDefault,
              onChanged: _busy ? null : (v) => setState(() => _isDefault = v),
            ),
            _section('correspondence.config.applies_when_title'.tr(), [
              ..._conditionFields(_conditions, (next) => setState(() => _conditions = next), prefix: 'correspondence.config.applies_when'.tr()),
              Text('correspondence.config.applies_when_hint'.tr(), style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral500)),
            ]),
            Container(
              margin: const EdgeInsets.symmetric(vertical: 8),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: WebPalette.neutral100Xeff6ff, borderRadius: BorderRadius.circular(8)),
              child: Wrap(
                spacing: 4,
                runSpacing: 2,
                children: [
                  for (var i = 0; i < labels.length; i++) ...[
                    Text(labels[i], style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: WebPalette.info800X1e3a8a)),
                    if (i < labels.length - 1) const Icon(LucideIcons.arrowRight, size: 13, color: WebPalette.neutral500),
                  ],
                ],
              ),
            ),
            if (widget.directory.units.isEmpty && widget.directory.people.isEmpty)
              Padding(padding: const EdgeInsets.only(bottom: 8), child: Text('correspondence.config.org_degraded'.tr(), style: const TextStyle(fontSize: 12, color: WebPalette.warning700Xb45309))),
            _section('${'correspondence.config.start_cell'.tr()} · ${incoming ? 'correspondence.config.start_incoming_sub'.tr() : 'correspondence.config.start_outgoing_sub'.tr()}', [
              TextField(
                controller: _startName,
                maxLength: 160,
                enabled: !_busy,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(labelText: 'correspondence.config.start_name'.tr(), hintText: labels.first, isDense: true, counterText: '', border: const OutlineInputBorder()),
              ),
              if (incoming)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: Text('correspondence.config.auto_start'.tr(), style: const TextStyle(fontSize: 13)),
                  value: _autoStart,
                  onChanged: _busy ? null : (v) => setState(() => _autoStart = v),
                ),
              _assignNextSwitch(-1),
            ]),
            if (_steps.isEmpty) Padding(padding: const EdgeInsets.all(8), child: Text('correspondence.config.no_steps'.tr(), style: const TextStyle(color: WebPalette.neutral500))),
            for (var i = 0; i < _steps.length; i++) _stepCard(i, labels),
            Wrap(
              spacing: 8,
              children: [
                for (final type in CorrespondenceConfigLogic.stepTypes)
                  OutlinedButton.icon(
                    onPressed: _busy || _steps.length >= CorrespondenceConfigLogic.maxWorkflowSteps
                        ? null
                        : () => setState(() => _steps.add(CorrespondenceConfigLogic.blankStep(type, _steps.length))),
                    icon: const Icon(LucideIcons.plus, size: 16),
                    label: Text(CorrespondenceConfigLogic.stepTypeLabel(type), style: const TextStyle(fontSize: 12)),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            _section('${'correspondence.config.end_cell'.tr()} · ${incoming ? 'correspondence.config.end_incoming_sub'.tr() : 'correspondence.config.end_outgoing_sub'.tr()}', [
              TextField(
                controller: _endName,
                maxLength: 160,
                enabled: !_busy,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(labelText: 'correspondence.config.end_name'.tr(), hintText: labels.last, isDense: true, counterText: '', border: const OutlineInputBorder()),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: Text(incoming ? 'correspondence.config.auto_end_incoming'.tr() : 'correspondence.config.auto_end_outgoing'.tr(), style: const TextStyle(fontSize: 13)),
                value: _autoEnd,
                onChanged: _busy ? null : (v) => setState(() => _autoEnd = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: Text('correspondence.config.archive'.tr(), style: const TextStyle(fontSize: 13)),
                value: _archive,
                onChanged: _busy ? null : (v) => setState(() => _archive = v),
              ),
              if (!_autoEnd) ...[
                ConfigSelectField(
                  label: 'correspondence.config.end_actor'.tr(),
                  options: [
                    ConfigOption('clerk', 'correspondence.config.clerk'.tr()),
                    for (final t in CorrespondenceConfigLogic.endRuleTypes) ConfigOption(t, CorrespondenceConfigLogic.approverRuleLabels[t]!),
                  ],
                  value: (_endActor?['type'] ?? 'clerk').toString(),
                  onChanged: (v) => setState(() {
                    _endActor = (v == null || v == 'clerk') ? null : CorrespondenceConfigLogic.ruleFor(v, _endActor ?? {'type': 'handling_unit_heads'});
                  }),
                  enabled: !_busy,
                ),
                if (_endActor != null) ..._ruleDetail(_endActor!, (rule) => setState(() => _endActor = rule)),
              ],
            ]),
            if (_error != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(_error!, style: const TextStyle(fontSize: 12.5, color: WebPalette.danger500))),
            const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }

  Widget _section(String title, List<Widget> children) {
    return Container(
      margin: const EdgeInsets.only(top: 8, bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10), border: Border.all(color: WebPalette.neutral200)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          for (final c in children) Padding(padding: const EdgeInsets.only(bottom: 8), child: c),
        ],
      ),
    );
  }

  Widget _assignNextSwitch(int index) {
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      dense: true,
      title: Text(
        'correspondence.config.assign_next'.tr(args: {'who': index < 0 ? 'correspondence.config.who_clerk'.tr() : 'correspondence.config.who_step_actor'.tr()}),
        style: const TextStyle(fontSize: 13),
      ),
      value: CorrespondenceConfigLogic.assignsNext(_steps, index),
      onChanged: _busy || (!CorrespondenceConfigLogic.assignsNext(_steps, index) && _steps.length >= CorrespondenceConfigLogic.maxWorkflowSteps)
          ? null
          : (v) => setState(() => _steps = CorrespondenceConfigLogic.setAssignsNext(_steps, index, v)),
    );
  }

  /// Ba ô chọn điều kiện theo loại văn bản, độ khẩn, độ mật.
  List<Widget> _conditionFields(Map<String, dynamic> value, ValueChanged<Map<String, dynamic>> onChanged, {required String prefix}) {
    const fields = [('kinds', 'letter_type'), ('urgency', 'urgency'), ('confidentiality', 'confidentiality')];
    String label(String kind) {
      switch (kind) {
        case 'urgency':
          return 'correspondence.intake_dialog.urgency_label'.tr();
        case 'confidentiality':
          return 'correspondence.intake_dialog.confidentiality_label'.tr();
        default:
          return 'correspondence.intake_dialog.kind_label'.tr();
      }
    }

    return [
      for (final (field, kind) in fields)
        ConfigMultiField(
          label: '$prefix: ${label(kind).toLowerCase()}',
          options: [for (final c in widget.catalog.where((c) => c.kind == kind && c.isActive)) ConfigOption(c.code, c.name)],
          values: (value[field] as List?)?.map((e) => e.toString()).toList() ?? const [],
          enabled: !_busy,
          onChanged: (values) {
            final next = Map<String, dynamic>.from(value);
            if (values.isEmpty) {
              next.remove(field);
            } else {
              next[field] = values;
            }
            onChanged(next);
          },
        ),
    ];
  }

  /// Chi tiết một luật người duyệt: nhóm để người trình chọn, danh sách người, chức danh hay đơn vị.
  List<Widget> _ruleDetail(Map<String, dynamic> rule, ValueChanged<Map<String, dynamic>> onChange) {
    switch (rule['type']) {
      case 'choose':
        final pool = (rule['pool'] ?? 'leaders').toString();
        return [
          ConfigSelectField(
            label: 'correspondence.config.choose_pool'.tr(),
            options: [
              ConfigOption('leaders', 'correspondence.config.pool_leaders'.tr()),
              ConfigOption('positions', 'correspondence.config.pool_positions'.tr()),
              ConfigOption('units', 'correspondence.config.pool_units'.tr()),
            ],
            value: pool,
            onChanged: (v) => onChange(v == 'positions' || v == 'units' ? {'type': 'choose', 'pool': v, 'ids': <String>[]} : {'type': 'choose', 'pool': 'leaders'}),
            enabled: !_busy,
          ),
          if (pool != 'leaders') ...[
            const SizedBox(height: 8),
            ConfigMultiField(
              label: pool == 'positions' ? 'correspondence.config.positions'.tr() : 'correspondence.config.units'.tr(),
              options: pool == 'positions' ? _positionOptions : _unitOptions,
              values: (rule['ids'] as List?)?.map((e) => e.toString()).toList() ?? const [],
              onChanged: (ids) => onChange({...rule, 'ids': ids}),
              enabled: !_busy,
            ),
          ],
        ];
      case 'users':
        return [
          ConfigMultiField(
            label: 'correspondence.config.users'.tr(),
            options: _peopleOptions,
            values: (rule['userIds'] as List?)?.map((e) => e.toString()).toList() ?? const [],
            onChanged: (ids) => onChange({'type': 'users', 'userIds': ids}),
            required: true,
            enabled: !_busy,
          ),
        ];
      case 'positions':
        return [
          ConfigMultiField(
            label: 'correspondence.config.positions'.tr(),
            options: _positionOptions,
            values: (rule['positionIds'] as List?)?.map((e) => e.toString()).toList() ?? const [],
            onChanged: (ids) => onChange({'type': 'positions', 'positionIds': ids}),
            required: true,
            enabled: !_busy,
          ),
        ];
      case 'unit_heads':
        return [
          ConfigMultiField(
            label: 'correspondence.config.units'.tr(),
            options: _unitOptions,
            values: (rule['unitIds'] as List?)?.map((e) => e.toString()).toList() ?? const [],
            onChanged: (ids) => onChange({'type': 'unit_heads', 'unitIds': ids}),
            required: true,
            enabled: !_busy,
          ),
        ];
      default:
        return const [];
    }
  }

  Widget _stepCard(int index, List<String> labels) {
    final step = _steps[index];
    final type = (step['type'] ?? 'approve').toString();
    final approver = step['approver'] is Map ? Map<String, dynamic>.from(step['approver'] as Map) : null;
    final condition = step['condition'] is Map ? Map<String, dynamic>.from(step['condition'] as Map) : null;
    final mode = condition == null ? 'always' : (condition['skip'] == true ? 'skip' : 'only');
    final units = (step['units'] as List?)?.whereType<Map>().map((e) => (unitId: (e['unitId'] ?? '').toString(), role: (e['role'] ?? 'lead').toString())).toList() ?? const [];
    final rejectTo = (step['rejectTo'] ?? 'previous-step').toString();
    return Container(
      key: ValueKey(step['key']),
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10), border: Border.all(color: WebPalette.neutral300)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'correspondence.config.step_n'.tr(args: {'n': index + 1, 'type': CorrespondenceConfigLogic.stepTypeLabel(type)}),
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
                ),
              ),
              IconButton(icon: const Icon(LucideIcons.arrowUp, size: 18), onPressed: index == 0 || _busy ? null : () => _moveStep(index, -1)),
              IconButton(icon: const Icon(LucideIcons.arrowDown, size: 18), onPressed: index == _steps.length - 1 || _busy ? null : () => _moveStep(index, 1)),
              IconButton(icon: const Icon(LucideIcons.x, size: 18, color: WebPalette.danger500), onPressed: _busy ? null : () => setState(() => _steps.removeAt(index))),
            ],
          ),
          ConfigSelectField(
            label: 'correspondence.config.step_type'.tr(),
            required: true,
            options: [for (final t in CorrespondenceConfigLogic.stepTypes) ConfigOption(t, CorrespondenceConfigLogic.stepTypeLabel(t))],
            value: type,
            onChanged: (v) => v == null ? null : setState(() => _steps[index] = CorrespondenceConfigLogic.changeStepType(step, v, index)),
            enabled: !_busy,
          ),
          const SizedBox(height: 10),
          TextFormField(
            key: ValueKey('name-${step['key']}-$type'),
            initialValue: (step['name'] ?? '').toString(),
            maxLength: 160,
            enabled: !_busy,
            onChanged: (v) {
              _steps[index] = {...step, 'name': v};
              setState(() {});
            },
            decoration: InputDecoration(labelText: '${'correspondence.config.step_name'.tr()} *', isDense: true, counterText: '', border: const OutlineInputBorder()),
          ),
          const SizedBox(height: 10),
          if (type == 'approve' && approver != null) ...[
            ConfigSelectField(
              label: 'correspondence.config.approver'.tr(),
              required: true,
              options: [for (final e in CorrespondenceConfigLogic.approverRuleLabels.entries) ConfigOption(e.key, e.value)],
              value: (approver['type'] ?? 'choose').toString(),
              onChanged: (v) => v == null ? null : _patchStep(index, {'approver': CorrespondenceConfigLogic.ruleFor(v, approver)}),
              enabled: !_busy,
            ),
            const SizedBox(height: 8),
            ..._ruleDetail(approver, (rule) => _patchStep(index, {'approver': rule})),
            const SizedBox(height: 8),
            ConfigSelectField(
              label: 'correspondence.config.approve_mode'.tr(),
              options: [
                ConfigOption('any', 'correspondence.config.mode_any'.tr()),
                ConfigOption('all', 'correspondence.config.mode_all'.tr()),
              ],
              value: step['mode'] == 'all' ? 'all' : 'any',
              onChanged: (v) => v == 'all' ? _patchStep(index, {'mode': 'all'}) : _patchStep(index, {}, remove: ['mode']),
              enabled: !_busy,
            ),
            _assignNextSwitch(index),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text('correspondence.config.directs'.tr(), style: const TextStyle(fontSize: 13)),
              value: step['directs'] == true,
              onChanged: _busy ? null : (v) => v ? _patchStep(index, {'directs': true}) : _patchStep(index, {}, remove: ['directs']),
            ),
            if (CorrespondenceConfigLogic.directsWithoutProcess(_steps, index))
              Text('correspondence.config.directs_warning'.tr(), style: const TextStyle(fontSize: 11.5, color: WebPalette.warning700Xb45309)),
          ] else if (type == 'process') ...[
            ConfigMultiField(
              label: 'correspondence.config.fixed_units'.tr(),
              options: _unitOptions,
              values: units.map((u) => u.unitId).toList(),
              onChanged: (ids) {
                if (ids.isEmpty) {
                  _patchStep(index, {}, remove: ['units', 'lockUnits']);
                } else {
                  _patchStep(index, {
                    'units': [
                      for (var k = 0; k < ids.length; k++)
                        {'unitId': ids[k], 'role': units.where((u) => u.unitId == ids[k]).firstOrNull?.role ?? (k == 0 ? 'lead' : 'support')},
                    ],
                  });
                }
              },
              enabled: !_busy,
            ),
            if (units.isNotEmpty)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: Text('correspondence.config.lock_units'.tr(), style: const TextStyle(fontSize: 13)),
                value: step['lockUnits'] == true,
                onChanged: _busy ? null : (v) => v ? _patchStep(index, {'lockUnits': true}) : _patchStep(index, {}, remove: ['lockUnits']),
              ),
            const SizedBox(height: 8),
            ConfigSelectField(
              label: 'correspondence.config.process_done_when'.tr(),
              options: [
                ConfigOption('all', 'correspondence.config.process_all'.tr()),
                ConfigOption('lead', 'correspondence.config.process_lead'.tr()),
              ],
              value: step['mode'] == 'lead' ? 'lead' : 'all',
              onChanged: (v) => v == 'lead' ? _patchStep(index, {'mode': 'lead'}) : _patchStep(index, {}, remove: ['mode']),
              enabled: !_busy,
            ),
          ] else ...[
            ConfigSelectField(
              label: 'correspondence.config.check_actor'.tr(),
              options: [
                ConfigOption('clerk', 'correspondence.config.clerk_settings'.tr()),
                for (final e in CorrespondenceConfigLogic.approverRuleLabels.entries) ConfigOption(e.key, e.value),
              ],
              value: (approver?['type'] ?? 'clerk').toString(),
              onChanged: (v) => (v == null || v == 'clerk')
                  ? _patchStep(index, {}, remove: ['approver'])
                  : _patchStep(index, {'approver': CorrespondenceConfigLogic.ruleFor(v, approver ?? {'type': 'handling_unit_heads'})}),
              enabled: !_busy,
            ),
            if (approver != null) ...[const SizedBox(height: 8), ..._ruleDetail(approver, (rule) => _patchStep(index, {'approver': rule}))],
            _assignNextSwitch(index),
          ],
          const SizedBox(height: 8),
          ConfigSelectField(
            label: 'correspondence.config.step_runs'.tr(),
            options: [
              ConfigOption('always', 'correspondence.config.runs_always'.tr()),
              ConfigOption('only', 'correspondence.config.runs_only'.tr()),
              ConfigOption('skip', 'correspondence.config.runs_skip'.tr()),
            ],
            value: mode,
            onChanged: (v) {
              if (v == null || v == 'always') {
                _patchStep(index, {}, remove: ['condition']);
              } else {
                final next = <String, dynamic>{...?condition};
                if (v == 'skip') {
                  next['skip'] = true;
                } else {
                  next.remove('skip');
                }
                _patchStep(index, {'condition': next});
              }
            },
            enabled: !_busy,
          ),
          if (condition != null) ...[
            const SizedBox(height: 8),
            ..._conditionFields(condition, (next) => _patchStep(index, {'condition': {...next, if (condition['skip'] == true) 'skip': true}}),
                prefix: condition['skip'] == true ? 'correspondence.config.skip_when'.tr() : 'correspondence.config.only_when'.tr()),
          ],
          const SizedBox(height: 8),
          if (type == 'process')
            Text('correspondence.config.process_return_note'.tr(), style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral500))
          else
            ConfigSelectField(
              label: 'correspondence.config.reject_to'.tr(),
              options: [
                ConfigOption('previous-step', 'correspondence.config.reject_previous'.tr(), index == 0 ? labels.first : (_steps[index - 1]['name'] ?? '').toString()),
                ConfigOption('handlers', widget.direction == 'incoming' ? 'correspondence.config.reject_handlers_incoming'.tr() : 'correspondence.config.reject_handlers_outgoing'.tr()),
                ConfigOption('clerk', 'correspondence.config.clerk'.tr()),
              ],
              value: rejectTo,
              onChanged: (v) => v == null || v == 'previous-step' ? _patchStep(index, {}, remove: ['rejectTo']) : _patchStep(index, {'rejectTo': v}),
              enabled: !_busy,
            ),
          const SizedBox(height: 10),
          TextFormField(
            key: ValueKey('due-${step['key']}'),
            initialValue: step['dueDays']?.toString() ?? '',
            enabled: !_busy,
            keyboardType: TextInputType.number,
            onChanged: (v) {
              final n = int.tryParse(v.trim());
              if (n == null) {
                _steps[index] = {...step}..remove('dueDays');
              } else {
                _steps[index] = {...step, 'dueDays': n.clamp(0, 365)};
              }
              setState(() {});
            },
            decoration: InputDecoration(labelText: 'correspondence.config.step_due_days'.tr(), hintText: 'correspondence.config.by_letter_due'.tr(), isDense: true, border: const OutlineInputBorder()),
          ),
        ],
      ),
    );
  }
}
