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

/// Contracts `QUOTE_SIGNATURE_LIMITS`: một ô nhiều dòng, tối đa 1000 ký tự và 10 dòng.
const int kCrmSignatureMax = 1000;
const int kCrmSignatureRows = 10;

/// Chữ ký gửi server: bỏ khoảng trắng hai đầu, rỗng là null; quá dài thì trả lỗi tiếng Việt.
({String? signature, String? error}) crmBuildSignature(String text) {
  final value = text.trim();
  if (value.length > kCrmSignatureMax) {
    return (signature: null, error: 'crm.quotes.signature.error.too_long'.tr(args: {'max': kCrmSignatureMax}));
  }
  if (value.split(RegExp(r'\r?\n')).length > kCrmSignatureRows) {
    return (signature: null, error: 'crm.quotes.signature.error.lines'.tr(args: {'max': kCrmSignatureRows}));
  }
  return (signature: value.isEmpty ? null : value, error: null);
}

/// Giống nhau sau khi bỏ khoảng trắng hai đầu.
bool crmSameSignature(String a, String b) => a.trim() == b.trim();

/// Một dòng tóm tắt khi thu gọn: dòng đầu có chữ.
String crmSignatureSummary(String text) {
  for (final line in text.split(RegExp(r'\r?\n'))) {
    if (line.trim().isNotEmpty) return line.trim();
  }
  return 'crm.quotes.signature.none'.tr();
}

/// Chữ ký cho xem trước báo giá chưa lưu.
String? crmPreviewSignature(String? text) {
  if (text == null) return null;
  final built = crmBuildSignature(text);
  return built.error != null ? null : built.signature;
}
