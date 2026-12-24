import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:video_player/video_player.dart';

import '../../../../../shared/widgets/in_app_media_player.dart';
import '../../../data/models/chat_models.dart';
import '../../thread/chat_mine_colors.dart';
import 'chat_attachment_widgets.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

/// Phần hiển thị thuần của bong bóng tin nhắn thoại (play/tạm dừng · thanh tiến trình · thời lượng) — tách khỏi trình phát để test được.
class VoiceBubbleView extends StatelessWidget {
  const VoiceBubbleView({
    super.key,
    required this.isMe,
    required this.playing,
    required this.position,
    required this.duration,
    required this.onToggle,
    this.loading = false,
    this.error = false,
  });

  final bool isMe;
  final bool playing;
  final Duration position;
  final Duration duration;
  final VoidCallback onToggle;
  final bool loading;
  final bool error;

  @override
  Widget build(BuildContext context) {
    final fg = isMe ? ChatMine.fg(context) : WebPalette.neutral900;
    final sub = isMe ? ChatMine.sub(context) : WebPalette.neutral500;
    final track = isMe ? Colors.white.withValues(alpha: 0.30) : WebPalette.neutral200;
    final fill = isMe ? ChatMine.fg(context) : WebPalette.info500;
    final btnBg = isMe ? Colors.white.withValues(alpha: 0.18) : Colors.white;
    final total = duration.inMilliseconds <= 0 ? 1.0 : duration.inMilliseconds.toDouble();
    final progress = error ? 0.0 : (position.inMilliseconds.toDouble() / total).clamp(0.0, 1.0);
    final label = error
        ? 'Không phát được'
        : (playing || position > Duration.zero
            ? '${InAppMediaPlayer.formatPosition(position)} / ${InAppMediaPlayer.formatPosition(duration)}'
            : InAppMediaPlayer.formatPosition(duration));

    return Container(
      key: const Key('voiceBubble'),
      margin: const EdgeInsets.only(top: 4),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      constraints: const BoxConstraints(minWidth: 180, maxWidth: 240),
      decoration: BoxDecoration(
        color: isMe ? Colors.white.withValues(alpha: 0.14) : WebPalette.neutral100,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            button: true,
            label: playing ? 'Tạm dừng' : 'Phát tin nhắn thoại',
            child: InkWell(
              key: const Key('voiceBubbleToggle'),
              onTap: error ? null : onToggle,
              customBorder: const CircleBorder(),
              child: Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(color: btnBg, shape: BoxShape.circle),
                child: loading
                    ? Padding(padding: const EdgeInsets.all(9), child: CircularProgressIndicator(strokeWidth: 2, color: fg))
                    : BrandSlotIcon.lucide(error ? null : MobileIconSlots.chatMessageVoicePlay, error ? LucideIcons.triangleAlert : (playing ? LucideIcons.pause : LucideIcons.play), size: 18, color: fg),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Flexible(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(LucideIcons.mic, size: 13, color: sub),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text('Tin nhắn thoại', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, color: sub, fontWeight: FontWeight.w600)),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: LinearProgressIndicator(value: progress, minHeight: 4, backgroundColor: track, color: fill),
                ),
                const SizedBox(height: 4),
                Text(label, key: const Key('voiceBubbleTime'), style: TextStyle(fontSize: 10.5, color: sub)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Bong bóng tin nhắn thoại: phát ngay trong khung chat bằng `video_player` (ExoPlayer/AVPlayer phát được tệp m4a/aac).
/// Tải URL ký của tệp đính kèm qua [urlLoader] rồi dựng trình phát theo yêu cầu (bấm Phát lần đầu mới tải).
class ChatVoiceBubble extends StatefulWidget {
  const ChatVoiceBubble({super.key, required this.attachment, required this.isMe, this.urlLoader});

  final ChatAttachment attachment;
  final bool isMe;
  final ChatAttachmentUrlLoader? urlLoader;

  @override
  State<ChatVoiceBubble> createState() => _ChatVoiceBubbleState();
}

class _ChatVoiceBubbleState extends State<ChatVoiceBubble> {
  VideoPlayerController? _controller;
  bool _loading = false;
  bool _error = false;

  @override
  void dispose() {
    _controller?.removeListener(_onTick);
    _controller?.dispose();
    super.dispose();
  }

  void _onTick() {
    if (!mounted) return;
    final c = _controller;
    // Phát hết thì về đầu để bấm Phát lại.
    if (c != null && c.value.duration > Duration.zero && c.value.position >= c.value.duration && !c.value.isPlaying) {
      unawaited(c.seekTo(Duration.zero));
    }
    setState(() {});
  }

  Future<void> _toggle() async {
    final existing = _controller;
    if (existing != null) {
      if (existing.value.isPlaying) {
        await existing.pause();
      } else {
        if (existing.value.position >= existing.value.duration && existing.value.duration > Duration.zero) {
          await existing.seekTo(Duration.zero);
        }
        await existing.play();
      }
      if (mounted) setState(() {});
      return;
    }
    if (_loading) return;
    setState(() => _loading = true);
    try {
      final loader = widget.urlLoader;
      final raw = loader == null ? null : await loader(widget.attachment);
      if (raw == null || raw.isEmpty) throw StateError('no-url');
      final abs = InAppMediaPlayer.resolveUrl(raw);
      final controller = VideoPlayerController.networkUrl(Uri.parse(abs), httpHeaders: InAppMediaPlayer.headersFor(abs));
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      controller.addListener(_onTick);
      setState(() {
        _controller = controller;
        _loading = false;
      });
      await controller.play();
      if (mounted) setState(() {});
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = _controller;
    return VoiceBubbleView(
      isMe: widget.isMe,
      loading: _loading,
      error: _error,
      playing: c?.value.isPlaying ?? false,
      position: c?.value.position ?? Duration.zero,
      duration: c?.value.duration ?? Duration.zero,
      onToggle: _toggle,
    );
  }
}
