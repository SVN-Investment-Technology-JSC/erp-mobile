import 'package:flutter/material.dart';

import '../../domain/call_video_layout.dart';

/// Khung chính toàn vùng + khung nhỏ nổi (bo góc, viền mỏng). Chạm khung nhỏ để hoán đổi, kéo thả tới 4 góc.
class CallPairView extends StatefulWidget {
  const CallPairView({
    super.key,
    required this.main,
    required this.pip,
    required this.corner,
    required this.onCornerChanged,
    required this.onSwap,
    this.pipWidth = 104,
    this.pipHeight = 148,
  });

  final Widget main;
  final Widget pip;
  final PipCorner corner;
  final ValueChanged<PipCorner> onCornerChanged;
  final VoidCallback onSwap;
  final double pipWidth;
  final double pipHeight;

  @override
  State<CallPairView> createState() => _CallPairViewState();
}

class _CallPairViewState extends State<CallPairView> {
  static const double _margin = 8;
  Offset? _dragPos;

  Offset _cornerPos(PipCorner corner, Size area) {
    final left = corner == PipCorner.topLeft || corner == PipCorner.bottomLeft;
    final top = corner == PipCorner.topLeft || corner == PipCorner.topRight;
    return Offset(
      left ? _margin : area.width - widget.pipWidth - _margin,
      top ? _margin : area.height - widget.pipHeight - _margin,
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      final area = box.biggest;
      final pos = _dragPos ?? _cornerPos(widget.corner, area);
      return Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(child: widget.main),
          AnimatedPositioned(
            duration: _dragPos == null ? const Duration(milliseconds: 180) : Duration.zero,
            left: pos.dx,
            top: pos.dy,
            width: widget.pipWidth,
            height: widget.pipHeight,
            child: GestureDetector(
              key: const ValueKey('call-pip'),
              behavior: HitTestBehavior.opaque,
              onTap: widget.onSwap,
              onPanStart: (_) => setState(() => _dragPos = pos),
              onPanUpdate: (d) => setState(() {
                final cur = (_dragPos ?? pos) + d.delta;
                _dragPos = Offset(
                  cur.dx.clamp(0.0, (area.width - widget.pipWidth).clamp(0.0, double.infinity)),
                  cur.dy.clamp(0.0, (area.height - widget.pipHeight).clamp(0.0, double.infinity)),
                );
              }),
              onPanEnd: (_) {
                final p = _dragPos;
                setState(() => _dragPos = null);
                if (p != null) {
                  widget.onCornerChanged(nearestPipCorner(
                    p.dx + widget.pipWidth / 2,
                    p.dy + widget.pipHeight / 2,
                    area.width,
                    area.height,
                  ));
                }
              },
              child: DecoratedBox(
                position: DecorationPosition.foreground,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.white24, width: 1),
                ),
                child: ClipRRect(borderRadius: BorderRadius.circular(12), child: widget.pip),
              ),
            ),
          ),
        ],
      );
    });
  }
}
