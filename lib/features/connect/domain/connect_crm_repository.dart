import 'connect_crm_models.dart';

/// Thẻ ERP trong chat, CÙNG đường dẫn hai phía (khách `/api/connect/v1/chat/...`, nhân viên `/api/platform/v1/connect/chat/...`).
abstract class ConnectErpCardRepository {
  /// Gõ `#` (`GET chat/erp-refs?q=&conversationId=`): khách chỉ đơn/hợp đồng của mình; nhân viên theo phạm vi CRM.
  Future<List<ConnectErpRef>> refs(String conversationId, String query);

  /// Gửi thẻ vào hội thoại (`POST chat/conversations/:id/erp-cards {source, recordId}`).
  Future<void> send(String conversationId, {required String source, required String recordId});

  /// Bấm nút trên thẻ (`POST chat/conversations/:id/messages/:messageId/card-action {actionId, note?}`); bấm lại thẻ đã chốt: 409.
  Future<void> action(String conversationId, String messageId, String actionId, {String? note});
}

/// Phía KHÁCH, gắn cố định MỘT doanh nghiệp (thẻ cổng khách của doanh nghiệp đó): tab "Đơn hàng" và tuỳ chọn khuyến mãi.
abstract class ConnectCustomerCrmRepository {
  /// `GET orders`.
  Future<ConnectOrderList> orders();

  /// `GET orders/:orderId` (403 khi chưa có quyền `orders.view`).
  Future<ConnectOrderDetail> order(String orderId);

  /// `GET orders/:orderId/documents/:docId/url` → URL ký 5 phút.
  Future<({String url, String fileName})> documentUrl(String orderId, String documentId);

  /// "Hỏi nhà máy" / 💬 (`POST orders/:orderId/chat`) → mã hội thoại của đơn.
  Future<String> orderChat(String orderId);

  /// Tab Thanh toán (`POST orders/:orderId/payment-terms/:termId/ack`): `confirm` | `request_change` (+ ghi chú).
  Future<void> ackTerm(String orderId, String termId, String actionId, {String? note});

  /// `GET|PUT me/promotions {enabled}`.
  Future<bool> promotionsEnabled();
  Future<bool> setPromotionsEnabled(bool enabled);
}

/// Phía NHÂN VIÊN (`/api/platform/v1/connect`), theo quyền và phạm vi CRM của chính nhân viên (máy chủ chuyển tiếp thẻ đăng nhập).
abstract class ConnectStaffCrmRepository {
  Future<ConnectCrmCapabilities> capabilities();

  /// `GET customers/:id/crm-link` (id = khách Connect).
  Future<ConnectCrmLinkView> link(String customerId);
  Future<ConnectCrmLinkView> setLink(String customerId, ConnectCrmLinkInput input);
  Future<void> clearLink(String customerId);
  Future<ConnectCrmLinkView> setPermissions(String customerId, List<String> permissions);

  Future<List<ConnectCrmCustomerOption>> customers(String query);
  Future<List<ConnectCrmContactOption>> contacts(String crmCustomerId);
  Future<List<ConnectCrmGroup>> groups();
  Future<List<ConnectCrmPromotion>> promotionCatalog();

  Future<ConnectErpProfile> profile(String crmCustomerId);
  Future<ConnectCrmDashboard> dashboard(String crmCustomerId);
  Future<List<ConnectWorkspaceProjectOption>> projects(String crmCustomerId);

  /// `PUT crm/orders/:orderId/notice {reason?, revisedDate?, projectId?}` (quyền `crm.order.write`).
  Future<void> saveNotice(String orderId, {String? reason, String? revisedDate, String? projectId});

  /// `POST crm/orders/:orderId/chat {crmCustomerId}` → hội thoại riêng của đơn.
  Future<String> orderChat(String orderId, String crmCustomerId);

  Future<List<ConnectPromotionView>> promotions();
  Future<({int recipients, int skipped})> previewPromotion(ConnectPromotionAudience audience);
  Future<({int recipients, int skipped})> sendPromotion(ConnectPromotionDraft draft);
}
