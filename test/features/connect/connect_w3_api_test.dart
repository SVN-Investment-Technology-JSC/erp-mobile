import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/connect/data/api/api_connect_repositories.dart';
import 'package:power_quality_analysis/features/connect/data/api/connect_api_client.dart';
import 'package:power_quality_analysis/features/connect/data/api/connect_parsers.dart';
import 'package:power_quality_analysis/features/connect/data/api/connect_w3_api.dart';
import 'package:power_quality_analysis/features/connect/data/connect_chat_mapper.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_links.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_models.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_w3_models.dart';

import 'connect_test_support.dart';
import 'fake_connect_server.dart';

/// Ghi lại lời gọi (method, path, data, query) và trả JSON dựng sẵn theo "METHOD path".
class _Recorder {
  final calls = <({String method, String path, Object? data, Map<String, dynamic>? query})>[];
  final Map<String, Object?> replies = {};

  Future<dynamic> call(String method, String path, {Object? data, Map<String, dynamic>? query}) async {
    calls.add((method: method, path: path, data: data, query: query));
    return replies['$method $path'];
  }

  ({String method, String path, Object? data, Map<String, dynamic>? query}) get last => calls.last;
}

class _Access implements ConnectSessionAccess {
  @override
  CustomerSession? get active => null;
  @override
  Future<CustomerSession?> refresh(CustomerSession expired) async => null;
}

void main() {
  connectTestSetUpAll();

  group('mô hình W3', () {
    test('quyền cổng khách: luôn có chat, phê duyệt kéo theo xem đơn, bỏ giá trị lạ', () {
      expect(normalizePortalPermissions(const []), ['chat']);
      expect(normalizePortalPermissions(const ['documents.approve', 'x']), ['chat', 'orders.view', 'documents.approve']);
      expect(connectPortalPermissionLabels['chat'], 'Chỉ xem & chat');
    });

    test('nhắc sự kiện thành chữ như web; lối vào chuẩn hoá', () {
      expect(connectEventReminderLabel(const [60, 1440]), 'trước 1 ngày & 1 giờ');
      expect(connectEventReminderLabel(const [4320]), 'trước 3 ngày');
      expect(connectEventReminderLabel(const []), isNull);
      expect(connectReminderPresetOf(const [60, 1440]), '1d1h');
      expect(normalizeInviteVia('qr'), 'qr');
      expect(normalizeInviteVia('khác'), 'link');
      expect(connectShortName('Nguyễn Hùng'), 'Hùng');
    });

    test('cây người mời: nhãn vai trò, dòng phụ "Qua link của Tuấn" / "mời thêm n người", tiêu đề nhóm', () {
      final tree = ConnectMemberTree.fromJson({
        'total': 3,
        'founder': {'id': 'h', 'type': 'customer', 'displayName': 'Nguyễn Hùng', 'role': 'owner', 'founder': true, 'invitedCount': 2},
        'groups': [
          {
            'inviter': {'kind': 'customer', 'id': 'h', 'name': 'Nguyễn Hùng'},
            'members': [
              {'id': 't', 'displayName': 'Phạm Tuấn', 'role': 'deputy', 'invitedBy': {'kind': 'customer', 'id': 'h', 'name': 'Nguyễn Hùng'}, 'via': 'link', 'joinedAt': '2026-12-02T03:00:00Z', 'invitedCount': 6},
            ],
          },
          {
            'inviter': {'kind': 'customer', 'id': 't', 'name': 'Phạm Tuấn'},
            'members': [
              {'id': 'm', 'displayName': 'Vũ Mai', 'invitedBy': {'kind': 'customer', 'id': 't', 'name': 'Phạm Tuấn'}, 'via': 'link'},
            ],
          },
          {'inviter': {'kind': 'company_link', 'id': null, 'name': 'QR'}, 'members': <Object>[]},
        ],
        'pending': [
          {'customerId': 'n', 'displayName': 'Hoàng Nam', 'invitedBy': {'kind': 'customer', 'id': 't', 'name': 'Phạm Tuấn'}, 'requestedAt': '2026-12-03T00:00:00Z'},
        ],
        'canManage': true,
      });
      expect(tree.founder!.roleTag, 'Admin · Người sáng lập');
      expect(tree.groups.first.title, 'Do Hùng mời (1)');
      expect(tree.groups[2].title, 'Qua QR công ty (0)');
      final tuan = tree.groups.first.members.single;
      expect(tuan.roleTag, 'Quản trị');
      // Người mời là người sáng lập: không ghi "của Hùng".
      expect(tuan.line('h'), 'Qua link · ${connectDayMonth(DateTime.parse('2026-12-02T03:00:00Z'))} · mời thêm 6 người');
      expect(tree.groups[1].members.single.line('h'), 'Qua link của Tuấn');
      expect(tree.pending.single.invitedBy!.name, 'Phạm Tuấn');
    });

    test('sự kiện: đọc RSVP/góp quà, ngày kế tiếp theo giờ Việt Nam, icon theo loại', () {
      final e = ConnectGroupEventView.fromJson({
        'id': 'e1',
        'type': 'birthday',
        'title': 'Sinh nhật Lan',
        'date': '2026-03-15',
        'nextAt': '2027-03-14T17:00:00Z',
        'reminderMinutes': [4320],
        'rsvp': {'yes': 2, 'maybe': 1, 'no': 0, 'mine': 'yes'},
        'contribution': {'count': 12, 'total': 32, 'mine': true},
        'createdBy': {'kind': 'customer', 'id': 'h', 'name': 'Nguyễn Hùng'},
      });
      expect(e.icon, 'cake');
      expect(e.nextDay, '2027-03-15');
      expect(ConnectGroupEventView.dayOf(e.nextDay), '15/03');
      expect(e.reminderLabel, 'trước 3 ngày');
      expect(e.myRsvp, 'yes');
      expect(e.contributionCount, 12);
      expect(e.myContribution, isTrue);
    });

    test('tin hệ thống thẻ sự kiện: đọc systemEvent qua bộ phân tích và sang khung chat dùng chung', () {
      final m = parseMessage({'id': 'm1', 'conversationId': 'c1', 'senderId': '', 'kind': 'system', 'body': '', 'systemEvent': {'type': 'group.event', 'eventId': 'e9'}, 'createdAt': '2026-12-20T00:00:00Z'});
      expect(m.isSystem, isTrue);
      expect(m.body, '📅 Sự kiện mới trong nhóm');
      expect(connectGroupEventIdOf(m.systemEvent), 'e9');
      expect(connectGroupEventIdOf(connectMessageToChat(m).systemEvent), 'e9');
      final archived = parseMessage({'id': 'm2', 'kind': 'system', 'body': '', 'systemEvent': {'type': 'group.archived', 'orderId': 'o1'}});
      expect(archived.body, 'Nhóm đã được lưu trữ vì đơn hàng đã đóng');
      expect(connectGroupEventIdOf(archived.systemEvent), isNull);
    });
  });

  group('API W3: đường dẫn và thân', () {
    test('nhóm (hai phía): cùng hậu tố chat/conversations/:id/..., gỡ cả nhánh, báo cáo, sự kiện, RSVP, duyệt', () async {
      final r = _Recorder()
        ..replies['POST chat/conversations/c%201/members/remove'] = {
          'removed': [
            {'type': 'customer', 'id': 'a'},
            {'type': 'customer', 'id': 'b'},
          ],
        };
      final api = ConnectGroupW3Api(call: r.call, side: ConnectW3Side.customer, portalOrigin: 'https://connect.test/');
      await api.meta('c 1');
      expect(r.last.path, 'chat/conversations/c%201/group-meta');
      await api.updateMeta('c 1', membersInvite: true);
      expect(r.last.method, 'PATCH');
      expect(r.last.data, {'membersInvite': true});
      await api.createLink('c 1', expiresInHours: 168, maxUses: 50, requireApproval: true);
      expect(r.last.data, {'expiresInHours': 168, 'maxUses': 50, 'requireApproval': true, 'replaceMine': true});
      expect(await api.remove('c 1', memberType: 'customer', memberId: 'a', includeBranch: true), 2);
      expect(r.last.data, {'memberType': 'customer', 'memberId': 'a', 'includeBranch': true});
      await api.report('c 1', 'm x', memberType: 'customer', reason: '  quảng cáo ');
      expect(r.last.path, 'chat/conversations/c%201/members/m%20x/report');
      expect(r.last.data, {'memberType': 'customer', 'reason': 'quảng cáo'});
      await api.events('c 1', upcoming: true);
      expect(r.last.query, {'upcoming': '1'});
      await api.rsvp('c 1', 'e1', 'maybe');
      expect((r.last.method, r.last.path), ('PUT', 'chat/conversations/c%201/events/e1/rsvp'));
      expect(r.last.data, {'response': 'maybe'});
      await api.contribute('c 1', 'e1', true);
      expect(r.last.data, {'contributed': true});
      await api.decideJoin('c 1', 'k1', approve: false);
      expect(r.last.path, 'chat/conversations/c%201/join-requests/k1/reject');
      // Phía khách không gọi báo cáo của nhân viên.
      final before = r.calls.length;
      expect(await api.memberReports('c 1'), isEmpty);
      expect(r.calls.length, before);
      expect(api.portalUrl('/abc/nhom/X1', qr: true), 'https://connect.test/abc/nhom/X1?v=qr');
    });

    test('nhóm cá nhân (M7) dùng lại bằng groupPath khác', () async {
      final r = _Recorder();
      final api = ConnectGroupW3Api(call: r.call, side: ConnectW3Side.customer, groupPath: (id) => 'personal/groups/$id');
      await api.tree('g1');
      expect(r.last.path, 'personal/groups/g1/member-tree');
    });

    test('khách: mời đồng nghiệp, duyệt, tạo nhóm (đơn + lưu trữ chỉ khi gắn đơn), xem trước lời mời qua lời gọi công khai', () async {
      final r = _Recorder();
      final pub = _Recorder()..replies['GET invite-preview/abc'] = {'groupTitle': 'Lớp 12A – K2005', 'memberCount': 32, 'code': 'L12A-5Q9X', 'requireApproval': true};
      r.replies['POST groups'] = {'id': 'g9', 'kind': 'group', 'title': 'Dự án kho', 'myRole': 'owner', 'people': <Object>[]};
      final api = ConnectCustomerW3Api(call: r.call, publicCall: pub.call, selfId: 'acc-1');
      await api.createColleagueInvite(permissions: const ['documents.approve'], expiresInHours: 24, requireApproval: true);
      expect(r.last.data, {'permissions': ['chat', 'orders.view', 'documents.approve'], 'expiresInHours': 24, 'requireApproval': true});
      await api.decideColleague('q1', approve: true);
      expect(r.last.path, 'colleague-requests/q1/approve');
      await api.myColleagueStatus();
      expect(r.last.path, 'colleague-requests/mine');
      final g = await api.createGroup(const CreateCustomerGroupBody(title: 'Dự án kho', staffIds: ['s1'], archiveOnOrderClose: true));
      expect(r.last.data, {'title': 'Dự án kho', 'crmOrderId': null, 'staffIds': ['s1'], 'colleagueIds': <String>[], 'hideHistoryForNew': false, 'archiveOnOrderClose': false});
      expect((g.id, g.isGroup), ('g9', true));
      final p = await api.invitePreview('abc', 'X1');
      expect(pub.last.query, {'invitation': 'X1'});
      expect((p.groupTitle, p.memberCount, p.requireApproval), ('Lớp 12A – K2005', 32, true));
    });

    test('nhân viên: cài đặt, duyệt đồng nghiệp, lưu vết người mời', () async {
      final r = _Recorder()
        ..replies['GET customers/k%201/invite-trace'] = {
          'invitedBy': {'kind': 'customer', 'id': 'h', 'name': 'Nguyễn Hùng'},
          'via': 'qr',
          'invited': <Object>[],
          'pendingRequests': [
            {'id': 'q1', 'accountId': 'a', 'displayName': 'Nam', 'invitedBy': {'kind': 'customer', 'id': 'h', 'name': 'Nguyễn Hùng'}, 'ownerName': 'An'},
          ],
        };
      final api = ConnectStaffW3Api(call: r.call);
      await api.saveSettings({'groupEvents': false});
      expect((r.last.method, r.last.path), ('PUT', 'invite-group-settings'));
      expect(r.last.data, {'groupEvents': false});
      await api.colleagueRequests(customerId: 'k1');
      expect(r.last.query, {'customerId': 'k1'});
      final t = await api.inviteTrace('k 1');
      expect(t.invitedBy!.name, 'Nguyễn Hùng');
      expect(t.pendingRequests.single.ownerName, 'An');
      final s = ConnectInviteGroupSettings.fromJson({'groupEvents': false});
      expect((s.flag('groupEvents'), s.number('groupLinkDefaultUses')), (false, 50));
    });

    test('guest/start gửi kèm lối vào (via) khi có, không gửi khi không có', () async {
      final server = FakeConnectServer();
      final client = ConnectApiClient(access: _Access(), dio: server.dio('https://connect.test'));
      final session = {
        'profile': {'id': 'acc-1', 'displayName': 'Lan', 'tenantCode': 'abc', 'tenantName': 'ABC'},
        'accessToken': 'cx1.a',
        'refreshToken': 'r.a',
      };
      server.reply('POST /api/connect/v1/guest/start', session);
      await ApiConnectAuthRepository(client).startWithInvite(tenantCode: 'abc', inviteCode: 'G1', displayName: 'Lan', via: 'qr');
      expect(server.requests.last.body['via'], 'qr');
      server.reply('POST /api/connect/v1/guest/start', session);
      await ApiConnectAuthRepository(client).startWithInvite(tenantCode: 'abc', inviteCode: 'G1', displayName: 'Lan');
      expect((server.requests.last.body as Map).containsKey('via'), isFalse);
    });
  });

  group('link mời mang ?v=qr', () {
    test('link https / savinaerp:// / đường dẫn App Links giữ lối vào QR', () {
      final a = ConnectLink.tryParse('https://connect.test/abc/nhom/G1?v=qr', connectHost: 'connect.test')!;
      expect((a.isGroupLink, a.inviteCode, a.via), (true, 'G1', 'qr'));
      final b = ConnectLink.tryParse('https://connect.test/abc/moi/K1', connectHost: 'connect.test')!;
      expect(b.via, isNull);
      final c = ConnectLink.tryParsePath('/abc/moi/K1?v=qr')!;
      expect((c.inviteCode, c.via), ('K1', 'qr'));
      expect(connectPortalUrl('https://connect.test', '/abc/moi/K1?x=1', qr: true), 'https://connect.test/abc/moi/K1?x=1&v=qr');
    });
  });
}
