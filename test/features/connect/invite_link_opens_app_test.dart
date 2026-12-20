import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/app_root.dart';
import 'package:power_quality_analysis/features/auth/presentation/screens/login_screen.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_links.dart';
import 'package:power_quality_analysis/features/connect/presentation/auth/login_choice_screen.dart';

void main() {
  test('máy đã có app: khách bấm link mời thì vào lối khách, không phải màn đăng nhập nhân viên', () {
    expect(loggedOutScreenFor(null), isA<LoginScreen>());
    const invite = ConnectLink(tenantCode: 'savinajsc', inviteCode: 'abcDEF123456789012345');
    expect(loggedOutScreenFor(invite), isA<LoginChoiceScreen>());
  });
}
