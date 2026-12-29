import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/call/domain/call_push_logic.dart';
import 'package:power_quality_analysis/features/call/domain/partner_call_notice.dart';
import 'package:power_quality_analysis/features/connect/data/connect_link_router.dart';
import 'package:power_quality_analysis/features/connect/data/connect_partner_push.dart';
import 'package:power_quality_analysis/features/connect/data/mock/mock_connect_partner.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_links.dart';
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

class _Presenter implements PartnerCallPresenter {
  final List<PartnerCallNotice> shown = [];
  final List<String> cancelled = [];
  @override
  Future<void> show(PartnerCallNotice notice) async => shown.add(notice);
  @override
  Future<void> cancel(String callId) async => cancelled.add(callId);
}

const _tenants = {'cty-b': 'Công ty B'};

void main() {
  connectTestSetUpAll();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('cuộc gọi cầu nối (app ở nền / đã tắt): thông báo thường thay màn nghe máy', () {
    test('chỉ gói connect.call.* của doanh nghiệp mình là khách (tài khoản ERP); app khách và cuộc gọi nội bộ giữ đường đổ chuông', () {
      expect(isPartnerCallPushFor(_incoming(), _tenants), isTrue);
      expect(isPartnerCallPushFor(_incoming(tenant: 'CTY-B'), _tenants), isTrue);
      expect(isPartnerCallPushFor({..._incoming(), 'type': 'connect.call.cancelled'}, _tenants), isTrue);
      expect(isPartnerCallPushFor(_incoming(tenant: 'cty-c'), _tenants), isFalse, reason: 'doanh nghiệp của app khách');
      expect(isPartnerCallPushFor({..._incoming(), 'type': 'call.incoming'}, _tenants), isFalse, reason: 'cuộc gọi nội bộ');
      expect(isPartnerCallPushFor(_incoming(), const {}), isFalse, reason: 'chưa là khách qua cầu nối');
    });

    test('đổ chuông → thông báo "<tên> (<công ty>) đang gọi, nghe trên web hoặc máy tính", bấm mở hội thoại cầu nối; huỷ chuông → gỡ thông báo', () async {
      final p = _Presenter();
      expect(await handlePartnerCallPush(_incoming(), tenants: _tenants, presenter: p), isTrue);
      final n = p.shown.single;
      expect(n.body, 'Chị Hoa (Công ty B) đang gọi, nghe trên web hoặc máy tính');
      expect(n.payload, {'type': kPartnerCallNoticeType, 'module': 'connect', 'tenantCode': 'cty-b', 'conversationId': 'conv-9', 'callId': 'call-1'});
      expect(n.id, partnerCallNotificationId('call-1'));
      expect(partnerCallNotificationId('call-1'), partnerCallNotificationId('call-1'));
      expect(partnerCallNotificationId('call-1'), isNot(partnerCallNotificationId('call-2')));
      expect(await handlePartnerCallPush({'type': 'connect.call.cancelled', 'callId': 'call-1', 'tenantCode': 'cty-b'}, tenants: _tenants, presenter: p), isTrue);
      expect(p.cancelled, ['call-1']);
      // Bấm thông báo: gói mở hội thoại phía khách của doanh nghiệp B (không phải màn cuộc gọi).
      final link = ConnectLink.fromPushData(Map<String, dynamic>.from(n.payload))!;
      final target = ConnectLinkRouter.partnerTargetOf(link)!;
      expect((target.isInvite, target.tenantCode, target.conversationId), (false, 'cty-b', 'conv-9'));
    });

    test('không phải doanh nghiệp cầu nối: trả false (bộ đổ chuông cũ xử lý); tên doanh nghiệp lấy từ danh sách khi gói thiếu', () async {
      final p = _Presenter();
      expect(await handlePartnerCallPush(_incoming(tenant: 'cty-c'), tenants: _tenants, presenter: p), isFalse);
      expect(await handlePartnerCallPush({..._incoming(), 'type': 'call.incoming'}, tenants: _tenants, presenter: p), isFalse);
      expect(p.shown, isEmpty);
      final noBusiness = {..._incoming()}..remove('businessName');
      expect(partnerCallNoticeOf(noBusiness, _tenants)!.body, 'Chị Hoa (Công ty B) đang gọi, nghe trên web hoặc máy tính');
      // App đang mở ở phiên nhân viên: mọi gói connect.call.* đều qua cầu nối, kể cả khi danh sách chưa kịp lưu.
      expect(partnerCallNoticeOf(_incoming(tenant: 'cty-z'), const {}, assumePartner: true)!.tenantCode, 'cty-z');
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

    test('bấm banner của hệ thống (iOS, chữ của máy chủ) ở doanh nghiệp cầu nối: đổi thành gói mở hội thoại; doanh nghiệp khác thì không', () {
      final r = partnerCallTapRedirect(_incoming(tenant: 'CTY-B'), _tenants)!;
      expect((r['type'], r['tenantCode'], r['conversationId']), (kPartnerCallNoticeType, 'cty-b', 'conv-9'));
      expect(partnerCallTapRedirect(_incoming(tenant: 'cty-c'), _tenants), isNull);
    });

    test('NotificationRouter: bấm thông báo cuộc gọi cầu nối mở khung chat phía khách của doanh nghiệp đó', () async {
      await PartnerCallTenantsStore.remember(_tenants);
      ConnectPartnerLinkInbox.pending.value = null;
      TestAuth(staff: true);
      NotificationRouter.handleAppNotificationTap(_incoming());
      for (var i = 0; i < 20 && ConnectPartnerLinkInbox.pending.value == null; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      final t = ConnectPartnerLinkInbox.take()!;
      expect((t.isInvite, t.tenantCode, t.conversationId), (false, 'cty-b', 'conv-9'));
      // Thông báo thường của app (payload connect.partner.call) đi cùng đường.
      NotificationRouter.handleAppNotificationTap({'type': kPartnerCallNoticeType, 'tenantCode': 'cty-b', 'conversationId': 'conv-9'});
      for (var i = 0; i < 20 && ConnectPartnerLinkInbox.pending.value == null; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      expect(ConnectPartnerLinkInbox.take()?.conversationId, 'conv-9');
    });

    test('phiên nhân viên khi app đang mở: mọi connect.call.* là cuộc gọi cầu nối (không đổ chuông nội bộ)', () {
      expect(isPartnerConnectCallPush(_incoming(), customerSession: false), isTrue);
      expect(isPartnerConnectCallPush(_incoming(), customerSession: true), isFalse);
    });
  });
}
