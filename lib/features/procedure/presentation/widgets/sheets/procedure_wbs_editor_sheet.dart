import 'package:flutter/material.dart';
import '../../../../../core/i18n/app_i18n.dart';
import '../../../data/models/procedure_models.dart';
import '../../../utils/procedure_wbs_logic.dart';
import '../components/procedure_option_picker.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Kết quả trình sửa phân rã: danh sách đầu việc (đã lọc dòng bỏ dở) và cách chạy.
class ProcedureWbsEditorResult {
  final List<Map<String, dynamic>> items;
  final String executionMode;

  const ProcedureWbsEditorResult({required this.items, required this.executionMode});
}

/// Trình tạo / sửa phân rã công việc (WBS) của vai E, như `SubtaskPanel` ở web: cách chạy song song hay tuần tự,
/// từng đầu việc có tên, trọng số, người nhận, vật tư; tổng trọng số phải đúng 100.
Future<ProcedureWbsEditorResult?> showProcedureWbsEditor(
  BuildContext context, {
  required String stepName,
  required List<ProcedureSubtaskDraft> initial,
  required String initialMode,
  required List<ProcedureAssigneeOption> assignees,
  required List<ProcedureMaterialOption> materials,
}) {
  return Navigator.of(context).push<ProcedureWbsEditorResult>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => _WbsEditorPage(
        stepName: stepName,
        initial: initial,
        initialMode: initialMode,
        assignees: assignees,
        materials: materials,
      ),
    ),
  );
}

class _Row {
  final ProcedureSubtaskDraft draft;
  final TextEditingController title;
  final TextEditingController weight;
  final List<TextEditingController> quantities = [];

  _Row(this.draft)
      : title = TextEditingController(text: draft.title),
        weight = TextEditingController(text: _fmt(draft.weight)) {
    for (final m in draft.materials) {
      quantities.add(TextEditingController(text: _fmt(m.quantity)));
    }
  }

  static String _fmt(double v) => v == v.truncateToDouble() ? v.toStringAsFixed(0) : v.toString();

  void dispose() {
    title.dispose();
    weight.dispose();
    for (final q in quantities) {
      q.dispose();
    }
  }
}

class _WbsEditorPage extends StatefulWidget {
  final String stepName;
  final List<ProcedureSubtaskDraft> initial;
  final String initialMode;
  final List<ProcedureAssigneeOption> assignees;
  final List<ProcedureMaterialOption> materials;

  const _WbsEditorPage({
    required this.stepName,
    required this.initial,
    required this.initialMode,
    required this.assignees,
    required this.materials,
  });

  @override
  State<_WbsEditorPage> createState() => _WbsEditorPageState();
}

class _WbsEditorPageState extends State<_WbsEditorPage> {
  late final List<_Row> _rows = widget.initial.map(_Row.new).toList();
  late String _mode = widget.initialMode == 'sequential' ? 'sequential' : 'parallel';

  @override
  void dispose() {
    for (final r in _rows) {
      r.dispose();
    }
    super.dispose();
  }

  double _num(String text) => double.tryParse(text.trim().replaceAll(',', '.')) ?? 0;

  void _sync() {
    for (final r in _rows) {
      r.draft.title = r.title.text;
      r.draft.weight = _num(r.weight.text);
      for (var i = 0; i < r.draft.materials.length && i < r.quantities.length; i++) {
        final m = r.draft.materials[i];
        r.draft.materials[i] = ProcedureStepMaterial(
          materialCode: m.materialCode,
          quantity: _num(r.quantities[i].text),
          materialName: m.materialName,
          unit: m.unit,
        );
      }
    }
  }

  double get _total => ProcedureWbsLogic.totalWeight(_rows.map((r) => _num(r.weight.text)));
  bool get _valid => ProcedureWbsLogic.weightsValid(_rows.map((r) => _num(r.weight.text)));

  String _totalText() {
    final t = (_total * 100).round() / 100;
    return t == t.truncateToDouble() ? t.toStringAsFixed(0) : t.toString();
  }

  void _move(int index, int delta) {
    final target = index + delta;
    if (target < 0 || target >= _rows.length) return;
    setState(() {
      _sync();
      final row = _rows.removeAt(index);
      _rows.insert(target, row);
    });
  }

  Future<void> _pickAssignee(_Row row) async {
    final result = await showProcedureOptionPicker<String>(
      context,
      title: 'procedure.wbs.pick_assignee'.tr(),
      selected: row.draft.assigneeId,
      clearLabel: 'procedure.wbs.unassigned'.tr(),
      emptyText: 'procedure.wbs.no_people'.tr(),
      options: [
        for (final a in widget.assignees)
          ProcedureOption(
            value: a.userId,
            label: a.displayName,
            subtitle: a.affiliation.isEmpty ? null : a.affiliation,
            badge: a.preferred ? 'procedure.wbs.same_unit'.tr() : null,
          ),
      ],
    );
    if (result == null) return;
    setState(() {
      _sync();
      row.draft.assigneeId = result.value;
      row.draft.assigneeName = result.value == null ? null : widget.assignees.where((a) => a.userId == result.value).firstOrNull?.displayName;
    });
  }

  Future<void> _addMaterial(_Row row) async {
    final result = await showProcedureOptionPicker<String>(
      context,
      title: 'procedure.wbs.pick_material'.tr(),
      emptyText: 'procedure.wbs.no_material_catalog'.tr(),
      options: [
        for (final m in widget.materials)
          ProcedureOption(
            value: m.code,
            label: '${m.name} (${m.code})',
            subtitle: m.available == null ? null : 'procedure.wbs.stock_line'.tr(args: {'qty': _qty(m.available!), 'unit': m.unit}),
          ),
      ],
    );
    final code = result?.value;
    if (code == null) return;
    final picked = widget.materials.firstWhere((m) => m.code == code);
    setState(() {
      _sync();
      row.draft.materials.add(ProcedureStepMaterial(materialCode: picked.code, quantity: 1, materialName: picked.name, unit: picked.unit));
      row.quantities.add(TextEditingController(text: '1'));
    });
  }

  static String _qty(double v) => v == v.truncateToDouble() ? v.toStringAsFixed(0) : v.toString();

  void _removeMaterial(_Row row, int index) {
    setState(() {
      _sync();
      row.draft.materials.removeAt(index);
      row.quantities.removeAt(index).dispose();
    });
  }

  void _save() {
    _sync();
    if (!_valid) return;
    final items = ProcedureWbsLogic.payloadOf(_rows.map((r) => r.draft).toList());
    if (items.isEmpty) return;
    Navigator.pop(context, ProcedureWbsEditorResult(items: items, executionMode: _mode));
  }

  @override
  Widget build(BuildContext context) {
    final valid = _valid;
    return Scaffold(
      backgroundColor: WebPalette.neutral50,
      appBar: AppBar(
        title: Text('procedure.wbs.editor_title'.tr(), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
        actions: [
          TextButton(
            onPressed: valid ? _save : null,
            child: Text('procedure.wbs.save'.tr(), style: TextStyle(fontWeight: FontWeight.w700, color: valid ? WebPalette.info600X1d4ed8 : WebPalette.neutral400)),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(12),
              children: [
                Text(widget.stepName, style: const TextStyle(fontSize: 12, color: WebPalette.neutral500)),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Text('procedure.wbs.mode'.tr(), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      label: Text('procedure.wbs.mode_parallel'.tr(), style: const TextStyle(fontSize: 12)),
                      selected: _mode == 'parallel',
                      onSelected: (_) => setState(() => _mode = 'parallel'),
                    ),
                    const SizedBox(width: 6),
                    ChoiceChip(
                      label: Text('procedure.wbs.mode_sequential'.tr(), style: const TextStyle(fontSize: 12)),
                      selected: _mode == 'sequential',
                      onSelected: (_) => setState(() => _mode = 'sequential'),
                    ),
                  ],
                ),
                if (_mode == 'sequential')
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text('procedure.wbs.mode_sequential_hint'.tr(), style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral500)),
                  ),
                const SizedBox(height: 10),
                for (var i = 0; i < _rows.length; i++) _buildRow(i, _rows[i]),
                if (widget.assignees.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Text('procedure.wbs.no_people_hint'.tr(), style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral500)),
                  ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () => setState(() {
                      _sync();
                      _rows.add(_Row(ProcedureSubtaskDraft()));
                    }),
                    icon: const Icon(LucideIcons.plus, size: 18),
                    label: Text('procedure.wbs.add_task'.tr()),
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
            decoration: const BoxDecoration(color: Colors.white, border: Border(top: BorderSide(color: WebPalette.neutral200))),
            child: SafeArea(
              top: false,
              child: Row(
                children: [
                  Text(
                    'procedure.wbs.total'.tr(args: {'total': _totalText()}),
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: valid ? WebPalette.success500 : WebPalette.danger500),
                  ),
                  const Spacer(),
                  ElevatedButton(
                    onPressed: valid ? _save : null,
                    child: Text('procedure.wbs.save'.tr()),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRow(int index, _Row row) {
    final sequential = _mode == 'sequential';
    return Container(
      key: ObjectKey(row),
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10), border: Border.all(color: WebPalette.neutral300)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (sequential)
                Column(
                  children: [
                    InkWell(onTap: index == 0 ? null : () => _move(index, -1), child: Icon(LucideIcons.chevronUp, size: 22, color: index == 0 ? WebPalette.neutral300 : WebPalette.neutral700)),
                    Text('${index + 1}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                    InkWell(onTap: index == _rows.length - 1 ? null : () => _move(index, 1), child: Icon(LucideIcons.chevronDown, size: 22, color: index == _rows.length - 1 ? WebPalette.neutral300 : WebPalette.neutral700)),
                  ],
                ),
              if (sequential) const SizedBox(width: 6),
              Expanded(
                child: TextField(
                  controller: row.title,
                  onChanged: (_) => setState(() {}),
                  style: const TextStyle(fontSize: 13.5),
                  decoration: InputDecoration(labelText: 'procedure.wbs.task_name'.tr(), isDense: true, border: const OutlineInputBorder()),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 78,
                child: TextField(
                  controller: row.weight,
                  onChanged: (_) => setState(() {}),
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  style: const TextStyle(fontSize: 13.5),
                  decoration: InputDecoration(labelText: 'procedure.wbs.weight'.tr(), suffixText: '%', isDense: true, border: const OutlineInputBorder()),
                ),
              ),
              IconButton(
                tooltip: 'procedure.wbs.remove_task'.tr(),
                icon: const Icon(LucideIcons.x, size: 18, color: WebPalette.danger500),
                onPressed: () => setState(() {
                  _sync();
                  _rows.removeAt(index).dispose();
                }),
              ),
            ],
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => _pickAssignee(row),
            icon: const Icon(LucideIcons.user, size: 16),
            label: Text(
              (row.draft.assigneeName ?? '').isNotEmpty ? row.draft.assigneeName! : (row.draft.assigneeId != null ? 'procedure.wbs.assigned'.tr() : 'procedure.wbs.unassigned'.tr()),
              style: const TextStyle(fontSize: 12.5),
            ),
          ),
          for (var m = 0; m < row.draft.materials.length; m++) _buildMaterial(row, m),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => _addMaterial(row),
              icon: const Icon(LucideIcons.package, size: 16),
              label: Text('procedure.wbs.add_material'.tr(), style: const TextStyle(fontSize: 12.5)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMaterial(_Row row, int m) {
    final line = row.draft.materials[m];
    final known = widget.materials.where((c) => c.code == line.materialCode).firstOrNull;
    final qty = _num(row.quantities[m].text);
    final short = known?.available != null && known!.available! < qty;
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(line.displayName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                Text(
                  known?.available != null
                      ? 'procedure.wbs.stock_line'.tr(args: {'qty': _qty(known!.available!), 'unit': known.unit})
                      : 'procedure.wbs.stock_unknown'.tr(),
                  style: TextStyle(fontSize: 11, color: short ? WebPalette.danger500 : WebPalette.neutral500, fontWeight: short ? FontWeight.w700 : FontWeight.normal),
                ),
              ],
            ),
          ),
          SizedBox(
            width: 76,
            child: TextField(
              controller: row.quantities[m],
              onChanged: (_) => setState(() {}),
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              style: TextStyle(fontSize: 13, color: short ? WebPalette.danger500 : null),
              decoration: InputDecoration(isDense: true, border: const OutlineInputBorder(), suffixText: known?.unit ?? line.unit ?? ''),
            ),
          ),
          IconButton(icon: const Icon(LucideIcons.x, size: 16, color: WebPalette.neutral400), onPressed: () => _removeMaterial(row, m)),
        ],
      ),
    );
  }
}
