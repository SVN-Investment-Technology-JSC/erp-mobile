/// Mô hình phần W3 của "Connect theo mẫu khách hàng" (mẫu màn 5, 6, 20–24): khách mời đồng nghiệp, nhóm do khách tạo, link nhóm có truy vết,
/// lời mời nhóm, cây người mời, sự kiện nhóm. Khớp hợp đồng web `packages/contracts/connect/src/lib/connect-invite-groups.ts` (cùng tên trường JSON).
/// Mọi `fromJson` chịu được trường thiếu (máy chủ cũ/mới), không bao giờ ném. Không phụ thuộc kho/HTTP: nhóm CÁ NHÂN (phần M7) dùng lại nguyên.
library;

Map<String, dynamic> _m(Object? v) => v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};
List<dynamic> _l(Object? v) => v is List ? v : const [];
String? _s(Object? v) => (v == null || v.toString().isEmpty) ? null : v.toString();
int _i(Object? v, [int fallback = 0]) => v is num ? v.toInt() : (int.tryParse('${v ?? ''}') ?? fallback);
int? _ni(Object? v) => v is num ? v.toInt() : null;
bool _b(Object? v, [bool fallback = false]) => v is bool ? v : fallback;
DateTime? _d(Object? v) => v == null ? null : DateTime.tryParse(v.toString());
List<String> _strs(Object? v) => [for (final x in _l(v)) x.toString()];

/* ------------------------------------ Quyền cổng khách ------------------------------------ */

/// `CONNECT_PORTAL_PERMISSIONS` của web (thứ tự cố định).
const List<String> connectPortalPermissions = ['chat', 'orders.view', 'documents.approve'];
const Map<String, String> connectPortalPermissionLabels = {
  'chat': 'Chỉ xem & chat',
  'orders.view': 'Xem đơn hàng / hóa đơn',
  'documents.approve': 'Phê duyệt chứng từ',
};

/// Như `normalizePortalPermissions` của web: bỏ giá trị lạ, luôn có `chat`; `documents.approve` kéo theo `orders.view`.
List<String> normalizePortalPermissions(Iterable<String> input) {
  final set = <String>{'chat', ...input.where(connectPortalPermissions.contains)};
  if (set.contains('documents.approve')) set.add('orders.view');
  return [for (final p in connectPortalPermissions) if (set.contains(p)) p];
}

/* ------------------------------------ Hằng số giao diện ------------------------------------ */

typedef ConnectExpiryOption = ({int hours, String label});

/// "Hết hạn" ở màn 5/20.
const List<ConnectExpiryOption> connectInviteExpiryOptions = [
  (hours: 24, label: '24 giờ'),
  (hours: 72, label: '3 ngày'),
  (hours: 168, label: '7 ngày'),
  (hours: 720, label: '30 ngày'),
];

/// "Số lượt" ở màn 20.
const List<int> connectInviteUsesOptions = [1, 5, 10, 20, 50, 100, 200, 500];

/// `CONNECT_INVITE_VIA_LABELS`.
const Map<String, String> connectInviteViaLabels = {
  'qr': 'Qua QR',
  'link': 'Qua link',
  'code': 'Qua mã mời',
  'staff_added': 'Được thêm',
  'added': 'Được thêm',
};

String connectViaLabel(String? via) => connectInviteViaLabels[via] ?? 'Qua link';

/// Lối vào gửi kèm `guest/start` / `identity/join`: `qr` khi link mở có `?v=qr`, `code` khi gõ mã; còn lại `link`.
String normalizeInviteVia(String? value) => value == 'qr' || value == 'code' ? value! : 'link';

const List<String> connectGroupEventTypes = ['birthday', 'meetup', 'party', 'travel', 'other'];
const Map<String, ({String icon, String label})> connectGroupEventTypeLabels = {
  'birthday': (icon: 'cake', label: 'Sinh nhật'),
  'meetup': (icon: 'handshake', label: 'Gặp mặt'),
  'party': (icon: 'utensils', label: 'Tiệc'),
  'travel': (icon: 'plane', label: 'Du lịch'),
  'other': (icon: 'calendar', label: 'Khác'),
};

typedef ConnectReminderPreset = ({String key, String label, List<int> minutes});
const List<ConnectReminderPreset> connectEventReminderPresets = [
  (key: '1d1h', label: 'trước 1 ngày & 1 giờ', minutes: [1440, 60]),
  (key: '1d', label: 'trước 1 ngày', minutes: [1440]),
  (key: '3d', label: 'trước 3 ngày', minutes: [4320]),
  (key: '1h', label: 'trước 1 giờ', minutes: [60]),
];

/// Mốc nhắc → nút chọn sẵn (không khớp mốc nào thì mốc đầu).
String connectReminderPresetOf(List<int> minutes) {
  for (final p in connectEventReminderPresets) {
    if (p.minutes.length == minutes.length && p.minutes.every(minutes.contains)) return p.key;
  }
  return connectEventReminderPresets.first.key;
}

const List<String> connectRsvps = ['yes', 'maybe', 'no'];
const Map<String, ({String icon, String label})> connectRsvpLabels = {
  'yes': (icon: 'thumbs-up', label: 'Tham gia'),
  'maybe': (icon: 'help-circle', label: 'Có thể'),
  'no': (icon: 'thumbs-down', label: 'Không'),
};

/// `systemEvent.type` của thẻ sự kiện / nhóm lưu trữ do đóng đơn.
const String connectGroupEventSystemEvent = 'group.event';
const String connectGroupArchivedSystemEvent = 'group.archived';

/// Tin hệ thống là thẻ sự kiện: trả mã sự kiện, không phải thì null.
String? connectGroupEventIdOf(Map<String, dynamic>? systemEvent) {
  if (systemEvent == null || systemEvent['type'] != connectGroupEventSystemEvent) return null;
  final id = systemEvent['eventId'];
  return id is String && id.isNotEmpty ? id : null;
}

/// [1440, 60] → "trước 1 ngày & 1 giờ" (như `eventReminderLabel` của web).
String? connectEventReminderLabel(List<int> minutes) {
  final list = minutes.where((m) => m > 0).toSet().toList()..sort((a, b) => b - a);
  if (list.isEmpty) return null;
  String one(int m) => m % 1440 == 0 ? '${m ~/ 1440} ngày' : m % 60 == 0 ? '${m ~/ 60} giờ' : '$m phút';
  return 'trước ${list.map(one).join(' & ')}';
}

/// Tên gọi ngắn (chữ cuối): "Nguyễn Hùng" → "Hùng" (mẫu "Do Hùng mời (14)").
String connectShortName(String name) {
  final parts = name.trim().split(RegExp(r'\s+'));
  return parts.isEmpty || parts.last.isEmpty ? name : parts.last;
}

String _two(int n) => n.toString().padLeft(2, '0');

/// "02/12" theo giờ máy.
String connectDayMonth(DateTime? at) => at == null ? '' : '${_two(at.toLocal().day)}/${_two(at.toLocal().month)}';

/// "02/12 14:30" theo giờ máy.
String connectDayMonthTime(DateTime? at) {
  if (at == null) return '';
  final t = at.toLocal();
  return '${_two(t.day)}/${_two(t.month)} ${_two(t.hour)}:${_two(t.minute)}';
}

/// Chữ viết tắt của tên cho ảnh đại diện chữ (2 ký tự).
String connectInitials(String name) {
  final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
  if (parts.isEmpty) return '?';
  if (parts.length == 1) return parts.first.characters2.toUpperCase();
  return '${parts.first.substring(0, 1)}${parts.last.substring(0, 1)}'.toUpperCase();
}

extension on String {
  String get characters2 => length <= 2 ? this : substring(0, 2);
}

/* ------------------------------------ Người mời ------------------------------------ */

class ConnectInviterRef {
  const ConnectInviterRef({required this.kind, this.id, required this.name});

  /// `staff` | `customer` | `company_link`.
  final String kind;
  final String? id;
  final String name;

  factory ConnectInviterRef.fromJson(Object? raw) {
    final j = _m(raw);
    return ConnectInviterRef(kind: _s(j['kind']) ?? 'customer', id: _s(j['id']), name: _s(j['name']) ?? 'Người dùng');
  }

  static ConnectInviterRef? maybe(Object? raw) => raw is Map ? ConnectInviterRef.fromJson(raw) : null;
}

/* ------------------------------------ Màn 5: mời đồng nghiệp ------------------------------------ */

class ColleagueInviteOptions {
  const ColleagueInviteOptions({
    required this.allowed,
    this.reason,
    this.companyName,
    this.tenantName = '',
    this.myPermissions = const ['chat'],
    this.expiryOptions = connectInviteExpiryOptions,
    this.defaultHours = 24,
    this.approvalDefault = true,
    this.approvalRequired = false,
    this.maxUses = 50,
  });

  final bool allowed;
  final String? reason;
  final String? companyName;
  final String tenantName;
  final List<String> myPermissions;
  final List<ConnectExpiryOption> expiryOptions;
  final int defaultHours;
  final bool approvalDefault;
  final bool approvalRequired;
  final int maxUses;

  factory ColleagueInviteOptions.fromJson(Object? raw) {
    final j = _m(raw);
    final options = [
      for (final o in _l(j['expiryOptions']))
        if (_ni(_m(o)['hours']) != null) (hours: _i(_m(o)['hours']), label: _s(_m(o)['label']) ?? '${_i(_m(o)['hours'])} giờ'),
    ];
    return ColleagueInviteOptions(
      allowed: _b(j['allowed']),
      reason: _s(j['reason']),
      companyName: _s(j['companyName']),
      tenantName: _s(j['tenantName']) ?? '',
      myPermissions: normalizePortalPermissions(_strs(j['myPermissions'])),
      expiryOptions: options.isEmpty ? connectInviteExpiryOptions : options,
      defaultHours: _i(j['defaultHours'], 24),
      approvalDefault: _b(j['approvalDefault'], true),
      approvalRequired: _b(j['approvalRequired']),
      maxUses: _i(j['maxUses'], 50),
    );
  }
}

class ColleagueInviteView {
  const ColleagueInviteView({
    required this.id,
    this.codeHint = '',
    this.shortCode,
    this.permissions = const ['chat'],
    this.requireApproval = false,
    this.expiresAt,
    this.maxUses,
    this.usedCount = 0,
    this.state = 'active',
    this.createdAt,
  });

  final String id;
  final String codeHint;
  final String? shortCode;
  final List<String> permissions;
  final bool requireApproval;
  final DateTime? expiresAt;
  final int? maxUses;
  final int usedCount;

  /// `active` | `expired` | `revoked` | `used_up`.
  final String state;
  final DateTime? createdAt;

  factory ColleagueInviteView.fromJson(Object? raw) {
    final j = _m(raw);
    return ColleagueInviteView(
      id: _s(j['id']) ?? '',
      codeHint: _s(j['codeHint']) ?? '',
      shortCode: _s(j['shortCode']),
      permissions: normalizePortalPermissions(_strs(j['permissions'])),
      requireApproval: _b(j['requireApproval']),
      expiresAt: _d(j['expiresAt']),
      maxUses: _ni(j['maxUses']),
      usedCount: _i(j['usedCount']),
      state: _s(j['state']) ?? 'active',
      createdAt: _d(j['createdAt']),
    );
  }
}

/// Mã GỐC chỉ trả đúng một lần lúc tạo. `path` = `/<mã-dn>/moi/<mã>`.
class CreateColleagueInviteResponse {
  const CreateColleagueInviteResponse({required this.invite, required this.code, required this.path, this.shareText = ''});
  final ColleagueInviteView invite;
  final String code;
  final String path;
  final String shareText;

  factory CreateColleagueInviteResponse.fromJson(Object? raw) {
    final j = _m(raw);
    return CreateColleagueInviteResponse(
      invite: ColleagueInviteView.fromJson(j['invite']),
      code: _s(j['code']) ?? '',
      path: _s(j['path']) ?? '',
      shareText: _s(j['shareText']) ?? '',
    );
  }
}

/// Yêu cầu vào kênh của đồng nghiệp (phía khách); phía nhân viên có thêm người phụ trách.
class ColleagueRequestView {
  const ColleagueRequestView({
    required this.id,
    required this.accountId,
    required this.displayName,
    required this.invitedBy,
    this.via = 'link',
    this.permissions = const ['chat'],
    this.status = 'pending',
    this.createdAt,
    this.decidedAt,
    this.inviterCustomerId,
    this.ownerUserId,
    this.ownerName,
  });

  final String id;
  final String accountId;
  final String displayName;
  final ConnectInviterRef invitedBy;
  final String via;
  final List<String> permissions;

  /// `pending` | `approved` | `rejected`.
  final String status;
  final DateTime? createdAt;
  final DateTime? decidedAt;

  /// Chỉ phía nhân viên (`StaffColleagueRequestView`).
  final String? inviterCustomerId;
  final String? ownerUserId;
  final String? ownerName;

  bool get pending => status == 'pending';

  factory ColleagueRequestView.fromJson(Object? raw) {
    final j = _m(raw);
    return ColleagueRequestView(
      id: _s(j['id']) ?? '',
      accountId: _s(j['accountId']) ?? '',
      displayName: _s(j['displayName']) ?? 'Người dùng',
      invitedBy: ConnectInviterRef.fromJson(j['invitedBy']),
      via: _s(j['via']) ?? 'link',
      permissions: normalizePortalPermissions(_strs(j['permissions'])),
      status: _s(j['status']) ?? 'pending',
      createdAt: _d(j['createdAt']),
      decidedAt: _d(j['decidedAt']),
      inviterCustomerId: _s(j['inviterCustomerId']),
      ownerUserId: _s(j['ownerUserId']),
      ownerName: _s(j['ownerName']),
    );
  }
}

class MyColleagueRequestStatus {
  const MyColleagueRequestStatus({this.pending = false, this.inviterName, this.requestedAt});
  final bool pending;
  final String? inviterName;
  final DateTime? requestedAt;

  factory MyColleagueRequestStatus.fromJson(Object? raw) {
    final j = _m(raw);
    return MyColleagueRequestStatus(pending: _b(j['pending']), inviterName: _s(j['inviterName']), requestedAt: _d(j['requestedAt']));
  }
}

class StaffInvitedCustomer {
  const StaffInvitedCustomer({required this.customerId, required this.displayName, this.via, this.joinedAt, this.pending = false});
  final String customerId;
  final String displayName;
  final String? via;
  final DateTime? joinedAt;
  final bool pending;
}

/// Lưu vết vào doanh nghiệp của một khách (nhân viên xem ở cột thông tin).
class StaffCustomerInviteTrace {
  const StaffCustomerInviteTrace({this.invitedBy, this.via, this.invitedAt, this.invited = const [], this.pendingRequests = const []});
  final ConnectInviterRef? invitedBy;
  final String? via;
  final DateTime? invitedAt;
  final List<StaffInvitedCustomer> invited;
  final List<ColleagueRequestView> pendingRequests;

  bool get isEmpty => invitedBy == null && invited.isEmpty && pendingRequests.isEmpty;

  factory StaffCustomerInviteTrace.fromJson(Object? raw) {
    final j = _m(raw);
    return StaffCustomerInviteTrace(
      invitedBy: ConnectInviterRef.maybe(j['invitedBy']),
      via: _s(j['via']),
      invitedAt: _d(j['invitedAt']),
      invited: [
        for (final x in _l(j['invited']))
          StaffInvitedCustomer(
            customerId: _s(_m(x)['customerId']) ?? '',
            displayName: _s(_m(x)['displayName']) ?? 'Khách',
            via: _s(_m(x)['via']),
            joinedAt: _d(_m(x)['joinedAt']),
            pending: _b(_m(x)['pending']),
          ),
      ],
      pendingRequests: [for (final r in _l(j['pendingRequests'])) ColleagueRequestView.fromJson(r)],
    );
  }
}

/* ------------------------------------ Danh bạ: đồng nghiệp ------------------------------------ */

class ConnectColleague {
  const ConnectColleague({required this.id, required this.displayName, this.relation = 'same_company', this.joinedAt});
  final String id;
  final String displayName;

  /// `same_company` | `invited_by_me` | `invited_me`.
  final String relation;
  final DateTime? joinedAt;

  static const Map<String, String> relationLabels = {'same_company': 'Cùng công ty', 'invited_by_me': 'Bạn mời', 'invited_me': 'Người mời bạn'};
  String get relationLabel => relationLabels[relation] ?? 'Cùng công ty';

  factory ConnectColleague.fromJson(Object? raw) {
    final j = _m(raw);
    return ConnectColleague(id: _s(j['id']) ?? '', displayName: _s(j['displayName']) ?? 'Người dùng', relation: _s(j['relation']) ?? 'same_company', joinedAt: _d(j['joinedAt']));
  }
}

class ConnectColleaguesResponse {
  const ConnectColleaguesResponse({this.companyName, this.items = const [], this.canInvite = false});
  final String? companyName;
  final List<ConnectColleague> items;
  final bool canInvite;

  factory ConnectColleaguesResponse.fromJson(Object? raw) {
    final j = _m(raw);
    return ConnectColleaguesResponse(companyName: _s(j['companyName']), items: [for (final c in _l(j['items'])) ConnectColleague.fromJson(c)], canInvite: _b(j['canInvite']));
  }
}

/* ------------------------------------ Màn 6: nhóm do khách tạo ------------------------------------ */

class ConnectNamedRef {
  const ConnectNamedRef({required this.id, required this.displayName});
  final String id;
  final String displayName;
}

/// Một nhân viên khách thấy được khi tạo nhóm (đợt 3, `ConnectDirectoryPerson`): tên, chức danh, phòng ban (không email, không số điện thoại).
class ConnectDirectoryPerson {
  const ConnectDirectoryPerson({required this.id, required this.displayName, this.jobTitle, this.unitName});
  final String id;
  final String displayName;
  final String? jobTitle;
  final String? unitName;

  static ConnectDirectoryPerson? tryParse(Object? raw) {
    final j = _m(raw);
    final id = _s(j['id']);
    if (id == null) return null;
    return ConnectDirectoryPerson(id: id, displayName: _s(j['displayName']) ?? 'Nhân viên', jobTitle: _s(j['jobTitle']), unitName: _s(j['unitName']));
  }
}

/// Một người phía doanh nghiệp chọn được ở "Nhóm mới" (`staffPeople` của web): đang trao đổi, người phụ trách, danh bạ; [sub] là dòng phụ.
class CustomerGroupPerson {
  const CustomerGroupPerson({required this.id, required this.displayName, this.sub, this.jobTitle, this.unitName});
  final String id;
  final String displayName;
  final String? sub;
  final String? jobTitle;
  final String? unitName;
}

/// GET `groups/new-options` (màn 6 + đợt 3). Máy chủ cũ không có [owner] / [directory] / [canAskOwner].
class CustomerGroupOptions {
  const CustomerGroupOptions({
    required this.allowed,
    this.reason,
    this.tenantName = '',
    this.companyName,
    this.staff = const [],
    this.colleagues = const [],
    this.maxMembers = 100,
    this.canInvite = false,
    this.owner,
    this.directory = const [],
    this.canAskOwner = false,
    this.askVia = 'owner',
  });
  final bool allowed;
  final String? reason;
  final String tenantName;
  final String? companyName;
  final List<ConnectNamedRef> staff;
  final List<ConnectColleague> colleagues;
  final int maxMembers;
  final bool canInvite;

  /// Người phụ trách của khách (công ty bật "Khách thấy người phụ trách"); null = không hiện.
  final ConnectDirectoryPerson? owner;

  /// Danh bạ công ty cho khách thấy (máy chủ đã bỏ người trùng [staff] / [owner]).
  final List<ConnectDirectoryPerson> directory;

  /// Có nút "Thêm người" (`askOwner`). Máy chủ mới: luôn có khi được tạo nhóm.
  final bool canAskOwner;

  /// Ai nhận yêu cầu "Thêm người": `owner` người phụ trách, `inbox` Hộp thư chung (chưa có / công ty ẩn người phụ trách). Máy chủ cũ: `owner`.
  final String askVia;

  /// Người phía doanh nghiệp chọn được, không trùng: đang trao đổi, người phụ trách ("Người phụ trách"), danh bạ ("chức danh · phòng ban").
  List<CustomerGroupPerson> get people {
    final out = <String, CustomerGroupPerson>{};
    for (final s in staff) {
      out[s.id] = CustomerGroupPerson(id: s.id, displayName: s.displayName);
    }
    final o = owner;
    if (o != null) out[o.id] = CustomerGroupPerson(id: o.id, displayName: o.displayName, sub: 'Người phụ trách', jobTitle: o.jobTitle, unitName: o.unitName);
    for (final p in directory) {
      final sub = [p.jobTitle, p.unitName].whereType<String>().where((x) => x.trim().isNotEmpty).join(' · ');
      out.putIfAbsent(p.id, () => CustomerGroupPerson(id: p.id, displayName: p.displayName, sub: sub.isEmpty ? null : sub, jobTitle: p.jobTitle, unitName: p.unitName));
    }
    return out.values.toList();
  }

  /// Chọn sẵn: người đang trao đổi và người phụ trách (như web).
  Set<String> get preselected => {for (final s in staff) s.id, ?owner?.id};

  factory CustomerGroupOptions.fromJson(Object? raw) {
    final j = _m(raw);
    return CustomerGroupOptions(
      allowed: _b(j['allowed']),
      reason: _s(j['reason']),
      tenantName: _s(j['tenantName']) ?? '',
      companyName: _s(j['companyName']),
      staff: [
        for (final s in _l(j['staff']))
          if (_s(_m(s)['id']) != null) ConnectNamedRef(id: _s(_m(s)['id'])!, displayName: _s(_m(s)['displayName']) ?? 'Nhân viên'),
      ],
      colleagues: [for (final c in _l(j['colleagues'])) ConnectColleague.fromJson(c)],
      maxMembers: _i(j['maxMembers'], 100),
      canInvite: _b(j['canInvite']),
      owner: ConnectDirectoryPerson.tryParse(j['owner']),
      directory: [for (final p in _l(j['directory'])) ?ConnectDirectoryPerson.tryParse(p)],
      canAskOwner: _b(j['canAskOwner']),
      askVia: _s(j['askVia']) == 'inbox' ? 'inbox' : 'owner',
    );
  }
}

/// POST `groups` (khách). [askOwner]: "Nhờ (DN) thêm người" (thêm người phụ trách và báo người đó thêm người phù hợp).
class CreateCustomerGroupBody {
  const CreateCustomerGroupBody({required this.title, this.crmOrderId, this.staffIds = const [], this.colleagueIds = const [], this.hideHistoryForNew = false, this.archiveOnOrderClose = false, this.askOwner = false});
  final String title;
  final String? crmOrderId;
  final List<String> staffIds;
  final List<String> colleagueIds;
  final bool hideHistoryForNew;
  final bool archiveOnOrderClose;
  final bool askOwner;

  Map<String, Object?> toJson() => {
    'title': title,
    'crmOrderId': crmOrderId,
    'staffIds': staffIds,
    'colleagueIds': colleagueIds,
    'hideHistoryForNew': hideHistoryForNew,
    'archiveOnOrderClose': crmOrderId != null && archiveOnOrderClose,
    if (askOwner) 'askOwner': true,
  };
}

/* ------------------------------------ Nhóm: thông tin thêm, link, cây ------------------------------------ */

class ConnectGroupMeta {
  const ConnectGroupMeta({
    this.hideHistoryForNew = false,
    this.archiveOnOrderClose = false,
    this.archivedAt,
    this.linkedOrderId,
    this.linkedOrderCode,
    this.founder,
    this.membersInvite = false,
    this.canInvite = false,
    this.canManage = false,
  });
  final bool hideHistoryForNew;
  final bool archiveOnOrderClose;
  final DateTime? archivedAt;
  final String? linkedOrderId;
  final String? linkedOrderCode;
  final ConnectInviterRef? founder;
  final bool membersInvite;
  final bool canInvite;
  final bool canManage;

  bool get hasLinkedOrder => linkedOrderId != null;

  factory ConnectGroupMeta.fromJson(Object? raw) {
    final j = _m(raw);
    final order = j['linkedOrder'] is Map ? _m(j['linkedOrder']) : null;
    return ConnectGroupMeta(
      hideHistoryForNew: _b(j['hideHistoryForNew']),
      archiveOnOrderClose: _b(j['archiveOnOrderClose']),
      archivedAt: _d(j['archivedAt']),
      linkedOrderId: _s(order?['id']),
      linkedOrderCode: _s(order?['code']),
      founder: ConnectInviterRef.maybe(j['founder']),
      membersInvite: _b(j['membersInvite']),
      canInvite: _b(j['canInvite']),
      canManage: _b(j['canManage']),
    );
  }
}

class GroupInviteLinkView {
  const GroupInviteLinkView({
    required this.id,
    this.codeHint = '',
    this.shortCode,
    required this.createdBy,
    this.expiresAt,
    this.maxUses,
    this.usedCount = 0,
    this.requireApproval = false,
    this.state = 'active',
    this.createdAt,
  });
  final String id;
  final String codeHint;
  final String? shortCode;
  final ConnectInviterRef createdBy;
  final DateTime? expiresAt;
  final int? maxUses;
  final int usedCount;
  final bool requireApproval;
  final String state;
  final DateTime? createdAt;

  bool get active => state == 'active';

  factory GroupInviteLinkView.fromJson(Object? raw) {
    final j = _m(raw);
    return GroupInviteLinkView(
      id: _s(j['id']) ?? '',
      codeHint: _s(j['codeHint']) ?? '',
      shortCode: _s(j['shortCode']),
      createdBy: ConnectInviterRef.fromJson(j['createdBy']),
      expiresAt: _d(j['expiresAt']),
      maxUses: _ni(j['maxUses']),
      usedCount: _i(j['usedCount']),
      requireApproval: _b(j['requireApproval']),
      state: _s(j['state']) ?? 'active',
      createdAt: _d(j['createdAt']),
    );
  }
}

class CreateGroupInviteLinkResponse {
  const CreateGroupInviteLinkResponse({required this.link, required this.code, required this.path, this.shareText = ''});
  final GroupInviteLinkView link;
  final String code;

  /// `/<mã-dn>/nhom/<mã>`; QR dùng `path + '?v=qr'`.
  final String path;
  final String shareText;

  factory CreateGroupInviteLinkResponse.fromJson(Object? raw) {
    final j = _m(raw);
    return CreateGroupInviteLinkResponse(link: GroupInviteLinkView.fromJson(j['link']), code: _s(j['code']) ?? '', path: _s(j['path']) ?? '', shareText: _s(j['shareText']) ?? '');
  }
}

class ConnectTreeMember {
  const ConnectTreeMember({
    required this.id,
    this.type = 'customer',
    required this.displayName,
    this.role = 'member',
    this.founder = false,
    this.invitedBy,
    this.via,
    this.joinedAt,
    this.invitedCount = 0,
  });
  final String id;

  /// `staff` | `customer`.
  final String type;
  final String displayName;

  /// `owner` ("Admin") | `deputy` ("Quản trị") | `member`.
  final String role;
  final bool founder;
  final ConnectInviterRef? invitedBy;
  final String? via;
  final DateTime? joinedAt;
  final int invitedCount;

  bool get isStaff => type == 'staff';

  factory ConnectTreeMember.fromJson(Object? raw) {
    final j = _m(raw);
    return ConnectTreeMember(
      id: _s(j['id']) ?? '',
      type: _s(j['type']) ?? 'customer',
      displayName: _s(j['displayName']) ?? 'Người dùng',
      role: _s(j['role']) ?? 'member',
      founder: _b(j['founder']),
      invitedBy: ConnectInviterRef.maybe(j['invitedBy']),
      via: _s(j['via']),
      joinedAt: _d(j['joinedAt']),
      invitedCount: _i(j['invitedCount']),
    );
  }

  /// Nhãn vai trò như mẫu: "Admin · Người sáng lập", "Quản trị".
  String? get roleTag => founder
      ? (role == 'owner' ? 'Admin · Người sáng lập' : 'Người sáng lập')
      : role == 'owner'
      ? 'Admin'
      : role == 'deputy'
      ? 'Quản trị'
      : null;

  /// Dòng phụ như mẫu: "Qua QR · 02/12 · mời thêm 6 người", "Qua link của Tuấn".
  String line(String? founderId) {
    final parts = <String>[];
    final v = via;
    if (v != null) {
      final by = invitedBy;
      final ofWhom = by != null && by.id != founderId && by.kind != 'company_link' && (v == 'link' || v == 'qr') ? ' của ${connectShortName(by.name)}' : '';
      parts.add('${connectViaLabel(v)}$ofWhom');
    }
    if (joinedAt != null) parts.add(connectDayMonth(joinedAt));
    if (invitedCount > 0) parts.add('mời thêm $invitedCount người');
    return parts.join(' · ');
  }
}

class ConnectTreePending {
  const ConnectTreePending({required this.customerId, required this.displayName, this.invitedBy, this.via, this.requestedAt});
  final String customerId;
  final String displayName;
  final ConnectInviterRef? invitedBy;
  final String? via;
  final DateTime? requestedAt;

  factory ConnectTreePending.fromJson(Object? raw) {
    final j = _m(raw);
    return ConnectTreePending(
      customerId: _s(j['customerId']) ?? '',
      displayName: _s(j['displayName']) ?? 'Người dùng',
      invitedBy: ConnectInviterRef.maybe(j['invitedBy']),
      via: _s(j['via']),
      requestedAt: _d(j['requestedAt']),
    );
  }
}

class ConnectTreeGroup {
  const ConnectTreeGroup({required this.inviter, required this.members});
  final ConnectInviterRef inviter;
  final List<ConnectTreeMember> members;

  /// "Do Hùng mời (14)" / "Qua QR công ty (3)".
  String get title => '${inviter.kind == 'company_link' ? 'Qua QR công ty' : 'Do ${connectShortName(inviter.name)} mời'} (${members.length})';
}

class ConnectMemberTree {
  const ConnectMemberTree({this.total = 0, this.founder, this.groups = const [], this.others = const [], this.pending = const [], this.canManage = false});
  final int total;
  final ConnectTreeMember? founder;
  final List<ConnectTreeGroup> groups;
  final List<ConnectTreeMember> others;
  final List<ConnectTreePending> pending;
  final bool canManage;

  factory ConnectMemberTree.fromJson(Object? raw) {
    final j = _m(raw);
    return ConnectMemberTree(
      total: _i(j['total']),
      founder: j['founder'] is Map ? ConnectTreeMember.fromJson(j['founder']) : null,
      groups: [
        for (final g in _l(j['groups']))
          ConnectTreeGroup(inviter: ConnectInviterRef.fromJson(_m(g)['inviter']), members: [for (final m in _l(_m(g)['members'])) ConnectTreeMember.fromJson(m)]),
      ],
      others: [for (final m in _l(j['others'])) ConnectTreeMember.fromJson(m)],
      pending: [for (final p in _l(j['pending'])) ConnectTreePending.fromJson(p)],
      canManage: _b(j['canManage']),
    );
  }
}

class ReportGroupMemberResponse {
  const ReportGroupMemberResponse({required this.reportId, this.inviterChain = const []});
  final String reportId;
  final List<ConnectInviterRef> inviterChain;

  factory ReportGroupMemberResponse.fromJson(Object? raw) {
    final j = _m(raw);
    return ReportGroupMemberResponse(reportId: _s(j['reportId']) ?? '', inviterChain: [for (final c in _l(j['inviterChain'])) ConnectInviterRef.fromJson(c)]);
  }
}

class ConnectMemberReportView {
  const ConnectMemberReportView({required this.id, required this.reported, required this.reporter, this.reason = '', this.inviterChain = const [], this.createdAt});
  final String id;
  final ConnectInviterRef reported;
  final ConnectInviterRef reporter;
  final String reason;
  final List<ConnectInviterRef> inviterChain;
  final DateTime? createdAt;

  factory ConnectMemberReportView.fromJson(Object? raw) {
    final j = _m(raw);
    return ConnectMemberReportView(
      id: _s(j['id']) ?? '',
      reported: ConnectInviterRef.fromJson(j['reported']),
      reporter: ConnectInviterRef.fromJson(j['reporter']),
      reason: _s(j['reason']) ?? '',
      inviterChain: [for (final c in _l(j['inviterChain'])) ConnectInviterRef.fromJson(c)],
      createdAt: _d(j['createdAt']),
    );
  }
}

/// Màn 21: người được mời xem lời mời nhóm (công khai). Không lộ danh sách thành viên.
class ConnectGroupInvitePreview {
  const ConnectGroupInvitePreview({
    required this.tenantCode,
    this.tenantName = '',
    required this.groupTitle,
    this.memberCount = 0,
    this.hasAvatar = false,
    this.inviterName,
    this.inviterRoleLabel,
    this.code = '',
    this.requireApproval = false,
  });
  final String tenantCode;
  final String tenantName;
  final String groupTitle;
  final int memberCount;
  final bool hasAvatar;
  final String? inviterName;
  final String? inviterRoleLabel;
  final String code;
  final bool requireApproval;

  factory ConnectGroupInvitePreview.fromJson(Object? raw) {
    final j = _m(raw);
    return ConnectGroupInvitePreview(
      tenantCode: _s(j['tenantCode']) ?? '',
      tenantName: _s(j['tenantName']) ?? '',
      groupTitle: _s(j['groupTitle']) ?? 'Nhóm',
      memberCount: _i(j['memberCount']),
      hasAvatar: _b(j['hasAvatar']),
      inviterName: _s(j['inviterName']),
      inviterRoleLabel: _s(j['inviterRoleLabel']),
      code: _s(j['code']) ?? '',
      requireApproval: _b(j['requireApproval']),
    );
  }
}

/* ------------------------------------ Màn 22–23: sự kiện ------------------------------------ */

/// POST/PATCH `.../events[/:eventId]`. `date` = `YYYY-MM-DD` (giờ Việt Nam); `timeLabel` tự do ("Buổi sáng – 08:30").
class SaveGroupEventBody {
  const SaveGroupEventBody({
    this.type = 'birthday',
    required this.title,
    required this.date,
    this.timeLabel,
    this.place,
    this.repeatYearly = false,
    this.rsvpEnabled = true,
    this.reminderMinutes = const [],
    this.contributionEnabled = false,
    this.contributionNote,
  });
  final String type;
  final String title;
  final String date;
  final String? timeLabel;
  final String? place;
  final bool repeatYearly;
  final bool rsvpEnabled;
  final List<int> reminderMinutes;
  final bool contributionEnabled;
  final String? contributionNote;

  Map<String, Object?> toJson() => {
    'type': type,
    'title': title,
    'date': date,
    'timeLabel': timeLabel,
    'place': place,
    'repeatYearly': repeatYearly,
    'rsvpEnabled': rsvpEnabled,
    'reminderMinutes': reminderMinutes,
    'contributionEnabled': contributionEnabled,
    if (contributionNote != null) 'contributionNote': contributionNote,
  };
}

class ConnectGroupEventView {
  const ConnectGroupEventView({
    required this.id,
    this.conversationId = '',
    this.type = 'other',
    this.icon = 'calendar',
    required this.title,
    required this.date,
    this.timeLabel,
    this.startsAt,
    this.nextAt,
    this.place,
    this.repeatYearly = false,
    this.rsvpEnabled = true,
    this.reminderMinutes = const [],
    this.reminderLabel,
    this.contributionEnabled = false,
    this.contributionNote,
    this.rsvpYes = 0,
    this.rsvpMaybe = 0,
    this.rsvpNo = 0,
    this.myRsvp,
    this.contributionCount = 0,
    this.contributionTotal = 0,
    this.myContribution = false,
    required this.createdBy,
    this.createdAt,
    this.cancelledAt,
    this.canEdit = false,
  });

  final String id;
  final String conversationId;
  final String type;
  final String icon;
  final String title;

  /// `YYYY-MM-DD` của lần đầu.
  final String date;
  final String? timeLabel;
  final DateTime? startsAt;

  /// Lần diễn ra kế tiếp (lặp hàng năm); null khi đã qua và không lặp.
  final DateTime? nextAt;
  final String? place;
  final bool repeatYearly;
  final bool rsvpEnabled;
  final List<int> reminderMinutes;
  final String? reminderLabel;
  final bool contributionEnabled;
  final String? contributionNote;
  final int rsvpYes;
  final int rsvpMaybe;
  final int rsvpNo;

  /// `yes` | `maybe` | `no` | null.
  final String? myRsvp;
  final int contributionCount;
  final int contributionTotal;
  final bool myContribution;
  final ConnectInviterRef createdBy;
  final DateTime? createdAt;
  final DateTime? cancelledAt;
  final bool canEdit;

  bool get isBirthday => type == 'birthday';
  bool get isCancelled => cancelledAt != null;

  int rsvpCount(String r) => switch (r) {
    'yes' => rsvpYes,
    'maybe' => rsvpMaybe,
    _ => rsvpNo,
  };

  /// Ngày của lần kế tiếp theo giờ Việt Nam (UTC+7), `YYYY-MM-DD`.
  String get nextDay {
    final n = nextAt;
    if (n == null) return date;
    final vn = n.toUtc().add(const Duration(hours: 7));
    return '${vn.year.toString().padLeft(4, '0')}-${_two(vn.month)}-${_two(vn.day)}';
  }

  /// "24/02" của ngày `YYYY-MM-DD` (không lệch múi giờ).
  static String dayOf(String ymd) => ymd.length >= 10 ? '${ymd.substring(8, 10)}/${ymd.substring(5, 7)}' : ymd;

  factory ConnectGroupEventView.fromJson(Object? raw) {
    final j = _m(raw);
    final rsvp = _m(j['rsvp']);
    final contribution = _m(j['contribution']);
    final type = _s(j['type']) ?? 'other';
    final reminders = [for (final m in _l(j['reminderMinutes'])) if (m is num) m.toInt()];
    return ConnectGroupEventView(
      id: _s(j['id']) ?? '',
      conversationId: _s(j['conversationId']) ?? '',
      type: type,
      icon: _s(j['icon']) ?? connectGroupEventTypeLabels[type]?.icon ?? 'calendar',
      title: _s(j['title']) ?? 'Sự kiện',
      date: _s(j['date']) ?? '',
      timeLabel: _s(j['timeLabel']),
      startsAt: _d(j['startsAt']),
      nextAt: _d(j['nextAt']),
      place: _s(j['place']),
      repeatYearly: _b(j['repeatYearly']),
      rsvpEnabled: _b(j['rsvpEnabled'], true),
      reminderMinutes: reminders,
      reminderLabel: _s(j['reminderLabel']) ?? connectEventReminderLabel(reminders),
      contributionEnabled: _b(j['contributionEnabled']),
      contributionNote: _s(j['contributionNote']),
      rsvpYes: _i(rsvp['yes']),
      rsvpMaybe: _i(rsvp['maybe']),
      rsvpNo: _i(rsvp['no']),
      myRsvp: _s(rsvp['mine']),
      contributionCount: _i(contribution['count']),
      contributionTotal: _i(contribution['total']),
      myContribution: _b(contribution['mine']),
      createdBy: ConnectInviterRef.fromJson(j['createdBy']),
      createdAt: _d(j['createdAt']),
      cancelledAt: _d(j['cancelledAt']),
      canEdit: _b(j['canEdit']),
    );
  }
}

/* ------------------------------------ Cấu hình theo công ty ------------------------------------ */

/// Cấu hình phần mời/nhóm/sự kiện (Cài đặt Khách hàng, chỉ quản trị). Giữ nguyên JSON để PUT từng khoá.
class ConnectInviteGroupSettings {
  const ConnectInviteGroupSettings(this.values);
  final Map<String, Object?> values;

  static const Map<String, Object> defaults = {
    'customerColleagueInvite': true,
    'customerCreateGroups': true,
    'colleagueInviteDefaultHours': 24,
    'colleagueInviteMaxHours': 720,
    'colleagueInviteMaxUses': 50,
    'colleagueApprovalDefault': true,
    'colleagueApprovalRequired': false,
    'groupLinkDefaultHours': 168,
    'groupLinkDefaultUses': 50,
    'groupLinkMaxUses': 500,
    'customerGroupMaxMembers': 100,
    'groupEvents': true,
  };

  bool flag(String key) => values[key] is bool ? values[key] as bool : (defaults[key] as bool? ?? false);
  int number(String key) => values[key] is num ? (values[key] as num).toInt() : (defaults[key] as int? ?? 0);

  factory ConnectInviteGroupSettings.fromJson(Object? raw) => ConnectInviteGroupSettings({...defaults, ..._m(raw)});
}
