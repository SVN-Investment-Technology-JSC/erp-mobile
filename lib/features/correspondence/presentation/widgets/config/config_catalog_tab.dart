import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';
import 'package:flutter/material.dart';
import '../../../../../core/i18n/app_i18n.dart';
import '../../../data/repositories/correspondence_repository_impl.dart';
import '../../../domain/models/correspondence_models.dart';
import '../../../domain/repositories/i_correspondence_repository.dart';
import '../../../utils/correspondence_config_logic.dart';
import '../../utils/correspondence_error.dart';
import 'config_fields.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Danh mục: loại văn bản (gắn quy trình, phòng ban gợi ý), độ khẩn, độ mật (web `CatalogManager`).
class ConfigCatalogTab extends StatelessWidget {
  final CorrespondenceConfig config;
  final CorrespondenceDirectory directory;
  final bool canConfigure;
  final Future<void> Function() onChanged;
  final ICorrespondenceRepository repository;

  const ConfigCatalogTab({
    super.key,
    required this.config,
    required this.directory,
    required this.canConfigure,
    required this.onChanged,
    required this.repository,
  });

  static const _kinds = ['letter_type', 'urgency', 'confidentiality'];

  static String kindLabel(String kind) {
    switch (kind) {
      case 'urgency':
        return 'correspondence.intake_dialog.urgency_label'.tr();
      case 'confidentiality':
        return 'correspondence.intake_dialog.confidentiality_label'.tr();
      default:
        return 'correspondence.intake_dialog.kind_label'.tr();
    }
  }

  Future<void> _edit(BuildContext context, String kind, CatalogItem? item) async {
    final saved = await showAppModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (_) => _CatalogForm(kind: kind, item: item, config: config, directory: directory, repository: repository),
    );
    if (saved == true) await onChanged();
  }

  Future<void> _delete(BuildContext context, CatalogItem item) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('correspondence.config.delete_item_title'.tr(args: {'name': item.name})),
        content: Text('correspondence.config.delete_item_note'.tr()),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('common.cancel'.tr())),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text('common.delete'.tr(), style: const TextStyle(color: WebPalette.danger500))),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    try {
      await repository.deleteCatalogItem(item.id);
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
        for (final kind in _kinds) ...[
          Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 6),
            child: Row(
              children: [
                Expanded(child: Text(kindLabel(kind), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: WebPalette.neutral900))),
                if (canConfigure)
                  TextButton.icon(
                    onPressed: () => _edit(context, kind, null),
                    icon: const Icon(LucideIcons.plus, size: 18),
                    label: Text('common.add'.tr()),
                  ),
              ],
            ),
          ),
          ..._items(context, kind),
        ],
      ],
    );
  }

  List<Widget> _items(BuildContext context, String kind) {
    final items = config.catalog.where((c) => c.kind == kind).toList()
      ..sort((a, b) {
        final byOrder = a.sortOrder.compareTo(b.sortOrder);
        return byOrder != 0 ? byOrder : a.name.compareTo(b.name);
      });
    if (items.isEmpty) {
      return [Padding(padding: const EdgeInsets.all(12), child: Text('correspondence.config.empty_list'.tr(), style: const TextStyle(color: WebPalette.neutral400)))];
    }
    final workflowName = {for (final w in config.workflows) w.id: w.name};
    return [
      for (final item in items)
        Card(
          margin: const EdgeInsets.only(bottom: 6),
          child: ListTile(
            dense: true,
            title: Text(item.name, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: item.isActive ? WebPalette.neutral900 : WebPalette.neutral400)),
            subtitle: Text(
              [
                item.code,
                if (!item.isActive) 'correspondence.config.inactive'.tr(),
                if (item.highlight) 'correspondence.config.highlight_short'.tr(),
                if (item.restricted) 'correspondence.config.restricted_short'.tr(),
                if (kind == 'letter_type' && item.workflowId != null && workflowName[item.workflowId] != null)
                  '${'correspondence.model.direction.incoming'.tr()}: ${workflowName[item.workflowId]}',
                if (kind == 'letter_type' && item.outgoingWorkflowId != null && workflowName[item.outgoingWorkflowId] != null)
                  '${'correspondence.model.direction.outgoing'.tr()}: ${workflowName[item.outgoingWorkflowId]}',
              ].join(' · '),
              style: const TextStyle(fontSize: 11.5),
            ),
            trailing: canConfigure
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(icon: const Icon(LucideIcons.pencil, size: 18), onPressed: () => _edit(context, kind, item)),
                      if (!item.inUse) IconButton(icon: const Icon(LucideIcons.trash2, size: 18, color: WebPalette.danger500), onPressed: () => _delete(context, item)),
                    ],
                  )
                : null,
          ),
        ),
    ];
  }
}

class _CatalogForm extends StatefulWidget {
  final String kind;
  final CatalogItem? item;
  final CorrespondenceConfig config;
  final CorrespondenceDirectory directory;
  final ICorrespondenceRepository repository;

  const _CatalogForm({required this.kind, required this.item, required this.config, required this.directory, required this.repository});

  @override
  State<_CatalogForm> createState() => _CatalogFormState();
}

class _CatalogFormState extends State<_CatalogForm> {
  late final TextEditingController _code = TextEditingController(text: widget.item?.code ?? '');
  late final TextEditingController _name = TextEditingController(text: widget.item?.name ?? '');
  late final TextEditingController _sort = TextEditingController(text: '${widget.item?.sortOrder ?? 0}');
  late final TextEditingController _dueDays = TextEditingController(text: widget.item?.defaultDueDays?.toString() ?? '');
  late final TextEditingController _abbr = TextEditingController(text: widget.item?.abbreviation ?? '');
  late final TextEditingController _format = TextEditingController(text: widget.item?.numberFormat ?? '');
  late bool _active = widget.item?.isActive ?? true;
  late bool _highlight = widget.item?.highlight ?? false;
  late bool _restricted = widget.item?.restricted ?? false;
  late String? _incomingWf = widget.item?.workflowId;
  late String? _outgoingWf = widget.item?.outgoingWorkflowId;
  late List<String> _units = [...?widget.item?.defaultUnitIds];
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_code, _name, _sort, _dueDays, _abbr, _format]) {
      c.dispose();
    }
    super.dispose();
  }

  bool get _valid {
    if (_code.text.trim().isEmpty || _name.text.trim().isEmpty) return false;
    if (widget.kind == 'letter_type' && _format.text.trim().isNotEmpty && CorrespondenceConfigLogic.numberFormatError(_format.text) != null) return false;
    return true;
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final isType = widget.kind == 'letter_type';
    final due = _dueDays.text.trim();
    final body = <String, dynamic>{
      'kind': widget.kind,
      'code': _code.text.trim(),
      'name': _name.text.trim(),
      'sortOrder': int.tryParse(_sort.text.trim()) ?? 0,
      'isActive': _active,
      'defaultDueDays': isType && due.isNotEmpty ? int.tryParse(due) : null,
      'workflowId': isType ? _incomingWf : null,
      'outgoingWorkflowId': isType ? _outgoingWf : null,
      'defaultUnitIds': isType ? _units : <String>[],
      'highlight': widget.kind == 'urgency' ? _highlight : false,
      'restricted': widget.kind == 'confidentiality' ? _restricted : false,
      'abbreviation': isType && _abbr.text.trim().isNotEmpty ? _abbr.text.trim() : null,
      'numberFormat': isType && _format.text.trim().isNotEmpty ? _format.text.trim() : null,
    };
    try {
      await widget.repository.saveCatalogItem(widget.item?.id, body);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = correspondenceErrorMessage(e, 'correspondence.config.save_failed'.tr());
        });
      }
    }
  }

  Widget _text(TextEditingController c, String label, {bool enabled = true, TextInputType? keyboard, int? maxLength, String? hint, ValueChanged<String>? onChanged}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextField(
        controller: c,
        enabled: enabled && !_busy,
        keyboardType: keyboard,
        maxLength: maxLength,
        onChanged: (v) {
          onChanged?.call(v);
          setState(() {});
        },
        style: const TextStyle(fontSize: 13.5),
        decoration: InputDecoration(labelText: label, hintText: hint, isDense: true, counterText: '', border: const OutlineInputBorder()),
      ),
    );
  }

  List<ConfigOption> _workflowOptions(String direction) => [
        for (final w in widget.config.workflows.where((w) => w.isActive && w.direction == direction))
          ConfigOption(w.id, w.name, w.steps.map((s) => s.name).join(' → ')),
      ];

  @override
  Widget build(BuildContext context) {
    final isType = widget.kind == 'letter_type';
    final item = widget.item;
    final formatError = _format.text.trim().isEmpty ? null : CorrespondenceConfigLogic.numberFormatError(_format.text);
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 14, 16, 14 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '${item == null ? 'common.add'.tr() : 'common.edit'.tr()} ${ConfigCatalogTab.kindLabel(widget.kind).toLowerCase()}',
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
            ),
            if (item?.inUse == true)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text('correspondence.config.catalog_in_use'.tr(), style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral500)),
              ),
            const SizedBox(height: 12),
            _text(_code, 'correspondence.config.code'.tr(), enabled: item?.inUse != true, maxLength: 40, hint: 'hop-dong', onChanged: (v) {
              final fixed = CorrespondenceConfigLogic.normalizeCode(v);
              if (fixed != v) _code.value = TextEditingValue(text: fixed, selection: TextSelection.collapsed(offset: fixed.length));
            }),
            _text(_name, 'correspondence.config.name'.tr(), maxLength: 120),
            if (isType) ...[
              _text(_dueDays, 'correspondence.config.default_due_days'.tr(), keyboard: TextInputType.number, hint: 'correspondence.config.by_register'.tr()),
              _text(_abbr, 'correspondence.config.abbreviation'.tr(), maxLength: 20, hint: CorrespondenceConfigLogic.abbreviate(_name.text).isEmpty ? 'QĐ' : CorrespondenceConfigLogic.abbreviate(_name.text)),
              _text(_format, 'correspondence.config.type_number_format'.tr(), maxLength: 80, hint: 'correspondence.config.by_register'.tr()),
              if (formatError != null) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(formatError, style: const TextStyle(fontSize: 11.5, color: WebPalette.danger500))),
              ConfigSelectField(
                label: 'correspondence.config.incoming_workflow'.tr(),
                options: _workflowOptions('incoming'),
                value: _incomingWf,
                placeholder: 'correspondence.config.default_incoming_workflow'.tr(),
                clearLabel: 'correspondence.config.use_default'.tr(),
                onChanged: (v) => setState(() => _incomingWf = v),
                enabled: !_busy,
              ),
              const SizedBox(height: 10),
              ConfigSelectField(
                label: 'correspondence.config.outgoing_workflow'.tr(),
                options: _workflowOptions('outgoing'),
                value: _outgoingWf,
                placeholder: 'correspondence.config.default_outgoing_workflow'.tr(),
                clearLabel: 'correspondence.config.use_default'.tr(),
                onChanged: (v) => setState(() => _outgoingWf = v),
                enabled: !_busy,
              ),
              const SizedBox(height: 10),
              ConfigMultiField(
                label: 'correspondence.config.suggested_units'.tr(),
                options: [for (final u in widget.directory.units) ConfigOption(u.id, u.name, u.path)],
                values: _units,
                onChanged: (v) => setState(() => _units = v),
                enabled: !_busy,
              ),
              const SizedBox(height: 10),
            ],
            _text(_sort, 'correspondence.config.sort_order'.tr(), keyboard: const TextInputType.numberWithOptions(signed: true)),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text('correspondence.config.active'.tr(), style: const TextStyle(fontSize: 13)),
              value: _active,
              onChanged: _busy ? null : (v) => setState(() => _active = v),
            ),
            if (widget.kind == 'urgency')
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: Text('correspondence.config.highlight'.tr(), style: const TextStyle(fontSize: 13)),
                value: _highlight,
                onChanged: _busy ? null : (v) => setState(() => _highlight = v),
              ),
            if (widget.kind == 'confidentiality')
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: Text('correspondence.config.restricted'.tr(), style: const TextStyle(fontSize: 13)),
                value: _restricted,
                onChanged: _busy ? null : (v) => setState(() => _restricted = v),
              ),
            if (_error != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(_error!, style: const TextStyle(fontSize: 12, color: WebPalette.danger500))),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(onPressed: _busy ? null : () => Navigator.pop(context), child: Text('common.cancel'.tr())),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: _valid && !_busy ? _save : null,
                  child: _busy ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : Text('common.save'.tr()),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// Mặc định dùng đúng kho lưu trữ nếu màn gọi không truyền.
ICorrespondenceRepository defaultConfigRepository() => CorrespondenceRepositoryImpl();
