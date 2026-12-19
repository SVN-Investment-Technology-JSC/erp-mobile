import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/call/domain/call_models.dart';
import 'package:power_quality_analysis/features/call/presentation/call_activity.dart';

import 'call_answer_sync_test.dart' show controllerWith;
import 'call_controller_test.dart' show FakeApi;

void main() {
  test('callControllerBusy: màn xem trước chưa tính; đang gọi thì tính (tải tệp chậm lại, video không giành loa)', () async {
    expect(callControllerBusy(null), isFalse);
    final c = controllerWith(FakeApi(), (_) {});
    expect(callControllerBusy(c), isFalse);
    c.beginStart('conv1', CallMedia.audio, 'Bob');
    expect(callControllerBusy(c), isFalse, reason: 'màn xem trước chưa có âm thanh');
    await c.confirmPreview(c.prefs);
    expect(callControllerBusy(c), isTrue);
    c.dispose();
  });
}
