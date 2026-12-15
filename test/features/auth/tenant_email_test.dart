import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/auth/domain/tenant_email.dart';

void main() {
  group('parseTenantEmail', () {
    test('nhận mọi đuôi tên miền, slug là nhãn sau @', () {
      expect(parseTenantEmail('a@posotec.com')?.slug, 'posotec');
      expect(parseTenantEmail('A@Posotec.VN')?.suffix, 'vn');
      expect(parseTenantEmail('a@posotec.com.vn')?.suffix, 'com.vn');
    });

    test('từ chối email sai định dạng hoặc tài khoản đã khoá', () {
      for (final email in ['a', 'a@posotec', 'a@sub.posotec.com', 'a@inactive.invalid', 'a@posotec_.com', '@posotec.com']) {
        expect(parseTenantEmail(email), isNull, reason: email);
      }
    });
  });

  test('resolveTenantSlug lấy từ email người đăng nhập, không có thì slug phiên', () {
    expect(resolveTenantSlug('SVN', 'x@savinajsc.com.vn'), 'savinajsc');
    expect(resolveTenantSlug('Posotec', null), 'posotec');
    expect(resolveTenantSlug('SVN!', 'x'), isNull);
  });

  test('dominantTenantEmailSuffix gợi ý đuôi dùng nhiều nhất', () {
    expect(dominantTenantEmailSuffix(['a@posotec.vn', 'b@posotec.vn', 'c@posotec.com', 'd@inactive.invalid'], 'posotec'), 'vn');
    expect(dominantTenantEmailSuffix(['d@inactive.invalid'], 'posotec'), 'com');
  });
}
