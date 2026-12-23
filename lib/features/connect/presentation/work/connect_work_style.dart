import 'package:flutter/material.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';

import '../../domain/connect_work.dart';

/// Màu của "⚡ Biến thành…" phía NHÂN VIÊN (theo ERP, cùng vai trò màu với web `work.module.css`: vàng gợi ý, đỏ khẩn cấp, xanh liên kết).
abstract final class ConnectWorkStyle {
  static const Color blue = WebPalette.info500;
  static const Color ink = WebPalette.neutral900;
  static const Color muted = WebPalette.neutral500;
  static const Color line = WebPalette.neutral200;

  /// Gợi ý theo từ khoá: viền / nền / chữ vàng (mẫu màn 15).
  static const Color suggestBorder = WebPalette.primary500Xfbbf24;
  static const Color suggestBg = WebPalette.primary100Xfef3c7;
  static const Color suggestInk = WebPalette.warning800X92400e;

  /// Chip bản ghi, trích tin gốc: thẻ xanh nhạt.
  static const Color chipBg = WebPalette.neutral100Xeef2ff;
  static const Color chipBorder = WebPalette.info200Xc7d2fe;
  static const Color chipInk = WebPalette.info800X1e3a8a;

  /// Sự cố: thẻ vàng (mẫu màn 17).
  static const Color maintBg = WebPalette.primary100Xfef3c7;
  static const Color maintBorder = WebPalette.warning500;
  static const Color maintInk = WebPalette.warning800X78350f;

  static const Color danger = WebPalette.danger400Xef4444;
  static const Color free = WebPalette.success700X166534;

  static Color chipBackground(ConnectWorkKind k) => k == ConnectWorkKind.maintenance ? maintBg : chipBg;
  static Color chipOutline(ConnectWorkKind k) => k == ConnectWorkKind.maintenance ? maintBorder : chipBorder;
  static Color chipText(ConnectWorkKind k) => k == ConnectWorkKind.maintenance ? maintInk : chipInk;

  /// Chip "Mức độ" (mẫu màn 16): chọn → màu theo mức; chưa chọn → xám.
  static (Color bg, Color fg, Color border) level(ConnectIncidentPriority p, {required bool selected}) {
    if (!selected) return (WebPalette.neutral100Xf3f4f6, WebPalette.neutral700X374151, Colors.transparent);
    return switch (p) {
      ConnectIncidentPriority.emergency => (WebPalette.danger50Xfee2e2, WebPalette.danger700X991b1b, WebPalette.danger200Xfca5a5),
      ConnectIncidentPriority.high => (WebPalette.warning100Xffedd5, WebPalette.warning700X9a3412, WebPalette.warning200Xfed7aa),
      _ => (WebPalette.info100Xdbeafe, WebPalette.info700X1e40af, WebPalette.info300X93c5fd),
    };
  }
}
