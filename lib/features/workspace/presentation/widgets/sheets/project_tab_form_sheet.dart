import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:power_quality_analysis/shared/utils/search_match.dart' show foldSearchText;
import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';

import '../../../domain/project_involvement.dart' show kProjectRoleFilters;
import '../../../domain/project_tabs.dart';

/// Form thêm / sửa tab tự tạo (web `project-tabs-dialog` phần "Thêm tab"): tên, vai trò của bạn, trạng thái dự án và bộ
/// lọc điều kiện (và trong nhóm, hoặc giữa các nhóm). Trả [CustomTabInput] đã kiểm tra, hoặc null khi bỏ.
Future<CustomTabInput?> showProjectTabFormSheet(
  BuildContext context, {
  required List<ProjectTab> tabs,
  ProjectTab? editing,
  required Future<Map<String, List<ProjectTabOption>>> options,
}) =>
    showAppModalBottomSheet<CustomTabInput>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => ProjectTabFormSheet(tabs: tabs, editing: editing, options: options),
    );

class ProjectTabFormSheet extends StatefulWidget {
  final List<ProjectTab> tabs;
  final ProjectTab? editing;
  final Future<Map<String, List<ProjectTabOption>>> options;

  const ProjectTabFormSheet({super.key, required this.tabs, this.editing, required this.options});

  @override
  State<ProjectTabFormSheet> createState() => _ProjectTabFormSheetState();
}

const _statusChoices = [
  ('any', 'Mọi trạng thái'),
  ('open', 'Đang làm (chưa lưu trữ)'),
  ('archived', 'Lưu trữ'),
  ('planning', 'Lập kế hoạch'),
  ('active', 'Đang chạy'),
  ('on_hold', 'Tạm dừng'),
  ('completed', 'Hoàn thành'),
  ('cancelled', 'Đã huỷ'),
];

String _statusChoiceLabel(String s) => _statusChoices.firstWhere((c) => c.$1 == s, orElse: () => (s, s)).$2;

/// Điều kiện đang sửa, kèm id ổn định để ô nhập giữ con trỏ khi thêm / xoá điều kiện khác.
class _Cond {
  static int _seq = 0;
  final int id = _seq++;
  ProjectTabCondition value;
  _Cond(this.value);
}

class _ProjectTabFormSheetState extends State<ProjectTabFormSheet> {
  late final TextEditingController _name;
  late String _role;
  late String _status;
  late List<List<_Cond>> _groups;
  String? _error;
  Map<String, List<ProjectTabOption>> _options = const {};

  bool get _isEdit => widget.editing != null;

  @override
  void initState() {
    super.initState();
    final e = widget.editing;
    _name = TextEditingController(text: e?.label ?? '');
    _role = e?.role ?? 'manage';
    _status = e?.status ?? 'any';
    _groups = [
      for (final g in e?.groups ?? const <List<ProjectTabCondition>>[]) [for (final c in g) _Cond(c)],
    ];
    widget.options.then((o) {
      if (mounted) setState(() => _options = o);
    }).catchError((_) {});
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _name.text.trim().isEmpty ? suggestTabName(_role, _status) : _name.text.trim();
    final input = CustomTabInput(
      name: name,
      role: _role,
      status: _status,
      groups: [
        for (final g in _groups) [for (final c in g) c.value],
      ],
    );
    final problem = validateCustomTab(input, widget.tabs, exceptId: widget.editing?.id);
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    Navigator.of(context).pop(input);
  }

  void _setCondition(_Cond cond, ProjectTabCondition c) => setState(() {
        cond.value = c;
        _error = null;
      });

  Future<void> _addCondition(int? gi) async {
    final field = await _pickField();
    if (field == null || !mounted) return;
    setState(() {
      final c = _Cond(ProjectTabCondition(field: field.key));
      if (gi == null) {
        _groups.add([c]);
      } else {
        _groups[gi].add(c);
      }
      _error = null;
    });
  }

  Future<ProjectTabFieldDef?> _pickField() => showAppModalBottomSheet<ProjectTabFieldDef>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (ctx) => _SheetFrame(
          title: 'Chọn trường',
          heightFactor: 0.7,
          child: ListView(
            children: [
              for (final f in kProjectTabFields)
                ListTile(
                  key: ValueKey('tab-field-${f.key}'),
                  dense: true,
                  title: Text(f.label, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
                  trailing: Text(f.op, style: const TextStyle(fontSize: 12, color: WebPalette.neutral500)),
                  onTap: () => Navigator.pop(ctx, f),
                ),
            ],
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final canAddGroup = _groups.length < kMaxTabGroups;
    return _SheetFrame(
      key: const ValueKey('project-tab-form'),
      title: _isEdit ? 'Sửa tab' : 'Thêm tab',
      heightFactor: 0.92,
      footer: Row(
        children: [
          Expanded(
            child: OutlinedButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Bỏ'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            flex: 2,
            child: ElevatedButton(
              key: const ValueKey('project-tab-form-submit'),
              onPressed: _submit,
              style: ElevatedButton.styleFrom(backgroundColor: WebPalette.info500, foregroundColor: Colors.white),
              child: Text(_isEdit ? 'Lưu tab' : 'Thêm', maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
          ),
        ],
      ),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        children: [
          _label('Tên tab'),
          TextField(
            key: const ValueKey('project-tab-name'),
            controller: _name,
            maxLength: kMaxCustomTabName,
            onChanged: (_) => setState(() => _error = null),
            onSubmitted: (_) => _submit(),
            decoration: _decoration(hint: suggestTabName(_role, _status)).copyWith(counterText: ''),
          ),
          const SizedBox(height: 12),
          _label('Vai trò của bạn'),
          _Dropdown(
            key: const ValueKey('project-tab-role'),
            value: _role,
            items: [for (final r in kProjectRoleFilters) (r, kProjectTabRoleLabels[r] ?? r)],
            onChanged: (v) => setState(() {
              _role = v;
              _error = null;
            }),
          ),
          const SizedBox(height: 12),
          _label('Trạng thái dự án'),
          _Dropdown(
            key: const ValueKey('project-tab-status'),
            value: _status,
            items: _statusChoices,
            onChanged: (v) => setState(() {
              _status = v;
              _error = null;
            }),
          ),
          const SizedBox(height: 14),
          _label('Điều kiện lọc'),
          for (int gi = 0; gi < _groups.length; gi++) ...[
            if (gi > 0)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 6),
                child: Center(
                  child: Text('HOẶC', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: WebPalette.neutral500)),
                ),
              ),
            _buildGroup(gi),
          ],
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              key: const ValueKey('project-tab-add-group'),
              onPressed: canAddGroup ? () => _addCondition(null) : null,
              icon: const Icon(LucideIcons.plus, size: 16),
              label: Text(_groups.isEmpty ? 'Thêm điều kiện' : 'Thêm nhóm (hoặc)'),
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                _error!,
                key: const ValueKey('project-tab-form-error'),
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: WebPalette.danger500),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildGroup(int gi) {
    final group = _groups[gi];
    return Container(
      key: ValueKey('project-tab-group-$gi'),
      padding: const EdgeInsets.fromLTRB(10, 6, 4, 4),
      decoration: BoxDecoration(
        color: WebPalette.neutral50,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: WebPalette.neutral200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (ci, cond) in group.indexed) ...[
            if (ci > 0)
              const Text('và', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: WebPalette.neutral500)),
            _ConditionEditor(
              key: ValueKey('project-tab-cond-${cond.id}'),
              condition: cond.value,
              options: _options[projectTabField(cond.value.field)?.source] ?? const [],
              onChanged: (c) => _setCondition(cond, c),
              onRemove: () => setState(() {
                group.remove(cond);
                if (group.isEmpty) _groups.remove(group);
                _error = null;
              }),
            ),
          ],
          if (group.length < kMaxTabConditions)
            TextButton.icon(
              onPressed: () => _addCondition(gi),
              icon: const Icon(LucideIcons.plus, size: 15),
              label: const Text('Và điều kiện', style: TextStyle(fontSize: 12.5)),
            ),
        ],
      ),
    );
  }
}

Widget _label(String text) => Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(text, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: WebPalette.neutral700)),
    );

InputDecoration _decoration({String? hint}) => InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(fontSize: 13, color: WebPalette.neutral400),
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
    );

/// Khung sheet: thanh kéo, tiêu đề + nút đóng, thân cuộn, chân cố định.
class _SheetFrame extends StatelessWidget {
  final String title;
  final double heightFactor;
  final Widget child;
  final Widget? footer;

  const _SheetFrame({super.key, required this.title, required this.heightFactor, required this.child, this.footer});

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * heightFactor),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 8),
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(color: WebPalette.neutral300, borderRadius: BorderRadius.circular(2)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 4, 0),
            child: Row(
              children: [
                Expanded(
                  child: Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: WebPalette.neutral900)),
                ),
                IconButton(
                  tooltip: 'Đóng',
                  icon: const Icon(LucideIcons.x, size: 20),
                  onPressed: () => Navigator.maybePop(context),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Flexible(child: child),
          if (footer != null)
            Container(
              padding: EdgeInsets.fromLTRB(16, 10, 16, 10 + MediaQuery.of(context).padding.bottom),
              decoration: const BoxDecoration(border: Border(top: BorderSide(color: WebPalette.neutral200))),
              child: footer,
            ),
        ],
      ),
    );
  }
}

class _Dropdown extends StatelessWidget {
  final String value;
  final List<(String, String)> items;
  final ValueChanged<String> onChanged;

  const _Dropdown({super.key, required this.value, required this.items, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<String>(
      initialValue: value,
      isExpanded: true,
      decoration: _decoration(),
      items: [
        for (final i in items)
          DropdownMenuItem(
            value: i.$1,
            child: Text(i.$2, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5)),
          ),
      ],
      onChanged: (v) {
        if (v != null) onChanged(v);
      },
    );
  }
}

String _two(int n) => n.toString().padLeft(2, '0');
String _ymd(DateTime d) => '${d.year}-${_two(d.month)}-${_two(d.day)}';
String _dmy(String ymd) => ymd.split('-').reversed.join('/');

/// Một điều kiện: tên trường + toán tử, ô nhập theo kiểu trường, nút xoá.
class _ConditionEditor extends StatefulWidget {
  final ProjectTabCondition condition;
  final List<ProjectTabOption> options;
  final ValueChanged<ProjectTabCondition> onChanged;
  final VoidCallback onRemove;

  const _ConditionEditor({
    super.key,
    required this.condition,
    required this.options,
    required this.onChanged,
    required this.onRemove,
  });

  @override
  State<_ConditionEditor> createState() => _ConditionEditorState();
}

class _ConditionEditorState extends State<_ConditionEditor> {
  late final TextEditingController _text = TextEditingController(text: widget.condition.text ?? '');
  late final TextEditingController _min = TextEditingController(text: _numText(widget.condition.min));
  late final TextEditingController _max = TextEditingController(text: _numText(widget.condition.max));

  static String _numText(num? n) => n == null ? '' : (n == n.roundToDouble() ? n.toInt().toString() : n.toString());

  @override
  void dispose() {
    _text.dispose();
    _min.dispose();
    _max.dispose();
    super.dispose();
  }

  ProjectTabCondition get c => widget.condition;

  ProjectTabCondition _copy({String? text, List<String>? values, String? from, String? to, num? min, num? max,
          bool clearFrom = false, bool clearTo = false, bool clearMin = false, bool clearMax = false}) =>
      ProjectTabCondition(
        field: c.field,
        text: text ?? c.text,
        values: values ?? c.values,
        from: clearFrom ? null : (from ?? c.from),
        to: clearTo ? null : (to ?? c.to),
        min: clearMin ? null : (min ?? c.min),
        max: clearMax ? null : (max ?? c.max),
      );

  Future<void> _pickDate(bool isFrom) async {
    final current = DateTime.tryParse((isFrom ? c.from : c.to) ?? '') ?? DateTime.now();
    final d = await showDatePicker(context: context, initialDate: current, firstDate: DateTime(2000), lastDate: DateTime(2100));
    if (d == null) return;
    widget.onChanged(isFrom ? _copy(from: _ymd(d)) : _copy(to: _ymd(d)));
  }

  Future<void> _pickValues() async {
    final picked = await showAppModalBottomSheet<List<String>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _MultiPickSheet(
        title: projectTabField(c.field)?.label ?? '',
        options: widget.options,
        selected: (c.values ?? const []).toSet(),
      ),
    );
    if (picked != null) widget.onChanged(_copy(values: picked));
  }

  @override
  Widget build(BuildContext context) {
    final f = projectTabField(c.field);
    if (f == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text.rich(
                  TextSpan(children: [
                    TextSpan(text: f.label, style: const TextStyle(fontWeight: FontWeight.w700, color: WebPalette.neutral800)),
                    TextSpan(text: ' ${f.op}', style: const TextStyle(color: WebPalette.neutral500)),
                  ]),
                  style: const TextStyle(fontSize: 12.5),
                ),
              ),
              IconButton(
                tooltip: 'Xoá điều kiện',
                visualDensity: VisualDensity.compact,
                icon: const Icon(LucideIcons.x, size: 16, color: WebPalette.neutral500),
                onPressed: widget.onRemove,
              ),
            ],
          ),
          Padding(padding: const EdgeInsets.only(right: 8), child: _input(f)),
        ],
      ),
    );
  }

  Widget _input(ProjectTabFieldDef f) {
    switch (f.kind) {
      case 'text':
        return TextField(
          controller: _text,
          maxLength: 100,
          onChanged: (v) => widget.onChanged(_copy(text: v)),
          decoration: _decoration(hint: 'Nhập chữ').copyWith(counterText: ''),
        );
      case 'multi':
        final labels = {for (final o in widget.options) o.value: o.label};
        final values = c.values ?? const <String>[];
        return InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: _pickValues,
          child: InputDecorator(
            decoration: _decoration(),
            child: Text(
              values.isEmpty ? 'Chọn…' : values.map((v) => labels[v] ?? v).join(', '),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 13, color: values.isEmpty ? WebPalette.neutral400 : WebPalette.neutral900),
            ),
          ),
        );
      case 'date':
        Widget box(bool isFrom) {
          final v = isFrom ? c.from : c.to;
          return Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => _pickDate(isFrom),
              child: InputDecorator(
                decoration: _decoration().copyWith(
                  suffixIcon: v == null
                      ? null
                      : IconButton(
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(LucideIcons.x, size: 14),
                          onPressed: () => widget.onChanged(isFrom ? _copy(clearFrom: true) : _copy(clearTo: true)),
                        ),
                ),
                child: Text(
                  v == null ? (isFrom ? 'Từ ngày' : 'Đến ngày') : _dmy(v),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13, color: v == null ? WebPalette.neutral400 : WebPalette.neutral900),
                ),
              ),
            ),
          );
        }
        return Row(children: [box(true), const SizedBox(width: 8), box(false)]);
      case 'number':
        Widget field(TextEditingController ctrl, String hint, bool isMin) => Expanded(
              child: TextField(
                controller: ctrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                onChanged: (v) {
                  final n = num.tryParse(v.replaceAll(',', '.').replaceAll(' ', ''));
                  widget.onChanged(isMin
                      ? (n == null ? _copy(clearMin: true) : _copy(min: n))
                      : (n == null ? _copy(clearMax: true) : _copy(max: n)));
                },
                decoration: _decoration(hint: hint),
              ),
            );
        return Row(children: [field(_min, 'Từ', true), const SizedBox(width: 8), field(_max, 'Đến', false)]);
    }
    return const SizedBox.shrink();
  }
}

/// Chọn nhiều giá trị (có ô tìm).
class _MultiPickSheet extends StatefulWidget {
  final String title;
  final List<ProjectTabOption> options;
  final Set<String> selected;

  const _MultiPickSheet({required this.title, required this.options, required this.selected});

  @override
  State<_MultiPickSheet> createState() => _MultiPickSheetState();
}

class _MultiPickSheetState extends State<_MultiPickSheet> {
  late final Set<String> _picked = {...widget.selected};
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final q = foldSearchText(_q.trim());
    final shown = q.isEmpty ? widget.options : widget.options.where((o) => foldSearchText(o.label).contains(q)).toList();
    return _SheetFrame(
      title: widget.title,
      heightFactor: 0.75,
      footer: SizedBox(
        width: double.infinity,
        child: ElevatedButton(
          key: const ValueKey('multi-pick-done'),
          onPressed: () => Navigator.pop(context, _picked.toList()),
          style: ElevatedButton.styleFrom(backgroundColor: WebPalette.info500, foregroundColor: Colors.white),
          child: Text(_picked.isEmpty ? 'Xong' : 'Xong (${_picked.length})'),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
            child: TextField(
              onChanged: (v) => setState(() => _q = v),
              decoration: _decoration(hint: 'Tìm…').copyWith(prefixIcon: const Icon(LucideIcons.search, size: 17)),
            ),
          ),
          Flexible(
            child: shown.isEmpty
                ? const Padding(
                    padding: EdgeInsets.all(20),
                    child: Text('Không có lựa chọn', style: TextStyle(color: WebPalette.neutral500)),
                  )
                : ListView.builder(
                    shrinkWrap: true,
                    itemCount: shown.length,
                    itemBuilder: (_, i) {
                      final o = shown[i];
                      return CheckboxListTile(
                        dense: true,
                        controlAffinity: ListTileControlAffinity.leading,
                        value: _picked.contains(o.value),
                        title: Text(o.label, style: const TextStyle(fontSize: 13.5)),
                        onChanged: (v) => setState(() => v == true ? _picked.add(o.value) : _picked.remove(o.value)),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

/// Nhãn trạng thái của tab trong dòng phụ ("Đang làm (chưa lưu trữ)", "Lưu trữ", ...).
String projectTabStatusChoiceLabel(String status) => _statusChoiceLabel(status);
