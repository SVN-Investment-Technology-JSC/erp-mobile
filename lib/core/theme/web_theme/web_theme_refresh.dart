import 'dart:async';

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Vẽ lại toàn bộ ứng dụng khi cấu hình giao diện của công ty đổi, GIỮ NGUYÊN màn đang mở (không dựng lại từ đầu như đổi ngôn ngữ).
///
/// Màu [EpColor] là hằng: cùng một đối tượng trước và sau khi đổi, nên Flutter tưởng không có gì đổi và giữ bộ đệm cũ
/// (đoạn chữ đã dựng, nét vẽ của hộp trang trí). Hàm này xoá các bộ đệm đó rồi dựng/vẽ lại mọi thứ trong một khung hình.
abstract final class WebThemeRefresh {
  static bool _scheduled = false;

  /// Hẹn vẽ lại (gộp nhiều lần gọi liên tiếp thành một). Chạy ngoài khung hình đang dựng.
  static void schedule() {
    if (_scheduled) return;
    _scheduled = true;
    Timer.run(() {
      _scheduled = false;
      repaintAll();
    });
  }

  /// Vẽ lại ngay (gọi ngoài lúc đang dựng, vd. sau khung hình). Cũng dùng cho bảng màu phía khách ERP Connect.
  static void repaintAll() {
    final binding = WidgetsBinding.instance;
    // 1. Dựng lại mọi widget (kể cả widget hằng) để nơi tính màu lúc dựng đọc giá trị mới.
    final root = binding.rootElement;
    if (root != null) {
      void rebuild(Element element) {
        element.markNeedsBuild();
        element.visitChildren(rebuild);
      }

      rebuild(root);
    }
    // 2. Vẽ lại mọi lớp; đoạn chữ dựng lại (màu chữ nằm sẵn trong đoạn đã dựng), hộp trang trí bỏ nét vẽ đã lưu.
    for (final view in binding.renderViews) {
      _repaint(view);
    }
    binding.scheduleFrame();
  }

  static const BoxDecoration _bust = BoxDecoration(color: Color(0x00000001));
  static const TextSpan _bustText = TextSpan(text: '\u200b');

  static void _repaint(RenderObject object) {
    if (object is RenderParagraph) {
      final text = object.text;
      object.text = _bustText;
      object.text = text;
    } else if (object is RenderDecoratedBox) {
      final decoration = object.decoration;
      object.decoration = _bust;
      object.decoration = decoration;
    }
    object.markNeedsPaint();
    object.visitChildren(_repaint);
  }
}
