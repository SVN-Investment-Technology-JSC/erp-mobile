import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/core/i18n/app_i18n.dart';
import 'package:power_quality_analysis/features/auth/data/services/password_recovery_api.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'recovery_test_support.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await AppI18n.instance.init();
    await AppI18n.instance.setLocale(const Locale('vi'));
  });
  setUp(() => PasswordRecoveryApi.forgotUnsupported = false);

  group('email cá nhân (đã đăng nhập) — đúng đường và thân theo hợp đồng', () {
    test('GET → PUT {email} → verify {requestId, code} → resend {requestId} → DELETE', () async {
      final server = FakeRecoveryServer();
      final api = fakeRecoveryApi(server);
      const base = '/api/platform/v1/me/recovery-email';

      final empty = await api.getRecoveryEmail();
      expect(empty.isEmpty, isTrue);
      expect(empty.verified, isFalse);

      final ticket = await api.setRecoveryEmail('  an.nguyen@gmail.com ');
      expect(server.callsTo('PUT', base).single.body, {'email': 'an.nguyen@gmail.com'});
      expect(ticket.requestId, 'req-1');
      expect(ticket.maskedEmail, 'a***@gmail.com');
      expect(ticket.resendAfterSeconds, 60);
      expect(ticket.expiresInSeconds, 600);

      final pending = await api.getRecoveryEmail();
      expect(pending.email, isNull);
      expect(pending.pendingEmail, 'an.nguyen@gmail.com');
      expect(pending.pendingOther, 'an.nguyen@gmail.com');
      // Mã còn hạn: mở lại màn nhập tiếp được.
      expect(pending.pendingTicket?.requestId, 'req-1');
      expect(pending.pendingTicket?.resendAfterSeconds, 60);

      final again = await api.resendRecoveryEmail(ticket.requestId);
      expect(server.callsTo('POST', '$base/resend').single.body, {'requestId': 'req-1'});
      expect(again.requestId, 'req-2');

      final verified = await api.verifyRecoveryEmail(requestId: again.requestId, code: '123456');
      expect(server.callsTo('POST', '$base/verify').single.body, {'requestId': 'req-2', 'code': '123456'});
      expect(verified.email, 'an.nguyen@gmail.com');
      expect(verified.verified, isTrue);
      expect(verified.verifiedAt, DateTime.utc(2026, 12, 24, 8));

      await api.removeRecoveryEmail();
      expect(server.callsTo('DELETE', base), hasLength(1));
      expect((await api.getRecoveryEmail()).isEmpty, isTrue);
    });

    test('mã sai: hiện nguyên câu tiếng Việt của máy chủ', () async {
      final server = FakeRecoveryServer();
      final api = fakeRecoveryApi(server);
      final ticket = await api.setRecoveryEmail('an@gmail.com');
      await expectLater(
        api.verifyRecoveryEmail(requestId: ticket.requestId, code: '000000'),
        throwsA(isA<RecoveryApiException>()
            .having((e) => e.kind, 'kind', RecoveryErrorKind.server)
            .having((e) => e.message, 'message', 'Mã không đúng hoặc đã hết hạn.')),
      );
    });

    test('máy chủ cũ (404 "Cannot GET ...") → unsupported, không phải lỗi', () async {
      final server = FakeRecoveryServer()..makeLegacy();
      final api = fakeRecoveryApi(server);
      await expectLater(
        api.getRecoveryEmail(),
        throwsA(isA<RecoveryApiException>().having((e) => e.kind, 'kind', RecoveryErrorKind.unsupported)),
      );
      // Cổng trả trang HTML 200 thay vì JSON: cũng coi như chưa có.
      server.routes['GET ${PasswordRecoveryApi.recoveryEmailPath}'] = (_) => (200, '<!doctype html><html></html>');
      await expectLater(
        api.getRecoveryEmail(),
        throwsA(isA<RecoveryApiException>().having((e) => e.kind, 'kind', RecoveryErrorKind.unsupported)),
      );
    });

    test('409 MAIL_NOT_CONFIGURED → notConfigured, câu gọn', () async {
      final server = FakeRecoveryServer()..makeMailNotConfigured();
      final api = fakeRecoveryApi(server);
      await expectLater(
        api.setRecoveryEmail('an@gmail.com'),
        throwsA(isA<RecoveryApiException>()
            .having((e) => e.kind, 'kind', RecoveryErrorKind.notConfigured)
            .having((e) => e.message, 'message', 'Hệ thống chưa cấu hình email')),
      );
    });
  });

  group('quên mật khẩu (công khai)', () {
    test('thân forgot dùng đúng trường đăng nhập nhân viên: email', () async {
      // Máy chủ chốt: chỉ trường `email` như POST /api/auth/v1/login (tenant suy từ email).
      expect(PasswordRecoveryApi.forgotBody(' an@savina.com.vn '), {'email': 'an@savina.com.vn'});
    });

    test('forgot → resend → verify; maskedEmail null vẫn có requestId', () async {
      final server = FakeRecoveryServer()..forgotMasked = null;
      final api = fakeRecoveryApi(server);
      const base = '/api/auth/v1/password/forgot';
      final ticket = await api.startForgot('an@demo.com');
      expect(server.callsTo('POST', base).single.body, {'email': 'an@demo.com'});
      expect(ticket.maskedEmail, isNull);
      final next = await api.resendForgot(ticket.requestId);
      expect(server.callsTo('POST', '$base/resend').single.body, {'requestId': ticket.requestId});
      await api.verifyForgot(requestId: next.requestId, code: '123456');
      expect(server.callsTo('POST', '$base/verify').single.body, {'requestId': next.requestId, 'code': '123456'});
    });

    test('404 → unsupported và nhớ cờ forgotUnsupported (màn đăng nhập ẩn lối)', () async {
      final server = FakeRecoveryServer()..makeLegacy();
      final api = fakeRecoveryApi(server);
      expect(PasswordRecoveryApi.forgotUnsupported, isFalse);
      await expectLater(
        api.startForgot('an@demo.com'),
        throwsA(isA<RecoveryApiException>().having((e) => e.kind, 'kind', RecoveryErrorKind.unsupported)),
      );
      expect(PasswordRecoveryApi.forgotUnsupported, isTrue);
    });

    test('429 không có câu: dùng câu mặc định; có câu: giữ nguyên', () async {
      final server = FakeRecoveryServer();
      final api = fakeRecoveryApi(server);
      server.routes['POST ${PasswordRecoveryApi.forgotPath}'] = (_) => (429, {'statusCode': 429});
      await expectLater(
        api.startForgot('an@demo.com'),
        throwsA(isA<RecoveryApiException>()
            .having((e) => e.kind, 'kind', RecoveryErrorKind.rateLimited)
            .having((e) => e.message, 'message', 'auth.recovery.error.rate'.tr())),
      );
      server.routes['POST ${PasswordRecoveryApi.forgotPath}'] = (_) => (429, {'message': 'Thử lại sau 10 phút.'});
      await expectLater(
        api.startForgot('an@demo.com'),
        throwsA(isA<RecoveryApiException>().having((e) => e.message, 'message', 'Thử lại sau 10 phút.')),
      );
    });

    test('không kết nối được → network', () {
      final e = RecoveryApiException.fromDio(
        DioException(requestOptions: RequestOptions(path: '/x'), type: DioExceptionType.connectionError),
      );
      expect(e.kind, RecoveryErrorKind.network);
      expect(e.message, 'auth.recovery.error.network'.tr());
    });
  });
}
