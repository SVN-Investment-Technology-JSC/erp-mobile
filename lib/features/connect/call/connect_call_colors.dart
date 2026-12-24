// web_theme_codemod: bỏ qua tệp — màu phía nhân viên giữ đúng mã cũ của màn gọi/họp (không đổi giao diện nhân viên).
import 'package:flutter/material.dart';

import '../../../core/theme/web_theme/connect_customer_palette.dart';

/// Màu màn cuộc gọi (mẫu màn 13), họp online (màn 14), thẻ cuộc họp trong chat, form họp, "Thêm người".
///
/// PHÍA KHÁCH (có vùng màu khách [CxBrand]): kiểu ERP theo màu của doanh nghiệp đang mở — màu nhấn `--ept-accent` cho nút / mục đang bật,
/// chữ trên màu nhấn dùng màu tương phản, thẻ nền trắng viền mảnh, chữ liên kết `--ept-link`; màn đang gọi toàn màn hình giữ nền tối.
/// PHÍA NHÂN VIÊN (form họp, thẻ cuộc họp dùng chung): giữ đúng màu cũ (đối số thứ ba của [CxColor.dual]).
class ConnectCallColors {
  ConnectCallColors._();

  /// Nền màn đang gọi (khách: tối trung tính; nhân viên: #0f2a5c như cũ).
  static const Color navy = CxColor.dual(0xFF1B1E24, CxRole.callBg, Color(0xFF0F2A5C));

  /// Màu nhấn: nền nút chính, mục đang bật, biểu tượng nhấn (khách: `--ept-accent`; nhân viên: #0b5ed7).
  static const Color primary = CxColor.dual(0xFFFFC90A, CxRole.accent, Color(0xFF0B5ED7));

  /// Chữ / biểu tượng trên nền [primary] (khách: tương phản của màu nhấn; nhân viên: trắng).
  static const Color onPrimary = CxColor.dual(0xFF18181B, CxRole.onAccent, Color(0xFFFFFFFF));

  /// Chữ liên kết / nút chữ trên nền trắng (khách: `--ept-link`; nhân viên: #0b5ed7).
  static const Color link = CxColor.dual(0xFF1B47A9, CxRole.link, Color(0xFF0B5ED7));

  /// Chữ phụ trên nền tối ("Cuộc gọi mã hoá · Wi-Fi tốt").
  static const Color softBlue = CxColor.dual(0xFFCBD5E1, CxRole.neutral300, Color(0xFF93C5FD));

  /// Ảnh đại diện chữ viết tắt (khách: ô logo `primary-100`/`primary-900`; nhân viên: xanh nhạt).
  static const Color avatarBg = CxColor.dual(0xFFFFF6D8, CxRole.primary100, Color(0xFF93C5FD));
  static const Color avatarText = CxColor.dual(0xFF665004, CxRole.primary900, Color(0xFF1E3A8A));

  /// Nút kết thúc đỏ (#ef4444).
  static const Color red = Color(0xFFEF4444);

  /// Ô người trong phòng họp (#1e293b) và ô màn hình chia sẻ (#334155).
  static const Color tile = Color(0xFF1E293B);
  static const Color tileScreen = Color(0xFF334155);

  /// Thẻ (khách: nền trắng viền `border-strong`; nhân viên: nền #eef2ff viền #c7d2fe).
  static const Color cardBg = CxColor.dual(0xFFFFFFFF, CxRole.surface, Color(0xFFEEF2FF));
  static const Color cardBorder = CxColor.dual(0xFFE5E7EB, CxRole.borderStrong, Color(0xFFC7D2FE));

  /// Viền ô nhập (khách: `neutral-200`; nhân viên: #c7d2fe).
  static const Color inputBorder = CxColor.dual(0xFFE5E7EB, CxRole.neutral200, Color(0xFFC7D2FE));

  /// Thanh trên phòng họp / màn họp (khách: trắng kiểu ERP; nhân viên: xanh như cũ) và chữ trên thanh.
  static const Color barBg = CxColor.dual(0xFFFFFFFF, CxRole.surface, Color(0xFF0B5ED7));
  static const Color barFg = CxColor.dual(0xFF18181B, CxRole.text, Color(0xFFFFFFFF));
  static const Color barBorder = CxColor.dual(0xFFE5E7EB, CxRole.borderStrong, Color(0xFF0B5ED7));

  /// Biểu tượng trên thanh trắng (khách: xám `neutral-600` như `.icbtn`; nhân viên: xanh như cũ).
  static const Color barIcon = CxColor.dual(0xFF475569, CxRole.neutral600, Color(0xFF0B5ED7));

  /// Nút phụ viền (khách: viền `neutral-200` chữ tối; nhân viên: viền + chữ xanh như cũ).
  static const Color outlineFg = CxColor.dual(0xFF18181B, CxRole.text, Color(0xFF0B5ED7));
  static const Color outlineBorder = CxColor.dual(0xFFE5E7EB, CxRole.neutral200, Color(0xFF0B5ED7));

  static const Color text = CxColor.dual(0xFF18181B, CxRole.text, Color(0xFF1F2937));
  static const Color muted = CxColor.dual(0xFF6B7280, CxRole.textMuted, Color(0xFF6B7280));
  static const Color pageBg = CxColor.dual(0xFFFFFFFF, CxRole.surface, Color(0xFFFFFFFF));
  static const Color success = Color(0xFF22C55E);
  static const Color danger = Color(0xFFDC2626);

  /// Nền nhãn "Đang diễn ra" / "Đã kết thúc" trên thẻ cuộc họp.
  static const Color liveTagBg = Color(0x2622C55E);
  static const Color offTagBg = Color(0x1A6B7280);
}
