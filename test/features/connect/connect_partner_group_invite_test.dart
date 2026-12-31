import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/connect/data/api/connect_partner_api.dart';
import 'package:power_quality_analysis/features/connect/data/api/staff_connect_api.dart';
import 'package:power_quality_analysis/features/connect/data/mock/mock_connect_partner.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_models.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_partner.dart';
import 'package:power_quality_analysis/features/connect/presentation/partner/connect_partner_group_invite_screen.dart';
import 'package:power_quality_analysis/features/connect/presentation/partner/connect_partner_thread.dart';
import 'package:power_quality_analysis/features/notifications/data/services/notification_router.dart';

import 'connect_test_support.dart';
import 'fake_connect_server.dart';

const _root = '/api/platform/v1/connect/partner';
const _group = '0a0a0a0a-0a0a-4a0a-8a0a-0a0a0a0a0a0a';

const _options = ConnectPartnerGroupInviteOptions(
  canInvite: true,
  requireApproval: true,
  groupTitle: 'Dự án kho Bình Dương',
  tenantName: 'Công ty B',
  companyName: 'SAVINA',
  colleagues: [
    ConnectPartnerColleague(userId: 'u-lan', displayName: 'Lê Thị Lan', jobTitle: 'Kế toán trưởng', unitName: 'Phòng Tài chính – Kế toán'),
    ConnectPartnerColleague(userId: 'u-minh', displayName: 'Trần Minh', status: ConnectPartnerColleagueStatus.member),
    ConnectPartnerColleague(userId: 'u-hoa', displayName: 'Ngô Hoa', unitName: 'Kỹ thuật', status: ConnectPartnerColleagueStatus.invited),
    ConnectPartnerColleague(userId: 'u-khoa', displayName: 'Phan Khoa', status: ConnectPartnerColleagueStatus.pending),
  ],
);

Widget _app(double scale, Widget home) => MaterialApp(
  builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)), child: child!),
  home: home,
);

void main() {
  group('mời đồng nghiệp ERP vào nhóm của doanh nghiệp mình đang là khách', () {
    test('API: đúng đường route riêng của cầu nối, truy vấn và thân; đọc trạng thái từng người', () async {
      final erp = FakeConnectServer();
      final repo = ApiConnectPartnerRepository(StaffConnectApi(dio: erp.dio('https://erp.test')), signals: (_) => () {}, typing: (_) => () {}, emitter: (_, _) {});
      erp.reply('GET $_root/group-invite-options', {
        'canInvite': true, 'requireApproval': true, 'groupTitle': 'Dự án kho', 'tenantName': 'Công ty B', 'companyName': 'SAVINA',
        'colleagues': [
          {'userId': 'u-lan', 'displayName': 'Lê Lan', 'jobTitle': null, 'unitName': 'Tài chính', 'status': 'available'},
          {'userId': 'u-minh', 'displayName': 'Trần Minh', 'jobTitle': null, 'unitName': null, 'status': 'member'},
          {'userId': '', 'displayName': 'Lỗi', 'status': 'available'},
        ],
      });
      final o = await repo.groupInviteOptions('CTY-B', _group);
      expect(erp.requests.last.uri.queryParameters, {'tenantCode': 'cty-b', 'conversationId': _group});
      expect((o.canInvite, o.requireApproval, o.companyName, o.colleagues.length), (true, true, 'SAVINA', 2));
      expect(o.colleagues.last.status, ConnectPartnerColleagueStatus.member);
      expect(o.colleagues.last.selectable, isFalse);

      erp.reply('POST $_root/group-invite', {'invited': 1, 'skipped': 1, 'requireApproval': true, 'expiresAt': '2027-01-07T00:00:00.000Z'});
      final r = await repo.groupInvite('cty-b', _group, ['u-lan', 'u-minh']);
      expect(erp.requests.last.body, {'tenantCode': 'cty-b', 'conversationId': _group, 'userIds': ['u-lan', 'u-minh']});
      expect((r.invited, r.skipped, r.requireApproval, r.expiresAt?.year), (1, 1, true, 2027));
    });

    test('bấm thông báo lời mời (deepLink / webLink trang nhận lời mời) → luồng nhận lời mời bằng tài khoản ERP', () {
      final fromDeepLink = NotificationRouter.partnerAcceptInviteOf({'deepLink': '/connect/nhan-loi-moi#cty-b/nhom/Ab3_x-Yz9KqLmN0p', 'sourceType': 'connect_staff_notice'});
      expect(fromDeepLink?.invite?.tenantCode, 'cty-b');
      expect(fromDeepLink?.invite?.kind, 'nhom');
      expect(fromDeepLink?.invite?.invitationCode, 'Ab3_x-Yz9KqLmN0p');
      final fromWeb = NotificationRouter.partnerAcceptInviteOf({'deepLink': '', 'webLink': 'https://erp.svndts.com/connect/nhan-loi-moi#cty-b/nhom/Ab3_x-Yz9KqLmN0p'});
      expect(fromWeb?.invite?.invitationCode, 'Ab3_x-Yz9KqLmN0p');
      expect(NotificationRouter.partnerAcceptInviteOf({'deepLink': '/customers?conversation=abc'}), isNull);
      expect(NotificationRouter.partnerAcceptInviteOf({'deepLink': '/dashboard#chat/abc'}), isNull);
    });

    for (final width in [320.0, 480.0]) {
      testWidgets('chọn đồng nghiệp: tìm không dấu, người trong nhóm / chờ duyệt không chọn được, gửi và báo cần duyệt (rộng $width, chữ x1.4)', (tester) async {
        await setScreen(tester, width: width, height: 760);
        final mock = MockConnectPartnerRepository()..groupInviteResult = _options;
        await tester.pumpWidget(_app(1.4, ConnectPartnerGroupInviteScreen(repository: mock, tenantCode: 'cty-b', conversationId: _group)));
        await tester.pumpAndSettle();
        expect(find.text('SAVINA → Dự án kho Bình Dương'), findsOneWidget);
        expect(find.text('Trong nhóm'), findsOneWidget);
        expect(find.text('Chờ duyệt'), findsOneWidget);
        expect(find.text('Đã mời'), findsOneWidget);
        expect(tester.takeException(), isNull);

        // Người đã trong nhóm: bấm không chọn.
        await tester.tap(find.byKey(const Key('partnerColleague_u-minh')));
        await tester.pump();
        expect(find.text('Mời (1)'), findsNothing);

        await tester.enterText(find.byKey(const Key('partnerGroupInviteSearch')), 'le thi lan');
        await tester.pump();
        expect(find.text('Ngô Hoa'), findsNothing);
        await tester.tap(find.byKey(const Key('partnerColleague_u-lan')));
        await tester.pump();
        await tester.enterText(find.byKey(const Key('partnerGroupInviteSearch')), '');
        await tester.pump();
        await tester.tap(find.byKey(const Key('partnerColleague_u-hoa')));
        await tester.pump();
        expect(find.text('Mời (2)'), findsOneWidget);
        await tester.tap(find.byKey(const Key('partnerGroupInviteSend')));
        await tester.pumpAndSettle();
        final sent = mock.groupInvites.single;
        expect((sent.tenantCode, sent.conversationId), ('cty-b', _group));
        expect(sent.userIds, ['u-lan', 'u-hoa']);
        expect(find.text('Đã gửi lời mời 2 người. Trưởng/phó nhóm sẽ duyệt.'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('không được mời: chỉ báo, không lộ danh bạ', (tester) async {
      final mock = MockConnectPartnerRepository()
        ..groupInviteResult = const ConnectPartnerGroupInviteOptions(canInvite: false, requireApproval: true, groupTitle: 'Nhóm', tenantName: 'Công ty B', companyName: 'SAVINA');
      await tester.pumpWidget(_app(1.0, ConnectPartnerGroupInviteScreen(repository: mock, tenantCode: 'cty-b', conversationId: _group)));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('partnerGroupInviteClosed')), findsOneWidget);
      expect(find.byKey(const Key('partnerGroupInviteSearch')), findsNothing);
    });

    test('menu "⋯" khung phía khách: nhóm có "Mời đồng nghiệp vào nhóm", hội thoại 1-1 thì không', () {
      final mock = MockConnectPartnerRepository();
      const tenant = ConnectPartnerTenant(tenantCode: 'cty-b', tenantName: 'Công ty B', customerId: 'cu-b1');
      ConnectPartnerConversation conv(ConnectConversationKind kind) => ConnectPartnerConversation(
        conversation: ConnectConversation(id: _group, kind: kind, title: 'Dự án kho', participants: const []),
        tenant: tenant,
      );
      expect(connectPartnerMenuActions(conv(ConnectConversationKind.group), repository: mock).map((a) => a.id), contains('partner-group-invite'));
      expect(connectPartnerMenuActions(conv(ConnectConversationKind.direct), repository: mock).map((a) => a.id), isNot(contains('partner-group-invite')));
    });
  });
}
