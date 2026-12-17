import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/core/config/app_environment.dart';
import 'package:power_quality_analysis/core/security/tls_policy.dart';

void main() {
  tearDown(() => TlsPolicy.debugAllowSelfSignedOverride = null);

  test('production: không bao giờ chấp nhận chứng chỉ không hợp lệ', () {
    TlsPolicy.debugAllowSelfSignedOverride = () => false;
    expect(TlsPolicy.acceptBadCertificate('dev.local'), isFalse);
    expect(TlsPolicy.acceptBadCertificate('erp.svndts.com'), isFalse);
  });

  test('dev/staging: chấp nhận máy tự ký nhưng không bao giờ cho host production', () {
    TlsPolicy.debugAllowSelfSignedOverride = () => true;
    expect(TlsPolicy.acceptBadCertificate('192.168.1.10'), isTrue);
    expect(TlsPolicy.acceptBadCertificate('staging.local'), isTrue);
    expect(TlsPolicy.acceptBadCertificate('erp.svndts.com'), isFalse);
    expect(TlsPolicy.acceptBadCertificate('CONNECT.svndts.com'), isFalse);
  });

  test('mặc định theo AppEnvironment (test chạy ở chế độ debug => không phải production)', () {
    expect(TlsPolicy.allowSelfSigned, !AppEnvironment.isProduction);
  });

  test('cổng khách mặc định connect.svndts.com', () {
    expect(AppEnvironment.connectBaseUrl, 'https://connect.svndts.com');
    expect(AppEnvironment.connectHost, 'connect.svndts.com');
  });
}
