import 'dart:math';

import '../../../../core/i18n/app_i18n.dart';
import '../../../../core/utils/money_input_formatter.dart';
import '../../domain/quotes/crm_quote_models.dart';
import '../common/crm_format.dart';
import 'crm_quote_extra_logic.dart';
import 'crm_quote_logic.dart';

/// Logic thuần của cột thêm nhanh, cột chuẩn bật/tắt và dòng tự do trong bảng dòng hàng báo giá (web
/// `quote-line-extras.model.ts`, `quote-line-columns-panel.tsx`, `use-my-saved-lines.ts`).

// --- Ô của cột thêm nhanh -------------------------------------------------------------------------------------------

bool crmIsNumericColumn(String type) => type == 'NUMBER' || type == 'MONEY';

/// Web `cellDisplay`: chữ hiển thị của ô (tiền, số theo vi-VN, ngày dd/mm/yyyy); không có giá trị thì rỗng.
String crmLineCellDisplay(CrmQuoteLineColumn column, Object? value) {
  if (value == null || value == '') return '';
  return switch (column.type) {
    'MONEY' => value is num ? formatMoney(value, decimalDigits: 2) : value.toString(),
    'NUMBER' => value is num ? formatMoney(value, decimalDigits: 4) : value.toString(),
    'DATE' => value is String ? (formatCrmDay(value).isEmpty ? value : formatCrmDay(value)) : '',
    _ => value.toString(),
  };
}

/// Chữ ban đầu của ô nhập: số theo kiểu gõ ô tiền ("1.500,25"), còn lại giữ nguyên.
String crmCellEditText(CrmQuoteLineColumn column, Object? value) {
  if (value == null) return '';
  if (crmIsNumericColumn(column.type) && value is num) return formatMoney(value, decimalDigits: 4);
  return value.toString();
}

/// Web `parseCellText`: chữ gõ → giá trị gửi server (rỗng là null: xoá ô); số sai hoặc quá dài trả lỗi.
({Object? value, String? error}) crmParseCellText(CrmQuoteLineColumn column, String text) {
  final trimmed = text.trim();
  if (trimmed.isEmpty) return (value: null, error: null);
  if (crmIsNumericColumn(column.type)) {
    final value = tryParseMoney(trimmed);
    if (value == null || value.abs() > 1e15) {
      return (value: null, error: 'crm.quotes.columns.error.number'.tr(args: {'name': column.label}));
    }
    return (value: value, error: null);
  }
  if (trimmed.length > kCrmLineColumnValueMax) {
    return (value: null, error: 'crm.quotes.columns.error.value_long'.tr(args: {'name': column.label, 'max': kCrmLineColumnValueMax}));
  }
  return (value: trimmed, error: null);
}

/// Phần `lineCells` của một dòng: chỉ ô đã đổi so với [line] (giá trị mới hoặc null là xoá); lỗi nhập trả câu tiếng Việt.
({Map<String, Object?> cells, String? error}) crmChangedCells(
  CrmQuoteLine line,
  List<CrmQuoteLineColumn> columns,
  Map<String, String> texts,
) {
  final cells = <String, Object?>{};
  for (final column in columns) {
    final text = texts[column.id];
    if (text == null) continue;
    final parsed = crmParseCellText(column, text);
    if (parsed.error != null) return (cells: const {}, error: parsed.error);
    final before = line.extraValues[column.id];
    final same = parsed.value == null ? before == null || before == '' : before == parsed.value;
    if (!same) cells[column.id] = parsed.value;
  }
  return (cells: cells, error: null);
}

// --- Định nghĩa cột -------------------------------------------------------------------------------------------------

final Set<String> _reserved = kCrmLineReservedColumnLabels.map(crmFoldExtraLabel).toSet();

/// Web `checkColumnLabel`: lỗi của tên cột (rỗng, quá dài, trùng cột khác, trùng cột có sẵn); [exceptId] là cột đang đổi tên.
String? crmCheckColumnLabel(String label, List<CrmQuoteLineColumn> columns, [String? exceptId]) {
  final text = label.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (text.isEmpty) return 'crm.quotes.columns.error.label_required'.tr();
  if (text.length > kCrmLineColumnLabelMax) return 'crm.quotes.columns.error.label_long'.tr(args: {'max': kCrmLineColumnLabelMax});
  final folded = crmFoldExtraLabel(text);
  if (columns.any((c) => c.id != exceptId && crmFoldExtraLabel(c.label) == folded)) {
    return 'crm.quotes.columns.error.duplicate'.tr(args: {'name': text});
  }
  CrmQuoteLineColumn? current;
  for (final c in columns) {
    if (c.id == exceptId) current = c;
  }
  if (_reserved.contains(folded) && !(current != null && crmFoldExtraLabel(current.label) == folded)) {
    return 'crm.quotes.columns.error.reserved'.tr(args: {'name': text});
  }
  return null;
}

/// `lineColumns` gửi lên (thay toàn bộ, thứ tự là thứ tự hiển thị; cột cũ giữ đúng kiểu đã đọc).
List<Map<String, dynamic>> crmColumnsSave(List<CrmQuoteLineColumn> columns) => [for (final c in columns) c.toSave()];

/// Cột chuẩn bật/tắt được với người xem (cột giá vốn, biên chỉ cho người xem giá vốn).
List<String> crmStandardColumnKeys({required bool costHidden}) => [
  for (final c in kCrmLineStandardColumns)
    if (!c.costOnly || !costHidden) c.key,
];

/// Nhãn cột chuẩn.
String crmStandardColumnLabel(String key) => 'crm.quotes.columns.standard.$key'.tr();

/// Cột đang "Lưu dùng lại" (trùng tên, không phân biệt hoa thường).
bool crmIsSavedColumn(List<CrmQuoteSavedColumn>? saved, String label) {
  final key = crmFoldExtraLabel(label);
  return key.isNotEmpty && saved != null && saved.any((c) => crmFoldExtraLabel(c.label) == key);
}

/// Tick ([on]) / bỏ tick "Lưu dùng lại" một cột: thay mục cùng tên hoặc thêm cuối; bỏ tick là gỡ.
({List<CrmQuoteSavedColumn> next, String? error}) crmSavedColumnsAfterToggle(
  List<CrmQuoteSavedColumn> current,
  CrmQuoteLineColumn column,
  bool on,
) {
  final key = crmFoldExtraLabel(column.label);
  final rest = current.where((c) => crmFoldExtraLabel(c.label) != key).toList();
  if (!on) return (next: rest, error: null);
  if (rest.length >= kCrmSavedColumnsMax) {
    return (next: current, error: 'crm.quotes.columns.saved_max'.tr(args: {'max': kCrmSavedColumnsMax}));
  }
  final entry = CrmQuoteSavedColumn(label: column.label, type: column.type);
  final at = current.indexWhere((c) => crmFoldExtraLabel(c.label) == key);
  if (at < 0) return (next: [...current, entry], error: null);
  return (next: [for (var i = 0; i < current.length; i++) i == at ? entry : current[i]], error: null);
}

// --- Danh sách cột duy nhất (web `columnRows`, `moveToken`, `moveBefore`, `buildSavedLayout`) -----------------------------

/// Một hàng của mục "Cột". [token] là mã trong thứ tự (`std:<khoá>` hoặc id cột thêm nhanh).
class CrmColumnRow {
  final String token;
  final bool isStd;

  /// Khoá cột chuẩn hoặc id cột thêm nhanh.
  final String id;
  final String label;

  /// Cột bắt buộc (STT, Mặt hàng, Số lượng): dời được, không tắt được.
  final bool fixed;
  final bool visible;
  final CrmQuoteLineColumn? column;
  const CrmColumnRow({
    required this.token,
    required this.isStd,
    required this.id,
    required this.label,
    required this.fixed,
    required this.visible,
    this.column,
  });
}

/// Nhãn cột chuẩn (kể cả cột bắt buộc).
String crmAnyStandardLabel(String key) => switch (key) {
  'lineNo' => 'crm.quotes.columns.standard.lineNo'.tr(),
  'material' => 'crm.quotes.columns.standard.material'.tr(),
  'quantity' => 'crm.quotes.columns.standard.quantity'.tr(),
  _ => crmStandardColumnLabel(key),
};

/// Hàng hiển thị theo thứ tự; cột giá vốn, biên không có cho người không được xem giá vốn (vẫn giữ trong thứ tự).
List<CrmColumnRow> crmColumnRows(
  List<String> order,
  List<CrmQuoteLineColumn> columns,
  List<String> hidden, {
  required bool costHidden,
}) {
  final byId = {for (final c in columns) c.id: c};
  final std = {for (final c in kCrmLineAllStandardColumns) crmStandardToken(c.key): c};
  final rows = <CrmColumnRow>[];
  for (final token in order) {
    final standard = std[token];
    if (standard != null) {
      if (standard.costOnly && costHidden) continue;
      rows.add(
        CrmColumnRow(
          token: token,
          isStd: true,
          id: standard.key,
          label: crmAnyStandardLabel(standard.key),
          fixed: standard.fixed,
          visible: standard.fixed || !hidden.contains(standard.key),
        ),
      );
      continue;
    }
    final column = byId[token];
    if (column != null) {
      rows.add(
        CrmColumnRow(
          token: token,
          isStd: false,
          id: column.id,
          label: column.label,
          fixed: false,
          visible: column.visible,
          column: column,
        ),
      );
    }
  }
  return rows;
}

/// Đặt [token] ngay trước [before], hoặc ngay sau [after]; không có cả hai (hoặc không thấy) thì xuống cuối.
List<String> crmMoveBefore(List<String> order, String token, String? before, [String? after]) {
  final rest = order.where((t) => t != token).toList();
  if (before != null) {
    final i = rest.indexOf(before);
    if (i >= 0) return [...rest.sublist(0, i), token, ...rest.sublist(i)];
  }
  if (after != null) {
    final i = rest.indexOf(after);
    if (i >= 0) return [...rest.sublist(0, i + 1), token, ...rest.sublist(i + 1)];
  }
  return [...rest, token];
}

/// Dời [token] một bước lên (-1) hoặc xuống (+1) so với hàng đang hiện kề bên ([shown]).
List<String> crmMoveToken(List<String> order, List<String> shown, String token, int delta) {
  final at = shown.indexOf(token);
  final to = at + delta;
  if (at < 0 || to < 0 || to >= shown.length) return [...order];
  return delta < 0 ? crmMoveBefore(order, token, shown[to]) : crmMoveBefore(order, token, null, shown[to]);
}

/// Mã cột thêm nhanh mới do client sinh (`[a-z0-9]{10}`).
String crmNewColumnId() {
  const chars = 'abcdefghijklmnopqrstuvwxyz0123456789';
  final r = Random.secure();
  return List.generate(10, (_) => chars[r.nextInt(chars.length)]).join();
}

/// Bố cục lưu làm mặc định: mọi cột chuẩn (thứ tự, ẩn hiện) và các cột thêm nhanh đã tick ([ticked] là tên đã gấp).
List<CrmQuoteSavedLayoutItem> crmBuildSavedLayout(
  List<String> order,
  List<CrmQuoteLineColumn> columns,
  List<String> hidden,
  Set<String> ticked,
) {
  final byId = {for (final c in columns) c.id: c};
  final std = {for (final c in kCrmLineAllStandardColumns) crmStandardToken(c.key): c};
  final items = <CrmQuoteSavedLayoutItem>[];
  for (final token in order) {
    final standard = std[token];
    if (standard != null) {
      items.add(CrmQuoteSavedLayoutItem.std(standard.key, visible: standard.fixed || !hidden.contains(standard.key)));
      continue;
    }
    final column = byId[token];
    if (column != null && ticked.contains(crmFoldExtraLabel(column.label))) {
      items.add(CrmQuoteSavedLayoutItem.col(column.label, type: column.type, visible: column.visible));
    }
  }
  return items;
}

// --- Dòng tự do -----------------------------------------------------------------------------------------------------

/// Ô nhập dòng tự do (web `FreeLineText`).
class CrmFreeLineText {
  final String name;
  final String unit;
  final String quantity;
  final String price;
  final String vat;
  const CrmFreeLineText({this.name = '', this.unit = '', this.quantity = '1', this.price = '', this.vat = ''});

  CrmFreeLineText copyWith({String? name, String? unit, String? quantity, String? price, String? vat}) => CrmFreeLineText(
    name: name ?? this.name,
    unit: unit ?? this.unit,
    quantity: quantity ?? this.quantity,
    price: price ?? this.price,
    vat: vat ?? this.vat,
  );
}

/// Web `buildFreeLine`: kiểm ô nhập rồi dựng thân thêm dòng (`freeName`, `unit`, `quantity`, `overrideUnitPrice`,
/// `overrideVatRate`); [field] là ô lỗi.
({Map<String, dynamic>? line, String? error, String? field}) crmBuildFreeLine(CrmFreeLineText text, {required bool taxByOrder}) {
  ({Map<String, dynamic>? line, String? error, String? field}) fail(String key, String field) =>
      (line: null, error: 'crm.quotes.free.error.$key'.tr(), field: field);
  final name = text.name.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (name.isEmpty) return fail('name', 'name');
  if (name.length > kCrmFreeLineNameMax) return fail('name_long', 'name');
  final unit = text.unit.trim();
  if (unit.isEmpty) return fail('unit', 'unit');
  final quantity = parseCrmNumber(text.quantity);
  if (quantity == null || quantity <= 0) return fail('quantity', 'quantity');
  if (text.price.trim().isEmpty) return fail('price', 'price');
  final price = tryParseMoney(text.price);
  if (price == null || price < 0) return fail('price_invalid', 'price');
  double? vat;
  if (!taxByOrder && text.vat.trim().isNotEmpty) {
    vat = parseCrmNumber(text.vat);
    if (vat == null || vat < 0 || vat > 100) return fail('vat', 'vat');
  }
  return (
    line: {'freeName': name, 'unit': unit, 'quantity': quantity, 'overrideUnitPrice': price, 'overrideVatRate': ?vat},
    error: null,
    field: null,
  );
}

String _itemKey(String name, String unit) => '${crmFoldExtraLabel(name)}|${crmFoldExtraLabel(unit)}';

/// Dòng đã nhớ trùng tên (không phân biệt hoa thường).
CrmQuoteSavedItem? crmMatchSavedItem(List<CrmQuoteSavedItem>? items, String name) {
  final key = crmFoldExtraLabel(name);
  if (key.isEmpty || items == null) return null;
  for (final i in items) {
    if (crmFoldExtraLabel(i.name) == key) return i;
  }
  return null;
}

/// Web `remember`: thêm hoặc cập nhật theo tên + ĐVT (đưa xuống cuối), giữ tối đa [kCrmSavedItemsMax] mục mới nhất.
List<CrmQuoteSavedItem> crmRememberItem(List<CrmQuoteSavedItem> current, CrmQuoteSavedItem item) {
  final next = [...current.where((e) => _itemKey(e.name, e.unit) != _itemKey(item.name, item.unit)), item];
  return next.length > kCrmSavedItemsMax ? next.sublist(next.length - kCrmSavedItemsMax) : next;
}

/// Web `forget`.
List<CrmQuoteSavedItem> crmForgetItem(List<CrmQuoteSavedItem> current, CrmQuoteSavedItem item) =>
    current.where((e) => _itemKey(e.name, e.unit) != _itemKey(item.name, item.unit)).toList();

/// Ô nhập điền sẵn khi gõ đúng tên đã nhớ: chỉ điền ô còn trống.
CrmFreeLineText crmFillFromSaved(CrmFreeLineText text, CrmQuoteSavedItem item, {required bool taxByOrder}) => text.copyWith(
  unit: text.unit.isEmpty ? item.unit : null,
  price: text.price.isEmpty ? formatMoney(item.unitPrice, decimalDigits: 2) : null,
  vat: taxByOrder || text.vat.isNotEmpty ? null : (item.vatRate == null ? '' : crmNumText(item.vatRate!)),
);

/// Số dòng tự do (ghi chú dưới tổng: không có giá vốn).
int crmFreeLineCount(List<CrmQuoteLine> lines) => lines.where((l) => l.isFree).length;
