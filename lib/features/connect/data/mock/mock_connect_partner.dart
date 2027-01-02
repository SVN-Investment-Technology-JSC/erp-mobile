import 'dart:async';

import '../../domain/connect_partner.dart';
import '../../domain/connect_repositories.dart';
import '../api/connect_http.dart';
import 'mock_connect_backend.dart';
import 'mock_connect_w3_server.dart';

/// Cầu nối giả (chế độ mock, test): mặc định chưa là khách của doanh nghiệp nào. Test gán [tenantList], [chats], [previewResult], [joinResult]
/// rồi gọi [emitChange] để giả tín hiệu `connect.customer.changed`. Mọi lời gọi ghi vào [calls].
class MockConnectPartnerRepository implements ConnectPartnerRepository {
  MockConnectPartnerRepository({this.backend});

  final MockConnectBackend? backend;
  final List<String> calls = [];
  List<ConnectPartnerTenant> tenantList = [];
  final Map<String, ConnectChatRepository> chats = {};
  ConnectPartnerPreview? previewResult;
  ConnectPartnerJoinResult? joinResult;
  Object? joinError;
  ConnectPartnerGroupInviteOptions? groupInviteResult;
  final List<({String tenantCode, String conversationId, List<String> userIds})> groupInvites = [];
  final List<ConnectPartnerInvite> joined = [];
  final List<({String tenantCode, String token})> registered = [];
  final List<({String tenantCode, String token})> unregistered = [];
  final StreamController<void> _changes = StreamController<void>.broadcast();

  /// Vùng Cá nhân qua cầu nối (`partner/ca-nhan/personal/...`): test gán để trả lời (null = như doanh nghiệp thường).
  Future<dynamic> Function(String method, String path, {Object? data, Map<String, dynamic>? query})? personalHandler;

  /// `partner/personal-profile`.
  ConnectPartnerPersonalProfile personalProfileValue = const ConnectPartnerPersonalProfile();

  void emitChange() => _changes.add(null);

  ConnectPartnerTenant? _tenant(String code) {
    for (final t in tenantList) {
      if (t.tenantCode == code.toLowerCase()) return t;
    }
    return null;
  }

  @override
  Future<ConnectPartnerPreview> preview(String tenantCode, String invitationCode) async {
    calls.add('preview $tenantCode $invitationCode');
    final p = previewResult;
    if (p == null) throw const ConnectApiException(status: 404, message: 'Không tìm thấy doanh nghiệp.');
    return p;
  }

  @override
  Future<ConnectPartnerJoinResult> join(ConnectPartnerInvite invite) async {
    calls.add('join ${invite.tenantCode ?? '-'} ${invite.invitationCode} ${invite.via}');
    joined.add(invite);
    if (joinError != null) throw joinError!;
    final r = joinResult;
    if (r == null) throw const ConnectApiException(status: 404, message: 'Lời mời đã hết hạn.');
    if (_tenant(r.tenantCode) == null) tenantList = [...tenantList, r.tenant];
    return r;
  }

  @override
  Future<ConnectPartnerGroupInviteOptions> groupInviteOptions(String tenantCode, String conversationId) async {
    calls.add('group-invite-options $tenantCode $conversationId');
    return groupInviteResult ?? const ConnectPartnerGroupInviteOptions(canInvite: false, requireApproval: true, groupTitle: 'Nhóm', tenantName: '', companyName: '');
  }

  @override
  Future<ConnectPartnerGroupInviteResult> groupInvite(String tenantCode, String conversationId, List<String> userIds) async {
    calls.add('group-invite $tenantCode $conversationId ${userIds.join(',')}');
    groupInvites.add((tenantCode: tenantCode, conversationId: conversationId, userIds: List.of(userIds)));
    return ConnectPartnerGroupInviteResult(invited: userIds.length, skipped: 0, requireApproval: groupInviteResult?.requireApproval ?? true);
  }

  @override
  Future<List<ConnectPartnerTenant>> tenants({bool force = false}) async {
    calls.add('tenants');
    return List.of(tenantList);
  }

  @override
  Future<ConnectPartnerConversations> conversations() async {
    calls.add('conversations');
    final items = <ConnectPartnerConversation>[];
    var unread = 0;
    for (final t in tenantList) {
      for (final c in await chatFor(t.tenantCode).listConversations()) {
        items.add(ConnectPartnerConversation(conversation: c, tenant: t));
        unread += c.unreadCount;
      }
    }
    return ConnectPartnerConversations(items: items, unreadTotal: unread, tenants: List.of(tenantList));
  }

  @override
  Future<ConnectPartnerConversation> conversation(String tenantCode, String conversationId) async {
    calls.add('conversation $tenantCode $conversationId');
    final t = _tenant(tenantCode);
    if (t == null) throw const ConnectApiException(status: 404, message: 'Không tìm thấy hội thoại.');
    for (final c in await chatFor(t.tenantCode).listConversations()) {
      if (c.id == conversationId) return ConnectPartnerConversation(conversation: c, tenant: t);
    }
    throw const ConnectApiException(status: 404, message: 'Không tìm thấy hội thoại.');
  }

  @override
  ConnectChatRepository chatFor(String tenantCode) {
    final code = tenantCode.toLowerCase();
    final b = backend;
    return chats[code] ??= b != null ? MockConnectChatRepository(b, side: MockConnectSide.customer, tenantCode: code) : throw StateError('no partner chat for $code');
  }

  @override
  Future<dynamic> call(String tenantCode, String method, String path, {Object? data, Map<String, dynamic>? query}) async {
    calls.add('call $tenantCode $method $path');
    if (!connectPartnerRouteAllowed(path, tenantCode: tenantCode)) throw const ConnectApiException(status: 404);
    final personal = personalHandler;
    if (personal != null && tenantCode.toLowerCase() == kConnectPersonalTenant) return personal(method, path, data: data, query: query);
    final b = backend;
    if (b == null) throw const ConnectApiException(status: 404);
    return MockConnectW3Server.of(b).handle(method, path, data: data, query: query, staff: false);
  }

  @override
  Stream<void> changes() => _changes.stream;

  @override
  Future<ConnectPartnerPersonalProfile> personalProfile() async {
    calls.add('personal-profile');
    return personalProfileValue;
  }

  @override
  Future<ConnectPartnerPersonalProfile> setPersonalDiscoverable(bool value) async {
    calls.add('personal-profile discoverable=$value');
    return personalProfileValue = personalProfileValue.copyWith(discoverableByPhone: value);
  }

  @override
  Future<void> registerDevice(String tenantCode, {required String token, required String platform}) async => registered.add((tenantCode: tenantCode, token: token));

  @override
  Future<void> unregisterDevice(String tenantCode, {required String token}) async => unregistered.add((tenantCode: tenantCode, token: token));
}
