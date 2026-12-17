import '../../../../core/utils/money_input_formatter.dart';

/// Form tạo nhanh hồ sơ ở module khác do module gốc mô tả (web `RelatedObjectCreateForm`) và logic thuần đi kèm
/// (web `related-object-create.model.ts`). Form chỉ giữ giá trị đang nhập; mọi quy tắc khác (định dạng, quyền, trùng lặp)
/// do module gốc kiểm khi tạo.

/// Mã lỗi 409 khi module gốc cần người dùng xác nhận (ví dụ trùng mã số thuế): gửi lại kèm `confirm: true`.
const String kRelatedObjectConfirmRequired = 'LINKABLE_CONFIRM_REQUIRED';

String? _opt(Object? v) {
  final s = v?.toString() ?? '';
  return s.isEmpty ? null : s;
}

class RelatedFormOption {
  final String value;
  final String label;
  final String? hint;
  const RelatedFormOption({required this.value, required this.label, this.hint});
}

/// Tham số lọc của ô tham chiếu: lấy từ ô `fromField` của form hoặc giá trị cố định.
class RelatedReferenceFilter {
  final String param;
  final String? fromField;
  final String? value;
  const RelatedReferenceFilter({required this.param, this.fromField, this.value});
}

class RelatedFormField {
  final String key;
  final String label;

  /// text | textarea | date | money | number | select | reference.
  final String type;
  final bool required;
  final String? hint;
  final String? placeholder;
  final int? maxLength;
  final num? min;
  final num? max;
  final List<RelatedFormOption> options;
  final String? reference;
  final List<RelatedReferenceFilter> filters;
  final String? requiredUnless;
  final bool preview;
  final Object? defaultValue;
  final String? defaultLabel;

  const RelatedFormField({
    required this.key,
    required this.label,
    required this.type,
    this.required = false,
    this.hint,
    this.placeholder,
    this.maxLength,
    this.min,
    this.max,
    this.options = const [],
    this.reference,
    this.filters = const [],
    this.requiredUnless,
    this.preview = false,
    this.defaultValue,
    this.defaultLabel,
  });

  factory RelatedFormField.fromJson(Map<String, dynamic> j) => RelatedFormField(
        key: j['key']?.toString() ?? '',
        label: j['label']?.toString() ?? '',
        type: j['type']?.toString() ?? 'text',
        required: j['required'] == true,
        hint: _opt(j['hint']),
        placeholder: _opt(j['placeholder']),
        maxLength: (j['maxLength'] as num?)?.toInt(),
        min: j['min'] as num?,
        max: j['max'] as num?,
        options: [
          for (final o in (j['options'] as List? ?? const []))
            if (o is Map)
              RelatedFormOption(value: o['value']?.toString() ?? '', label: o['label']?.toString() ?? '', hint: _opt(o['hint'])),
        ],
        reference: _opt(j['reference']),
        filters: [
          for (final f in (j['filters'] as List? ?? const []))
            if (f is Map)
              RelatedReferenceFilter(param: f['param']?.toString() ?? '', fromField: _opt(f['fromField']), value: _opt(f['value'])),
        ],
        requiredUnless: _opt(j['requiredUnless']),
        preview: j['preview'] == true,
        defaultValue: j['defaultValue'],
        defaultLabel: _opt(j['defaultLabel']),
      );
}

class RelatedCreateForm {
  final String kind;
  final String title;
  final String? subtitle;
  final String? submitLabel;
  final List<RelatedFormField> fields;

  const RelatedCreateForm({required this.kind, required this.title, this.subtitle, this.submitLabel, required this.fields});

  factory RelatedCreateForm.fromJson(dynamic data) {
    final j = data is Map ? (data['data'] is Map ? data['data'] as Map : data) : const {};
    return RelatedCreateForm(
      kind: j['kind']?.toString() ?? '',
      title: j['title']?.toString() ?? '',
      subtitle: _opt(j['subtitle']),
      submitLabel: _opt(j['submitLabel']),
      fields: [
        for (final f in (j['fields'] as List? ?? const []))
          if (f is Map) RelatedFormField.fromJson(Map<String, dynamic>.from(f)),
      ],
    );
  }
}

class RelatedPreviewColumn {
  final String key;
  final String label;

  /// text | number | money.
  final String type;
  const RelatedPreviewColumn({required this.key, required this.label, required this.type});
}

/// Bản xem trước chỉ đọc cho giá trị một ô có `preview` (web `RelatedObjectCreatePreview`).
class RelatedCreatePreview {
  final String field;
  final String value;
  final String? title;
  final String? note;
  final List<RelatedPreviewColumn> columns;
  final List<Map<String, dynamic>> rows;

  /// Ô cần điền: khoá ô → (giá trị, nhãn).
  final Map<String, ({Object value, String? label})> fill;

  const RelatedCreatePreview({
    required this.field,
    required this.value,
    this.title,
    this.note,
    this.columns = const [],
    this.rows = const [],
    this.fill = const {},
  });

  factory RelatedCreatePreview.fromJson(dynamic data) {
    final j = data is Map ? (data['data'] is Map ? data['data'] as Map : data) : const {};
    final fill = <String, ({Object value, String? label})>{};
    final rawFill = j['fill'];
    if (rawFill is Map) {
      for (final e in rawFill.entries) {
        final v = e.value;
        if (v is Map && v['value'] != null) fill[e.key.toString()] = (value: v['value'] as Object, label: _opt(v['label']));
      }
    }
    return RelatedCreatePreview(
      field: j['field']?.toString() ?? '',
      value: j['value']?.toString() ?? '',
      title: _opt(j['title']),
      note: _opt(j['note']),
      columns: [
        for (final c in (j['columns'] as List? ?? const []))
          if (c is Map)
            RelatedPreviewColumn(key: c['key']?.toString() ?? '', label: c['label']?.toString() ?? '', type: c['type']?.toString() ?? 'text'),
      ],
      rows: [
        for (final r in (j['rows'] as List? ?? const []))
          if (r is Map) Map<String, dynamic>.from(r),
      ],
      fill: fill,
    );
  }
}

/// Giá trị đang nhập và nhãn của ô tham chiếu đã chọn.
class RelatedCreateDraft {
  final Map<String, String> values;
  final Map<String, String> labels;
  const RelatedCreateDraft(this.values, this.labels);
}

class RelatedCreateLogic {
  RelatedCreateLogic._();

  static const _chooseTypes = {'select', 'reference', 'date'};

  /// Giá trị ban đầu theo `defaultValue` của từng ô (tiền thành chuỗi có dấu chấm ngăn nghìn).
  static RelatedCreateDraft initialDraft(RelatedCreateForm form) {
    final values = <String, String>{};
    final labels = <String, String>{};
    for (final f in form.fields) {
      final raw = f.defaultValue;
      if (raw == null) {
        values[f.key] = '';
      } else if (f.type == 'money') {
        values[f.key] = raw is num ? moneyInputText(raw) : '';
      } else if (f.type == 'number') {
        values[f.key] = raw is num ? '${raw is double && raw == raw.roundToDouble() ? raw.toInt() : raw}' : '';
      } else {
        values[f.key] = raw.toString();
      }
      if (f.defaultLabel != null && (values[f.key] ?? '').isNotEmpty) labels[f.key] = f.defaultLabel!;
    }
    return RelatedCreateDraft(values, labels);
  }

  /// Ô đang bắt buộc: `required`, hoặc `requiredUnless` mà ô kia còn trống.
  static bool isRequired(RelatedFormField f, Map<String, String> values) {
    if (f.required) return true;
    final other = f.requiredUnless;
    return other != null && (values[other] ?? '').trim().isEmpty;
  }

  /// Tham số lọc của ô tham chiếu theo giá trị hiện tại; ô nguồn trống thì không gửi tham số đó.
  static Map<String, String> referenceFilters(RelatedFormField f, Map<String, String> values) {
    final out = <String, String>{};
    for (final filter in f.filters) {
      final v = (filter.fromField != null ? (values[filter.fromField] ?? '') : (filter.value ?? '')).trim();
      if (v.isNotEmpty) out[filter.param] = v;
    }
    return out;
  }

  /// Ô tham chiếu lọc theo ô `key`: khi `key` đổi giá trị thì lựa chọn của chúng có thể không còn hợp.
  static List<String> dependentReferenceKeys(RelatedCreateForm form, String key) => [
        for (final f in form.fields)
          if (f.type == 'reference' && f.filters.any((x) => x.fromField == key)) f.key,
      ];

  /// Điền từ bản xem trước: chỉ ô có trong form, không phải chính ô xem trước, và đang trống (không đè chữ đã nhập).
  static ({Map<String, String> values, Map<String, String> labels, List<String> filled}) applyPreviewFill(
    RelatedCreateForm form,
    RelatedCreatePreview preview,
    Map<String, String> values,
    Map<String, String> labels,
  ) {
    final nextValues = {...values};
    final nextLabels = {...labels};
    final filled = <String>[];
    for (final f in form.fields) {
      final fill = preview.fill[f.key];
      if (fill == null || f.key == preview.field || (values[f.key] ?? '').trim().isNotEmpty) continue;
      final text = f.type == 'money' ? (fill.value is num ? moneyInputText(fill.value as num) : '') : fill.value.toString();
      if (text.isEmpty) continue;
      nextValues[f.key] = text;
      if (fill.label != null) nextLabels[f.key] = fill.label!;
      filled.add(f.key);
    }
    return (values: nextValues, labels: nextLabels, filled: filled);
  }

  /// Một ô của bảng xem trước: tiền VND, số kiểu Việt Nam, chữ giữ nguyên; trống là chuỗi rỗng.
  static String formatPreviewCell(Object? value, String type) {
    if (value == null || value == '') return '';
    if (type == 'text' || value is! num) return value.toString();
    return type == 'money' ? formatMoney(value) : formatMoney(value, decimalDigits: 3);
  }

  static num? _parseNumber(String text) {
    final t = text.trim();
    if (t.isEmpty) return null;
    return num.tryParse(t.replaceAll(',', '.'));
  }

  /// Lỗi đầu tiên cần báo trước khi gửi (ô bắt buộc trống, số không đọc được hoặc ngoài khoảng); không có thì `null`.
  static String? draftError(RelatedCreateForm form, Map<String, String> values) {
    for (final f in form.fields) {
      final text = (values[f.key] ?? '').trim();
      if (text.isEmpty) {
        if (isRequired(f, values)) return 'Vui lòng ${_chooseTypes.contains(f.type) ? 'chọn' : 'nhập'} ${f.label.toLowerCase()}.';
        continue;
      }
      if (f.type != 'money' && f.type != 'number') continue;
      final value = f.type == 'money' ? tryParseMoney(text) : _parseNumber(text);
      if (value == null) return '${f.label}: không đọc được số.';
      if (f.min != null && value < f.min!) return '${f.label} không được nhỏ hơn ${f.min}.';
      if (f.max != null && value > f.max!) return '${f.label} không được lớn hơn ${f.max}.';
    }
    return null;
  }

  /// Thân `POST /related-objects/create`: tiền và số thành số, ô trống thành `null`, chuỗi đã cắt khoảng trắng.
  static Map<String, dynamic> requestBody(RelatedCreateForm form, Map<String, String> values, {bool confirm = false}) {
    final out = <String, Object?>{};
    for (final f in form.fields) {
      final text = (values[f.key] ?? '').trim();
      if (f.type == 'money') {
        out[f.key] = tryParseMoney(text);
      } else if (f.type == 'number') {
        out[f.key] = _parseNumber(text);
      } else {
        out[f.key] = text.isEmpty ? null : text;
      }
    }
    return {'values': out, if (confirm) 'confirm': true};
  }

  /// Cảnh báo cần xác nhận (vd trùng mã số thuế) trong thân lỗi 409, nếu có.
  static ({String message, List<String> warnings})? confirmationOf(dynamic errorBody) {
    if (errorBody is! Map || errorBody['code'] != kRelatedObjectConfirmRequired) return null;
    final warnings = [
      for (final w in (errorBody['warnings'] as List? ?? const []))
        if (w is String && w.trim().isNotEmpty) w,
    ];
    final message = errorBody['message'];
    return (message: message is String && message.isNotEmpty ? message : 'Cần xác nhận trước khi tạo.', warnings: warnings);
  }
}
