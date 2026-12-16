import '../../domain/connect_models.dart';
import '../../domain/connect_repositories.dart';
import 'connect_api_client.dart';

// BẢN THẬT (khung): giữ chỗ cho tới khi backend chốt hợp đồng `/api/connect/v1` (khách) và
// `/api/platform/v1/connect` (nhân viên). Mỗi phương thức chỉ cần gọi `client.dio` và ánh xạ DTO -> mô hình ở
// `connect_models.dart`; mọi nơi khác trong app không đổi vì chỉ dùng interface. Hiện ném [ConnectApiNotReady].

class ApiConnectAuthRepository implements ConnectAuthRepository {
  ApiConnectAuthRepository(this.client);
  final ConnectApiClient client;

  Never _na(String op) => throw ConnectApiNotReady(op);

  @override
  Future<ConnectLoginOptions> loginOptions() => _na('auth.options');
  @override
  Future<ConnectInvitePreview> resolveInvite(String tenantCode, {String? inviteCode}) => _na('auth.resolveInvite');
  @override
  Future<CustomerSession> startWithInvite({required String tenantCode, String? inviteCode, required String displayName}) => _na('auth.startWithInvite');
  @override
  Future<Map<String, int>> unreadCounts(List<CustomerSession> wallet) => _na('auth.unreadCounts');
  @override
  Future<CustomerSession?> refreshSession(CustomerSession session) => _na('auth.refresh');
  @override
  Future<void> leaveWorkspace(CustomerSession session) async {}
  @override
  Future<ConnectOtpChallenge> requestLoginOtp({required String phone}) => _na('auth.requestLogin');
  @override
  Future<CustomerIdentity> confirmLoginOtp({required String challengeId, required String code}) => _na('auth.confirmLogin');
  @override
  Future<ConnectOtpChallenge> requestPhoneVerification(CustomerSession session, String phone) => _na('auth.requestVerify');
  @override
  Future<ConnectOtpChallenge> resendPhoneVerification(String challengeId) => _na('auth.resendVerify');
  @override
  Future<CustomerIdentity> confirmPhoneVerification(CustomerSession session, {required String challengeId, required String code}) => _na('auth.confirmVerify');
  @override
  Future<CustomerSession> openVerifiedWorkspace(CustomerIdentity identity, String tenantCode) => _na('auth.openVerified');
  @override
  Future<ConnectProfile> getProfile(CustomerSession session) => _na('auth.profile');
  @override
  Future<ConnectProfile> setNotificationChannels(CustomerSession session, Set<ConnectNotifyChannel> channels) => _na('auth.setChannels');
  @override
  Future<ConnectDeviceLoginRequest> startDeviceLogin({required String deviceName}) => _na('auth.startDeviceLogin');
  @override
  Future<ConnectDeviceLoginStatus> pollDeviceLogin(String requestId) => _na('auth.pollDeviceLogin');
  @override
  Future<ConnectDeviceLoginPreview> previewDeviceLogin(CustomerSession session, String codeOrLink) => _na('auth.previewDeviceLogin');
  @override
  Future<void> answerDeviceLogin(List<CustomerSession> wallet, String codeOrLink, {required bool approve}) => _na('auth.answerDeviceLogin');
  @override
  Future<List<ConnectDevice>> listDevices(CustomerSession session) => _na('auth.devices');
  @override
  Future<void> revokeDevice(CustomerSession session, String deviceId) => _na('auth.revokeDevice');
}

/// [staffSide] true: phiên nhân viên (`/api/platform/v1/connect`); false: phiên khách (`/api/connect/v1`, thẻ doanh nghiệp).
class ApiConnectChatRepository implements ConnectChatRepository {
  ApiConnectChatRepository(this.client, {this.staffSide = false});
  final ConnectApiClient client;
  final bool staffSide;

  Never _na(String op) => throw ConnectApiNotReady(op);

  @override
  Future<List<ConnectConversation>> listConversations() => _na('chat.list');
  @override
  Future<List<ConnectConversation>> searchConversations(String query) => _na('chat.searchConversations');
  @override
  Future<void> setConversationPinned(String conversationId, bool value) => _na('chat.pinConversation');
  @override
  Future<void> setConversationMuted(String conversationId, bool value) => _na('chat.muteConversation');
  @override
  Future<void> hideConversation(String conversationId) => _na('chat.hideConversation');
  @override
  Future<void> setConversationMarkedUnread(String conversationId, bool value) => _na('chat.markUnread');
  @override
  Future<ConnectMessagePage> loadMessages(String conversationId, {String? beforeId}) => _na('chat.messages');
  @override
  Future<ConnectMessage> sendMessage({
    required String conversationId,
    required String body,
    List<String> attachmentIds = const [],
    required String clientId,
    String? replyToId,
    List<String> mentions = const [],
    String? sticker,
    ConnectLocation? location,
  }) => _na('chat.send');
  @override
  Future<ConnectMessage> editMessage(String messageId, String body, {List<String> mentions = const []}) => _na('chat.edit');
  @override
  Future<void> recallMessage(String messageId) => _na('chat.recall');
  @override
  Future<ConnectMessage> reactToMessage(String messageId, String? reaction) => _na('chat.react');
  @override
  Future<List<ConnectPinned>> setMessagePinned(String conversationId, String messageId, bool pinned) => _na('chat.pinMessage');
  @override
  Future<void> forwardMessage(String messageId, List<String> conversationIds) => _na('chat.forward');
  @override
  Future<ConnectSearchPage> searchMessages(String conversationId, String query, {String? beforeId}) => _na('chat.searchMessages');
  @override
  Future<ConnectAttachment> uploadAttachment({
    required String conversationId,
    required List<int> bytes,
    required String fileName,
    required String contentType,
  }) => _na('chat.upload');
  @override
  Future<String?> attachmentUrl(String attachmentId, {bool download = false}) => _na('chat.attachmentUrl');
  @override
  Future<void> markRead(String conversationId, String lastMessageId) => _na('chat.read');
  @override
  Future<void> sendTyping(String conversationId, bool typing) async {}
  @override
  Stream<ConnectEvent> events() => const Stream.empty();
  @override
  Future<List<ConnectReminder>> listReminders(String conversationId) => _na('chat.reminders');
  @override
  Future<ConnectReminder> createReminder(String conversationId, {required String title, required DateTime remindAt, String? messageId}) =>
      _na('chat.createReminder');
  @override
  Future<void> deleteReminder(String reminderId) => _na('chat.deleteReminder');
  @override
  Future<ConnectGroupInfo> getGroup(String conversationId) => _na('group.get');
  @override
  Future<void> renameGroup(String conversationId, String title) => _na('group.rename');
  @override
  Future<List<ConnectParticipant>> listAddableContacts(String conversationId) => _na('group.addable');
  @override
  Future<void> addGroupMembers(String conversationId, List<String> participantIds) => _na('group.addMembers');
  @override
  Future<void> removeGroupMember(String conversationId, String participantId) => _na('group.removeMember');
  @override
  Future<void> setGroupMemberRole(String conversationId, String participantId, ConnectRole role) => _na('group.setRole');
  @override
  Future<void> leaveGroup(String conversationId) => _na('group.leave');
  @override
  Future<String> createGroupInviteLink(String conversationId) => _na('group.inviteLink');
  @override
  Future<void> revokeGroupInviteLink(String conversationId) => _na('group.revokeInviteLink');
  @override
  Future<List<ConnectNotification>> listNotifications() => _na('chat.notifications');
  @override
  Future<void> markNotificationsRead() => _na('chat.notificationsRead');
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

class ApiConnectInviteRepository implements ConnectInviteRepository {
  ApiConnectInviteRepository(this.client);
  final ConnectApiClient client;

  @override
  Future<ConnectInvite> createInvite({required String name, String? phone}) => throw const ConnectApiNotReady('invite.create');
  @override
  Future<bool> isZaloAutoAvailable() async => false;
  @override
  Future<void> sendInviteViaZalo(String inviteId) => throw const ConnectApiNotReady('invite.sendZalo');
  @override
  Future<void> revokeInvite(String inviteId) => throw const ConnectApiNotReady('invite.revoke');
  @override
  Future<ConnectOrgInvite> orgInvite() async => const ConnectOrgInvite(enabled: false);
}
