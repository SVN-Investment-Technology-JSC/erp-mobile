import '../../../../core/i18n/app_i18n.dart';
import '../../domain/quotes/crm_quote_models.dart';
import 'crm_quote_logic.dart';

/// Logic thuần của trường thêm nhanh và "Lưu dùng lại" (web `quote-form-edit.model.ts` phần `ExtraRow`,
/// `use-my-saved-fields.ts`). Trường thêm nhanh là văn bản tự do nhiều dòng (không còn chọn kiểu).

// --- Trường thêm nhanh ----------------------------------------------------------------------------------------------

/// Contracts `QUOTE_EXTRA_FIELDS_MAX`, `QUOTE_EXTRA_FIELD_LABEL_MAX`, `QUOTE_EXTRA_FIELD_VALUE_MAX`.
const int kCrmExtraFieldsMax = 30;
const int kCrmExtraLabelMax = 100;
const int kCrmExtraValueMax = 1000;

int _extraSeq = 0;

/// Một dòng đang nhập; [key] chỉ để nhận dòng trên màn, [id] là mã server cấp (rỗng với dòng mới).
class CrmExtraRow {
  final String key;
  final String id;
  final String label;

  /// Văn bản tự do, nhiều dòng (dữ liệu cũ kiểu số, ngày hiện giá trị đã lưu dạng chữ).
  final String value;

  CrmExtraRow({String? key, this.id = '', this.label = '', this.value = ''}) : key = key ?? 'extra-new-${++_extraSeq}';

  CrmExtraRow copyWith({String? label, String? value}) =>
      CrmExtraRow(key: key, id: id, label: label ?? this.label, value: value ?? this.value);

  /// Dòng trống hẳn (chưa gõ gì) thì bỏ qua khi lưu, như hàng trống cuối bảng Excel.
  bool get isBlank => label.trim().isEmpty && value.trim().isEmpty;
}

/// Giá trị đã lưu → chữ (web `String(value)`): số không kèm `.0`.
String crmExtraValueText(Object value) => value is num ? crmNumText(value) : value.toString();

/// Web `extraRowsOf`.
List<CrmExtraRow> crmExtraRowsOf(List<CrmQuoteExtraField> fields) => [
  for (final f in fields) CrmExtraRow(key: 'extra-${f.id}', id: f.id, label: f.label, value: crmExtraValueText(f.value)),
];

/// So tên không phân biệt hoa thường, gộp khoảng trắng.
String crmFoldExtraLabel(String label) => label.replaceAll(RegExp(r'\s+'), ' ').trim().toLowerCase();

/// Web `buildExtraFields`: `extraFields` gửi server theo thứ tự dòng (kiểu luôn là văn bản); lỗi nhập trả câu tiếng Việt.
/// Tên trùng trường cấu hình sẵn được phép; trùng nhau thì báo lỗi.
({List<Map<String, dynamic>> fields, String? error}) crmBuildExtraFields(List<CrmExtraRow> rows) {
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
    if (!seen.add(crmFoldExtraLabel(label))) return fail('crm.quotes.extra.error.duplicate', {'name': label});
    final value = row.value.trim();
    if (value.length > kCrmExtraValueMax) {
      return fail('crm.quotes.extra.error.value_long', {'name': label, 'max': kCrmExtraValueMax});
    }
    fields.add({if (row.id.isNotEmpty) 'id': row.id, 'label': label, 'type': 'TEXT', 'value': value});
  }
  return (fields: fields, error: null);
}

/// Trường thêm nhanh cho xem trước báo giá chưa lưu (web `blankQuoteDetail`): chỉ dòng có tên và giá trị.
List<CrmQuoteExtraField> crmPreviewExtraFields(List<CrmExtraRow> rows) {
  final out = <CrmQuoteExtraField>[];
  for (final row in rows) {
    final label = row.label.trim();
    final value = row.value.trim();
    if (label.isEmpty || value.isEmpty) continue;
    out.add(CrmQuoteExtraField(id: row.id.isEmpty ? 'x${out.length}' : row.id, label: label, value: value));
  }
  return out;
}

/// Chuẩn hoá để so "có thay đổi chưa".
String crmExtraRowsKey(List<CrmExtraRow> rows) =>
    rows.where((r) => !r.isBlank).map((r) => '${r.id}|${r.label.trim()}|${r.value.trim()}').join(';');

// --- Lưu dùng lại ---------------------------------------------------------------------------------------------------

/// Contracts `QUOTE_SAVED_FIELDS_MAX`.
const int kCrmSavedFieldsMax = 20;

/// Hàng trường thêm nhanh dựng sẵn từ danh sách đã lưu (đúng thứ tự, dòng mới không có id) cho báo giá mới.
List<CrmExtraRow> crmExtraRowsFromSaved(List<CrmQuoteExtraField> saved) => [
  for (final f in saved) CrmExtraRow(label: f.label, value: crmExtraValueText(f.value)),
];

/// Hàng đang được lưu dùng lại (trùng tên, không phân biệt hoa thường).
bool crmIsSavedRow(List<CrmQuoteExtraField>? saved, CrmExtraRow row) {
  final key = crmFoldExtraLabel(row.label);
  return key.isNotEmpty && saved != null && saved.any((f) => crmFoldExtraLabel(f.label) == key);
}

/// Web `useMySavedFields.toggle`: danh sách gửi `PUT /quote-saved-fields/me` khi tick ([on]) hoặc bỏ tick một hàng. Tick: lưu
/// tên và giá trị hiện tại (thay mục cùng tên hoặc thêm cuối); bỏ tick: gỡ mục cùng tên. Lỗi nhập trả câu tiếng Việt.
({List<Map<String, dynamic>> fields, String? error}) crmSavedFieldsAfterToggle(
  List<CrmQuoteExtraField> current,
  CrmExtraRow row,
  bool on,
) {
  Map<String, dynamic> entry(CrmQuoteExtraField f) => {'label': f.label, 'type': 'TEXT', 'value': crmExtraValueText(f.value)};
  final key = crmFoldExtraLabel(row.label);
  if (!on) {
    return (fields: [for (final f in current) if (crmFoldExtraLabel(f.label) != key) entry(f)], error: null);
  }
  final built = crmBuildExtraFields([CrmExtraRow(label: row.label, value: row.value)]);
  if (built.error != null) return (fields: const [], error: built.error);
  if (built.fields.isEmpty) return (fields: const [], error: 'crm.quotes.extra.saved.need_label'.tr());
  final field = built.fields.first;
  final next = <Map<String, dynamic>>[];
  var replaced = false;
  for (final f in current) {
    if (crmFoldExtraLabel(f.label) == key) {
      next.add(field);
      replaced = true;
    } else {
      next.add(entry(f));
    }
  }
  if (!replaced) {
    if (current.length >= kCrmSavedFieldsMax) {
      return (fields: const [], error: 'crm.quotes.extra.saved.max'.tr(args: {'max': kCrmSavedFieldsMax}));
    }
    next.add(field);
  }
  return (fields: next, error: null);
}
