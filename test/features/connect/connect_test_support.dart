import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/connect/data/connect_extensions.dart';
import 'package:power_quality_analysis/features/connect/data/connect_work_api.dart';
import 'package:power_quality_analysis/features/connect/presentation/auth/connect_email_gate.dart';
import 'package:power_quality_analysis/core/i18n/app_i18n.dart';
import 'package:power_quality_analysis/core/storage/secure_key_value_store.dart';
import 'package:power_quality_analysis/core/storage/session_vault.dart';
import 'package:power_quality_analysis/features/auth/presentation/providers/auth_provider.dart';
import 'package:power_quality_analysis/features/chat/data/models/chat_models.dart';
import 'package:power_quality_analysis/features/chat/data/services/chat_list_tab_memory.dart';
import 'package:power_quality_analysis/features/chat/presentation/providers/chat_provider.dart';
import 'package:power_quality_analysis/features/chat/presentation/widgets/components/chat_internal_view.dart';
import 'package:power_quality_analysis/core/theme/web_theme/connect_customer_palette.dart';
import 'package:power_quality_analysis/features/connect/data/connect_brand_themes.dart';
import 'package:power_quality_analysis/features/connect/data/connect_services.dart';
import 'package:power_quality_analysis/features/connect/data/mock/mock_connect_backend.dart';
import 'package:power_quality_analysis/features/call/domain/call_api.dart';
import 'package:power_quality_analysis/features/call/domain/call_controller.dart';
import 'package:power_quality_analysis/features/call/domain/call_models.dart';
import 'package:power_quality_analysis/features/call/presentation/call_service.dart';
import 'package:power_quality_analysis/features/connect/call/connect_call_log.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_models.dart';
import 'package:power_quality_analysis/features/connect/data/api/connect_account_api.dart';
import 'package:power_quality_analysis/features/connect/data/connect_biometric.dart';
import 'package:power_quality_analysis/features/connect/presentation/auth/connect_qr_scanner.dart';
import 'package:power_quality_analysis/features/connect/presentation/auth/connect_biometric_offer.dart';
import 'package:power_quality_analysis/features/connect/presentation/auth/connect_claim.dart';
import 'package:power_quality_analysis/features/connect/presentation/inbox/connect_case_banner.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// AuthProvider cho test: không đọc kho lưu, quyền/loại phiên chỉnh được.
class TestAuth extends AuthProvider {
  TestAuth({this.staff = false, this.grants = const {}, this.uid = 'staff-1'});

  final bool staff;
  final Set<String> grants;
  final String uid;

  @override
  Future<void> init() async {}

  @override
  bool get isLoggedIn => staff;

  @override
  String? get userId => staff ? uid : null;

  @override
  bool hasTenantAction(String action) => grants.contains(action);

  @override
  bool get canManageTenant => false;
}

class FakeChatProvider extends ChatProvider {
  int loadPeopleCalls = 0;
  int loadAliasesCalls = 0;

  @override
  void init() {}

  @override
  Future<void> loadPeople({bool force = false}) async => loadPeopleCalls++;

  @override
  Future<void> loadAliases() async => loadAliasesCalls++;

  @override
  Future<void> loadPresence({bool silent = false}) async {}

  @override
  Future<void> loadConversations({bool silent = false}) async {}
}

/// ChatProvider giả có sẵn hội thoại nội bộ / nhân sự / số chưa đọc (danh sách chat nội bộ, ảnh chụp).
class SeededChatProvider extends FakeChatProvider {
  SeededChatProvider({this.seededConversations = const [], this.seededPeople = const [], this.seededUnread = 0});

  final List<ChatConversation> seededConversations;
  final List<ChatPerson> seededPeople;
  final int seededUnread;

  @override
  List<ChatConversation> get conversations => seededConversations;

  @override
  List<ChatPerson> get people => seededPeople;

  @override
  int get unreadTotal => seededUnread;
}

/// Ghi lại MỌI lần mở kết nối HTTP của app (thay `HttpOverrides.global`), để chứng minh "không gọi API ERP".
class RecordingHttpOverrides extends HttpOverrides {
  final List<String> requests = [];

  @override
  HttpClient createHttpClient(SecurityContext? context) => _RecordingClient(requests);
}

class _RecordingClient implements HttpClient {
  _RecordingClient(this.log);
  final List<String> log;

  @override
  dynamic noSuchMethod(Invocation invocation) {
    final name = invocation.memberName.toString();
    if (name.contains('open') || name.contains('get') || name.contains('post') || name.contains('put') ||
        name.contains('delete') || name.contains('patch') || name.contains('head')) {
      log.add('$name ${invocation.positionalArguments.join(' ')}');
      return Future<HttpClientRequest>.error(const SocketException('blocked by test'));
    }
    return null;
  }
}

const CustomerSession kTestSession = CustomerSession(
  accountId: 'cust-1',
  displayName: 'Phạm Quốc Khách',
  tenantCode: 'demo',
  tenantName: 'Công ty Demo',
  accessToken: 'tok',
);

const CustomerSession kTestSessionAbc = CustomerSession(
  accountId: 'cust-abc-1',
  displayName: 'Phạm Quốc Khách',
  tenantCode: 'abc',
  tenantName: 'ABC Logistics',
  accessToken: 'tok-abc',
);

/// Sinh trắc học giả: [available] = máy có Face ID / vân tay; [accept] = người dùng xác thực thành công.
class FakeBiometric implements ConnectBiometricAuthenticator {
  FakeBiometric({this.available = false, this.accept = true, this.kind = ConnectBiometricKind.fingerprint});
  bool available;
  bool accept;
  ConnectBiometricKind kind;
  int prompts = 0;

  @override
  Future<ConnectBiometricSupport> support() async => ConnectBiometricSupport(available: available, kind: kind);

  @override
  Future<bool> authenticate(String reason) async {
    prompts++;
    return accept;
  }
}

Finder _inner(String key) => find.descendant(of: find.byKey(Key(key)), matching: find.byType(TextField), matchRoot: true);

Future<void> _tapKey(WidgetTester tester, String key, {int frames = 8}) async {
  final f = find.byKey(Key(key));
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.tap(f);
  await settle(tester, frames: frames);
}

int _invitePhoneSeq = 0;

/// Số di động giả chưa có tài khoản (mỗi lần gọi một số mới).
String freshInvitePhone() => '09${(12000000 + ++_invitePhoneSeq).toString().padLeft(8, '0')}';

/// Từ màn mời (màn 1): "Tiếp tục" → "Xác nhận số điện thoại" ([phone], bỏ qua khi lời mời gắn sẵn số).
Future<void> openPasswordStep(WidgetTester tester, {String? phone}) async {
  await _tapKey(tester, 'inviteContinue');
  if (find.byKey(const Key('invitePhone')).evaluate().isNotEmpty) await tester.enterText(_inner('invitePhone'), phone ?? freshInvitePhone());
  await _tapKey(tester, 'invitePhoneSubmit', frames: 10);
}

/// Luồng vào bằng link (24/12): xác nhận số → số MỚI: đặt mật khẩu 2 lần (+ tên khi lời mời chưa điền sẵn) + đồng ý thoả thuận → vào chat.
/// Không còn đường "vào nhanh không cần tài khoản".
Future<void> enterInviteAsNewAccount(WidgetTester tester, {String? phone, String? name, String password = 'matkhau123', String email = 'khach@example.com', int frames = 14}) async {
  await openPasswordStep(tester, phone: phone);
  if (name != null && find.byKey(const Key('regName')).evaluate().isNotEmpty) await tester.enterText(_inner('regName'), name);
  await tester.enterText(_inner('regEmail'), email);
  await tester.enterText(_inner('regPassword'), password);
  await tester.enterText(_inner('regConfirm'), password);
  await _tapKey(tester, 'accountTerms');
  await _tapKey(tester, 'regSubmit', frames: 10);
  await completeRecoveryEmail(tester, frames: frames);
}

/// Bước "Email khôi phục" sau khi tạo tài khoản: nhập mã 6 số của bản giả ([MockConnectRecoveryApi], mã `123456`) → Xác nhận.
Future<void> completeRecoveryEmail(WidgetTester tester, {String code = '123456', int frames = 14}) async {
  await settle(tester);
  final field = find.descendant(of: find.byKey(const Key('recoveryEmailCode')), matching: find.byType(TextField));
  if (field.evaluate().isEmpty) return;
  await tester.enterText(field, code);
  await settle(tester, frames: 4);
  if (find.byKey(const Key('recoveryEmailVerify')).evaluate().isNotEmpty) await _tapKey(tester, 'recoveryEmailVerify', frames: frames);
  await settle(tester, frames: frames);
}

/// Hàm nhận mã của ô camera giả đang hiện (gọi để giả lập quét QR).
ValueChanged<String>? fakeCameraScan;

/// Gọi ở đầu `main()`: nạp bản dịch MỘT lần (rootBundle cần chạy ngoài FakeAsync của testWidgets).
void connectTestSetUpAll() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await AppI18n.instance.init();
  });
}

/// Chuẩn bị môi trường test kênh khách: kho an toàn trong bộ nhớ, prefs rỗng, bản dịch tiếng Việt, mock backend mới.
Future<MockConnectBackend> setUpConnectEnv({Map<String, Object> prefs = const {}}) async {
  SharedPreferences.setMockInitialValues(prefs);
  SessionVault.resetForTest(InMemorySecureKeyValueStore());
  final backend = MockConnectBackend();
  ConnectServices.instance.useMock(backend);
  // Camera thật cần plugin native: test dùng ô giả; [fakeCameraScan] giả lập quét được mã.
  ConnectScanners.cameraBuilder = (context, {required onCode, required active}) {
    fakeCameraScan = onCode;
    return const ColoredBox(key: Key('fakeCamera'), color: Colors.black);
  };
  ConnectCaseBanner.actionsUnsupported = false;
  // Lời nhắc "Tạo tài khoản…" và gợi ý Face ID / vân tay có test riêng; các luồng khác vào thẳng như cũ (máy test "không có" sinh trắc học).
  ConnectClaimBanner.enabled = false;
  ConnectAccountApis.debugOverride = null;
  ConnectAccountBiometric.authenticator = FakeBiometric();
  ConnectBiometricOffer.cancelPending();
  ConnectCallLog.instance.resetForTest();
  ConnectEmailGate.reset();
  ConnectExtensions.reset();
  ConnectWork.reset();
  ChatListTabMemory.resetForTest();
  // Màu ERP theo doanh nghiệp (màn khách): bắt đầu mỗi test từ mặc định ERP, không mang bảng màu của test trước.
  ConnectBrandThemes.instance
    ..clear()
    ..fetcher = null;
  CxPaletteRuntime.reset();
  return backend;
}

Widget wrapApp({required AuthProvider auth, required Widget home, FakeChatProvider? chat}) {
  return MultiProvider(
    key: UniqueKey(),
    providers: [
      ChangeNotifierProvider<AuthProvider>.value(value: auth),
      ChangeNotifierProvider<ChatProvider>.value(value: chat ?? FakeChatProvider()),
      ChangeNotifierProvider<AppI18n>.value(value: AppI18n.instance),
    ],
    child: MaterialApp(home: home),
  );
}

Future<void> setScreen(WidgetTester tester, {required double width, double height = 800, double keyboard = 0}) async {
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = Size(width, height);
  tester.view.viewInsets = FakeViewPadding(bottom: keyboard);
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
    tester.view.resetViewInsets();
  });
}

/// Đợi các future/timer ngắn của mock (không dùng pumpAndSettle vì có timer lặp).
Future<void> settle(WidgetTester tester, {int frames = 6}) async {
  for (var i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 60));
  }
}

/// Vỏ khách (02/01/2027): nhật ký cuộc gọi nằm ở Cài đặt › Cuộc gọi (như tab "Cá nhân" của Zalo).
Future<void> openCustomerCalls(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('customerTab_settings')));
  await settle(tester);
  await tester.tap(find.byKey(const Key('cxSet_callLog')));
  await settle(tester);
}

class _NoCallApi implements CallApi {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Gắn một bộ điều khiển cuộc gọi giả vào `CallService` (không socket/push): [enabled] = máy chủ `calls/config.enabled`.
/// Tự gỡ khi test xong.
CallController attachFakeCalls({required String me, bool customer = true, bool enabled = true}) {
  final c = CallController(me: me, api: _NoCallApi(), createRoom: (_) => throw UnimplementedError());
  c.setConfig(CallConfig(enabled: enabled, maxParticipants: 2));
  CallService.instance.debugUseController(c, customer: customer);
  addTearDown(() {
    CallService.instance.debugUseController(null);
    c.dispose();
  });
  return c;
}

/// Danh sách khách của nhân viên (tab Khách hàng của khung Chat, có bộ lọc Của tôi / Chờ nhận / Tất cả / Đã xong) — thay cho màn
/// Khách hàng riêng đã bỏ. Dòng khách có khoá `connectChatRow_<mã hội thoại>`.
Future<void> pumpStaffCustomers(WidgetTester tester, AuthProvider auth, {FakeChatProvider? chat, int frames = 10}) async {
  await ChatListTabMemory.select(ChatListTab.customers);
  await tester.pumpWidget(wrapApp(auth: auth, chat: chat, home: const Scaffold(body: ChatInternalView(tab: ChatListTab.customers))));
  await settle(tester, frames: frames);
}

Key customerRow(String conversationId) => Key('connectChatRow_$conversationId');

/// Thanh đầu khung chat chỉ còn tên + Gọi + Video + "⋯": mở "⋯" rồi bấm mục [itemKey] (vd. `chatTools-info`, `chatToolsSearch`).
Future<void> tapChatTool(WidgetTester tester, String itemKey, {int frames = 10}) async {
  await tester.tap(find.byKey(const Key('chatToolsMenu')));
  await settle(tester);
  await tester.tap(find.byKey(Key(itemKey)));
  await settle(tester, frames: frames);
}
