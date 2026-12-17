import '../../domain/common/crm_json.dart';
import '../../domain/common/crm_page.dart';
import '../../domain/orders/crm_order_models.dart';
import '../../domain/quotes/crm_quote_models.dart';
import '../crm_api_client.dart';

/// Endpoint đơn bán (web `crm-api.ts`: listOrders, getOrder, createOrder, updateOrder, saveOrderInfoNote,
/// orderAction, saveDelivery, deliveryAction, decideOrderCredit, listPriceLists).
class OrdersRepository {
  OrdersRepository._();
  static final OrdersRepository instance = OrdersRepository._();

  final CrmApiClient _api = CrmApiClient.instance;

  static String _path(String id) => '/orders/${CrmApiClient.seg(id)}';

  CrmOrderDetail _detail(dynamic raw) => CrmOrderDetail.fromJson(CrmJson.map(raw));

  /// `GET /orders`.
  Future<CrmPage<CrmOrderSummary>> listOrders(CrmOrderListQuery query) async =>
      CrmPage.fromJson(await _api.get('/orders', query: query.toQuery()), CrmOrderSummary.fromJson);

  /// `GET /orders/:id`.
  Future<CrmOrderDetail> getOrder(String id) async => _detail(await _api.get(_path(id)));

  /// `POST /orders` (contracts `CreateSalesOrderRequest`).
  Future<CrmOrderDetail> createOrder(Map<String, dynamic> body) async => _detail(await _api.post('/orders', body));

  /// `PATCH /orders/:id` (contracts `UpdateSalesOrderRequest`, kèm `revision`).
  Future<CrmOrderDetail> updateOrder(String id, Map<String, dynamic> body) async =>
      _detail(await _api.patch(_path(id), body));

  /// `PUT /orders/:id/info-note` `{ revision, infoNote }` (null là xoá).
  Future<CrmOrderDetail> saveInfoNote(String id, int revision, String? infoNote) async =>
      _detail(await _api.put('${_path(id)}/info-note', {'revision': revision, 'infoNote': infoNote}));

  /// `POST /orders/:id/{confirm|cancel|close}` `{ revision, reason, confirmReturn? }`.
  Future<CrmOrderDetail> orderAction(
    String id,
    String action,
    int revision, {
    String? reason,
    bool? confirmReturn,
  }) async =>
      _detail(
        await _api.post('${_path(id)}/$action', {
          'revision': revision,
          'reason': reason,
          if (confirmReturn == true) 'confirmReturn': true,
        }),
      );

  /// `POST /orders/:id/submit-approval`: trình duyệt đơn Nháp theo luồng duyệt Hoạt động.
  Future<CrmOrderDetail> submitApproval(String id) async => _detail(await _api.post('${_path(id)}/submit-approval'));

  /// `POST /orders/:id/withdraw-approval`: thu hồi lần trình đang chờ.
  Future<CrmOrderDetail> withdrawApproval(String id) async => _detail(await _api.post('${_path(id)}/withdraw-approval'));

  /// `GET /orders/:id/approval-progress`; null khi không có hồ sơ duyệt hoặc luồng ẩn sơ đồ.
  Future<CrmApprovalProgress?> loadApprovalProgress(String id) async {
    try {
      final progress = CrmJson.map(await _api.get('${_path(id)}/approval-progress'))['progress'];
      return progress is Map ? CrmApprovalProgress.fromJson(CrmJson.map(progress)) : null;
    } catch (_) {
      return null;
    }
  }

  /// `POST /orders/:id/deliveries` hoặc `PATCH /orders/:id/deliveries/:deliveryId` (contracts `SaveDeliveryPlanRequest`).
  Future<CrmOrderDetail> saveDelivery(String orderId, String? deliveryId, Map<String, dynamic> body) async =>
      deliveryId == null
          ? _detail(await _api.post('${_path(orderId)}/deliveries', body))
          : _detail(await _api.patch('${_path(orderId)}/deliveries/${CrmApiClient.seg(deliveryId)}', body));

  /// `POST /orders/:id/deliveries/:deliveryId/{request-issue|cancel|cancel-issue|request-return}`.
  Future<CrmOrderDetail> deliveryAction(
    String orderId,
    String deliveryId,
    String action,
    int revision, {
    String? reason,
  }) async =>
      _detail(
        await _api.post('${_path(orderId)}/deliveries/${CrmApiClient.seg(deliveryId)}/$action', {
          'revision': revision,
          if (reason != null && reason.isNotEmpty) 'reason': reason,
        }),
      );

  /// `POST /orders/:id/request-issue-all` (yêu cầu xuất kho toàn bộ phần còn lại).
  Future<CrmRequestIssueAllResult> requestIssueAll(
    String orderId,
    int revision, {
    String? plannedDate,
  }) async =>
      CrmRequestIssueAllResult.fromJson(
        CrmJson.map(
          await _api.post('${_path(orderId)}/request-issue-all', {
            'revision': revision,
            if (plannedDate != null && plannedDate.isNotEmpty) 'plannedDate': plannedDate,
          }),
        ),
      );

  /// `POST /orders/:id/credit-approval/{approve|reject}` `{ reason }`.
  Future<CrmOrderDetail> decideCredit(String orderId, String decision, {String? reason}) async =>
      _detail(await _api.post(
          '${_path(orderId)}/credit-approval/$decision', {'reason': ?reason}));

  /// `GET /price-lists` (ô chọn bảng giá; web `usePriceLists`).
  Future<List<CrmPriceListOption>> listPriceLists() async =>
      CrmJson.list(await _api.get('/price-lists'), CrmPriceListOption.fromJson);
}
