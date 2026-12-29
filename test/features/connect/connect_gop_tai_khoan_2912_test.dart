import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/call/domain/call_push_logic.dart';
import 'package:power_quality_analysis/features/connect/data/api/connect_http.dart';
import 'package:power_quality_analysis/features/connect/data/mock/mock_connect_partner.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_partner.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_partner_merge.dart';
import 'package:power_quality_analysis/features/connect/presentation/chat_list/connect_customer_tools.dart';
import 'package:power_quality_analysis/features/connect/presentation/partner/connect_partner_merge.dart';

import 'connect_test_support.dart';

Map<String, dynamic> _preview(String status, {List<Map<String, Object>> conflicts = const []}) => {
  'status': status,
  'phoneMasked': '090••••567',
  'displayName': 'Lan Nguyễn',
  'companies': [
    {'tenantCode': 'cty-b', 'tenantName': 'Công ty B', 'ownCompany': false},
    {'tenantCode': 'cty-a', 'tenantName': 'Công ty A', 'ownCompany': true},
  ],
  'conflicts': conflicts,
};

/// Máy chủ giả của hai route gộp: ghi lời gọi, trả theo [replies] (giá trị là lỗi thì ném).
class _Server {
  final List<({String method, String path, Object? data})> calls = [];
  final Map<String, Object> replies = {};
  ConnectPartnerMergeApi get api => ConnectPartnerMergeApi((method, path, {data}) async {
    calls.add((method: method, path: path, data: data));
    final r = replies[path];
    if (r is ConnectApiException) throw r;
    return r;
  });
}

void main() {
  connectTestSetUpAll();

  group('API gộp tài khoản khách (connect-tai-khoan-erp.md 3.6)', () {
    test('merge-preview / merge: số chuẩn E.164 + mật khẩu do người dùng gõ; đọc trạng thái, doanh nghiệp, trùng', () async {
      final s = _Server()
        ..replies['merge-preview'] = _preview('conflict', conflicts: [{'tenantCode': 'cty-c', 'tenantName': 'Công ty C', 'ownCompany': false}])
        ..replies['merge'] = {'already': false, 'movedTenants': 2, 'companies': _preview('ready')['companies'] as Object};
      final p = await s.api.preview('0901 234 567', 'mk-123');
      expect((s.calls.last.method, s.calls.last.path), ('POST', 'merge-preview'));
      expect(s.calls.last.data, {'phone': '+84901234567', 'password': 'mk-123'});
      expect(p.status, ConnectPartnerMergeStatus.conflict);
      expect(p.conflicts.single.tenantCode, 'cty-c');
      expect(p.companies.where((c) => c.ownCompany).single.tenantCode, 'cty-a');
      final r = await s.api.merge('0901234567', 'mk-123');
      expect(s.calls.last.path, 'merge');
      expect((r.already, r.movedTenants, r.companies.length), (false, 2, 2));
    });

    test('câu lỗi theo mã: 400 merge_login_failed (không phải 401), 409 conflict / linked / unsupported, 429, 503', () {
      expect(connectPartnerMergeError(status: 400, code: 'merge_login_failed'), 'Số điện thoại hoặc mật khẩu không đúng.');
      expect(connectPartnerMergeError(status: 409, code: 'merge_conflict'), contains('không gộp được'));
      expect(connectPartnerMergeError(status: 409, code: 'merge_linked'), contains('tài khoản ERP khác'));
      expect(connectPartnerMergeError(status: 409, code: 'merge_unsupported'), contains('không gộp tự động'));
      expect(connectPartnerMergeError(status: 429), contains('quá nhiều lần'));
      expect(connectPartnerMergeError(status: 503, code: 'partner_not_ready'), contains('chưa sẵn sàng'));
      expect(connectPartnerMergeError(network: true), contains('kết nối'));
    });
  });

  test('cầu nối: route họp online + thiết bị gọi của khách qua được (CONNECT_PARTNER_ROUTES 29/12)', () {
    for (final p in ['meetings', 'meetings/config', 'meetings/0f8b6c1e-1d2a-4c3b-9a8e-7f6d5c4b3a21', 'meetings/0f8b6c1e-1d2a-4c3b-9a8e-7f6d5c4b3a21/cancel', 'me/call-prefs']) {
      expect(connectPartnerRouteAllowed(p), isTrue, reason: p);
    }
    expect(connectPartnerRouteAllowed('meetings/abc/join'), isFalse, reason: 'vào phòng đi realtime-api');
  });

  test('chuông phía khách của doanh nghiệp khác tới phiên NHÂN VIÊN không đổ như cuộc gọi nội bộ', () {
    expect(isPartnerConnectCallPush({'type': 'connect.call.incoming', 'tenantCode': 'cty-b'}, customerSession: false), isTrue);
    expect(isPartnerConnectCallPush({'type': 'connect.call.cancelled'}, customerSession: false), isTrue);
    expect(isPartnerConnectCallPush({'type': 'connect.call.incoming'}, customerSession: true), isFalse, reason: 'app khách vẫn đổ chuông');
    expect(isPartnerConnectCallPush({'type': 'call.incoming'}, customerSession: false), isFalse, reason: 'cuộc gọi nội bộ giữ nguyên');
  });

  testWidgets('menu ⋯ tab Khách hàng: mục "Gộp tài khoản khách" mở màn gộp', (tester) async {
    await setScreen(tester, width: 320, height: 700);
    var opened = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        appBar: AppBar(actions: [ConnectCustomerToolsButton(staffTools: false, onJoin: () async {}, onMerge: () async => opened++)]),
      ),
    ));
    await tester.tap(find.byKey(const Key('customerToolsButton')));
    await tester.pumpAndSettle();
    expect(find.text('Gộp tài khoản khách'), findsOneWidget);
    await tester.tap(find.byKey(const Key('customerTool_merge')));
    await tester.pumpAndSettle();
    expect(opened, 1);
  });

  group('màn Gộp tài khoản khách', () {
    Future<_Server> pump(WidgetTester tester, {double width = 360, double scale = 1.0, MockConnectPartnerRepository? partner}) async {
      await setScreen(tester, width: width, height: 800);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final s = _Server();
      final repo = partner ?? MockConnectPartnerRepository();
      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (ctx) => Scaffold(body: TextButton(key: const Key('go'), onPressed: () => openConnectPartnerMerge(ctx, api: s.api, partner: repo), child: const Text('go'))),
        ),
      ));
      await tester.tap(find.byKey(const Key('go')));
      await tester.pumpAndSettle();
      return s;
    }

    Future<void> fill(WidgetTester tester) async {
      await tester.enterText(find.byKey(const Key('mergePhone')), '0901234567');
      await tester.enterText(find.byKey(const Key('mergePassword')), 'matkhau1');
      await tester.pump();
    }

    for (final width in [320.0, 480.0]) {
      for (final scale in [1.3, 1.6]) {
        testWidgets('Kiểm tra → danh sách doanh nghiệp → Gộp: tải lại doanh nghiệp, đóng màn (rộng $width, chữ x$scale)', (tester) async {
          final partner = MockConnectPartnerRepository()..tenantList = [const ConnectPartnerTenant(tenantCode: 'cty-b', tenantName: 'Công ty B', customerId: 'cu-1')];
          final s = await pump(tester, width: width, scale: scale, partner: partner);
          s.replies['merge-preview'] = _preview('ready');
          s.replies['merge'] = {'already': false, 'movedTenants': 1, 'companies': _preview('ready')['companies'] as Object};
          expect(tester.widget<FilledButton>(find.byKey(const Key('mergeCheck'))).onPressed, isNull, reason: 'chưa gõ số + mật khẩu');
          await fill(tester);
          await tester.tap(find.byKey(const Key('mergeCheck')));
          await tester.pump();
          await tester.pump();
          expect(find.text('Công ty B'), findsOneWidget);
          expect(find.text('Công ty bạn'), findsOneWidget);
          expect(find.byKey(const Key('mergeStatus')), findsNothing);
          await tester.ensureVisible(find.byKey(const Key('mergeConfirm')));
          await tester.tap(find.byKey(const Key('mergeConfirm')));
          await tester.pumpAndSettle();
          expect(s.calls.map((c) => c.path), ['merge-preview', 'merge']);
          expect(partner.calls, contains('tenants'), reason: 'tải lại doanh nghiệp mình là khách');
          expect(find.byType(ConnectPartnerMergeScreen), findsNothing, reason: 'xong thì đóng màn');
          expect(tester.takeException(), isNull);
        });
      }
    }

    testWidgets('sai số / mật khẩu: 400 merge_login_failed báo chung, không đăng xuất ERP', (tester) async {
      final s = await pump(tester);
      s.replies['merge-preview'] = const ConnectApiException(status: 400, code: 'merge_login_failed', message: 'Số điện thoại hoặc mật khẩu không đúng.');
      await fill(tester);
      await tester.tap(find.byKey(const Key('mergeCheck')));
      await tester.pump();
      await tester.pump();
      expect(find.text('Số điện thoại hoặc mật khẩu không đúng.'), findsOneWidget);
      expect(find.byKey(const Key('mergeConfirm')), findsNothing);
    });

    testWidgets('trùng doanh nghiệp: xem trước báo không gộp được, không có nút Gộp; 409 merge_conflict khi gộp hiện danh sách trùng', (tester) async {
      final s = await pump(tester);
      s.replies['merge-preview'] = _preview('conflict', conflicts: [{'tenantCode': 'cty-c', 'tenantName': 'Công ty C', 'ownCompany': false}]);
      await fill(tester);
      await tester.tap(find.byKey(const Key('mergeCheck')));
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const Key('mergeStatus')), findsOneWidget);
      expect(find.byKey(const Key('mergeCompany_cty-c_conflict')), findsOneWidget);
      expect(find.byKey(const Key('mergeConfirm')), findsNothing);
    });

    testWidgets('409 merge_linked khi gộp: báo rõ, vẫn ở màn', (tester) async {
      final s = await pump(tester);
      s.replies['merge-preview'] = _preview('ready');
      s.replies['merge'] = const ConnectApiException(status: 409, code: 'merge_linked', body: {'code': 'merge_linked'});
      await fill(tester);
      await tester.tap(find.byKey(const Key('mergeCheck')));
      await tester.pump();
      await tester.pump();
      await tester.tap(find.byKey(const Key('mergeConfirm')));
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const Key('mergeError')), findsOneWidget);
      expect(find.textContaining('tài khoản ERP khác'), findsOneWidget);
      expect(find.byType(ConnectPartnerMergeScreen), findsOneWidget);
    });
  });
}
