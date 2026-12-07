import 'package:flutter/material.dart';

import '../../../domain/models/report_center_models.dart';

/// Màu nghĩa của báo cáo: chữ, nền nhạt và màu nhấn (biểu đồ, thanh Gantt).
class ReportToneColors {
  static const Color ink = Color(0xFF0F172A);
  static const Color muted = Color(0xFF64748B);
  static const Color border = Color(0xFFE2E8F0);
  static const Color blue = Color(0xFF2563EB);

  /// Bảng màu biểu đồ khi dữ liệu không có màu nghĩa.
  static const List<Color> palette = [
    Color(0xFF2563EB),
    Color(0xFF0EA5E9),
    Color(0xFF7C3AED),
    Color(0xFF0D9488),
    Color(0xFFDB2777),
    Color(0xFFEA580C),
    Color(0xFF65A30D),
    Color(0xFF64748B),
  ];

  static Color accent(ReportTone? tone) => switch (tone) {
        ReportTone.good => const Color(0xFF16A34A),
        ReportTone.warn => const Color(0xFFF59E0B),
        ReportTone.bad => const Color(0xFFDC2626),
        ReportTone.info => const Color(0xFF2563EB),
        ReportTone.muted => const Color(0xFF94A3B8),
        _ => blue,
      };

  /// Chữ của ô theo màu nghĩa; ô thường dùng màu mực.
  static Color text(ReportTone? tone) => switch (tone) {
        ReportTone.good => const Color(0xFF15803D),
        ReportTone.warn => const Color(0xFFB45309),
        ReportTone.bad => const Color(0xFFB91C1C),
        ReportTone.info => const Color(0xFF1D4ED8),
        ReportTone.muted => const Color(0xFF64748B),
        _ => ink,
      };

  /// Nền nhạt của ô; null khi ô thường.
  static Color? background(ReportTone? tone) => switch (tone) {
        ReportTone.good => const Color(0xFFDCFCE7),
        ReportTone.warn => const Color(0xFFFEF3C7),
        ReportTone.bad => const Color(0xFFFEE2E2),
        ReportTone.info => const Color(0xFFDBEAFE),
        ReportTone.muted => const Color(0xFFF1F5F9),
        _ => null,
      };

  /// Màu một điểm biểu đồ: màu nghĩa của điểm, rồi của chuỗi, rồi bảng màu.
  static Color chart(ReportChartSeries series, int point, int seriesIndex) {
    final tone = point < series.pointTones.length ? series.pointTones[point] ?? series.tone : series.tone;
    if (tone != null && tone != ReportTone.normal) return accent(tone);
    final index = series.pointTones.isNotEmpty ? point : seriesIndex;
    return palette[index % palette.length];
  }
}
