import '../../../shared/utils/search_match.dart';
import 'report_models.dart';

/// Phần thuần của ứng dụng Báo cáo, theo web `report-model.ts` và `resolveReportPeriod` trong `report-contracts.ts`.

/// Phân hệ của nguồn suy từ tiền tố khoá (`hrm.trips` → `hrm`).
String reportModuleOf(String sourceKey) => sourceKey.split('.').first;

/// Đơn vị đã chọn cùng mọi đơn vị con (theo `parentId`).
List<String> expandReportUnits(Iterable<String> selected, List<ReportUnitOption> units) {
  final children = <String, List<String>>{};
  for (final u in units) {
    final parent = u.parentId;
    if (parent == null || parent.isEmpty) continue;
    children.putIfAbsent(parent, () => []).add(u.id);
  }
  final result = <String>[];
  final seen = <String>{};
  final stack = [...selected];
  while (stack.isNotEmpty) {
    final id = stack.removeLast();
    if (!seen.add(id)) continue;
    result.add(id);
    stack.addAll(children[id] ?? const []);
  }
  return result;
}

String _pad(int n) => n.toString().padLeft(2, '0');
String _iso(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${_pad(d.month)}-${_pad(d.day)}';

/// Ngày hôm nay theo giờ Việt Nam (UTC+7), dạng `YYYY-MM-DD`.
String reportVietnamToday([DateTime? now]) => _iso((now ?? DateTime.now()).toUtc().add(const Duration(hours: 7)));

/// Đổi kỳ chọn nhanh thành ngày cụ thể; [today] dạng `YYYY-MM-DD` theo giờ Việt Nam. Tuần bắt đầu thứ Hai.
({String? from, String? to}) resolveReportPeriod(String preset, String today, {String? customFrom, String? customTo}) {
  final parts = today.split('-').map(int.parse).toList();
  final y = parts[0], m = parts[1], d = parts[2];
  // DateTime.utc tự tràn tháng/ngày như Date.UTC của JS (vd tháng 0 → tháng 12 năm trước).
  DateTime utc(int yy, int mm, int dd) => DateTime.utc(yy, mm, dd);
  switch (preset) {
    case 'today':
      return (from: today, to: today);
    case 'this_week':
      final offset = (utc(y, m, d).weekday - DateTime.monday) % 7;
      return (from: _iso(utc(y, m, d - offset)), to: _iso(utc(y, m, d - offset + 6)));
    case 'this_month':
      return (from: _iso(utc(y, m, 1)), to: _iso(utc(y, m + 1, 0)));
    case 'last_month':
      return (from: _iso(utc(y, m - 1, 1)), to: _iso(utc(y, m, 0)));
    case 'this_quarter':
      final q = (m - 1) ~/ 3;
      return (from: _iso(utc(y, q * 3 + 1, 1)), to: _iso(utc(y, q * 3 + 4, 0)));
    case 'this_year':
      return (from: '$y-01-01', to: '$y-12-31');
    case 'custom':
      return (from: (customFrom ?? '').isEmpty ? null : customFrom, to: (customTo ?? '').isEmpty ? null : customTo);
    default:
      return (from: null, to: null);
  }
}

/// Ghép bộ lọc chung của trang vào câu hỏi của khối, chỉ theo bộ lọc nguồn nhận (web `withPageFilters`):
/// `period` khi nguồn có `pageFilters.period` và kỳ có ngày; `unitIds` (đã gồm đơn vị con) khi nguồn có `pageFilters.unit`.
Map<String, dynamic> withReportPageFilters(
  Map<String, dynamic> query, {
  required ({String? from, String? to}) period,
  required List<String> unitIds,
  ReportSourceDescriptor? source,
}) {
  final accepts = source?.pageFilters;
  final out = Map<String, dynamic>.from(query);
  if (accepts?.period != null && (period.from != null || period.to != null)) {
    out['period'] = {if (period.from != null) 'from': period.from, if (period.to != null) 'to': period.to};
  }
  if (accepts?.unit == true && unitIds.isNotEmpty) out['unitIds'] = unitIds;
  return out;
}

/// Số kiểu Việt Nam: nhóm nghìn bằng dấu chấm, thập phân bằng dấu phẩy, tối đa [maxFraction] chữ số (bỏ số 0 thừa).
String formatReportNumber(num value, {int maxFraction = 2}) {
  final negative = value < 0;
  var text = value.abs().toStringAsFixed(maxFraction);
  var intPart = text;
  var frac = '';
  final dot = text.indexOf('.');
  if (dot >= 0) {
    intPart = text.substring(0, dot);
    frac = text.substring(dot + 1).replaceFirst(RegExp(r'0+$'), '');
  }
  final grouped = intPart.replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => '.');
  text = frac.isEmpty ? grouped : '$grouped,$frac';
  return negative && text != '0' ? '-$text' : text;
}

final RegExp _dateRe = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$');
final RegExp _dateTimeRe = RegExp(r'^(\d{4})-(\d{2})-(\d{2}) (\d{2}:\d{2})$');

/// Giá trị một ô để hiện (web `formatCell`): danh mục ra nhãn, Có/Không, số kiểu Việt Nam, ngày dd/MM/yyyy,
/// giờ dd/MM/yyyy HH:mm.
String formatReportCell(dynamic value, ReportResultColumn column) {
  if (value == null || value == '') return '';
  switch (column.type) {
    case 'enum':
      final v = value.toString();
      for (final o in column.options) {
        if (o.value == v) return o.label;
      }
      return v;
    case 'bool':
      return value == true || value == 'true' ? 'Có' : 'Không';
    case 'number':
      return value is num ? formatReportNumber(value) : value.toString();
    case 'money':
      return value is num ? formatReportNumber(value, maxFraction: 0) : value.toString();
    case 'date':
      final m = _dateRe.firstMatch(value.toString());
      return m == null ? value.toString() : '${m[3]}/${m[2]}/${m[1]}';
    case 'datetime':
      final m = _dateTimeRe.firstMatch(value.toString());
      return m == null ? value.toString() : '${m[3]}/${m[2]}/${m[1]} ${m[4]}';
    default:
      return value.toString();
  }
}

/// Giá trị thẻ số: ô cuối của dòng đầu (web `ReportBlockView` kind `kpi`).
String reportKpiValue(ReportResult result) {
  if (result.columns.isEmpty) return '0';
  final column = result.columns.last;
  final row = result.rows.isEmpty ? const [] : result.rows.first;
  final value = row.length >= result.columns.length ? row[result.columns.length - 1] : null;
  final text = formatReportCell(value ?? 0, column);
  return text.isEmpty ? '0' : text;
}

/// Cặp nhãn – giá trị cho biểu đồ (web `chartSlices`): cột nhóm (ghép nếu nhiều) và chỉ số đầu tiên (`m0`...).
List<ReportSlice> reportChartSlices(ReportResult result) {
  final measure = result.columns.indexWhere((c) => RegExp(r'^m\d+$').hasMatch(c.key));
  if (measure < 0) return const [];
  return [
    for (final row in result.rows)
      () {
        final parts = <String>[];
        for (var i = 0; i < measure && i < row.length; i++) {
          final t = formatReportCell(row[i], result.columns[i]);
          if (t.isNotEmpty) parts.add(t);
        }
        final raw = measure < row.length ? row[measure] : null;
        final value = raw is num ? raw.toDouble() : (double.tryParse(raw?.toString() ?? '') ?? 0);
        return ReportSlice(
          label: parts.isEmpty ? '(trống)' : parts.join(' · '),
          value: value,
          display: formatReportCell(raw ?? 0, result.columns[measure]),
        );
      }(),
  ];
}

/// Xếp dòng bảng theo cột [index]: số theo giá trị, chữ không dấu; ô trống luôn ở cuối.
List<List<dynamic>> sortReportRows(List<List<dynamic>> rows, int index, {bool ascending = true}) {
  dynamic cell(List<dynamic> r) => index < r.length ? r[index] : null;
  bool empty(dynamic v) => v == null || v == '';
  final sorted = [...rows];
  sorted.sort((a, b) {
    final x = cell(a), y = cell(b);
    if (empty(x) && empty(y)) return 0;
    if (empty(x)) return 1;
    if (empty(y)) return -1;
    final int c;
    if (x is num && y is num) {
      c = x.compareTo(y);
    } else {
      c = foldSearchText(x.toString()).compareTo(foldSearchText(y.toString()));
    }
    return ascending ? c : -c;
  });
  return sorted;
}

/// Nhóm danh sách báo cáo (web `ReportNav`): `all`, `pinned`, `templates`, `mine`, `shared` hoặc khoá phân hệ.
bool reportInGroup(ReportSummary r, String group) {
  switch (group) {
    case 'all':
      return true;
    case 'pinned':
      return r.pinned;
    case 'templates':
      return r.isTemplate;
    case 'mine':
      return r.mine;
    case 'shared':
      return r.shared;
    default:
      return r.category == group;
  }
}

/// Lọc theo nhóm và ô tìm (không dấu, theo tên, mô tả, người tạo). Ghim lên đầu, giữ thứ tự máy chủ trả.
List<ReportSummary> filterReports(List<ReportSummary> reports, String group, String search) {
  final list = reports
      .where((r) => reportInGroup(r, group) && matchesSearch(search, [r.name, r.description, r.ownerName]))
      .toList();
  final pinned = list.where((r) => r.pinned).toList();
  return [...pinned, ...list.where((r) => !r.pinned)];
}

/// Các nhóm có báo cáo, theo thứ tự: Tất cả, Đã ghim, Mẫu hệ thống, Tôi tạo, Được chia sẻ, rồi từng phân hệ.
List<({String key, String label, int count})> reportGroups(List<ReportSummary> reports) {
  final groups = <({String key, String label})>[
    (key: 'all', label: 'Tất cả'),
    (key: 'pinned', label: 'Đã ghim'),
    (key: 'templates', label: 'Mẫu hệ thống'),
    (key: 'mine', label: 'Tôi tạo'),
    (key: 'shared', label: 'Được chia sẻ'),
    ...reportCategories,
  ];
  return [
    for (final g in groups)
      if (reports.any((r) => reportInGroup(r, g.key)) || g.key == 'all')
        (key: g.key, label: g.label, count: reports.where((r) => reportInGroup(r, g.key)).length),
  ];
}

/// Dòng phụ của thẻ báo cáo: nguồn gốc và phân hệ.
String reportOriginLabel(ReportSummary r) {
  final origin = r.isTemplate
      ? 'Mẫu hệ thống'
      : (r.mine ? 'Tôi tạo' : '${r.ownerName.isEmpty ? 'Người khác' : r.ownerName} chia sẻ');
  final category = reportCategoryLabel(r.category);
  return category.isEmpty ? origin : '$origin · $category';
}

/// Nhãn kỳ để hiện trên nút lọc; kỳ tự chọn hiện khoảng ngày.
String reportPeriodLabel(String preset, {String? from, String? to}) {
  if (preset != 'custom') return reportPeriodLabels[preset] ?? preset;
  String f(String? iso) {
    final m = _dateRe.firstMatch(iso ?? '');
    return m == null ? '…' : '${m[3]}/${m[2]}/${m[1]}';
  }

  return '${f(from)} – ${f(to)}';
}
