import 'package:flutter/material.dart';

import '../../../../../core/i18n/app_i18n.dart';
import '../../../domain/models/report_center_models.dart';
import 'report_chart_view.dart';
import 'report_gantt_view.dart';
import 'report_table_view.dart';
import 'report_tone_colors.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Vẽ một tài liệu báo cáo (xem trước) từ [ReportDocument]: đầu báo cáo, lưu ý, rồi các khối theo thứ tự.
/// Cùng nội dung với tệp Excel / PDF vì cùng một nguồn từ máy chủ.
class ReportDocumentView extends StatelessWidget {
  final ReportDocument doc;

  const ReportDocumentView({super.key, required this.doc});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _header(),
        for (final notice in doc.notices) _notice(notice),
        if (doc.blocks.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 20),
            child: Center(
              child: Text('workspace.report_center.table_empty'.tr(),
                  style: const TextStyle(fontSize: 13, color: ReportToneColors.muted)),
            ),
          ),
        for (final block in doc.blocks) _section(block),
      ],
    );
  }

  Widget _header() {
    final h = doc.header;
    final rows = <(String, String)>[
      if (h.periodText != null) ('workspace.report_center.meta.period'.tr(), h.periodText!),
      if (h.scopeText.isNotEmpty) ('workspace.report_center.meta.scope'.tr(), h.scopeText),
      for (final f in h.filters) (f.label, f.value),
      if (h.generatedBy.isNotEmpty) ('workspace.report_center.meta.generated_by'.tr(), h.generatedBy),
      if (h.generatedAt.isNotEmpty) ('workspace.report_center.meta.generated_at'.tr(), ReportFormat.dateTime(h.generatedAt)),
    ];
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: ReportToneColors.border),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (h.company != null)
          Text(h.company!, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: ReportToneColors.muted)),
        Text(doc.title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: ReportToneColors.ink)),
        if (doc.subtitle != null)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(doc.subtitle!, style: const TextStyle(fontSize: 12.5, color: ReportToneColors.muted)),
          ),
        if (rows.isNotEmpty) const SizedBox(height: 8),
        for (final r in rows)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 1.5),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox(
                width: 104,
                child: Text(r.$1, style: const TextStyle(fontSize: 12, color: ReportToneColors.muted)),
              ),
              Expanded(
                child: Text(r.$2,
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: ReportToneColors.ink)),
              ),
            ]),
          ),
      ]),
    );
  }

  Widget _notice(String text) => Container(
        width: double.infinity,
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: WebPalette.primary200Xfef9c3,
          border: Border.all(color: WebPalette.primary300Xfde68a),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Icon(LucideIcons.info, size: 16, color: WebPalette.warning700Xb45309),
          const SizedBox(width: 6),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 12.5, color: WebPalette.warning800X92400e))),
        ]),
      );

  Widget _section(ReportBlock block) {
    final Widget body = switch (block) {
      ReportKpisBlock b => ReportKpiGrid(items: b.items),
      ReportFactsBlock b => _facts(b),
      ReportTableBlock b => ReportTableView(block: b),
      ReportChartBlock b => ReportChartView(block: b),
      ReportGanttBlock b => ReportGanttView(block: b),
      ReportTextBlock b => Text(b.text, style: const TextStyle(fontSize: 13, height: 1.4, color: ReportToneColors.ink)),
    };
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (block.title != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(block.title!,
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: ReportToneColors.ink)),
          ),
        body,
      ]),
    );
  }

  Widget _facts(ReportFactsBlock block) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border.all(color: ReportToneColors.border),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(children: [
          for (final f in block.items)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(flex: 4, child: Text(f.label, style: const TextStyle(fontSize: 12, color: ReportToneColors.muted))),
                Expanded(
                  flex: 6,
                  child: Text(f.text.isEmpty ? '-' : f.text,
                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: ReportToneColors.ink)),
                ),
              ]),
            ),
        ]),
      );
}

/// Thẻ chỉ số 2 cột: nhãn, giá trị lớn (tiền gọn), ghi chú; viền và chữ theo màu nghĩa.
class ReportKpiGrid extends StatelessWidget {
  final List<ReportKpi> items;

  const ReportKpiGrid({super.key, required this.items});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final width = (c.maxWidth - 8) / 2;
      return Wrap(spacing: 8, runSpacing: 8, children: [
        for (final k in items)
          Container(
            width: width,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: ReportToneColors.background(k.tone) ?? Colors.white,
              border: Border.all(
                color: k.tone == ReportTone.normal ? ReportToneColors.border : ReportToneColors.accent(k.tone).withValues(alpha: 0.5),
              ),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(k.label, style: const TextStyle(fontSize: 11.5, color: ReportToneColors.muted)),
              const SizedBox(height: 3),
              Text(k.text,
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: ReportToneColors.text(k.tone))),
              if (k.hint != null)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(k.hint!, style: const TextStyle(fontSize: 11, color: ReportToneColors.muted)),
                ),
            ]),
          ),
      ]);
    });
  }
}
