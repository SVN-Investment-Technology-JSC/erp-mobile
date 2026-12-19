import 'package:flutter/material.dart';
import '../../../../../core/i18n/app_i18n.dart';
import '../../../domain/models/correspondence_models.dart';
import '../../../domain/repositories/i_correspondence_repository.dart';
import '../../utils/correspondence_error.dart';
import 'config_fields.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Cấu hình sổ văn thư (web `SettingsView`): người làm văn thư, ký hiệu cơ quan / đơn vị, tiền tố số hồ sơ,
/// hạn xử lý mặc định, ủy quyền duyệt, cách giao phòng ban. Đổi ký hiệu chỉ áp dụng cho số cấp sau khi lưu.
class ConfigSettingsSection extends StatefulWidget {
  final CorrespondenceSettings settings;
  final CorrespondenceDirectory directory;
  final bool canConfigure;
  final bool canManageDelegations;
  final ICorrespondenceRepository repository;
  final Future<void> Function() onSaved;

  static const int maxClerks = 10;
  static const int maxDelegations = 50;

  const ConfigSettingsSection({
    super.key,
    required this.settings,
    required this.directory,
    required this.canConfigure,
    required this.canManageDelegations,
    required this.repository,
    required this.onSaved,
  });

  @override
  State<ConfigSettingsSection> createState() => _ConfigSettingsSectionState();
}

class _ConfigSettingsSectionState extends State<ConfigSettingsSection> {
  late CorrespondenceSettings _form;
  late final TextEditingController _orgCode;
  late final TextEditingController _archivePrefix;
  late final TextEditingController _dueDays;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _form = widget.settings;
    _orgCode = TextEditingController(text: _form.orgCode);
    _archivePrefix = TextEditingController(text: _form.archivePrefix);
    _dueDays = TextEditingController(text: '${_form.defaultDueDays}');
  }

  @override
  void didUpdateWidget(covariant ConfigSettingsSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.settings != widget.settings) {
      _form = widget.settings;
      _orgCode.text = _form.orgCode;
      _archivePrefix.text = _form.archivePrefix;
      _dueDays.text = '${_form.defaultDueDays}';
    }
  }

  @override
  void dispose() {
    _orgCode.dispose();
    _archivePrefix.dispose();
    _dueDays.dispose();
    super.dispose();
  }

  CorrespondenceSettings get _current => _form.copyWith(
        orgCode: _orgCode.text,
        archivePrefix: _archivePrefix.text,
        defaultDueDays: int.tryParse(_dueDays.text.trim()) ?? _form.defaultDueDays,
      );

  bool get _dirty => _current.toJson().toString() != widget.settings.toJson().toString();

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.repository.saveSettings(_current.toJson());
      await widget.onSaved();
      if (mounted) {
        setState(() => _busy = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('correspondence.config.settings_saved'.tr()), behavior: SnackBarBehavior.floating));
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = correspondenceErrorMessage(e, 'correspondence.config.settings_failed'.tr());
        });
      }
    }
  }

  Future<void> _pickDate(String current, ValueChanged<String> onPicked) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime.tryParse(current) ?? now,
      firstDate: DateTime(now.year - 5),
      lastDate: DateTime(now.year + 10),
    );
    if (picked != null) onPicked(CorrespondenceDateUtils.localToday(picked));
  }

  @override
  Widget build(BuildContext context) {
    final people = widget.directory.people;
    final nameOf = {for (final p in people) p.userId: p.name};
    final peopleOptions = [for (final p in people) ConfigOption(p.userId, p.name, p.department)];
    final canEdit = widget.canConfigure && !_busy;
    final today = CorrespondenceDateUtils.localToday();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('correspondence.config.settings_title'.tr(), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
            Text('correspondence.config.settings_note'.tr(), style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral500)),
            const SizedBox(height: 12),
            if (widget.canConfigure) ...[
              ConfigMultiField(
                label: 'correspondence.config.clerks'.tr(),
                options: peopleOptions,
                values: _form.clerkUserIds,
                onChanged: (v) => setState(() => _form = _form.copyWith(clerkUserIds: v.take(ConfigSettingsSection.maxClerks).toList())),
                enabled: canEdit,
              ),
              Text('correspondence.config.clerks_hint'.tr(args: {'max': ConfigSettingsSection.maxClerks}), style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral500)),
              const SizedBox(height: 12),
              TextField(
                controller: _orgCode,
                enabled: canEdit,
                maxLength: 20,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(labelText: 'correspondence.config.org_code'.tr(), hintText: 'SVN', isDense: true, counterText: '', border: const OutlineInputBorder()),
              ),
              const SizedBox(height: 12),
              _UnitCodes(
                codes: _form.unitCodes,
                units: widget.directory.units,
                enabled: canEdit,
                onChanged: (v) => setState(() => _form = _form.copyWith(unitCodes: v)),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _archivePrefix,
                      enabled: canEdit,
                      maxLength: 20,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(labelText: '${'correspondence.config.archive_prefix'.tr()} *', isDense: true, counterText: '', border: const OutlineInputBorder()),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _dueDays,
                      enabled: canEdit,
                      keyboardType: TextInputType.number,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(labelText: 'correspondence.config.default_due'.tr(), isDense: true, border: const OutlineInputBorder()),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
            ],
            Text('correspondence.config.delegations'.tr(), style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
            if (!widget.canManageDelegations)
              Text('correspondence.config.delegations_denied'.tr(), style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral500)),
            for (var i = 0; i < _form.delegations.length; i++) _delegationRow(i, peopleOptions, nameOf, today),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: !widget.canManageDelegations || _busy || _form.delegations.length >= ConfigSettingsSection.maxDelegations
                    ? null
                    : () => setState(() => _form = _form.copyWith(delegations: [..._form.delegations, CorrespondenceDelegation(fromDate: today, toDate: today)])),
                icon: const Icon(LucideIcons.plus, size: 18),
                label: Text('correspondence.config.delegation_add'.tr()),
              ),
            ),
            if (widget.canConfigure) ...[
              const SizedBox(height: 8),
              ConfigSelectField(
                label: 'correspondence.config.dispatch_mode'.tr(),
                options: [
                  ConfigOption('all', 'correspondence.config.dispatch_all'.tr()),
                  ConfigOption('handler', 'correspondence.config.dispatch_handler'.tr()),
                ],
                value: _form.dispatchMode,
                onChanged: (v) => setState(() => _form = _form.copyWith(dispatchMode: v ?? 'all')),
                enabled: canEdit,
              ),
            ],
            if (_error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_error!, style: const TextStyle(fontSize: 12, color: WebPalette.danger500))),
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerRight,
              child: ElevatedButton(
                onPressed: _dirty && !_busy && _archivePrefix.text.trim().isNotEmpty && (widget.canConfigure || widget.canManageDelegations) ? _save : null,
                child: _busy ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : Text('correspondence.config.settings_save'.tr()),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _delegationRow(int index, List<ConfigOption> people, Map<String, String> nameOf, String today) {
    final d = _form.delegations[index];
    final active = d.fromDate.compareTo(today) <= 0 && today.compareTo(d.toDate) <= 0;
    void update(CorrespondenceDelegation next) => setState(() {
          final list = [..._form.delegations];
          list[index] = next;
          _form = _form.copyWith(delegations: list);
        });
    final enabled = widget.canManageDelegations && !_busy;
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(border: Border.all(color: WebPalette.neutral200), borderRadius: BorderRadius.circular(8)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: ConfigSelectField(
                  label: 'correspondence.config.delegation_from_user'.tr(),
                  options: people,
                  value: d.fromUserId.isEmpty ? null : d.fromUserId,
                  onChanged: (v) => update(d.copyWith(fromUserId: v ?? '')),
                  enabled: enabled,
                ),
              ),
              IconButton(
                icon: const Icon(LucideIcons.x, size: 18, color: WebPalette.danger500),
                onPressed: enabled ? () => setState(() => _form = _form.copyWith(delegations: [..._form.delegations]..removeAt(index))) : null,
              ),
            ],
          ),
          const SizedBox(height: 8),
          ConfigSelectField(
            label: 'correspondence.config.delegation_to_user'.tr(),
            options: people.where((p) => p.value != d.fromUserId).toList(),
            value: d.toUserId.isEmpty ? null : d.toUserId,
            onChanged: (v) => update(d.copyWith(toUserId: v ?? '')),
            enabled: enabled,
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: enabled ? () => _pickDate(d.fromDate, (v) => update(d.copyWith(fromDate: v, toDate: d.toDate.compareTo(v) < 0 ? v : d.toDate))) : null,
                  child: Text('${'correspondence.config.delegation_from'.tr()}: ${CorrespondenceDateUtils.formatDay(d.fromDate)}', style: const TextStyle(fontSize: 12.5)),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton(
                  onPressed: enabled ? () => _pickDate(d.toDate, (v) => update(d.copyWith(toDate: v.compareTo(d.fromDate) < 0 ? d.fromDate : v))) : null,
                  child: Text('${'correspondence.config.delegation_to'.tr()}: ${CorrespondenceDateUtils.formatDay(d.toDate)}', style: const TextStyle(fontSize: 12.5)),
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              d.fromUserId.isNotEmpty && d.toUserId.isNotEmpty
                  ? 'correspondence.config.delegation_summary'.tr(args: {'to': nameOf[d.toUserId] ?? '', 'from': nameOf[d.fromUserId] ?? '', 'active': active ? ' · ${'correspondence.config.delegation_active'.tr()}' : ''})
                  : 'correspondence.config.delegation_pick_people'.tr(),
              style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral500),
            ),
          ),
        ],
      ),
    );
  }
}

class _UnitCodes extends StatelessWidget {
  final List<({String unitId, String code})> codes;
  final List<OrgUnitModel> units;
  final bool enabled;
  final ValueChanged<List<({String unitId, String code})>> onChanged;

  const _UnitCodes({required this.codes, required this.units, required this.enabled, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('correspondence.config.unit_codes'.tr(), style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
        Text('correspondence.config.unit_codes_note'.tr(), style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral500)),
        for (var i = 0; i < codes.length; i++)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Row(
              children: [
                Expanded(
                  flex: 3,
                  child: ConfigSelectField(
                    label: 'correspondence.config.unit'.tr(),
                    options: [
                      for (final u in units.where((u) => u.id == codes[i].unitId || !codes.any((c) => c.unitId == u.id))) ConfigOption(u.id, u.name, u.path),
                    ],
                    value: codes[i].unitId.isEmpty ? null : codes[i].unitId,
                    onChanged: (v) => onChanged([for (var j = 0; j < codes.length; j++) j == i ? (unitId: v ?? '', code: codes[j].code) : codes[j]]),
                    enabled: enabled,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 2,
                  child: TextFormField(
                    key: ValueKey('uc-$i-${codes[i].unitId}'),
                    initialValue: codes[i].code,
                    enabled: enabled,
                    maxLength: 20,
                    onChanged: (v) => onChanged([for (var j = 0; j < codes.length; j++) j == i ? (unitId: codes[j].unitId, code: v) : codes[j]]),
                    decoration: InputDecoration(labelText: 'correspondence.config.unit_code'.tr(), isDense: true, counterText: '', border: const OutlineInputBorder()),
                  ),
                ),
                IconButton(
                  icon: const Icon(LucideIcons.x, size: 18),
                  onPressed: enabled ? () => onChanged([for (var j = 0; j < codes.length; j++) if (j != i) codes[j]]) : null,
                ),
              ],
            ),
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: enabled ? () => onChanged([...codes, (unitId: '', code: '')]) : null,
            icon: const Icon(LucideIcons.plus, size: 18),
            label: Text('correspondence.config.unit_code_add'.tr()),
          ),
        ),
      ],
    );
  }
}
