import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../../../../core/i18n/app_i18n.dart';
import '../../../domain/models/report_center_models.dart';
import 'report_tone_colors.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';

/// Giá trị trục / nhãn của biểu đồ theo `format` (tiền hiện gọn).
String reportChartValueText(double value, String format) {
  if (format == 'money') return ReportFormat.moneyCompact(value);
  return ReportFormat.value(value, format == 'text' ? 'number' : format);
}

String _short(String label, int max) => label.length <= max ? label : '${label.substring(0, max - 1)}…';

/// Biểu đồ của báo cáo: `bar`, `stacked` (cột), `hbar` (thanh ngang), `pie` (tròn), `line` (đường), vẽ bằng `fl_chart`.
class ReportChartView extends StatelessWidget {
  final ReportChartBlock block;

  const ReportChartView({super.key, required this.block});

  bool get _hasData => block.labels.isNotEmpty && block.series.any((s) => s.values.any((v) => v != 0));

  @override
  Widget build(BuildContext context) {
    if (!_hasData) {
      return Text('workspace.report_center.chart_empty'.tr(),
          style: const TextStyle(fontSize: 12.5, color: ReportToneColors.muted));
    }
    return switch (block.kind) {
      'pie' => _pie(),
      'hbar' => _hbar(),
      'line' => _line(),
      'stacked' => _columns(stacked: true),
      _ => _columns(stacked: false),
    };
  }

  double _valueAt(ReportChartSeries s, int i) => i < s.values.length ? s.values[i] : 0;

  /// Chú giải: màu theo chuỗi (cột/đường nhiều chuỗi).
  Widget _legend() {
    if (block.series.length < 2) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Wrap(
        spacing: 12,
        runSpacing: 4,
        children: [
          for (var s = 0; s < block.series.length; s++)
            Row(mainAxisSize: MainAxisSize.min, children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: ReportToneColors.chart(block.series[s], 0, s),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 4),
              Text(block.series[s].name, style: const TextStyle(fontSize: 11.5, color: ReportToneColors.muted)),
            ]),
        ],
      ),
    );
  }

  Widget _scrollable(int points, double minPerPoint, Widget Function(double width) build) {
    return LayoutBuilder(builder: (context, c) {
      final width = math.max(c.maxWidth, points * minPerPoint);
      final chart = SizedBox(width: width, height: 220, child: build(width));
      return width > c.maxWidth ? SingleChildScrollView(scrollDirection: Axis.horizontal, child: chart) : chart;
    });
  }

  FlTitlesData _titles({required int labelMax}) => FlTitlesData(
        topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
        rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
        leftTitles: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            reservedSize: 46,
            getTitlesWidget: (value, meta) => SideTitleWidget(
              meta: meta,
              child: Text(reportChartValueText(value, block.format),
                  style: const TextStyle(fontSize: 9.5, color: ReportToneColors.muted)),
            ),
          ),
        ),
        bottomTitles: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            reservedSize: 28,
            getTitlesWidget: (value, meta) {
              final i = value.round();
              if (value != i.toDouble() || i < 0 || i >= block.labels.length) return const SizedBox.shrink();
              return SideTitleWidget(
                meta: meta,
                child: Text(_short(block.labels[i], labelMax),
                    style: const TextStyle(fontSize: 9.5, color: ReportToneColors.muted)),
              );
            },
          ),
        ),
      );

  FlGridData get _grid => const FlGridData(
        show: true,
        drawVerticalLine: false,
        getDrawingHorizontalLine: _gridLine,
      );

  static FlLine _gridLine(double value) => const FlLine(color: ReportToneColors.border, strokeWidth: 0.7);

  Widget _columns({required bool stacked}) {
    final seriesCount = block.series.length;
    final groups = <BarChartGroupData>[];
    for (var i = 0; i < block.labels.length; i++) {
      if (stacked) {
        var from = 0.0;
        final items = <BarChartRodStackItem>[];
        for (var s = 0; s < seriesCount; s++) {
          final v = _valueAt(block.series[s], i);
          items.add(BarChartRodStackItem(from, from + v, ReportToneColors.chart(block.series[s], i, s)));
          from += v;
        }
        groups.add(BarChartGroupData(x: i, barRods: [
          BarChartRodData(
            toY: from,
            width: 18,
            color: Colors.transparent,
            rodStackItems: items,
            borderRadius: BorderRadius.circular(3),
          ),
        ]));
      } else {
        groups.add(BarChartGroupData(x: i, barsSpace: 2, barRods: [
          for (var s = 0; s < seriesCount; s++)
            BarChartRodData(
              toY: _valueAt(block.series[s], i),
              width: seriesCount > 1 ? 10 : 18,
              color: ReportToneColors.chart(block.series[s], i, s),
              borderRadius: BorderRadius.circular(3),
            ),
        ]));
      }
    }
    return Column(children: [
      _scrollable(
        block.labels.length,
        seriesCount > 1 ? 54 : 44,
        (_) => BarChart(BarChartData(
          barGroups: groups,
          gridData: _grid,
          borderData: FlBorderData(show: false),
          titlesData: _titles(labelMax: 7),
          barTouchData: BarTouchData(
            touchTooltipData: BarTouchTooltipData(
              getTooltipItem: (group, gi, rod, ri) => BarTooltipItem(
                '${block.labels[group.x]}\n${reportChartValueText(rod.toY, block.format)}',
                const TextStyle(color: Colors.white, fontSize: 11),
              ),
            ),
          ),
        )),
      ),
      _legend(),
    ]);
  }

  Widget _line() {
    final lines = <LineChartBarData>[
      for (var s = 0; s < block.series.length; s++)
        LineChartBarData(
          spots: [for (var i = 0; i < block.labels.length; i++) FlSpot(i.toDouble(), _valueAt(block.series[s], i))],
          color: ReportToneColors.chart(block.series[s], 0, s),
          barWidth: 2.4,
          isCurved: false,
          dotData: const FlDotData(show: true),
        ),
    ];
    return Column(children: [
      _scrollable(
        block.labels.length,
        44,
        (_) => LineChart(LineChartData(
          lineBarsData: lines,
          gridData: _grid,
          borderData: FlBorderData(show: false),
          titlesData: _titles(labelMax: 7),
          minY: 0,
        )),
      ),
      _legend(),
    ]);
  }

  Widget _pie() {
    final series = block.series.first;
    final total = [for (var i = 0; i < block.labels.length; i++) _valueAt(series, i).abs()].fold<double>(0, (a, b) => a + b);
    final sections = <PieChartSectionData>[];
    for (var i = 0; i < block.labels.length; i++) {
      final v = _valueAt(series, i);
      if (v <= 0) continue;
      sections.add(PieChartSectionData(
        value: v,
        color: ReportToneColors.chart(series, i, 0),
        radius: 52,
        showTitle: total > 0 && v / total >= 0.06,
        title: '${ReportFormat.decimal(v / total * 100, 0)}%',
        titleStyle: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: Colors.white),
      ));
    }
    return Column(children: [
      SizedBox(
        height: 170,
        child: PieChart(PieChartData(sections: sections, centerSpaceRadius: 34, sectionsSpace: 2)),
      ),
      const SizedBox(height: 8),
      for (var i = 0; i < block.labels.length; i++)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(children: [
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(color: ReportToneColors.chart(series, i, 0), borderRadius: BorderRadius.circular(2)),
            ),
            const SizedBox(width: 6),
            Expanded(child: Text(block.labels[i], style: const TextStyle(fontSize: 12, color: ReportToneColors.ink))),
            Text(reportChartValueText(_valueAt(series, i), block.format),
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: ReportToneColors.ink)),
          ]),
        ),
    ]);
  }

  /// Thanh ngang: mỗi nhãn một hàng, thanh dài theo giá trị lớn nhất.
  Widget _hbar() {
    var maxValue = 0.0;
    for (final s in block.series) {
      for (final v in s.values) {
        maxValue = math.max(maxValue, v);
      }
    }
    if (maxValue <= 0) maxValue = 1;
    return Column(children: [
      for (var i = 0; i < block.labels.length; i++)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(block.labels[i], style: const TextStyle(fontSize: 12, color: ReportToneColors.ink)),
            const SizedBox(height: 3),
            for (var s = 0; s < block.series.length; s++)
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Row(children: [
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(3),
                      child: LinearProgressIndicator(
                        value: (_valueAt(block.series[s], i) / maxValue).clamp(0, 1).toDouble(),
                        minHeight: 9,
                        backgroundColor: WebPalette.neutral100,
                        valueColor: AlwaysStoppedAnimation(ReportToneColors.chart(block.series[s], i, s)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 64,
                    child: Text(
                      reportChartValueText(_valueAt(block.series[s], i), block.format),
                      textAlign: TextAlign.right,
                      style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: ReportToneColors.ink),
                    ),
                  ),
                ]),
              ),
          ]),
        ),
      _legend(),
    ]);
  }
}
