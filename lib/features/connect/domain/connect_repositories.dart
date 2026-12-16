import 'connect_models.dart';

/// Đăng nhập khách: mã doanh nghiệp -> số điện thoại -> OTP (Zalo ZNS, email dự phòng tuỳ tenant).
/// Bản thật gọi API cổng khách (`/api/connect/v1/auth/...`); bản mock dùng cho phát triển/test.
abstract class ConnectAuthRepository {
  /// Tra doanh nghiệp theo mã (hoặc mã trong link mời). Không tra xuyên tenant bằng số điện thoại.
  Future<ConnectTenant> resolveTenant(String tenantCode, {String? inviteCode});

  /// Gửi OTP tới số điện thoại (kênh Zalo) hoặc email khi [channel] là email và tenant cho phép.
  Future<ConnectOtpChallenge> requestOtp({
    required String tenantCode,
    required String phone,
    String? email,
    String? inviteCode,
    ConnectOtpChannel channel = ConnectOtpChannel.zalo,
  });

  Future<ConnectOtpChallenge> resendOtp(String challengeId);

  /// Xác minh OTP, trả phiên khách. Lỗi luôn là [ConnectAuthError.otpRejected] (không phân biệt nguyên nhân).
  Future<CustomerSession> verifyOtp({required String challengeId, required String code});

  /// Làm mới phiên (token sắp hết hạn); null nếu không làm mới được (bắt đăng nhập lại).
  Future<CustomerSession?> refresh(CustomerSession session);

  /// Đăng xuất phía máy chủ (huỷ phiên, thu hồi refresh token). Lỗi mạng được bỏ qua.
  Future<void> logout(CustomerSession session);
}

/// Chat qua kênh khách. Cùng giao diện cho phía khách và phía nhân viên (hai bản triển khai: `/api/connect/v1`
/// với phiên khách, `/api/platform/v1/connect` với phiên nhân viên).
abstract class ConnectChatRepository {
  Future<List<ConnectConversation>> listConversations();

  Future<ConnectMessagePage> loadMessages(String conversationId, {String? beforeId});

  Future<ConnectMessage> sendMessage({
    required String conversationId,
    required String body,
    List<String> attachmentIds = const [],
    required String clientId,
  });

  Future<ConnectAttachment> uploadAttachment({
    required String conversationId,
    required List<int> bytes,
    required String fileName,
    required String contentType,
  });

  /// URL tải (ký, có hạn) của tệp đính kèm.
  Future<String?> attachmentUrl(String attachmentId);

  Future<void> markRead(String conversationId, String lastMessageId);

  /// Khách rời nhóm (MVP: khách không tự tạo nhóm, không tự thêm người).
  Future<void> leaveGroup(String conversationId);

  Future<void> sendTyping(String conversationId, bool typing);

  /// Sự kiện realtime (tin mới, đã đọc, đang nhập). Bản thật nối socket loại "customer", KHÔNG vào phòng tenant.
  Stream<ConnectEvent> events();

  Future<List<ConnectNotification>> listNotifications();

  Future<void> markNotificationsRead();
}

/// Customer Inbox cho NHÂN VIÊN (cần quyền `connect.inbox.view`; thao tác cần `connect.inbox.manage`).
abstract class ConnectInboxRepository {
  /// Máy chủ đã bật kênh khách cho tenant này chưa (ẩn tab nếu chưa).
  Future<bool> isFeatureEnabled();

  Future<List<ConnectInboxItem>> listConversations({ConnectInboxFilter filter = const ConnectInboxFilter()});

  Future<ConnectCustomerInfo> getCustomer(String customerId);

  Future<List<ConnectStaffMember>> listAssignableStaff();

  /// [staffId] null là bỏ phân công.
  Future<void> assign(String conversationId, String? staffId);

  Future<void> setStatus(String conversationId, ConnectInboxStatus status);

  Future<List<String>> listLabels();

  Future<void> setLabels(String conversationId, List<String> labels);

  /// Ghi chú nội bộ: CHỈ nhân viên thấy, không bao giờ nằm trong DTO khách.
  Future<List<ConnectInternalNote>> listNotes(String conversationId);

  Future<ConnectInternalNote> addNote(String conversationId, String body);
}

/// Đăng ký thiết bị nhận push của kênh khách (cùng Firebase, endpoint riêng của kênh khách).
abstract class ConnectPushRepository {
  Future<void> registerDevice({required String token, required String platform, required String deviceId});

  Future<void> unregisterDevice({required String deviceId});
}
