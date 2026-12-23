// web_theme_codemod: bỏ qua tệp (màu XANH cố định của mẫu phía khách `CONNECT_CUSTOMER_THEME`, không đi theo màu công ty).
import 'package:flutter/material.dart';

/// Màu của màn cuộc gọi (mẫu màn 13) và họp online (mẫu màn 14) phía KHÁCH, đúng mã màu của `erp_chat_mockup.html` /
/// `CONNECT_CUSTOMER_THEME` (`packages/contracts/connect/src/lib/connect-portal.ts`). Khi gộp với bảng màu chung của phía khách
/// (`ConnectCustomerTheme`) thì trỏ các hằng này sang đó.
class ConnectCallColors {
  ConnectCallColors._();

  /// Nền màn cuộc gọi (`.phone` màn 13: #0f2a5c).
  static const Color navy = Color(0xFF0F2A5C);

  /// Xanh chủ đạo (`.top`, `.btn`: #0b5ed7).
  static const Color primary = Color(0xFF0B5ED7);

  /// Chữ phụ xanh nhạt trên nền tối ("Cuộc gọi mã hoá · Wi-Fi tốt": #93c5fd); cũng là nền ảnh đại diện (`.av`).
  static const Color softBlue = Color(0xFF93C5FD);
  static const Color avatarText = Color(0xFF1E3A8A);

  /// Nút kết thúc đỏ (#ef4444).
  static const Color red = Color(0xFFEF4444);

  /// Ô người trong phòng họp (#1e293b) và ô màn hình chia sẻ (#334155).
  static const Color tile = Color(0xFF1E293B);
  static const Color tileScreen = Color(0xFF334155);

  /// Thẻ (`.card`: nền #eef2ff, viền #c7d2fe).
  static const Color cardBg = Color(0xFFEEF2FF);
  static const Color cardBorder = Color(0xFFC7D2FE);

  static const Color text = Color(0xFF1F2937);
  static const Color muted = Color(0xFF6B7280);
  static const Color pageBg = Color(0xFFFFFFFF);
  static const Color success = Color(0xFF22C55E);
  static const Color danger = Color(0xFFDC2626);

  /// Nền nhãn "Đang diễn ra" / "Đã kết thúc" trên thẻ cuộc họp.
  static const Color liveTagBg = Color(0x2622C55E);
  static const Color offTagBg = Color(0x1A6B7280);
}
