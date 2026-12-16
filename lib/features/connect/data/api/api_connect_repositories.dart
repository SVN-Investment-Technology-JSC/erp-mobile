import '../../domain/connect_models.dart';
import '../../domain/connect_repositories.dart';
import 'connect_api_client.dart';

// BẢN THẬT (khung): giữ chỗ cho tới khi backend chốt hợp đồng `/api/connect/v1` (khách) và
// `/api/platform/v1/connect` (nhân viên). Mỗi phương thức chỉ cần gọi `client.dio` và ánh xạ DTO -> mô hình ở
// `connect_models.dart`; mọi nơi khác trong app không đổi vì chỉ dùng interface. Hiện ném [ConnectApiNotReady].

class ApiConnectAuthRepository implements ConnectAuthRepository {
  ApiConnectAuthRepository(this.client);
  final ConnectApiClient client;

  @override
  Future<ConnectTenant> resolveTenant(String tenantCode, {String? inviteCode}) =>
      throw const ConnectApiNotReady('auth.resolveTenant');

  @override
  Future<ConnectOtpChallenge> requestOtp({
    required String tenantCode,
    required String phone,
    String? email,
    String? inviteCode,
    ConnectOtpChannel channel = ConnectOtpChannel.zalo,
  }) => throw const ConnectApiNotReady('auth.requestOtp');

  @override
  Future<ConnectOtpChallenge> resendOtp(String challengeId) => throw const ConnectApiNotReady('auth.resendOtp');

  @override
  Future<CustomerSession> verifyOtp({required String challengeId, required String code}) =>
      throw const ConnectApiNotReady('auth.verifyOtp');

  @override
  Future<CustomerSession?> refresh(CustomerSession session) => throw const ConnectApiNotReady('auth.refresh');

  @override
  Future<void> logout(CustomerSession session) async {}
}

/// [staffSide] true: phiên nhân viên (`/api/platform/v1/connect`); false: phiên khách (`/api/connect/v1`).
class ApiConnectChatRepository implements ConnectChatRepository {
  ApiConnectChatRepository(this.client, {this.staffSide = false});
  final ConnectApiClient client;
  final bool staffSide;

  @override
  Future<List<ConnectConversation>> listConversations() => throw const ConnectApiNotReady('chat.list');

  @override
  Future<ConnectMessagePage> loadMessages(String conversationId, {String? beforeId}) =>
      throw const ConnectApiNotReady('chat.messages');

  @override
  Future<ConnectMessage> sendMessage({
    required String conversationId,
    required String body,
    List<String> attachmentIds = const [],
    required String clientId,
  }) => throw const ConnectApiNotReady('chat.send');

  @override
  Future<ConnectAttachment> uploadAttachment({
    required String conversationId,
    required List<int> bytes,
    required String fileName,
    required String contentType,
  }) => throw const ConnectApiNotReady('chat.upload');

  @override
  Future<String?> attachmentUrl(String attachmentId) => throw const ConnectApiNotReady('chat.attachmentUrl');

  @override
  Future<void> markRead(String conversationId, String lastMessageId) => throw const ConnectApiNotReady('chat.read');

  @override
  Future<void> leaveGroup(String conversationId) => throw const ConnectApiNotReady('chat.leave');

  @override
  Future<void> sendTyping(String conversationId, bool typing) async {}

  @override
  Stream<ConnectEvent> events() => const Stream.empty();

  @override
  Future<List<ConnectNotification>> listNotifications() => throw const ConnectApiNotReady('chat.notifications');

  @override
  Future<void> markNotificationsRead() => throw const ConnectApiNotReady('chat.notificationsRead');
}

class ApiConnectInboxRepository implements ConnectInboxRepository {
  ApiConnectInboxRepository(this.client);
  final ConnectApiClient client;

  /// Chưa có API: coi là CHƯA BẬT để tab "Khách hàng" không hiện cho tới khi nối xong.
  @override
  Future<bool> isFeatureEnabled() async => false;

  @override
  Future<List<ConnectInboxItem>> listConversations({ConnectInboxFilter filter = const ConnectInboxFilter()}) =>
      throw const ConnectApiNotReady('inbox.list');

  @override
  Future<ConnectCustomerInfo> getCustomer(String customerId) => throw const ConnectApiNotReady('inbox.customer');

  @override
  Future<List<ConnectStaffMember>> listAssignableStaff() => throw const ConnectApiNotReady('inbox.staff');

  @override
  Future<void> assign(String conversationId, String? staffId) => throw const ConnectApiNotReady('inbox.assign');

  @override
  Future<void> setStatus(String conversationId, ConnectInboxStatus status) =>
      throw const ConnectApiNotReady('inbox.status');

  @override
  Future<List<String>> listLabels() => throw const ConnectApiNotReady('inbox.labels');

  @override
  Future<void> setLabels(String conversationId, List<String> labels) => throw const ConnectApiNotReady('inbox.setLabels');

  @override
  Future<List<ConnectInternalNote>> listNotes(String conversationId) => throw const ConnectApiNotReady('inbox.notes');

  @override
  Future<ConnectInternalNote> addNote(String conversationId, String body) => throw const ConnectApiNotReady('inbox.addNote');
}

class ApiConnectPushRepository implements ConnectPushRepository {
  ApiConnectPushRepository(this.client);
  final ConnectApiClient client;

  @override
  Future<void> registerDevice({required String token, required String platform, required String deviceId}) =>
      throw const ConnectApiNotReady('push.register');

  @override
  Future<void> unregisterDevice({required String deviceId}) async {}
}
