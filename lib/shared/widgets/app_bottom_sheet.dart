import 'package:flutter/material.dart';

/// Bottom sheet dùng chung: tự nâng nội dung lên trên bàn phím (padding theo `viewInsets.bottom`) để nút ở cuối
/// sheet (Gửi, Lưu...) không bị bàn phím che. Nội dung bên trong thấy `viewInsets.bottom == 0`, nên các sheet đã tự
/// cộng `viewInsets` không bị cộng đôi.
Future<T?> showAppModalBottomSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  Color? backgroundColor,
  double? elevation,
  ShapeBorder? shape,
  Clip? clipBehavior,
  BoxConstraints? constraints,
  Color? barrierColor,
  bool isScrollControlled = false,
  bool useRootNavigator = false,
  bool isDismissible = true,
  bool enableDrag = true,
  bool? showDragHandle,
  bool useSafeArea = false,
  RouteSettings? routeSettings,
}) {
  return showModalBottomSheet<T>(
    context: context,
    backgroundColor: backgroundColor,
    elevation: elevation,
    shape: shape,
    clipBehavior: clipBehavior,
    constraints: constraints,
    barrierColor: barrierColor,
    isScrollControlled: isScrollControlled,
    useRootNavigator: useRootNavigator,
    isDismissible: isDismissible,
    enableDrag: enableDrag,
    showDragHandle: showDragHandle,
    useSafeArea: useSafeArea,
    routeSettings: routeSettings,
    builder: (ctx) => KeyboardInsetPadding(child: Builder(builder: builder)),
  );
}

/// Chừa chỗ cho bàn phím rồi báo cho con là bàn phím không còn che gì.
class KeyboardInsetPadding extends StatelessWidget {
  const KeyboardInsetPadding({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: MediaQuery.removeViewInsets(context: context, removeBottom: true, child: child),
    );
  }
}
