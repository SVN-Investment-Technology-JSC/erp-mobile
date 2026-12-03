import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/hrm/secondments/data/hrm_secondment_api.dart';
import 'package:power_quality_analysis/features/workspace/data/datasources/workspace_chat_inbox_api.dart';
import 'package:power_quality_analysis/features/chat/data/models/chat_models.dart';
import 'package:power_quality_analysis/features/hrm/data/models/hrm_models.dart';
import 'package:power_quality_analysis/features/notifications/data/models/notification_models.dart';
import 'package:power_quality_analysis/features/auth/presentation/providers/auth_provider.dart';
import 'package:power_quality_analysis/features/notifications/presentation/providers/notification_provider.dart';
import 'package:power_quality_analysis/features/notifications/data/services/notification_router.dart';

void main() {
  group('Cluster 1 — Auth cookie & token expiry helpers', () {
    test('extractCookieValue and extractCsrf parse cookie pairs', () {
      const cookies = 'ep_access=jwt123; ep_csrf=csrf_abc; ep_access_expiry=1900000000000';
      expect(AuthProvider.extractCsrf(cookies), 'csrf_abc');
      expect(AuthProvider.extractCookieValue(cookies, 'ep_access'), 'jwt123');
      expect(AuthProvider.extractAccessExpiryMs(cookies), 1900000000000);
    });

    test('isAccessTokenExpiringSoon triggers within 5 minutes of expiry', () {
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      final farCookies = 'ep_access_expiry=${nowMs + 10 * 60 * 1000}';
      final soonCookies = 'ep_access_expiry=${nowMs + 3 * 60 * 1000}';
      final expiredCookies = 'ep_access_expiry=${nowMs - 1000}';

      expect(AuthProvider.isAccessTokenExpiringSoon(farCookies), isFalse);
      expect(AuthProvider.isAccessTokenExpiringSoon(soonCookies), isTrue);
      expect(AuthProvider.isAccessTokenExpiringSoon(expiredCookies), isTrue);
    });
  });

  group('Cluster 2 — Deep-link routing & realtime toast flag', () {
    test('extractWorkspaceChatId & extractCoreChatId do not confuse #chat/work/<id>', () {
      const workLink = '/dashboard#chat/work/wi-abc-123';
      expect(NotificationRouter.extractWorkspaceChatId(workLink), 'wi-abc-123');
      expect(NotificationRouter.extractCoreChatId(workLink), isNull);

      expect(NotificationRouter.extractCoreChatId('/chat/conv-99'), 'conv-99');
      expect(NotificationRouter.extractCoreChatId('/dashboard#chat/conv-88'), 'conv-88');
    });

    test('shouldShowRealtimeToast respects toastEnabled: false', () {
      expect(NotificationProvider.shouldShowRealtimeToast({'toastEnabled': false}), isFalse);
      expect(NotificationProvider.shouldShowRealtimeToast({'toast_enabled': false}), isFalse);
      expect(
        NotificationProvider.shouldShowRealtimeToast({
          'notification': {'toastEnabled': false},
        }),
        isFalse,
      );
      expect(NotificationProvider.shouldShowRealtimeToast({'title': 'Hi'}), isTrue);
    });

    test('formatCategoryLabel supports workspace chat reminders & secondments', () {
      expect(
        NotificationRecord.formatCategoryLabel('workspace.chat.reminder.due'),
        'Nhắc hẹn trao đổi công việc',
      );
      expect(
        NotificationRecord.formatCategoryLabel('hrm.secondment'),
        'Điều động nhân viên',
      );
    });
  });

  group('Cluster 3 — Core Chat @all, canManage & org units', () {
    test('kChatMentionAllId matches server zero UUID', () {
      expect(kChatMentionAllId, '00000000-0000-0000-0000-000000000000');
    });

    test('ChatConversation parses canManage for company channel', () {
      final conv = ChatConversation.fromJson({
        'id': 'company',
        'kind': 'company',
        'title': 'Savina Nội bộ',
        'canManage': true,
        'createdAt': '2026-12-02T00:00:00Z',
      });
      expect(conv.kind, 'company');
      expect(conv.canManage, isTrue);
      expect(conv.title, 'Savina Nội bộ');
    });

    test('ChatOrgUnit parses member ids from objects and strings', () {
      final unit = ChatOrgUnit.fromJson({
        'id': 'dept-1',
        'name': 'Phòng Kỹ thuật',
        'members': [
          {'userId': 'u-1'},
          {'id': 'u-2'},
          'u-3',
        ],
      });
      expect(unit.name, 'Phòng Kỹ thuật');
      expect(unit.memberIds, ['u-1', 'u-2', 'u-3']);
    });
  });

  group('Cluster 4 — Workspace Chat project channel & reminders', () {
    test('WorkspaceChatInboxItem formats kind=project title and alias', () {
      final projItem = WorkspaceChatInboxItem.fromJson({
        'channelId': 'ch-1',
        'kind': 'project',
        'workItemId': 'proj-1',
        'projectId': 'proj-1',
        'projectCode': 'DA-001',
        'projectName': 'Triển khai ERP',
        'mentionsMe': true,
      });
      expect(projItem.isProject, isTrue);
      expect(projItem.mentionsMe, isTrue);
      expect(projItem.displayTitle, 'Trao đổi chung · Triển khai ERP');

      final aliased = WorkspaceChatInboxItem.fromJson({
        'channelId': 'ch-2',
        'kind': 'project',
        'workItemId': 'proj-1',
        'projectId': 'proj-1',
        'projectName': 'Triển khai ERP',
        'alias': 'Nhóm dự án chính',
      });
      expect(aliased.displayTitle, 'Nhóm dự án chính');
    });

    test('WorkspaceChatInboxProject and WorkspaceChatReminder parse cleanly', () {
      final proj = WorkspaceChatInboxProject.fromJson({'id': 'p1', 'code': 'DA-1', 'name': 'ERP'});
      expect(proj.label, 'DA-1 · ERP');

      final rem = WorkspaceChatReminder.fromJson({
        'id': 'r1',
        'entityType': 'project',
        'entityId': 'p1',
        'title': 'Họp giao ban',
        'remindAt': '2026-12-05T09:00:00Z',
        'scope': 'channel',
      });
      expect(rem.entityType, 'project');
      expect(rem.scope, 'channel');
    });
  });

  group('Cluster 5 — HRM QLTT approval rules & Secondment orders', () {
    test('canCurrentUserApprove enforces QLTT & approve.all rules', () {
      final item = HrmRequestItem(
        id: 'req-1',
        type: HrmRequestType.leave,
        title: 'Nghỉ phép',
        employeeId: 'emp-1',
        employeeName: 'Nguyễn A',
        employeeCode: 'NV001',
        department: 'Kỹ thuật',
        requestDate: DateTime(2026, 12, 3),
        reason: 'Việc riêng',
        status: HrmRequestStatus.pending,
        actingManagerUserId: 'u-qltt',
      );

      // QLTT được duyệt
      expect(
        item.canCurrentUserApprove(currentUserId: 'u-qltt', hasApproveAll: false, hasApprove: true),
        isTrue,
      );
      // Quản lý cũ không được duyệt khi đang có QLTT khác
      expect(
        item.canCurrentUserApprove(currentUserId: 'u-old-mgr', hasApproveAll: false, hasApprove: true),
        isFalse,
      );
      // HCNS có quyền duyệt toàn tenant vẫn duyệt được
      expect(
        item.canCurrentUserApprove(currentUserId: 'u-hr', hasApproveAll: true, hasApprove: false),
        isTrue,
      );
      // Đơn đã duyệt thì không hiện nút duyệt
      final approved = item.copyWith(status: HrmRequestStatus.approved);
      expect(
        approved.canCurrentUserApprove(currentUserId: 'u-qltt', hasApproveAll: true, hasApprove: true),
        isFalse,
      );
    });

    test('HrmSecondmentOrder computes EXPIRED for past EFFECTIVE orders', () {
      final past = HrmSecondmentOrder.fromJson({
        'id': 's1',
        'employeeUserId': 'u1',
        'actingManagerUserId': 'u2',
        'fromDate': '2025-01-01',
        'toDate': '2025-01-15',
        'status': 'EFFECTIVE',
      });
      expect(past.displayStatus, 'EXPIRED');
      expect(past.statusLabel, 'Hết hiệu lực');

      final future = HrmSecondmentOrder.fromJson({
        'id': 's2',
        'employeeUserId': 'u1',
        'actingManagerUserId': 'u2',
        'fromDate': '2026-12-01',
        'toDate': '2029-12-31',
        'status': 'EFFECTIVE',
      });
      expect(future.displayStatus, 'EFFECTIVE');
      expect(future.statusLabel, 'Có hiệu lực');
    });

    test('HrmSecondmentProject accepts non-RFC-4122 8-4-4-4-12 hex UUIDs', () {
      expect(
        HrmSecondmentProject.looseUuidPattern.hasMatch('11111111-2222-0000-0000-333333333333'),
        isTrue,
      );
      expect(
        HrmSecondmentProject.looseUuidPattern.hasMatch('not-a-uuid'),
        isFalse,
      );
    });
  });
}
