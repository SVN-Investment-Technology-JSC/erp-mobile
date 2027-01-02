import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/chat/presentation/screens/chat_thread_screen.dart';
import 'package:power_quality_analysis/features/connect/data/account/connect_account_gateway.dart';
import 'package:power_quality_analysis/features/connect/data/account/connect_recovery_api.dart';
import 'package:power_quality_analysis/features/connect/data/account/connect_settings_api.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_account_models.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_models.dart';
import 'package:power_quality_analysis/features/connect/data/api/connect_http.dart';
import 'package:power_quality_analysis/features/connect/personal/data/personal_contact_sync.dart';
import 'package:power_quality_analysis/features/connect/personal/domain/personal_models.dart';
import 'package:power_quality_analysis/features/connect/personal/presentation/personal_thread.dart';
import 'package:power_quality_analysis/features/connect/presentation/settings/customer_profile_page.dart';
import 'package:power_quality_analysis/features/connect/presentation/shell/connect_notify_prompt.dart';
import 'package:power_quality_analysis/features/connect/presentation/shell/customer_shell.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:power_quality_analysis/features/connect/presentation/auth/connect_email_gate.dart';
import 'package:power_quality_analysis/features/connect/data/api/connect_account_api.dart' show parseAccountSessionResponse;
import 'package:power_quality_analysis/core/i18n/app_i18n.dart';
import 'package:power_quality_analysis/features/auth/presentation/providers/auth_provider.dart';
import 'package:power_quality_analysis/features/call/domain/call_models.dart';
import 'package:power_quality_analysis/features/call/presentation/widgets/call_overlay_host.dart';
import 'package:power_quality_analysis/features/chat/presentation/providers/chat_provider.dart';
import 'package:provider/provider.dart';

import 'connect_test_support.dart';
import 'fake_connect_server.dart';
import 'personal_test_support.dart';

/// Đợt 2 (01/01/2027) theo góp ý của chủ dự án: chữ nhắc bật thông báo, thanh tab chia đều, thanh đầu / Danh bạ kiểu Zalo (gọi từ dòng người
/// quen), đồng bộ danh bạ máy, email khôi phục bắt buộc với tài khoản cũ, đổi ảnh ở đầu Cài đặt.

class _Gateway implements ConnectAccountGateway {
  _Gateway(this.api, {this.email, this.emailVerified = false, this.emailSupported = true, this.emailVerificationRequired = true});
  final MockConnectSettingsApi api;
  String? email;
  bool emailVerified;
  final bool emailSupported;
  bool? emailVerificationRequired;
  int meCalls = 0;

  @override
  bool get hasAccount => true;
  @override
  Future<String?> accountToken({bool forceRefresh = false}) async => 'cid1.test';
  @override
  Future<ConnectAccountMe?> me() async {
    meCalls++;
    return ConnectAccountMe(
      account: ConnectAccountProfile(
        id: 'acc-1',
        displayName: 'Nguyễn Hùng',
        phone: '+84903123456',
        avatarUrl: api.profile.avatarUrl,
        email: email,
        emailVerified: emailVerified,
        emailSupported: emailSupported,
        emailVerificationRequired: emailVerificationRequired,
      ),
      companies: const [ConnectAccountCompany(tenantCode: 'demo', tenantName: 'Công ty Demo')],
    );
  }

  @override
  Future<List<ConnectAccountCompany>> companies() async => const [];
  @override
  Future<CustomerSession> exchange(String tenantCode) async => kTestSession;
  @override
  Future<void> logout() async {}
  @override
  Future<void> forget() async {}
}

class _Perm implements ConnectNotifyPermission {
  @override
  Future<bool> isGranted() async => false;
  @override
  Future<bool> request() async => false;
}

void main() {
  connectTestSetUpAll();
  tearDown(() {
    ConnectSettingsApis.debugOverride = null;
    ConnectRecoveryApis.debugOverride = null;
    ConnectAccountGateways.resetForTest();
    PersonalContactBook.reset();
    ConnectNotifyPrompt.permission = const FirebaseConnectNotifyPermission();
  });

  testWidgets('nhắc bật thông báo đúng chữ "Bật thông báo để nhận tin nhắn" (không tên công ty); thanh tab 3 ô chia đều', (tester) async {
    await setUpConnectEnv();
    ConnectNotifyPrompt.permission = _Perm();
    await setScreen(tester, width: 360, height: 800);
    final auth = TestAuth();
    await auth.addWalletSession(kTestSession);
    await tester.pumpWidget(wrapApp(auth: auth, home: const CustomerShell()));
    await settle(tester, frames: 10);
    expect(find.text('Bật thông báo để nhận tin nhắn'), findsOneWidget);
    expect(find.descendant(of: find.byType(ConnectNotifyBanner), matching: find.textContaining('Công ty Demo')), findsNothing);
    final widths = [for (final t in ['chat', 'contacts', 'settings']) tester.getSize(find.byKey(Key('customerTab_$t'))).width];
    expect(widths.toSet().length, 1, reason: 'ba ô bằng nhau: $widths');
    expect(widths.first, closeTo((360 - 8) / 3, 1), reason: 'chia đều cả chiều ngang (không chừa chỗ ô thứ tư)');
    final centers = [for (final t in ['chat', 'contacts', 'settings']) tester.getCenter(find.byKey(Key('customerTab_$t'))).dx];
    expect(centers[1], closeTo(180, 1), reason: 'Danh bạ nằm giữa');
  });

  group('đồng bộ danh bạ máy', () {
    test('chuẩn hoá số VN, bỏ trùng / số nước ngoài; chia lô ≤ 2000; lưu kết quả, 6 giờ mới đồng bộ lại; giữ dưới giới hạn 30 lần / giờ', () async {
      SharedPreferences.setMockInitialValues({});
      final backend = await setUpConnectEnv();
      final p = personalTestController(backend);
      final sent = <int>[];
      p.server.on('POST /api/connect/v1/personal/contacts/match', (r) {
        final phones = ((r.body as Map)['phones'] as List).cast<String>();
        sent.add(phones.length);
        return FakeReply(200, {
          'matches': [
            if (phones.contains('0912345678')) {'phone': '0912345678', 'displayName': 'Chị Mai', 'avatarUrl': null, 'connected': false},
            if (phones.contains('0366820736')) {'phone': '0366820736', 'displayName': 'Trần Thị Lan', 'avatarUrl': null, 'connected': true},
          ],
        });
      });
      final book = [
        (name: 'Mai Kế Toán', phone: '+84 912 345 678'),
        (name: 'Mai (trùng)', phone: '0912.345.678'),
        (name: 'Lan', phone: '0366820736'),
        (name: 'Nước ngoài', phone: '+1 415 555 2671'),
        for (var i = 0; i < 2100; i++) (name: 'Số $i', phone: '09${(10000000 + i).toString()}'),
      ];
      expect(normalizePhoneBook(book).length, 2102, reason: 'bỏ trùng, bỏ số nước ngoài');
      PersonalContactBook.status = () async => PersonalBookAccess.granted;
      PersonalContactBook.read = () async => book;
      var now = DateTime(2027, 1, 1, 9);
      final sync = PersonalContactSync(api: () => p.controller.api, ensure: p.controller.ensureSession, owner: () => 'acc-1', clock: () => now);
      addTearDown(sync.dispose);
      await sync.load();
      expect(sent, [2000, 102], reason: 'hai lô');
      expect(sync.matches.map((m) => (m.phone, m.displayName, m.bookName)), contains(('0912345678', 'Chị Mai', 'Mai Kế Toán')));
      expect(personalNewMatches(const [], sync.matches).map((m) => m.phone), ['0912345678'], reason: 'người đã kết nối không lặp');

      // Mở lại Danh bạ sau 1 giờ: dùng kết quả đã lưu, không gọi máy chủ.
      now = now.add(const Duration(hours: 1));
      final again = PersonalContactSync(api: () => p.controller.api, ensure: p.controller.ensureSession, owner: () => 'acc-1', clock: () => now);
      addTearDown(again.dispose);
      await again.load();
      expect(sent.length, 2);
      expect(again.matches.length, 2, reason: 'đọc từ máy');
      // Sau 6 giờ: đồng bộ lại.
      now = now.add(const Duration(hours: 6));
      await again.load();
      expect(sent.length, 4);
      // Kéo làm mới liên tục: dừng trước giới hạn máy chủ.
      for (var i = 0; i < 15; i++) {
        await again.sync(force: true);
      }
      expect(sent.length, 2 + kPersonalContactMatchCallsPerHour, reason: 'lượt lúc 9 giờ đã quá 1 giờ; trong giờ này tối đa 25 lần');
      expect(again.error, 'Thử lại sau ít phút');
    });

    testWidgets('Danh bạ › Danh bạ máy: "Cho phép truy cập danh bạ" → xin quyền → mọi số trong máy; đang dùng ERP Connect → Nhắn tin (contacts/open), chưa → Mời', (tester) async {
      final backend = await setUpConnectEnv();
      final p = personalTestController(backend);
      p.server.reply('POST /api/connect/v1/personal/contacts/match', {
        'matches': [
          {'phone': '0366820736', 'displayName': 'Trần Thị Lan', 'avatarUrl': null, 'connected': true},
          {'phone': '0988777666', 'displayName': 'Chị Mai', 'avatarUrl': null, 'connected': false},
        ],
      });
      p.server.on('POST /api/connect/v1/personal/contacts/open', (r) => const FakeReply(200, {
            'friend': {'id': 'pa-mai', 'displayName': 'Chị Mai', 'avatarUrl': null, 'since': '2027-01-01T00:00:00Z', 'conversationId': 'pc-lan'},
            'conversationId': 'pc-lan',
          }));
      var granted = false;
      PersonalContactBook.status = () async => granted ? PersonalBookAccess.granted : PersonalBookAccess.denied;
      PersonalContactBook.request = () async {
        granted = true;
        return PersonalBookAccess.granted;
      };
      PersonalContactBook.read = () async => [(name: 'Mai Bán Hàng', phone: '0988 777 666'), (name: 'Lan', phone: '0366820736'), (name: 'Bác Hùng', phone: '0903 111 222')];
      await setScreen(tester, width: 320, height: 800);
      final auth = TestAuth();
      await auth.addWalletSession(kTestSession);
      await tester.pumpWidget(wrapApp(auth: auth, home: CustomerShell(personal: p.controller)));
      await settle(tester, frames: 10);
      await tester.tap(find.byKey(const Key('customerTab_contacts')));
      await settle(tester, frames: 8);
      expect(find.byKey(const Key('contactsAllow')), findsNothing, reason: 'Bạn bè: chỉ người đã kết nối');
      expect(find.byKey(const Key('contactRow_m:0988777666')), findsNothing);
      await tester.tap(find.byKey(const Key('cxSegment_2')));
      await settle(tester, frames: 8);
      expect(find.byKey(const Key('contactsAllow')), findsOneWidget);
      expect(find.text('Cho phép truy cập danh bạ'), findsOneWidget);
      await tester.tap(find.byKey(const Key('contactsAllow')));
      await settle(tester, frames: 8);
      expect(find.byKey(const Key('contactsAllow')), findsNothing);
      // Như Zalo (docs connect-chat-nhu-zalo.md mục 11): có dùng ERP Connect mà chưa là bạn → "Kết bạn", bấm dòng để nhắn.
      expect(find.byKey(const Key('bookAdd_0988777666')), findsOneWidget, reason: 'đang dùng ERP Connect, chưa bạn: Kết bạn');
      expect(find.byKey(const Key('bookChat_0366820736')), findsOneWidget, reason: 'Lan (đã kết nối): Nhắn tin');
      expect(find.byKey(const Key('bookInvite_0903111222')), findsOneWidget, reason: 'chưa dùng: Mời');
      expect(find.text('Mai Bán Hàng'), findsOneWidget, reason: 'tên trong danh bạ máy');
      expect(find.text('Chị Mai'), findsOneWidget, reason: 'tên trên ERP Connect ở dòng phụ');
      expect(tester.takeException(), isNull);

      await tester.tap(find.byKey(const Key('bookInvite_0903111222')));
      await settle(tester, frames: 8);
      expect(find.byKey(const Key('personalInvite')), findsOneWidget);
      expect(find.byKey(const Key('inviteSms')), findsOneWidget);
      expect(find.byKey(const Key('inviteShare')), findsOneWidget);
      expect(find.byKey(const Key('inviteCopy')), findsOneWidget);
      final link = p.server.requests.lastWhere((r) => r.uri.path.endsWith('/friends/invite-link'));
      expect(link.body, {'expiresInHours': 168, 'maxUses': 1}, reason: 'link mời dùng một lần');
      await tester.tapAt(const Offset(160, 40));
      await settle(tester, frames: 8);

      await tester.tap(find.byKey(const Key('bookTap_0988777666')));
      await settle(tester, frames: 12);
      final open = p.server.requests.lastWhere((r) => r.uri.path.endsWith('/contacts/open'));
      expect(open.body, {'phone': '0988777666'});
      expect(find.byType(ChatThreadScreen), findsOneWidget);
    });

    testWidgets('Danh bạ kiểu Zalo: thanh đầu ô "Tìm kiếm" + thêm người; dòng có nút gọi thoại / video khi vùng Cá nhân bật gọi', (tester) async {
      final backend = await setUpConnectEnv();
      final p = personalTestController(backend);
      p.server.reply('POST /api/connect/v1/personal/session', {...personalSessionJson(), 'settings': {'callsEnabled': true, 'filesAutoDelete': false}});
      PersonalContactBook.status = () async => PersonalBookAccess.denied;
      await setScreen(tester, width: 320, height: 800);
      final auth = TestAuth();
      await auth.addWalletSession(kTestSession);
      await tester.pumpWidget(wrapApp(auth: auth, home: CustomerShell(personal: p.controller)));
      await settle(tester, frames: 10);
      await tester.tap(find.byKey(const Key('customerTab_contacts')));
      await settle(tester, frames: 8);
      final bar = find.byKey(const Key('cxContactsBar'));
      expect(find.descendant(of: bar, matching: find.text('Tìm kiếm')), findsOneWidget);
      expect(find.descendant(of: bar, matching: find.byKey(const Key('contactsAdd'))), findsOneWidget);
      expect(find.byKey(const Key('contactCall_pa-lan')), findsOneWidget);
      expect(find.byKey(const Key('contactVideo_pa-lan')), findsOneWidget);
      expect(tester.getSize(find.byKey(const Key('contactRow_pa-lan'))).height, lessThanOrEqualTo(64), reason: 'dòng gọn');
      expect(tester.takeException(), isNull);
    });
  });

  group('email khôi phục bắt buộc với tài khoản cũ', () {
    testWidgets('chưa có email đã xác nhận: vào app là bước email (không quay lại được) → mã → xong đọc lại hồ sơ', (tester) async {
      await setUpConnectEnv();
      final settings = MockConnectSettingsApi();
      ConnectSettingsApis.debugOverride = settings;
      final gw = _Gateway(settings);
      ConnectAccountGateways.current = gw;
      final recovery = MockConnectRecoveryApi();
      ConnectRecoveryApis.debugOverride = recovery;
      await setScreen(tester, width: 360, height: 800);
      final auth = TestAuth();
      await auth.addWalletSession(kTestSession);
      await tester.pumpWidget(wrapApp(auth: auth, home: const CustomerShell()));
      await settle(tester, frames: 12);
      expect(find.byKey(const Key('recoveryEmailPage')), findsOneWidget);
      expect(find.byKey(const Key('cxBack')), findsNothing, reason: 'bắt buộc');
      expect(find.byKey(const Key('recoveryEmailLater')), findsNothing, reason: '"Để sau" chỉ khi máy chủ chưa gửi được thư');
      await tester.enterText(find.descendant(of: find.byKey(const Key('recoveryEmail')), matching: find.byType(TextField), matchRoot: true), 'hung@example.com');
      await tester.tap(find.byKey(const Key('recoveryEmailSend')));
      await settle(tester);
      gw
        ..email = 'hung@example.com'
        ..emailVerified = true;
      await tester.enterText(find.descendant(of: find.byKey(const Key('recoveryEmailCode')), matching: find.byType(TextField)), '123456');
      await settle(tester, frames: 12);
      expect(recovery.verified, 'hung@example.com');
      expect(find.byKey(const Key('recoveryEmailPage')), findsNothing);
      final before = gw.meCalls;
      // Quay lại app: đọc lại account/me, đã có email thì không hỏi nữa.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await settle(tester, frames: 8);
      expect(gw.meCalls, greaterThan(before));
      expect(find.byKey(const Key('recoveryEmailPage')), findsNothing);
    });

    testWidgets('máy chủ chưa gửi được thư (409 mail_not_configured): màn "Cập nhật email" đóng ngay, vào lại app không hiện nữa', (tester) async {
      await setUpConnectEnv();
      final settings = MockConnectSettingsApi();
      ConnectSettingsApis.debugOverride = settings;
      ConnectAccountGateways.current = _Gateway(settings);
      final recovery = MockConnectRecoveryApi()..failNext = const ConnectRecoveryException(ConnectRecoveryError.mailNotConfigured);
      ConnectRecoveryApis.debugOverride = recovery;
      await setScreen(tester, width: 360, height: 800);
      final auth = TestAuth();
      await auth.addWalletSession(kTestSession);
      await tester.pumpWidget(wrapApp(auth: auth, home: const CustomerShell()));
      await settle(tester, frames: 12);
      await tester.enterText(find.descendant(of: find.byKey(const Key('recoveryEmail')), matching: find.byType(TextField), matchRoot: true), 'hung@example.com');
      await tester.tap(find.byKey(const Key('recoveryEmailSend')));
      await settle(tester);
      await settle(tester, frames: 10);
      expect(find.byKey(const Key('recoveryEmailPage')), findsNothing, reason: 'không gửi được thư: không nhắc');
      expect(ConnectEmailGate.mailUnavailable, isTrue);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await settle(tester, frames: 8);
      expect(find.byKey(const Key('recoveryEmailPage')), findsNothing, reason: 'vào lại app vẫn không nhắc');
    });

    Map<String, dynamic> ringing() => {
      'callId': 'call-9',
      'connect': {'conversationId': 'conv-direct', 'customerId': 'cust-1', 'customerName': 'Nguyễn Hùng', 'staffName': 'Nguyễn Văn An', 'callerType': 'staff', 'tenantCode': 'demo', 'businessName': 'Công ty Demo'},
      'media': 'audio',
      'initiatorId': 'staff-1',
      'hostId': 'staff-1',
      'mode': 'pair',
      'status': 'ringing',
      'participants': [
        {'userId': 'staff-1', 'status': 'joined'},
        {'userId': 'cust-1', 'status': 'invited'},
      ],
      'maxParticipants': 2,
      'startedAt': DateTime.now().toUtc().toIso8601String(),
    };

    Future<_Gateway> pumpOld(WidgetTester tester, {bool? required = true, bool verified = false, Future<String?> Function()? push, bool overlay = false, bool? sessionFlag}) async {
      await setUpConnectEnv();
      final settings = MockConnectSettingsApi();
      ConnectSettingsApis.debugOverride = settings;
      final gw = _Gateway(settings, email: verified ? 'hung@example.com' : null, emailVerified: verified, emailVerificationRequired: required);
      ConnectAccountGateways.current = gw;
      ConnectRecoveryApis.debugOverride = MockConnectRecoveryApi();
      ConnectEmailVerificationHint.session = sessionFlag;
      await setScreen(tester, width: 360, height: 800);
      final auth = TestAuth();
      await auth.addWalletSession(kTestSession);
      final shell = CustomerShell(pushTokenProvider: push);
      if (!overlay) {
        await tester.pumpWidget(wrapApp(auth: auth, home: shell));
      } else {
        // Như main.dart: lớp cuộc gọi bọc quanh Navigator (trên MỌI route, kể cả màn "Cập nhật email").
        final nav = GlobalKey<NavigatorState>();
        await tester.pumpWidget(MultiProvider(
          providers: [
            ChangeNotifierProvider<AuthProvider>.value(value: auth),
            ChangeNotifierProvider<ChatProvider>.value(value: FakeChatProvider()),
            ChangeNotifierProvider<AppI18n>.value(value: AppI18n.instance),
          ],
          child: MaterialApp(navigatorKey: nav, builder: (_, child) => CallOverlayHost(navigatorKey: nav, child: child!), home: shell),
        ));
      }
      await settle(tester, frames: 12);
      return gw;
    }

    testWidgets('máy chủ tắt nhắc (emailVerificationRequired: false): không hiện màn "Cập nhật email"', (tester) async {
      await pumpOld(tester, required: false);
      expect(find.byKey(const Key('recoveryEmailPage')), findsNothing);
      expect(ConnectAccountMe.fromJson({'account': {'id': 'a', 'emailVerified': false, 'emailVerificationRequired': false}}).account.needsRecoveryEmail, isFalse);
      expect(ConnectAccountMe.fromJson({'account': {'id': 'a', 'emailVerified': false}}).account.needsRecoveryEmail, isFalse, reason: 'vắng cờ = máy chủ cũ, không nhắc');
      expect(ConnectAccountMe.fromJson({'account': {'id': 'a', 'emailVerified': false, 'emailVerificationRequired': true}}).account.needsRecoveryEmail, isTrue);
    });

    testWidgets('hồ sơ không có cờ (máy chủ cũ): không nhắc; phản hồi phiên có cờ true thì theo phiên', (tester) async {
      await pumpOld(tester, required: null);
      expect(find.byKey(const Key('recoveryEmailPage')), findsNothing);

      parseAccountSessionResponse({'accessToken': 'cid1.x', 'account': {'id': 'acc-1', 'displayName': 'Nguyễn Hùng', 'emailVerificationRequired': true}});
      expect(ConnectEmailVerificationHint.session, isTrue);
      expect(ConnectAccountMe.fromJson({'account': {'id': 'a', 'emailVerified': false}}).account.needsRecoveryEmail, isTrue);
      expect(ConnectAccountMe.fromJson({'account': {'id': 'a', 'emailVerified': false, 'emailVerificationRequired': false}}).account.needsRecoveryEmail, isFalse, reason: 'hồ sơ có cờ thì theo hồ sơ');
      await pumpOld(tester, required: null, sessionFlag: true);
      expect(find.byKey(const Key('recoveryEmailPage')), findsOneWidget);
    });

    testWidgets('không chặn thông báo đẩy: màn email mở mà app vẫn đăng ký nhận đẩy; tiêu đề "Cập nhật email"', (tester) async {
      var asked = 0;
      await pumpOld(tester, push: () async {
        asked++;
        return 'fcm-tok';
      });
      expect(find.byKey(const Key('recoveryEmailPage')), findsOneWidget);
      expect(find.text('Cập nhật email'), findsOneWidget);
      expect(asked, greaterThan(0));
    });

    testWidgets('đang có cuộc gọi lúc mở app: chờ cuộc gọi xong mới hiện màn email', (tester) async {
      final calls = attachFakeCalls(me: 'cust-1');
      calls.onIncoming(CallIncoming(call: CallState.tryParse(ringing())!, ringTimeout: const Duration(seconds: 40)));
      expect(calls.incoming, isNotNull);
      await pumpOld(tester);
      expect(find.byKey(const Key('recoveryEmailPage')), findsNothing, reason: 'đang đổ chuông');
      calls.dismissIncoming();
      await settle(tester, frames: 10);
      expect(find.byKey(const Key('recoveryEmailPage')), findsOneWidget);
    });

    testWidgets('cuộc gọi đến khi màn email đang mở: màn gọi đè lên trên, bấm Nghe được; màn email vẫn nằm dưới', (tester) async {
      final calls = attachFakeCalls(me: 'cust-1');
      await pumpOld(tester, overlay: true);
      expect(find.byKey(const Key('recoveryEmailPage')), findsOneWidget);
      calls.onIncoming(CallIncoming(call: CallState.tryParse(ringing())!, ringTimeout: const Duration(seconds: 40)));
      await settle(tester);
      final accept = find.byKey(const Key('incomingAccept'));
      expect(accept, findsOneWidget);
      // Bấm vào giữa nút Nghe thì trúng đúng nút (lớp cuộc gọi nằm trên màn email, không bị che).
      final box = tester.renderObject(accept);
      bool under(Object? r) {
        var node = r is RenderObject ? r : null;
        while (node != null) {
          if (identical(node, box)) return true;
          node = node.parent;
        }
        return false;
      }
      final hit = tester.hitTestOnBinding(tester.getCenter(accept));
      expect(hit.path.any((e) => under(e.target)), isTrue);
      expect(find.byKey(const Key('recoveryEmailPage'), skipOffstage: false), findsOneWidget, reason: 'màn email vẫn nằm dưới');
      calls.dismissIncoming();
      await settle(tester);
      expect(find.byKey(const Key('incomingAccept')), findsNothing);
      expect(find.byKey(const Key('recoveryEmailPage')), findsOneWidget);
    });

    testWidgets('chỉ hiện khi mở / vào lại app: đổi doanh nghiệp, tải lại hồ sơ thì không', (tester) async {
      final gw = await pumpOld(tester, verified: true);
      expect(find.byKey(const Key('recoveryEmailPage')), findsNothing);
      gw
        ..email = null
        ..emailVerified = false;
      final auth = Provider.of<AuthProvider>(tester.element(find.byType(CustomerShell)), listen: false);
      await auth.addWalletSession(kTestSessionAbc);
      await settle(tester, frames: 10);
      expect(gw.meCalls, greaterThan(1), reason: 'đổi ví: đọc lại hồ sơ');
      expect(find.byKey(const Key('recoveryEmailPage')), findsNothing, reason: 'không phải lúc mở / vào lại app');
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await settle(tester, frames: 10);
      expect(find.byKey(const Key('recoveryEmailPage')), findsOneWidget);
    });

    testWidgets('máy chủ cũ (account/me không có email): không hỏi email', (tester) async {
      await setUpConnectEnv();
      final settings = MockConnectSettingsApi();
      ConnectSettingsApis.debugOverride = settings;
      ConnectAccountGateways.current = _Gateway(settings, emailSupported: false);
      await setScreen(tester, width: 360, height: 800);
      final auth = TestAuth();
      await auth.addWalletSession(kTestSession);
      await tester.pumpWidget(wrapApp(auth: auth, home: const CustomerShell()));
      await settle(tester, frames: 12);
      expect(find.byKey(const Key('recoveryEmailPage')), findsNothing);
    });
  });

  testWidgets('Cài đặt: bấm ảnh ở đầu trang (có huy hiệu máy ảnh) → Chụp ảnh / Chọn từ thư viện → cắt → tải lên → đọc lại hồ sơ', (tester) async {
    await setUpConnectEnv();
    final settings = MockConnectSettingsApi();
    ConnectSettingsApis.debugOverride = settings;
    final gw = _Gateway(settings, email: 'hung@example.com', emailVerified: true);
    ConnectAccountGateways.current = gw;
    final jpeg = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 1, 2, 3]);
    final pick = CustomerProfilePage.pickPhoto;
    final crop = CustomerProfilePage.cropPhoto;
    CustomerProfilePage.pickPhoto = (_, {required camera}) async => jpeg;
    CustomerProfilePage.cropPhoto = (_, src) async => src;
    addTearDown(() {
      CustomerProfilePage.pickPhoto = pick;
      CustomerProfilePage.cropPhoto = crop;
    });
    await setScreen(tester, width: 360, height: 900);
    final auth = TestAuth();
    await auth.addWalletSession(kTestSession);
    await tester.pumpWidget(wrapApp(auth: auth, home: const CustomerShell()));
    await settle(tester, frames: 10);
    await tester.tap(find.byKey(const Key('customerTab_settings')));
    await settle(tester);
    expect(find.byKey(const Key('cxSettingsAvatarBadge')), findsOneWidget, reason: 'dễ thấy là đổi được');
    final calls = gw.meCalls;
    await tester.tap(find.byKey(const Key('cxSettingsAvatarEdit')));
    await settle(tester);
    expect(find.byKey(const Key('cxPhotoCamera')), findsOneWidget);
    expect(find.byKey(const Key('cxPhotoLibrary')), findsOneWidget);
    await tester.tap(find.byKey(const Key('cxPhotoLibrary')));
    await settle(tester, frames: 8);
    expect(settings.calls, contains('uploadAvatar'));
    expect(gw.meCalls, greaterThan(calls));
  });

  group('ảnh/tệp chat cá nhân lưu vĩnh viễn (filesAutoDelete)', () {
    test('đọc từ personal/session settings và personal/home; vắng = máy chủ cũ (có tự xoá)', () {
      expect(ConnectPersonalSettings.parse({'callsEnabled': true}).filesAutoDelete, isTrue, reason: 'máy chủ cũ');
      expect(ConnectPersonalSettings.parse(null).filesAutoDelete, isTrue);
      expect(ConnectPersonalSettings.parse({'filesAutoDelete': false}).filesAutoDelete, isFalse);
      expect(ConnectPersonalSettings.parse({'filesAutoDelete': true}).filesAutoDelete, isTrue);
      expect(ConnectPersonalHome.parse({'filesAutoDelete': false}).filesAutoDelete, isFalse);
      expect(ConnectPersonalHome.parse({}).filesAutoDelete, isNull);
      expect(personalAttachmentErrorText(const ConnectApiException(status: 410, code: 'relay_expired')), kPersonalRelayExpiredText, reason: 'tệp đã bị xoá trước đây vẫn báo đúng');
    });

    Future<void> openLan(WidgetTester tester, Map<String, dynamic> settings, {bool? homeFlag}) async {
      final backend = await setUpConnectEnv();
      final p = personalTestController(backend);
      p.server.reply('POST /api/connect/v1/personal/session', {...personalSessionJson(), 'settings': settings});
      if (homeFlag != null) p.server.reply('GET /api/connect/v1/personal/home', {'items': [], 'incomingRequests': [], 'friendCount': 1, 'filesAutoDelete': homeFlag});
      PersonalContactBook.status = () async => PersonalBookAccess.denied;
      await setScreen(tester, width: 320, height: 800);
      final auth = TestAuth();
      await auth.addWalletSession(kTestSession);
      await tester.pumpWidget(wrapApp(auth: auth, home: CustomerShell(personal: p.controller)));
      await settle(tester, frames: 10);
      if (homeFlag != null) {
        unawaited(p.controller.loadHome());
        await settle(tester, frames: 8);
        expect(p.controller.filesAutoDelete, homeFlag);
      }
      await tester.tap(find.byKey(const Key('customerTab_contacts')));
      await settle(tester, frames: 8);
      await tester.tap(find.byKey(const Key('contactRow_pa-lan')));
      await settle(tester, frames: 12);
      expect(find.byType(ChatThreadScreen), findsOneWidget);
    }

    testWidgets('mặc định (lưu vĩnh viễn): không còn dải "Tệp và ảnh chỉ lưu trên điện thoại…"', (tester) async {
      await openLan(tester, {'callsEnabled': false, 'filesAutoDelete': false});
      expect(find.byKey(const Key('personalRelayNotice')), findsNothing);
      expect(find.text(kPersonalRelayNoticeText), findsNothing);
    });

    testWidgets('máy chủ cũ (không có filesAutoDelete): vẫn nhắc tải về để giữ', (tester) async {
      await openLan(tester, {'callsEnabled': false});
      expect(find.text(kPersonalRelayNoticeText), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Super admin bật tự xoá (personal/home filesAutoDelete: true): nhắc lại', (tester) async {
      await openLan(tester, {'callsEnabled': false, 'filesAutoDelete': false}, homeFlag: true);
      expect(find.byKey(const Key('personalRelayNotice')), findsOneWidget);
    });
  });
}
