import 'dart:async';

import '../../domain/connect_models.dart';
import '../../domain/connect_repositories.dart';

/// Máy chủ giả trong bộ nhớ cho kênh khách: dùng khi chạy dev/test, TRƯỚC khi backend chốt hợp đồng API.
/// Một đối tượng giữ dữ liệu chung, ba "mặt tiền" (khách, nhân viên, đăng nhập) cùng đọc ghi để thử trọn luồng.
class MockConnectBackend {
  MockConnectBackend({this.latency = Duration.zero, DateTime Function()? now}) : _now = now ?? DateTime.now {
    _seed();
  }

  final Duration latency;
  final DateTime Function() _now;

  static const String validOtp = '123456';
  static const String customerId = 'cust-1';
  static const String staffId = 'staff-1';

  // ---- đăng nhập
  final Map<String, ConnectTenant> tenants = {
    'demo': const ConnectTenant(code: 'demo', name: 'Công ty Demo', emailFallbackEnabled: true),
    'abc': const ConnectTenant(code: 'abc', name: 'ABC Logistics'),
  };
  final Map<String, ({String tenant, String phone})> challenges = {};
  int otpRequests = 0;
  int maxOtpRequests = 5;
  int _seq = 0;
  String nextId(String p) => '$p-${++_seq}';

  // ---- hội thoại
  final Map<String, ConnectConversation> conversations = {};
  final Map<String, List<ConnectMessage>> messages = {};
  final Map<String, ConnectInboxItem> inbox = {};
  final Map<String, List<ConnectInternalNote>> notes = {};
  final Map<String, ConnectAttachment> attachments = {};
  final Map<String, DateTime> customerReadAt = {};
  final List<ConnectNotification> notifications = [];
  final List<String> labels = ['Báo giá', 'Khiếu nại', 'VIP'];
  final registeredDevices = <String>{};
  final StreamController<ConnectEvent> events = StreamController<ConnectEvent>.broadcast();

  bool featureEnabled = true;

  /// Nhật ký lời gọi (test kiểm tra "khách không gọi API nhân viên", v.v.).
  final List<String> calls = [];

  Future<T> run<T>(String name, T Function() body) async {
    calls.add(name);
    if (latency > Duration.zero) await Future<void>.delayed(latency);
    return body();
  }

  static const staffAn = ConnectParticipant(id: staffId, displayName: 'Nguyễn Văn An', isStaff: true);
  static const customerMe = ConnectParticipant(id: customerId, displayName: 'Phạm Quốc Khách');
  static const customerB = ConnectParticipant(id: 'cust-2', displayName: 'Trần Minh');
  static const customerC = ConnectParticipant(id: 'cust-3', displayName: 'Lê Hoa');

  void _seed() {
    final t0 = _now().subtract(const Duration(hours: 3));
    final d1 = ConnectConversation(
      id: 'conv-direct',
      kind: ConnectConversationKind.direct,
      title: staffAn.displayName,
      participants: const [staffAn, customerMe],
    );
    final g1 = ConnectConversation(
      id: 'conv-group',
      kind: ConnectConversationKind.group,
      title: 'Nhóm dự án ABC',
      participants: const [staffAn, customerMe, customerB, customerC],
      canLeave: true,
    );
    conversations[d1.id] = d1;
    conversations[g1.id] = g1;
    messages[d1.id] = [
      ConnectMessage(id: 'm1', conversationId: d1.id, senderId: customerId, body: 'Chào anh, em cần báo giá lô hàng mới.', createdAt: t0),
      ConnectMessage(id: 'm2', conversationId: d1.id, senderId: staffId, body: 'Chào chị, anh gửi báo giá trong chiều nay nhé.', createdAt: t0.add(const Duration(minutes: 5))),
    ];
    messages[g1.id] = [
      ConnectMessage(id: 'm3', conversationId: g1.id, senderId: 'cust-2', body: 'Mai mấy giờ giao hàng vậy anh?', createdAt: t0.add(const Duration(minutes: 30))),
      ConnectMessage(id: 'm4', conversationId: g1.id, senderId: staffId, body: '9 giờ sáng nhé cả nhà.', createdAt: t0.add(const Duration(minutes: 40))),
    ];
    for (final c in [d1, g1]) {
      final last = messages[c.id]!.last;
      conversations[c.id] = c.copyWith(lastMessage: last, lastMessageAt: last.createdAt, unreadCount: c.id == d1.id ? 1 : 0);
    }
    inbox[d1.id] = ConnectInboxItem(
      conversation: conversations[d1.id]!,
      status: ConnectInboxStatus.open,
      assigneeId: staffId,
      assigneeName: staffAn.displayName,
      labels: const ['Báo giá'],
      customer: ConnectCustomerInfo(
        id: customerId,
        displayName: customerMe.displayName,
        phone: '0901234567',
        email: 'khach@example.com',
        joinedAt: t0.subtract(const Duration(days: 20)),
        groupTitles: const ['Nhóm dự án ABC'],
      ),
    );
    inbox[g1.id] = ConnectInboxItem(conversation: conversations[g1.id]!, status: ConnectInboxStatus.pending);
    notes[d1.id] = [
      ConnectInternalNote(id: 'n1', authorName: 'Trần Thị Bích', body: 'Khách quan trọng, ưu tiên trả lời trong 1 giờ.', createdAt: t0),
    ];
    notifications.add(ConnectNotification(
      id: 'nt1',
      title: staffAn.displayName,
      body: messages[d1.id]!.last.body,
      createdAt: t0.add(const Duration(minutes: 5)),
      conversationId: d1.id,
    ));
  }

  ConnectMessage append(String conversationId, String senderId, String body,
      {List<ConnectAttachment> files = const [], String? clientId}) {
    final msg = ConnectMessage(
      id: nextId('msg'),
      conversationId: conversationId,
      senderId: senderId,
      body: body,
      createdAt: _now(),
      attachments: files,
      clientId: clientId,
    );
    messages.putIfAbsent(conversationId, () => []).add(msg);
    final conv = conversations[conversationId]!;
    final fromMe = senderId == customerId;
    conversations[conversationId] = conv.copyWith(
      lastMessage: msg,
      lastMessageAt: msg.createdAt,
      unreadCount: fromMe ? conv.unreadCount : conv.unreadCount + 1,
    );
    final item = inbox[conversationId];
    if (item != null) inbox[conversationId] = item.copyWith(conversation: conversations[conversationId]);
    events.add(ConnectEvent(ConnectEventKind.message, conversationId: conversationId, messageId: msg.id, participantId: senderId));
    return msg;
  }

  void dispose() => events.close();
}

// ------------------------------------------------------------------ Mặt tiền

class MockConnectAuthRepository implements ConnectAuthRepository {
  MockConnectAuthRepository(this.backend);
  final MockConnectBackend backend;

  static final _phone = RegExp(r'^\+?\d{9,12}$');

  @override
  Future<ConnectTenant> resolveTenant(String tenantCode, {String? inviteCode}) => backend.run('auth.resolveTenant', () {
    final t = backend.tenants[tenantCode.trim().toLowerCase()];
    if (t == null) throw const ConnectAuthException(ConnectAuthError.invalidRequest);
    return t;
  });

  @override
  Future<ConnectOtpChallenge> requestOtp({
    required String tenantCode,
    required String phone,
    String? email,
    String? inviteCode,
    ConnectOtpChannel channel = ConnectOtpChannel.zalo,
  }) => backend.run('auth.requestOtp', () {
    final tenant = backend.tenants[tenantCode.trim().toLowerCase()];
    final clean = phone.replaceAll(RegExp(r'[\s.-]'), '');
    if (tenant == null || !_phone.hasMatch(clean)) throw const ConnectAuthException(ConnectAuthError.invalidRequest);
    if (channel == ConnectOtpChannel.email && (!tenant.emailFallbackEnabled || (email ?? '').isEmpty)) {
      throw const ConnectAuthException(ConnectAuthError.invalidRequest);
    }
    if (++backend.otpRequests > backend.maxOtpRequests) {
      throw const ConnectAuthException(ConnectAuthError.rateLimited, retryAfter: Duration(minutes: 10));
    }
    final id = backend.nextId('otp');
    backend.challenges[id] = (tenant: tenant.code, phone: clean);
    return ConnectOtpChallenge(
      id: id,
      channel: channel,
      maskedTarget: channel == ConnectOtpChannel.email ? _maskEmail(email!) : _maskPhone(clean),
    );
  });

  @override
  Future<ConnectOtpChallenge> resendOtp(String challengeId) => backend.run('auth.resendOtp', () {
    final c = backend.challenges[challengeId];
    if (c == null) throw const ConnectAuthException(ConnectAuthError.invalidRequest);
    if (++backend.otpRequests > backend.maxOtpRequests) {
      throw const ConnectAuthException(ConnectAuthError.rateLimited, retryAfter: Duration(minutes: 10));
    }
    return ConnectOtpChallenge(id: challengeId, channel: ConnectOtpChannel.zalo, maskedTarget: _maskPhone(c.phone));
  });

  @override
  Future<CustomerSession> verifyOtp({required String challengeId, required String code}) => backend.run('auth.verifyOtp', () {
    final c = backend.challenges[challengeId];
    if (c == null || code != MockConnectBackend.validOtp) throw const ConnectAuthException(ConnectAuthError.otpRejected);
    backend.challenges.remove(challengeId);
    final tenant = backend.tenants[c.tenant]!;
    return CustomerSession(
      accountId: MockConnectBackend.customerId,
      displayName: MockConnectBackend.customerMe.displayName,
      tenantCode: tenant.code,
      tenantName: tenant.name,
      accessToken: 'mock-token-${backend.nextId('t')}',
      refreshToken: 'mock-refresh',
    );
  });

  @override
  Future<CustomerSession?> refresh(CustomerSession session) => backend.run('auth.refresh', () => session);

  @override
  Future<void> logout(CustomerSession session) => backend.run('auth.logout', () {});

  static String _maskPhone(String p) =>
      p.length <= 4 ? p : '${p.substring(0, 2)}${'*' * (p.length - 4)}${p.substring(p.length - 2)}';

  static String _maskEmail(String e) {
    final at = e.indexOf('@');
    if (at <= 1) return e;
    return '${e[0]}***${e.substring(at)}';
  }
}

enum MockConnectSide { customer, staff }

class MockConnectChatRepository implements ConnectChatRepository {
  MockConnectChatRepository(this.backend, {this.side = MockConnectSide.customer});
  final MockConnectBackend backend;
  final MockConnectSide side;

  String get _me => side == MockConnectSide.customer ? MockConnectBackend.customerId : MockConnectBackend.staffId;

  @override
  Future<List<ConnectConversation>> listConversations() => backend.run('chat.${side.name}.list', () {
    final list = backend.conversations.values.toList()
      ..sort((a, b) => (b.lastMessageAt ?? DateTime(2000)).compareTo(a.lastMessageAt ?? DateTime(2000)));
    return list;
  });

  @override
  Future<ConnectMessagePage> loadMessages(String conversationId, {String? beforeId}) =>
      backend.run('chat.${side.name}.messages', () {
        final conv = backend.conversations[conversationId];
        if (conv == null) throw StateError('not found');
        final all = backend.messages[conversationId] ?? const <ConnectMessage>[];
        var end = all.length;
        if (beforeId != null) {
          final i = all.indexWhere((m) => m.id == beforeId);
          if (i >= 0) end = i;
        }
        final start = end > 30 ? end - 30 : 0;
        return ConnectMessagePage(
          messages: all.sublist(start, end),
          participants: conv.participants,
          readMarkers: [
            if (backend.customerReadAt[conversationId] != null)
              ConnectReadMarker(participantId: MockConnectBackend.customerId, lastReadAt: backend.customerReadAt[conversationId]),
          ],
          hasMore: start > 0,
        );
      });

  @override
  Future<ConnectMessage> sendMessage({
    required String conversationId,
    required String body,
    List<String> attachmentIds = const [],
    required String clientId,
  }) => backend.run('chat.${side.name}.send', () {
    if (body.trim().isEmpty && attachmentIds.isEmpty) throw StateError('empty');
    final files = [for (final id in attachmentIds) ?backend.attachments[id]];
    return backend.append(conversationId, _me, body.trim(), files: files, clientId: clientId);
  });

  @override
  Future<ConnectAttachment> uploadAttachment({
    required String conversationId,
    required List<int> bytes,
    required String fileName,
    required String contentType,
  }) => backend.run('chat.${side.name}.upload', () {
    final a = ConnectAttachment(
      id: backend.nextId('att'),
      fileName: fileName,
      contentType: contentType,
      sizeBytes: bytes.length,
      isImage: contentType.startsWith('image/'),
    );
    backend.attachments[a.id] = a;
    return a;
  });

  @override
  Future<String?> attachmentUrl(String attachmentId) async => null;

  @override
  Future<void> markRead(String conversationId, String lastMessageId) => backend.run('chat.${side.name}.read', () {
    final c = backend.conversations[conversationId];
    if (c == null) return;
    if (side == MockConnectSide.customer) {
      backend.customerReadAt[conversationId] = DateTime.now();
      backend.conversations[conversationId] = c.copyWith(unreadCount: 0);
      backend.events.add(ConnectEvent(ConnectEventKind.read, conversationId: conversationId, participantId: _me));
    }
  });

  @override
  Future<void> leaveGroup(String conversationId) => backend.run('chat.${side.name}.leave', () {
    backend.conversations.remove(conversationId);
    backend.inbox.remove(conversationId);
    backend.events.add(ConnectEvent(ConnectEventKind.conversation, conversationId: conversationId));
  });

  @override
  Future<void> sendTyping(String conversationId, bool typing) async {}

  @override
  Stream<ConnectEvent> events() => backend.events.stream;

  @override
  Future<List<ConnectNotification>> listNotifications() => backend.run('chat.notifications', () => List.of(backend.notifications));

  @override
  Future<void> markNotificationsRead() => backend.run('chat.notificationsRead', () {
    for (var i = 0; i < backend.notifications.length; i++) {
      final n = backend.notifications[i];
      backend.notifications[i] = ConnectNotification(
        id: n.id, title: n.title, body: n.body, createdAt: n.createdAt, conversationId: n.conversationId, read: true);
    }
  });
}

class MockConnectInboxRepository implements ConnectInboxRepository {
  MockConnectInboxRepository(this.backend);
  final MockConnectBackend backend;

  @override
  Future<bool> isFeatureEnabled() => backend.run('inbox.enabled', () => backend.featureEnabled);

  @override
  Future<List<ConnectInboxItem>> listConversations({ConnectInboxFilter filter = const ConnectInboxFilter()}) =>
      backend.run('inbox.list', () {
        final q = filter.query.trim().toLowerCase();
        final list = backend.inbox.values.where((i) {
          if (filter.status != null && i.status != filter.status) return false;
          if (filter.onlyMine && i.assigneeId != MockConnectBackend.staffId) return false;
          if (filter.label != null && !i.labels.contains(filter.label)) return false;
          if (q.isNotEmpty && !i.conversation.title.toLowerCase().contains(q)) return false;
          return true;
        }).toList()
          ..sort((a, b) => (b.conversation.lastMessageAt ?? DateTime(2000)).compareTo(a.conversation.lastMessageAt ?? DateTime(2000)));
        return list;
      });

  @override
  Future<ConnectCustomerInfo> getCustomer(String customerId) => backend.run('inbox.customer', () {
    for (final i in backend.inbox.values) {
      if (i.customer?.id == customerId) return i.customer!;
    }
    throw StateError('not found');
  });

  @override
  Future<List<ConnectStaffMember>> listAssignableStaff() => backend.run('inbox.staff', () => const [
    ConnectStaffMember(id: MockConnectBackend.staffId, name: 'Nguyễn Văn An'),
    ConnectStaffMember(id: 'staff-2', name: 'Trần Thị Bích'),
  ]);

  @override
  Future<void> assign(String conversationId, String? staffId) => backend.run('inbox.assign', () {
    final i = backend.inbox[conversationId];
    if (i == null) return;
    final name = staffId == null ? null : (staffId == MockConnectBackend.staffId ? 'Nguyễn Văn An' : 'Trần Thị Bích');
    backend.inbox[conversationId] = staffId == null
        ? i.copyWith(clearAssignee: true)
        : i.copyWith(assigneeId: staffId, assigneeName: name);
  });

  @override
  Future<void> setStatus(String conversationId, ConnectInboxStatus status) => backend.run('inbox.status', () {
    final i = backend.inbox[conversationId];
    if (i != null) backend.inbox[conversationId] = i.copyWith(status: status);
  });

  @override
  Future<List<String>> listLabels() => backend.run('inbox.labels', () => List.of(backend.labels));

  @override
  Future<void> setLabels(String conversationId, List<String> labels) => backend.run('inbox.setLabels', () {
    final i = backend.inbox[conversationId];
    if (i != null) backend.inbox[conversationId] = i.copyWith(labels: labels);
  });

  @override
  Future<List<ConnectInternalNote>> listNotes(String conversationId) =>
      backend.run('inbox.notes', () => List.of(backend.notes[conversationId] ?? const []));

  @override
  Future<ConnectInternalNote> addNote(String conversationId, String body) => backend.run('inbox.addNote', () {
    final n = ConnectInternalNote(id: backend.nextId('note'), authorName: 'Bạn', body: body.trim(), createdAt: DateTime.now());
    backend.notes.putIfAbsent(conversationId, () => []).add(n);
    return n;
  });
}

class MockConnectPushRepository implements ConnectPushRepository {
  MockConnectPushRepository(this.backend);
  final MockConnectBackend backend;

  @override
  Future<void> registerDevice({required String token, required String platform, required String deviceId}) =>
      backend.run('push.register', () => backend.registeredDevices.add(deviceId));

  @override
  Future<void> unregisterDevice({required String deviceId}) =>
      backend.run('push.unregister', () => backend.registeredDevices.remove(deviceId));
}
