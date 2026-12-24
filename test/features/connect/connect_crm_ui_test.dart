import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/features/chat/data/services/chat_draft_store.dart';
import 'package:power_quality_analysis/features/chat/presentation/screens/chat_thread_screen.dart';
import 'package:power_quality_analysis/features/connect/data/connect_chat_mapper.dart';
import 'package:power_quality_analysis/features/connect/data/connect_crm_services.dart';
import 'package:power_quality_analysis/features/connect/data/connect_services.dart';
import 'package:power_quality_analysis/features/connect/data/mock/mock_connect_backend.dart';
import 'package:power_quality_analysis/features/connect/data/mock/mock_connect_crm.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_crm_models.dart';
import 'package:power_quality_analysis/features/connect/presentation/chat/connect_chat_thread_backend.dart';
import 'package:power_quality_analysis/features/connect/presentation/crm/connect_crm_dashboard_screen.dart';
import 'package:power_quality_analysis/features/connect/presentation/crm/connect_cx_colors.dart';
import 'package:power_quality_analysis/features/connect/presentation/crm/connect_erp_card.dart';
import 'package:power_quality_analysis/features/connect/presentation/crm/connect_erp_chat_binding.dart';
import 'package:power_quality_analysis/features/connect/presentation/crm/connect_erp_profile_section.dart';
import 'package:power_quality_analysis/features/connect/presentation/crm/connect_promotion_composer_screen.dart';
import 'package:power_quality_analysis/features/connect/presentation/crm/customer_crm_widgets.dart';
import 'package:power_quality_analysis/features/connect/presentation/crm/customer_orders_tab.dart';
import 'package:power_quality_analysis/features/connect/presentation/inbox/connect_invite_sheet.dart';

import 'connect_test_support.dart';

Widget _app(Widget home) => MaterialApp(home: home);

ConnectErpCardData _termCard({bool resolved = false}) => ConnectErpCardData.tryParse(MockConnectCrm().paymentTermCard('t1')..['resolved'] = resolved ? {'actionId': 'confirm', 'label': 'Xác nhận', 'byName': 'Nguyễn Hùng', 'at': '2026-12-22T03:00:00Z', 'note': null} : null)!;

void main() {
  connectTestSetUpAll();

  late MockConnectBackend backend;
  late MockConnectCrm crm;
  HttpOverrides? previous;

  setUp(() async {
    backend = await setUpConnectEnv();
    crm = MockConnectCrm(backend: backend);
    ConnectCrmServices.instance.useMock(crm);
    previous = HttpOverrides.current;
    HttpOverrides.global = RecordingHttpOverrides();
    ChatDraftStore.instance.bind(userId: 'reset', tenantId: 'reset');
  });
  tearDown(() => HttpOverrides.global = previous);

  group('ConnectErpCard (mẫu màn 4)', () {
    testWidgets('thẻ đơn: mã, dòng phụ, bước, trạng thái, "Xem chi tiết · Theo dõi" mở đường dẫn của phía khách', (tester) async {
      String? opened;
      final card = ConnectErpCardData.tryParse(crm.orderCard('o-1042', tenantCode: 'demo'))!;
      await tester.pumpWidget(_app(Scaffold(body: ConnectErpCard(card: card, side: 'customer', onOpen: (p) => opened = p))));
      expect(find.textContaining('SO-1042'), findsOneWidget);
      expect(find.byIcon(LucideIcons.package), findsOneWidget);
      expect(find.text('12 mặt hàng · 45.600.000đ'), findsOneWidget);
      expect(find.text('Trạng thái: Đang giao'), findsOneWidget);
      expect(tester.widget<Text>(find.text('Giao hàng')).style?.fontWeight, FontWeight.w700, reason: 'bước hiện tại đậm');
      expect(find.bySemanticsLabel('◉ Giao hàng'), findsOneWidget, reason: 'trình đọc màn hình vẫn đọc dấu bước');
      await tester.tap(find.text('Xem chi tiết · Theo dõi'));
      expect(opened, '/demo/don-hang/o-1042');
    });

    testWidgets('hoá đơn: khách thấy [Xác nhận] [Yêu cầu chỉnh sửa] (hỏi ghi chú), nhân viên không thấy; thiếu quyền thì mờ', (tester) async {
      final calls = <String>[];
      Future<void> act(String id, String? note) async => calls.add('$id:${note ?? ''}');
      await tester.pumpWidget(_app(Scaffold(body: ConnectErpCard(card: _termCard(), side: 'customer', onAction: act))));
      expect(find.textContaining('INV-2210 · 45.600.000đ'), findsOneWidget, reason: 'số tiền nằm trên dòng tên như mẫu');
      expect(find.byIcon(LucideIcons.receipt), findsOneWidget);
      expect(find.text('Chờ xác nhận'), findsOneWidget);
      await tester.tap(find.text('Xác nhận'));
      await tester.pumpAndSettle();
      expect(calls, ['confirm:']);
      await tester.tap(find.text('Yêu cầu chỉnh sửa'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('erpNoteInput')), findsOneWidget);
      expect(tester.widget<FilledButton>(find.byKey(const Key('erpNoteSend'))).onPressed, isNull, reason: 'chưa nhập ghi chú');
      await tester.enterText(find.byKey(const Key('erpNoteInput')), 'Sai mã số thuế');
      await tester.pump();
      await tester.tap(find.byKey(const Key('erpNoteSend')));
      await tester.pumpAndSettle();
      expect(calls.last, 'request_change:Sai mã số thuế');

      await tester.pumpWidget(_app(Scaffold(body: ConnectErpCard(card: _termCard(), side: 'staff', onAction: act))));
      expect(find.text('Xác nhận'), findsNothing, reason: 'nút dành cho khách');

      await tester.pumpWidget(_app(Scaffold(body: ConnectErpCard(card: _termCard(), side: 'customer', portalPermissions: const ['chat', 'orders.view'], onAction: act))));
      await tester.tap(find.text('Xác nhận'));
      await tester.pumpAndSettle();
      expect(calls.length, 2, reason: 'thiếu quyền phê duyệt: nút không bấm được');
    });

    testWidgets('thẻ đã chốt không còn nút, hiện "✔ Xác nhận · người"; lỗi máy chủ hiện trên thẻ', (tester) async {
      await tester.pumpWidget(_app(Scaffold(body: ConnectErpCard(card: _termCard(resolved: true), side: 'customer', onAction: (_, _) async {}))));
      expect(find.text('Xác nhận'), findsNothing);
      expect(find.textContaining('✔ Xác nhận · Nguyễn Hùng'), findsOneWidget);

      await tester.pumpWidget(_app(Scaffold(body: ConnectErpCard(card: _termCard(), side: 'customer', onAction: (_, _) async => throw StateError('x')))));
      await tester.tap(find.text('Xác nhận'));
      await tester.pumpAndSettle();
      expect(find.text('Thao tác không thành công.'), findsOneWidget);
    });

    testWidgets('biến thể màu: khuyến mãi hồng, hợp đồng đã ký xanh lá', (tester) async {
      final promo = buildPromotionPreview(title: 'Giảm 10%', content: 'Ưu đãi cuối năm');
      await tester.pumpWidget(_app(Scaffold(body: ConnectErpCard(card: promo, side: 'customer', wide: true))));
      final box = tester.widget<Container>(find.byKey(const Key('erpCard_crm.promotion_preview'))).decoration as BoxDecoration;
      expect(box.color, ConnectCx.pinkCardBg);
      expect(find.textContaining('Khuyến mãi · Giảm 10%'), findsOneWidget);
      expect(find.byIcon(LucideIcons.gift), findsOneWidget);
    });
  });

  group('thẻ trong khung chat Connect + "#"', () {
    Future<ConnectChatThreadBackend> openThread(WidgetTester tester, {required bool staff}) async {
      await setScreen(tester, width: 600, height: 1200);
      final repo = staff ? ConnectServices.instance.staffChat : ConnectServices.instance.customerChat;
      final conv = (await repo.listConversations()).firstWhere((c) => c.id == 'conv-direct');
      final auth = TestAuth(staff: staff);
      if (!staff) await auth.addWalletSession(kTestSession);
      final opened = <String>[];
      final be = ConnectChatThreadBackend(
        repository: repo,
        conversationId: conv.id,
        title: conv.title,
        selfId: staff ? MockConnectBackend.staffId : 'cust-1',
        participants: conv.participants,
        erp: ConnectErpChatBinding(side: staff ? 'staff' : 'customer', cards: staff ? ConnectCrmServices.instance.staffCards : ConnectCrmServices.instance.customerCards('demo'), onOpenPath: (_, p) => opened.add(p)),
      );
      await tester.pumpWidget(wrapApp(auth: auth, home: ChatThreadScreen(key: UniqueKey(), conversation: connectConversationToChat(conv), title: conv.title, backend: be)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      await tester.pumpAndSettle();
      return be;
    }

    testWidgets('khách: gợi ý "Nhắn tin, gõ # để gắn đơn…", gõ # mở bảng chọn, chọn đơn là gửi thẻ và xoá #', (tester) async {
      await openThread(tester, staff: false);
      expect(find.text('Nhắn tin, gõ # để gắn đơn…'), findsOneWidget);
      await tester.enterText(find.byType(TextField).last, '#');
      await tester.pumpAndSettle();
      expect(find.text('Gắn đơn hàng'), findsOneWidget);
      expect(find.byKey(const Key('erpRef_crm.order_o-1042')), findsOneWidget);
      expect(find.byKey(const Key('erpRef_crm.payment_term_t-o-1042-2')), findsNothing, reason: 'khách chỉ đơn/hợp đồng');
      await tester.tap(find.byKey(const Key('erpRef_crm.order_o-1042')));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      final last = backend.tenant('demo').messages['conv-direct']!.last;
      expect(last.erpCard?['code'], 'SO-1042');
      expect(last.body, '[Đơn hàng] SO-1042 · Linh kiện thay thế (12 mục)');
      expect(find.byKey(const Key('erpCard_crm.order_o-1042')), findsOneWidget);
      final field = tester.widget<TextField>(find.byType(TextField).last);
      expect(field.controller!.text, isEmpty);
    });

    testWidgets('nhân viên: nút # gửi thẻ hoá đơn; khách bấm [Xác nhận] trên thẻ → thẻ chốt, hết nút', (tester) async {
      await openThread(tester, staff: true);
      expect(find.text('Trả lời… (# để gắn chứng từ)'), findsOneWidget);
      await tester.tap(find.byKey(const Key('chatHashRefButton')));
      await tester.pumpAndSettle();
      expect(find.text('Gắn đơn hàng, chứng từ'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('erpRefSearch')), 'INV');
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('erpRef_crm.order_o-1042')), findsNothing, reason: 'lọc theo chữ tìm');
      await tester.tap(find.byKey(const Key('erpRef_crm.payment_term_t-o-1042-2')));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('erpCard_crm.payment_term_t-o-1042-2')), findsOneWidget);
      expect(find.text('Xác nhận'), findsNothing, reason: 'nhân viên không thấy nút của khách');

      await openThread(tester, staff: false);
      await tester.tap(find.text('Xác nhận'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(backend.tenant('demo').messages['conv-direct']!.last.erpCard!['resolved'], isNotNull);
      expect(find.text('Xác nhận'), findsNothing);
      expect(find.byKey(const Key('erpCardResolved')), findsOneWidget);
    });
  });

  group('tab Đơn hàng của khách (màn 25–27)', () {
    Future<List<(String, String)>> pumpTab(WidgetTester tester) async {
      await setScreen(tester, width: 420, height: 1400);
      final opened = <(String, String)>[];
      await tester.pumpWidget(_app(CustomerOrdersTab(sessions: const [kTestSession], onOpenConversation: (_, t, id) async => opened.add((t, id)))));
      await tester.pumpAndSettle();
      return opened;
    }

    testWidgets('4 ô số liệu, thẻ đơn có nhãn/tiến độ/hợp đồng/"N tin", lọc Trễ hạn, tìm', (tester) async {
      await pumpTab(tester);
      expect(find.text('Đơn hàng của tôi'), findsOneWidget);
      for (final t in ['Tổng đơn', 'Đang thực hiện', 'Trễ hạn', 'Cần bạn xử lý']) {
        expect(find.text(t), findsWidgets, reason: t);
      }
      expect(find.text('Đang thực hiện · TRỄ 2 ngày'), findsOneWidget);
      expect(find.text('HĐ-26/055 ⏳ Chờ ký'), findsOneWidget);
      expect(find.text('3 tin'), findsOneWidget);
      await tester.tap(find.byKey(const Key('ordersKpi_late')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('order_o-1045')), findsOneWidget);
      expect(find.byKey(const Key('order_o-1042')), findsNothing);
      await tester.tap(find.byKey(const Key('ordersKpi_late')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('ordersSearchToggle')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('ordersSearch')), 'dây chuyền');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('order_o-1051')), findsOneWidget);
      expect(find.byKey(const Key('order_o-1045')), findsNothing);
    });

    testWidgets('chi tiết: hộp trễ hạn, Tiến độ + [Hỏi nhà máy], Hợp đồng [Xem PDF], Thanh toán [Xác nhận]', (tester) async {
      final opened = await pumpTab(tester);
      final urls = <String>[];
      connectCrmOpenUrl = (u) async {
        urls.add(u);
        return true;
      };
      await tester.tap(find.byKey(const Key('order_o-1045')));
      await tester.pumpAndSettle();
      expect(find.textContaining('⚠ Trễ 2 ngày so với kế hoạch'), findsOneWidget);
      expect(find.textContaining('Lý do: chờ phôi thép nhập về. Phụ trách: Lan'), findsOneWidget);
      expect(find.text('SO-1045 · Khuôn mẫu M-77'), findsOneWidget);
      expect(find.textContaining('✔ Lập đơn · ✔ Xác nhận đơn · ◉ Đang thực hiện'), findsOneWidget);
      await tester.tap(find.byKey(const Key('orderAskFactory')));
      await tester.pumpAndSettle();
      expect(opened.single.$1, 'demo');

      await tester.tap(find.descendant(of: find.byType(TabBar), matching: find.text('Hợp đồng')));
      await tester.pumpAndSettle();
      expect(find.text('SO-1045 · Hợp đồng'), findsOneWidget);
      expect(find.textContaining('✔ Đã ký 06/12'), findsOneWidget);
      await tester.tap(find.byKey(const Key('contractView')));
      await tester.pumpAndSettle();
      expect(urls.single, 'https://files.test/doc-o-1045-pdf');

      await tester.tap(find.descendant(of: find.byType(TabBar), matching: find.text('Thanh toán')));
      await tester.pumpAndSettle();
      expect(find.text('✅ Cọc 30% · 36.000.000đ'), findsOneWidget);
      expect(find.textContaining('Còn phải trả 84.000.000đ'), findsOneWidget);
      await tester.tap(find.byKey(const Key('termAction_confirm')));
      await tester.pumpAndSettle();
      expect(crm.acks['t-o-1045-2']?.state, 'confirmed');
      expect(find.byKey(const Key('termAck')), findsOneWidget);
      expect(find.byKey(const Key('termAction_confirm')), findsNothing);
    });

    testWidgets('chưa gắn CRM: câu hướng dẫn; không quyền phê duyệt: ẩn nút xác nhận', (tester) async {
      crm.orderState = 'not_linked';
      await pumpTab(tester);
      expect(find.textContaining('Doanh nghiệp chưa gắn tài khoản của bạn'), findsOneWidget);

      crm
        ..orderState = 'ok'
        ..canApprove = false;
      await tester.pumpWidget(_app(CustomerOrderDetailScreen(tenantCode: 'demo', orderId: 'o-1045', repository: crm.customer('demo'))));
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(of: find.byType(TabBar), matching: find.text('Thanh toán')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('termAction_confirm')), findsNothing);
      expect(find.byKey(const Key('orderNeedApprove')), findsOneWidget);
    });

    testWidgets('CustomerOrderPicker chỉ đơn còn mở; PromotionNotifyToggle lưu tắt nhận khuyến mãi', (tester) async {
      String? picked;
      await tester.pumpWidget(_app(Scaffold(
        body: Column(children: [
          CustomerOrderPicker(tenantCode: 'demo', value: null, onChanged: (id, _) => picked = id),
          const PromotionNotifyToggle(tenantCode: 'demo'),
        ]),
      )));
      await tester.pumpAndSettle();
      expect(find.text('Gắn với (tuỳ chọn):'), findsOneWidget);
      await tester.tap(find.byKey(const Key('customerOrderPickerSelect')));
      await tester.pumpAndSettle();
      expect(find.text('Đơn SO-1038 · Máy ép nhựa × 2'), findsNothing, reason: 'đơn đã đóng');
      await tester.tap(find.text('Đơn SO-1042 · Linh kiện thay thế (12 mục)').last);
      await tester.pumpAndSettle();
      expect(picked, 'o-1042');

      expect(find.text('🎁 Nhận thông báo chương trình khuyến mãi'), findsOneWidget);
      await tester.tap(find.byKey(const Key('promotionNotifyToggle')));
      await tester.pumpAndSettle();
      expect(crm.promotionsEnabled, isFalse);

      crm.orderState = 'no_permission';
      await tester.pumpWidget(_app(Scaffold(body: CustomerOrderPicker(key: UniqueKey(), tenantCode: 'demo', value: null, onChanged: (_, _) {}))));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('customerOrderPicker')), findsNothing);
    });
  });

  group('nhân viên: Hồ sơ ERP, bảng điều khiển, khuyến mãi, mời khách', () {
    testWidgets('chưa gắn: gợi ý theo SĐT → Gắn khách → Hồ sơ ERP (công nợ, đơn mở), đổi quyền, gửi công nợ', (tester) async {
      await setScreen(tester, width: 420, height: 1600);
      await tester.pumpWidget(_app(Scaffold(body: ListView(children: [ErpProfileSection(customerId: 'cust-1', conversationId: 'conv-direct', now: () => DateTime(2026, 12, 23))]))));
      await tester.pumpAndSettle();
      expect(find.text('Hồ sơ ERP'), findsOneWidget);
      expect(find.textContaining('Gợi ý: KH0123 – Cty Minh Phát'), findsOneWidget);
      await tester.tap(find.byKey(const Key('erpProfileLink')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('crmSuggestion_crm-kh0123')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('crmPicked')), findsOneWidget);
      await tester.tap(find.byKey(const Key('crmLinkSave')));
      await tester.pumpAndSettle();
      expect(crm.links['cust-1']!.portalPermissions, ['chat', 'orders.view']);
      expect(find.text('KH0123 – Cty Minh Phát'), findsOneWidget);
      expect(find.text('128,4tr'), findsOneWidget);
      expect(find.text('Lan'), findsOneWidget);

      await tester.tap(find.byKey(const Key('erpProfilePermsToggle')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('portalPerm_documents.approve')));
      await tester.pumpAndSettle();
      expect(crm.links['cust-1']!.portalPermissions, ['chat', 'orders.view', 'documents.approve']);

      await tester.tap(find.byKey(const Key('erpProfileStatement')));
      await tester.pumpAndSettle();
      expect(crm.calls, contains('cards.send:crm.receivable_statement:crm-kh0123:2026-11'));
      expect(find.text('Đã gửi đối chiếu công nợ T11'), findsOneWidget);
      expect(backend.tenant('demo').messages['conv-direct']!.last.erpCard!['code'], 'Công nợ T11');
    });

    testWidgets('không có quyền gắn: chỉ báo chưa gắn; CRM chưa bật: ẩn', (tester) async {
      crm.caps = const ConnectCrmCapabilities(crmAvailable: true);
      await tester.pumpWidget(_app(Scaffold(body: ListView(children: const [ErpProfileSection(customerId: 'cust-9')]))));
      await tester.pumpAndSettle();
      expect(find.text('Khách chưa gắn với khách hàng CRM.'), findsOneWidget);
      expect(find.byKey(const Key('erpProfileLink')), findsNothing);

      crm.caps = const ConnectCrmCapabilities();
      await tester.pumpWidget(_app(Scaffold(body: ListView(children: [ErpProfileSection(key: UniqueKey(), customerId: 'cust-9')]))));
      await tester.pumpAndSettle();
      expect(find.text('Hồ sơ ERP'), findsNothing);
    });

    testWidgets('bảng điều khiển (màn 28): đầu bảng, lọc trễ hạn, bấm đơn → gửi thẻ đơn, báo khách trễ hạn', (tester) async {
      await setScreen(tester, width: 420, height: 1800);
      final opened = <String>[];
      await tester.pumpWidget(_app(CrmCustomerDashboardScreen(crmCustomerId: MockConnectCrm.crmCustomerId, onOpenConversation: (id) async => opened.add(id))));
      await tester.pumpAndSettle();
      expect(find.text('Cty Minh Phát (KH0123) · 5 đơn · Tổng giá trị 412 triệu'), findsOneWidget);
      expect(find.text('Công nợ: 84tr · '), findsOneWidget);
      expect(find.text('🚨 Cảnh báo (2)'), findsOneWidget);
      await tester.tap(find.byKey(const Key('dashChat')));
      await tester.pumpAndSettle();
      expect(opened, ['conv-direct']);

      await tester.tap(find.byKey(const Key('dashLate')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('dashOrder_o-1045')), findsOneWidget);
      expect(find.byKey(const Key('dashOrder_o-1042')), findsNothing);
      expect(find.textContaining('Hạn 28/12 (+2)'), findsOneWidget);

      await tester.tap(find.byKey(const Key('dashOrder_o-1045')));
      await tester.pumpAndSettle();
      expect(find.text('💬 Chat riêng của đơn (3)'), findsOneWidget);
      await tester.tap(find.byKey(const Key('dashSendCard')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('dashCardSent')), findsOneWidget);
      expect(backend.tenant('demo').messages['conv-direct']!.last.erpCard!['code'], 'SO-1045');

      await tester.tap(find.byKey(const Key('dashNotice')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('noticeReason')), 'Chờ phôi thép');
      await tester.tap(find.byKey(const Key('noticeSave')));
      await tester.pumpAndSettle();
      expect(crm.notices['o-1045']?['reason'], 'Chờ phôi thép');
    });

    testWidgets('bảng điều khiển máy rộng: bảng có cột như mẫu, bấm tiêu đề để sắp xếp', (tester) async {
      await setScreen(tester, width: 1100, height: 1400);
      await tester.pumpWidget(_app(const CrmCustomerDashboardScreen(crmCustomerId: MockConnectCrm.crmCustomerId)));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('dashTable')), findsOneWidget);
      for (final c in ['Mã đơn', 'Nội dung', 'Hợp đồng', 'Giá trị', 'Giai đoạn', 'Tiến độ', 'Hạn giao', 'Công nợ', 'Phụ trách']) {
        expect(find.text(c), findsWidgets, reason: c);
      }
      await tester.tap(find.text('Giá trị'));
      await tester.pumpAndSettle();
      final table = tester.widget<DataTable>(find.byType(DataTable));
      expect(table.sortColumnIndex, 3);
    });

    testWidgets('khuyến mãi: soạn → xem trước 🎁 → xem số khách → gửi; không quyền thì báo', (tester) async {
      await setScreen(tester, width: 420, height: 1800);
      await tester.pumpWidget(_app(const ConnectPromotionComposerScreen()));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('promoTitle')), 'Giảm 10% gói bảo trì 2027');
      await tester.enterText(find.byKey(const Key('promoContent')), 'Áp dụng cho khách đã gắn CRM.');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('promoPreview')), findsOneWidget);
      await tester.tap(find.byKey(const Key('promoPreviewCount')));
      await tester.pumpAndSettle();
      expect(find.text('Sẽ gửi tới 42 khách · bỏ qua 1.'), findsOneWidget);
      await tester.tap(find.byKey(const Key('promoSend')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Đã gửi tới 41 khách'), findsOneWidget);
      expect(crm.sentPromotions.single['title'], 'Giảm 10% gói bảo trì 2027');
      expect(find.text('🎁 Giảm 10% gói bảo trì 2027'), findsOneWidget, reason: 'lịch sử đã gửi');

      crm.caps = const ConnectCrmCapabilities(crmAvailable: true);
      await tester.pumpWidget(_app(ConnectPromotionComposerScreen(key: UniqueKey())));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('promoNoPermission')), findsOneWidget);
    });

    testWidgets('mời khách: "+ Gắn khách hàng CRM" → chọn → Mời gửi kèm crm; màn QR có nhãn gắn sẵn', (tester) async {
      await setScreen(tester, width: 420, height: 1400);
      await tester.pumpWidget(_app(Builder(builder: (context) => Scaffold(body: Center(child: TextButton(onPressed: () => showConnectInviteSheet(context, share: (_, _) async {}), child: const Text('mở')))))));
      await tester.tap(find.text('mở'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('invitePhone')), '0912345678');
      await tester.tap(find.byKey(const Key('inviteCrmOpen')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('crmOption_crm-kh0123')));
      await tester.pumpAndSettle();
      expect(find.text('Quyền người được mời'), findsOneWidget);
      await tester.tap(find.byKey(const Key('inviteCreate')));
      await tester.pumpAndSettle();
      expect(backend.calls, contains('invite.quick.crm:crm-kh0123'));
      expect(find.text('Mã mời gắn sẵn với khách hàng trong ERP (KH0123 – Cty Minh Phát)'), findsOneWidget);
    });
  });
}
