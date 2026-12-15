import '../../../domain/common/crm_directory_models.dart';
import '../../../domain/quotes/crm_quote_layout_models.dart';
import '../../../domain/quotes/crm_quote_models.dart';
import '../../../domain/quotes/crm_quote_support_models.dart';

/// Nhãn trạng thái in trên bản báo giá (dữ liệu in, giữ tiếng Việt như contracts `QUOTE_STATUS_LABELS`).
const Map<String, String> _kStatusPrintLabels = {
  'DRAFT': 'Nháp',
  'PENDING': 'Chờ duyệt',
  'REJECTED': 'Từ chối duyệt',
  'APPROVED': 'Đã duyệt',
  'SENT': 'Đã gửi khách',
  'ACCEPTED': 'Khách chấp nhận',
  'DECLINED': 'Khách từ chối',
  'EXPIRED': 'Hết hạn',
  'SUPERSEDED': 'Đã thay thế',
};

/// Một dòng hàng đã định dạng (web `QuoteLayoutLineRow`).
class CrmLayoutLineRow {
  final String id;
  final String category;
  final Map<String, String> cells;

  /// Chữ đã định dạng của cột thêm nhanh theo id cột; thiếu là ô trống.
  final Map<String, String> extras;
  const CrmLayoutLineRow({required this.id, required this.category, required this.cells, this.extras = const {}});
}

/// Cột thêm nhanh của báo giá in thêm ở cuối bảng dòng hàng (web `QuoteLayoutExtraColumn`).
class CrmLayoutExtraColumn {
  final String id;
  final String label;
  final String align;
  const CrmLayoutExtraColumn({required this.id, required this.label, required this.align});
}

/// Cột in của bảng dòng hàng: cột của mẫu ([key]) hoặc cột thêm nhanh ([extraId]) (web `PrintLineColumn`).
class CrmPrintLineColumn {
  final String key;
  final String? extraId;
  final String label;
  final double widthPct;
  final String align;
  const CrmPrintLineColumn({required this.key, this.extraId, required this.label, required this.widthPct, required this.align});
}

/// Dữ liệu một bản in (web `QuoteLayoutData`): giá trị biến, dòng hàng, dòng tổng đã định dạng sẵn.
class CrmQuoteLayoutData {
  final Map<String, String> values;
  final List<CrmLayoutLineRow> lines;
  final Map<String, String> totals;
  final String amountInWords;
  final String? companyLogo;

  /// Cột thêm nhanh đang hiện (theo thứ tự) in ở cuối bảng dòng hàng.
  final List<CrmLayoutExtraColumn> lineExtraColumns;

  /// Khoá cột in của mẫu bị tắt ở báo giá này (cột chuẩn tắt trong mục "Cột").
  final List<String> lineHiddenColumns;

  /// Thứ tự cột của báo giá (`std:<khoá>` và id cột thêm nhanh), chỉ có khi khác mặc định: bản in dựng cột theo thứ tự này;
  /// rỗng thì in theo thứ tự cột của mẫu, cột thêm nhanh ở cuối.
  final List<String> lineColumnOrder;

  /// Số trường thêm nhanh có giá trị (biến `extra.N.label|value`); lớn hơn 0 thì bản in tự thêm khối "Thông tin bổ sung".
  final int extraFieldCount;

  const CrmQuoteLayoutData({
    this.values = const {},
    this.lines = const [],
    this.totals = const {},
    this.amountInWords = '',
    this.companyLogo,
    this.extraFieldCount = 0,
    this.lineExtraColumns = const [],
    this.lineHiddenColumns = const [],
    this.lineColumnOrder = const [],
  });

  /// Bố cục cho xem trước, in, xuất file: gộp các khối tự thêm (contracts `withQuoteAutoBlocks`).
  CrmQuoteLayout layoutFor(CrmQuoteLayout layout) =>
      crmWithQuoteAutoBlocks(layout, extraFieldCount: extraFieldCount);

  /// Web `emptyQuoteLayoutData`.
  static const CrmQuoteLayoutData empty = CrmQuoteLayoutData();
}

String _two(int v) => v.toString().padLeft(2, '0');

/// `dd/mm/yyyy` theo giờ máy (web `formatLocalDate`).
String crmFormatLocalDate(DateTime d) => '${_two(d.day)}/${_two(d.month)}/${d.year}';

String _dateValue(String? value) {
  if (value == null || value.isEmpty) return '';
  if (RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value)) return crmFormatQuoteDate(value);
  final parsed = DateTime.tryParse(value);
  return parsed == null ? crmFormatQuoteDate(value) : crmFormatLocalDate(parsed.toLocal());
}

/// Web `extraFieldText`.
String _extraText(CrmQuoteExtraField field) {
  final value = field.value;
  if (value == '') return '';
  if (field.type == 'NUMBER') return value is num ? crmFormatQuoteNumber(value) : value.toString();
  if (field.type == 'DATE') {
    return value is String ? (crmFormatQuoteDate(value).isEmpty ? value : crmFormatQuoteDate(value)) : '';
  }
  return value.toString();
}

String _customText(CrmCustomFieldDefinition def, Object? value) {
  if (value == null || value == '') return '';
  if (def.fieldType == 'NUMBER') return value is num ? crmFormatQuoteNumber(value) : value.toString();
  if (def.fieldType == 'DATE') {
    return value is String ? (crmFormatQuoteDate(value).isEmpty ? value : crmFormatQuoteDate(value)) : '';
  }
  return value.toString();
}

/// Web `buildQuoteLayoutData`. Không lấy giá vốn, lợi nhuận (mẫu in không được lộ).
CrmQuoteLayoutData crmBuildQuoteLayoutData({
  required CrmQuoteDetail detail,
  CrmQuoteCustomerInfo? customer,
  List<CrmPerson> people = const [],
  List<CrmCustomFieldDefinition> customFields = const [],
  DateTime? now,
}) {
  final version = detail.version;
  final form = version.form;
  final totals = version.totals;
  CrmPerson? owner;
  for (final p in people) {
    if (p.userId == detail.ownerUserId) owner = p;
  }
  final orderDiscount = form.discountMode == 'ORDER' ? form.orderDiscount.amount : 0.0;
  final orderTax = form.taxMode == 'ORDER' ? form.orderTax.amount : 0.0;
  final lineTax = form.taxMode == 'LINE';

  final values = <String, String>{
    ...crmCompanyVariableValues(form.seller),
    'quote.code': detail.code,
    'quote.name': form.quoteName ?? detail.quoteName ?? '',
    'quote.date': form.quoteDate != null && form.quoteDate!.isNotEmpty
        ? _dateValue(form.quoteDate)
        : _dateValue(version.createdAt.isNotEmpty ? version.createdAt : detail.createdAt),
    'quote.validUntil': _dateValue(version.validUntil),
    'quote.priceDate': _dateValue(version.priceDate),
    'quote.versionNo': '${version.versionNo}',
    'quote.typeName': form.quoteTypeName ?? '',
    'quote.templateName': form.templateName ?? '',
    'quote.note': version.note ?? '',
    'quote.status': _kStatusPrintLabels[version.status] ?? '',
    'customer.code': customer?.code ?? detail.customerCode,
    'customer.name': customer?.name ?? detail.customerName,
    'customer.taxCode': customer?.taxCode ?? '',
    'customer.address': customer?.address ?? '',
    'customer.phone': customer?.phone ?? '',
    'customer.email': customer?.email ?? '',
    'opportunity.code': '',
    'opportunity.name': detail.opportunityId != null ? (detail.opportunityName ?? '') : '',
    'owner.name': owner?.displayName ?? '',
    'owner.email': '',
    'owner.phone': '',
    // Biến chữ ký người lập đã bỏ: mẫu cũ còn dùng thì in rỗng.
    'owner.title': '',
    'owner.contact': '',
    'totals.subtotal': crmFormatQuoteMoney(totals.netAmount + orderDiscount),
    'totals.discount': crmFormatQuoteMoney(totals.discountAmount),
    'totals.fees': crmFormatQuoteMoney(form.feesAmount),
    'totals.vat': crmFormatQuoteMoney(totals.vatAmount),
    'totals.grandTotal': crmFormatQuoteMoney(totals.totalAmount),
    'totals.amountInWords': crmAmountInWordsVi(totals.totalAmount),
    'today': crmFormatLocalDate(now ?? DateTime.now()),
  };

  final defs = {for (final d in customFields) d.id: d};
  form.customFields.forEach((id, value) {
    final def = defs[id];
    if (def == null) return;
    values['$kCrmLayoutCustomPrefix$id'] = _customText(def, value);
  });

  // Trường thêm nhanh: chỉ in dòng có giá trị, theo thứ tự đã lưu.
  final extras = form.extraFields.where((f) => _extraText(f).isNotEmpty).toList();
  for (var i = 0; i < extras.length; i++) {
    values[crmLayoutExtraVariable(i + 1, 'label')] = extras[i].label;
    values[crmLayoutExtraVariable(i + 1, 'value')] = _extraText(extras[i]);
  }

  final extraColumns = form.lineColumns.where((c) => c.visible).toList();
  final hiddenPrint = [for (final key in form.hiddenLineColumns) ...?kCrmLineHiddenPrintKeys[key]];

  final lines = <CrmLayoutLineRow>[];
  for (var i = 0; i < version.lines.length; i++) {
    final line = version.lines[i];
    lines.add(
      CrmLayoutLineRow(
        id: line.id,
        category: line.category ?? '',
        cells: {
          'index': '${i + 1}',
          'materialCode': line.materialCode,
          'materialName': line.materialName,
          'unit': line.unit,
          'quantity': crmFormatQuoteNumber(line.quantity),
          'listPrice': crmFormatQuoteMoney(line.listPrice),
          'discountPercent': line.discountPercent != 0 ? crmFormatQuotePercent(line.discountPercent) : '',
          'unitPrice': crmFormatQuoteMoney(line.unitPrice),
          'lineAmount': crmFormatQuoteMoney(line.lineAmount),
          'vatRate': lineTax ? crmFormatQuotePercent(line.vatRate) : '',
          'vatAmount': lineTax ? crmFormatQuoteMoney(line.vatAmount) : '',
          'lineTotal': crmFormatQuoteMoney(lineTax ? line.lineTotal : line.lineAmount),
          'category': line.category ?? '',
        },
        extras: {for (final c in extraColumns) c.id: crmLineCellPrintText(c, line.extraValues[c.id])},
      ),
    );
  }

  return CrmQuoteLayoutData(
    values: values,
    lines: lines,
    totals: {
      'subtotal': crmFormatQuoteMoney(totals.netAmount + orderDiscount),
      'lineDiscount': crmFormatQuoteMoney(totals.discountAmount - orderDiscount),
      'orderDiscount': crmFormatQuoteMoney(orderDiscount),
      'fees': crmFormatQuoteMoney(form.feesAmount),
      'shipping': crmFormatQuoteMoney(totals.shippingAmount),
      'vat': crmFormatQuoteMoney(totals.vatAmount),
      'orderTax': crmFormatQuoteMoney(orderTax),
      'grandTotal': crmFormatQuoteMoney(totals.totalAmount),
    },
    amountInWords: crmAmountInWordsVi(totals.totalAmount),
    companyLogo: (version.sellerLogo ?? '').isEmpty ? null : version.sellerLogo,
    extraFieldCount: extras.length,
    lineExtraColumns: [
      for (final c in extraColumns)
        CrmLayoutExtraColumn(
          id: c.id,
          label: c.label,
          // Tiêu đề và ô cùng kiểu canh lề: cột chữ mà mọi ô có chữ đều trông như số thì canh phải.
          align: crmLineColumnAlign(c.type, lines.map((l) => l.extras[c.id] ?? '')),
        ),
    ],
    lineHiddenColumns: hiddenPrint,
    lineColumnOrder:
        form.lineColumnOrder.isNotEmpty &&
            !crmIsDefaultLineColumnOrder(form.lineColumnOrder, [for (final c in form.lineColumns) c.id])
        ? form.lineColumnOrder
        : const [],
  );
}

/// Phần chiều ngang tối đa của các cột thêm nhanh (cộng lại) và độ rộng mỗi cột (web `EXTRA_COLUMNS_MAX_SHARE_PCT`).
const double _kExtraColumnsMaxSharePct = 45;
const double _kExtraColumnPct = 10;

/// Web `visibleLineColumns`: cột hiện của mẫu (bỏ cột chuẩn bị tắt ở báo giá, luôn còn ít nhất một cột) co lại cho vừa, nối
/// thêm cột thêm nhanh ở cuối (mỗi cột 10%, tổng không quá 45%); độ rộng chuẩn hoá về 100%. Không có cột thêm nhanh và cột
/// tắt thì y như trước.
List<CrmPrintLineColumn> crmVisibleLineColumns(CrmLayoutBlock block, [CrmQuoteLayoutData? data]) {
  final hidden = data?.lineHiddenColumns ?? const <String>[];
  final extraColumns = data?.lineExtraColumns ?? const <CrmLayoutExtraColumn>[];
  final shown = block.lineColumns.where((c) => c.visible && !hidden.contains(c.key)).toList();
  final visible = shown.isNotEmpty ? shown : block.lineColumns.where((c) => c.visible).toList();
  final extraShare = extraColumns.isEmpty
      ? 0.0
      : (extraColumns.length * _kExtraColumnPct).clamp(0, _kExtraColumnsMaxSharePct).toDouble();
  final total = visible.fold<double>(0, (s, c) => s + c.widthPct);
  final combined = [
    for (final c in visible)
      CrmPrintLineColumn(
        key: c.key,
        label: c.label,
        align: c.align,
        widthPct: (total > 0 ? c.widthPct / total : 1 / visible.length) * (100 - extraShare),
      ),
    for (final c in extraColumns)
      CrmPrintLineColumn(
        key: 'x:${c.id}',
        extraId: c.id,
        label: c.label,
        align: c.align,
        widthPct: extraShare / extraColumns.length,
      ),
  ];
  final order = data?.lineColumnOrder ?? const <String>[];
  if (order.isEmpty) return combined;
  // In theo thứ tự cột của báo giá: cột của mẫu đứng ở vị trí của cột chuẩn tương ứng (cùng vị trí giữ thứ tự của mẫu), cột
  // thêm nhanh ở vị trí của chính nó; cột không có trong thứ tự xuống cuối (web `visibleLineColumns`).
  int position(CrmPrintLineColumn c) {
    final token = c.extraId ?? 'std:${kCrmLinePrintKeyStandard[c.key] ?? ''}';
    final at = order.indexOf(token);
    return at < 0 ? order.length : at;
  }

  final indexed = [
    for (var i = 0; i < combined.length; i++) (column: combined[i], index: i, at: position(combined[i])),
  ];
  indexed.sort((a, b) => a.at != b.at ? a.at.compareTo(b.at) : a.index.compareTo(b.index));
  return [for (final e in indexed) e.column];
}

/// Web `lineCellText`: cột của mẫu lấy ở `cells`, cột thêm nhanh lấy ở `extras` (thiếu là ô trống).
String crmLineCellText(CrmLayoutLineRow line, CrmPrintLineColumn column) =>
    column.extraId != null ? (line.extras[column.extraId] ?? '') : (line.cells[column.key] ?? '');

/// Web `lineCellText` (dữ liệu in): tiền, số theo vi-VN, ngày dd/mm/yyyy; văn bản giữ nguyên.
String crmLineCellPrintText(CrmQuoteLineColumn column, Object? value) {
  if (value == null || value == '') return '';
  return switch (column.type) {
    'MONEY' => value is num ? crmFormatQuoteMoney(value) : value.toString(),
    'NUMBER' => value is num ? crmFormatQuoteNumber(value, 4) : value.toString(),
    'DATE' => value is String ? (crmFormatQuoteDate(value).isEmpty ? value : crmFormatQuoteDate(value)) : '',
    _ => value.toString(),
  };
}

/// Web `printableTermItems`: bỏ mục điều khoản có giá trị rỗng sau khi thay biến (như "Ghi chú:" khi báo giá không có ghi
/// chú), số thứ tự nối liền; mục chữ cố định của mẫu thì giữ.
List<CrmLayoutLabelValue> crmPrintableTermItems(List<CrmLayoutLabelValue> items, String Function(String) bind) =>
    items.where((i) => bind(i.value).trim().isNotEmpty).toList();

/// Một hàng bảng in: tiêu đề nhóm ([group] khác null) hoặc dòng hàng.
class CrmLayoutTableRow {
  final String? group;
  final CrmLayoutLineRow? line;
  final bool stripe;
  const CrmLayoutTableRow({this.group, this.line, this.stripe = false});
}

/// Web `lineTableRows`.
List<CrmLayoutTableRow> crmLineTableRows(CrmLayoutBlock block, List<CrmLayoutLineRow> lines, String ungroupedLabel) {
  final rows = <CrmLayoutTableRow>[];
  String? current;
  var stripe = false;
  for (final line in lines) {
    if (block.showGroupByCategory && line.category != current) {
      current = line.category;
      rows.add(CrmLayoutTableRow(group: line.category.isEmpty ? ungroupedLabel : line.category));
      stripe = false;
    }
    rows.add(CrmLayoutTableRow(line: line, stripe: stripe));
    stripe = !stripe;
  }
  return rows;
}

/// Logo khối đầu trang (web `companyHeaderLogo`).
String? crmCompanyHeaderLogo(CrmLayoutBlock block, CrmQuoteLayoutData data) {
  if (block.logoFromOrganization && (data.companyLogo ?? '').isNotEmpty) return data.companyLogo;
  return block.logo;
}

final RegExp _embedded = RegExp(r'^data:image/(png|jpeg);base64,([A-Za-z0-9+/]+=*)$');

/// Ảnh nhúng PNG/JPEG (web `isEmbeddedImage`): trả `(type, base64)` hoặc null.
({String type, String base64})? crmEmbeddedImage(String? src) {
  if (src == null) return null;
  final m = _embedded.firstMatch(src);
  if (m == null) return null;
  return (type: m.group(1)!, base64: m.group(2)!);
}
