import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/chat/presentation/screens/chat_thread_screen.dart';
import 'package:power_quality_analysis/features/connect/data/account/connect_account_gateway.dart';
import 'package:power_quality_analysis/features/connect/data/account/connect_settings_api.dart';
import 'package:power_quality_analysis/features/connect/data/api/connect_account_api.dart' show MockConnectAccountApi;
import 'package:power_quality_analysis/features/connect/data/api/connect_api_client.dart';
import 'package:power_quality_analysis/features/connect/data/api/connect_http.dart';
import 'package:power_quality_analysis/features/connect/data/api/connect_signup_api.dart';
import 'package:power_quality_analysis/features/connect/data/connect_account_service.dart';
import 'package:power_quality_analysis/features/connect/data/mock/mock_connect_backend.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_account_models.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_links.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_models.dart';
import 'package:power_quality_analysis/features/connect/personal/data/personal_contact_sync.dart';
import 'package:power_quality_analysis/features/connect/personal/data/personal_space_controller.dart';
import 'package:power_quality_analysis/features/connect/presentation/auth/connect_signup_screen.dart';
import 'package:power_quality_analysis/features/connect/presentation/connect_customer_theme.dart';
import 'package:power_quality_analysis/features/connect/presentation/shell/customer_shell.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'connect_test_support.dart';
import 'fake_connect_server.dart';
import 'personal_test_support.dart';

const _p = '/api/connect/v1/personal';

class _NoSession implements ConnectSessionAccess {
  const _NoSession();
  @override
  CustomerSession? get active => null;
  @override
  Future<CustomerSession?> refresh(CustomerSession expired) async => null;
}

/// Phiên tài khoản giả (Cài đặt › Quyền riêng tư của tài khoản).
class _Gateway implements ConnectAccountGateway {
  _Gateway(this.api);
  final MockConnectSettingsApi api;

  @override
  bool get hasAccount => true;
  @override
  Future<String?> accountToken({bool forceRefresh = false}) async => 'cid1.test';
  @override
  Future<ConnectAccountMe?> me() async => ConnectAccountMe(account: api.profile, privacy: api.privacy, companies: const []);
  @override
  Future<List<ConnectAccountCompany>> companies() async => const [];
  @override
  Future<CustomerSession> exchange(String tenantCode) async => kTestSession;
  @override
  Future<void> logout() async {}
  @override
  Future<void> forget() async {}
}

Map<String, dynamic> _birthday(String id, String name, {String? conv, int day = 2, int month = 1}) => {
  'id': id,
  'displayName': name,
  'avatarUrl': null,
  'day': day,
  'month': month,
  'date': '2027-${month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}',
  'conversationId': conv,
};

void main() {
  connectTestSetUpAll();

  Future<({MockConnectBackend backend, PersonalSpaceController controller, FakeConnectServer server})> pumpShell(
    WidgetTester tester, {
    ConnectFriendship? friendship,
    String? requestId,
    Map<String, dynamic>? birthdays,
    double height = 860,
    void Function(FakeConnectServer s)? before,
  }) async {
    final backend = await setUpConnectEnv();
    final p = personalTestController(backend);
    final t = backend.tenant('ca-nhan');
    if (friendship != null) t.conversations['pc-lan'] = t.conversations['pc-lan']!.copyWith(friendship: friendship, friendRequestId: requestId);
    p.server.reply('GET $_p/birthdays', birthdays ?? {'today': <Object>[], 'upcoming': <Object>[]});
    before?.call(p.server);
    PersonalContactBook.status = () async => PersonalBookAccess.denied;
    addTearDown(PersonalContactBook.reset);
    await setScreen(tester, width: 360, height: height);
    final auth = TestAuth();
    await auth.addWalletSession(kTestSession);
    await tester.pumpWidget(wrapApp(auth: auth, home: CustomerShell(personal: p.controller)));
    await settle(tester, frames: 12);
    return (backend: backend, controller: p.controller, server: p.server);
  }

  Future<void> openLan(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('thread_ca-nhan/pc-lan')));
    await settle(tester, frames: 12);
  }

  group('bạn bè / người lạ trong chat 1-1 cá nhân', () {
    testWidgets('người lạ: dải "Kết bạn" → POST friends/requests {accountId} → "Đã gửi lời mời · Huỷ" → huỷ về người lạ', (tester) async {
      final s = await pumpShell(
        tester,
        friendship: ConnectFriendship.none,
        before: (srv) => srv
          ..reply('POST $_p/friends/requests', {'status': 'sent', 'requestId': 'fr-9'})
          ..reply('DELETE $_p/friends/requests/fr-9', {'ok': true}),
      );
      await openLan(tester);
      expect(find.byKey(const Key('friendshipBar_none')), findsOneWidget);
      await tester.tap(find.byKey(const Key('friendAdd')));
      await settle(tester, frames: 8);
      final req = s.server.requests.lastWhere((r) => r.method == 'POST' && r.path == '$_p/friends/requests');
      expect((req.body as Map)['accountId'], 'pa-lan');
      expect(find.byKey(const Key('friendshipBar_outgoing')), findsOneWidget);
      expect(find.text('Đã gửi lời mời kết bạn'), findsOneWidget);
      await tester.tap(find.byKey(const Key('friendCancel')));
      await settle(tester, frames: 8);
      expect(s.server.requests.any((r) => r.method == 'DELETE' && r.path == '$_p/friends/requests/fr-9'), isTrue);
      expect(find.byKey(const Key('friendshipBar_none')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('họ mời mình: "<tên> muốn kết bạn · Từ chối / Đồng ý"; Đồng ý → bạn bè, hết dải', (tester) async {
      final s = await pumpShell(
        tester,
        friendship: ConnectFriendship.incoming,
        requestId: 'fr-3',
        before: (srv) => srv.reply('POST $_p/friends/requests/fr-3/accept', personalFriendsJson()),
      );
      await openLan(tester);
      expect(find.byKey(const Key('friendshipBar_incoming')), findsOneWidget);
      expect(find.text('Trần Thị Lan muốn kết bạn'), findsOneWidget);
      expect(find.byKey(const Key('friendDecline')), findsOneWidget);
      await tester.tap(find.byKey(const Key('friendAccept')));
      await settle(tester, frames: 8);
      expect(s.server.requests.any((r) => r.path == '$_p/friends/requests/fr-3/accept'), isTrue);
      expect(find.byKey(const Key('friendshipBar_incoming')), findsNothing);
      expect(find.byKey(const Key('friendshipBar_none')), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('người kia tắt nhận lời mời (403 friend_requests_off): báo đúng câu máy chủ', (tester) async {
      await pumpShell(
        tester,
        friendship: ConnectFriendship.none,
        before: (srv) => srv.reply(
          'POST $_p/friends/requests',
          {'statusCode': 403, 'code': 'friend_requests_off', 'message': 'Người này không nhận lời mời kết bạn.'},
          status: 403,
        ),
      );
      await openLan(tester);
      await tester.tap(find.byKey(const Key('friendAdd')));
      await settle(tester, frames: 6);
      expect(find.text('Người này không nhận lời mời kết bạn.'), findsOneWidget);
      expect(find.byKey(const Key('friendshipBar_none')), findsOneWidget);
    });

    testWidgets('người lạ tắt nhận tin (403 stranger_messages_off): tin gửi lỗi với đúng câu của máy chủ', (tester) async {
      final s = await pumpShell(tester, friendship: ConnectFriendship.none);
      await openLan(tester);
      s.backend.failNext['chat.customer.send'] = const ConnectApiException(status: 403, code: 'stranger_messages_off', message: 'Người này chưa nhận tin nhắn từ người lạ.');
      await tester.enterText(find.byKey(const Key('chatComposerField')), 'Chào bạn');
      await settle(tester);
      await tester.tap(find.byKey(const Key('chatComposerSend')));
      await settle(tester, frames: 8);
      expect(find.text('Người này chưa nhận tin nhắn từ người lạ.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('bạn bè / máy chủ cũ (không có friendship): không có dải', (tester) async {
      await pumpShell(tester);
      await openLan(tester);
      expect(find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('friendshipBar_')), findsNothing);
    });
  });

  testWidgets('Quyền riêng tư: Cho người lạ nhắn tin / gọi, Ngày sinh (Không chia sẻ / Ngày và tháng / Ngày, tháng và năm) → account/privacy', (tester) async {
    await setUpConnectEnv();
    final api = MockConnectSettingsApi();
    ConnectSettingsApis.debugOverride = api;
    ConnectAccountGateways.current = _Gateway(api);
    await setScreen(tester, width: 360, height: 1600);
    final auth = TestAuth();
    await auth.addWalletSession(kTestSession);
    await tester.pumpWidget(wrapApp(auth: auth, home: const CustomerShell()));
    await settle(tester, frames: 10);
    await tester.tap(find.byKey(const Key('customerTab_settings')));
    await settle(tester);
    await tester.ensureVisible(find.byKey(const Key('cxSet_privacy')));
    await tester.tap(find.byKey(const Key('cxSet_privacy')));
    await settle(tester, frames: 8);
    await tester.ensureVisible(find.byKey(const Key('cxPriv_strangerCalls')));
    await tester.pump();
    expect(find.text('Cho người lạ nhắn tin'), findsOneWidget);
    await tester.tap(find.byKey(const Key('cxPrivSwitch_strangerMessages')));
    await settle(tester);
    expect(api.privacy.allowStrangerMessages, isFalse);
    expect(api.calls, contains('updateAccountPrivacy:allowStrangerMessages'));
    await tester.tap(find.byKey(const Key('cxPriv_birthday')));
    await settle(tester);
    await tester.tap(find.text('Ngày, tháng và năm').last);
    await settle(tester);
    expect(api.privacy.birthdayVisibility, ConnectBirthdayVisibility.full);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Danh bạ máy: bạn bè → Nhắn tin; có dùng mà chưa bạn → Kết bạn (gửi lời mời theo số); chưa dùng → Mời', (tester) async {
    final backend = await setUpConnectEnv();
    final p = personalTestController(backend);
    p.server
      ..reply('POST $_p/contacts/match', {
        'matches': [
          {'phone': '0366820736', 'displayName': 'Trần Thị Lan', 'connected': true, 'friend': true},
          {'phone': '0912000111', 'displayName': 'Anh Lạ', 'connected': false, 'friend': false},
        ],
      })
      ..reply('POST $_p/friends/requests', {'status': 'sent', 'requestId': 'fr-1'});
    PersonalContactBook.status = () async => PersonalBookAccess.granted;
    PersonalContactBook.read = () async => [(name: 'Lan', phone: '0366820736'), (name: 'Anh Lạ', phone: '0912000111'), (name: 'Chú Ba', phone: '0987654321')];
    addTearDown(PersonalContactBook.reset);
    await setScreen(tester, width: 360, height: 900);
    final auth = TestAuth();
    await auth.addWalletSession(kTestSession);
    await tester.pumpWidget(wrapApp(auth: auth, home: CustomerShell(personal: p.controller)));
    await settle(tester, frames: 12);
    await tester.tap(find.byKey(const Key('customerTab_contacts')));
    await settle(tester);
    await tester.tap(find.text('Danh bạ máy'));
    await settle(tester, frames: 12);
    expect(find.byKey(const Key('bookChat_0366820736')), findsOneWidget);
    expect(find.byKey(const Key('bookAdd_0912000111')), findsOneWidget);
    expect(find.byKey(const Key('bookInvite_0987654321')), findsOneWidget);
    await tester.tap(find.byKey(const Key('bookAdd_0912000111')));
    await settle(tester, frames: 8);
    final req = p.server.requests.lastWhere((r) => r.method == 'POST' && r.path == '$_p/friends/requests');
    expect((req.body as Map)['phone'], '0912000111');
    expect(find.descendant(of: find.byKey(const Key('bookAdd_0912000111')), matching: find.text('Đã mời')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  group('sinh nhật', () {
    testWidgets('Chat: dải "Hôm nay là sinh nhật của Lan" · Gửi lời chúc mở chat có câu soạn sẵn; đóng thì ẩn trong ngày', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await pumpShell(tester, birthdays: {
        'today': [_birthday('pa-lan', 'Trần Thị Lan', conv: 'pc-lan')],
        'upcoming': [_birthday('pa-tuan', 'Lê Tuấn', day: 9)],
      });
      expect(find.byKey(const Key('birthdayBanner')), findsOneWidget);
      expect(find.text('Hôm nay là sinh nhật của Trần Thị Lan'), findsOneWidget);
      await tester.tap(find.byKey(const Key('birthdayBannerWish')));
      await settle(tester, frames: 12);
      expect(find.byType(ChatThreadScreen), findsOneWidget);
      final field = tester.widget<TextField>(find.byKey(const Key('chatComposerField')));
      expect(field.controller!.text, 'Chúc mừng sinh nhật Trần Thị Lan!');
      Navigator.of(tester.element(find.byType(ChatThreadScreen))).pop();
      await settle(tester, frames: 8);
      await tester.tap(find.byKey(const Key('birthdayBannerClose')));
      await settle(tester);
      expect(find.byKey(const Key('birthdayBanner')), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Danh bạ › Bạn bè › Sinh nhật: Hôm nay (Gửi lời chúc), Sắp tới; chưa có chat thì mở bằng mã bạn', (tester) async {
      final s = await pumpShell(
        tester,
        birthdays: {
          'today': [_birthday('pa-tuan', 'Lê Tuấn')],
          'upcoming': [_birthday('pa-lan', 'Trần Thị Lan', conv: 'pc-lan', day: 20)],
        },
      );
      await tester.tap(find.byKey(const Key('customerTab_contacts')));
      await settle(tester);
      expect(find.byKey(const Key('contactsBirthdays')), findsOneWidget);
      expect(find.text('Hôm nay: Lê Tuấn'), findsOneWidget);
      await tester.tap(find.byKey(const Key('contactsBirthdays')));
      await settle(tester, frames: 8);
      expect(find.text('Hôm nay'), findsOneWidget);
      expect(find.text('Sắp tới'), findsOneWidget);
      expect(find.byKey(const Key('birthday_pa-lan')), findsOneWidget);
      await tester.tap(find.byKey(const Key('birthdayWish_pa-tuan')));
      await settle(tester, frames: 12);
      expect(s.server.requests.any((r) => r.method == 'POST' && r.path == '$_p/friends/pa-tuan/chat'), isTrue, reason: 'chưa có chat: mở bằng mã bạn');
      expect(tester.widget<TextField>(find.byKey(const Key('chatComposerField'))).controller!.text, 'Chúc mừng sinh nhật Lê Tuấn!');
      expect(tester.takeException(), isNull);
    });

    testWidgets('thông báo đẩy connect.notice kind birthday: mở đúng chat 1-1', (tester) async {
      await pumpShell(tester);
      final link = ConnectLink.fromPushData({'type': 'connect.notice', 'kind': 'birthday', 'tenantCode': 'ca-nhan', 'conversationId': 'pc-lan'});
      expect(link?.conversationId, 'pc-lan');
      ConnectLinkInbox.pending.value = link;
      await settle(tester, frames: 14);
      expect(find.byType(ChatThreadScreen), findsOneWidget);
      expect(find.text('Tối nay đi ăn nhé'), findsWidgets);
    });
  });

  group('tự đăng ký (không cần lời mời)', () {
    ({ConnectSignupApi api, FakeConnectServer server}) fakeSignup() {
      final server = FakeConnectServer()
        ..reply('POST /api/connect/v1/account/signup/check', {'available': true, 'phone': '0901234567'})
        ..reply('POST /api/connect/v1/account/signup/start', {'signupId': 'su-1', 'emailMasked': 'ng***@gmail.com', 'expiresIn': 600, 'resendAfterSeconds': 60})
        ..reply('POST /api/connect/v1/account/signup/complete', {
          'accessToken': 'cid1.new',
          'refreshToken': 'r.new',
          'accessExpiresAt': '2099-01-01T00:00:00Z',
          'account': {'id': 'acc-new', 'displayName': 'Nguyễn Văn An', 'phone': '+84901234567', 'fullName': 'Nguyễn Văn An', 'dateOfBirth': '1995-05-20'},
          'companies': <Object>[],
          'session': {'accessToken': 'cx1.personal', 'profile': {'id': 'pa-new', 'displayName': 'Nguyễn Văn An', 'tenantCode': 'ca-nhan', 'tenantName': 'Cá nhân'}},
        });
      final api = ConnectSignupApi(client: ConnectApiClient(access: const _NoSession(), dio: server.dio('https://connect.test')));
      return (api: api, server: server);
    }

    testWidgets('3 bước: số → họ tên, ngày sinh, mật khẩu, email, đồng ý → mã email 6 số → vào thẳng Chat', (tester) async {
      final backend = await setUpConnectEnv();
      final f = fakeSignup();
      await setScreen(tester, width: 360, height: 1100);
      final auth = TestAuth();
      final service = ConnectAccountService(auth: auth, api: MockConnectAccountApi(backend));
      await tester.pumpWidget(wrapApp(auth: auth, home: ConnectSignupScreen(api: f.api, service: service)));
      await settle(tester);
      expect(find.byKey(const Key('signupStep_1')), findsOneWidget);
      await tester.enterText(find.byKey(const Key('signupPhone')), '0901 234 567');
      await tester.tap(find.byKey(const Key('signupPhoneNext')));
      await settle(tester, frames: 8);
      expect(find.byKey(const Key('signupStep_2')), findsOneWidget);
      await tester.enterText(find.byKey(const Key('signupName')), 'Nguyễn Văn An');
      await tester.tap(find.byKey(const Key('signupBirthday')));
      await settle(tester);
      expect(find.byKey(const Key('cxDateYear')), findsOneWidget, reason: 'bảng chọn ngày của app');
      await tester.tap(find.byKey(const Key('cxDateDone')));
      await settle(tester);
      await tester.enterText(find.descendant(of: find.byKey(const Key('signupPassword')), matching: find.byType(TextField)), 'MatKhau@123');
      await tester.enterText(find.descendant(of: find.byKey(const Key('signupConfirm')), matching: find.byType(TextField)), 'MatKhau@123');
      await tester.enterText(find.byKey(const Key('signupEmail')), 'an@gmail.com');
      await tester.ensureVisible(find.byKey(const Key('signupTerms')));
      await tester.pump();
      await tester.tap(find.descendant(of: find.byKey(const Key('signupTerms')), matching: find.byType(Checkbox)));
      await tester.pump();
      await tester.ensureVisible(find.byKey(const Key('signupStart')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('signupStart')));
      await settle(tester, frames: 8);
      final start = f.server.requests.lastWhere((r) => r.path.endsWith('/signup/start'));
      final body = start.body as Map;
      expect(body['phone'], '0901234567');
      expect(body['fullName'], 'Nguyễn Văn An');
      expect(body['dateOfBirth'], matches(RegExp(r'^\d{4}-\d{2}-\d{2}$')));
      expect(body['email'], 'an@gmail.com');
      expect(body['acceptTermsVersion'], isNotEmpty);
      expect(find.byKey(const Key('signupStep_3')), findsOneWidget);
      expect(find.textContaining('ng***@gmail.com'), findsOneWidget);
      expect(find.textContaining('Gửi lại mã sau'), findsOneWidget);
      final box = tester.widget<Container>(find.byKey(const ValueKey('otpBox0')));
      expect(((box.decoration! as BoxDecoration).border! as Border).top.color, ConnectCustomerTheme.accentStrong, reason: 'ô mã theo màu doanh nghiệp');
      await tester.enterText(find.descendant(of: find.byKey(const Key('signupCode')), matching: find.byType(TextField)), '123456');
      await settle(tester, frames: 8);
      expect((f.server.requests.lastWhere((r) => r.path.endsWith('/signup/complete')).body as Map)['code'], '123456');
      expect(auth.customerAccount?.accountId, 'acc-new');
      expect(auth.customerWallet.any((w) => w.tenantCode == 'ca-nhan'), isFalse, reason: 'phiên vùng Cá nhân không vào ví doanh nghiệp');
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('số đã có tài khoản: câu máy chủ + nút Đăng nhập / Quên mật khẩu; số nhân viên: câu máy chủ', (tester) async {
      final backend = await setUpConnectEnv();
      final f = fakeSignup();
      f.server.reply('POST /api/connect/v1/account/signup/check', {
        'available': false,
        'phone': '0901234567',
        'reason': 'phone_taken',
        'message': 'Số điện thoại này đã có tài khoản. Đăng nhập hoặc dùng Quên mật khẩu.',
      });
      await setScreen(tester, width: 360, height: 900);
      final auth = TestAuth();
      await tester.pumpWidget(wrapApp(auth: auth, home: ConnectSignupScreen(api: f.api, service: ConnectAccountService(auth: auth, api: MockConnectAccountApi(backend)))));
      await settle(tester);
      await tester.enterText(find.byKey(const Key('signupPhone')), '0901234567');
      await tester.tap(find.byKey(const Key('signupPhoneNext')));
      await settle(tester, frames: 6);
      expect(find.text('Số điện thoại này đã có tài khoản. Đăng nhập hoặc dùng Quên mật khẩu.'), findsOneWidget);
      expect(find.byKey(const Key('signupLogin')), findsOneWidget);
      expect(find.byKey(const Key('signupForgot')), findsOneWidget);

      f.server.reply('POST /api/connect/v1/account/signup/check', {
        'available': false,
        'phone': '0901234567',
        'reason': 'phone_staff',
        'message': 'Số này thuộc nhân viên ERP. Đăng nhập bằng tài khoản ERP.',
      });
      await tester.tap(find.byKey(const Key('signupPhoneNext')));
      await settle(tester, frames: 6);
      expect(find.text('Số này thuộc nhân viên ERP. Đăng nhập bằng tài khoản ERP.'), findsOneWidget);
      expect(find.byKey(const Key('signupLogin')), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });
}
