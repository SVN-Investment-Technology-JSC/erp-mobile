import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/core/config/app_environment.dart';

void main() {
  test('phía nhân viên của Connect bật sẵn (không phụ thuộc cờ lối đăng nhập khách ở bản phát hành)', () {
    expect(AppEnvironment.connectStaffEnabled, isTrue);
  });

  test('quyền phía nhân viên (mời khách, khách trong danh sách chat) không bị chặn bởi cờ lối đăng nhập khách', () {
    // Bản phát hành tắt connectEnabled: dùng nhầm cờ này ở đây làm nút Mời khách biến mất (lỗi bản 1.4.4+39).
    final src = File('lib/features/connect/data/connect_inbox_access.dart').readAsStringSync();
    expect(src.contains('AppEnvironment.connectEnabled'), isFalse);
  });
}
