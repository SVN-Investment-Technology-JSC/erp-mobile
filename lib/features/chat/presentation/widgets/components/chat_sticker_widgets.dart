import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';

import '../../../data/services/chat_sticker_store.dart';
import '../../../domain/chat_sticker_logic.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';

/// Một nhãn dán hoạt ảnh (Lottie). Chưa tải xong hoặc tải lỗi thì hiện emoji tương ứng; chỉ vẽ khi nằm trong danh sách đang dựng
/// (danh sách lười dựng nên nhãn dán ngoài khung nhìn không chạy). Hệ thống bật giảm chuyển động thì đứng yên ở khung đầu.
class ChatStickerView extends StatefulWidget {
  const ChatStickerView({
    super.key,
    required this.id,
    required this.size,
    this.animate = true,
    this.loops,
    this.frameRate,
    this.store,
    this.replayOnTap = false,
  });

  final String id;
  final double size;
  final bool animate;

  /// Số lần phát; null là lặp mãi (bảng chọn). Phát xong dừng ở khung cuối.
  final int? loops;
  final FrameRate? frameRate;
  final ChatStickerStore? store;

  /// Bấm vào để phát lại (tin trong luồng chat).
  final bool replayOnTap;

  @override
  State<ChatStickerView> createState() => _ChatStickerViewState();
}

class _ChatStickerViewState extends State<ChatStickerView> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  LottieComposition? _composition;
  bool _failed = false;
  bool _reduceMotion = false;
  bool _started = false;

  ChatStickerStore get _store => widget.store ?? ChatStickerStore.instance;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this);
    _resolve();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduce = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (reduce != _reduceMotion) {
      _reduceMotion = reduce;
      if (_composition != null) _play();
    }
  }

  @override
  void didUpdateWidget(ChatStickerView old) {
    super.didUpdateWidget(old);
    if (old.id != widget.id) {
      _composition = null;
      _failed = false;
      _started = false;
      _controller.stop();
      _resolve();
    } else if (old.animate != widget.animate && _composition != null) {
      _play();
    }
  }

  void _resolve() {
    final cached = _store.cached(widget.id);
    if (cached != null) {
      _composition = cached;
      _play();
      return;
    }
    final id = widget.id;
    _store.composition(id).then((c) {
      if (!mounted || widget.id != id) return;
      setState(() {
        _composition = c;
        _failed = c == null;
      });
      if (c != null) _play();
    });
  }

  void _play() {
    final c = _composition;
    if (c == null) return;
    _controller.duration = c.duration;
    _started = true;
    if (!widget.animate || _reduceMotion) {
      _controller.stop();
      _controller.value = 0;
      return;
    }
    _controller.value = 0;
    final loops = widget.loops;
    if (loops == null) {
      _controller.repeat();
    } else {
      _controller.repeat(count: loops);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Widget _emojiFallback() {
    final emoji = stickerEmoji(widget.id);
    return Center(
      child: Text(emoji, style: TextStyle(fontSize: widget.size * 0.6, height: 1.1), textScaler: TextScaler.noScaling),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = _composition;
    Widget child;
    if (c == null) {
      // Đang tải: emoji mờ; lỗi: emoji rõ.
      child = Opacity(opacity: _failed ? 1 : 0.45, child: _emojiFallback());
    } else {
      child = Lottie(
        composition: c,
        controller: _controller,
        width: widget.size,
        height: widget.size,
        fit: BoxFit.contain,
        frameRate: widget.frameRate ?? FrameRate.composition,
      );
    }
    child = SizedBox(width: widget.size, height: widget.size, child: RepaintBoundary(child: child));
    if (widget.replayOnTap && _started) {
      child = GestureDetector(behavior: HitTestBehavior.opaque, onTap: _play, child: child);
    }
    return Semantics(label: kStickerPreviewLabel, image: true, child: ExcludeSemantics(child: child));
  }
}

/// Nhãn dán trong luồng chat: lớn (~140), không bong bóng; phát vài lần rồi dừng.
class ChatStickerMessage extends StatelessWidget {
  const ChatStickerMessage({super.key, required this.id, this.maxSize = 140, this.store});

  final String id;
  final double maxSize;
  final ChatStickerStore? store;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final available = c.maxWidth.isFinite ? c.maxWidth : maxSize;
        final size = available < maxSize ? available.clamp(64.0, maxSize) : maxSize;
        return ChatStickerView(id: id, size: size, loops: 3, replayOnTap: true, store: store);
      },
    );
  }
}

/// Hàng gợi ý nhãn dán phía trên ô soạn khi gõ đúng một emoji hoặc từ khoá ngắn; bấm là gửi ngay.
class ChatStickerSuggestionBar extends StatelessWidget {
  const ChatStickerSuggestionBar({super.key, required this.stickers, required this.onPick, this.store});

  final List<ChatSticker> stickers;
  final ValueChanged<String> onPick;
  final ChatStickerStore? store;

  @override
  Widget build(BuildContext context) {
    if (stickers.isEmpty) return const SizedBox.shrink();
    return Container(
      height: 68,
      decoration: const BoxDecoration(color: WebPalette.neutral50, border: Border(top: BorderSide(color: WebPalette.neutral200))),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        itemCount: stickers.length,
        separatorBuilder: (_, _) => const SizedBox(width: 6),
        itemBuilder: (_, i) {
          final s = stickers[i];
          return InkWell(
            key: Key('suggest-${s.id}'),
            borderRadius: BorderRadius.circular(10),
            onTap: () => onPick(s.id),
            child: Padding(
              padding: const EdgeInsets.all(2),
              child: ChatStickerView(id: s.id, size: 54, loops: 2, frameRate: FrameRate(12), store: store),
            ),
          );
        },
      ),
    );
  }
}
