import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../domain/report_logic.dart';
import '../../domain/report_models.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Trạng thái tải số liệu của một khối.
class ReportBlockState {
  final bool loading;
  final ReportResult? result;
  final String? error;

  const ReportBlockState({this.loading = false, this.result, this.error});
}

const String _emptyText = 'Không có dữ liệu trong phạm vi và bộ lọc này.';

/// Màu chữ thẻ số theo `tone` (web `TONE`).
Color reportToneColor(String tone) {
  switch (tone) {
    case 'accent':
      return WebPalette.info600X1d4ed8;
    case 'good':
      return WebPalette.success700X047857;
    case 'warn':
      return WebPalette.warning700Xb45309;
    case 'bad':
      return WebPalette.danger600Xb91c1c;
    default:
      return WebPalette.neutral900;
  }
}

/// Thẻ số: số lớn, tên khối, màu theo tone; lỗi hiện câu máy chủ trả.
class ReportKpiTile extends StatelessWidget {
  final ReportBlock block;
  final ReportBlockState state;

  const ReportKpiTile({super.key, required this.block, required this.state});

  @override
  Widget build(BuildContext context) {
    final result = state.result;
    final value = state.error != null
        ? '–'
        : result != null
        ? reportKpiValue(result)
        : '…';
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: WebPalette.neutral200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: 24,
              height: 1.15,
              fontWeight: FontWeight.w800,
              color: reportToneColor(block.tone),
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 2),
          Text(block.title, style: const TextStyle(fontSize: 12.5, color: WebPalette.neutral600)),
          if (state.error != null) ...[
            const SizedBox(height: 3),
            Text(state.error!, style: const TextStyle(fontSize: 11.5, color: WebPalette.danger500)),
          ],
        ],
      ),
    );
  }
}

/// Khối bảng / cột / tròn trong khung có tiêu đề và số dòng.
class ReportSectionCard extends StatelessWidget {
  final ReportBlock block;
  final ReportBlockState state;

  const ReportSectionCard({super.key, required this.block, required this.state});

  @override
  Widget build(BuildContext context) {
    final result = state.result;
    Widget body;
    if (state.error != null) {
      body = Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Text(state.error!, style: const TextStyle(fontSize: 13, color: WebPalette.danger500)),
      );
    } else if (result == null) {
      body = const Padding(
        padding: EdgeInsets.symmetric(vertical: 20),
        child: Center(
          child: Text('Đang tải…', style: TextStyle(fontSize: 13, color: WebPalette.neutral500)),
        ),
      );
    } else {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (block.kind == 'bar')
            ReportBarView(result: result)
          else if (block.kind == 'donut')
            ReportDonutView(result: result)
          else
            ReportTableView(result: result),
          if (result.truncated)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                'Chỉ hiện ${result.rows.length} dòng đầu. Thu hẹp kỳ hoặc bộ lọc để xem đủ.',
                style: const TextStyle(fontSize: 11.5, color: WebPalette.warning700Xb45309),
              ),
            ),
        ],
      );
    }
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: WebPalette.neutral200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  block.title,
                  style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: WebPalette.neutral800),
                ),
              ),
              if (state.loading && result != null)
                const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 1.5))
              else if (result != null && state.error == null)
                Text('${result.rows.length} dòng', style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral500)),
            ],
          ),
          const SizedBox(height: 8),
          body,
        ],
      ),
    );
  }
}

/// Bảng: cuộn ngang, chạm tiêu đề cột để sắp xếp, ô xuống dòng. Hiện dần từng 100 dòng cho nhẹ máy.
class ReportTableView extends StatefulWidget {
  final ReportResult result;

  const ReportTableView({super.key, required this.result});

  @override
  State<ReportTableView> createState() => _ReportTableViewState();
}

class _ReportTableViewState extends State<ReportTableView> {
  static const int _page = 100;
  int? _sortCol;
  bool _asc = true;
  int _shown = _page;

  @override
  void didUpdateWidget(covariant ReportTableView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.result, widget.result)) {
      _shown = _page;
      if (_sortCol != null && _sortCol! >= widget.result.columns.length) _sortCol = null;
    }
  }

  double _width(ReportResultColumn c) {
    if (c.numeric) return 110;
    if (c.type == 'date') return 105;
    if (c.type == 'datetime') return 140;
    return 170;
  }

  void _toggleSort(int i) {
    setState(() {
      if (_sortCol == i) {
        _asc = !_asc;
      } else {
        _sortCol = i;
        _asc = true;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final result = widget.result;
    if (result.rows.isEmpty || result.columns.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 16),
        child: Center(
          child: Text(_emptyText, style: TextStyle(fontSize: 12.5, color: WebPalette.neutral400)),
        ),
      );
    }
    final rows = _sortCol == null ? result.rows : sortReportRows(result.rows, _sortCol!, ascending: _asc);
    final visible = rows.take(_shown).toList();
    final remaining = rows.length - visible.length;
    const headStyle = TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: WebPalette.neutral700);
    const cellStyle = TextStyle(fontSize: 12.5, color: WebPalette.neutral900, height: 1.3);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Table(
            defaultColumnWidth: const FixedColumnWidth(150),
            columnWidths: {
              for (var i = 0; i < result.columns.length; i++) i: FixedColumnWidth(_width(result.columns[i])),
            },
            border: const TableBorder(horizontalInside: BorderSide(color: WebPalette.neutral200)),
            defaultVerticalAlignment: TableCellVerticalAlignment.top,
            children: [
              TableRow(
                decoration: const BoxDecoration(color: WebPalette.neutral100),
                children: [
                  for (var i = 0; i < result.columns.length; i++)
                    Semantics(
                      button: true,
                      label: 'Sắp xếp theo ${result.columns[i].label}',
                      child: InkWell(
                        onTap: () => _toggleSort(i),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                          child: Row(
                            mainAxisAlignment: result.columns[i].numeric
                                ? MainAxisAlignment.end
                                : MainAxisAlignment.start,
                            children: [
                              Flexible(child: Text(result.columns[i].label, style: headStyle)),
                              if (_sortCol == i)
                                Icon(
                                  _asc ? LucideIcons.arrowUp : LucideIcons.arrowDown,
                                  size: 13,
                                  color: WebPalette.info500,
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              for (final row in visible)
                TableRow(
                  children: [
                    for (var i = 0; i < result.columns.length; i++)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
                        child: Text(
                          formatReportCell(i < row.length ? row[i] : null, result.columns[i]),
                          textAlign: result.columns[i].numeric ? TextAlign.right : TextAlign.left,
                          style: cellStyle,
                        ),
                      ),
                  ],
                ),
            ],
          ),
        ),
        if (remaining > 0)
          TextButton(
            onPressed: () => setState(() => _shown += _page),
            child: Text('Xem thêm ${math.min(_page, remaining)} dòng (còn $remaining)'),
          ),
      ],
    );
  }
}

/// Biểu đồ cột: thanh ngang có nhãn và số, tối đa 12 mục (bấm để xem hết).
class ReportBarView extends StatefulWidget {
  final ReportResult result;

  const ReportBarView({super.key, required this.result});

  @override
  State<ReportBarView> createState() => _ReportBarViewState();
}

class _ReportBarViewState extends State<ReportBarView> {
  static const int _max = 12;
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final slices = reportChartSlices(widget.result);
    if (slices.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 16),
        child: Center(
          child: Text(_emptyText, style: TextStyle(fontSize: 12.5, color: WebPalette.neutral400)),
        ),
      );
    }
    final shown = _all ? slices : slices.take(_max).toList();
    final peak = slices.fold<double>(0, (m, s) => math.max(m, s.value.abs()));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final s in shown)
          Padding(
            padding: const EdgeInsets.only(bottom: 9),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(s.label, style: const TextStyle(fontSize: 12.5, color: WebPalette.neutral700)),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      s.display.isEmpty ? '0' : s.display,
                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: WebPalette.neutral900),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Container(
                  height: 8,
                  decoration: BoxDecoration(color: WebPalette.neutral100, borderRadius: BorderRadius.circular(4)),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: FractionallySizedBox(
                      widthFactor: peak > 0 ? (s.value.abs() / peak).clamp(0.0, 1.0) : 0,
                      child: Container(
                        decoration: BoxDecoration(
                          color: WebPalette.info400X3b82f6,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        if (slices.length > _max)
          TextButton(
            onPressed: () => setState(() => _all = !_all),
            child: Text(_all ? 'Thu gọn' : 'Xem tất cả ${slices.length} mục'),
          ),
      ],
    );
  }
}

const List<Color> _palette = [
  WebPalette.info400X3b82f6,
  WebPalette.success500X10b981,
  WebPalette.warning500,
  WebPalette.danger400Xef4444,
  Color(0xFF8B5CF6),
  WebPalette.info600X06b6d4,
  Color(0xFFEC4899),
  WebPalette.success400X84cc16,
  WebPalette.neutral500,
];

/// Biểu đồ tròn trên mobile: dải tỉ lệ và danh sách nhãn – số – phần trăm.
class ReportDonutView extends StatelessWidget {
  final ReportResult result;

  const ReportDonutView({super.key, required this.result});

  @override
  Widget build(BuildContext context) {
    final slices = reportChartSlices(result);
    final total = slices.fold<double>(0, (t, s) => t + (s.value > 0 ? s.value : 0));
    if (slices.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 16),
        child: Center(
          child: Text(_emptyText, style: TextStyle(fontSize: 12.5, color: WebPalette.neutral400)),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (total > 0)
          ClipRRect(
            borderRadius: BorderRadius.circular(5),
            child: SizedBox(
              height: 10,
              child: Row(
                children: [
                  for (var i = 0; i < slices.length; i++)
                    if (slices[i].value > 0)
                      Expanded(
                        flex: math.max(1, (slices[i].value / total * 1000).round()),
                        child: Container(color: _palette[i % _palette.length]),
                      ),
                ],
              ),
            ),
          ),
        const SizedBox(height: 10),
        for (var i = 0; i < slices.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 7),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Container(
                    width: 9,
                    height: 9,
                    decoration: BoxDecoration(color: _palette[i % _palette.length], shape: BoxShape.circle),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(slices[i].label, style: const TextStyle(fontSize: 12.5, color: WebPalette.neutral700)),
                ),
                const SizedBox(width: 8),
                Text(
                  slices[i].display.isEmpty ? '0' : slices[i].display,
                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: WebPalette.neutral900),
                ),
                SizedBox(
                  width: 56,
                  child: Text(
                    total > 0 && slices[i].value > 0
                        ? '${formatReportNumber(slices[i].value / total * 100, maxFraction: 1)}%'
                        : '0%',
                    textAlign: TextAlign.right,
                    style: const TextStyle(fontSize: 12, color: WebPalette.neutral500),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
