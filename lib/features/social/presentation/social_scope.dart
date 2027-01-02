import 'package:flutter/widgets.dart';

import '../data/services/social_service.dart';

/// [SocialService] của nhánh cây: mặc định Mạng nội bộ của nhân viên (Dio ERP); Nhật ký của khách ERP Connect bọc [SocialScope] với
/// `PersonalSpaceController.social` để CÙNG màn (thẻ bài, bình luận, soạn bài, trang bài) gọi `personal/social/*`.
/// Bảng dưới / màn đẩy lên Navigator không thừa kế scope: bọc lại bằng [SocialScope.wrap].
class SocialScope extends InheritedWidget {
  const SocialScope({super.key, required this.service, required super.child});

  final SocialService service;

  /// Dịch vụ của nhánh (đăng ký phụ thuộc, dùng trong `build`).
  static SocialService of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<SocialScope>()?.service ?? SocialService();

  /// Dịch vụ của nhánh, không đăng ký phụ thuộc (dùng trong hàm bấm / sau `await`).
  static SocialService read(BuildContext context) => context.getInheritedWidgetOfExactType<SocialScope>()?.service ?? SocialService();

  /// Vùng Cá nhân (Nhật ký của khách): ẩn chuyên mục, nhóm, ghim, báo cáo, hẹn giờ…; quyền xem "Bạn bè" / "Chỉ mình tôi".
  static bool personalOf(BuildContext context) => read(context).personal;

  /// Bọc [child] (bảng dưới, màn mới) bằng scope của [context]; ngoài scope trả nguyên [child].
  static Widget wrap(BuildContext context, Widget child) {
    final s = context.getInheritedWidgetOfExactType<SocialScope>()?.service;
    return s == null ? child : SocialScope(service: s, child: child);
  }

  @override
  bool updateShouldNotify(SocialScope oldWidget) => !identical(oldWidget.service, service);
}
