import '../../domain/connect_crm_models.dart';
import '../../domain/connect_crm_repository.dart';
import '../../domain/connect_models.dart';
import '../api/connect_http.dart';
import 'mock_connect_backend.dart';
import '../connect_extensions.dart';

/// Dữ liệu CRM giả (phát triển/test, cùng hình dạng JSON với máy chủ W4): khách "KH0123 – Cty Minh Phát" theo dõi 5 đơn như mẫu màn 25–28.
/// Thẻ ERP gửi vào chat được ghi thẳng vào [MockConnectBackend] (khung chat thấy ngay, cùng luồng sự kiện).
class MockConnectCrm {
  MockConnectCrm({this.backend});

  /// Kho chat giả (để thẻ gửi vào hội thoại hiện trong khung chat). Null = chỉ dữ liệu CRM.
  final MockConnectBackend? backend;

  static const String crmCustomerId = 'crm-kh0123';

  /// Nhật ký lời gọi (test kiểm tra đúng thao tác).
  final List<String> calls = [];

  // ---- trạng thái phía khách
  String orderState = 'ok';
  bool promotionsEnabled = true;
  bool canApprove = true;
  final Map<String, ConnectPaymentTermAck> acks = {};
  final Map<String, String> orderChats = {};

  // ---- trạng thái phía nhân viên
  ConnectCrmCapabilities caps = const ConnectCrmCapabilities(crmAvailable: true, canLink: true, canSendPromotions: true, canConfigure: true);
  final Map<String, ConnectCrmLinkView> links = {};
  final List<Map<String, dynamic>> sentPromotions = [];
  final Map<String, Map<String, String?>> notices = {};
  bool receivableVisible = true;

  Future<T> run<T>(String name, T Function() body) async {
    calls.add(name);
    return body();
  }

  // ------------------------------------------------------------------ đơn mẫu (màn 25)

  static Map<String, dynamic> _order(
    String id,
    String code,
    String title, {
    required String stage,
    required String stageLabel,
    required String tone,
    required int progress,
    required String summary,
    required double total,
    String? contract,
    bool signed = true,
    bool late = false,
    int lateDays = 0,
    bool closed = false,
    String? owner,
    String? ownerUserId,
    String? expected,
    String? delivered,
    double? outstanding,
    List<String> actions = const [],
    Map<String, dynamic>? delay,
    int unread = 0,
  }) => {
    'id': id,
    'code': code,
    'title': title,
    'status': closed ? 'DONE' : 'CONFIRMED',
    'statusLabel': stageLabel,
    'stage': stage,
    'stageLabel': stageLabel,
    'tone': tone,
    'progressPercent': progress,
    'late': late,
    'lateDays': lateDays,
    'orderDate': '2026-12-05',
    'expectedDeliveryDate': expected,
    'nextDeliveryDate': null,
    'deliveredAt': delivered,
    'totalAmount': total,
    'outstanding': outstanding,
    'paidPercent': closed ? 100 : 30,
    'contract': contract == null ? null : {'id': 'ct-$id', 'code': contract, 'status': signed ? 'ACTIVE' : 'DRAFT', 'statusLabel': signed ? 'Hiệu lực' : 'Nháp', 'signed': signed, 'signedDate': signed ? '2026-12-06' : null},
    'ownerName': owner,
    'ownerUserId': ownerUserId,
    'delay': delay,
    'customerActions': actions,
    'summaryLine': summary,
    'closed': closed,
    'deliveredRatio': closed ? 1 : 0.5,
    'projectId': null,
    'updatedAt': '2026-12-22T09:10:00Z',
    'chat': {'conversationId': null, 'unread': unread},
  };

  List<Map<String, dynamic>> get orderJson => [
    _order('o-1038', 'SO-1038', 'Máy ép nhựa × 2', stage: 'done', stageLabel: 'Hoàn tất', tone: 'success', progress: 100, summary: '100% · Đã giao 10/12 · Đã thanh toán', total: 180000000, contract: 'HĐ-26/041', closed: true, owner: 'Lan', ownerUserId: 'u-lan', delivered: '2026-12-10', outstanding: 0),
    _order('o-1042', 'SO-1042', 'Linh kiện thay thế (12 mục)', stage: 'delivering', stageLabel: 'Đang giao', tone: 'info', progress: 80, summary: '80% · Dự kiến giao 25/12', total: 45600000, contract: 'HĐ-26/047', owner: 'Mai', ownerUserId: 'u-mai', expected: '2026-12-25', outstanding: 45600000, unread: 2),
    _order(
      'o-1045',
      'SO-1045',
      'Khuôn mẫu M-77',
      stage: 'in_progress',
      stageLabel: 'Đang thực hiện',
      tone: 'danger',
      progress: 55,
      summary: '55% · hạn 20/12',
      total: 120000000,
      contract: 'HĐ-26/050',
      late: true,
      lateDays: 2,
      owner: 'Lan',
      ownerUserId: 'u-lan',
      expected: '2026-12-20',
      outstanding: 84000000,
      delay: {'lateDays': 2, 'revisedDate': notices['o-1045']?['revisedDate'] ?? '2026-12-28', 'reason': notices['o-1045']?['reason'] ?? 'chờ phôi thép nhập về'},
      unread: 3,
    ),
    _order('o-1051', 'SO-1051', 'Lắp đặt dây chuyền đóng gói', stage: 'awaiting_contract', stageLabel: 'Chờ ký hợp đồng', tone: 'warning', progress: 15, summary: '15% · Hợp đồng gửi 21/12, chờ khách ký', total: 48000000, contract: 'HĐ-26/055', signed: false, owner: 'Phúc', ownerUserId: 'u-phuc', outstanding: 0, actions: ['sign_contract'], unread: 1),
    _order('o-1056', 'SO-1056', 'Bảo trì định kỳ 2027', stage: 'awaiting_deposit', stageLabel: 'Chờ đặt cọc', tone: 'neutral', progress: 5, summary: '5% · Báo cáo giá đã duyệt · cọc 30% = 18tr', total: 60000000, contract: 'HĐ-26/058', owner: 'Mai', ownerUserId: 'u-mai', expected: '2027-01-01', outstanding: 18000000, actions: ['pay_deposit']),
  ];

  Map<String, dynamic>? _orderById(String id) {
    for (final o in orderJson) {
      if (o['id'] == id) return o;
    }
    return null;
  }

  Map<String, dynamic> _detailJson(String orderId) {
    final o = Map<String, dynamic>.of(_orderById(orderId) ?? (throw StateError('not found')));
    final contractCode = (asMap(o['contract'])['code'] ?? 'HĐ-26/050').toString();
    final terms = [
      {'id': 't-$orderId-1', 'contractId': 'ct-$orderId', 'contractCode': contractCode, 'seq': 1, 'name': 'Cọc', 'percent': 30, 'amount': 36000000, 'condition': 'ON_SIGN', 'conditionLabel': 'Khi ký hợp đồng', 'dueDate': '2026-12-07', 'status': 'PAID', 'statusLabel': 'Đã thu', 'paid': true},
      {'id': 't-$orderId-2', 'contractId': 'ct-$orderId', 'contractCode': contractCode, 'seq': 2, 'name': 'Nghiệm thu', 'percent': 70, 'amount': 84000000, 'condition': 'AFTER_DELIVERY', 'conditionLabel': 'Sau giao', 'dueDate': null, 'status': 'DUE', 'statusLabel': 'Đến hạn', 'paid': false},
    ];
    o
      ..['timeline'] = [
        {'key': 'ordered', 'label': 'Đặt hàng', 'date': '2026-12-05', 'planned': false, 'state': 'done', 'note': 'Khách xác nhận báo giá'},
        {'key': 'contract', 'label': 'Ký hợp đồng', 'date': '2026-12-06', 'planned': false, 'state': 'done', 'note': contractCode},
        {'key': 'deposit', 'label': 'Đặt cọc 30%', 'date': '2026-12-07', 'planned': false, 'state': 'done', 'note': null},
        {
          'key': 'work',
          'label': 'Thực hiện đơn hàng',
          'date': null,
          'planned': false,
          'state': 'current',
          'note': null,
          'progressPercent': o['progressPercent'],
          'substeps': [
            {'label': 'Lập đơn', 'state': 'done'},
            {'label': 'Xác nhận đơn', 'state': 'done'},
          ],
        },
        {'key': 'delivery-1', 'label': 'Giao hàng', 'date': '2026-12-28', 'planned': true, 'state': 'todo', 'note': null},
        {'key': 'acceptance', 'label': 'Nghiệm thu & thanh toán 70% còn lại · 84tr', 'date': null, 'planned': true, 'state': 'todo', 'note': null},
      ]
      ..['contractDetail'] = {
        ...asMap(o['contract']),
        'title': 'Hợp đồng ${o['title']}',
        'typeLabel': 'Hợp đồng mua bán',
        'validFrom': '2026-12-06',
        'validTo': '2027-03-31',
        'value': o['totalAmount'],
        'warrantyMonths': 12,
        'mainTerms': ['Giao hàng: 20/12', 'Bảo hành 12 tháng'],
        'paymentTerms': terms,
        'documentId': 'doc-$orderId-pdf',
        'appendixCount': 0,
      }
      ..['documents'] = [
        {'id': 'doc-$orderId-pdf', 'name': 'Hợp đồng $contractCode', 'fileName': 'hop-dong.pdf', 'contentType': 'application/pdf', 'typeName': 'Hợp đồng', 'entityType': 'contract', 'updatedAt': '2026-12-06T08:00:00Z'},
        {'id': 'doc-$orderId-inv', 'name': 'INV-2188 Hoá đơn cọc ✔', 'fileName': 'inv-2188.pdf', 'contentType': 'application/pdf', 'typeName': 'Hoá đơn', 'entityType': 'order', 'updatedAt': '2026-12-07T08:00:00Z'},
        {'id': 'doc-$orderId-bom', 'name': 'BOM & bản vẽ M-77 v3', 'fileName': 'bom.xlsx', 'contentType': 'application/vnd.ms-excel', 'typeName': null, 'entityType': 'order', 'updatedAt': '2026-12-08T08:00:00Z'},
      ]
      ..['payment'] = {'total': o['totalAmount'], 'paid': 36000000, 'outstanding': 84000000, 'paidPercent': 30, 'terms': terms}
      ..['deliveries'] = []
      ..['lines'] = []
      ..['acks'] = [
        for (final a in acks.values)
          if (a.termId.startsWith('t-$orderId-')) {'termId': a.termId, 'state': a.state, 'note': a.note, 'byName': a.byName, 'at': a.at},
      ]
      ..['canApprove'] = canApprove;
    return o;
  }

  // ------------------------------------------------------------------ thẻ

  Map<String, dynamic> orderCard(String orderId, {String? tenantCode}) {
    final o = _orderById(orderId) ?? (throw StateError('not found'));
    final c = asMap(o['contract']);
    final stage = o['stage'];
    final stages = [
      {'label': 'Đặt hàng', 'state': 'done'},
      {'label': 'Ký HĐ', 'state': stage == 'awaiting_contract' || stage == 'awaiting_deposit' ? 'current' : 'done'},
      {'label': 'Thực hiện', 'state': stage == 'in_progress' ? 'current' : (stage == 'delivering' || stage == 'done' ? 'done' : 'todo')},
      {'label': 'Giao hàng', 'state': stage == 'delivering' ? 'current' : (stage == 'done' ? 'done' : 'todo')},
      {'label': 'Hoàn tất', 'state': stage == 'done' ? 'done' : 'todo'},
    ];
    final late = o['late'] == true && o['closed'] != true ? ' · TRỄ ${o['lateDays']} ngày' : '';
    return ConnectErpCardData(
      source: 'crm.order',
      recordId: orderId,
      code: o['code'] as String,
      title: o['title'] as String,
      icon: 'package',
      lines: [
        '12 mặt hàng · ${formatVnd(o['totalAmount'] as num)}',
        if (c.isNotEmpty) '${c['code']} ${c['signed'] == true ? '✔ Đã ký' : '⏳ Chờ ký'}',
        if (o['ownerName'] != null) 'Phụ trách: ${o['ownerName']}',
      ],
      statusLabel: 'Trạng thái: ${o['stageLabel']}$late',
      statusTone: o['tone'] as String,
      progressPercent: o['progressPercent'] as int,
      stages: [for (final s in stages) ConnectErpCardStage.fromJson(s)],
      customerPath: '/${tenantCode ?? 'demo'}/don-hang/$orderId',
      staffPath: '/customers?crm=$crmCustomerId&order=$orderId',
      updatedAt: DateTime.now().toUtc().toIso8601String(),
    ).toJson();
  }

  Map<String, dynamic> paymentTermCard(String termId) => ConnectErpCardData(
    source: 'crm.payment_term',
    recordId: termId,
    code: 'INV-2210',
    title: 'Hoá đơn VAT',
    icon: 'receipt',
    lines: const ['45.600.000đ', 'Sau giao · hạn 25/12', 'Đơn SO-1042'],
    statusLabel: 'Chờ xác nhận',
    statusTone: 'warning',
    actions: const [
      ConnectErpCardAction(id: 'confirm', label: 'Xác nhận', audience: 'customer', requiresPermission: 'documents.approve'),
      ConnectErpCardAction(id: 'request_change', label: 'Yêu cầu chỉnh sửa', style: 'secondary', audience: 'customer', requiresPermission: 'documents.approve', needsNote: true),
    ],
    staffPath: '/customers?crm=$crmCustomerId',
    updatedAt: DateTime.now().toUtc().toIso8601String(),
  ).toJson();

  Map<String, dynamic> receivableCard(String recordId) => const ConnectErpCardData(
    source: 'crm.receivable_statement',
    recordId: '$crmCustomerId:2026-11',
    code: 'Công nợ T11',
    title: 'Công nợ T11',
    icon: 'bar-chart-3',
    lines: ['128.400.000đ', 'Đầu kỳ 90.000.000đ · Phát sinh 60.000.000đ · Đã thu 21.600.000đ', 'Tạo từ ERP · 1 click'],
    staffPath: '/customers?crm=$crmCustomerId',
  ).toJson();

  List<ConnectErpRef> _refs({required bool staff}) => [
    for (final o in orderJson) ConnectErpRef(source: 'crm.order', recordId: o['id'] as String, code: o['code'] as String, title: o['title'] as String, statusLabel: o['stageLabel'] as String?),
    for (final o in orderJson)
      if (o['contract'] != null) ConnectErpRef(source: 'crm.contract', recordId: 'ct-${o['id']}', code: asMap(o['contract'])['code'] as String, title: 'Hợp đồng ${o['title']}', statusLabel: asMap(o['contract'])['statusLabel'] as String?),
    if (staff) const ConnectErpRef(source: 'crm.payment_term', recordId: 't-o-1042-2', code: 'INV-2210', title: 'Hoá đơn VAT', statusLabel: 'Chờ xác nhận'),
    if (staff) const ConnectErpRef(source: 'crm.receivable_statement', recordId: '$crmCustomerId:2026-11', code: 'Công nợ T11', title: 'Đối chiếu công nợ', statusLabel: null),
  ];

  Map<String, dynamic> _cardFor(String source, String recordId, String? tenantCode) => switch (source) {
    'crm.order' => orderCard(recordId, tenantCode: tenantCode),
    'crm.payment_term' => paymentTermCard(recordId),
    'crm.receivable_statement' => receivableCard(recordId),
    'crm.contract' => ConnectErpCardData(
      source: 'crm.contract',
      recordId: recordId,
      code: 'HĐ-26/050',
      title: 'Hợp đồng Khuôn mẫu M-77',
      icon: 'file-text',
      lines: const ['Giá trị: 120.000.000đ (đã gồm VAT)', 'Hiệu lực: 06/12/2026 → 31/03/2027'],
      statusLabel: '✔ Đã ký 06/12',
      statusTone: 'success',
      accent: 'success',
      staffPath: '/customers?crm=$crmCustomerId',
    ).toJson(),
    _ => throw StateError('unsupported source'),
  };

  /// Gửi một thẻ vào hội thoại giả [conversationId] của doanh nghiệp [tenantCode] (người gửi [senderId]).
  void postCard(String tenantCode, String conversationId, String senderId, Map<String, dynamic> card) {
    final b = backend;
    if (b == null) return;
    final c = ConnectErpCardData.tryParse(card)!;
    b.append(tenantCode, conversationId, senderId, erpCardPreviewText(source: c.source, code: c.code, title: c.title), erpCard: card);
  }

  void _resolve(String tenantCode, String conversationId, String messageId, String actionId, String? note, String byName) {
    final b = backend;
    if (b == null) return;
    final list = b.tenant(tenantCode).messages[conversationId];
    final i = list?.indexWhere((m) => m.id == messageId) ?? -1;
    if (list == null || i < 0) throw StateError('not found');
    final m = list[i];
    final card = Map<String, dynamic>.of(m.erpCard ?? const {});
    if (card['resolved'] != null) throw const ConnectApiException(status: 409, code: 'conflict', message: 'Thẻ này đã được xử lý.');
    final action = [for (final a in asList(card['actions'])) ConnectErpCardAction.fromJson(a)].where((a) => a.id == actionId).firstOrNull;
    card['resolved'] = {'actionId': actionId, 'label': action?.label ?? actionId, 'byName': byName, 'at': DateTime.now().toUtc().toIso8601String(), 'note': note};
    card['updatedAt'] = DateTime.now().toUtc().toIso8601String();
    list[i] = ConnectMessage(
      id: m.id,
      conversationId: m.conversationId,
      senderId: m.senderId,
      body: m.body,
      createdAt: m.createdAt,
      updatedAt: DateTime.now(),
      erpCard: card,
    );
  }

  /// Kho thẻ cho phía [staff] (nhân viên: doanh nghiệp `demo`) hoặc khách (doanh nghiệp [tenantCode]).
  ConnectErpCardRepository cards({required bool staff, String tenantCode = 'demo'}) => _MockCards(this, staff: staff, tenantCode: tenantCode);
  ConnectCustomerCrmRepository customer(String tenantCode) => _MockCustomerCrm(this, tenantCode);
  ConnectStaffCrmRepository get staff => _MockStaffCrm(this);
}

class _MockCards implements ConnectErpCardRepository {
  _MockCards(this.m, {required this.staff, required this.tenantCode});
  final MockConnectCrm m;
  final bool staff;
  final String tenantCode;

  String get _tenant => staff ? MockConnectBackend.staffTenant : tenantCode;

  @override
  Future<List<ConnectErpRef>> refs(String conversationId, String query) => m.run('cards.refs', () {
    final q = query.trim().toLowerCase();
    return [for (final r in m._refs(staff: staff)) if (q.isEmpty || '${r.code} ${r.title}'.toLowerCase().contains(q)) r];
  });

  @override
  Future<void> send(String conversationId, {required String source, required String recordId}) => m.run('cards.send:$source:$recordId', () {
    if (!staff && source != 'crm.order' && source != 'crm.contract') throw const ConnectApiException(status: 403, code: 'forbidden', message: 'Bạn chưa được cấp quyền phê duyệt chứng từ.');
    final b = m.backend;
    final sender = staff ? MockConnectBackend.staffId : (b?.tenants[_tenant]?.meId ?? '');
    m.postCard(_tenant, conversationId, sender, m._cardFor(source, recordId, _tenant));
  });

  @override
  Future<void> action(String conversationId, String messageId, String actionId, {String? note}) => m.run('cards.action:$actionId', () {
    final name = staff ? 'Nguyễn Văn An' : (m.backend?.tenants[_tenant]?.meName ?? 'Khách');
    m._resolve(_tenant, conversationId, messageId, actionId, note, name);
  });
}

class _MockCustomerCrm implements ConnectCustomerCrmRepository {
  _MockCustomerCrm(this.m, this.tenantCode);
  final MockConnectCrm m;
  final String tenantCode;

  @override
  Future<ConnectOrderList> orders() => m.run('customer.orders:$tenantCode', () {
    final orders = m.orderState == 'ok' ? m.orderJson : const <Map<String, dynamic>>[];
    return ConnectOrderList.fromJson({'state': m.orderState, 'companyName': 'Cty Minh Phát', 'orders': orders});
  });

  @override
  Future<ConnectOrderDetail> order(String orderId) => m.run('customer.order:$orderId', () => ConnectOrderDetail.fromJson(m._detailJson(orderId)));

  @override
  Future<({String url, String fileName})> documentUrl(String orderId, String documentId) =>
      m.run('customer.document:$documentId', () => (url: 'https://files.test/$documentId', fileName: '$documentId.pdf'));

  @override
  Future<String> orderChat(String orderId) => m.run('customer.orderChat:$orderId', () {
    final b = m.backend;
    final existing = b?.tenants[tenantCode]?.conversations.keys.firstOrNull;
    return m.orderChats[orderId] ??= existing ?? 'conv-order-$orderId';
  });

  @override
  Future<void> ackTerm(String orderId, String termId, String actionId, {String? note}) => m.run('customer.ack:$termId:$actionId', () {
    if (!m.canApprove) throw const ConnectApiException(status: 403, code: 'forbidden', message: 'Bạn chưa được cấp quyền phê duyệt chứng từ.');
    if (m.acks.containsKey(termId)) throw const ConnectApiException(status: 409, code: 'conflict', message: 'Thẻ này đã được xử lý.');
    m.acks[termId] = ConnectPaymentTermAck(termId: termId, state: actionId == 'confirm' ? 'confirmed' : 'change_requested', note: note, byName: 'Nguyễn Hùng', at: DateTime.now().toUtc().toIso8601String());
  });

  @override
  Future<bool> promotionsEnabled() => m.run('customer.promotions', () => m.promotionsEnabled);

  @override
  Future<bool> setPromotionsEnabled(bool enabled) => m.run('customer.setPromotions:$enabled', () => m.promotionsEnabled = enabled);
}

class _MockStaffCrm implements ConnectStaffCrmRepository {
  _MockStaffCrm(this.m);
  final MockConnectCrm m;

  static const _customers = [
    ConnectCrmCustomerOption(id: MockConnectCrm.crmCustomerId, code: 'KH0123', name: 'Cty Minh Phát', taxCode: '0312345678', primaryContactName: 'Nguyễn Hùng'),
    ConnectCrmCustomerOption(id: 'crm-kh0456', code: 'KH0456', name: 'Cty Thành Lợi', taxCode: null, primaryContactName: 'Trần Lợi'),
  ];

  ConnectCrmLinkView _view(String customerId) =>
      m.links[customerId] ??
      ConnectCrmLinkView(
        crmAvailable: m.caps.crmAvailable,
        canEdit: m.caps.canLink,
        suggestions: const [ConnectCrmSuggestion(crmCustomerId: MockConnectCrm.crmCustomerId, crmCustomerCode: 'KH0123', crmCustomerName: 'Cty Minh Phát', crmContactId: 'ct-hung', crmContactName: 'Nguyễn Hùng', matchedBy: 'contact_phone')],
      );

  @override
  Future<ConnectCrmCapabilities> capabilities() async {
    if (!(await ConnectExtensions.flags()).sales) return const ConnectCrmCapabilities();
    return m.run('staff.caps', () => m.caps);
  }

  @override
  Future<ConnectCrmLinkView> link(String customerId) => m.run('staff.link:$customerId', () => _view(customerId));

  @override
  Future<ConnectCrmLinkView> setLink(String customerId, ConnectCrmLinkInput input) => m.run('staff.setLink:$customerId:${input.crmCustomerId}', () {
    final c = _customers.where((x) => x.id == input.crmCustomerId).firstOrNull;
    final v = ConnectCrmLinkView(
      link: ConnectCrmLink(crmCustomerId: input.crmCustomerId, crmCustomerCode: c?.code, crmCustomerName: c?.name, crmContactId: input.crmContactId, crmContactName: input.crmContactId == null ? null : 'Nguyễn Hùng'),
      portalPermissions: normalizePortalPermissions(input.portalPermissions ?? connectLinkedDefaultPermissions),
      canEdit: true,
      crmAvailable: true,
    );
    return m.links[customerId] = v;
  });

  @override
  Future<void> clearLink(String customerId) => m.run('staff.clearLink:$customerId', () => m.links.remove(customerId));

  @override
  Future<ConnectCrmLinkView> setPermissions(String customerId, List<String> permissions) => m.run('staff.setPermissions:${normalizePortalPermissions(permissions).join(',')}', () {
    final v = _view(customerId);
    return m.links[customerId] = ConnectCrmLinkView(link: v.link, portalPermissions: normalizePortalPermissions(permissions), suggestions: v.suggestions, canEdit: v.canEdit, crmAvailable: v.crmAvailable);
  });

  @override
  Future<List<ConnectCrmCustomerOption>> customers(String query) => m.run('staff.customers', () {
    final q = query.trim().toLowerCase();
    return [for (final c in _customers) if (q.isEmpty || '${c.code} ${c.name} ${c.taxCode ?? ''}'.toLowerCase().contains(q)) c];
  });

  @override
  Future<List<ConnectCrmContactOption>> contacts(String crmCustomerId) => m.run('staff.contacts', () => const [
    ConnectCrmContactOption(id: 'ct-hung', fullName: 'Nguyễn Hùng', title: 'Trưởng phòng mua hàng', phone: '0901234567', isPrimary: true),
    ConnectCrmContactOption(id: 'ct-vy', fullName: 'Lê Vy', title: 'Kế toán'),
  ]);

  @override
  Future<List<ConnectCrmGroup>> groups() => m.run('staff.groups', () => const [ConnectCrmGroup(id: 'g-vip', name: 'Khách VIP', customerCount: 12), ConnectCrmGroup(id: 'g-nm', name: 'Nhà máy', customerCount: 30)]);

  @override
  Future<List<ConnectCrmPromotion>> promotionCatalog() =>
      m.run('staff.promotionCatalog', () => const [ConnectCrmPromotion(id: 'p-1', code: 'KM-2027-01', name: 'Giảm 10% gói bảo trì 2027', validFrom: '2027-01-01', validTo: '2027-03-31')]);

  @override
  Future<ConnectErpProfile> profile(String crmCustomerId) => m.run('staff.profile:$crmCustomerId', () => ConnectErpProfile.fromJson({
    'customer': {'id': crmCustomerId, 'code': 'KH0123', 'name': 'Cty Minh Phát', 'ownerUserId': 'u-lan', 'ownerName': 'Lan'},
    'receivable': m.receivableVisible ? {'balance': 128400000, 'overdue': 0} : null,
    'openOrders': 3,
    'openWarranty': 1,
    'contacts': [],
    'linkedAccounts': [{'id': 'cust-1', 'displayName': 'Phạm Quốc Khách'}],
    'mainConversationId': 'conv-direct',
  }));

  @override
  Future<ConnectCrmDashboard> dashboard(String crmCustomerId) => m.run('staff.dashboard:$crmCustomerId', () => ConnectCrmDashboard.fromJson({
    'customer': {'id': crmCustomerId, 'code': 'KH0123', 'name': 'Cty Minh Phát'},
    'orderCount': 5,
    'totalValue': 412000000,
    'receivableBalance': m.receivableVisible ? 84000000 : null,
    'orders': m.orderJson,
    'alerts': [
      {'orderId': 'o-1045', 'code': 'SO-1045', 'text': 'SO-1045 trễ 2 ngày – chờ phôi thép (đã báo khách)', 'tone': 'danger'},
      {'orderId': 'o-1056', 'code': 'SO-1056', 'text': 'SO-1056 chưa nhận cọc 18tr, hạn 30/12', 'tone': 'warning'},
    ],
    'todos': [
      {'orderId': 'o-1051', 'text': 'Nhắc khách ký HĐ-26/055 (SO-1051)', 'at': null},
    ],
    'activity': [
      {'orderId': 'o-1045', 'text': 'Khách hỏi tiến độ SO-1045 💬', 'at': DateTime.now().toUtc().toIso8601String()},
    ],
    'people': [
      {'userId': 'u-lan', 'name': 'Lan'},
      {'userId': 'u-mai', 'name': 'Mai'},
      {'userId': 'u-phuc', 'name': 'Phúc'},
    ],
    'mainConversationId': 'conv-direct',
    'orderChats': {
      'o-1045': {'conversationId': 'conv-direct', 'unread': 3},
    },
  }));

  @override
  Future<List<ConnectWorkspaceProjectOption>> projects(String crmCustomerId) =>
      m.run('staff.projects', () => const [ConnectWorkspaceProjectOption(id: 'pj-1', name: 'Khuôn M-77', progressPercent: 55)]);

  @override
  Future<void> saveNotice(String orderId, {String? reason, String? revisedDate, String? projectId}) =>
      m.run('staff.notice:$orderId', () => m.notices[orderId] = {'reason': reason, 'revisedDate': revisedDate, 'projectId': projectId});

  @override
  Future<String> orderChat(String orderId, String crmCustomerId) => m.run('staff.orderChat:$orderId', () => 'conv-direct');

  @override
  Future<List<ConnectPromotionView>> promotions() => m.run('staff.promotions', () => [
    for (final p in m.sentPromotions) ConnectPromotionView(id: p['id'] as String, title: p['title'] as String, recipients: p['recipients'] as int, createdByName: 'Nguyễn Văn An', createdAt: p['createdAt'] as String),
  ]);

  @override
  Future<({int recipients, int skipped})> previewPromotion(ConnectPromotionAudience audience) =>
      m.run('staff.previewPromotion:${audience.kind}', () => (recipients: audience.kind == 'all' ? 42 : 3 * (audience.ids.isEmpty ? 1 : audience.ids.length), skipped: 1));

  @override
  Future<({int recipients, int skipped})> sendPromotion(ConnectPromotionDraft draft) => m.run('staff.sendPromotion:${draft.audience.kind}', () {
    m.sentPromotions.insert(0, {...draft.toJson(), 'id': 'promo-${m.sentPromotions.length + 1}', 'recipients': 41, 'createdAt': DateTime.now().toUtc().toIso8601String()});
    return (recipients: 41, skipped: 1);
  });
}
