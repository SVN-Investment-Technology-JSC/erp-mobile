import 'package:flutter/widgets.dart';

/// Đánh dấu cây widget đang ở phía KHÁCH (vỏ khách, khung chat, cài đặt): `ConnectPalette.of` trả bảng màu khách kiểu ERP theo doanh
/// nghiệp đang mở, nút gọi trên thanh tiêu đề trắng dùng xám ERP. Phía nhân viên không có [CxScope] nên giữ theme nhân viên.
class CxScope extends InheritedWidget {
  const CxScope({super.key, required super.child});

  static bool of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<CxScope>() != null;

  @override
  bool updateShouldNotify(CxScope oldWidget) => false;
}
