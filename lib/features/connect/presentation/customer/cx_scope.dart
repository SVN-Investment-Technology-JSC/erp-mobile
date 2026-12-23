import 'package:flutter/widgets.dart';

/// Đánh dấu cây widget đang ở phía KHÁCH theo mẫu (vỏ khách, khung chat, cài đặt): `ConnectPalette.of` trả bảng màu xanh của mẫu,
/// nút gọi trên thanh tiêu đề đổi sang chữ trắng. Phía nhân viên không có [CxScope] nên giữ màu ERP.
class CxScope extends InheritedWidget {
  const CxScope({super.key, required super.child});

  static bool of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<CxScope>() != null;

  @override
  bool updateShouldNotify(CxScope oldWidget) => false;
}
