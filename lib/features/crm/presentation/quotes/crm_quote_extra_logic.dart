import '../../../../core/i18n/app_i18n.dart';
import '../../../../core/utils/money_input_formatter.dart';
import '../../domain/quotes/crm_quote_models.dart';
import '../../domain/quotes/crm_quote_support_models.dart';
import 'crm_quote_logic.dart';

/// Logic thuần của trường thêm nhanh và chữ ký báo giá (web `quote-form-edit.model.ts` phần `ExtraRow`,
/// `quote-signature.model.ts`).

// --- Trường thêm nhanh ----------------------------------------------------------------------------------------------

/// Contracts `QUOTE_EXTRA_FIELDS_MAX`, `QUOTE_EXTRA_FIELD_LABEL_MAX`, `QUOTE_EXTRA_FIELD_VALUE_MAX`.
const int kCrmExtraFieldsMax = 30;
const int kCrmExtraLabelMax = 100;
const int kCrmExtraValueMax = 1000;

/// Contracts `QUOTE_EXTRA_FIELD_TYPES`.
const List<String> kCrmExtraFieldTypes = ['TEXT', 'NUMBER', 'DATE'];

/// Số lẻ tối đa của trường kiểu Số (web `VnNumberInput maxDecimals={4}`).
const int kCrmExtraNumberDecimals = 4;

String crmExtraTypeLabel(String type) => 'crm.quotes.extra.type.${type.toLowerCase()}'.tr();

int _extraSeq = 0;

/// Một dòng đang nhập; [key] chỉ để nhận dòng trên màn, [id] là mã server cấp (rỗng với dòng mới).
class CrmExtraRow {
  final String key;
  final String id;
  final String label;

  /// `TEXT` | `NUMBER` | `DATE`.
  final String type;

  /// Nhập dạng chữ: số theo kiểu gõ ô tiền ("1.500,25"), ngày `yyyy-mm-dd`.
  final String value;

  CrmExtraRow({String? key, this.id = '', this.label = '', this.type = 'TEXT', this.value = ''})
    : key = key ?? 'extra-new-${++_extraSeq}';

  CrmExtraRow copyWith({String? label, String? type, String? value}) =>
      CrmExtraRow(key: key, id: id, label: label ?? this.label, type: type ?? this.type, value: value ?? this.value);

  /// Dòng trống hẳn (chưa gõ gì) thì bỏ qua khi lưu, như hàng trống cuối bảng Excel.
  bool get isBlank => label.trim().isEmpty && value.trim().isEmpty;
}

/// Web `extraRowsOf`.
List<CrmExtraRow> crmExtraRowsOf(List<CrmQuoteExtraField> fields) => [
  for (final f in fields)
    CrmExtraRow(
      key: 'extra-${f.id}',
      id: f.id,
      label: f.label,
      type: f.type,
      value: f.value is num ? formatMoney(f.value as num, decimalDigits: kCrmExtraNumberDecimals) : f.value.toString(),
    ),
];

/// So tên không phân biệt hoa thường, gộp khoảng trắng.
String crmFoldExtraLabel(String label) => label.replaceAll(RegExp(r'\s+'), ' ').trim().toLowerCase();

/// Web `definitionNamed`: trường cấu hình sẵn đang bật trùng tên [label].
CrmCustomFieldDefinition? crmDefinitionNamed(List<CrmCustomFieldDefinition> definitions, String label) {
  final folded = crmFoldExtraLabel(label);
  if (folded.isEmpty) return null;
  for (final f in crmActiveFields(definitions)) {
    if (crmFoldExtraLabel(f.name) == folded) return f;
  }
  return null;
}

/// Giá trị đã đổi kiểu của một dòng (số là số; còn lại là chữ); null là số sai.
Object? _extraValue(CrmExtraRow row) {
  final text = row.value.trim();
  if (row.type != 'NUMBER' || text.isEmpty) return text;
  return tryParseMoney(text);
}

/// Web `buildExtraFields`: `extraFields` gửi server theo thứ tự dòng; lỗi nhập trả câu tiếng Việt.
({List<Map<String, dynamic>> fields, String? error}) crmBuildExtraFields(
  List<CrmExtraRow> rows, [
  List<CrmCustomFieldDefinition> definitions = const [],
]) {
  ({List<Map<String, dynamic>> fields, String? error}) fail(String key, [Map<String, Object?>? args]) =>
      (fields: const [], error: key.tr(args: args));
  final filled = rows.where((r) => !r.isBlank).toList();
  if (filled.length > kCrmExtraFieldsMax) return fail('crm.quotes.extra.error.max', {'max': kCrmExtraFieldsMax});
  final seen = <String>{};
  final fields = <Map<String, dynamic>>[];
  for (final row in filled) {
    final label = row.label.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (label.isEmpty) return fail('crm.quotes.extra.error.label_required');
    if (label.length > kCrmExtraLabelMax) return fail('crm.quotes.extra.error.label_long', {'max': kCrmExtraLabelMax});
    final folded = crmFoldExtraLabel(label);
    if (!seen.add(folded)) return fail('crm.quotes.extra.error.duplicate', {'name': label});
    if (row.id.isEmpty && crmDefinitionNamed(definitions, label) != null) {
      return fail('crm.quotes.extra.error.defined', {'name': label});
    }
    if (row.value.trim().length > kCrmExtraValueMax) {
      return fail('crm.quotes.extra.error.value_long', {'name': label, 'max': kCrmExtraValueMax});
    }
    final value = _extraValue(row);
    if (value == null) return fail('crm.quotes.extra.error.number', {'name': label});
    fields.add({if (row.id.isNotEmpty) 'id': row.id, 'label': label, 'type': row.type, 'value': value});
  }
  return (fields: fields, error: null);
}

/// Trường thêm nhanh cho xem trước báo giá chưa lưu (web `blankQuoteDetail`): chỉ dòng có giá trị.
List<CrmQuoteExtraField> crmPreviewExtraFields(List<CrmExtraRow> rows) {
  final out = <CrmQuoteExtraField>[];
  for (final row in rows) {
    final label = row.label.trim();
    final value = _extraValue(row);
    if (label.isEmpty || value == null || value == '') continue;
    out.add(CrmQuoteExtraField(id: row.id.isEmpty ? 'x${out.length}' : row.id, label: label, type: row.type, value: value));
  }
  return out;
}

/// Chuẩn hoá để so "có thay đổi chưa".
String crmExtraRowsKey(List<CrmExtraRow> rows) => rows
    .where((r) => !r.isBlank)
    .map((r) => '${r.id}|${r.label.trim()}|${r.type}|${r.value.trim()}')
    .join(';');

// --- Chữ ký báo giá ------------------------------------------------------------------------------------------------

/// Contracts `QUOTE_SIGNATURE_LIMITS`.
const Map<String, int> kCrmSignatureLimits = {'name': 100, 'title': 100, 'phone': 30, 'email': 120};
const int kCrmSignatureLinesMax = 5;
const int kCrmSignatureLineMax = 200;

/// Mục "Chữ ký báo giá" đang nhập (web `SignatureState`): [lines] là ô nhiều dòng, mỗi dòng một dòng in.
class CrmSignatureState {
  final String name;
  final String title;
  final String phone;
  final String email;
  final String lines;

  const CrmSignatureState({this.name = '', this.title = '', this.phone = '', this.email = '', this.lines = ''});

  factory CrmSignatureState.of(CrmQuoteSignature? s) => s == null
      ? const CrmSignatureState()
      : CrmSignatureState(name: s.name, title: s.title, phone: s.phone, email: s.email, lines: s.lines.join('\n'));

  CrmSignatureState copyWith({String? name, String? title, String? phone, String? email, String? lines}) =>
      CrmSignatureState(
        name: name ?? this.name,
        title: title ?? this.title,
        phone: phone ?? this.phone,
        email: email ?? this.email,
        lines: lines ?? this.lines,
      );

  String text(String field) => switch (field) {
    'name' => name,
    'title' => title,
    'phone' => phone,
    'email' => email,
    _ => lines,
  };

  CrmSignatureState withField(String field, String value) => switch (field) {
    'name' => copyWith(name: value),
    'title' => copyWith(title: value),
    'phone' => copyWith(phone: value),
    'email' => copyWith(email: value),
    _ => copyWith(lines: value),
  };

  List<String> get lineList => lines.split(RegExp(r'\r?\n')).map((l) => l.trim()).where((l) => l.isNotEmpty).toList();

  bool get isEmpty =>
      name.trim().isEmpty && title.trim().isEmpty && phone.trim().isEmpty && email.trim().isEmpty && lineList.isEmpty;

  /// Giống nhau sau khi bỏ khoảng trắng hai đầu và dòng trống (web `sameSignature`).
  bool same(CrmSignatureState o) =>
      name.trim() == o.name.trim() &&
      title.trim() == o.title.trim() &&
      phone.trim() == o.phone.trim() &&
      email.trim() == o.email.trim() &&
      lineList.join('\n') == o.lineList.join('\n');

  /// Một dòng tóm tắt khi thu gọn (web `signatureSummary`).
  String get summary {
    final parts = [name.trim(), title.trim(), phone.trim()].where((p) => p.isNotEmpty).toList();
    return parts.isEmpty ? 'crm.quotes.signature.none'.tr() : parts.join(' · ');
  }
}

/// Web `buildSignature`: chữ ký gửi server (null là chữ ký trống); lỗi nhập trả câu tiếng Việt.
({Map<String, dynamic>? signature, String? error}) crmBuildSignature(CrmSignatureState state) {
  for (final entry in kCrmSignatureLimits.entries) {
    if (state.text(entry.key).trim().length > entry.value) {
      return (
        signature: null,
        error: 'crm.quotes.signature.error.too_long'.tr(
          args: {'label': 'crm.quotes.signature.field.${entry.key}'.tr(), 'max': entry.value},
        ),
      );
    }
  }
  final lines = state.lineList;
  if (lines.length > kCrmSignatureLinesMax) {
    return (signature: null, error: 'crm.quotes.signature.error.lines'.tr(args: {'max': kCrmSignatureLinesMax}));
  }
  if (lines.any((l) => l.length > kCrmSignatureLineMax)) {
    return (signature: null, error: 'crm.quotes.signature.error.line_long'.tr(args: {'max': kCrmSignatureLineMax}));
  }
  if (state.isEmpty) return (signature: null, error: null);
  return (
    signature: {
      'name': state.name.trim(),
      'title': state.title.trim(),
      'phone': state.phone.trim(),
      'email': state.email.trim(),
      'lines': lines,
    },
    error: null,
  );
}

/// Chữ ký dựng sẵn cho xem trước báo giá chưa lưu (web `previewSignature`).
CrmQuoteSignature? crmPreviewSignature(CrmSignatureState? state) {
  if (state == null) return null;
  final built = crmBuildSignature(state);
  final s = built.signature;
  if (built.error != null || s == null) return null;
  return CrmQuoteSignature.fromJson(s);
}
