import 'package:flutter/material.dart';

import '../../../../../core/i18n/app_i18n.dart';
import '../../../domain/models/report_center_models.dart';
import 'report_tone_colors.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Độ rộng một cột (px): theo gợi ý `width` (số ký tự) hoặc theo định dạng, giới hạn 72-260.
double reportColumnWidth(ReportColumn column) {
  final hint = column.width;
  final base = hint != null
      ? hint * 7.4 + 20
      : switch (column.format) {
          'money' => 112.0,
          'date' => 96.0,
          'datetime' => 128.0,
          'percent' || 'days' || 'hours' || 'number' => 84.0,
          _ => column.wrap ? 180.0 : 130.0,
        };
  return base.clamp(72.0, 260.0).toDouble();
}

/// Bảng của báo cáo: cuộn ngang, hàng tiêu đề cố định khi cuộn dọc (bảng dài có khung cuộn riêng), bấm tiêu đề để sắp,
/// ô `{v, tone}` tô màu, dòng tổng in đậm.
class ReportTableView extends StatefulWidget {
  final ReportTableBlock block;

  /// Số dòng tối đa hiện không cuộn riêng; bảng dài hơn nằm trong khung cao [maxBodyHeight].
  final int flatRowLimit;
  final double maxBodyHeight;

  const ReportTableView({super.key, required this.block, this.flatRowLimit = 12, this.maxBodyHeight = 440});

  @override
  State<ReportTableView> createState() => _ReportTableViewState();
}

class _ReportTableViewState extends State<ReportTableView> {
  String? _sortKey;
  bool _ascending = true;

  List<ReportRow> get _rows {
    final key = _sortKey;
    if (key == null) return widget.block.rows;
    final column = widget.block.columns.firstWhere((c) => c.key == key);
    return sortReportRows(widget.block.rows, column, ascending: _ascending);
  }

  void _sortBy(ReportColumn column) {
    setState(() {
      if (_sortKey == column.key) {
        if (_ascending) {
          _ascending = false;
        } else {
          _sortKey = null;
          _ascending = true;
        }
      } else {
        _sortKey = column.key;
        _ascending = true;
      }
    });
  }

  Alignment _alignment(ReportColumn c) => switch (c.alignment) {
        'right' => Alignment.centerRight,
        'center' => Alignment.center,
        _ => Alignment.centerLeft,
      };

  TextAlign _textAlign(ReportColumn c) => switch (c.alignment) {
        'right' => TextAlign.right,
        'center' => TextAlign.center,
        _ => TextAlign.left,
      };

  Widget _header(ReportColumn c) {
    final active = _sortKey == c.key;
    return InkWell(
      onTap: () => _sortBy(c),
      child: Container(
        width: reportColumnWidth(c),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
        alignment: _alignment(c),
        color: WebPalette.neutral100,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                c.label,
                textAlign: _textAlign(c),
                style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: ReportToneColors.ink),
              ),
            ),
            if (active)
              Icon(_ascending ? LucideIcons.arrowUp : LucideIcons.arrowDown, size: 12, color: ReportToneColors.blue),
          ],
        ),
      ),
    );
  }

  Widget _cell(ReportColumn c, ReportCell? cell, {bool bold = false}) {
    final text = ReportFormat.cell(cell, c);
    final tone = cell?.tone;
    final bg = ReportToneColors.background(tone);
    final label = Text(
      text,
      textAlign: _textAlign(c),
      softWrap: c.wrap,
      maxLines: c.wrap ? null : 1,
      overflow: c.wrap ? null : TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: 12,
        fontWeight: bold || (tone != null && tone != ReportTone.normal) ? FontWeight.w700 : FontWeight.w400,
        color: ReportToneColors.text(tone),
      ),
    );
    final value = cell?.value;
    Widget content = bg != null && text.isNotEmpty
        ? Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(6)),
            child: label,
          )
        : label;
    if (c.bar && value is num) {
      content = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          content,
          const SizedBox(height: 3),
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(
              value: (value / 100).clamp(0, 1).toDouble(),
              minHeight: 4,
              backgroundColor: WebPalette.neutral200,
              valueColor: AlwaysStoppedAnimation(ReportToneColors.accent(tone)),
            ),
          ),
        ],
      );
    }
    return Container(
      width: reportColumnWidth(c),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
      alignment: _alignment(c),
      child: content,
    );
  }

  Widget _row(List<ReportColumn> columns, ReportRow row, int index, {bool total = false}) {
    return Container(
      decoration: BoxDecoration(
        color: total
            ? WebPalette.neutral50
            : (index.isOdd ? WebPalette.neutral50Xfafbfd : Colors.white),
        border: const Border(bottom: BorderSide(color: ReportToneColors.border)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [for (final c in columns) _cell(c, row[c.key], bold: total)],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final block = widget.block;
    final columns = block.columns;
    final rows = _rows;
    final width = columns.fold<double>(0, (sum, c) => sum + reportColumnWidth(c));
    final long = rows.length > widget.flatRowLimit;

    final body = Column(
      mainAxisSize: MainAxisSize.min,
      children: [for (var i = 0; i < rows.length; i++) _row(columns, rows[i], i)],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (block.note != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(block.note!, style: const TextStyle(fontSize: 11.5, color: ReportToneColors.muted)),
          ),
        if (rows.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              border: Border.all(color: ReportToneColors.border),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              block.emptyText ?? 'workspace.report_center.table_empty'.tr(),
              style: const TextStyle(fontSize: 12.5, color: ReportToneColors.muted),
            ),
          )
        else
          Container(
            decoration: BoxDecoration(
              border: Border.all(color: ReportToneColors.border),
              borderRadius: BorderRadius.circular(8),
            ),
            clipBehavior: Clip.antiAlias,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: SizedBox(
                width: width,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(children: [for (final c in columns) _header(c)]),
                    const Divider(height: 1, color: ReportToneColors.border),
                    if (long)
                      ConstrainedBox(
                        constraints: BoxConstraints(maxHeight: widget.maxBodyHeight),
                        child: SingleChildScrollView(child: body),
                      )
                    else
                      body,
                    if (block.totals != null) _row(columns, block.totals!, 0, total: true),
                  ],
                ),
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            'workspace.report_center.row_count'.tr(args: {'count': rows.length}),
            style: const TextStyle(fontSize: 11, color: ReportToneColors.muted),
          ),
        ),
      ],
    );
  }
}
