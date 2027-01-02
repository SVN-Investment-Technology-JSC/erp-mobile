import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../../core/realtime/realtime_service.dart';
import '../../../../core/utils/vn_phone.dart';
import '../../domain/connect_models.dart';
import '../../domain/connect_partner.dart';
import '../../domain/connect_repositories.dart';
import 'api_connect_repositories.dart';
import 'connect_api_client.dart';
import 'connect_http.dart';
import 'connect_parsers.dart';
import 'connect_realtime.dart';
import 'staff_connect_api.dart';

/// Tín hiệu phía khách tới socket NHÂN VIÊN (`CONNECT_CUSTOMER_SIGNAL_EVENT`): socket nhân viên đã vào phòng khách của mình ở các doanh nghiệp khác.
const String connectCustomerSignalEvent = 'connect.customer.changed';

/// Báo realtime-api vào ngay phòng khách của doanh nghiệp vừa vào (không thân; máy chủ nhận tối đa một lần / 5 giây).
const String connectPartnerRefreshEvent = 'connect.partner.refresh';

ConnectPartnerTenant parsePartnerTenant(Object? raw) {
  final j = asMap(raw);
  final code = (str(j['tenantCode']) ?? '').toLowerCase();
  return ConnectPartnerTenant(
    tenantCode: code,
    tenantName: str(j['tenantName']) ?? code,
    logoUrl: str(j['logoUrl']),
    unread: j['unread'] is num ? (j['unread'] as num).toInt() : 0,
    customerId: str(j['customerId']) ?? '',
  );
}

ConnectPartnerPersonalProfile parsePartnerPersonalProfile(Object? raw) {
  final j = asMap(raw);
  final source = str(j['phoneSource']);
  final phone = str(j['phone']);
  return ConnectPartnerPersonalProfile(
    phone: phone == null ? null : vnPhoneLabel(phone),
    phoneSource: source == 'profile' || source == 'account' ? source : null,
    discoverableByPhone: j['discoverableByPhone'] != false,
    conflict: j['conflict'] == true,
  );
}

ConnectPartnerPreview parsePartnerPreview(Object? raw, {required String tenantCode}) {
  final j = asMap(raw);
  final inv = j['invitation'] is Map ? asMap(j['invitation']) : null;
  return ConnectPartnerPreview(
    tenantCode: (str(j['tenantCode']) ?? tenantCode).toLowerCase(),
    tenantName: str(j['tenantName']) ?? tenantCode,
    hasInvitation: inv != null,
    invitationKind: str(inv?['kind']),
    invitationLabel: str(inv?['label']),
    inviterName: str(inv?['inviterName']),
    requireApproval: inv?['requireApproval'] == true,
    member: j['member'] == true,
    displayName: str(j['displayName']) ?? '',
  );
}

ConnectPartnerJoinResult parsePartnerJoin(Object? raw) {
  final j = asMap(raw);
  final kind = str(j['pendingKind']);
  return ConnectPartnerJoinResult(
    tenantCode: (str(j['tenantCode']) ?? '').toLowerCase(),
    tenantName: str(j['tenantName']) ?? '',
    conversationId: str(j['conversationId']),
    directConversationId: str(j['directConversationId']),
    pending: j['pending'] == true,
    pendingKind: kind == 'colleague' || kind == 'group' ? kind : null,
    customerId: str(j['customerId']) ?? '',
    created: j['created'] == true,
  );
}

/// Một mục `PartnerConversation` (DTO khách + `tenantCode`, `tenantName`, `customerId`); [known] bổ sung logo từ `tenants`.
ConnectPartnerConversation parsePartnerConversation(Object? raw, {Map<String, ConnectPartnerTenant> known = const {}}) {
  final j = asMap(raw);
  final code = (str(j['tenantCode']) ?? '').toLowerCase();
  final customerId = str(j['customerId']) ?? known[code]?.customerId ?? '';
  final k = known[code];
  return ConnectPartnerConversation(
    conversation: parseConversation(j, selfId: customerId),
    tenant: ConnectPartnerTenant(tenantCode: code, tenantName: str(j['tenantName']) ?? k?.tenantName ?? code, customerId: customerId, logoUrl: k?.logoUrl, unread: k?.unread ?? 0),
  );
}

ConnectPartnerGroupInviteOptions parsePartnerGroupInviteOptions(Object? raw) {
  final j = asMap(raw);
  return ConnectPartnerGroupInviteOptions(
    canInvite: j['canInvite'] == true,
    requireApproval: j['requireApproval'] == true,
    groupTitle: str(j['groupTitle']) ?? '',
    tenantName: str(j['tenantName']) ?? '',
    companyName: str(j['companyName']) ?? '',
    colleagues: [
      for (final c in asList(j['colleagues']))
        if ((str(asMap(c)['userId']) ?? '').isNotEmpty)
          ConnectPartnerColleague(
            userId: str(asMap(c)['userId'])!,
            displayName: str(asMap(c)['displayName']) ?? '',
            jobTitle: str(asMap(c)['jobTitle']),
            unitName: str(asMap(c)['unitName']),
            status: parsePartnerColleagueStatus(asMap(c)['status']),
          ),
    ],
  );
}

ConnectPartnerGroupInviteResult parsePartnerGroupInviteResult(Object? raw) {
  final j = asMap(raw);
  final expires = str(j['expiresAt']);
  return ConnectPartnerGroupInviteResult(
    invited: j['invited'] is num ? (j['invited'] as num).toInt() : 0,
    skipped: j['skipped'] is num ? (j['skipped'] as num).toInt() : 0,
    requireApproval: j['requireApproval'] == true,
    expiresAt: expires == null ? null : DateTime.tryParse(expires),
  );
}

/// Cầu nối thật: `/api/platform/v1/connect/partner/...` qua [StaffConnectApi] (`ApiClientHelper` của ERP: cookie + `Authorization: Bearer <JWT nhân viên>`,
/// làm mới phiên nhân viên khi 401). KHÔNG dùng [ConnectApiClient]/thẻ khách nào: thẻ khách của doanh nghiệp B chỉ nằm ở máy chủ.
class ApiConnectPartnerRepository implements ConnectPartnerRepository {
  ApiConnectPartnerRepository(
    this.api, {
    ConnectStaffSignalSource? signals,
    ConnectStaffSignalSource? typing,
    void Function(String event, Object data)? emitter,
    Future<void> Function(String url, List<int> bytes, Map<String, String> headers)? uploader,
    this.tenantsTtl = const Duration(seconds: 30),
    DateTime Function()? now,
  }) : _signals = signals ?? _erpSignals,
       // Nguồn tín hiệu riêng (test) mà không có nguồn "đang nhập" thì không nghe socket ERP thật.
       _typing = typing ?? (signals == null ? _erpTyping : null),
       _emitter = emitter ?? RealtimeService.instance.emit,
       _uploader = uploader,
       _now = now ?? DateTime.now;

  final StaffConnectApi api;
  final ConnectStaffSignalSource _signals;
  final ConnectStaffSignalSource? _typing;
  final void Function(String event, Object data) _emitter;
  final Future<void> Function(String url, List<int> bytes, Map<String, String> headers)? _uploader;
  final Duration tenantsTtl;
  final DateTime Function() _now;

  static VoidCallback _erpSignals(void Function(Map<String, dynamic> data) onData) => RealtimeService.instance.listen(connectCustomerSignalEvent, onData);
  static VoidCallback _erpTyping(void Function(Map<String, dynamic> data) onData) => RealtimeService.instance.listen(connectTypingEvent, onData);

  /// Mã khách của mình theo doanh nghiệp (từ `tenants`, `conversations`, `join`): `selfId` của khung chat phía khách.
  final Map<String, ConnectPartnerTenant> _known = {};
  final Map<String, ConnectChatRepository> _chats = {};
  ({DateTime at, Future<List<ConnectPartnerTenant>> value})? _tenants;
  DateTime? _lastRefreshAt;

  /// Doanh nghiệp đã biết (đồng bộ, không gọi mạng).
  ConnectPartnerTenant? knownTenant(String tenantCode) => _known[tenantCode.toLowerCase()];

  void _remember(ConnectPartnerTenant t) {
    if (t.tenantCode.isEmpty) return;
    final old = _known[t.tenantCode];
    _known[t.tenantCode] = ConnectPartnerTenant(
      tenantCode: t.tenantCode,
      tenantName: t.tenantName.isEmpty ? (old?.tenantName ?? t.tenantCode) : t.tenantName,
      customerId: t.customerId.isEmpty ? (old?.customerId ?? '') : t.customerId,
      logoUrl: t.logoUrl ?? old?.logoUrl,
      unread: t.unread,
    );
  }

  Future<dynamic> _root(String method, String path, {Object? data, Map<String, dynamic>? query}) => api.call(method, '$kConnectPartnerRoot/$path', data: data, query: query);

  @override
  Future<dynamic> call(String tenantCode, String method, String path, {Object? data, Map<String, dynamic>? query}) {
    final clean = path.replaceAll(RegExp(r'^/+'), '');
    // Đường ngoài danh sách cầu nối (đơn hàng, gọi/họp, vùng Cá nhân…): máy chủ trả 404; chặn trước, không ra mạng.
    if (!connectPartnerRouteAllowed(clean, tenantCode: tenantCode)) return Future.error(const ConnectApiException(status: 404, code: 'partner_route', message: 'Chức năng này chưa dùng được ở đây.'));
    return _root(method, '${Uri.encodeComponent(tenantCode.toLowerCase())}/$clean', data: data, query: query);
  }

  @override
  Future<ConnectPartnerPreview> preview(String tenantCode, String invitationCode) async =>
      parsePartnerPreview(await _root('GET', 'preview', query: {'tenantCode': tenantCode, 'invitationCode': invitationCode}), tenantCode: tenantCode);

  @override
  Future<ConnectPartnerJoinResult> join(ConnectPartnerInvite invite) async {
    final result = parsePartnerJoin(await _root('POST', 'join', data: invite.toJoinBody()));
    _remember(result.tenant);
    _tenants = null;
    refreshRooms();
    return result;
  }

  /// `connect.partner.refresh` (không thân, tối đa một lần / 5 giây): socket nhân viên vào ngay phòng khách của doanh nghiệp vừa vào.
  void refreshRooms() {
    final now = _now();
    if (_lastRefreshAt != null && now.difference(_lastRefreshAt!) < const Duration(seconds: 5)) return;
    _lastRefreshAt = now;
    _emitter(connectPartnerRefreshEvent, const <String, Object?>{});
  }

  @override
  Future<ConnectPartnerGroupInviteOptions> groupInviteOptions(String tenantCode, String conversationId) async =>
      parsePartnerGroupInviteOptions(await _root('GET', 'group-invite-options', query: {'tenantCode': tenantCode.toLowerCase(), 'conversationId': conversationId}));

  @override
  Future<ConnectPartnerGroupInviteResult> groupInvite(String tenantCode, String conversationId, List<String> userIds) async => parsePartnerGroupInviteResult(
    await _root('POST', 'group-invite', data: {'tenantCode': tenantCode.toLowerCase(), 'conversationId': conversationId, 'userIds': userIds}),
  );

  @override
  Future<List<ConnectPartnerTenant>> tenants({bool force = false}) {
    final cached = _tenants;
    if (!force && cached != null && _now().difference(cached.at) < tenantsTtl) return cached.value;
    final value = _root('GET', 'tenants').then((j) {
      final list = [for (final t in asList(asMap(j)['tenants'])) parsePartnerTenant(t)]..removeWhere((t) => t.tenantCode.isEmpty);
      list.forEach(_remember);
      return list;
    });
    _tenants = (at: _now(), value: value);
    // Lỗi không được nhớ: lần sau hỏi lại.
    unawaited(value.then((_) {}, onError: (Object _) {
      if (identical(_tenants?.value, value)) _tenants = null;
    }));
    return value;
  }

  @override
  Future<ConnectPartnerConversations> conversations() async {
    final j = asMap(await _root('GET', 'conversations'));
    final tenants = [for (final t in asList(j['tenants'])) parsePartnerTenant(t)]..removeWhere((t) => t.tenantCode.isEmpty);
    tenants.forEach(_remember);
    final known = {for (final t in tenants) t.tenantCode: t};
    final items = [
      for (final c in asList(j['items']))
        if ((str(asMap(c)['tenantCode']) ?? '').isNotEmpty) parsePartnerConversation(c, known: {..._known, ...known}),
    ];
    for (final i in items) {
      if (!_known.containsKey(i.tenantCode)) _remember(i.tenant);
    }
    return ConnectPartnerConversations(items: items, unreadTotal: j['unreadTotal'] is num ? (j['unreadTotal'] as num).toInt() : 0, tenants: tenants);
  }

  @override
  Future<ConnectPartnerConversation> conversation(String tenantCode, String conversationId) async {
    final code = tenantCode.toLowerCase();
    var tenant = _known[code];
    if (tenant == null || tenant.customerId.isEmpty) {
      for (final t in await tenants(force: true)) {
        if (t.tenantCode == code) tenant = t;
      }
    }
    // Không phải doanh nghiệp mình là khách (push lạ, link cũ): như không tìm thấy.
    if (tenant == null) throw const ConnectApiException(status: 404, message: 'Không tìm thấy hội thoại.');
    final raw = await call(code, 'GET', 'chat/conversations/${Uri.encodeComponent(conversationId)}');
    return ConnectPartnerConversation(conversation: parseConversation(raw, selfId: tenant.customerId), tenant: tenant);
  }

  @override
  ConnectChatRepository chatFor(String tenantCode) {
    final code = tenantCode.toLowerCase();
    return _chats[code] ??= ApiConnectChatRepository(PartnerChatTransport(
      tenantCode: code,
      call: (method, path, {data, query}) => call(code, method, path, data: data, query: query),
      selfIdProvider: () => _known[code]?.customerId ?? '',
      signals: _signals,
      typing: _typing,
      emitter: _emitter,
      uploader: _uploader,
    ));
  }

  @override
  Stream<void> changes() {
    VoidCallback? off;
    late StreamController<void> controller;
    controller = StreamController<void>.broadcast(
      onListen: () => off = _signals((_) {
        if (!controller.isClosed) controller.add(null);
      }),
      onCancel: () {
        off?.call();
        off = null;
      },
    );
    return controller.stream;
  }

  @override
  Future<ConnectPartnerPersonalProfile> personalProfile() async => parsePartnerPersonalProfile(await _root('GET', 'personal-profile'));

  @override
  Future<ConnectPartnerPersonalProfile> setPersonalDiscoverable(bool value) async =>
      parsePartnerPersonalProfile(await _root('PATCH', 'personal-profile', data: {'discoverableByPhone': value}));

  /// Như thiết bị của khách thường, nhưng KHÔNG gửi token VoIP: cuộc gọi phía khách chưa có trong ERP (không đổ chuông cuộc gọi không nghe được).
  @override
  Future<void> registerDevice(String tenantCode, {required String token, required String platform}) =>
      call(tenantCode, 'POST', 'devices', data: {'kind': 'fcm', 'token': token, 'platform': platform});

  @override
  Future<void> unregisterDevice(String tenantCode, {required String token}) => call(tenantCode, 'POST', 'devices/remove', data: {'kind': 'fcm', 'token': token});
}

/// Lời gọi route khách tương đối (`chat/...`, `groups`...) đã gắn doanh nghiệp.
typedef ConnectPartnerCall = Future<dynamic> Function(String method, String path, {Object? data, Map<String, dynamic>? query});

/// Khung chat PHÍA KHÁCH của một doanh nghiệp khác bằng phiên ERP: cùng [ApiConnectChatRepository] với app khách, chỉ đổi đường gửi (cầu nối
/// `partner/<mã-dn>/<đường khách>` + Bearer nhân viên) và realtime (socket nhân viên: `connect.customer.changed`, `connect.typing`).
class PartnerChatTransport implements ConnectChatTransport {
  PartnerChatTransport({
    required this.tenantCode,
    required ConnectPartnerCall call,
    required this.selfIdProvider,
    required ConnectStaffSignalSource signals,
    ConnectStaffSignalSource? typing,
    required void Function(String event, Object data) emitter,
    Future<void> Function(String url, List<int> bytes, Map<String, String> headers)? uploader,
  }) : _call = call,
       _signals = signals,
       _typing = typing,
       _emitter = emitter,
       _uploader = uploader;

  final String tenantCode;
  final ConnectPartnerCall _call;
  final String Function() selfIdProvider;
  final ConnectStaffSignalSource _signals;
  final ConnectStaffSignalSource? _typing;
  final void Function(String event, Object data) _emitter;
  final Future<void> Function(String url, List<int> bytes, Map<String, String> headers)? _uploader;

  @override
  Future<dynamic> call(String method, String path, {Object? data, Map<String, dynamic>? query}) => _call(method, path, data: data, query: query);

  /// URL ký sẵn của kho tệp: không kèm thẻ nào.
  @override
  Future<void> putSigned(String url, List<int> bytes, Map<String, String> headers) =>
      (_uploader ?? ConnectApiClient(access: _NoSession()).putSigned)(url, bytes, headers);

  @override
  String get selfId => selfIdProvider();

  @override
  bool get staffSide => false;

  /// "Đang nhập" phía khách: kèm `tenantCode` (máy chủ chỉ nhận khi socket đã vào phòng khách của mình ở doanh nghiệp đó).
  @override
  void emit(String event, Object data) {
    if (event == connectTypingEvent && data is Map) {
      _emitter(event, {...data, 'tenantCode': tenantCode});
      return;
    }
    _emitter(event, data);
  }

  @override
  Stream<ConnectEvent> events() {
    VoidCallback? off;
    VoidCallback? offTyping;
    late StreamController<ConnectEvent> controller;
    void add(String event, Map<String, dynamic> data) {
      final e = connectEventFromSignal(event, data, tenantCode: tenantCode);
      if (e != null && !controller.isClosed) controller.add(e);
    }

    controller = StreamController<ConnectEvent>.broadcast(
      onListen: () {
        off = _signals((data) => add(connectCustomerSignalEvent, data));
        offTyping = _typing?.call((data) => add(connectTypingEvent, data));
      },
      onCancel: () {
        off?.call();
        offTyping?.call();
        off = offTyping = null;
      },
    );
    return controller.stream;
  }
}

class _NoSession implements ConnectSessionAccess {
  @override
  CustomerSession? get active => null;
  @override
  Future<CustomerSession?> refresh(CustomerSession expired) async => null;
}
