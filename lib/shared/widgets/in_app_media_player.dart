import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:video_player/video_player.dart';

import '../../features/auth/presentation/providers/auth_provider.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';
import '../../features/call/domain/call_controller.dart';
import '../../features/call/presentation/call_activity.dart';
import '../../features/call/presentation/call_service.dart';

/// Phát video / âm thanh ngay trong app (dùng `video_player` đã có sẵn, ExoPlayer/AVPlayer phát được cả tệp âm thanh).
/// URL cùng máy chủ ERP thì gắn cookie phiên; URL ký sẵn của kho (S3/MinIO) thì không gắn gì.
class InAppMediaPlayer extends StatefulWidget {
  final String? url;
  final Uint8List? bytes;
  final String fileName;
  final bool audioOnly;

  /// Báo lỗi phát (vd. định dạng máy không hỗ trợ) để màn cha hiện nút Tải về.
  final ValueChanged<String>? onError;

  const InAppMediaPlayer({
    super.key,
    this.url,
    this.bytes,
    required this.fileName,
    this.audioOnly = false,
    this.onError,
  });

  /// Đường dẫn tuyệt đối cho trình phát: đường dẫn tương đối `/api/...` thì ghép với máy chủ ERP.
  static String resolveUrl(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) return trimmed;
    return '${AuthProvider.authBaseUrl}${trimmed.startsWith('/') ? trimmed : '/$trimmed'}';
  }

  /// Chỉ gắn cookie phiên khi URL trỏ về chính máy chủ ERP (không lộ cookie cho kho lưu trữ ngoài).
  static Map<String, String> headersFor(String absoluteUrl) {
    final target = Uri.tryParse(absoluteUrl);
    final base = Uri.tryParse(AuthProvider.authBaseUrl);
    if (target == null || base == null || target.host.toLowerCase() != base.host.toLowerCase()) return const {};
    final cookies = AuthProvider.instance?.cookies;
    return (cookies != null && cookies.isNotEmpty) ? {'cookie': cookies} : const {};
  }

  static String formatPosition(Duration d) {
    final totalSeconds = d.inSeconds < 0 ? 0 : d.inSeconds;
    final h = totalSeconds ~/ 3600;
    final m = (totalSeconds % 3600) ~/ 60;
    final s = (totalSeconds % 60).toString().padLeft(2, '0');
    if (h > 0) return '$h:${m.toString().padLeft(2, '0')}:$s';
    return '$m:$s';
  }

  @override
  State<InAppMediaPlayer> createState() => _InAppMediaPlayerState();
}

class _InAppMediaPlayerState extends State<InAppMediaPlayer> {
  VideoPlayerController? _controller;
  bool _loading = true;
  String? _error;
  File? _tempFile;

  /// ƯU TIÊN CUỘC GỌI: đang có cuộc gọi thì trình phát không giành loa/micro (không xin audio focus trên Android, trộn với âm
  /// thanh cuộc gọi trên iPhone), tắt tiếng và không tự phát. Cuộc gọi bắt đầu giữa chừng thì tạm dừng ngay.
  bool _callMode = false;
  CallController? _watchedCall;

  @override
  void initState() {
    super.initState();
    _callMode = isCallBusy();
    CallService.instance.controller.addListener(_rewatchCall);
    _rewatchCall();
    unawaited(_init());
  }

  void _rewatchCall() {
    final next = CallService.instance.controller.value;
    if (identical(next, _watchedCall)) return;
    _watchedCall?.removeListener(_onCallChanged);
    _watchedCall = next;
    next?.addListener(_onCallChanged);
  }

  void _onCallChanged() {
    final busy = callControllerBusy(_watchedCall);
    if (!busy || _callMode) return;
    // Có cuộc gọi đến / bắt đầu gọi trong lúc đang xem: dừng và tắt tiếng để nhường hẳn cho cuộc gọi.
    final c = _controller;
    if (c != null) {
      unawaited(c.pause());
      unawaited(c.setVolume(0));
    }
    if (mounted) setState(() => _callMode = true);
  }

  Future<void> _init() async {
    try {
      VideoPlayerController controller;
      final rawUrl = widget.url ?? '';
      if (rawUrl.trim().isNotEmpty) {
        final abs = InAppMediaPlayer.resolveUrl(rawUrl);
        controller = VideoPlayerController.networkUrl(
          Uri.parse(abs),
          httpHeaders: InAppMediaPlayer.headersFor(abs),
          videoPlayerOptions: VideoPlayerOptions(mixWithOthers: _callMode),
        );
      } else if (widget.bytes != null && widget.bytes!.isNotEmpty) {
        Directory dir;
        try {
          dir = await getTemporaryDirectory();
        } catch (_) {
          dir = Directory.systemTemp;
        }
        final safe = widget.fileName.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
        final file = File('${dir.path}/media_${DateTime.now().millisecondsSinceEpoch}_$safe');
        await file.writeAsBytes(widget.bytes!, flush: true);
        _tempFile = file;
        controller = VideoPlayerController.file(file, videoPlayerOptions: VideoPlayerOptions(mixWithOthers: _callMode));
      } else {
        throw StateError('no-source');
      }
      await controller.initialize();
      controller.addListener(_onTick);
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() {
        _controller = controller;
        _loading = false;
      });
      if (_callMode) {
        await controller.setVolume(0);
      } else {
        await controller.play();
      }
    } catch (_) {
      if (!mounted) return;
      const message = 'Máy không phát được tệp này ngay trong app. Hãy bấm Tải về để mở bằng ứng dụng khác.';
      setState(() {
        _loading = false;
        _error = message;
      });
      widget.onError?.call(message);
    }
  }

  void _onTick() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    CallService.instance.controller.removeListener(_rewatchCall);
    _watchedCall?.removeListener(_onCallChanged);
    _controller?.removeListener(_onTick);
    _controller?.dispose();
    final tmp = _tempFile;
    if (tmp != null) {
      unawaited(tmp.delete().then((_) {}, onError: (_) {}));
    }
    super.dispose();
  }

  void _togglePlay() {
    final c = _controller;
    if (c == null) return;
    if (c.value.isPlaying) {
      c.pause();
    } else {
      if (c.value.position >= c.value.duration && c.value.duration > Duration.zero) {
        c.seekTo(Duration.zero);
      }
      c.play();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white));
    }
    final c = _controller;
    if (_error != null || c == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            _error ?? 'Không phát được tệp.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white70, fontSize: 13),
          ),
        ),
      );
    }
    final value = c.value;
    final controls = _buildControls(value);
    if (widget.audioOnly) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(LucideIcons.music, size: 72, color: Colors.white70),
              const SizedBox(height: 14),
              Text(
                widget.fileName,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 18),
              controls,
              if (_callMode)
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text(
                    'Đang trong cuộc gọi: tắt tiếng để không ảnh hưởng cuộc gọi.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                ),
            ],
          ),
        ),
      );
    }
    final aspect = value.aspectRatio > 0 ? value.aspectRatio : 16 / 9;
    return Column(
      children: [
        if (_callMode)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            color: const Color(0x33FFFFFF),
            child: const Text(
              'Đang trong cuộc gọi: video phát không tiếng để không ảnh hưởng cuộc gọi.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white, fontSize: 12),
            ),
          ),
        Expanded(
          child: GestureDetector(
            onTap: _togglePlay,
            child: Center(
              child: AspectRatio(aspectRatio: aspect, child: VideoPlayer(c)),
            ),
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(padding: const EdgeInsets.fromLTRB(12, 4, 12, 10), child: controls),
        ),
      ],
    );
  }

  Widget _buildControls(VideoPlayerValue value) {
    final total = value.duration;
    final pos = value.position > total ? total : value.position;
    final maxMs = total.inMilliseconds <= 0 ? 1.0 : total.inMilliseconds.toDouble();
    return Row(
      children: [
        IconButton(
          tooltip: value.isPlaying ? 'Tạm dừng' : 'Phát',
          onPressed: _togglePlay,
          icon: BrandSlotIcon.lucide(MobileIconSlots.filePreviewPlay, value.isPlaying ? LucideIcons.pause : LucideIcons.play, color: Colors.white, size: 30),
        ),
        Text(InAppMediaPlayer.formatPosition(pos), style: const TextStyle(color: Colors.white70, fontSize: 12)),
        Expanded(
          child: Slider(
            value: pos.inMilliseconds.toDouble().clamp(0.0, maxMs),
            max: maxMs,
            activeColor: Colors.white,
            inactiveColor: Colors.white24,
            onChanged: (v) => _controller?.seekTo(Duration(milliseconds: v.round())),
          ),
        ),
        Text(InAppMediaPlayer.formatPosition(total), style: const TextStyle(color: Colors.white70, fontSize: 12)),
      ],
    );
  }
}
