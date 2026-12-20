import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/core/config/app_environment.dart';

void main() {
  test('phía nhân viên của Connect bật sẵn (không phụ thuộc cờ lối đăng nhập khách ở bản phát hành)', () {
    expect(AppEnvironment.connectStaffEnabled, isTrue);
  });
}
