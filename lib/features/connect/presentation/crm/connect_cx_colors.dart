import 'package:flutter/material.dart';

import '../../data/api/connect_http.dart';

// web_theme_codemod: bỏ qua tệp — bảng màu CỐ ĐỊNH của phía khách theo mẫu (không đi theo cấu hình giao diện công ty), như web
// `CONNECT_CUSTOMER_THEME`; khi gộp có thể trỏ sang `ConnectCustomerPalette` của phần vỏ khách.

/// Bảng màu PHÍA KHÁCH của mẫu (`CONNECT_CUSTOMER_THEME` ở contracts-connect, user chốt 23/12 "y hệt cả màu xanh"). Thẻ ERP dùng cùng bảng màu ở
/// cả hai phía (như web `erp-card.module.css`) để thẻ giống nhau; màn của nhân viên giữ giao diện ERP.
class ConnectCx {
  ConnectCx._();

  static const Color primary = Color(0xFF0B5ED7);
  static const Color primaryText = Color(0xFFFFFFFF);
  static const Color navy = Color(0xFF0F2A5C);
  static const Color pageBg = Color(0xFFE9EDF3);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color text = Color(0xFF1F2937);
  static const Color muted = Color(0xFF6B7280);
  static const Color border = Color(0xFFEEEEEE);
  static const Color inputBorder = Color(0xFFD1D5DB);
  static const Color inputBg = Color(0xFFF1F5F9);
  static const Color cardBg = Color(0xFFEEF2FF);
  static const Color cardBorder = Color(0xFFC7D2FE);
  static const Color badge = Color(0xFFEF4444);
  static const Color success = Color(0xFF22C55E);
  static const Color danger = Color(0xFFDC2626);
  static const Color warningBg = Color(0xFFFEF3C7);
  static const Color warningBorder = Color(0xFFF59E0B);
  static const Color warningText = Color(0xFF92400E);
  static const Color tagGreenBg = Color(0xFFDCFCE7);
  static const Color tagGreenText = Color(0xFF166534);
  static const Color tagBlueBg = Color(0xFFDBEAFE);
  static const Color tagBlueText = Color(0xFF1E40AF);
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
  static const Color barTrack = Color(0xFFE5E7EB);
  static const Color barDanger = Color(0xFFEF4444);
  static const Color barWarning = Color(0xFFF59E0B);
  static const Color barNeutral = Color(0xFF9CA3AF);
  static const Color orderBorder = Color(0xFFE5E7EB);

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
    _ => primary,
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
