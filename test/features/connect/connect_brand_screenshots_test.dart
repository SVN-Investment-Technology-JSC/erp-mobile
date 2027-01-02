// Ảnh chụp màn KHÁCH ERP Connect theo màu ERP của từng doanh nghiệp (390×844): danh sách doanh nghiệp, danh sách kênh, khung chat có thẻ
// đơn hàng + thẻ đợt thanh toán — SAVINA (đã chỉnh giao diện, màu nhấn #8eceff) và POSOTEC (mặc định ERP). Mặc định BỎ QUA (ảnh phụ thuộc
// font máy); chạy khi cần duyệt giao diện:
//   flutter test test/features/connect/connect_brand_screenshots_test.dart --dart-define=CONNECT_BRAND_SCREENSHOTS=true --update-goldens
// Ảnh ra ở test/features/connect/screenshots/brand/ (không commit).
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/core/i18n/app_i18n.dart';
import 'package:power_quality_analysis/core/theme/web_theme/connect_customer_palette.dart';
import 'package:power_quality_analysis/features/auth/presentation/providers/auth_provider.dart';
import 'package:power_quality_analysis/features/call/domain/call_accept_logic.dart';
import 'package:power_quality_analysis/features/call/domain/call_models.dart';
import 'package:power_quality_analysis/features/call/domain/call_room.dart';
import 'package:power_quality_analysis/features/call/presentation/call_service.dart';
import 'package:power_quality_analysis/features/call/presentation/screens/call_screen.dart';
import 'package:power_quality_analysis/features/connect/call/connect_customer_call_view.dart';
import 'package:power_quality_analysis/features/connect/call/connect_goi_hop_api.dart';
import 'package:power_quality_analysis/features/connect/data/connect_brand_themes.dart';
import 'package:power_quality_analysis/features/chat/presentation/providers/chat_provider.dart';
import 'package:power_quality_analysis/features/chat/presentation/screens/chat_thread_screen.dart';
import 'package:power_quality_analysis/features/connect/data/mock/mock_connect_backend.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_crm_models.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_models.dart';
import 'package:power_quality_analysis/features/connect/presentation/shell/customer_shell.dart';
import 'package:provider/provider.dart';

import '../call/call_connect_flow_test.dart' show CallFlow, connectOk;
import '../call/call_controller_test.dart' show me;
import 'connect_brand_theme_test.dart' show kSavinaVars;
import 'connect_test_support.dart';

const bool _enabled = bool.fromEnvironment('CONNECT_BRAND_SCREENSHOTS');

Future<void> _loadFonts() async {
  Future<ByteData> file(String path) async => ByteData.sublistView(await File(path).readAsBytes());
  final vn = FontLoader('BeVietnamPro');
  for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
    vn.addFont(file('assets/fonts/BeVietnamPro-$w.ttf'));
  }
  await vn.load();
  final pubCache = Platform.environment['PUB_CACHE'] ?? '${Platform.environment['HOME']}/.pub-cache';
  final lucideDir = Directory('$pubCache/hosted/pub.dev').listSync().whereType<Directory>().where((d) => d.path.contains('lucide_icons_flutter-')).last;
  final lucide = FontLoader('packages/lucide_icons_flutter/Lucide')..addFont(file('${lucideDir.path}/assets/lucide.ttf'));
  await lucide.load();
  final flutterRoot = Platform.environment['FLUTTER_ROOT'] ?? '/home/tho/flutter-3.41';
  final icons = FontLoader('MaterialIcons')..addFont(file('$flutterRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf'));
  await icons.load();
}

Widget _app(AuthProvider auth, Widget home) => MultiProvider(
  key: UniqueKey(),
  providers: [
    ChangeNotifierProvider<AuthProvider>.value(value: auth),
    ChangeNotifierProvider<ChatProvider>.value(value: FakeChatProvider()),
    ChangeNotifierProvider<AppI18n>.value(value: AppI18n.instance),
  ],
  child: MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: ThemeData(useMaterial3: true, fontFamily: 'BeVietnamPro'),
    home: home,
  ),
);

const _savina = CustomerSession(accountId: 'cust-1', displayName: 'Phạm Quốc Khách', tenantCode: 'demo', tenantName: 'SAVINA', accessToken: 'tok');
const _posotec = CustomerSession(accountId: 'cust-abc-1', displayName: 'Phạm Quốc Khách', tenantCode: 'abc', tenantName: 'POSOTEC', accessToken: 'tok-abc');

/// Hội thoại có thẻ đợt thanh toán (mẫu: "Đợt thanh toán 2/3 · HĐ-2611-021 · Chờ xác nhận · [Xác nhận] [Yêu cầu sửa]") và thẻ đơn hàng.
void _seedCards(MockConnectBackend b, String tenant, String conversationId, String staffId, String meId) {
  b.append(tenant, conversationId, staffId, 'Em gửi anh tiến độ đơn hàng ạ.');
  b.append(
    tenant,
    conversationId,
    staffId,
    'Đơn hàng SO-1042',
    erpCard: ConnectErpCardData(
      source: 'crm.order',
      recordId: 'o-1042',
      code: 'SO-1042',
      title: 'Tủ điện tổng MSB',
      icon: 'package',
      lines: const ['12 mặt hàng · 45.600.000 ₫', 'Phụ trách: Nguyễn Hữu Tài'],
      statusLabel: 'Đang giao',
      statusTone: 'info',
      stages: const [
        ConnectErpCardStage(label: 'Đặt hàng', state: 'done'),
        ConnectErpCardStage(label: 'Ký HĐ', state: 'done'),
        ConnectErpCardStage(label: 'Giao hàng', state: 'current'),
        ConnectErpCardStage(label: 'Hoàn tất', state: 'todo'),
      ],
      customerPath: '/$tenant/don-hang/o-1042',
    ).toJson(),
  );
  b.append(tenant, conversationId, staffId, 'Chào anh, em gửi đợt thanh toán 2 để anh xác nhận ạ.');
  b.append(
    tenant,
    conversationId,
    staffId,
    'Đợt thanh toán 2/3',
    erpCard: const ConnectErpCardData(
      source: 'crm.payment_term',
      recordId: 't-o-1042-2',
      code: 'Đợt thanh toán 2/3',
      title: 'HĐ-2611-021',
      icon: 'receipt',
      lines: ['245.000.000 ₫', 'Hợp đồng: HĐ-2611-021', 'Hạn: 30/12/2026'],
      statusLabel: 'Chờ xác nhận',
      statusTone: 'success',
      actions: [
        ConnectErpCardAction(id: 'confirm', label: 'Xác nhận', audience: 'customer'),
        ConnectErpCardAction(id: 'request_change', label: 'Yêu cầu sửa', style: 'secondary', audience: 'customer', needsNote: true),
      ],
    ).toJson(),
  );
  b.append(tenant, conversationId, meId, 'Anh xác nhận rồi nhé.');
}

void main() {
  connectTestSetUpAll();
  setUpAll(() async {
    if (_enabled) await _loadFonts();
  });

  testWidgets('ảnh màn khách theo màu doanh nghiệp (390×844)', (tester) async {
    final backend = await setUpConnectEnv();
    backend.brandThemes['demo'] = kSavinaVars; // SAVINA đã chỉnh giao diện; POSOTEC (abc) chưa chỉnh = mặc định ERP.
    _seedCards(backend, 'demo', 'conv-direct', MockConnectBackend.staffId, 'cust-1');
    _seedCards(backend, 'abc', 'conv-abc-1', 'abc-staff-1', 'cust-abc-1');
    debugDisableShadows = false;
    // Nút ghi âm của khung chat gọi plugin `record` (không có trong test).
    const recorder = MethodChannel('com.llfbandit.record/messages');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(recorder, (_) async => null);
    addTearDown(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(recorder, null));
    attachFakeCalls(me: 'cust-1');
    await setScreen(tester, width: 390, height: 844);
    Future<void> shot(String name) async {
      await settle(tester, frames: 12);
      await expectLater(find.byType(MaterialApp).first, matchesGoldenFile('screenshots/brand/$name.png'));
    }

    final auth = TestAuth();
    await auth.addWalletSession(_savina);
    await auth.addWalletSession(_posotec, activate: false);
    await tester.pumpWidget(_app(auth, const CustomerShell(initialTab: CustomerTab.chat)));
    await shot('01_danh_sach_doanh_nghiep');

    Future<void> openChat(String tenant, String staffName, String prefix) async {
      await tester.tap(find.byKey(Key('company_$tenant')));
      await shot('${prefix}_kenh');
      await tester.tap(find.descendant(of: find.byKey(const Key('customerThreads')), matching: find.textContaining(staffName)).first);
      await settle(tester, frames: 12);
      expect(find.byType(ChatThreadScreen), findsOneWidget);
      await shot('${prefix}_chat_the_don_dot_thanh_toan');
      Navigator.of(tester.element(find.byType(ChatThreadScreen))).pop();
      await settle(tester, frames: 10);
      await tester.tap(find.byKey(const Key('cxBack')));
      await settle(tester, frames: 8);
    }

    await openChat('demo', 'Nguyễn Văn An', '02_savina');
    await openChat('abc', 'Lê Văn Kho', '03_posotec');
    debugDisableShadows = true;
  }, skip: !_enabled);

  testWidgets('ảnh màn đang gọi của khách — SAVINA (390×844)', (tester) async {
    await setUpConnectEnv();
    ConnectBrandThemes.instance.seed('savina', CxPalette.fromVars(kSavinaVars));
    ConnectBrandThemes.instance.fetcher = (_) async => kSavinaVars;
    ConnectNetworkType.override = () => Stream.value('wifi');
    ConnectGoiHop.customerOverride = null;
    addTearDown(() {
      ConnectNetworkType.override = null;
      CallService.instance.debugUseController(null);
    });
    debugDisableShadows = false;
    await setScreen(tester, width: 390, height: 844);
    late CallFlow f;
    await tester.runAsync(() async {
      f = CallFlow(scripts: [connectOk])
        ..nextRemotes = [const CallParticipantView(identity: 'staff-tai', name: 'Nguyễn Hữu Tài', isLocal: false, micOn: true, micPublished: true, mediaConnected: true, audioReceiving: true, quality: CallNetworkQuality.good)];
      await f.startCall();
      f.controller.onState(CallState.tryParse({
        'callId': 'c1',
        'media': 'audio',
        'initiatorId': me,
        'hostId': 'staff-tai',
        'mode': 'pair',
        'status': 'active',
        'participants': [
          {'userId': me, 'status': 'joined'},
          {'userId': 'staff-tai', 'status': 'joined'},
        ],
        'maxParticipants': 8,
        'startedAt': DateTime.now().toUtc().toIso8601String(),
        'answeredAt': DateTime.now().subtract(const Duration(seconds: 24)).toUtc().toIso8601String(),
        'connect': {
          'conversationId': 'conv-1',
          'customerId': me,
          'customerName': 'Phạm Quốc Khách',
          'staffName': 'Nguyễn Hữu Tài',
          'callerType': 'customer',
          'tenantCode': 'savina',
          'businessName': 'SAVINA',
          'group': false,
          'conversationKind': 'direct',
          'customerIds': [me],
          'names': {'staff-tai': 'Nguyễn Hữu Tài'},
        },
      })!);
    });
    CallService.instance.debugUseController(f.controller, customer: true);
    await tester.pumpWidget(_app(TestAuth(), const CallScreen()));
    await tester.pump();
    expect(find.byKey(const Key('connectCustomerCallView')), findsOneWidget);
    // Bật loa ngoài để thấy nút đang bật theo màu nhấn của SAVINA.
    if (!f.controller.prefs.speakerOn) await tester.tap(find.byKey(const Key('connectCallSpeaker')));
    await settle(tester, frames: 4);
    await expectLater(find.byType(MaterialApp).first, matchesGoldenFile('screenshots/brand/04_savina_dang_goi.png'));
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(() async {
      f.controller.dispose();
      await Future<void>.delayed(const Duration(milliseconds: 20));
    });
    debugDisableShadows = true;
  }, skip: !_enabled);
}
