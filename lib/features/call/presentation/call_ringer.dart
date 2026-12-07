import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:video_player/video_player.dart';

import 'call_ring_native.dart';

/// Chuông + rung khi có cuộc gọi đến lúc app đang mở.
///
/// - Android: plugin nội bộ `ep_call_ring` ([CallRingNative]) phát nhạc chuông của máy trên LUỒNG CHUÔNG (theo âm lượng
///   chuông, im lặng thì không kêu) và rung thật lặp lại như điện thoại. Plugin lỗi thì dùng đường cũ: phát nhạc chuông bằng
///   `video_player` (luồng media) hoặc tiếng chuông tự sinh, rung bằng phản hồi xúc giác.
/// - iOS (không cho app đọc nhạc chuông hệ thống): tiếng chuông tự sinh bằng mã ([buildCallRingtoneWav]) ghi ra thư mục
///   tạm — không có tệp âm thanh nào nằm trong app.
/// - Rung: rung ngắn lặp lại mỗi ~1,2 giây bằng phản hồi xúc giác của hệ thống.
///
/// Dùng `video_player` (đã có sẵn trong app) để phát âm thanh, không thêm package.
class CallRinger {
  VideoPlayerController? _player;
  Timer? _vibrateTimer;
  Timer? _safetyTimer;
  bool _active = false;
  int _generation = 0;

  /// Chốt an toàn: chuông + rung không bao giờ kêu quá mức này dù ai đó quên gọi [stop].
  static const Duration maxRing = Duration(seconds: 95);

  bool get isActive => _active;

  Future<void> start() async {
    if (_active) return;
    _active = true;
    final generation = ++_generation;
    _safetyTimer?.cancel();
    _safetyTimer = Timer(maxRing, () => unawaited(stop()));
    if (CallRingNative.supported && await CallRingNative.startRinging()) {
      // Đã bị dừng trong lúc chờ: stop() đã gọi tắt chuông native, gọi lại cho chắc.
      if (!_active || generation != _generation) await CallRingNative.stopRinging();
      return;
    }
    if (!_active || generation != _generation) return;
    _vibrateTimer?.cancel();
    unawaited(HapticFeedback.vibrate());
    _vibrateTimer = Timer.periodic(const Duration(milliseconds: 1200), (_) => unawaited(HapticFeedback.vibrate()));
    VideoPlayerController? player;
    if (!kIsWeb && Platform.isAndroid) {
      player = await _tryOpen(() => VideoPlayerController.contentUri(
            Uri.parse('content://settings/system/ringtone'),
            videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
          ));
    }
    player ??= await _tryOpen(() async {
      final file = await _generatedRingtone();
      return VideoPlayerController.file(file, videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true));
    });
    if (player == null) return;
    if (!_active || generation != _generation) {
      await player.dispose();
      return;
    }
    _player = player;
    try {
      await player.setLooping(true);
      await player.setVolume(1);
      await player.play();
    } catch (e) {
      debugPrint('[Call] ringtone play failed: $e');
    }
  }

  Future<void> stop() async {
    _active = false;
    _generation++;
    _safetyTimer?.cancel();
    _safetyTimer = null;
    _vibrateTimer?.cancel();
    _vibrateTimer = null;
    unawaited(CallRingNative.stopRinging());
    final player = _player;
    _player = null;
    if (player != null) {
      try {
        await player.pause();
      } catch (_) {}
      await player.dispose();
    }
  }

  Future<VideoPlayerController?> _tryOpen(FutureOr<VideoPlayerController> Function() create) async {
    VideoPlayerController? player;
    try {
      player = await create();
      await player.initialize().timeout(const Duration(seconds: 4));
      return player;
    } catch (e) {
      debugPrint('[Call] ringtone open failed: $e');
      try {
        await player?.dispose();
      } catch (_) {}
      return null;
    }
  }

  static File? _cachedFile;

  static Future<File> _generatedRingtone() async {
    final cached = _cachedFile;
    if (cached != null && cached.existsSync()) return cached;
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/ep_call_ringtone.wav');
    await file.writeAsBytes(buildCallRingtoneWav(), flush: true);
    _cachedFile = file;
    return file;
  }
}

/// Sinh một chu kỳ chuông (WAV PCM 16-bit mono 16 kHz, ~2,6 giây): hai hồi "reng" ngắn rồi lặng. Thuần Dart, có thử nghiệm.
Uint8List buildCallRingtoneWav({int sampleRate = 16000}) {
  const tone = 0.42;
  const gap = 0.16;
  const rest = 1.6;
  final totalSeconds = tone * 2 + gap + rest;
  final samples = (totalSeconds * sampleRate).round();
  final pcm = ByteData(samples * 2);
  for (var i = 0; i < samples; i++) {
    final t = i / sampleRate;
    double local;
    if (t < tone) {
      local = t;
    } else if (t >= tone + gap && t < tone * 2 + gap) {
      local = t - tone - gap;
    } else {
      local = -1;
    }
    var value = 0.0;
    if (local >= 0) {
      // Hai tần số trộn + bao biên êm ở đầu/cuối để không lụp bụp.
      final envelope = min(1.0, min(local / 0.02, (tone - local) / 0.04));
      value = 0.32 * envelope * (sin(2 * pi * 880 * t) + 0.6 * sin(2 * pi * 1320 * t));
    }
    pcm.setInt16(i * 2, (value.clamp(-1.0, 1.0) * 32767).round(), Endian.little);
  }
  final header = ByteData(44);
  void ascii(int offset, String text) {
    for (var i = 0; i < text.length; i++) {
      header.setUint8(offset + i, text.codeUnitAt(i));
    }
  }

  final dataBytes = samples * 2;
  ascii(0, 'RIFF');
  header.setUint32(4, 36 + dataBytes, Endian.little);
  ascii(8, 'WAVE');
  ascii(12, 'fmt ');
  header.setUint32(16, 16, Endian.little);
  header.setUint16(20, 1, Endian.little);
  header.setUint16(22, 1, Endian.little);
  header.setUint32(24, sampleRate, Endian.little);
  header.setUint32(28, sampleRate * 2, Endian.little);
  header.setUint16(32, 2, Endian.little);
  header.setUint16(34, 16, Endian.little);
  ascii(36, 'data');
  header.setUint32(40, dataBytes, Endian.little);
  final out = BytesBuilder(copy: false)
    ..add(header.buffer.asUint8List())
    ..add(pcm.buffer.asUint8List());
  return out.takeBytes();
}


/// Nhạc chờ cho NGƯỜI GỌI (như Zalo): "tút... tút" lặp lại trong lúc chờ người kia bắt máy, không rung. Dùng tiếng tự sinh bằng mã
/// ([buildCallRingbackWav]) ghi ra thư mục tạm, phát bằng `video_player` như [CallRinger]; không có tệp âm thanh nào nằm trong app.
class CallRingback {
  VideoPlayerController? _player;
  Timer? _safetyTimer;
  bool _active = false;
  int _generation = 0;

  bool get isActive => _active;

  Future<void> start() async {
    if (_active) return;
    _active = true;
    final generation = ++_generation;
    _safetyTimer?.cancel();
    _safetyTimer = Timer(CallRinger.maxRing, () => unawaited(stop()));
    VideoPlayerController? player;
    try {
      final file = await _generatedRingback();
      player = VideoPlayerController.file(file, videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true));
      await player.initialize().timeout(const Duration(seconds: 4));
    } catch (e) {
      debugPrint('[Call] ringback open failed: $e');
      try {
        await player?.dispose();
      } catch (_) {}
      return;
    }
    if (!_active || generation != _generation) {
      await player.dispose();
      return;
    }
    _player = player;
    try {
      await player.setLooping(true);
      await player.setVolume(0.8);
      await player.play();
    } catch (e) {
      debugPrint('[Call] ringback play failed: $e');
    }
  }

  Future<void> stop() async {
    _active = false;
    _generation++;
    _safetyTimer?.cancel();
    _safetyTimer = null;
    final player = _player;
    _player = null;
    if (player != null) {
      try {
        await player.pause();
      } catch (_) {}
      await player.dispose();
    }
  }

  static File? _cachedFile;

  static Future<File> _generatedRingback() async {
    final cached = _cachedFile;
    if (cached != null && cached.existsSync()) return cached;
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/ep_call_ringback.wav');
    await file.writeAsBytes(buildCallRingbackWav(), flush: true);
    _cachedFile = file;
    return file;
  }
}

/// Một chu kỳ nhạc chờ (WAV PCM 16-bit mono 16 kHz, 4 giây): 1 giây hai âm 425 Hz và 475 Hz rồi 3 giây im. Thuần Dart, có thử nghiệm.
Uint8List buildCallRingbackWav({int sampleRate = 16000}) {
  const tone = 1.0;
  const total = 4.0;
  final samples = (total * sampleRate).round();
  final pcm = ByteData(samples * 2);
  for (var i = 0; i < samples; i++) {
    final t = i / sampleRate;
    var value = 0.0;
    if (t < tone) {
      final envelope = min(1.0, min(t / 0.05, (tone - t) / 0.08));
      value = 0.2 * envelope * (sin(2 * pi * 425 * t) + sin(2 * pi * 475 * t));
    }
    pcm.setInt16(i * 2, (value.clamp(-1.0, 1.0) * 32767).round(), Endian.little);
  }
  final header = ByteData(44);
  void ascii(int offset, String text) {
    for (var i = 0; i < text.length; i++) {
      header.setUint8(offset + i, text.codeUnitAt(i));
    }
  }

  final dataBytes = samples * 2;
  ascii(0, 'RIFF');
  header.setUint32(4, 36 + dataBytes, Endian.little);
  ascii(8, 'WAVE');
  ascii(12, 'fmt ');
  header.setUint32(16, 16, Endian.little);
  header.setUint16(20, 1, Endian.little);
  header.setUint16(22, 1, Endian.little);
  header.setUint32(24, sampleRate, Endian.little);
  header.setUint32(28, sampleRate * 2, Endian.little);
  header.setUint16(32, 2, Endian.little);
  header.setUint16(34, 16, Endian.little);
  ascii(36, 'data');
  header.setUint32(40, dataBytes, Endian.little);
  final out = BytesBuilder(copy: false)
    ..add(header.buffer.asUint8List())
    ..add(pcm.buffer.asUint8List());
  return out.takeBytes();
}
