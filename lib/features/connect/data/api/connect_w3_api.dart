import '../../../../core/config/app_environment.dart';
import '../../domain/connect_models.dart';
import '../../domain/connect_repositories.dart';
import '../../domain/connect_w3_models.dart';
import '../connect_services.dart';
import '../mock/mock_connect_backend.dart';
import '../mock/mock_connect_w3_server.dart';
import 'api_connect_repositories.dart';
import 'connect_api_client.dart';
import 'connect_http.dart';
import 'connect_parsers.dart';
import 'staff_connect_api.dart';

/// Một lời gọi API Connect với đường dẫn TƯƠNG ĐỐI (không có `/api/connect/v1` / `/api/platform/v1/connect`): mỗi phía tự ghép gốc của mình.
/// Cùng hình dạng với `ConnectChatTransport.call`, nên dùng thẳng transport của khung chat được.
typedef ConnectW3Call = Future<dynamic> Function(String method, String path, {Object? data, Map<String, dynamic>? query});

String _enc(String v) => Uri.encodeComponent(v);

/// Phía của người đang xem (khách: màu mẫu xanh, nhân viên: màu ERP).
enum ConnectW3Side { customer, staff }

/// API NHÓM phần W3 (cùng hậu tố ở hai phía): thông tin thêm, link mời có truy vết, cây người mời, gỡ cả nhánh, báo cáo spam, sự kiện.
/// Nhóm CÁ NHÂN (phần M7) dùng lại bằng [call] khác và [groupPath] trỏ đường dẫn của vùng Cá nhân.
class ConnectGroupW3Api {
  ConnectGroupW3Api({required this.call, required this.side, String Function(String conversationId)? groupPath, String? portalOrigin})
    : _groupPath = groupPath ?? ((id) => 'chat/conversations/${_enc(id)}'),
      _portalOrigin = portalOrigin;

  final ConnectW3Call call;
  final ConnectW3Side side;
  final String Function(String conversationId) _groupPath;
  final String? _portalOrigin;

  /// Gốc ghép với `path` máy chủ trả (`/<mã-dn>/nhom/<mã>`): cổng khách (mặc định `AppEnvironment.connectBaseUrl`).
  String get portalOrigin => (_portalOrigin ?? AppEnvironment.connectBaseUrl).replaceAll(RegExp(r'/+$'), '');

  /// Đường dẫn đầy đủ của link mời; QR thêm `?v=qr` để máy chủ lưu vết "Qua QR".
  String portalUrl(String path, {bool qr = false}) => connectPortalUrl(portalOrigin, path, qr: qr);

  String _g(String id, String rest) => '${_groupPath(id)}/$rest';

  Future<ConnectGroupMeta> meta(String id) async => ConnectGroupMeta.fromJson(await call('GET', _g(id, 'group-meta')));
  Future<ConnectGroupMeta> updateMeta(String id, {bool? hideHistoryForNew, bool? archiveOnOrderClose, bool? membersInvite}) async => ConnectGroupMeta.fromJson(
    await call('PATCH', _g(id, 'group-meta'), data: {
      'hideHistoryForNew': ?hideHistoryForNew,
      'archiveOnOrderClose': ?archiveOnOrderClose,
      'membersInvite': ?membersInvite,
    }),
  );

  Future<List<GroupInviteLinkView>> links(String id) async => [for (final l in asList(await call('GET', _g(id, 'invite-links')))) GroupInviteLinkView.fromJson(l)];
  Future<CreateGroupInviteLinkResponse> createLink(String id, {int? expiresInHours, int? maxUses, bool? requireApproval, bool replaceMine = true}) async =>
      CreateGroupInviteLinkResponse.fromJson(
        await call('POST', _g(id, 'invite-links'), data: {
          'expiresInHours': ?expiresInHours,
          'maxUses': ?maxUses,
          'requireApproval': ?requireApproval,
          'replaceMine': replaceMine,
        }),
      );
  Future<void> revokeLink(String id, String linkId) => call('DELETE', _g(id, 'invite-links/${_enc(linkId)}'));

  /// Duyệt / từ chối người chờ vào nhóm (route nhóm sẵn có `join-requests/:customerId/approve|reject`, hai phía).
  Future<void> decideJoin(String id, String customerId, {required bool approve}) => call('POST', _g(id, 'join-requests/${_enc(customerId)}/${approve ? 'approve' : 'reject'}'));

  Future<ConnectMemberTree> tree(String id) async => ConnectMemberTree.fromJson(await call('GET', _g(id, 'member-tree')));

  /// Gỡ thành viên; [includeBranch] = "gỡ cả nhánh người họ mời". Trả số người đã gỡ.
  Future<int> remove(String id, {required String memberType, required String memberId, bool includeBranch = false}) async {
    final j = asMap(await call('POST', _g(id, 'members/remove'), data: {'memberType': memberType, 'memberId': memberId, 'includeBranch': includeBranch}));
    return asList(j['removed']).length;
  }

  Future<ReportGroupMemberResponse> report(String id, String memberId, {String? memberType, String? reason}) async => ReportGroupMemberResponse.fromJson(
    await call('POST', _g(id, 'members/${_enc(memberId)}/report'), data: {'memberType': ?memberType, if ((reason ?? '').trim().isNotEmpty) 'reason': reason!.trim()}),
  );

  Future<List<ConnectGroupEventView>> events(String id, {bool upcoming = false}) async =>
      [for (final e in asList(await call('GET', _g(id, 'events'), query: upcoming ? {'upcoming': '1'} : null))) ConnectGroupEventView.fromJson(e)];
  Future<ConnectGroupEventView> event(String id, String eventId) async => ConnectGroupEventView.fromJson(await call('GET', _g(id, 'events/${_enc(eventId)}')));
  Future<ConnectGroupEventView> createEvent(String id, SaveGroupEventBody body) async => ConnectGroupEventView.fromJson(await call('POST', _g(id, 'events'), data: body.toJson()));
  Future<ConnectGroupEventView> updateEvent(String id, String eventId, SaveGroupEventBody body) async =>
      ConnectGroupEventView.fromJson(await call('PATCH', _g(id, 'events/${_enc(eventId)}'), data: body.toJson()));
  Future<void> cancelEvent(String id, String eventId) => call('DELETE', _g(id, 'events/${_enc(eventId)}'));
  Future<ConnectGroupEventView> rsvp(String id, String eventId, String? response) async =>
      ConnectGroupEventView.fromJson(await call('PUT', _g(id, 'events/${_enc(eventId)}/rsvp'), data: {'response': response}));
  Future<ConnectGroupEventView> contribute(String id, String eventId, bool contributed) async =>
      ConnectGroupEventView.fromJson(await call('PUT', _g(id, 'events/${_enc(eventId)}/contribution'), data: {'contributed': contributed}));

  /// Báo cáo spam của nhóm (chỉ nhân viên; phía khách trả rỗng).
  Future<List<ConnectMemberReportView>> memberReports(String id) async {
    if (side != ConnectW3Side.staff) return const [];
    return [for (final r in asList(await call('GET', _g(id, 'member-reports')))) ConnectMemberReportView.fromJson(r)];
  }

  /// API nhóm cho hội thoại mở bằng [repository] (khung chat / màn thông tin nhóm): dùng đúng transport (thẻ khách hoặc phiên nhân viên).
  /// Chế độ giả lập: máy chủ W3 giả trong bộ nhớ. Nguồn khác (test tự dựng) trả null: giao diện ẩn phần W3.
  static ConnectGroupW3Api? forRepository(ConnectChatRepository repository) {
    if (repository is ApiConnectChatRepository) {
      final t = repository.t;
      return ConnectGroupW3Api(call: t.call, side: t.staffSide ? ConnectW3Side.staff : ConnectW3Side.customer);
    }
    if (repository is MockConnectChatRepository) {
      final staff = repository.side == MockConnectSide.staff;
      return ConnectGroupW3Api(call: MockConnectW3Server.of(repository.backend).caller(staff: staff), side: staff ? ConnectW3Side.staff : ConnectW3Side.customer);
    }
    return null;
  }
}

/// Ghép origin + `path` (`/<mã-dn>/moi|nhom/<mã>`); [qr] thêm `v=qr`.
String connectPortalUrl(String origin, String path, {bool qr = false}) {
  final base = origin.replaceAll(RegExp(r'/+$'), '');
  final p = path.startsWith('/') ? path : '/$path';
  return '$base$p${qr ? '${p.contains('?') ? '&' : '?'}v=qr' : ''}';
}

/// API phía KHÁCH (thẻ doanh nghiệp `cx1`): mời đồng nghiệp (màn 5), duyệt, danh bạ đồng nghiệp, tạo nhóm (màn 6), xem trước lời mời nhóm (màn 21).
class ConnectCustomerW3Api {
  ConnectCustomerW3Api({required this.call, this.publicCall, this.selfId = '', String? portalOrigin}) : _portalOrigin = portalOrigin;

  final ConnectW3Call call;

  /// Gọi không thẻ (xem trước lời mời trước khi đăng nhập); null thì dùng [call].
  final ConnectW3Call? publicCall;

  /// Mã người tham gia của chính khách (dựng hội thoại vừa tạo).
  final String selfId;
  final String? _portalOrigin;

  String get portalOrigin => (_portalOrigin ?? AppEnvironment.connectBaseUrl).replaceAll(RegExp(r'/+$'), '');
  String portalUrl(String path, {bool qr = false}) => connectPortalUrl(portalOrigin, path, qr: qr);

  Future<ColleagueInviteOptions> colleagueOptions() async => ColleagueInviteOptions.fromJson(await call('GET', 'colleague-invites/options'));
  Future<List<ColleagueInviteView>> colleagueInvites() async => [for (final i in asList(await call('GET', 'colleague-invites'))) ColleagueInviteView.fromJson(i)];
  Future<CreateColleagueInviteResponse> createColleagueInvite({required List<String> permissions, required int expiresInHours, required bool requireApproval, int? maxUses}) async =>
      CreateColleagueInviteResponse.fromJson(
        await call('POST', 'colleague-invites', data: {
          'permissions': normalizePortalPermissions(permissions),
          'expiresInHours': expiresInHours,
          'requireApproval': requireApproval,
          'maxUses': ?maxUses,
        }),
      );
  Future<void> revokeColleagueInvite(String id) => call('DELETE', 'colleague-invites/${_enc(id)}');
  Future<List<ColleagueRequestView>> colleagueRequests() async => [for (final r in asList(await call('GET', 'colleague-requests'))) ColleagueRequestView.fromJson(r)];
  Future<MyColleagueRequestStatus> myColleagueStatus() async => MyColleagueRequestStatus.fromJson(await call('GET', 'colleague-requests/mine'));
  Future<ColleagueRequestView> decideColleague(String id, {required bool approve}) async =>
      ColleagueRequestView.fromJson(await call('POST', 'colleague-requests/${_enc(id)}/${approve ? 'approve' : 'reject'}'));
  Future<ConnectColleaguesResponse> colleagues() async => ConnectColleaguesResponse.fromJson(await call('GET', 'colleagues'));
  Future<CustomerGroupOptions> groupOptions() async => CustomerGroupOptions.fromJson(await call('GET', 'groups/new-options'));
  Future<ConnectConversation> createGroup(CreateCustomerGroupBody body) async => parseConversation(await call('POST', 'groups', data: body.toJson()), selfId: selfId);
  Future<ConnectGroupInvitePreview> invitePreview(String tenantCode, String invitation) async =>
      ConnectGroupInvitePreview.fromJson(await (publicCall ?? call)('GET', 'invite-preview/${_enc(tenantCode)}', query: {'invitation': invitation}));

  /// API khách của doanh nghiệp [tenantCode] trong ví (thẻ gắn cố định doanh nghiệp đó). Giả lập: máy chủ W3 giả.
  static ConnectCustomerW3Api forTenant(String tenantCode) {
    final services = ConnectServices.instance..ensureReady();
    final mock = services.mockBackend;
    if (mock != null) {
      final server = MockConnectW3Server.of(mock);
      final call = server.caller(staff: false);
      return ConnectCustomerW3Api(call: call, publicCall: call, selfId: server.customerSelfId);
    }
    final client = services.customerClientFor(tenantCode);
    return ConnectCustomerW3Api.fromClient(client);
  }

  /// Lời mời nhóm trước khi đăng nhập (màn 21): chỉ gọi công khai.
  static ConnectCustomerW3Api public() {
    final services = ConnectServices.instance..ensureReady();
    final mock = services.mockBackend;
    if (mock != null) {
      final call = MockConnectW3Server.of(mock).caller(staff: false);
      return ConnectCustomerW3Api(call: call, publicCall: call);
    }
    final client = ConnectApiClient(access: _NoAccess());
    Future<dynamic> pub(String method, String path, {Object? data, Map<String, dynamic>? query}) => client.publicCall(method, '/api/connect/v1/$path', data: data, query: query);
    return ConnectCustomerW3Api(call: pub, publicCall: pub);
  }

  factory ConnectCustomerW3Api.fromClient(ConnectApiClient client) => ConnectCustomerW3Api(
    call: (method, path, {data, query}) => client.call(method, '/api/connect/v1/$path', data: data, query: query),
    publicCall: (method, path, {data, query}) => client.publicCall(method, '/api/connect/v1/$path', data: data, query: query),
    selfId: client.access.active?.accountId ?? '',
  );
}

class _NoAccess implements ConnectSessionAccess {
  @override
  CustomerSession? get active => null;
  @override
  Future<CustomerSession?> refresh(CustomerSession expired) async => null;
}

/// API phía NHÂN VIÊN (`/api/platform/v1/connect`): cấu hình mời/nhóm/sự kiện, duyệt đồng nghiệp của khách, lưu vết người mời.
class ConnectStaffW3Api {
  ConnectStaffW3Api({required this.call});

  final ConnectW3Call call;

  Future<ConnectInviteGroupSettings> settings() async => ConnectInviteGroupSettings.fromJson(await call('GET', 'invite-group-settings'));
  Future<ConnectInviteGroupSettings> saveSettings(Map<String, Object?> patch) async => ConnectInviteGroupSettings.fromJson(await call('PUT', 'invite-group-settings', data: patch));
  Future<List<ColleagueRequestView>> colleagueRequests({String? customerId}) async =>
      [for (final r in asList(await call('GET', 'colleague-requests', query: customerId == null ? null : {'customerId': customerId}))) ColleagueRequestView.fromJson(r)];
  Future<ColleagueRequestView> decideColleague(String id, {required bool approve}) async =>
      ColleagueRequestView.fromJson(await call('POST', 'colleague-requests/${_enc(id)}/${approve ? 'approve' : 'reject'}'));
  Future<StaffCustomerInviteTrace> inviteTrace(String customerId) async => StaffCustomerInviteTrace.fromJson(await call('GET', 'customers/${_enc(customerId)}/invite-trace'));

  /// API nhân viên mặc định (phiên ERP); giả lập: máy chủ W3 giả.
  static ConnectStaffW3Api standard() {
    final services = ConnectServices.instance..ensureReady();
    final mock = services.mockBackend;
    if (mock != null) return ConnectStaffW3Api(call: MockConnectW3Server.of(mock).caller(staff: true));
    final api = StaffConnectApi();
    return ConnectStaffW3Api(call: api.call);
  }
}

/// Lỗi thành chữ cho người dùng: câu máy chủ nếu có, không thì [fallback].
String connectW3ErrorText(Object error, String fallback) {
  if (error is ConnectApiException) {
    if (error.network) return 'Không có kết nối mạng. Vui lòng thử lại.';
    final m = (error.message ?? '').trim();
    if (m.isNotEmpty) return m;
  }
  return fallback;
}
