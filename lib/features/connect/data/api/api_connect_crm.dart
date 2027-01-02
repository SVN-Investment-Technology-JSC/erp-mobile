import '../../domain/connect_crm_models.dart';
import '../../domain/connect_crm_repository.dart';
import 'connect_api_client.dart';
import 'connect_http.dart';
import 'staff_connect_api.dart';
import '../connect_extensions.dart';

String _id(String v) => Uri.encodeComponent(v);

/// Gọi API theo phía: khách (thẻ cổng khách của một doanh nghiệp, `/api/connect/v1/...`) hoặc nhân viên (`/api/platform/v1/connect/...`).
typedef ConnectCrmCall = Future<dynamic> Function(String method, String path, {Object? data, Map<String, dynamic>? query});

ConnectCrmCall customerCrmCall(ConnectApiClient client) =>
    (method, path, {data, query}) => client.call(method, '/api/connect/v1/$path', data: data, query: query);

ConnectCrmCall staffCrmCall(StaffConnectApi api) => (method, path, {data, query}) => api.call(method, path, data: data, query: query);

/// Thẻ ERP trong chat qua API thật (cùng đường dẫn hai phía).
class ApiConnectErpCardRepository implements ConnectErpCardRepository {
  ApiConnectErpCardRepository(this._call);
  final ConnectCrmCall _call;

  @override
  Future<List<ConnectErpRef>> refs(String conversationId, String query) async {
    final j = await _call('GET', 'chat/erp-refs', query: {'conversationId': conversationId, 'q': query});
    return [for (final r in asList(j)) ConnectErpRef.fromJson(r)];
  }

  @override
  Future<void> send(String conversationId, {required String source, required String recordId}) =>
      _call('POST', 'chat/conversations/${_id(conversationId)}/erp-cards', data: {'source': source, 'recordId': recordId});

  @override
  Future<void> action(String conversationId, String messageId, String actionId, {String? note}) => _call(
    'POST',
    'chat/conversations/${_id(conversationId)}/messages/${_id(messageId)}/card-action',
    data: {'actionId': actionId, if ((note ?? '').trim().isNotEmpty) 'note': note!.trim()},
  );
}

/// Tab "Đơn hàng" + tuỳ chọn khuyến mãi của KHÁCH (thẻ của đúng doanh nghiệp).
class ApiConnectCustomerCrmRepository implements ConnectCustomerCrmRepository {
  ApiConnectCustomerCrmRepository(this._call);
  final ConnectCrmCall _call;

  @override
  Future<ConnectOrderList> orders() async => ConnectOrderList.fromJson(await _call('GET', 'orders'));

  @override
  Future<ConnectOrderDetail> order(String orderId) async => ConnectOrderDetail.fromJson(await _call('GET', 'orders/${_id(orderId)}'));

  @override
  Future<({String url, String fileName})> documentUrl(String orderId, String documentId) async {
    final j = asMap(await _call('GET', 'orders/${_id(orderId)}/documents/${_id(documentId)}/url'));
    return (url: str(j['url']) ?? '', fileName: str(j['fileName']) ?? 'chung-tu');
  }

  @override
  Future<String> orderChat(String orderId) async => str(asMap(await _call('POST', 'orders/${_id(orderId)}/chat'))['conversationId']) ?? '';

  @override
  Future<void> ackTerm(String orderId, String termId, String actionId, {String? note}) => _call(
    'POST',
    'orders/${_id(orderId)}/payment-terms/${_id(termId)}/ack',
    data: {'actionId': actionId, if ((note ?? '').trim().isNotEmpty) 'note': note!.trim()},
  );

  @override
  Future<bool> promotionsEnabled() async => asMap(await _call('GET', 'me/promotions'))['enabled'] != false;

  @override
  Future<bool> setPromotionsEnabled(bool enabled) async => asMap(await _call('PUT', 'me/promotions', data: {'enabled': enabled}))['enabled'] != false;
}

({int recipients, int skipped}) _count(Object? raw) {
  final j = asMap(raw);
  int n(Object? v) => v is num ? v.toInt() : 0;
  return (recipients: n(j['recipients']), skipped: n(j['skipped']));
}

/// Phía NHÂN VIÊN qua `StaffConnectApi` (cookie/CSRF/làm mới phiên của ERP).
class ApiConnectStaffCrmRepository implements ConnectStaffCrmRepository {
  ApiConnectStaffCrmRepository(this._call);
  final ConnectCrmCall _call;

  @override
  Future<ConnectCrmCapabilities> capabilities() async {
    // Công ty tắt phần Bán hàng (`capabilities.sales` không phải true): ẩn hồ sơ CRM, bảng đơn, khuyến mãi, gắn CRM khi mời.
    if (!(await ConnectExtensions.flags()).sales) return const ConnectCrmCapabilities();
    return ConnectCrmCapabilities.fromJson(await _call('GET', 'crm/capabilities'));
  }

  @override
  Future<ConnectCrmLinkView> link(String customerId) async => ConnectCrmLinkView.fromJson(await _call('GET', 'customers/${_id(customerId)}/crm-link'));

  @override
  Future<ConnectCrmLinkView> setLink(String customerId, ConnectCrmLinkInput input) async =>
      ConnectCrmLinkView.fromJson(await _call('PUT', 'customers/${_id(customerId)}/crm-link', data: input.toJson()));

  @override
  Future<void> clearLink(String customerId) => _call('DELETE', 'customers/${_id(customerId)}/crm-link');

  @override
  Future<ConnectCrmLinkView> setPermissions(String customerId, List<String> permissions) async =>
      ConnectCrmLinkView.fromJson(await _call('PUT', 'customers/${_id(customerId)}/portal-permissions', data: {'permissions': normalizePortalPermissions(permissions)}));

  @override
  Future<List<ConnectCrmCustomerOption>> customers(String query) async =>
      [for (final c in asList(await _call('GET', 'crm/customers', query: {'q': query.trim()}))) ConnectCrmCustomerOption.fromJson(c)];

  @override
  Future<List<ConnectCrmContactOption>> contacts(String crmCustomerId) async =>
      [for (final c in asList(await _call('GET', 'crm/customers/${_id(crmCustomerId)}/contacts'))) ConnectCrmContactOption.fromJson(c)];

  @override
  Future<List<ConnectCrmGroup>> groups() async => [for (final g in asList(await _call('GET', 'crm/customer-groups'))) ConnectCrmGroup.fromJson(g)];

  @override
  Future<List<ConnectCrmPromotion>> promotionCatalog() async => [
    for (final p in asList(await _call('GET', 'crm/promotions'))) ?ConnectCrmPromotion.tryParse(p),
  ];

  @override
  Future<ConnectErpProfile> profile(String crmCustomerId) async => ConnectErpProfile.fromJson(await _call('GET', 'crm/customers/${_id(crmCustomerId)}/profile'));

  @override
  Future<ConnectCrmDashboard> dashboard(String crmCustomerId) async => ConnectCrmDashboard.fromJson(await _call('GET', 'crm/customers/${_id(crmCustomerId)}/dashboard'));

  @override
  Future<List<ConnectWorkspaceProjectOption>> projects(String crmCustomerId) async =>
      [for (final p in asList(await _call('GET', 'crm/customers/${_id(crmCustomerId)}/projects'))) ConnectWorkspaceProjectOption.fromJson(p)];

  @override
  Future<void> saveNotice(String orderId, {String? reason, String? revisedDate, String? projectId}) =>
      _call('PUT', 'crm/orders/${_id(orderId)}/notice', data: {'reason': reason, 'revisedDate': revisedDate, 'projectId': projectId});

  @override
  Future<String> orderChat(String orderId, String crmCustomerId) async =>
      str(asMap(await _call('POST', 'crm/orders/${_id(orderId)}/chat', data: {'crmCustomerId': crmCustomerId}))['conversationId']) ?? '';

  @override
  Future<List<ConnectPromotionView>> promotions() async => [for (final p in asList(await _call('GET', 'promotions'))) ConnectPromotionView.fromJson(p)];

  @override
  Future<({int recipients, int skipped})> previewPromotion(ConnectPromotionAudience audience) async =>
      _count(await _call('POST', 'promotions/preview', data: {'audience': audience.toJson()}));

  @override
  Future<({int recipients, int skipped})> sendPromotion(ConnectPromotionDraft draft) async => _count(await _call('POST', 'promotions', data: draft.toJson()));
}
