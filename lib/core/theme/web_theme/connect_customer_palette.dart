import 'dart:ui' show Color;

/// Bảng màu CỐ ĐỊNH của phía KHÁCH ERP Connect, đúng mẫu `erp_chat_mockup.html` (web: `CONNECT_CUSTOMER_THEME` trong
/// `packages/contracts/connect/src/lib/connect-portal.ts`). Khác màu ERP của nhân viên: KHÔNG đi theo cấu hình giao diện của công ty
/// (khách làm việc với nhiều doanh nghiệp, mỗi nơi một màu), nên để trong thư mục theme (codemod màu web bỏ qua) và dùng `Color` thường.
abstract final class ConnectCustomerPalette {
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
  static const Color bubbleOther = Color(0xFFF1F5F9);
  static const Color bubbleMine = Color(0xFF0B5ED7);
  static const Color bubbleMineText = Color(0xFFFFFFFF);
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
  static const Color avatarBlueBg = Color(0xFF93C5FD);
  static const Color avatarBlueText = Color(0xFF1E3A8A);
  static const Color avatarGreenBg = Color(0xFFBBF7D0);
  static const Color avatarGreenText = Color(0xFF14532D);
  static const Color avatarOrangeBg = Color(0xFFFED7AA);
  static const Color avatarOrangeText = Color(0xFF7C2D12);

  /// Chữ phụ trắng mờ trên thanh xanh (giờ, "đang hoạt động").
  static const Color onPrimaryMuted = Color(0xFFDBEAFE);

  /// Nền "Tắt" của nút bật/tắt dạng viên (mẫu màn 10/11).
  static const Color off = Color(0xFF9CA3AF);
}
