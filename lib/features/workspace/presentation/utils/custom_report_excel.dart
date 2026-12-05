import 'dart:io';
import 'dart:typed_data';

import 'package:excel/excel.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../domain/models/custom_report_models.dart';

/// Kiểu dòng trong trang tính (web `report-xlsx.ts`).
enum CustomReportSheetRowKind { intro, blank, title, header, body }

/// Một dòng của trang tính: ô chữ là `String`, ô số là `num` (tiền ghi SỐ THẬT, định dạng `#,##0` do ô).
class CustomReportSheetRow {
  final CustomReportSheetRowKind kind;
  final List<Object?> cells;

  /// Cột xuống dòng / cột tiền của bảng chứa dòng (chỉ dòng dữ liệu).
  final List<bool>? wrap;
  final List<bool>? money;

  const CustomReportSheetRow(this.kind, this.cells, {this.wrap, this.money});
}

/// Xuất tài liệu báo cáo riêng ra Excel — cùng cách web `customReportSheets` + `downloadReportXlsx`:
/// tiêu đề + điều kiện ("Phạm vi: ...") + ghi chú ở đầu, rồi lần lượt các bảng; số liệu `screenOnly` không vào tệp.
class CustomReportExcel {
  /// Giá trị ô ghi vào Excel — web `formatCustomCell(..., 'excel')`.
  static Object? excelCell(dynamic value, String format) {
    if (value == null || value == '') return '';
    if (value is num) {
      if (format == 'percent') return '${value.round()}%';
      if (format == 'money') return value.round();
      return value;
    }
    return CustomReportLogic.formatCell(value, format);
  }

  /// Dựng các dòng của trang tính từ tài liệu (đã lọc cột hiển thị).
  static List<CustomReportSheetRow> buildRows(CustomReportDocument doc) {
    final rows = <CustomReportSheetRow>[];
    final notes = doc.blocks
        .whereType<CustomReportTextBlock>()
        .map((b) => b.title != null ? '${b.title}: ${b.text}' : b.text);
    for (final line in [doc.title, if (doc.subtitle != null) doc.subtitle!, ...notes]) {
      rows.add(CustomReportSheetRow(CustomReportSheetRowKind.intro, [line]));
    }

    void table(String title, List<String> headers, List<List<Object?>> body, {List<bool>? wrap, List<bool>? money}) {
      if (rows.isNotEmpty) rows.add(const CustomReportSheetRow(CustomReportSheetRowKind.blank, []));
      rows.add(CustomReportSheetRow(CustomReportSheetRowKind.title, [title]));
      rows.add(CustomReportSheetRow(CustomReportSheetRowKind.header, headers));
      for (final r in body) {
        rows.add(CustomReportSheetRow(CustomReportSheetRowKind.body, r, wrap: wrap, money: money));
      }
      if (body.isEmpty) rows.add(const CustomReportSheetRow(CustomReportSheetRowKind.body, ['Không có dữ liệu']));
    }

    for (final block in doc.blocks) {
      switch (block) {
        case CustomReportKpisBlock():
          if (block.screenOnly) break;
          table(
            block.title ?? 'Số liệu chính',
            const ['Chỉ số', 'Giá trị', 'Ghi chú'],
            block.items.map((k) => <Object?>[k.label, k.value, k.hint ?? '']).toList(),
          );
        case CustomReportTableBlock():
          table(
            block.title ?? 'Bảng',
            block.columns.map((c) => c.label).toList(),
            block.rows.map((r) => block.columns.map((c) => excelCell(r[c.key], c.format)).toList()).toList(),
            wrap: block.columns.map((c) => c.wrap).toList(),
            money: block.columns.map((c) => c.format == 'money').toList(),
          );
        case CustomReportBarsBlock():
          table(
            block.title ?? 'Biểu đồ',
            ['', ...block.series.map((s) => s.name)],
            [
              for (var i = 0; i < block.labels.length; i++)
                <Object?>[block.labels[i], ...block.series.map((s) => i < s.values.length ? s.values[i] : 0)],
            ],
          );
        case CustomReportTextBlock():
          break;
      }
    }
    return rows;
  }

  /// Mã hoá tệp `.xlsx`. Ô chữ luôn ghi dạng chữ (không chạy như công thức).
  static Uint8List encode(CustomReportDocument doc) {
    final excel = Excel.createExcel();
    final defaultSheet = excel.getDefaultSheet() ?? 'Sheet1';
    var name = doc.title.replaceAll(RegExp(r'[\\/?*\[\]:]'), ' ').trim();
    if (name.length > 31) name = name.substring(0, 31);
    if (name.isEmpty) name = 'Báo cáo';
    if (name != defaultSheet) excel.rename(defaultSheet, name);
    final sheet = excel[name];

    final rows = buildRows(doc);
    final titleStyle = CellStyle(bold: true, fontSize: 12);
    final headerStyle = CellStyle(
      bold: true,
      backgroundColorHex: ExcelColor.fromHexString('#E2E8F0'),
      textWrapping: TextWrapping.WrapText,
      verticalAlign: VerticalAlign.Center,
    );
    final wrapStyle = CellStyle(textWrapping: TextWrapping.WrapText, verticalAlign: VerticalAlign.Top);
    final moneyStyle = CellStyle(numberFormat: NumFormat.standard_3, verticalAlign: VerticalAlign.Top);
    final bodyStyle = CellStyle(verticalAlign: VerticalAlign.Top);

    for (var r = 0; r < rows.length; r++) {
      final row = rows[r];
      for (var c = 0; c < row.cells.length; c++) {
        final value = row.cells[c];
        final cell = sheet.cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: r));
        if (value is int) {
          cell.value = IntCellValue(value);
        } else if (value is double) {
          cell.value = DoubleCellValue(value);
        } else {
          cell.value = TextCellValue(value?.toString() ?? '');
        }
        switch (row.kind) {
          case CustomReportSheetRowKind.intro:
          case CustomReportSheetRowKind.title:
            cell.cellStyle = titleStyle;
          case CustomReportSheetRowKind.header:
            cell.cellStyle = headerStyle;
          case CustomReportSheetRowKind.body:
            final isMoney = row.money != null && c < row.money!.length && row.money![c];
            final isWrap = row.wrap != null && c < row.wrap!.length && row.wrap![c];
            cell.cellStyle = isMoney ? moneyStyle : (isWrap ? wrapStyle : bodyStyle);
          case CustomReportSheetRowKind.blank:
            break;
        }
      }
    }

    // Độ rộng cột theo gợi ý của bảng đầu tiên (số ký tự), mặc định 16.
    final firstTable = doc.blocks.whereType<CustomReportTableBlock>().firstOrNull;
    if (firstTable != null) {
      for (var c = 0; c < firstTable.columns.length; c++) {
        final col = firstTable.columns[c];
        sheet.setColumnWidth(c, col.width ?? (col.wrap ? 40 : 16));
      }
    }

    final bytes = excel.encode();
    if (bytes == null || bytes.isEmpty) throw Exception('Không tạo được tệp Excel.');
    return Uint8List.fromList(bytes);
  }

  /// Ghi tệp vào thư mục tạm rồi mở hộp chia sẻ/lưu của hệ thống.
  static Future<void> share(CustomReportDocument doc) async {
    final bytes = encode(doc);
    final name = CustomReportLogic.fileName(doc);
    const mime = 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
    XFile file;
    try {
      final dir = await getTemporaryDirectory();
      final saved = await File('${dir.path}/$name').writeAsBytes(bytes, flush: true);
      file = XFile(saved.path, mimeType: mime, name: name);
    } catch (_) {
      file = XFile.fromData(bytes, mimeType: mime, name: name);
    }
    await SharePlus.instance.share(ShareParams(files: [file], fileNameOverrides: [name]));
  }
}
