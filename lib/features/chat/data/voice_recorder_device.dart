import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../domain/voice_recorder_logic.dart';

/// [VoiceRecorderDevice] thật, chạy trên gói `record`: ghi micro ra tệp m4a (AAC-LC) trong thư mục tạm.
/// Tên tệp đuôi `.m4a`, MIME `audio/mp4` (xem [kVoiceContentType]/[voiceFileName]).
class RecordVoiceRecorderDevice implements VoiceRecorderDevice {
  RecordVoiceRecorderDevice({AudioRecorder? recorder}) : _recorder = recorder ?? AudioRecorder();

  final AudioRecorder _recorder;
  String? _path;

  @override
  Future<bool> hasPermission() => _recorder.hasPermission();

  @override
  Future<void> start() async {
    Directory dir;
    try {
      dir = await getTemporaryDirectory();
    } catch (_) {
      dir = Directory.systemTemp;
    }
    final path = '${dir.path}/${voiceFileName()}';
    _path = path;
    await _recorder.start(
      const RecordConfig(encoder: AudioEncoder.aacLc, sampleRate: 44100, numChannels: 1),
      path: path,
    );
  }

  @override
  Future<String?> stop() async {
    final out = await _recorder.stop();
    return out ?? _path;
  }

  @override
  Future<void> cancel() async {
    try {
      await _recorder.cancel();
    } finally {
      final p = _path;
      _path = null;
      if (p != null) {
        try {
          final f = File(p);
          if (await f.exists()) await f.delete();
        } catch (_) {
          // bỏ qua
        }
      }
    }
  }

  @override
  Future<void> dispose() => _recorder.dispose();
}

/// MIME của tin nhắn thoại (m4a/AAC trong hộp MPEG-4).
const String kVoiceContentType = 'audio/mp4';

/// Tên tệp cho một đoạn ghi âm mới (`voice-<mốc>.m4a`).
String voiceFileName() => 'voice-${DateTime.now().millisecondsSinceEpoch}.m4a';
