import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// Ẩn bàn phím khi người dùng chạm hoặc kéo/cuộn ở ngoài ô nhập (vùng trống, nút, chip, danh sách).
///
/// Dùng `Listener` (không vào đấu trường cử chỉ) nên KHÔNG nuốt cú chạm của nút hay ô nhập.
/// Chạm trong ô nhập (kể cả tay cầm chọn chữ và thanh công cụ copy/dán, đều nằm trong `TextFieldTapRegion`)
/// thì không làm gì. Đặt trên `MaterialApp.builder` để phủ cả hộp thoại/bottom sheet (cùng Navigator).
class KeyboardDismisser extends StatefulWidget {
  const KeyboardDismisser({super.key, required this.child});

  final Widget child;

  @override
  State<KeyboardDismisser> createState() => _KeyboardDismisserState();
}

class _KeyboardDismisserState extends State<KeyboardDismisser> {
  final Map<int, Offset> _downOutside = <int, Offset>{};

  bool _hitsTextField(PointerEvent event) {
    final result = HitTestResult();
    WidgetsBinding.instance.hitTestInView(result, event.position, event.viewId);
    for (final entry in result.path) {
      final target = entry.target;
      if (target is RenderTapRegion && target.groupId == EditableText) return true;
    }
    return false;
  }

  // Tiêu điểm của ô nhập nằm trong một `EditableText`.
  static bool _isEditing(FocusNode focus) => focus.context?.findAncestorWidgetOfExactType<EditableText>() != null;

  /// Chỉ ẩn khi tiêu điểm đang ở một ô nhập (không đụng tiêu điểm của widget khác).
  void _unfocusIfEditing() {
    final focus = FocusManager.instance.primaryFocus;
    if (focus == null || focus.context == null) return;
    if (_isEditing(focus)) focus.unfocus();
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (e) {
        final focus = FocusManager.instance.primaryFocus;
        if (focus == null || !_isEditing(focus)) return;
        if (!_hitsTextField(e)) _downOutside[e.pointer] = e.position;
      },
      onPointerMove: (e) {
        final start = _downOutside[e.pointer];
        if (start != null && (e.position - start).distance > kTouchSlop) {
          _downOutside.remove(e.pointer);
          _unfocusIfEditing(); // kéo/cuộn
        }
      },
      onPointerUp: (e) {
        if (_downOutside.remove(e.pointer) != null) _unfocusIfEditing(); // chạm
      },
      onPointerCancel: (e) => _downOutside.remove(e.pointer),
      child: widget.child,
    );
  }
}
