import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/chat/domain/voice_recorder_logic.dart';

/// Thiết bị ghi âm giả: ghi lại số lần gọi, điều khiển được quyền / lỗi / cổng xin quyền.
class _FakeDevice implements VoiceRecorderDevice {
  bool permission = true;
  bool throwOnStart = false;
  String? stopPath = '/tmp/rec.m4a';
  int startCalls = 0;
  int stopCalls = 0;
  int cancelCalls = 0;
  Completer<bool>? permissionGate;

  @override
  Future<bool> hasPermission() => permissionGate?.future ?? Future.value(permission);

  @override
  Future<void> start() async {
    startCalls++;
    if (throwOnStart) throw Exception('start-failed');
  }

  @override
  Future<String?> stop() async {
    stopCalls++;
    return stopPath;
  }

  @override
  Future<void> cancel() async => cancelCalls++;

  @override
  Future<void> dispose() async {}
}

void main() {
  group('VoiceRecorderController (máy trạng thái nhấn giữ ghi âm)', () {
    late _FakeDevice dev;
    late DateTime now;
    VoiceRecorderController make({Duration min = const Duration(milliseconds: 700), VoidCallback? denied}) =>
        VoiceRecorderController(device: dev, clock: () => now, minDuration: min, maxDuration: const Duration(minutes: 1), onPermissionDenied: denied);

    setUp(() {
      dev = _FakeDevice();
      now = DateTime(2026, 1, 1, 8);
    });

    test('nhấn giữ đủ lâu → trả đoạn ghi (đường dẫn + độ dài)', () async {
      final c = make();
      expect(await c.start(), true);
      expect(c.phase, VoiceRecordPhase.recording);
      expect(dev.startCalls, 1);
      now = now.add(const Duration(seconds: 3));
      expect(c.elapsed, const Duration(seconds: 3));
      final rec = await c.stop();
      expect(rec, isNotNull);
      expect(rec!.path, '/tmp/rec.m4a');
      expect(rec.duration.inSeconds, 3);
      expect(dev.stopCalls, 1);
      expect(c.phase, VoiceRecordPhase.idle);
    });

    test('thả quá nhanh (dưới min) → null và bỏ tệp', () async {
      final c = make();
      await c.start();
      now = now.add(const Duration(milliseconds: 200));
      final rec = await c.stop();
      expect(rec, isNull);
      expect(dev.cancelCalls, 1); // dọn tệp lỡ tay
    });

    test('từ chối quyền micro → không ghi, báo onPermissionDenied', () async {
      dev.permission = false;
      var denied = 0;
      final c = make(denied: () => denied++);
      expect(await c.start(), false);
      expect(denied, 1);
      expect(c.phase, VoiceRecordPhase.idle);
      expect(dev.startCalls, 0);
    });

    test('lỗi khi bắt đầu ghi → về idle', () async {
      dev.throwOnStart = true;
      final c = make();
      expect(await c.start(), false);
      expect(c.phase, VoiceRecordPhase.idle);
    });

    test('vuốt để huỷ khi đang ghi → gọi cancel, không trả tệp', () async {
      final c = make();
      await c.start();
      now = now.add(const Duration(seconds: 2));
      await c.cancelRecording();
      expect(dev.cancelCalls, 1);
      expect(dev.stopCalls, 0);
      expect(c.phase, VoiceRecordPhase.idle);
    });

    test('thả tay ngay trong lúc còn xin quyền → không ghi', () async {
      dev.permissionGate = Completer<bool>();
      final c = make();
      final started = c.start(); // chưa xong vì cổng quyền chưa mở
      expect(c.phase, VoiceRecordPhase.requesting);
      await c.stop(); // người dùng thả tay sớm
      dev.permissionGate!.complete(true); // quyền về sau
      expect(await started, false);
      expect(dev.startCalls, 0);
      expect(c.phase, VoiceRecordPhase.idle);
    });

    test('chạm trần độ dài', () async {
      final c = make();
      await c.start();
      now = now.add(const Duration(minutes: 2));
      expect(c.reachedLimit, true);
      expect(c.elapsed, const Duration(minutes: 1)); // chặn tại maxDuration
    });
  });
}
