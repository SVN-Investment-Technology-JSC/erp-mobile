import '../../domain/connect_models.dart';
import '../api/connect_http.dart';
import 'mock_connect_backend.dart';

/// Máy chủ GIẢ phần W3 (mời đồng nghiệp, nhóm do khách tạo, link nhóm, cây người mời, sự kiện) trong bộ nhớ, trả đúng JSON của máy chủ thật
/// (`connect-invite-groups.controller.ts`) cho cùng đường dẫn tương đối. Dùng khi chạy giả lập (`connectUseMock`) và trong test: đi qua đúng bộ phân tích JSON thật.
/// Một máy chủ cho mỗi [MockConnectBackend]; nhóm do khách tạo được ghi vào hội thoại của máy giả chính nên hiện ngay trong danh sách.
class MockConnectW3Server {
  MockConnectW3Server._(this.backend);

  static final Expando<MockConnectW3Server> _servers = Expando<MockConnectW3Server>();
  static MockConnectW3Server of(MockConnectBackend backend) => _servers[backend] ??= MockConnectW3Server._(backend);

  final MockConnectBackend backend;

  /// Mọi lời gọi đã nhận (method + path + thân) để test kiểm.
  final List<({String method, String path, Object? data, Map<String, dynamic>? query, bool staff})> calls = [];

  String get customerSelfId => backend.tenant(backend.activeTenant()).meId;
  String get customerName => backend.tenant(backend.activeTenant()).meName;

  // ---- dữ liệu
  final List<Map<String, Object?>> colleagueInvites = [];
  final List<Map<String, Object?>> colleagueRequests = [
    {
      'id': 'creq-1',
      'accountId': 'acc-nam',
      'displayName': 'Hoàng Nam',
      'invitedBy': {'kind': 'customer', 'id': 'me', 'name': 'Anh Hùng'},
      'via': 'qr',
      'permissions': ['chat'],
      'status': 'pending',
      'createdAt': DateTime.utc(2026, 12, 2).toIso8601String(),
      'decidedAt': null,
    },
  ];
  bool myPending = false;
  Map<String, Object?> settings = {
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
  final Map<String, Map<String, Object?>> metas = {};
  final Map<String, List<Map<String, Object?>>> links = {};
  final Map<String, List<Map<String, Object?>>> events = {};
  final Map<String, List<Map<String, Object?>>> reports = {};
  final Set<String> removed = {};
  final Set<String> decidedJoins = {};
  int _seq = 0;
  String _id(String p) => '$p-w3-${++_seq}';

  /// Hàm gọi cùng hình dạng [ConnectW3Call] của một phía.
  Future<dynamic> Function(String method, String path, {Object? data, Map<String, dynamic>? query}) caller({required bool staff}) =>
      (method, path, {data, query}) async => handle(method, path, data: data, query: query, staff: staff);

  dynamic handle(String method, String path, {Object? data, Map<String, dynamic>? query, required bool staff}) {
    calls.add((method: method, path: path, data: data, query: query, staff: staff));
    final body = asMap(data);
    final seg = path.split('?').first.split('/').where((s) => s.isNotEmpty).map(Uri.decodeComponent).toList();
    String me() => staff ? MockConnectBackend.staffId : customerSelfId;
    String meName() => staff ? 'Nguyễn Văn An' : customerName;
    final now = DateTime.now().toUtc();

    // ---- phía khách
    if (!staff && seg.first == 'colleague-invites') {
      if (seg.length == 2 && seg[1] == 'options') {
        return {
          'allowed': settings['customerColleagueInvite'] == true,
          'reason': settings['customerColleagueInvite'] == true ? null : 'Doanh nghiệp chưa cho khách mời đồng nghiệp.',
          'companyName': 'Minh Phát',
          'tenantName': backend.tenant(backend.activeTenant()).info.name,
          'myPermissions': ['chat', 'orders.view'],
          'expiryOptions': [
            {'hours': 24, 'label': '24 giờ'},
            {'hours': 72, 'label': '3 ngày'},
            {'hours': 168, 'label': '7 ngày'},
            {'hours': 720, 'label': '30 ngày'},
          ],
          'defaultHours': settings['colleagueInviteDefaultHours'],
          'approvalDefault': settings['colleagueApprovalDefault'],
          'approvalRequired': settings['colleagueApprovalRequired'],
          'maxUses': settings['colleagueInviteMaxUses'],
        };
      }
      if (method == 'GET') return colleagueInvites;
      if (method == 'DELETE') {
        for (final i in colleagueInvites) {
          if (i['id'] == seg[1]) i['state'] = 'revoked';
        }
        return null;
      }
      final perms = [for (final p in asList(body['permissions'])) p.toString()];
      if (perms.contains('documents.approve')) throw const ConnectApiException(status: 403, message: 'Bạn chỉ cấp được quyền mình đang có.');
      final code = 'MP${++_seq}XQ2LM';
      final invite = {
        'id': _id('cinv'),
        'codeHint': code.substring(code.length - 4),
        'shortCode': '9XQ2-LM',
        'permissions': perms,
        'requireApproval': body['requireApproval'] ?? true,
        'expiresAt': now.add(Duration(hours: (body['expiresInHours'] as num?)?.toInt() ?? 24)).toIso8601String(),
        'maxUses': body['maxUses'] ?? settings['colleagueInviteMaxUses'],
        'usedCount': 0,
        'state': 'active',
        'createdAt': now.toIso8601String(),
      };
      colleagueInvites.add(invite);
      return {'invite': invite, 'code': code, 'path': '/${backend.activeTenant()}/moi/$code', 'shareText': '${meName()} mời bạn vào kênh trao đổi với doanh nghiệp.'};
    }
    if (seg.first == 'colleague-requests') {
      if (seg.length == 2 && seg[1] == 'mine') return {'pending': myPending, 'inviterName': myPending ? 'Anh Hùng' : null, 'requestedAt': myPending ? now.toIso8601String() : null};
      if (seg.length == 3) {
        final r = colleagueRequests.firstWhere((x) => x['id'] == seg[1], orElse: () => throw const ConnectApiException(status: 404, message: 'Không tìm thấy.'));
        r['status'] = seg[2] == 'approve' ? 'approved' : 'rejected';
        r['decidedAt'] = now.toIso8601String();
        return r;
      }
      final customerId = query?['customerId']?.toString();
      return [
        for (final r in colleagueRequests)
          if (customerId == null || customerId == r['inviterCustomerId'] || customerId.isNotEmpty) {...r, if (staff) 'ownerName': 'Nguyễn Văn An'},
      ];
    }
    if (!staff && seg.first == 'colleagues') {
      return {
        'companyName': 'Minh Phát',
        'canInvite': settings['customerColleagueInvite'] == true,
        'items': [
          {'id': 'acc-tuan', 'displayName': 'Phạm Tuấn', 'relation': 'same_company', 'joinedAt': DateTime.utc(2026, 12, 2).toIso8601String()},
          {'id': 'acc-mai', 'displayName': 'Vũ Mai', 'relation': 'invited_by_me', 'joinedAt': DateTime.utc(2026, 12, 5).toIso8601String()},
        ],
      };
    }
    if (!staff && seg.first == 'groups') {
      if (seg.length == 2 && seg[1] == 'new-options') {
        final t = backend.tenant(backend.activeTenant());
        return {
          'allowed': settings['customerCreateGroups'] == true,
          'reason': settings['customerCreateGroups'] == true ? null : 'Doanh nghiệp chưa cho khách tạo nhóm.',
          'tenantName': t.info.name,
          'companyName': 'Minh Phát',
          'staff': [
            {'id': MockConnectBackend.staffId, 'displayName': 'Chị Lan – Sales'},
            {'id': 'staff-2', 'displayName': 'Anh Tuấn – Kế toán'},
          ],
          'colleagues': [
            {'id': 'acc-tuan', 'displayName': 'Phạm Tuấn', 'relation': 'same_company', 'joinedAt': null},
          ],
          'maxMembers': settings['customerGroupMaxMembers'],
          'canInvite': settings['customerColleagueInvite'] == true,
        };
      }
      final title = (body['title'] ?? '').toString().trim();
      if (title.isEmpty) throw const ConnectApiException(status: 400, message: 'Nhập tên nhóm.');
      final t = backend.tenant(backend.activeTenant());
      final id = backend.nextId('conv');
      final people = <ConnectParticipant>[
        ConnectParticipant(id: t.meId, displayName: t.meName, role: ConnectRole.owner),
        for (final s in asList(body['staffIds'])) ConnectParticipant(id: s.toString(), displayName: s == MockConnectBackend.staffId ? 'Chị Lan – Sales' : 'Anh Tuấn – Kế toán', isStaff: true),
        for (final c in asList(body['colleagueIds'])) ConnectParticipant(id: c.toString(), displayName: c == 'acc-tuan' ? 'Phạm Tuấn' : c.toString()),
      ];
      t.conversations[id] = ConnectConversation(id: id, kind: ConnectConversationKind.group, title: title, participants: people, myRole: ConnectRole.owner);
      t.messages[id] = [];
      metas[id] = {
        'hideHistoryForNew': body['hideHistoryForNew'] == true,
        'archiveOnOrderClose': body['archiveOnOrderClose'] == true,
        'linkedOrder': body['crmOrderId'] == null ? null : {'id': body['crmOrderId'], 'code': 'SO-1042'},
      };
      return {
        'id': id,
        'kind': 'group',
        'title': title,
        'myRole': 'owner',
        'people': [
          for (final p in people) {'id': p.id, 'displayName': p.displayName, 'type': p.isStaff ? 'staff' : 'customer'},
        ],
      };
    }
    if (!staff && seg.first == 'invite-preview') {
      final code = query?['invitation']?.toString() ?? '';
      if (code.isEmpty || code == 'expired') throw const ConnectApiException(status: 404, message: 'Lời mời không còn hiệu lực.');
      return {
        'tenantCode': seg.length > 1 ? seg[1] : '',
        'tenantName': 'SAVINA',
        'groupTitle': 'Lớp 12A – K2005',
        'memberCount': 32,
        'hasAvatar': false,
        'inviterName': 'Nguyễn Hùng',
        'inviterRoleLabel': 'Quản trị viên nhóm',
        'code': 'L12A-5Q9X',
        'requireApproval': true,
      };
    }

    // ---- phía nhân viên
    if (staff && seg.first == 'invite-group-settings') {
      if (method == 'PUT') settings = {...settings, ...body};
      return settings;
    }
    if (staff && seg.first == 'customers' && seg.length == 3 && seg[2] == 'invite-trace') {
      return {
        'invitedBy': {'kind': 'customer', 'id': 'acc-hung', 'name': 'Nguyễn Hùng'},
        'via': 'qr',
        'invitedAt': DateTime.utc(2026, 12, 2).toIso8601String(),
        'invited': [
          {'customerId': 'acc-mai', 'displayName': 'Vũ Mai', 'via': 'link', 'joinedAt': DateTime.utc(2026, 12, 5).toIso8601String(), 'pending': false},
        ],
        'pendingRequests': [
          for (final r in colleagueRequests)
            if (r['status'] == 'pending') {...r, 'ownerName': 'Nguyễn Văn An'},
        ],
      };
    }

    // ---- nhóm (hai phía): chat/conversations/:id/...
    if (seg.length >= 4 && seg[0] == 'chat' && seg[1] == 'conversations') {
      final conv = seg[2];
      final rest = seg.sublist(3);
      Map<String, Object?> metaOf() {
        final m = metas.putIfAbsent(conv, () => {});
        return {
          'hideHistoryForNew': m['hideHistoryForNew'] ?? false,
          'archiveOnOrderClose': m['archiveOnOrderClose'] ?? false,
          'archivedAt': m['archivedAt'],
          'linkedOrder': m['linkedOrder'],
          'founder': {'kind': 'customer', 'id': 'acc-hung', 'name': 'Nguyễn Hùng'},
          'membersInvite': m['membersInvite'] ?? false,
          'canInvite': m['archivedAt'] == null,
          'canManage': true,
        };
      }

      switch (rest.first) {
        case 'group-meta':
          if (method == 'PATCH') metas.putIfAbsent(conv, () => {}).addAll(body);
          return metaOf();
        case 'invite-links':
          final list = links.putIfAbsent(conv, () => []);
          if (method == 'GET') return list;
          if (method == 'DELETE') {
            for (final l in list) {
              if (l['id'] == rest[1]) l['state'] = 'revoked';
            }
            return null;
          }
          if (body['replaceMine'] == true) {
            for (final l in list) {
              if (asMap(l['createdBy'])['id'] == me()) l['state'] = 'revoked';
            }
          }
          final code = 'L12A${++_seq}Q9X';
          final link = {
            'id': _id('glink'),
            'codeHint': code.substring(code.length - 4),
            'shortCode': 'L12A-5Q9X',
            'createdBy': {'kind': staff ? 'staff' : 'customer', 'id': me(), 'name': meName()},
            'expiresAt': now.add(Duration(hours: (body['expiresInHours'] as num?)?.toInt() ?? 168)).toIso8601String(),
            'maxUses': body['maxUses'] ?? 50,
            'usedCount': 0,
            'requireApproval': body['requireApproval'] ?? true,
            'state': 'active',
            'createdAt': now.toIso8601String(),
          };
          list.add(link);
          return {'link': link, 'code': code, 'path': '/${staff ? MockConnectBackend.staffTenant : backend.activeTenant()}/nhom/$code', 'shareText': '${meName()} mời bạn vào nhóm.'};
        case 'member-tree':
          return _tree(me(), staff: staff);
        case 'join-requests':
          decidedJoins.add(rest[1]);
          return null;
        case 'members':
          if (rest.length >= 2 && rest[1] == 'remove') {
            final id = body['memberId'].toString();
            final ids = [id, if (body['includeBranch'] == true && id == 'acc-tuan') 'acc-mai'];
            removed.addAll(ids);
            return {
              'removed': [
                for (final x in ids) {'type': 'customer', 'id': x},
              ],
            };
          }
          final target = rest[1];
          reports.putIfAbsent(conv, () => []).add({
            'id': _id('rep'),
            'reported': {'kind': body['memberType'] ?? 'customer', 'id': target, 'name': target == 'acc-mai' ? 'Vũ Mai' : target},
            'reporter': {'kind': staff ? 'staff' : 'customer', 'id': me(), 'name': meName()},
            'reason': body['reason'] ?? '',
            'inviterChain': [
              {'kind': 'customer', 'id': 'acc-tuan', 'name': 'Phạm Tuấn'},
              {'kind': 'customer', 'id': 'acc-hung', 'name': 'Nguyễn Hùng'},
            ],
            'createdAt': now.toIso8601String(),
          });
          return {'reportId': reports[conv]!.last['id'], 'inviterChain': reports[conv]!.last['inviterChain']};
        case 'member-reports':
          return reports[conv] ?? const [];
        case 'events':
          final list = events.putIfAbsent(conv, () => _seedEvents(conv));
          if (rest.length == 1) {
            if (method == 'GET') return list.where((e) => e['cancelledAt'] == null).toList();
            final e = _event(conv, body, by: {'kind': staff ? 'staff' : 'customer', 'id': me(), 'name': meName()});
            list.add(e);
            return e;
          }
          final e = list.firstWhere((x) => x['id'] == rest[1], orElse: () => throw const ConnectApiException(status: 404, message: 'Không tìm thấy sự kiện.'));
          if (rest.length == 3 && rest[2] == 'rsvp') {
            final rsvp = Map<String, Object?>.from(asMap(e['rsvp']));
            final before = rsvp['mine'] as String?;
            if (before != null) rsvp[before] = ((rsvp[before] as num?) ?? 1).toInt() - 1;
            final next = body['response'] as String?;
            if (next != null) rsvp[next] = ((rsvp[next] as num?) ?? 0).toInt() + 1;
            rsvp['mine'] = next;
            e['rsvp'] = rsvp;
            return e;
          }
          if (rest.length == 3 && rest[2] == 'contribution') {
            final c = Map<String, Object?>.from(asMap(e['contribution']));
            final mine = c['mine'] == true;
            final on = body['contributed'] == true;
            if (mine != on) c['count'] = ((c['count'] as num?) ?? 0).toInt() + (on ? 1 : -1);
            c['mine'] = on;
            e['contribution'] = c;
            return e;
          }
          if (method == 'DELETE') {
            e['cancelledAt'] = now.toIso8601String();
            return null;
          }
          if (method == 'PATCH') {
            final updated = _event(conv, {...e, ...body}, by: asMap(e['createdBy']), id: e['id'] as String);
            e.addAll(updated..remove('rsvp')..remove('contribution'));
          }
          return e;
      }
    }
    throw ConnectApiException(status: 404, message: 'Không có đường dẫn $method $path');
  }

  Map<String, Object?> _tree(String me, {required bool staff}) {
    Map<String, Object?> member(String id, String name, {String role = 'member', String? by, String? byName, String? via, int invited = 0, bool founder = false, String type = 'customer'}) => {
      'id': id,
      'type': type,
      'displayName': name,
      'role': role,
      'founder': founder,
      'invitedBy': by == null ? null : {'kind': 'customer', 'id': by, 'name': byName},
      'via': via,
      'joinedAt': DateTime.utc(2026, 12, 2).toIso8601String(),
      'invitedCount': invited,
    };
    final hungGroup = [
      member('acc-lan', 'Trần Lan', by: 'acc-hung', byName: 'Nguyễn Hùng', via: 'qr'),
      member('acc-tuan', 'Phạm Tuấn', role: 'deputy', by: 'acc-hung', byName: 'Nguyễn Hùng', via: 'link', invited: 1),
    ].where((m) => !removed.contains(m['id'])).toList();
    final tuanGroup = [member('acc-mai', 'Vũ Mai', by: 'acc-tuan', byName: 'Phạm Tuấn', via: 'link')].where((m) => !removed.contains(m['id'])).toList();
    return {
      'total': 1 + hungGroup.length + tuanGroup.length,
      'founder': member('acc-hung', 'Nguyễn Hùng', role: 'owner', founder: true),
      'groups': [
        if (hungGroup.isNotEmpty) {'inviter': {'kind': 'customer', 'id': 'acc-hung', 'name': 'Nguyễn Hùng'}, 'members': hungGroup},
        if (tuanGroup.isNotEmpty) {'inviter': {'kind': 'customer', 'id': 'acc-tuan', 'name': 'Phạm Tuấn'}, 'members': tuanGroup},
      ],
      'others': [member('staff-1', 'Chị Lan – Sales', type: 'staff')],
      'pending': [
        if (!decidedJoins.contains('acc-nam')) {'customerId': 'acc-nam', 'displayName': 'Hoàng Nam', 'invitedBy': {'kind': 'customer', 'id': 'acc-tuan', 'name': 'Phạm Tuấn'}, 'via': 'link', 'requestedAt': DateTime.utc(2026, 12, 3).toIso8601String()},
      ],
      'canManage': true,
    };
  }

  List<Map<String, Object?>> _seedEvents(String conv) => [
    {
      ..._event(conv, {
        'type': 'meetup',
        'title': 'Gặp mặt lớp 12A',
        'date': '2027-02-24',
        'timeLabel': 'Buổi sáng (8:30)',
        'place': 'Nhà hàng Hương Sen, Q.1',
        'rsvpEnabled': true,
        'reminderMinutes': [1440],
      }, by: {'kind': 'customer', 'id': 'acc-hung', 'name': 'Nguyễn Hùng'}, id: 'evt-meet'),
      'rsvp': {'yes': 18, 'maybe': 5, 'no': 3, 'mine': null},
    },
    {
      ..._event(conv, {
        'type': 'birthday',
        'title': 'Sinh nhật Lan',
        'date': '2027-03-15',
        'repeatYearly': true,
        'rsvpEnabled': false,
        'reminderMinutes': [4320],
        'contributionEnabled': true,
      }, by: {'kind': 'customer', 'id': 'acc-hung', 'name': 'Nguyễn Hùng'}, id: 'evt-bday'),
      'contribution': {'count': 12, 'total': 32, 'mine': false},
    },
  ];

  Map<String, Object?> _event(String conv, Map<String, Object?> b, {required Map<String, Object?> by, String? id}) {
    final type = (b['type'] ?? 'other').toString();
    const icons = {'birthday': 'cake', 'meetup': 'handshake', 'party': 'utensils', 'travel': 'plane', 'other': 'calendar'};
    final mins = [for (final m in asList(b['reminderMinutes'])) (m as num).toInt()];
    final date = (b['date'] ?? '').toString();
    final start = DateTime.tryParse('${date}T01:30:00Z');
    String? label;
    if (mins.isNotEmpty) {
      final s = mins.toSet().toList()..sort((a, c) => c - a);
      label = 'trước ${s.map((m) => m % 1440 == 0 ? '${m ~/ 1440} ngày' : m % 60 == 0 ? '${m ~/ 60} giờ' : '$m phút').join(' & ')}';
    }
    return {
      'id': id ?? _id('evt'),
      'conversationId': conv,
      'type': type,
      'icon': icons[type] ?? 'calendar',
      'title': b['title'],
      'date': date,
      'timeLabel': b['timeLabel'],
      'startsAt': start?.toIso8601String(),
      'nextAt': start?.toIso8601String(),
      'place': b['place'],
      'repeatYearly': b['repeatYearly'] == true,
      'rsvpEnabled': b['rsvpEnabled'] != false,
      'reminderMinutes': mins,
      'reminderLabel': label,
      'contributionEnabled': b['contributionEnabled'] == true,
      'contributionNote': b['contributionNote'],
      'rsvp': {'yes': 0, 'maybe': 0, 'no': 0, 'mine': null},
      'contribution': {'count': 0, 'total': 32, 'mine': false},
      'createdBy': by,
      'createdAt': DateTime.now().toUtc().toIso8601String(),
      'cancelledAt': null,
      'canEdit': true,
    };
  }
}
