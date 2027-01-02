import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/chat/presentation/screens/chat_thread_screen.dart';
import 'package:power_quality_analysis/features/connect/data/api/connect_account_api.dart';
import 'package:power_quality_analysis/features/connect/data/connect_services.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_models.dart';
import 'package:power_quality_analysis/features/connect/presentation/customer/cx_theme.dart';
import 'package:power_quality_analysis/features/connect/presentation/auth/connect_qr_scanner.dart';
import 'package:power_quality_analysis/features/connect/presentation/auth/customer_entry_screen.dart';
import 'package:power_quality_analysis/features/connect/presentation/auth/customer_login_screen.dart';
import 'package:power_quality_analysis/features/connect/presentation/auth/device_login_screen.dart';
import 'package:power_quality_analysis/features/connect/presentation/auth/invite_start_screen.dart';
import 'package:power_quality_analysis/features/connect/presentation/shell/connect_device_approval.dart';
import 'package:power_quality_analysis/features/connect/presentation/shell/customer_shell.dart';

import 'connect_test_support.dart';

void main() {
  connectTestSetUpAll();
  tearDown(() => ConnectScanners.scanner = const PasteConnectQrScanner());

  testWidgets('link mời: xác nhận số -> đặt mật khẩu (2 lần) + thoả thuận -> mới vào chat; KHÔNG còn "vào nhanh"; link cá nhân dùng một lần, link chung dùng lại', (tester) async {
    final backend = await setUpConnectEnv();
    await setScreen(tester, width: 360, height: 800);
    final auth = TestAuth();
    await tester.pumpWidget(wrapApp(auth: auth, home: const InviteStartScreen(tenantCode: 'demo', inviteCode: 'KH-ANH')));
    await settle(tester);

    expect(find.byKey(const Key('inviteTenantName')), findsOneWidget);
    expect(find.text('Công ty Demo mời bạn tham gia kênh làm việc'), findsOneWidget, reason: 'màn 1: tên đã có "Công ty" thì không lặp');
    expect(find.text('Người mời: Nguyễn Văn An · Phòng Kinh doanh'), findsOneWidget);
    await tester.tap(find.byKey(const Key('inviteContinue')));
    await settle(tester);
    expect(find.byKey(const Key('invitePhoneStep')), findsOneWidget, reason: 'bước đầu là xác nhận số điện thoại');
    expect(find.byKey(const Key('inviteGuestLink')), findsNothing, reason: 'đã bỏ "Vào nhanh không cần tài khoản"');
    expect(find.byKey(const Key('inviteStart')), findsNothing);
    expect(find.byKey(const Key('regSubmit')), findsNothing, reason: 'chưa xác nhận số thì chưa có bước mật khẩu');

    // Số chưa có tài khoản → bước đặt mật khẩu; chưa đặt xong thì KHÔNG vào chat.
    await tester.enterText(find.descendant(of: find.byKey(const Key('invitePhone')), matching: find.byType(TextField), matchRoot: true), '0901234567');
    await tester.tap(find.byKey(const Key('invitePhoneSubmit')));
    await settle(tester);
    expect(find.byKey(const Key('inviteVerify')), findsOneWidget);
    expect(find.byKey(const Key('regName')), findsNothing, reason: 'tên điền sẵn từ lời mời');
    await tester.ensureVisible(find.byKey(const Key('regSubmit')));
    await tester.tap(find.byKey(const Key('regSubmit')));
    await settle(tester);
    expect(find.byKey(const Key('inviteError')), findsOneWidget, reason: 'phải đặt mật khẩu trước');
    expect(auth.isCustomerSession, isFalse);
    expect(find.byType(ChatThreadScreen), findsNothing);

    await tester.enterText(find.descendant(of: find.byKey(const Key('regPassword')), matching: find.byType(TextField), matchRoot: true), 'matkhau123');
    await tester.enterText(find.descendant(of: find.byKey(const Key('regConfirm')), matching: find.byType(TextField), matchRoot: true), 'matkhau123');
    await tester.ensureVisible(find.byKey(const Key('accountTerms')));
    await tester.tap(find.byKey(const Key('accountTerms')));
    await settle(tester);
    await tester.tap(find.byKey(const Key('regSubmit')));
    await settle(tester);
    expect(find.byKey(const Key('inviteError')), findsOneWidget, reason: 'tài khoản mới phải có email khôi phục');
    await tester.enterText(find.descendant(of: find.byKey(const Key('regEmail')), matching: find.byType(TextField), matchRoot: true), 'khach@example.com');
    await tester.tap(find.byKey(const Key('regSubmit')));
    await settle(tester, frames: 10);
    expect(find.byKey(const Key('inviteEmailStep')), findsOneWidget, reason: 'tạo tài khoản xong: xác nhận email bằng mã');
    expect(find.byType(CustomerShell, skipOffstage: false), findsNothing, reason: 'chưa xác nhận email thì chưa vào chat');
    await completeRecoveryEmail(tester);
    expect(find.byType(CustomerShell, skipOffstage: false), findsOneWidget);
    expect(find.byType(ChatThreadScreen), findsOneWidget, reason: 'xong hết mới vào thẳng cuộc trò chuyện');
    expect(find.text('Nguyễn Văn An'), findsWidgets, reason: 'đầu khung chat là tên nhân viên');
    expect(auth.isCustomerSession, isTrue);
    expect(auth.customerSession!.tenantCode, 'demo');
    expect(auth.customerAccount, isNotNull, reason: 'phiên tài khoản được lưu để lần sau tự đăng nhập');
    expect(backend.calls.where((c) => c.contains('Otp') || c.contains('Verify')), isEmpty, reason: 'OTP đang tắt: không có bước mã');

    // Dùng lại link cá nhân đã dùng (máy khác, số khác): lỗi chung, không có thẻ mới.
    final auth2 = TestAuth();
    await tester.pumpWidget(wrapApp(auth: auth2, home: const InviteStartScreen(tenantCode: 'demo', inviteCode: 'KH-ANH')));
    await settle(tester);
    await enterInviteAsNewAccount(tester, phone: '0911222333');
    expect(find.byKey(const Key('inviteError')), findsOneWidget);
    expect(auth2.isCustomerSession, isFalse);

    // Link chung của doanh nghiệp: tự gõ tên, dùng được nhiều lần (mỗi người một tài khoản).
    for (var i = 0; i < 2; i++) {
      final a = TestAuth();
      await tester.pumpWidget(wrapApp(auth: a, home: const InviteStartScreen(tenantCode: 'demo', inviteCode: 'ORG1')));
      await settle(tester);
      await enterInviteAsNewAccount(tester, name: 'Khách $i');
      expect(a.isCustomerSession, isTrue);
      expect(a.customerAccount, isNotNull);
    }
  });

  testWidgets('link mời, số ĐÃ có tài khoản: nhập mật khẩu (sai -> lỗi chung) -> vào chat; lần sau mở link là vào thẳng không hỏi gì', (tester) async {
    await setUpConnectEnv();
    await setScreen(tester, width: 360, height: 800);
    final api = ConnectAccountApis.current as MockConnectAccountApi;
    api.createAccount(phone: '0901234567', password: 'matkhau123', displayName: 'Anh Khách').companies.add('abc');
    final auth = TestAuth();
    await tester.pumpWidget(wrapApp(auth: auth, home: const InviteStartScreen(tenantCode: 'demo', inviteCode: 'ORG1')));
    await settle(tester);
    await openPasswordStep(tester, phone: '0901234567');
    expect(find.byKey(const Key('inviteLogin')), findsOneWidget);
    expect(find.byKey(const Key('regConfirm')), findsNothing, reason: 'số có tài khoản: chỉ nhập mật khẩu');
    await tester.enterText(find.descendant(of: find.byKey(const Key('linkPassword')), matching: find.byType(TextField), matchRoot: true), 'sai-mat-khau');
    await tester.tap(find.byKey(const Key('linkSubmit')));
    await settle(tester);
    expect(find.text('Số điện thoại hoặc mật khẩu không đúng.'), findsOneWidget);
    expect(auth.isCustomerSession, isFalse);
    await tester.tap(find.byKey(const Key('inviteForgot')));
    await settle(tester);
    expect(find.byKey(const Key('customerForgot')), findsOneWidget, reason: 'link chung: quên mật khẩu bằng số + email đã xác nhận');
    Navigator.of(tester.element(find.byKey(const Key('customerForgot')))).pop();
    await settle(tester, frames: 12);
    await tester.enterText(find.descendant(of: find.byKey(const Key('linkPassword')), matching: find.byType(TextField), matchRoot: true), 'matkhau123');
    await tester.tap(find.byKey(const Key('linkSubmit')));
    await settle(tester, frames: 14);
    expect(api.calls, contains('inviteLogin'));
    expect(auth.customerSession!.tenantCode, 'demo');
    expect(auth.customerAccount, isNotNull);

    // Lần sau mở link (máy đã nhớ đăng nhập): áp lời mời và vào thẳng, không qua bước số/mật khẩu.
    api.calls.clear();
    await tester.pumpWidget(wrapApp(auth: auth, home: const InviteStartScreen(tenantCode: 'demo', inviteCode: 'ORG1')));
    await settle(tester, frames: 14);
    expect(api.calls, contains('link'));
    expect(api.calls, isNot(contains('invitePhone')));
    expect(find.byType(ChatThreadScreen), findsOneWidget);
  });

  testWidgets('link cá nhân gắn sẵn số: điền sẵn dạng che, không đổi được; "Quên mật khẩu" bằng link vào lại -> đặt mật khẩu mới -> vào chat', (tester) async {
    final backend = await setUpConnectEnv();
    await setScreen(tester, width: 360, height: 800);
    final api = ConnectAccountApis.current as MockConnectAccountApi;
    final acct = api.createAccount(phone: '0901234567', password: 'matkhau-cu-1', displayName: 'Anh Khách');
    backend.invitePhones['ORG1'] = '+84901234567';
    api.resetInvites['ORG1'] = acct.id;
    final auth = TestAuth();
    await tester.pumpWidget(wrapApp(auth: auth, home: const InviteStartScreen(tenantCode: 'demo', inviteCode: 'ORG1')));
    await settle(tester);
    await tester.tap(find.byKey(const Key('inviteContinue')));
    await settle(tester);
    expect(find.byKey(const Key('invitePhone')), findsNothing, reason: 'không cho gõ số khác');
    final fixed = tester.widget<TextField>(find.byKey(const Key('invitePhoneFixed')));
    expect(fixed.readOnly, isTrue);
    expect(fixed.controller!.text, '0901***567');
    await tester.tap(find.byKey(const Key('invitePhoneSubmit')));
    await settle(tester);
    expect(find.byKey(const Key('inviteChangePhone')), findsNothing);
    await tester.tap(find.byKey(const Key('inviteForgot')));
    await settle(tester);
    expect(find.byKey(const Key('inviteReset')), findsOneWidget);
    await tester.enterText(find.descendant(of: find.byKey(const Key('resetPassword')), matching: find.byType(TextField), matchRoot: true), 'matkhau-moi-1');
    await tester.enterText(find.descendant(of: find.byKey(const Key('resetConfirm')), matching: find.byType(TextField), matchRoot: true), 'matkhau-moi-1');
    await tester.tap(find.byKey(const Key('resetSubmit')));
    await settle(tester, frames: 14);
    expect(acct.password, 'matkhau-moi-1');
    expect(auth.customerSession!.tenantCode, 'demo');
    expect(find.byType(ChatThreadScreen), findsOneWidget);
  });

  testWidgets('link mời sai/hết hạn: một thông báo chung', (tester) async {
    await setUpConnectEnv();
    await setScreen(tester, width: 360);
    await tester.pumpWidget(wrapApp(auth: TestAuth(), home: const InviteStartScreen(tenantCode: 'khong-co', inviteCode: 'x')));
    await settle(tester);
    expect(find.byKey(const Key('inviteInvalid')), findsOneWidget);
    expect(find.byKey(const Key('inviteContinue')), findsNothing);
  });

  testWidgets('màn vào khi không có link: quét/dán link mời, QR từ thiết bị khác; nút OTP bằng số đã ẩn (khách đăng nhập ở màn chung)', (tester) async {
    final backend = await setUpConnectEnv();
    await setScreen(tester, width: 360);
    backend.verificationAvailable = false;
    await tester.pumpWidget(wrapApp(auth: TestAuth(), home: const CustomerEntryScreen()));
    await settle(tester);
    expect(find.byKey(const Key('entryScan')), findsOneWidget);
    expect(find.byKey(const Key('entryDevice')), findsOneWidget);
    expect(find.byKey(const Key('entryPhone')), findsNothing, reason: 'OA chưa cấu hình thì ẩn');
    expect(find.textContaining('mail'), findsNothing, reason: 'không có kênh email');

    expect(find.byKey(const Key('fakeCamera')), findsOneWidget, reason: 'camera quét ngay trên màn');
    expect(tester.widget<FilledButton>(find.byKey(const Key('entryContinue'))).onPressed, isNull, reason: 'chưa có link thì chưa Tiếp tục');

    // Quét được mã không phải link mời.
    fakeCameraScan!('xin-chao');
    await settle(tester);
    expect(find.byKey(const Key('entryError')), findsOneWidget);

    // Dán link sai rồi Tiếp tục.
    await tester.enterText(find.byKey(const Key('entryLink')), 'https://vi.wikipedia.org');
    await tester.pump();
    await tester.tap(find.byKey(const Key('entryContinue')));
    await settle(tester);
    expect(find.byKey(const Key('entryError')), findsOneWidget);

    // Quét đúng -> màn bắt đầu của đúng doanh nghiệp.
    fakeCameraScan!('https://connect.svndts.com/abc/moi/ABC-1');
    await settle(tester);
    expect(find.byType(InviteStartScreen), findsOneWidget);
    expect(find.text('Người mời: Nguyễn Văn An · Phòng Kinh doanh'), findsOneWidget);
    expect(connectLinkFromScan('abc ABC-1')?.inviteCode, 'ABC-1', reason: 'cũng nhận "mã-dn mã-mời" gõ tay');

    // OA đã cấu hình: nút OTP vẫn ẩn (không thành lối đăng nhập thứ hai); mã giữ lại, bật bằng cờ.
    backend.verificationAvailable = true;
    await tester.pumpWidget(wrapApp(auth: TestAuth(), home: const CustomerEntryScreen()));
    await settle(tester);
    expect(find.byKey(const Key('entryPhone')), findsNothing);
    CustomerEntryScreen.phoneOtpEntry = true;
    addTearDown(() => CustomerEntryScreen.phoneOtpEntry = false);
    await tester.pumpWidget(wrapApp(auth: TestAuth(), home: const CustomerEntryScreen()));
    await settle(tester);
    expect(find.byKey(const Key('entryPhone')), findsOneWidget);
  });

  testWidgets('đăng nhập thiết bị mới bằng QR: máy mới hiện QR + mã, máy cũ duyệt, máy mới nhận thẻ và vào vỏ khách', (tester) async {
    final backend = await setUpConnectEnv();
    await setScreen(tester, width: 360, height: 900);
    final newAuth = TestAuth();
    await tester.pumpWidget(wrapApp(auth: newAuth, home: const DeviceLoginScreen(pollInterval: Duration(milliseconds: 200), deviceName: 'Máy mới')));
    await settle(tester);
    expect(find.byKey(const Key('deviceQr')), findsOneWidget);
    final code = tester.widget<SelectableText>(find.byKey(const Key('deviceCode'))).data!;

    // Máy cũ (có ví hai doanh nghiệp) xem trước rồi duyệt bằng giao diện thật.
    final oldAuth = TestAuth();
    await oldAuth.addWalletSession(kTestSession);
    await oldAuth.addWalletSession(kTestSessionAbc, activate: false);
    await tester.pumpWidget(wrapApp(
      auth: oldAuth,
      home: Builder(builder: (ctx) => Scaffold(body: TextButton(key: const Key('go'), onPressed: () => approveDeviceLogin(ctx, oldAuth, code), child: const Text('go')))),
    ));
    await tester.tap(find.byKey(const Key('go')));
    await settle(tester);
    expect(find.byKey(const Key('approveDeviceName')), findsOneWidget, reason: 'hiện TÊN thiết bị mới để khách xác nhận');
    expect(find.text('203.0.113.x'), findsOneWidget, reason: 'địa chỉ đã che');
    // Chưa gõ mã: không duyệt được; gõ SAI mã cũng không; không tự điền từ link/QR.
    expect(tester.widget<TextField>(find.byKey(const Key('deviceCodeInput'))).controller!.text, isEmpty);
    expect(tester.widget<TextButton>(find.byKey(const Key('deviceApprove'))).onPressed, isNull);
    await tester.enterText(find.byKey(const Key('deviceCodeInput')), 'SAIMA123');
    await tester.pump();
    expect(tester.widget<TextButton>(find.byKey(const Key('deviceApprove'))).onPressed, isNull);
    await tester.enterText(find.byKey(const Key('deviceCodeInput')), code.toLowerCase());
    await tester.pump();
    await tester.tap(find.byKey(const Key('deviceApprove')));
    await settle(tester);
    expect(backend.deviceRequests.values.single.state, ConnectDeviceLoginState.approved);

    // Máy mới nhận được thẻ.
    await tester.pumpWidget(wrapApp(auth: newAuth, home: const DeviceLoginScreen(pollInterval: Duration(milliseconds: 200), deviceName: 'Máy mới')));
    await settle(tester);
    // Màn mới tạo yêu cầu khác: duyệt yêu cầu mới bằng repository rồi chờ poll.
    await ConnectServices.instance.auth.answerDeviceLogin(kTestSession, backend.deviceRequests.values.last.code, approve: true);
    await tester.pump(const Duration(milliseconds: 500));
    await settle(tester);
    expect(newAuth.customerWallet.map((s) => s.tenantCode).toSet(), {'demo'}, reason: 'máy mới nhận thẻ của đúng doanh nghiệp đã duyệt');
    expect(find.byType(CustomerShell), findsOneWidget);
  });

  testWidgets('máy cũ từ chối thì máy mới báo bị từ chối', (tester) async {
    final backend = await setUpConnectEnv();
    await setScreen(tester, width: 360, height: 900);
    final newAuth = TestAuth();
    await tester.pumpWidget(wrapApp(auth: newAuth, home: const DeviceLoginScreen(pollInterval: Duration(milliseconds: 200), deviceName: 'Máy mới')));
    await settle(tester);
    await ConnectServices.instance.auth.answerDeviceLogin(kTestSession, backend.deviceRequests.values.single.code, approve: false);
    await tester.pump(const Duration(milliseconds: 500));
    await settle(tester);
    expect(find.byKey(const Key('deviceDenied')), findsOneWidget);
    expect(newAuth.isCustomerSession, isFalse);
  });

  testWidgets('đăng nhập bằng số: số sai -> lỗi chung; OTP sai -> lỗi chung; đúng -> gom doanh nghiệp; "Dán mã" chỉ đọc clipboard khi bấm', (tester) async {
    final backend = await setUpConnectEnv();
    await setScreen(tester, width: 360, height: 900);
    var clipboardReads = 0;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.getData') {
        clipboardReads++;
        return <String, dynamic>{'text': 'Mã Zalo của bạn là 123456, đừng chia sẻ'};
      }
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));

    final auth = TestAuth();
    await tester.pumpWidget(wrapApp(auth: auth, home: const CustomerLoginScreen()));
    await settle(tester);
    await tester.enterText(find.byKey(const Key('phoneField')), 'abc');
    await tester.tap(find.byKey(const Key('phoneNext')));
    await settle(tester);
    expect(find.byKey(const Key('loginError')), findsOneWidget);

    await tester.enterText(find.byKey(const Key('phoneField')), '0901 234 567');
    await tester.tap(find.byKey(const Key('phoneNext')));
    await settle(tester);
    expect(find.byKey(const Key('otpField')), findsOneWidget);
    expect(find.textContaining('09******67'), findsOneWidget, reason: 'số được che');
    expect(clipboardReads, 0, reason: 'không đọc clipboard tự động');

    await tester.enterText(find.byKey(const Key('otpField')), '000000');
    await settle(tester);
    expect(find.byKey(const Key('loginError')), findsOneWidget);
    expect(find.text('Mã không đúng hoặc đã hết hạn. Vui lòng thử lại.'), findsOneWidget);

    // Đếm ngược gửi lại.
    expect(find.textContaining('Gửi lại sau'), findsOneWidget);
    await tester.pump(const Duration(seconds: 46));
    expect(find.text('Gửi lại mã'), findsOneWidget);

    await tester.tap(find.byKey(const Key('otpPaste')));
    await settle(tester, frames: 10);
    expect(clipboardReads, 1, reason: 'chỉ đọc khi khách bấm Dán mã');
    expect(find.byType(CustomerShell), findsOneWidget);
    expect(auth.customerWallet.map((s) => s.tenantCode).toSet(), {'demo', 'abc'});
    // Hai doanh nghiệp: MỘT danh sách chat gộp (01/01/2027, không bước chọn doanh nghiệp). Vào app ở Trang chủ (Gần đây), tab Chat có đủ.
    expect(find.byKey(const Key('cxHome')), findsOneWidget);
    await tester.tap(find.byKey(const Key('customerTab_chat')));
    await settle(tester);
    expect(find.byKey(const Key('thread_demo/conv-direct')), findsOneWidget);
    expect(find.byKey(const Key('thread_abc/conv-abc-1')), findsOneWidget);
    expect(backend.calls, contains('auth.confirmLogin'));
  });

  testWidgets('Cài đặt: OTP khoá "Cần Zalo OA"; kênh Zalo cần số đã xác minh; thiết bị thu hồi từ xa', (tester) async {
    final backend = await setUpConnectEnv();
    await setScreen(tester, width: 360, height: 1100);
    backend.verificationAvailable = false;
    final auth = TestAuth();
    await auth.addWalletSession(kTestSession);
    await tester.pumpWidget(wrapApp(auth: auth, home: const CustomerShell(initialTab: CustomerTab.chat)));
    await settle(tester);
    await openCustomerSettings(tester);
    await settle(tester);
    await tester.tap(find.byKey(const Key('cxSet_security')));
    await settle(tester);
    expect(find.byKey(const Key('verifyPhoneButton')), findsNothing);
    expect(find.text('Cần Zalo OA'), findsNothing, reason: 'bỏ câu giải thích');
    expect(tester.widget<CxSwitch>(find.descendant(of: find.byKey(const Key('cxOtpRow')), matching: find.byType(CxSwitch))).onChanged, isNull, reason: 'OTP chưa có (chưa mua Zalo OA)');
    await tester.tap(find.byKey(const Key('cxDevicesRow')));
    await settle(tester);
    expect(find.text('Máy này (máy này)'), findsOneWidget);
    await tester.tap(find.byKey(const Key('revoke_dev-2')));
    await settle(tester);
    expect(find.byKey(const Key('revoke_dev-2')), findsNothing);
    expect(backend.devices.any((d) => d.id == 'dev-2'), isFalse);
    await tester.tap(find.byKey(const Key('cxBack')).last);
    await settle(tester, frames: 12);
    await tester.tap(find.byKey(const Key('cxBack')).last);
    await settle(tester, frames: 12);
    await tester.tap(find.byKey(const Key('cxSet_notify')));
    await settle(tester);
    expect(tester.widget<CxSwitch>(find.byKey(const Key('notifyZalo'))).onChanged, isNull, reason: 'chưa xác minh số thì không bật Zalo');
  });
}

