import 'package:flutter/material.dart';

import '../../../../../core/i18n/app_i18n.dart';
import '../../../domain/models/report_center_models.dart';
import 'report_tone_colors.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';

/// Vị trí tương đối (0-1) của một ngày trên trục [start, end]; ngoài trục thì kẹp vào hai đầu.
double reportGanttFraction(String day, String start, String end) {
  final d = DateTime.tryParse(day);
  final s = DateTime.tryParse(start);
  final e = DateTime.tryParse(end);
  if (d == null || s == null || e == null) return 0;
  final span = e.difference(s).inHours;
  if (span <= 0) return 0;
  return (d.difference(s).inHours / span).clamp(0.0, 1.0).toDouble();
}

/// Sơ đồ Gantt gọn: mỗi dòng một thanh ngang theo [start, end] của trục, phần đã xong tô đậm, mốc là hình thoi, vạch "hôm nay".
class ReportGanttView extends StatelessWidget {
  final ReportGanttBlock block;

  const ReportGanttView({super.key, required this.block});

  @override
  Widget build(BuildContext context) {
    if (block.rows.isEmpty) {
      return Text('workspace.report_center.table_empty'.tr(),
          style: const TextStyle(fontSize: 12.5, color: ReportToneColors.muted));
    }
    final todayFraction = block.today.isEmpty ? null : reportGanttFraction(block.today, block.start, block.end);
    final todayInside = block.today.isNotEmpty &&
        block.today.compareTo(block.start) >= 0 &&
        block.today.compareTo(block.end) <= 0;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        Text(ReportFormat.day(block.start), style: const TextStyle(fontSize: 10.5, color: ReportToneColors.muted)),
        if (todayInside)
          Text('workspace.report_center.today'.tr(args: {'day': ReportFormat.day(block.today)}),
              style: const TextStyle(fontSize: 10.5, color: WebPalette.danger500, fontWeight: FontWeight.w600)),
        Text(ReportFormat.day(block.end), style: const TextStyle(fontSize: 10.5, color: ReportToneColors.muted)),
      ]),
      const SizedBox(height: 4),
      for (final row in block.rows) _row(row, todayInside ? todayFraction : null),
    ]);
  }

  Widget _row(ReportGanttRow row, double? today) {
    final isPhase = row.kind == 'phase';
    final color = ReportToneColors.accent(row.tone);
    final from = reportGanttFraction(row.start, block.start, block.end);
    final to = reportGanttFraction(row.end, block.start, block.end);
    final subtitle = [
      '${ReportFormat.day(row.start)} - ${ReportFormat.day(row.end)}',
      if (row.kind != 'milestone') ReportFormat.value(row.percent, 'percent'),
      if (row.note != null) row.note!,
    ].join(' · ');
    return Padding(
      padding: EdgeInsets.only(top: isPhase ? 8 : 4, left: row.kind == 'task' ? 10 : 0),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(
          row.label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 12,
            fontWeight: isPhase ? FontWeight.w700 : FontWeight.w500,
            color: ReportToneColors.ink,
          ),
        ),
        const SizedBox(height: 2),
        SizedBox(
          height: 14,
          child: LayoutBuilder(builder: (context, c) {
            final w = c.maxWidth;
            final left = from * w;
            final barW = ((to - from) * w).clamp(row.kind == 'milestone' ? 12.0 : 4.0, w).toDouble();
            return Stack(clipBehavior: Clip.none, children: [
              Positioned.fill(
                child: Container(
                  decoration: BoxDecoration(color: WebPalette.neutral100, borderRadius: BorderRadius.circular(3)),
                ),
              ),
              if (row.kind == 'milestone')
                Positioned(
                  left: (left - 6).clamp(0.0, w - 12).toDouble(),
                  top: 1,
                  child: Transform.rotate(angle: 0.785398, child: Container(width: 10, height: 10, color: color)),
                )
              else
                Positioned(
                  left: left.clamp(0.0, w - barW).toDouble(),
                  top: 2,
                  width: barW,
                  height: 10,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: Stack(children: [
                      Positioned.fill(child: ColoredBox(color: color.withValues(alpha: 0.35))),
                      FractionallySizedBox(
                        widthFactor: (row.percent / 100).clamp(0.0, 1.0).toDouble(),
                        child: ColoredBox(color: color),
                      ),
                    ]),
                  ),
                ),
              if (today != null)
                Positioned(left: today * w, top: -1, bottom: -1, child: Container(width: 1.5, color: WebPalette.danger500)),
            ]);
          }),
        ),
        Text(subtitle, style: const TextStyle(fontSize: 10.5, color: ReportToneColors.muted)),
      ]),
    );
  }
}
