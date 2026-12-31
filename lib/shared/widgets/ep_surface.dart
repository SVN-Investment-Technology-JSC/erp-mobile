import 'package:flutter/material.dart';

/// Khung nền màu bo góc (thẻ, khung bottom sheet) đặt nền trên [Material] riêng thay vì `Container(decoration: BoxDecoration(color: ...))`.
///
/// Flutter 3.50 báo lỗi khi `ListTile` nằm trong `DecoratedBox` có màu nền (hiệu ứng chạm và nền của dòng bị che). Dùng khung này cho mọi
/// khung có màu chứa `ListTile` / `CheckboxListTile` / `ExpansionTile`: nhìn như cũ, hiệu ứng chạm vẽ lên được.
class EpSurface extends StatelessWidget {
  const EpSurface({
    super.key,
    required this.child,
    this.color = Colors.white,
    this.borderRadius = BorderRadius.zero,
    this.side,
    this.margin,
    this.padding,
    this.height,
    this.constraints,
  });

  final Widget child;
  final Color color;
  final BorderRadiusGeometry borderRadius;
  final BorderSide? side;
  final EdgeInsetsGeometry? margin;
  final EdgeInsetsGeometry? padding;
  final double? height;
  final BoxConstraints? constraints;

  @override
  Widget build(BuildContext context) {
    Widget body = Material(
      color: color,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: borderRadius, side: side ?? BorderSide.none),
      child: padding == null ? child : Padding(padding: padding!, child: child),
    );
    if (constraints != null) body = ConstrainedBox(constraints: constraints!, child: body);
    if (height != null) body = SizedBox(height: height, child: body);
    if (margin != null) body = Padding(padding: margin!, child: body);
    return body;
  }
}
