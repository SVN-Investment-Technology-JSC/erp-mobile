import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/chat/presentation/screens/chat_thread_screen.dart';
import 'package:power_quality_analysis/features/connect/data/api/connect_http.dart';
import 'package:power_quality_analysis/features/connect/data/api/connect_partner_api.dart';
import 'package:power_quality_analysis/features/connect/data/connect_link_router.dart';
import 'package:power_quality_analysis/features/connect/data/connect_partner_push.dart';
import 'package:power_quality_analysis/features/connect/data/connect_services.dart';
import 'package:power_quality_analysis/features/connect/data/mock/mock_connect_partner.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_links.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_partner.dart';
import 'package:power_quality_analysis/features/connect/personal/data/personal_contact_sync.dart';
import 'package:power_quality_analysis/features/connect/presentation/chat_list/connect_chat_list.dart';
import 'package:power_quality_analysis/features/connect/presentation/inbox/connect_inbox_view.dart' show ConnectInboxScope;

import 'connect_test_support.dart';
import 'personal_test_support.dart';

/// Nhân viên ERP dùng vùng Cá nhân qua CẦU NỐI (docs/connect-chat-nhu-zalo.md mục 4): chat người quen trong Tin nhắn › Khách hàng, nút Danh bạ
/// (số của tôi, cho tìm bằng số, Gộp tài khoản khi trùng), Nhắn tin mới bằng số qua `partner/ca-nhan/personal/...`.
void main() {
  connectTestSetUpAll();

  setUp(() {
    ConnectPartnerPush.rememberCallTenants = (_) async {};
  });
  tearDown(PersonalContactBook.reset);

  /// Cầu nối giả có vùng ca-nhan (mã mình `pa-me`) + máy chủ `personal/*` giả; trả các lời gọi `personal/*`.
  Future<(MockConnectPartnerRepository, List<String>)> partnerEnv({ConnectPartnerPersonalProfile profile = const ConnectPartnerPersonalProfile(phone: '0366820736')}) async {
    final backend = await setUpConnectEnv();
    backend.seedPersonal();
    final mock = ConnectServices.instance.partner as MockConnectPartnerRepository;
    mock.tenantList = [const ConnectPartnerTenant(tenantCode: kConnectPersonalTenant, tenantName: 'Cá nhân', customerId: 'pa-me')];
    mock.personalProfileValue = profile;
    final personalCalls = <String>[];
    mock.personalHandler = (method, path, {data, query}) async {
      personalCalls.add('$method $path ${data ?? ''}');
      switch ('$method $path') {
        case 'GET personal/friends':
          return personalFriendsJson();
        case 'POST personal/friends/invite-link':
          return {'id': 'il', 'code': 'NV1', 'path': '/ca-nhan/moi/NV1', 'expiresAt': '2099-01-01T00:00:00Z', 'maxUses': 1, 'shareText': 'Hồ Thọ mời bạn dùng ERP Connect.'};
        case 'POST personal/contacts/match':
          return {
            'matches': [
              for (final ph in ((data as Map)['phones'] as List))
                if (ph == '0988777666') {'phone': ph, 'displayName': 'Chị Mai', 'avatarUrl': null, 'connected': false},
            ],
          };
        case 'POST personal/contacts/open':
          if ((data as Map)['phone'] == '0988777666') return {'friend': {'id': 'pa-mai', 'displayName': 'Chị Mai', 'conversationId': 'pc-lan'}, 'conversationId': 'pc-lan'};
          if (data['phone'] == kPersonalKnownPhone) return {'friend': {'id': 'pa-lan', 'displayName': 'Trần Thị Lan', 'conversationId': 'pc-lan'}, 'conversationId': 'pc-lan'};
          throw const ConnectApiException(status: 404, code: 'personal_not_found');
      }
      throw const ConnectApiException(status: 404);
    };
    return (mock, personalCalls);
  }

  test('route personal/* chỉ của partner/ca-nhan; personal-profile đọc số về 0366820736', () {
    expect(connectPartnerRouteAllowed('personal/contacts/open', tenantCode: 'ca-nhan'), isTrue);
    expect(connectPartnerRouteAllowed('personal/friends/pa-1/chat', tenantCode: 'ca-nhan'), isTrue);
    expect(connectPartnerRouteAllowed('personal/friends/invite-link', tenantCode: 'ca-nhan'), isTrue);
    expect(connectPartnerRouteAllowed('personal/blocks/pa-1', tenantCode: 'ca-nhan'), isTrue);
    expect(connectPartnerRouteAllowed('personal/contacts/open', tenantCode: 'cty-b'), isFalse, reason: 'doanh nghiệp thường không có vùng Cá nhân');
    expect(connectPartnerRouteAllowed('personal/contacts/open'), isFalse);
    expect(connectPartnerRouteAllowed('chat/conversations', tenantCode: 'ca-nhan'), isTrue);
    final p = parsePartnerPersonalProfile({'phone': '+84366820736', 'phoneSource': 'profile', 'discoverableByPhone': false, 'conflict': true});
    expect((p.phone, p.phoneSource, p.discoverableByPhone, p.conflict), ('0366820736', 'profile', false, true));
    expect(parsePartnerPersonalProfile({'phone': null}).phone, isNull);
  });

  test('thông báo tin người quen (nhân viên): push ca-nhan và liên kết #chat/khach/p~ca-nhan~<id> mở khung chat cầu nối; thiết bị đăng ký cả ca-nhan', () async {
    final target = ConnectLinkRouter.partnerTargetOf(ConnectLink.fromPushData({'type': 'connect.message', 'tenantCode': 'ca-nhan', 'conversationId': 'pc-lan'})!);
    expect((target?.isInvite, target?.tenantCode, target?.conversationId), (false, 'ca-nhan', 'pc-lan'));
    final item = parseConnectPartnerItemId('p~ca-nhan~pc-lan');
    expect((item?.tenantCode, item?.conversationId), ('ca-nhan', 'pc-lan'));
    expect(connectPartnerItemId('ca-nhan', 'pc-lan'), 'p~ca-nhan~pc-lan');

    final (mock, _) = await partnerEnv();
    mock.tenantList = [...mock.tenantList, const ConnectPartnerTenant(tenantCode: 'cty-b', tenantName: 'Công ty B', customerId: 'cu-b1')];
    final remembered = <String, String>{};
    ConnectPartnerPush.rememberCallTenants = (t) async => remembered.addAll(t);
    final push = ConnectPartnerPush(repository: () => mock, platform: 'android');
    await push.registerAll('fcm-1');
    expect(mock.registered.map((r) => r.tenantCode), containsAll(['ca-nhan', 'cty-b']));
    expect(remembered.keys, contains('ca-nhan'), reason: 'cuộc gọi người quen khi app ở nền nhận ra là cầu nối');
  });

  test('chat với khách riêng tư: không còn bộ lọc "Tất cả" dù có quyền quản lý', () async {
    await setUpConnectEnv();
    final controller = ConnectChatListController(pollInterval: const Duration(hours: 1));
    await controller.start(TestAuth(staff: true, grants: {'connect.inbox.view', 'connect.inbox.manage'}));
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(controller.scopes, [ConnectInboxScope.mine, ConnectInboxScope.waiting, ConnectInboxScope.done]);
    controller.dispose();
  });

  testWidgets('Khách hàng: chat người quen chen trong danh sách (tên người, 1-1 không nhãn Nhóm); nút Danh bạ cạnh bộ lọc', (tester) async {
    await setScreen(tester, width: 360, height: 800);
    await partnerEnv();
    await pumpStaffCustomers(tester, TestAuth(staff: true), frames: 14);
    final lan = find.byKey(const Key('partnerChatRow_p~ca-nhan~pc-lan'));
    expect(lan, findsOneWidget);
    expect(find.descendant(of: lan, matching: find.text('Trần Thị Lan')), findsOneWidget);
    expect(find.byKey(const Key('connectChatGroup_pc-lan')), findsNothing, reason: 'chat người quen là 1-1');
    expect(find.byKey(const Key('connectChatGroup_pg-lop')), findsOneWidget, reason: 'nhóm cá nhân vẫn là nhóm');
    expect(find.byKey(const Key('partnerContactsOpen')), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(lan);
    await settle(tester, frames: 12);
    expect(find.byType(ChatThreadScreen), findsOneWidget);
    expect(find.text('Tối nay đi ăn nhé'), findsWidgets);
  });

  testWidgets('Danh bạ (nhân viên): số của tôi, công tắc cho tìm bằng số, Gộp tài khoản khi trùng; danh sách người quen mở chat qua cầu nối', (tester) async {
    await setScreen(tester, width: 320, height: 760);
    final (mock, calls) = await partnerEnv(profile: const ConnectPartnerPersonalProfile(phone: '0366820736', phoneSource: 'profile', conflict: true));
    await pumpStaffCustomers(tester, TestAuth(staff: true), frames: 14);
    await tester.tap(find.byKey(const Key('partnerContactsOpen')));
    await settle(tester, frames: 10);
    expect(tester.takeException(), isNull);
    expect(find.text('0366820736'), findsOneWidget);
    expect(find.byKey(const Key('partnerContactsMerge')), findsOneWidget);
    final sw = find.byKey(const Key('partnerContactsDiscoverable'));
    expect(tester.widget<SwitchListTile>(sw).value, isTrue);
    await tester.tap(sw);
    await settle(tester);
    expect(mock.calls, contains('personal-profile discoverable=false'));
    expect(tester.widget<SwitchListTile>(sw).value, isFalse);
    expect(calls.any((c) => c.startsWith('GET personal/friends')), isTrue, reason: 'danh bạ qua partner/ca-nhan/personal/friends');
    expect(find.byKey(const Key('contactRow_pa-lan')), findsOneWidget);
    await tester.tap(find.byKey(const Key('contactRow_pa-lan')));
    await settle(tester, frames: 12);
    expect(find.byType(ChatThreadScreen), findsOneWidget);
    expect(mock.calls, contains('conversation ca-nhan pc-lan'));
  });

  testWidgets('Danh bạ (nhân viên): chưa có số → "thêm ở Hồ sơ cá nhân"; Thêm → Nhắn tin qua cầu nối mở chat; không thấy → mời', (tester) async {
    await setScreen(tester, width: 390, height: 860);
    final (mock, calls) = await partnerEnv(profile: const ConnectPartnerPersonalProfile());
    final actions = FakeInviteActions()..install();
    await pumpStaffCustomers(tester, TestAuth(staff: true), frames: 14);
    await tester.tap(find.byKey(const Key('partnerContactsOpen')));
    await settle(tester, frames: 10);
    expect(find.byKey(const Key('partnerContactsNoPhone')), findsOneWidget);
    expect(find.text('Chưa có số — thêm ở Hồ sơ cá nhân'), findsOneWidget);
    expect(find.byKey(const Key('partnerContactsAddPhone')), findsOneWidget);
    expect(find.byKey(const Key('partnerContactsMerge')), findsNothing);

    await tester.tap(find.byKey(const Key('contactsAdd')));
    await settle(tester);
    await tester.enterText(find.byKey(const Key('newChatPhone')), '0912345678');
    await tester.tap(find.byKey(const Key('newChatSubmit')));
    await settle(tester, frames: 8);
    expect(find.text('Chưa có 0912345678 trên ERP Connect'), findsOneWidget);
    await tester.tap(find.byKey(const Key('newChatInviteSms')));
    await settle(tester);
    expect(Uri.decodeComponent(actions.sms.single.toString()), contains('Hồ Thọ mời bạn dùng ERP Connect.\n'));
    expect(calls.any((c) => c.startsWith('POST personal/friends/invite-link')), isTrue);

    await tester.enterText(find.byKey(const Key('newChatPhone')), '0366 820 736');
    await tester.tap(find.byKey(const Key('newChatSubmit')));
    await settle(tester, frames: 14);
    expect(calls.where((c) => c.startsWith('POST personal/contacts/open')).last, contains('0366820736'));
    expect(find.byType(ChatThreadScreen), findsOneWidget, reason: 'mở chat qua khung chat cầu nối');
    expect(mock.calls, contains('conversation ca-nhan pc-lan'));
  });

  testWidgets('Danh bạ (nhân viên): đồng bộ danh bạ máy qua cầu nối partner/ca-nhan/personal/contacts/match; bấm người khớp là mở chat', (tester) async {
    await setScreen(tester, width: 320, height: 760);
    final (mock, calls) = await partnerEnv();
    PersonalContactBook.status = () async => PersonalBookAccess.granted;
    PersonalContactBook.read = () async => [(name: 'Mai Bán Hàng', phone: '+84 988 777 666'), (name: 'Số bàn', phone: '02838123456')];
    await pumpStaffCustomers(tester, TestAuth(staff: true), frames: 14);
    await tester.tap(find.byKey(const Key('partnerContactsOpen')));
    await settle(tester, frames: 12);
    final match = calls.where((c) => c.startsWith('POST personal/contacts/match')).toList();
    expect(match.length, 1);
    expect(match.single, contains('0988777666'));
    expect(find.byKey(const Key('contactsAllow')), findsNothing, reason: 'đã có quyền');
    expect(find.byKey(const Key('contactRow_m:0988777666')), findsOneWidget);
    expect(find.text('Mai Bán Hàng'), findsOneWidget);
    expect(find.byKey(const Key('partnerContactsSearch')), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.byKey(const Key('contactRow_m:0988777666')));
    await settle(tester, frames: 12);
    expect(calls.where((c) => c.startsWith('POST personal/contacts/open')).last, contains('0988777666'));
    expect(find.byType(ChatThreadScreen), findsOneWidget);
    expect(mock.calls, contains('conversation ca-nhan pc-lan'));
  });
}
