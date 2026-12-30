import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Chặn quay lại `Timer.periodic` trần: mọi hẹn giờ lặp phải dùng `PollingController` (tự dừng khi app ở nền).
/// Các ngoại lệ dưới đây đã được rà soát: chỉ chạy trong thao tác ngắn có chủ đích hoặc là hạ tầng cuộc gọi.
void main() {
  const allowed = <String, String>{
    'lib/core/lifecycle/polling_controller.dart': 'chính tiện ích (chỉ nhắc trong chú thích)',
    'lib/features/call/domain/call_controller.dart': 'heartbeat cuộc gọi: phải chạy cả khi ở nền, dừng khi rời phòng',
    'lib/features/call/presentation/call_ringer.dart': 'rung dự phòng khi đổ chuông, có chốt an toàn 95 giây',
    'lib/features/call/data/livekit_call_room.dart':
        'đo gói tiếng đầu tiên 300 ms/lần trong cuộc gọi (phải chạy cả khi ở nền), tự dừng khi có tiếng, sau 60 giây hoặc khi rời phòng',
    'lib/features/workspace/presentation/widgets/components/workspace_project_kanban_view.dart':
        'tự cuộn khi kéo thả thẻ (chỉ lúc đang kéo)',
    'lib/features/analysis/presentation/providers/analysis_provider.dart': 'thanh tiến trình trong lúc phân tích (ngắn)',
    'lib/features/chat/data/services/live_location_service.dart':
        'gửi vị trí 15 giây/lần chỉ trong lúc người dùng đang chia sẻ trực tiếp (có hạn 15/60/480 phút, tự dừng khi hết hạn)',
  };

  test('không còn Timer.periodic ngoài danh sách cho phép', () {
    final offenders = <String>[];
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>()) {
      if (!f.path.endsWith('.dart')) continue;
      final rel = f.path.replaceAll('\\', '/');
      if (allowed.containsKey(rel)) continue;
      if (f.readAsStringSync().contains('Timer.periodic(')) offenders.add(rel);
    }
    expect(offenders, isEmpty, reason: 'Dùng PollingController (lib/core/lifecycle/polling_controller.dart) thay cho Timer.periodic.');
  });
}
