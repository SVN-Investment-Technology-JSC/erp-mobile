import 'package:flutter/material.dart';

import '../../../../core/theme/web_theme/connect_customer_palette.dart';
import '../../data/api/connect_http.dart';

// web_theme_codemod: bỏ qua tệp — màu ngữ nghĩa cố định của thẻ (vàng sự cố, xanh lá đã ký, hồng khuyến mãi) như web `erp-card.module.css`;
// màu thương hiệu trỏ sang [ConnectSharedPalette] (khách: màu công ty đang mở; nhân viên: theme nhân viên).

/// Bảng màu của THẺ NGHIỆP VỤ ERP và màn CRM, dùng chung hai phía như web: màu nhấn / chữ / viền / nền đi theo màu ERP — phía khách theo cấu
/// hình giao diện của DOANH NGHIỆP đang mở, phía nhân viên theo theme nhân viên ([ConnectSharedPalette]). Màu ngữ nghĩa (cảnh báo, đã ký,
/// khuyến mãi, trễ hạn) giữ cố định.
class ConnectCx {
  ConnectCx._();

  static const Color primary = ConnectSharedPalette.accent;
  static const Color primaryText = ConnectSharedPalette.onAccent;
  static const Color accentStrong = ConnectSharedPalette.accentStrong;
  static const Color tileBg = ConnectSharedPalette.tileBg;
  static const Color tileInk = ConnectSharedPalette.tileInk;
  static const Color navy = ConnectSharedPalette.tileInk;
  static const Color link = ConnectSharedPalette.link;
  static const Color pageBg = ConnectSharedPalette.pageBg;
  static const Color surface = ConnectSharedPalette.surface;
  static const Color text = ConnectSharedPalette.text;
  static const Color muted = ConnectSharedPalette.muted;
  static const Color n500 = ConnectSharedPalette.n500;
  static const Color border = ConnectSharedPalette.border;
  static const Color divider = ConnectSharedPalette.n100;
  static const Color inputBorder = ConnectSharedPalette.n200;
  static const Color inputBg = ConnectSharedPalette.n100;
  static const Color cardBg = ConnectSharedPalette.surface;
  static const Color cardBorder = ConnectSharedPalette.borderStrong;
  static const Color badge = ConnectSharedPalette.danger;
  static const Color success = Color(0xFF22C55E);
  static const Color danger = ConnectSharedPalette.danger;
  static const Color warningBg = Color(0xFFFEF3C7);
  static const Color warningBorder = Color(0xFFF59E0B);
  static const Color warningText = Color(0xFF92400E);
  static const Color tagGreenBg = Color(0xFFDCFCE7);
  static const Color tagGreenText = Color(0xFF166534);
  static const Color tagBlueBg = ConnectSharedPalette.info50;
  static const Color tagBlueText = ConnectSharedPalette.info700;
  static const Color tagRedBg = Color(0xFFFEE2E2);
  static const Color tagRedText = Color(0xFF991B1B);
  static const Color tagNeutralBg = Color(0xFFF3F4F6);
  static const Color tagNeutralText = Color(0xFF374151);

  // Thẻ: biến thể xanh lá (hợp đồng đã ký), hồng (khuyến mãi), vàng (sự cố) — đúng `erp-card.module.css`.
  static const Color successCardBg = Color(0xFFF0FDF4);
  static const Color successCardBorder = Color(0xFF86C5A0);
  static const Color pinkCardBg = Color(0xFFFDF2F8);
  static const Color pinkCardBorder = Color(0xFFF9A8D4);
  static const Color warnText = Color(0xFFB45309);
  static const Color barTrack = ConnectSharedPalette.n200;
  static const Color barDanger = Color(0xFFEF4444);
  static const Color barWarning = Color(0xFFF59E0B);
  static const Color barNeutral = Color(0xFF9CA3AF);
  static const Color orderBorder = ConnectSharedPalette.borderStrong;

  // Bốn ô số liệu màn 25.
  static const Color kpiTotal = Color(0xFFEFF6FF);
  static const Color kpiActive = Color(0xFFDBEAFE);
  static const Color kpiLate = Color(0xFFFEE2E2);
  static const Color kpiAction = Color(0xFFFEF3C7);

  /// Màu thanh tiến độ theo giai đoạn (web `barClass` / `fill_<tone>`).
  static Color bar(String? tone) => switch (tone) {
    'danger' => barDanger,
    'success' => success,
    'warning' => barWarning,
    'neutral' => barNeutral,
    _ => accentStrong,
  };

  /// Nhãn giai đoạn (web `tag_<tone>`): (nền, chữ).
  static (Color, Color) tag(String? tone) => switch (tone) {
    'success' => (tagGreenBg, tagGreenText),
    'danger' => (tagRedBg, tagRedText),
    'warning' => (warningBg, warningText),
    'neutral' => (tagNeutralBg, tagNeutralText),
    _ => (tagBlueBg, tagBlueText),
  };
}

/// Thanh tiến độ 6px bo 3px như mẫu.
class ConnectCxBar extends StatelessWidget {
  const ConnectCxBar({super.key, required this.percent, this.tone});
  final int percent;
  final String? tone;

  @override
  Widget build(BuildContext context) {
    final p = percent.clamp(0, 100) / 100;
    return Semantics(
      label: 'Tiến độ',
      value: '$percent%',
      child: Container(
        height: 6,
        margin: const EdgeInsets.symmetric(vertical: 5),
        decoration: BoxDecoration(color: ConnectCx.barTrack, borderRadius: BorderRadius.circular(3)),
        clipBehavior: Clip.antiAlias,
        child: FractionallySizedBox(
          alignment: Alignment.centerLeft,
          widthFactor: p,
          child: DecoratedBox(decoration: BoxDecoration(color: ConnectCx.bar(tone), borderRadius: BorderRadius.circular(3))),
        ),
      ),
    );
  }
}

/// Nhãn giai đoạn nhỏ (chữ 10px, bo 4px).
class ConnectCxTag extends StatelessWidget {
  const ConnectCxTag({super.key, required this.label, this.tone});
  final String label;
  final String? tone;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = ConnectCx.tag(tone);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(4)),
      child: Text(label, style: TextStyle(fontSize: 10.5, color: fg, fontWeight: FontWeight.w600)),
    );
  }
}

/// Chữ lỗi khi gọi máy chủ không được: câu tiếng Việt của máy chủ (lỗi nghiệp vụ 4xx) nếu có, không thì [fallback]. 409 (thẻ đã chốt) có câu riêng.
String connectCrmError(Object e, String fallback) {
  if (e is ConnectApiException) {
    if (e.network) return 'Không có kết nối mạng. Vui lòng thử lại.';
    final msg = (e.message ?? '').trim();
    if ((e.status ?? 500) < 500 && msg.isNotEmpty) return msg;
    if (e.status == 409) return 'Thẻ này đã được xử lý.';
  }
  return fallback;
}
