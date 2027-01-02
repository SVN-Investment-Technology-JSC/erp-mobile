import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/chat/presentation/thread/chat_thread_backend.dart';
import 'package:power_quality_analysis/features/chat/presentation/thread/chat_thread_card_hooks.dart';
import 'package:power_quality_analysis/features/connect/data/api/api_connect_crm.dart';
import 'package:power_quality_analysis/features/connect/data/api/api_connect_repositories.dart';
import 'package:power_quality_analysis/features/connect/data/api/connect_api_client.dart';
import 'package:power_quality_analysis/features/connect/data/api/connect_http.dart';
import 'package:power_quality_analysis/features/connect/data/api/connect_parsers.dart';
import 'package:power_quality_analysis/features/connect/data/api/staff_connect_api.dart';
import 'package:power_quality_analysis/features/connect/data/connect_chat_mapper.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_crm_models.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_models.dart';

import 'package:power_quality_analysis/features/connect/data/connect_extensions.dart';

import 'connect_test_support.dart';
import 'fake_connect_server.dart';

class _Access implements ConnectSessionAccess {
  @override
  CustomerSession? get active => const CustomerSession(accountId: 'acc-1', displayName: 'Hùng', tenantCode: 'abc', tenantName: 'ABC', accessToken: 'cx1.tok');

  @override
  Future<CustomerSession?> refresh(CustomerSession expired) async => null;
}

Map<String, dynamic> _cardJson({List<Map<String, dynamic>> actions = const [], Map<String, dynamic>? resolved}) => {
  'source': 'crm.payment_term',
  'recordId': 't1',
  'code': 'INV-2210',
  'title': 'Hoá đơn VAT',
  'icon': 'receipt',
  'lines': ['45.600.000đ', 'Sau giao'],
  'status': {'label': 'Chờ xác nhận', 'tone': 'warning'},
  'progressPercent': null,
  'stages': [],
  'actions': actions,
  'links': {'customerPath': null, 'staffPath': '/customers?crm=c1'},
  'resolved': resolved,
  'accent': 'default',
  'updatedAt': '2026-12-22T09:00:00Z',
  // Ngữ cảnh nội bộ không bao giờ ra DTO; nếu lọt thì app cũng bỏ qua.
  '_ctx': {'crmCustomerId': 'x'},
};

void main() {
  connectTestSetUpAll();

  group('định dạng như web', () {
    test('tiền, triệu, ngày', () {
      expect(formatVnd(45600000), '45.600.000đ');
      expect(formatVnd(0), '0đ');
      expect(formatVnd(-1200), '-1.200đ');
      expect(formatVndShort(180000000), '180tr');
      expect(formatVndShort(45600000), '45,6tr');
      expect(formatVndShort(128400000), '128,4tr');
      expect(formatVndShort(0), '0');
      expect(formatMillions(412000000), '412 triệu');
      expect(formatMillions(1200000000), '1,2 tỷ');
      expect(formatDayMonth('2026-12-25'), '25/12');
      expect(formatDayMonth('2026-12-24T20:00:00Z'), '25/12', reason: 'giờ Việt Nam');
      expect(formatDayMonth(null), '');
      expect(formatDate('2026-12-06'), '06/12/2026');
    });

    test('xem trước thẻ "[Đơn hàng] DH… · …"', () {
      expect(erpCardPreviewText(source: 'crm.order', code: 'DH2600042', title: 'Linh kiện thay thế'), '[Đơn hàng] DH2600042 · Linh kiện thay thế');
      expect(erpCardPreviewText(source: 'crm.receivable_statement', code: 'Công nợ T11', title: 'Công nợ T11'), '[Công nợ] Công nợ T11');
    });

    test('quyền cổng: luôn có chat, phê duyệt kéo theo xem đơn, bỏ xem đơn bỏ luôn phê duyệt', () {
      expect(normalizePortalPermissions(['documents.approve', 'x']), ['chat', 'orders.view', 'documents.approve']);
      expect(togglePortalPermission(['chat', 'orders.view', 'documents.approve'], 'orders.view', false), ['chat']);
      expect(togglePortalPermission(['chat'], 'documents.approve', true), ['chat', 'orders.view', 'documents.approve']);
      expect(togglePortalPermission(['chat', 'orders.view'], 'chat', false), ['chat', 'orders.view']);
    });

    test('đường dẫn của thẻ: khách /<mã-dn>/don-hang/<id>, nhân viên /customers?crm=&order=', () {
      expect(parseCustomerOrderPath('/abc/don-hang/o-1'), (tenantCode: 'abc', orderId: 'o-1'));
      expect(parseCustomerOrderPath('/customers?crm=1'), isNull);
      expect(parseStaffCrmPath('/customers?crm=c1&order=o-9'), (crmCustomerId: 'c1', orderId: 'o-9'));
      expect(parseStaffCrmPath('/customers?crm=c1'), (crmCustomerId: 'c1', orderId: null));
      expect(parseStaffCrmPath('/abc/don-hang/o'), isNull);
    });

    test('dò "#" trước con trỏ như web hashQueryBeforeCaret', () {
      expect(chatHashQueryBeforeCaret('#', 1), (start: 0, query: ''));
      expect(chatHashQueryBeforeCaret('xem #SO-10', 10), (start: 4, query: 'SO-10'));
      expect(chatHashQueryBeforeCaret('abc#', 4), isNull, reason: '# dính chữ không mở');
      expect(chatHashQueryBeforeCaret('a # b', 5), isNull);
    });
  });

  group('DTO', () {
    test('thẻ ERP đọc đủ trường, chịu thiếu trường; tin erp_card qua parser + mapper', () {
      final c = ConnectErpCardData.tryParse(_cardJson(actions: [
        {'id': 'confirm', 'label': 'Xác nhận', 'style': 'primary', 'audience': 'customer', 'requiresPermission': 'documents.approve'},
      ]))!;
      expect(c.code, 'INV-2210');
      expect(c.statusLabel, 'Chờ xác nhận');
      expect(c.statusTone, 'warning');
      expect(c.actions.single.requiresPermission, 'documents.approve');
      expect(c.staffPath, '/customers?crm=c1');
      expect(c.progressPercent, isNull);
      expect(ConnectErpCardData.tryParse({'code': 'x'}), isNull, reason: 'thiếu source');
      expect(ConnectErpCardData.tryParse(null), isNull);

      final m = parseMessage({
        'id': 'm1', 'conversationId': 'c1', 'senderId': 's1', 'kind': 'erp_card', 'body': '[Hoá đơn] INV-2210', 'createdAt': '2026-12-22T09:00:00Z', 'erpCard': _cardJson(),
      });
      expect(m.erpCard, isNotNull);
      expect(isErpCardMessageJson({'kind': 'erp_card', 'erpCard': _cardJson()}), isTrue);
      expect(isErpCardMessageJson({'kind': 'text'}), isFalse);
      final chat = connectMessageToChat(m);
      expect(chat.kind, 'erp_card');
      expect(chat.erpCard!['code'], 'INV-2210');
      // Thẻ được máy chủ cập nhật tại chỗ: dấu vết đổi theo trạng thái đã chốt.
      final resolved = connectMessageToChat(parseMessage({
        'id': 'm1', 'conversationId': 'c1', 'senderId': 's1', 'kind': 'erp_card', 'body': '[Hoá đơn] INV-2210', 'createdAt': '2026-12-22T09:00:00Z',
        'erpCard': _cardJson(resolved: {'actionId': 'confirm', 'label': 'Xác nhận', 'byName': 'Hùng', 'at': '2026-12-22T10:00:00Z'}),
      }));
      expect(chatMessageSignature(chat) == chatMessageSignature(resolved), isFalse);
    });

    test('danh sách đơn: thiếu kpis thì tự tính; nhãn, hạn giao, hợp đồng như web', () {
      final list = ConnectOrderList.fromJson({
        'state': 'ok',
        'orders': [
          {'id': 'a', 'code': 'SO-1', 'title': 'A', 'stage': 'in_progress', 'stageLabel': 'Đang thực hiện', 'late': true, 'lateDays': 2, 'closed': false, 'customerActions': ['pay_term'], 'expectedDeliveryDate': '2026-12-20', 'delay': {'lateDays': 2, 'revisedDate': '2026-12-28'}, 'contract': {'id': 'k', 'code': 'HĐ-1', 'signed': true}, 'chat': {'conversationId': 'c', 'unread': 3}},
          {'id': 'b', 'code': 'SO-2', 'title': 'B', 'stage': 'done', 'stageLabel': 'Hoàn tất', 'closed': true, 'deliveredAt': '2026-12-10'},
        ],
      });
      expect(list.kpis.total, 2);
      expect(list.kpis.inProgress, 1);
      expect(list.kpis.late, 1);
      expect(list.kpis.needsAction, 1);
      final a = list.orders.first;
      expect(a.tagLabel, 'Đang thực hiện · TRỄ 2 ngày');
      expect(a.stageShortText, 'Đang thực hiện · TRỄ');
      expect(a.due, (text: '28/12 (+2)', late: true));
      expect(a.contractLine, 'HĐ-1 ✔ Đã ký');
      expect(a.chat.unread, 3);
      expect(list.orders.last.due, (text: '10/12 ✔', late: false));
      expect(ConnectOrderList.fromJson({'state': 'not_linked'}).ok, isFalse);
    });

    test('đợt thanh toán: thêm % vào tên, đang chờ khi DUE/INVOICED chưa trả', () {
      const t = CrmPaymentTerm(id: 't', name: 'Cọc', percent: 30, status: 'DUE');
      expect(t.displayName, 'Cọc 30%');
      expect(t.open, isTrue);
      expect(const CrmPaymentTerm(id: 't', name: 'Nghiệm thu 70%', percent: 70, status: 'PAID', paid: true).displayName, 'Nghiệm thu 70%');
    });

    test('thẻ 🎁 xem trước: hồng, bỏ ảnh không https, dòng áp dụng', () {
      final c = buildPromotionPreview(title: 'Giảm 10%', content: 'Ưu đãi\n  cuối năm', imageUrl: 'http://x', validFrom: '2027-01-01', validTo: null);
      expect(c.accent, 'pink');
      expect(c.imageUrl, isNull);
      expect(c.lines, ['Ưu đãi cuối năm', 'Áp dụng: 01/01/2027 → …']);
      expect(c.code, 'Khuyến mãi');
    });
  });

  group('API thật: đúng đường dẫn và thân', () {
    late FakeConnectServer server;
    late ApiConnectCustomerCrmRepository customer;
    late ApiConnectErpCardRepository customerCards;
    late ApiConnectStaffCrmRepository staff;
    late ApiConnectErpCardRepository staffCards;

    setUp(() {
      server = FakeConnectServer();
      final client = ConnectApiClient(access: _Access(), dio: server.dio('https://connect.test'));
      customer = ApiConnectCustomerCrmRepository(customerCrmCall(client));
      customerCards = ApiConnectErpCardRepository(customerCrmCall(client));
      final staffApi = StaffConnectApi(dio: server.dio('https://erp.test'));
      staff = ApiConnectStaffCrmRepository(staffCrmCall(staffApi));
      staffCards = ApiConnectErpCardRepository(staffCrmCall(staffApi));
    });

    test('khách: đơn hàng, chi tiết, chứng từ, chat của đơn, xác nhận đợt, khuyến mãi', () async {
      server.reply('GET /api/connect/v1/orders', {'state': 'ok', 'companyName': 'Cty Minh Phát', 'kpis': {'total': 1, 'inProgress': 1, 'late': 0, 'needsAction': 0}, 'orders': [{'id': 'o1', 'code': 'SO-1', 'title': 'A', 'chat': {'conversationId': null, 'unread': 2}}]});
      server.reply('GET /api/connect/v1/orders/o1', {'id': 'o1', 'code': 'SO-1', 'title': 'A', 'timeline': [{'key': 'ordered', 'label': 'Đặt hàng', 'state': 'done'}], 'contractDetail': null, 'documents': [], 'payment': {'paidPercent': 30, 'outstanding': 84000000, 'terms': []}, 'acks': [], 'canApprove': true, 'chat': {'unread': 0}});
      server.reply('GET /api/connect/v1/orders/o1/documents/d1/url', {'url': 'https://s3/x', 'fileName': 'x.pdf'});
      server.reply('POST /api/connect/v1/orders/o1/chat', {'conversationId': 'conv-o1'});
      server.reply('POST /api/connect/v1/orders/o1/payment-terms/t1/ack', {'message': {}});
      server.reply('GET /api/connect/v1/me/promotions', {'enabled': true});
      server.reply('PUT /api/connect/v1/me/promotions', {'enabled': false});

      final list = await customer.orders();
      expect(list.companyName, 'Cty Minh Phát');
      expect(list.orders.single.chat.unread, 2);
      final d = await customer.order('o1');
      expect(d.canApprove, isTrue);
      expect(d.payment.outstanding, 84000000);
      expect(d.timeline.single.label, 'Đặt hàng');
      expect((await customer.documentUrl('o1', 'd1')).url, 'https://s3/x');
      expect(await customer.orderChat('o1'), 'conv-o1');
      await customer.ackTerm('o1', 't1', 'request_change', note: '  sai số tiền ');
      expect(server.requests.last.body, {'actionId': 'request_change', 'note': 'sai số tiền'});
      expect(await customer.promotionsEnabled(), isTrue);
      expect(await customer.setPromotionsEnabled(false), isFalse);
      expect(server.requests.last.body, {'enabled': false});
      // Bearer thẻ doanh nghiệp, không gọi API nhân viên.
      expect(server.requests.every((r) => r.path.startsWith('/api/connect/v1/')), isTrue);
      expect(server.requests.first.header('authorization'), 'Bearer cx1.tok');
    });

    test('thẻ ERP hai phía: # gợi ý, gửi thẻ, bấm nút (409 báo lỗi)', () async {
      server.reply('GET /api/connect/v1/chat/erp-refs', [{'source': 'crm.order', 'recordId': 'o1', 'code': 'SO-1', 'title': 'A', 'statusLabel': 'Đang giao'}]);
      server.reply('POST /api/connect/v1/chat/conversations/c1/erp-cards', {'message': {}});
      server.reply('POST /api/platform/v1/connect/chat/conversations/c1/messages/m1/card-action', {'statusCode': 409, 'message': 'Thẻ đã được xử lý.'}, status: 409);
      final refs = await customerCards.refs('c1', 'SO');
      expect(refs.single.code, 'SO-1');
      expect(server.requests.last.uri.queryParameters, {'conversationId': 'c1', 'q': 'SO'});
      await customerCards.send('c1', source: 'crm.order', recordId: 'o1');
      expect(server.requests.last.body, {'source': 'crm.order', 'recordId': 'o1'});
      await expectLater(staffCards.action('c1', 'm1', 'confirm'), throwsA(isA<ConnectApiException>().having((e) => e.status, 'status', 409)));
      expect(server.requests.last.body, {'actionId': 'confirm'});
    });

    test('nhân viên: gắn CRM, quyền, hồ sơ, bảng điều khiển, báo trễ, khuyến mãi', () async {
      const base = '/api/platform/v1/connect';
      final view = {'link': {'crmCustomerId': 'c1', 'crmCustomerCode': 'KH0123', 'crmCustomerName': 'Cty Minh Phát'}, 'portalPermissions': ['chat', 'orders.view'], 'suggestions': [], 'canEdit': true, 'crmAvailable': true};
      server.reply('GET $base/crm/capabilities', {'crmAvailable': true, 'canLink': true, 'canSendPromotions': false, 'canConfigure': false});
      server.reply('PUT $base/customers/k1/crm-link', view);
      server.reply('PUT $base/customers/k1/portal-permissions', view);
      server.reply('GET $base/crm/customers/c1/profile', {'customer': {'id': 'c1', 'code': 'KH0123', 'name': 'Cty Minh Phát', 'ownerUserId': 'u', 'ownerName': 'Lan'}, 'receivable': null, 'openOrders': 3, 'openWarranty': 1, 'contacts': [], 'linkedAccounts': [], 'mainConversationId': 'conv'});
      server.reply('GET $base/crm/customers/c1/dashboard', {'customer': {'id': 'c1', 'code': 'KH0123', 'name': 'Cty Minh Phát'}, 'orderCount': 1, 'totalValue': 412000000, 'receivableBalance': null, 'orders': [], 'alerts': [], 'todos': [], 'activity': [], 'people': [], 'mainConversationId': null, 'orderChats': {'o1': {'conversationId': 'x', 'unread': 2}}});
      server.reply('PUT $base/crm/orders/o1/notice', null, status: 204);
      server.reply('POST $base/promotions', {'id': 'p', 'recipients': 40, 'skipped': 2});
      server.reply('POST $base/promotions/preview', {'recipients': 42, 'skipped': 2});

      // Công ty tắt phần Bán hàng (capabilities.sales: false): CRM coi như chưa bật, không hỏi crm/capabilities.
      ConnectExtensions.debugCapabilities = () async => {'enabled': true, 'sales': false};
      await ConnectExtensions.flags(force: true);
      expect((await staff.capabilities()).crmAvailable, isFalse);
      expect(server.requests.where((r) => r.uri.path.endsWith('/crm/capabilities')), isEmpty);
      // Máy chủ cũ (không có trường): vẫn có Bán hàng.
      ConnectExtensions.debugCapabilities = () async => {'enabled': true};
      await ConnectExtensions.flags(force: true);
      final caps = await staff.capabilities();
      expect(caps.canLink, isTrue);
      expect(caps.canSendPromotions, isFalse);
      final v = await staff.setLink('k1', const ConnectCrmLinkInput(crmCustomerId: 'c1', crmContactId: 'ct', portalPermissions: ['documents.approve'], label: 'không gửi'));
      expect(server.requests.last.body, {'crmCustomerId': 'c1', 'crmContactId': 'ct', 'portalPermissions': ['chat', 'orders.view', 'documents.approve']});
      expect(v.link!.label, 'KH0123 – Cty Minh Phát');
      await staff.setPermissions('k1', ['documents.approve']);
      expect(server.requests.last.body, {'permissions': ['chat', 'orders.view', 'documents.approve']});
      final p = await staff.profile('c1');
      expect(p.receivableBalance, isNull, reason: 'không có quyền xem công nợ');
      expect(p.openOrders, 3);
      final b = await staff.dashboard('c1');
      expect(b.orderChats['o1']!.unread, 2);
      await staff.saveNotice('o1', reason: 'chờ phôi', revisedDate: '2026-12-28');
      expect(server.requests.last.body, {'reason': 'chờ phôi', 'revisedDate': '2026-12-28', 'projectId': null});
      expect((await staff.previewPromotion(const ConnectPromotionAudience.groups(['g1']))).recipients, 42);
      expect(server.requests.last.body, {'audience': {'kind': 'groups', 'groupIds': ['g1']}});
      final r = await staff.sendPromotion(const ConnectPromotionDraft(title: 'T', content: 'C', audience: ConnectPromotionAudience.customers(['c1'])));
      expect(r, (recipients: 40, skipped: 2));
      expect(server.requests.last.body['audience'], {'kind': 'customers', 'crmCustomerIds': ['c1']});
      expect(server.requests.every((r) => r.path.startsWith(base)), isTrue);
    });

    test('mời khách nhanh gắn sẵn khách hàng CRM (mẫu màn 1)', () async {
      server.reply('POST /api/platform/v1/connect/customers/quick-invite', {'outcome': 'created', 'conversationId': 'c9', 'path': '/demo/moi/X', 'conversation': {'id': 'c9', 'kind': 'direct', 'people': []}});
      final invite = ApiConnectInviteRepository(StaffConnectApi(dio: server.dio('https://erp.test')), selfIdProvider: () => 'u1');
      await invite.quickInvite(phone: '0912345678', crm: const ConnectCrmLinkInput(crmCustomerId: 'c1', portalPermissions: ['chat', 'orders.view']));
      expect(server.requests.last.body, {'phone': '0912345678', 'crm': {'crmCustomerId': 'c1', 'crmContactId': null, 'portalPermissions': ['chat', 'orders.view']}});
      await invite.quickInvite(name: 'Chị Mai');
      expect((server.requests.last.body as Map).containsKey('crm'), isFalse);
    });
  });
}
