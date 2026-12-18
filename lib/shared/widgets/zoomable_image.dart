import 'package:flutter/material.dart';

/// Hệ số phóng tối đa của ảnh trong trình xem.
const double kZoomableImageMaxScale = 5.0;

/// Hệ số phóng khi bấm đúp để phóng.
const double kZoomableImageDoubleTapScale = 2.5;

/// Coi là "đang phóng to" khi hệ số vượt ngưỡng này (tránh nhấp nháy do sai số khi thu về 1x).
const double kZoomableImageZoomedThreshold = 1.02;

/// Ma trận phóng [scale] lần quanh điểm [focal] (toạ độ trong khung xem): giữ điểm đó đứng yên. Chỉ gồm phóng + tịnh tiến.
Matrix4 zoomableImageMatrix(double scale, Offset focal) {
  final tx = -focal.dx * (scale - 1);
  final ty = -focal.dy * (scale - 1);
  return Matrix4(scale, 0, 0, 0, 0, scale, 0, 0, 0, 0, 1, 0, tx, ty, 0, 1);
}

/// Hệ số phóng hiện tại của một ma trận (phóng đều).
double zoomableImageScaleOf(Matrix4 m) => m.getMaxScaleOnAxis();

/// Khung ảnh hỗ trợ chụm hai ngón để phóng, kéo để xem khi đã phóng, và bấm đúp để phóng/thu.
///
/// Khi đặt trong [PageView], chỉ bật `panEnabled` lúc đã phóng to để cử chỉ vuốt ngang ở mức 1x đi thẳng tới [PageView]
/// (chuyển ảnh trước/sau mượt mà), còn khi đã phóng to thì `InteractiveViewer` giữ quyền kéo ảnh theo mọi hướng.
class ZoomableImage extends StatefulWidget {
  const ZoomableImage({
    super.key,
    required this.child,
    this.onZoomChanged,
    this.minScale = 1.0,
    this.maxScale = kZoomableImageMaxScale,
    this.doubleTapScale = kZoomableImageDoubleTapScale,
  });

  final Widget child;
  final ValueChanged<bool>? onZoomChanged;
  final double minScale;
  final double maxScale;
  final double doubleTapScale;

  @override
  State<ZoomableImage> createState() => _ZoomableImageState();
}

class _ZoomableImageState extends State<ZoomableImage> with SingleTickerProviderStateMixin {
  final TransformationController _controller = TransformationController();
  late final AnimationController _anim = AnimationController(vsync: this, duration: const Duration(milliseconds: 200));
  Offset _tapAt = Offset.zero;
  bool _zoomed = false;

  // Đích và điểm xuất phát của lần chạy hiệu ứng hiện tại (một bộ nghe duy nhất, không chồng bộ nghe khi bấm đúp liên tiếp).
  double _fromScale = 1, _toScale = 1, _fromTx = 0, _toTx = 0, _fromTy = 0, _toTy = 0;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onTransform);
    _anim.addListener(_tick);
  }

  @override
  void dispose() {
    _controller.removeListener(_onTransform);
    _anim.removeListener(_tick);
    _anim.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _onTransform() {
    final zoomed = zoomableImageScaleOf(_controller.value) > kZoomableImageZoomedThreshold;
    if (zoomed == _zoomed) return;
    setState(() => _zoomed = zoomed);
    // Gọi sau khung hình hiện tại: listener có thể chạy giữa lúc dựng.
    WidgetsBinding.instance.addPostFrameCallback((_) => widget.onZoomChanged?.call(zoomed));
  }

  void _tick() {
    final t = Curves.easeOut.transform(_anim.value);
    final scale = _fromScale + (_toScale - _fromScale) * t;
    _controller.value = Matrix4(
      scale, 0, 0, 0, 0, scale, 0, 0, 0, 0, 1, 0,
      _fromTx + (_toTx - _fromTx) * t, _fromTy + (_toTy - _fromTy) * t, 0, 1,
    );
  }

  void _animateTo(Matrix4 target) {
    final from = _controller.value;
    _fromScale = zoomableImageScaleOf(from);
    _toScale = zoomableImageScaleOf(target);
    _fromTx = from.entry(0, 3);
    _fromTy = from.entry(1, 3);
    _toTx = target.entry(0, 3);
    _toTy = target.entry(1, 3);
    _anim
      ..stop()
      ..reset()
      ..forward();
  }

  void _onDoubleTap() {
    if (_zoomed) {
      _animateTo(Matrix4.identity());
    } else {
      _animateTo(zoomableImageMatrix(widget.doubleTapScale, _tapAt));
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onDoubleTapDown: (d) => _tapAt = d.localPosition,
      onDoubleTap: _onDoubleTap,
      child: InteractiveViewer(
        transformationController: _controller,
        panEnabled: _zoomed,
        minScale: widget.minScale,
        maxScale: widget.maxScale,
        child: SizedBox.expand(child: widget.child),
      ),
    );
  }
}
