import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/connect/data/connect_link_router.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_links.dart';
import 'package:power_quality_analysis/features/notifications/data/services/notification_target.dart';

/// Thông báo mới 29/12 của chat với khách: nhân viên `connect.staff.notice` kind `add_people_request` / `reminder` (chuông + FCM
/// `notification.created`, deepLink `/connect/<id>`), khách `connect.notice` kind `reminder` (FCM của doanh nghiệp, mở `/<mã-dn>/chat/<id>`).
void main() {
  group('nhân viên: connect.staff.notice mở đúng hội thoại', () {
    for (final kind in ['add_people_request', 'reminder']) {
      test('kind $kind: /connect/<id> → Khách hàng, đúng hội thoại', () {
        final data = <String, dynamic>{
          'type': 'notification.created',
          'module': 'chat',
          'category': 'customer-chat',
          'sourceType': 'connect_staff_notice',
          'targetId': '$kind:g-1',
          'deepLink': '/connect/g-1',
        };
        // Không bị hiểu nhầm là thông báo của doanh nghiệp mình là khách (không có mã doanh nghiệp).
        expect(ConnectLink.fromPushData(data), isNull);
        final t = NotificationTargetResolver.resolve(data);
        expect(t.kind, NotificationTargetKind.connectCustomers);
        expect(t.id, 'g-1');
      });
    }
  });

  group('khách / tài khoản ERP làm khách: connect.notice kind reminder mở hội thoại', () {
    final data = <String, dynamic>{
      'type': 'connect.notice',
      'module': 'connect',
      'kind': 'reminder',
      'tenantCode': 'cong-ty-b',
      'conversationId': 'c-7',
      'deepLink': '/cong-ty-b/chat/c-7',
    };

    test('đọc ra đúng doanh nghiệp + hội thoại', () {
      final link = ConnectLink.fromPushData(data)!;
      expect(link.tenantCode, 'cong-ty-b');
      expect(link.conversationId, 'c-7');
    });

    test('phiên nhân viên: mở khung phía khách của doanh nghiệp đó', () {
      final target = ConnectLinkRouter.partnerTargetOf(ConnectLink.fromPushData(data)!);
      expect(target, isNotNull);
      expect(target!.isInvite, isFalse);
      expect(target.tenantCode, 'cong-ty-b');
      expect(target.conversationId, 'c-7');
    });
  });
}
