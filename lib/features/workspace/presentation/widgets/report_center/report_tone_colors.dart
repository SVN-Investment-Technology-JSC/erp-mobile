import 'package:flutter/material.dart';

import '../../../domain/models/report_center_models.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';

/// Màu nghĩa của báo cáo: chữ, nền nhạt và màu nhấn (biểu đồ, thanh Gantt).
class ReportToneColors {
  static const Color ink = WebPalette.neutral900;
  static const Color muted = WebPalette.neutral500;
  static const Color border = WebPalette.neutral200;
  static const Color blue = WebPalette.info500;

  /// Bảng màu biểu đồ khi dữ liệu không có màu nghĩa.
  static const List<Color> palette = [
    WebPalette.info500,
    WebPalette.info600X0ea5e9,
    Color(0xFF7C3AED),
    WebPalette.info800X0d9488,
    Color(0xFFDB2777),
    WebPalette.warning500Xea580c,
    WebPalette.success500X65a30d,
    WebPalette.neutral500,
  ];

  static Color accent(ReportTone? tone) => switch (tone) {
        ReportTone.good => WebPalette.success500,
        ReportTone.warn => WebPalette.warning500,
        ReportTone.bad => WebPalette.danger500,
        ReportTone.info => WebPalette.info500,
        ReportTone.muted => WebPalette.neutral400,
        _ => blue,
      };

  /// Chữ của ô theo màu nghĩa; ô thường dùng màu mực.
  static Color text(ReportTone? tone) => switch (tone) {
        ReportTone.good => WebPalette.success600X15803d,
        ReportTone.warn => WebPalette.warning700Xb45309,
        ReportTone.bad => WebPalette.danger600Xb91c1c,
        ReportTone.info => WebPalette.info600X1d4ed8,
        ReportTone.muted => WebPalette.neutral500,
        _ => ink,
      };

  /// Nền nhạt của ô; null khi ô thường.
  static Color? background(ReportTone? tone) => switch (tone) {
        ReportTone.good => WebPalette.success50Xdcfce7,
        ReportTone.warn => WebPalette.primary100Xfef3c7,
        ReportTone.bad => WebPalette.danger50Xfee2e2,
        ReportTone.info => WebPalette.info100Xdbeafe,
        ReportTone.muted => WebPalette.neutral100,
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
