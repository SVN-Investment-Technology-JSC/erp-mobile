import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/notifications/data/services/notification_target.dart';

/// Thông báo `hrm.request.edited_after_approval` (mẫu máy chủ: category `request-status`, sourceType
/// `hrm_request_edited_after_approval`, sourceId `<mã đơn>:<mã sự kiện>`, deepLink do HRM tính sẵn).
Map<String, dynamic> edited(String deepLink, {String sourceId = 'r-7:evt-1'}) => {
      'type': 'notification.created',
      'module': 'hrm',
      'category': 'request-status',
      'sourceType': 'hrm_request_edited_after_approval',
      'targetId': sourceId,
      'deepLink': deepLink,
      'webLink': NotificationTargetResolver.resolveWebLink(deepLink) ?? '',
    };

void main() {
  test('chủ đơn: /modules/hrm/requests?request=ID mở Đơn của tôi đúng đơn (không dính mã sự kiện)', () {
    final data = edited('/modules/hrm/requests?request=r-7');
    for (final d in [data, Map.of(data)..remove('webLink')]) {
      final t = NotificationTargetResolver.resolve(d);
      expect(t.kind, NotificationTargetKind.hrmMyRequest);
      expect(t.id, 'r-7');
      expect(t.adjust, isNull);
    }
  });

  test('người duyệt: /modules/hrm/approvals?request=ID mở Duyệt đơn đúng đơn', () {
    final data = edited('/modules/hrm/approvals?request=r-8');
    for (final d in [data, Map.of(data)..remove('webLink')]) {
      final t = NotificationTargetResolver.resolve(d);
      expect(t.kind, NotificationTargetKind.hrmApproval);
      expect(t.id, 'r-8');
    }
  });

  test('thiếu ?request= vẫn mở Đơn của tôi và không bị hiểu là đơn điều chỉnh', () {
    final t = NotificationTargetResolver.resolve(edited('/modules/hrm/requests'));
    expect(t.kind, NotificationTargetKind.hrmMyRequest);
    expect(t.adjust, isNull);
  });
}
