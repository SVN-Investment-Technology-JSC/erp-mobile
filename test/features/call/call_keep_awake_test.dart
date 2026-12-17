import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/call/domain/call_controller.dart';
import 'package:power_quality_analysis/features/call/domain/call_keep_awake.dart';

void main() {
  test('pha nào cần giữ sáng', () {
    expect(callNeedsScreenOn(CallPhase.idle), isFalse);
    expect(callNeedsScreenOn(CallPhase.preview), isTrue);
    expect(callNeedsScreenOn(CallPhase.joining), isTrue);
    expect(callNeedsScreenOn(CallPhase.inCall), isTrue);
    expect(callNeedsScreenOn(CallPhase.ended), isFalse);
    expect(callNeedsScreenOn(CallPhase.idle, hasIncoming: true), isTrue);
    expect(callNeedsScreenOn(CallPhase.ended, hasIncoming: true), isTrue);
  });

  test('đếm tham chiếu: chỉ gọi apply khi đổi 0<->1', () {
    final calls = <bool>[];
    final h = ScreenAwakeHolder((on) async => calls.add(on));
    final a = Object(), b = Object();
    h.acquire(a);
    h.acquire(a);
    h.acquire(b);
    expect(calls, [true]);
    h.release(a);
    expect(h.held, isTrue);
    expect(calls, [true]);
    h.release(b);
    h.release(b);
    expect(calls, [true, false]);
    h.acquire(a);
    h.releaseAll();
    expect(calls, [true, false, true, false]);
  });

  test('lỗi của apply không làm hỏng bộ đếm', () {
    final h = ScreenAwakeHolder((on) async => throw Exception('x'));
    h.acquire(1);
    expect(h.held, isTrue);
    h.release(1);
    expect(h.held, isFalse);
  });
}
