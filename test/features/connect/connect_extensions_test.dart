import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/chat/data/services/chat_draft_store.dart';
import 'package:power_quality_analysis/features/chat/presentation/screens/chat_thread_screen.dart';
import 'package:power_quality_analysis/features/connect/data/connect_crm_services.dart';
import 'package:power_quality_analysis/features/connect/data/connect_extensions.dart';
import 'package:power_quality_analysis/features/connect/data/connect_services.dart';
import 'package:power_quality_analysis/features/connect/data/connect_work_api.dart';
import 'package:power_quality_analysis/features/connect/data/mock/mock_connect_backend.dart';
import 'package:power_quality_analysis/features/connect/data/mock/mock_connect_crm.dart';
import 'package:power_quality_analysis/features/connect/presentation/chat_list/connect_customer_tools.dart';
import 'package:power_quality_analysis/features/connect/presentation/crm/connect_erp_profile_section.dart';
import 'package:power_quality_analysis/features/connect/presentation/inbox/connect_staff_thread.dart';
import 'package:power_quality_analysis/features/connect/presentation/work/connect_work_hub.dart';

import 'connect_test_support.dart';
import 'connect_work_ui_test.dart' show FakeWorkRepository;

/// Phần mở rộng của Connect (02/01/2027, mặc định TẮT): `capabilities.work` (⚡ Biến thành…, Hub "Liên kết từ chat", thẻ phiếu) và
/// `capabilities.sales` (hồ sơ CRM, bảng đơn, khuyến mãi, "#", thẻ đơn). false → ẩn hết, thẻ cũ chỉ còn tĩnh; vắng = máy chủ cũ → bật.
void main() {
  connectTestSetUpAll();
  late MockConnectBackend backend;
  late MockConnectCrm crm;

  setUp(() async {
    backend = await setUpConnectEnv();
    crm = MockConnectCrm(backend: backend);
    ConnectCrmServices.instance.useMock(crm);
    ConnectWork.debugRepository = FakeWorkRepository();
    ChatDraftStore.instance.bind(userId: 'reset', tenantId: 'reset');
  });
  tearDown(() => ConnectWork.debugRepository = null);

  test('capabilities: false mới tắt; vắng trường (máy chủ cũ) = bật; thẻ crm.* theo Bán hàng, còn lại theo Nghiệp vụ', () async {
    expect(ConnectExtensionFlags.fromCapabilities({'enabled': true}), const ConnectExtensionFlags(sales: true, work: true));
    final f = ConnectExtensionFlags.fromCapabilities({'sales': true, 'work': false});
    expect((f.sales, f.work), (true, false));
    expect(f.allowsCard('crm.order'), isTrue);
    expect(f.allowsCard('maintenance.occurrence'), isFalse);
    expect(ConnectExtensions.known, ConnectExtensionFlags.off, reason: 'chưa hỏi xong = tắt');
    ConnectExtensions.debugCapabilities = () async => {'enabled': true, 'sales': false, 'work': true};
    final got = await ConnectExtensions.flags(force: true);
    expect((got.sales, got.work), (false, true));
    expect(ConnectExtensions.known, got);
  });

  Future<void> openThread(WidgetTester tester) async {
    await setScreen(tester, width: 390, height: 900);
    final auth = TestAuth(staff: true, grants: {'connect.inbox.view', 'connect.work.create'});
    final it = (await ConnectServices.instance.inbox.listConversations()).firstWhere((i) => i.conversation.id == 'conv-direct');
    await tester.pumpWidget(wrapApp(auth: auth, home: Builder(builder: (ctx) => Scaffold(body: TextButton(key: const Key('go'), onPressed: () => openConnectStaffThread(ctx, it), child: const Text('go'))))));
    await tester.tap(find.byKey(const Key('go')));
    await settle(tester, frames: 14);
    expect(find.byType(ChatThreadScreen), findsOneWidget);
  }

  group('Nghiệp vụ (work)', () {
    testWidgets('bật: có chip gợi ý + mục "Biến thành…"', (tester) async {
      await openThread(tester);
      expect(find.byKey(const Key('workSuggest-m1')), findsOneWidget);
      await tester.tap(find.byKey(const Key('msgMore-m1')));
      await settle(tester);
      expect(find.byKey(const Key('workMenuItem')), findsOneWidget);
    });

    testWidgets('work: false: không chip "⚡ Biến thành…?", không mục menu, Hub "Liên kết từ chat" không mở', (tester) async {
      backend.extensions = const ConnectExtensionFlags(sales: true, work: false);
      await openThread(tester);
      expect(find.byKey(const Key('workSuggest-m1')), findsNothing);
      await tester.tap(find.byKey(const Key('msgMore-m1')));
      await settle(tester);
      expect(find.byKey(const Key('workMenuItem')), findsNothing);
      expect(find.text('Trả lời'), findsOneWidget);
      expect(await ConnectWork.capabilities(force: true), isNull);

      final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
      await ConnectCustomerTools.workHub(nav.context);
      await settle(tester);
      expect(find.byType(ConnectWorkHubScreen), findsNothing);
    });
  });

  group('Bán hàng (sales)', () {
    testWidgets('sales: false: không "#", hồ sơ CRM ẩn, thẻ đơn cũ chỉ còn tĩnh (không "Xem chi tiết")', (tester) async {
      backend.extensions = const ConnectExtensionFlags(sales: false, work: true);
      await crm.cards(staff: true).send('conv-direct', source: 'crm.order', recordId: 'o-1042');
      await openThread(tester);
      expect(find.byKey(const Key('chatHashRefButton')), findsNothing);
      final card = find.byKey(const Key('erpCard_crm.order_o-1042'));
      expect(card, findsOneWidget);
      expect(find.descendant(of: card, matching: find.byKey(const Key('erpCardOpen'))), findsNothing);
      expect((await ConnectCrmServices.instance.staff.capabilities()).crmAvailable, isFalse);

      await tester.pumpWidget(MaterialApp(home: Scaffold(body: ListView(children: const [ErpProfileSection(customerId: 'cust-1', conversationId: 'conv-direct')]))));
      await settle(tester);
      expect(find.text('Hồ sơ ERP'), findsNothing);
    });

    testWidgets('sales bật: có "#", thẻ đơn có "Xem chi tiết"', (tester) async {
      await crm.cards(staff: true).send('conv-direct', source: 'crm.order', recordId: 'o-1042');
      await openThread(tester);
      expect(find.byKey(const Key('chatHashRefButton')), findsOneWidget);
      final card = find.byKey(const Key('erpCard_crm.order_o-1042'));
      expect(find.descendant(of: card, matching: find.byKey(const Key('erpCardOpen'))), findsOneWidget);
    });
  });
}
