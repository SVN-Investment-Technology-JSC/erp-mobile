/// Mô hình dữ liệu kênh khách hàng SVN Connect (không phụ thuộc ERP/CRM).
///
/// Quy ước an toàn: DTO phía KHÁCH ([ConnectConversation], [ConnectMessage], [ConnectParticipant]) KHÔNG có
/// số điện thoại của người khác, không có ghi chú nội bộ, không có thông tin phân công. Các trường đó chỉ nằm ở
/// DTO phía nhân viên ([ConnectInboxItem], [ConnectInternalNote]).
library;

// ---------------------------------------------------------------- Đăng nhập khách

enum ConnectOtpChannel { zalo, email }

class ConnectTenant {
  const ConnectTenant({required this.code, required this.name, this.logoUrl, this.emailFallbackEnabled = false});

  final String code;
  final String name;
  final String? logoUrl;

  /// Tenant bật OTP email dự phòng (khách không dùng Zalo).
  final bool emailFallbackEnabled;
}

class ConnectOtpChallenge {
  const ConnectOtpChallenge({
    required this.id,
    required this.channel,
    required this.maskedTarget,
    this.resendAfter = const Duration(seconds: 45),
    this.expiresIn = const Duration(minutes: 5),
  });

  final String id;
  final ConnectOtpChannel channel;

  /// Đích đã che (ví dụ `09******21`), hiển thị cho khách xác nhận.
  final String maskedTarget;
  final Duration resendAfter;
  final Duration expiresIn;
}

class CustomerSession {
  const CustomerSession({
    required this.accountId,
    required this.displayName,
    required this.tenantCode,
    required this.tenantName,
    required this.accessToken,
    this.refreshToken,
    this.expiresAt,
  });

  final String accountId;
  final String displayName;
  final String tenantCode;
  final String tenantName;
  final String accessToken;
  final String? refreshToken;
  final DateTime? expiresAt;

  bool get isExpired => expiresAt != null && DateTime.now().isAfter(expiresAt!);

  CustomerSession copyWith({String? displayName, String? accessToken, String? refreshToken, DateTime? expiresAt}) =>
      CustomerSession(
        accountId: accountId,
        displayName: displayName ?? this.displayName,
        tenantCode: tenantCode,
        tenantName: tenantName,
        accessToken: accessToken ?? this.accessToken,
        refreshToken: refreshToken ?? this.refreshToken,
        expiresAt: expiresAt ?? this.expiresAt,
      );

  Map<String, dynamic> toJson() => {
    'accountId': accountId,
    'displayName': displayName,
    'tenantCode': tenantCode,
    'tenantName': tenantName,
    'accessToken': accessToken,
    if (refreshToken != null) 'refreshToken': refreshToken,
    if (expiresAt != null) 'expiresAt': expiresAt!.toIso8601String(),
  };

  static CustomerSession? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['accountId']?.toString() ?? '';
    final token = raw['accessToken']?.toString() ?? '';
    if (id.isEmpty || token.isEmpty) return null;
    return CustomerSession(
      accountId: id,
      displayName: raw['displayName']?.toString() ?? '',
      tenantCode: raw['tenantCode']?.toString() ?? '',
      tenantName: raw['tenantName']?.toString() ?? '',
      accessToken: token,
      refreshToken: raw['refreshToken']?.toString(),
      expiresAt: DateTime.tryParse(raw['expiresAt']?.toString() ?? ''),
    );
  }
}

/// Mã lỗi đăng nhập khách. Cố ý CHUNG để chống dò (không phân biệt "số chưa đăng ký" với "mã sai").
enum ConnectAuthError { network, invalidRequest, rateLimited, otpRejected, notAvailable }

class ConnectAuthException implements Exception {
  const ConnectAuthException(this.error, {this.retryAfter});
  final ConnectAuthError error;
  final Duration? retryAfter;

  @override
  String toString() => 'ConnectAuthException($error)';
}

// ---------------------------------------------------------------- Chat

enum ConnectConversationKind { direct, group }

class ConnectParticipant {
  const ConnectParticipant({required this.id, required this.displayName, this.isStaff = false});

  final String id;

  /// Chỉ TÊN HIỂN THỊ. Khách không bao giờ nhận số điện thoại/email của người khác.
  final String displayName;
  final bool isStaff;
}

class ConnectAttachment {
  const ConnectAttachment({
    required this.id,
    required this.fileName,
    required this.contentType,
    this.sizeBytes = 0,
    this.isImage = false,
  });

  final String id;
  final String fileName;
  final String contentType;
  final int sizeBytes;
  final bool isImage;
}

class ConnectMessage {
  const ConnectMessage({
    required this.id,
    required this.conversationId,
    required this.senderId,
    required this.body,
    required this.createdAt,
    this.attachments = const [],
    this.isSystem = false,
    this.clientId,
  });

  final String id;
  final String conversationId;
  final String senderId;
  final String body;
  final DateTime createdAt;
  final List<ConnectAttachment> attachments;
  final bool isSystem;
  final String? clientId;
}

/// Mốc đã đọc của một thành viên (để vẽ "Đã xem").
class ConnectReadMarker {
  const ConnectReadMarker({required this.participantId, this.lastReadAt});
  final String participantId;
  final DateTime? lastReadAt;
}

class ConnectMessagePage {
  const ConnectMessagePage({
    required this.messages,
    required this.participants,
    this.readMarkers = const [],
    this.hasMore = false,
  });

  /// Cũ -> mới.
  final List<ConnectMessage> messages;
  final List<ConnectParticipant> participants;
  final List<ConnectReadMarker> readMarkers;
  final bool hasMore;
}

/// Hội thoại nhìn từ phía KHÁCH.
class ConnectConversation {
  const ConnectConversation({
    required this.id,
    required this.kind,
    required this.title,
    required this.participants,
    this.lastMessage,
    this.lastMessageAt,
    this.unreadCount = 0,
    this.canLeave = false,
  });

  final String id;
  final ConnectConversationKind kind;
  final String title;
  final List<ConnectParticipant> participants;
  final ConnectMessage? lastMessage;
  final DateTime? lastMessageAt;
  final int unreadCount;

  /// Nhóm: khách được rời nhóm (MVP: khách không tự tạo nhóm/thêm người).
  final bool canLeave;

  bool get isGroup => kind == ConnectConversationKind.group;

  ConnectConversation copyWith({int? unreadCount, ConnectMessage? lastMessage, DateTime? lastMessageAt}) =>
      ConnectConversation(
        id: id,
        kind: kind,
        title: title,
        participants: participants,
        lastMessage: lastMessage ?? this.lastMessage,
        lastMessageAt: lastMessageAt ?? this.lastMessageAt,
        unreadCount: unreadCount ?? this.unreadCount,
        canLeave: canLeave,
      );
}

enum ConnectEventKind { message, read, typing, conversation }

class ConnectEvent {
  const ConnectEvent(this.kind, {required this.conversationId, this.messageId, this.participantId, this.typing = false});
  final ConnectEventKind kind;
  final String conversationId;
  final String? messageId;
  final String? participantId;
  final bool typing;
}

class ConnectNotification {
  const ConnectNotification({
    required this.id,
    required this.title,
    required this.body,
    required this.createdAt,
    this.conversationId,
    this.read = false,
  });

  final String id;
  final String title;
  final String body;
  final DateTime createdAt;
  final String? conversationId;
  final bool read;
}

// ---------------------------------------------------------------- Customer Inbox (nhân viên)

enum ConnectInboxStatus { open, pending, resolved }

class ConnectCustomerInfo {
  const ConnectCustomerInfo({
    required this.id,
    required this.displayName,
    this.phone,
    this.email,
    this.joinedAt,
    this.groupTitles = const [],
  });

  final String id;
  final String displayName;
  final String? phone;
  final String? email;
  final DateTime? joinedAt;
  final List<String> groupTitles;
}

/// Hội thoại nhìn từ phía NHÂN VIÊN (có trạng thái, người phụ trách, nhãn).
class ConnectInboxItem {
  const ConnectInboxItem({
    required this.conversation,
    required this.status,
    this.assigneeId,
    this.assigneeName,
    this.labels = const [],
    this.customer,
  });

  final ConnectConversation conversation;
  final ConnectInboxStatus status;
  final String? assigneeId;
  final String? assigneeName;
  final List<String> labels;

  /// Chat 1-1: khách đối diện; nhóm: null.
  final ConnectCustomerInfo? customer;

  ConnectInboxItem copyWith({
    ConnectConversation? conversation,
    ConnectInboxStatus? status,
    String? assigneeId,
    String? assigneeName,
    bool clearAssignee = false,
    List<String>? labels,
  }) => ConnectInboxItem(
    conversation: conversation ?? this.conversation,
    status: status ?? this.status,
    assigneeId: clearAssignee ? null : (assigneeId ?? this.assigneeId),
    assigneeName: clearAssignee ? null : (assigneeName ?? this.assigneeName),
    labels: labels ?? this.labels,
    customer: customer,
  );
}

class ConnectInternalNote {
  const ConnectInternalNote({required this.id, required this.authorName, required this.body, required this.createdAt});
  final String id;
  final String authorName;
  final String body;
  final DateTime createdAt;
}

class ConnectStaffMember {
  const ConnectStaffMember({required this.id, required this.name});
  final String id;
  final String name;
}

/// Bộ lọc danh sách Customer Inbox.
class ConnectInboxFilter {
  const ConnectInboxFilter({this.status, this.onlyMine = false, this.label, this.query = ''});
  final ConnectInboxStatus? status;
  final bool onlyMine;
  final String? label;
  final String query;
}
