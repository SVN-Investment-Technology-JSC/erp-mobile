import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/call/domain/call_push_logic.dart';
import 'package:power_quality_analysis/features/call/domain/partner_call_notice.dart';
import 'package:power_quality_analysis/features/connect/data/connect_partner_push.dart';
import 'package:power_quality_analysis/features/connect/data/mock/mock_connect_partner.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_partner.dart';
import 'package:power_quality_analysis/features/notifications/data/services/notification_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../features/connect/connect_test_support.dart';

/// Gói đổ chuông của doanh nghiệp B gửi tới thiết bị đăng ký FCM qua cầu nối (`connect-call-push.ts` `connectCallIncomingMessage`).
Map<String, dynamic> _incoming({String tenant = 'cty-b', String callId = 'call-1'}) => {
  'type': 'connect.call.incoming',
  'module': 'connect',
  'callId': callId,
  'conversationId': 'conv-9',
  'tenantCode': tenant,
  'businessName': 'Công ty B',
  'media': 'audio',
  'fromName': 'Chị Hoa',
  'ringTimeoutMs': '30000',
  'expiresAt': '2099-01-01T00:00:00.000Z',
  'deepLink': '/$tenant/chat/conv-9',
};

const _tenants = {'cty-b': 'Công ty B'};

void main() {
  connectTestSetUpAll();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('cuộc gọi cầu nối (app ở nền / đã tắt): đổ chuông như nội bộ, thông báo mang mã doanh nghiệp', () {
    test('chỉ gói connect.call.* của doanh nghiệp mình là khách (tài khoản ERP); app khách và cuộc gọi nội bộ không phải cầu nối', () {
      expect(isPartnerCallPushFor(_incoming(), _tenants), isTrue);
      expect(isPartnerCallPushFor(_incoming(tenant: 'CTY-B'), _tenants), isTrue);
      expect(isPartnerCallPushFor({..._incoming(), 'type': 'connect.call.cancelled'}, _tenants), isTrue);
      expect(isPartnerCallPushFor(_incoming(tenant: 'cty-c'), _tenants), isFalse, reason: 'doanh nghiệp của app khách');
      expect(isPartnerCallPushFor({..._incoming(), 'type': 'call.incoming'}, _tenants), isFalse, reason: 'cuộc gọi nội bộ');
      expect(isPartnerCallPushFor(_incoming(), const {}), isFalse, reason: 'chưa là khách qua cầu nối');
      expect(isPartnerCallTenant(' CTY-B ', _tenants), isTrue);
      expect(isPartnerCallTenant('', _tenants), isFalse);
    });

    test('gói đổ chuông cầu nối: thông báo toàn màn hình mang mã doanh nghiệp, Nghe / Từ chối / bấm thân đều giữ mã (đi nguồn cầu nối)', () {
      final push = CallPushIncoming.tryParse(_incoming(tenant: 'CTY-B'))!;
      expect((push.connect, push.tenantCode, push.title), (true, 'cty-b', 'Chị Hoa đang gọi'));
      expect(push.body, 'Cuộc gọi thoại đến · Công ty B');
      expect(push.body, isNot(contains('web hoặc máy tính')));
      final payload = CallNotificationPayload(kind: 'incoming', callId: push.callId, caller: push.callerLabel, tenantCode: push.tenantCode).encode();
      for (final action in [null, kCallActionAccept, kCallActionDecline]) {
        final intent = CallLaunchIntent.fromNotification(payload, action)!;
        expect((intent.callId, intent.tenantCode), ('call-1', 'cty-b'));
      }
      expect(CallLaunchIntent.fromNotification(payload, kCallActionAccept)!.action, CallNotificationAction.accept);
      // Bấm banner của hệ thống (iOS: máy chủ không gửi VoIP cho phiên cầu nối, chỉ FCM): mở màn nghe của đúng nguồn.
      final tap = CallLaunchIntent.fromPushData(_incoming(tenant: 'CTY-B'))!;
      expect((tap.action, tap.tenantCode, tap.caller), (CallNotificationAction.open, 'cty-b', 'Chị Hoa'));
      // Cuộc gọi nội bộ: không mang mã (nguồn mặc định).
      final internal = CallNotificationPayload(kind: 'incoming', callId: 'c2').encode();
      expect(CallLaunchIntent.fromNotification(internal, null)!.tenantCode, '');
      expect(internal, isNot(contains('tenantCode')));
    });

    test('Từ chối ở isolate nền: REST cầu nối connect-partner/<mã-dn>/calls (cùng hậu tố với /api/connect/v1/calls)', () {
      expect(connectPartnerCallRoot('CTY-B'), '/api/realtime/v1/connect-partner/cty-b/calls');
    });

    test('danh sách doanh nghiệp cầu nối lưu chung cho isolate nền / native (khoá connect_partner_call_tenants_v1)', () async {
      await PartnerCallTenantsStore.remember({'CTY-B': 'Công ty B', 'cty-c': ''});
      await PartnerCallTenantsStore.remember({'cty-b': ''});
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(kPartnerCallTenantsKey), isNotNull);
      expect(await PartnerCallTenantsStore.read(reload: true), {'cty-b': 'Công ty B', 'cty-c': ''});
      await PartnerCallTenantsStore.clear();
      expect(await PartnerCallTenantsStore.read(), isEmpty);
      expect(parsePartnerCallTenants('hỏng'), isEmpty);
    });

    test('ConnectPartnerPush: đăng ký push ghi danh sách (kèm tên), vào doanh nghiệp mới thêm vào, đăng xuất ERP xoá', () async {
      final mock = MockConnectPartnerRepository()..tenantList = [const ConnectPartnerTenant(tenantCode: 'cty-b', tenantName: 'Công ty B', customerId: 'cu-1')];
      final push = ConnectPartnerPush(repository: () => mock, platform: 'android');
      await push.registerAll('tok-1');
      expect(await PartnerCallTenantsStore.read(), {'cty-b': 'Công ty B'});
      await push.registerTenant('CTY-D', tenantName: 'Công ty D');
      expect(await PartnerCallTenantsStore.read(), {'cty-b': 'Công ty B', 'cty-d': 'Công ty D'});
      await push.unregisterAll();
      expect(await PartnerCallTenantsStore.read(), isEmpty);
    });

    test('NotificationRouter: thông báo thường cũ (payload connect.partner.call, bản trước) vẫn mở khung chat phía khách của doanh nghiệp đó', () async {
      await PartnerCallTenantsStore.remember(_tenants);
      ConnectPartnerLinkInbox.pending.value = null;
      TestAuth(staff: true);
      NotificationRouter.handleAppNotificationTap({'type': 'connect.partner.call', 'tenantCode': 'cty-b', 'conversationId': 'conv-9'});
      for (var i = 0; i < 20 && ConnectPartnerLinkInbox.pending.value == null; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      final t = ConnectPartnerLinkInbox.take()!;
      expect((t.isInvite, t.tenantCode, t.conversationId), (false, 'cty-b', 'conv-9'));
    });

    test('phiên nhân viên khi app đang mở: mọi connect.call.* là cuộc gọi cầu nối (đổ chuông qua nguồn cầu nối, không qua nguồn nội bộ)', () {
      expect(isPartnerConnectCallPush(_incoming(), customerSession: false), isTrue);
      expect(isPartnerConnectCallPush(_incoming(), customerSession: true), isFalse);
    });
  });
}
