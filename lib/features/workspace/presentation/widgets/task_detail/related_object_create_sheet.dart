import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../../core/utils/money_input_formatter.dart';
import '../../../data/datasources/workspace_related_objects_api.dart';
import '../../../domain/models/related_object_create_models.dart';
import '../../../domain/models/related_object_models.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

const _ink = WebPalette.neutral900;
const _muted = WebPalette.neutral500;
const _danger = WebPalette.danger500;

/// Hộp "Tạo mới" một hồ sơ ở module khác ngay trong "Thêm liên kết" (web `RelatedObjectCreateDialog`).
///
/// Form do module gốc mô tả (ô, nhãn, bắt buộc, danh sách chọn); hộp chỉ vẽ theo kiểu ô: tiền VND có dấu chấm ngăn nghìn
/// ngay lúc gõ, ngày bằng lịch, chọn bằng danh sách, tham chiếu bằng ô tìm. Lưu là gửi module gốc tạo dưới phiên của
/// người dùng; bị từ chối thì hiện đúng câu của module gốc; cần xác nhận (trùng mã số thuế...) thì hiện cảnh báo và nút
/// đổi thành "Vẫn lưu". Trả về hồ sơ vừa tạo (chưa gắn vào đâu) hoặc null khi đóng.
Future<RelatedObjectCandidate?> showRelatedObjectCreateSheet(
  BuildContext context, {
  required WorkspaceRelatedObjectsApi api,
  required RelatedObjectKind kind,
}) {
  return showAppModalBottomSheet<RelatedObjectCandidate>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    isDismissible: false,
    enableDrag: false,
    builder: (_) => _RelatedCreateSheet(api: api, kind: kind),
  );
}

class _RelatedCreateSheet extends StatefulWidget {
  final WorkspaceRelatedObjectsApi api;
  final RelatedObjectKind kind;
  const _RelatedCreateSheet({required this.api, required this.kind});

  @override
  State<_RelatedCreateSheet> createState() => _RelatedCreateSheetState();
}

class _RelatedCreateSheetState extends State<_RelatedCreateSheet> {
  RelatedCreateForm? _form;
  String? _loadError;
  Map<String, String> _values = {};
  Map<String, String> _labels = {};
  final Map<String, TextEditingController> _ctrls = {};
  ({String message, List<String> warnings})? _confirmation;
  bool _submitting = false;
  String? _error;
  final Map<String, RelatedCreatePreview> _previews = {};
  final Set<String> _previewLoading = {};
  final Map<String, String> _previewRequest = {};

  @override
  void initState() {
    super.initState();
    _loadForm();
  }

  @override
  void dispose() {
    for (final c in _ctrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _loadForm() async {
    final res = await widget.api.createForm(widget.kind.key);
    if (!mounted) return;
    if (!res.ok || res.data == null) {
      setState(() => _loadError = res.error ?? 'Không mở được form tạo mới lúc này.');
      return;
    }
    final form = res.data!;
    final draft = RelatedCreateLogic.initialDraft(form);
    setState(() {
      _form = form;
      _values = draft.values;
      _labels = draft.labels;
      for (final f in form.fields) {
        if (f.type == 'text' || f.type == 'textarea' || f.type == 'money' || f.type == 'number') {
          _ctrls[f.key] = TextEditingController(text: _values[f.key] ?? '');
        }
      }
    });
  }

  /// Đặt giá trị một ô; ô tham chiếu lọc theo ô này thì bỏ lựa chọn cũ, đổi dữ liệu thì cảnh báo cũ không còn đúng.
  void _set(String key, String value, {String? label}) {
    final form = _form;
    if (form == null) return;
    final dependents = value != (_values[key] ?? '')
        ? RelatedCreateLogic.dependentReferenceKeys(form, key).where((d) => (_values[d] ?? '').isNotEmpty).toList()
        : const <String>[];
    setState(() {
      _values = {..._values, key: value, for (final d in dependents) d: ''};
      if (label != null || dependents.isNotEmpty) {
        _labels = {..._labels, key: ?label, for (final d in dependents) d: ''};
      }
      for (final d in dependents) {
        _dropPreview(d);
      }
      _confirmation = null;
      _error = null;
    });
    final field = form.fields.where((f) => f.key == key).firstOrNull;
    if (field != null && field.preview) _loadPreview(field, value);
  }

  void _dropPreview(String key) {
    _previewRequest[key] = '';
    _previews.remove(key);
    _previewLoading.remove(key);
  }

  /// Hỏi module gốc bản xem trước cho giá trị vừa chọn; điền các ô còn trống theo `fill`.
  Future<void> _loadPreview(RelatedFormField field, String value) async {
    final form = _form;
    if (form == null) return;
    if (value.isEmpty) {
      setState(() => _dropPreview(field.key));
      return;
    }
    _previewRequest[field.key] = value;
    setState(() => _previewLoading.add(field.key));
    final res = await widget.api.createPreview(widget.kind.key, field.key, value);
    if (!mounted || _previewRequest[field.key] != value) return;
    if (res.ok && res.data != null) {
      final filled = RelatedCreateLogic.applyPreviewFill(form, res.data!, _values, _labels);
      setState(() {
        _previewLoading.remove(field.key);
        _previews[field.key] = res.data!;
        _values = filled.values;
        _labels = filled.labels;
        for (final key in filled.filled) {
          final c = _ctrls[key];
          if (c != null) c.text = _values[key] ?? '';
        }
      });
    } else {
      // Giá trị không dùng được (vd báo giá đã gắn hợp đồng khác): bỏ chọn và hiện câu của module gốc.
      setState(() {
        _dropPreview(field.key);
        _values = {..._values, field.key: ''};
        _labels = {..._labels, field.key: ''};
        _error = res.error ?? 'Không đọc được bản xem trước.';
      });
    }
  }

  Future<void> _submit() async {
    final form = _form;
    if (form == null || _submitting) return;
    final invalid = RelatedCreateLogic.draftError(form, _values);
    if (invalid != null) {
      setState(() => _error = invalid);
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    final out = await widget.api.createRecord(
      widget.kind.key,
      RelatedCreateLogic.requestBody(form, _values, confirm: _confirmation != null),
    );
    if (!mounted) return;
    final created = out.created;
    if (created != null) {
      Navigator.of(context).pop(created);
      return;
    }
    setState(() {
      _submitting = false;
      if (out.confirmMessage != null) {
        _confirmation = (message: out.confirmMessage!, warnings: out.warnings);
      }
      _error = out.error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final form = _form;
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    final title = form?.title.isNotEmpty == true ? form!.title : 'Tạo ${widget.kind.label.toLowerCase()}';
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(bottom: bottom),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.9),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 8, 4),
                child: Row(children: [
                  Expanded(child: Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: _ink))),
                  IconButton(onPressed: _submitting ? null : () => Navigator.of(context).pop(), icon: const Icon(LucideIcons.x)),
                ]),
              ),
              if (form?.subtitle != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                  child: Text(form!.subtitle!, style: const TextStyle(fontSize: 12.5, color: _muted)),
                ),
              Flexible(
                child: _loadError != null
                    ? Padding(padding: const EdgeInsets.all(16), child: Text(_loadError!, style: const TextStyle(color: _danger)))
                    : form == null
                        ? const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator(strokeWidth: 2)))
                        : ListView(
                            shrinkWrap: true,
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                            children: [
                              for (final f in form.fields) ...[
                                _field(f),
                                if (f.preview && _previewLoading.contains(f.key) && !_previews.containsKey(f.key))
                                  const Padding(
                                    padding: EdgeInsets.only(top: 4),
                                    child: Text('Đang tải bản xem trước…', style: TextStyle(fontSize: 12, color: _muted)),
                                  ),
                                if (f.preview && _previews[f.key] != null) _PreviewTable(preview: _previews[f.key]!, fallbackTitle: f.label),
                                const SizedBox(height: 12),
                              ],
                              if (_confirmation != null)
                                Container(
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: WebPalette.primary50,
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(color: WebPalette.primary400Xfcd34d),
                                  ),
                                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                    Text(_confirmation!.message, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                                    for (final w in _confirmation!.warnings) Text('• $w', style: const TextStyle(fontSize: 12.5)),
                                    const Text('Bấm "Vẫn lưu" nếu đây đúng là một hồ sơ khác.', style: TextStyle(fontSize: 12.5)),
                                  ]),
                                ),
                            ],
                          ),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                  child: Text(_error!, style: const TextStyle(color: _danger, fontSize: 12.5)),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: FilledButton(
                  onPressed: form == null || _submitting ? null : _submit,
                  child: Text(_submitting
                      ? 'Đang tạo…'
                      : (_confirmation != null ? 'Vẫn lưu' : (form?.submitLabel ?? 'Tạo'))),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _label(RelatedFormField f) => RelatedCreateLogic.isRequired(f, _values) ? '${f.label} *' : f.label;

  InputDecoration _deco(RelatedFormField f, {Widget? suffix}) => InputDecoration(
        labelText: _label(f),
        helperText: f.hint,
        hintText: f.placeholder,
        isDense: true,
        border: const OutlineInputBorder(),
        suffixIcon: suffix,
      );

  Widget _field(RelatedFormField f) {
    switch (f.type) {
      case 'textarea':
        return TextField(
          controller: _ctrls[f.key],
          enabled: !_submitting,
          minLines: 3,
          maxLines: 5,
          maxLength: f.maxLength,
          decoration: _deco(f),
          onChanged: (v) => _set(f.key, v),
        );
      case 'money':
        return TextField(
          controller: _ctrls[f.key],
          enabled: !_submitting,
          keyboardType: const TextInputType.numberWithOptions(decimal: false),
          inputFormatters: [MoneyInputFormatter()],
          decoration: _deco(f).copyWith(hintText: f.placeholder ?? 'Ví dụ 2.500.000.000'),
          onChanged: (v) => _set(f.key, v),
        );
      case 'number':
        final negative = (f.min ?? 0) < 0;
        return TextField(
          controller: _ctrls[f.key],
          enabled: !_submitting,
          keyboardType: TextInputType.numberWithOptions(signed: negative),
          inputFormatters: [FilteringTextInputFormatter.allow(negative ? RegExp(r'[\d-]') : RegExp(r'\d'))],
          decoration: _deco(f),
          onChanged: (v) => _set(f.key, v),
        );
      case 'date':
        final value = _values[f.key] ?? '';
        return InkWell(
          onTap: _submitting ? null : () => _pickDate(f),
          child: InputDecorator(
            decoration: _deco(f,
                suffix: value.isEmpty
                    ? const Icon(LucideIcons.calendar, size: 18)
                    : IconButton(
                        icon: const Icon(LucideIcons.x, size: 18),
                        onPressed: _submitting ? null : () => _set(f.key, ''),
                      )),
            child: Text(value.isEmpty ? '' : _displayDate(value)),
          ),
        );
      case 'select':
        final value = _values[f.key] ?? '';
        return DropdownButtonFormField<String>(
          initialValue: f.options.any((o) => o.value == value) ? value : null,
          isExpanded: true,
          decoration: _deco(f),
          items: [
            for (final o in f.options)
              DropdownMenuItem(value: o.value, child: Text(o.hint != null ? '${o.label} · ${o.hint}' : o.label, overflow: TextOverflow.ellipsis)),
          ],
          onChanged: _submitting ? null : (v) => _set(f.key, v ?? ''),
        );
      case 'reference':
        final value = _values[f.key] ?? '';
        final label = _labels[f.key] ?? '';
        return InkWell(
          onTap: _submitting || f.reference == null ? null : () => _pickReference(f),
          child: InputDecorator(
            decoration: _deco(f,
                suffix: value.isEmpty
                    ? const Icon(LucideIcons.search, size: 18)
                    : IconButton(
                        icon: const Icon(LucideIcons.x, size: 18),
                        onPressed: _submitting ? null : () => _set(f.key, '', label: ''),
                      )),
            child: Text(value.isEmpty ? '' : (label.isEmpty ? value : label), maxLines: 2, overflow: TextOverflow.ellipsis),
          ),
        );
      default:
        return TextField(
          controller: _ctrls[f.key],
          enabled: !_submitting,
          maxLength: f.maxLength,
          decoration: _deco(f),
          onChanged: (v) => _set(f.key, v),
        );
    }
  }

  static String _displayDate(String iso) {
    final p = iso.split('-');
    return p.length == 3 ? '${p[2]}/${p[1]}/${p[0]}' : iso;
  }

  Future<void> _pickDate(RelatedFormField f) async {
    final current = DateTime.tryParse(_values[f.key] ?? '');
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: current ?? now,
      firstDate: DateTime(now.year - 20),
      lastDate: DateTime(now.year + 20),
    );
    if (picked == null || !mounted) return;
    String p(int n) => n.toString().padLeft(2, '0');
    _set(f.key, '${picked.year}-${p(picked.month)}-${p(picked.day)}');
  }

  Future<void> _pickReference(RelatedFormField f) async {
    final filters = RelatedCreateLogic.referenceFilters(f, _values);
    final picked = await showAppModalBottomSheet<RelatedObjectCandidate>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _ReferencePicker(api: widget.api, kind: f.reference!, filters: filters, title: f.label),
    );
    if (picked == null || !mounted) return;
    _set(f.key, picked.id, label: RelatedObjectLogic.displayLabel(picked.code, picked.label));
  }
}

/// Chọn một hồ sơ cùng module (vd khách hàng của hợp đồng), tìm qua đúng đường tìm của "Đối tượng liên quan".
class _ReferencePicker extends StatefulWidget {
  final WorkspaceRelatedObjectsApi api;
  final String kind;
  final Map<String, String> filters;
  final String title;
  const _ReferencePicker({required this.api, required this.kind, required this.filters, required this.title});

  @override
  State<_ReferencePicker> createState() => _ReferencePickerState();
}

class _ReferencePickerState extends State<_ReferencePicker> {
  final TextEditingController _q = TextEditingController();
  Timer? _debounce;
  List<RelatedObjectCandidate> _results = const [];
  bool _loading = true;
  String? _error;
  int _seq = 0;

  @override
  void initState() {
    super.initState();
    _search();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _q.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    final seq = ++_seq;
    setState(() => _loading = true);
    final res = await widget.api.search(widget.kind, _q.text, filters: widget.filters);
    if (!mounted || seq != _seq) return;
    setState(() {
      _loading = false;
      _results = res.data ?? const [];
      _error = res.ok ? null : (res.error ?? 'Không tìm được hồ sơ lúc này.');
    });
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.75),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
              child: Text(widget.title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: _ink)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
              child: TextField(
                controller: _q,
                autofocus: true,
                decoration: InputDecoration(
                  isDense: true,
                  prefixIcon: const Icon(LucideIcons.search, size: 18),
                  hintText: 'Gõ mã hoặc tên để tìm…',
                  border: const OutlineInputBorder(),
                  suffixIcon: _loading
                      ? const Padding(
                          padding: EdgeInsets.all(12),
                          child: SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
                        )
                      : null,
                ),
                onChanged: (_) {
                  _debounce?.cancel();
                  _debounce = Timer(const Duration(milliseconds: 300), _search);
                },
              ),
            ),
            Flexible(
              child: ListView(shrinkWrap: true, children: [
                if (!_loading && _results.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(_error ?? 'Không có hồ sơ nào khớp.', style: TextStyle(color: _error != null ? _danger : _muted, fontSize: 13)),
                  ),
                for (final c in _results)
                  ListTile(
                    dense: true,
                    title: Text(RelatedObjectLogic.displayLabel(c.code, c.label), style: const TextStyle(fontSize: 13.5)),
                    subtitle: RelatedObjectLogic.candidateDescription(c.hint, c.status) == null
                        ? null
                        : Text(RelatedObjectLogic.candidateDescription(c.hint, c.status)!, style: const TextStyle(fontSize: 12)),
                    onTap: () => Navigator.of(context).pop(c),
                  ),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Bảng xem trước chỉ đọc dưới ô (vd dòng hàng hợp đồng sẽ nhận từ báo giá).
class _PreviewTable extends StatelessWidget {
  final RelatedCreatePreview preview;
  final String fallbackTitle;
  const _PreviewTable({required this.preview, required this.fallbackTitle});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: WebPalette.neutral50,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: WebPalette.neutral200),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(preview.title ?? fallbackTitle, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
        if (preview.note != null) Padding(padding: const EdgeInsets.only(top: 2), child: Text(preview.note!, style: const TextStyle(fontSize: 12, color: _muted))),
        if (preview.columns.isNotEmpty)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              headingRowHeight: 32,
              dataRowMinHeight: 28,
              dataRowMaxHeight: 40,
              columnSpacing: 16,
              columns: [
                for (final c in preview.columns)
                  DataColumn(label: Text(c.label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)), numeric: c.type != 'text'),
              ],
              rows: preview.rows.isEmpty
                  ? [
                      DataRow(cells: [
                        DataCell(const Text('Không có dòng nào.', style: TextStyle(fontSize: 12, color: _muted))),
                        for (var i = 1; i < preview.columns.length; i++) const DataCell(Text('')),
                      ]),
                    ]
                  : [
                      for (final row in preview.rows)
                        DataRow(cells: [
                          for (final c in preview.columns)
                            DataCell(Text(RelatedCreateLogic.formatPreviewCell(row[c.key], c.type), style: const TextStyle(fontSize: 12))),
                        ]),
                    ],
            ),
          ),
      ]),
    );
  }
}
