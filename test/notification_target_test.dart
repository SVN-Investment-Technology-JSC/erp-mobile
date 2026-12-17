import 'package:power_quality_analysis/features/notifications/data/services/notification_target.dart';
import 'package:flutter_test/flutter_test.dart';

/// Payload FCM như máy chủ gửi (`fcm-dispatcher.ts`): webLink là `notificationDeepLink(deepLink)` của máy chủ.
/// Bản ghi chuông không có webLink: [bell] bỏ webLink để bộ phân tích tự đổi như web.
Map<String, dynamic> push({
  required String module,
  required String category,
  required String sourceType,
  required String sourceId,
  required String deepLink,
}) =>
    {
      'type': 'notification.created',
      'module': module,
      'category': category,
      'sourceType': sourceType,
      'targetId': sourceId,
      'deepLink': deepLink,
      'webLink': NotificationTargetResolver.resolveWebLink(deepLink) ?? '',
    };

Map<String, dynamic> bell(Map<String, dynamic> payload) => Map.of(payload)..remove('webLink');

NotificationTarget resolve(Map<String, dynamic> data) => NotificationTargetResolver.resolve(data);

void main() {
  group('resolveWebLink (web notificationDeepLink)', () {
    test('phiếu lương sang trang Hồ sơ › Phiếu lương', () {
      expect(NotificationTargetResolver.resolveWebLink('/hrm/payslips/ps-1'),
          '/modules/hrm/profile?view=payslips&selected=ps-1');
    });
    test('vật tư sang Tồn kho', () {
      expect(NotificationTargetResolver.resolveWebLink('/inventory/materials/m-1'), '/modules/inventory#stock/m-1');
    });
    test('lịch giữ nguyên truy vấn', () {
      expect(NotificationTargetResolver.resolveWebLink('/calendar?dispatch=d-1&at=2026-12-05T01:00:00Z'),
          '/calendar?dispatch=d-1&at=2026-12-05T01:00:00Z');
    });
    test('đường dẫn lạ/không an toàn trả null', () {
      expect(NotificationTargetResolver.resolveWebLink('//evil.com/x'), isNull);
      expect(NotificationTargetResolver.resolveWebLink('/foo/bar'), isNull);
      expect(NotificationTargetResolver.resolveWebLink('/settings/modules'), '/applications');
    });
  });

  group('HRM', () {
    test('hrm.payslip.published mở đúng phiếu (FCM và chuông)', () {
      final p = push(
          module: 'hrm', category: 'payslip', sourceType: 'hrm_payslip', sourceId: 'ps-9', deepLink: '/hrm/payslips/ps-9');
      for (final data in [p, bell(p)]) {
        final t = resolve(data);
        expect(t.kind, NotificationTargetKind.payslip);
        expect(t.id, 'ps-9');
      }
    });
    test('link phiếu lương cũ /modules/hrm/payslips?selected=', () {
      final t = resolve({'webLink': '/modules/hrm/payslips?selected=ps-3'});
      expect(t.kind, NotificationTargetKind.payslip);
      expect(t.id, 'ps-3');
    });
    test('link mới /modules/hrm/profile?view=payslips&selected= (liên kết mở app)', () {
      final t = resolve({'deepLink': '/modules/hrm/profile?view=payslips&selected=ps-4'});
      expect(t.kind, NotificationTargetKind.payslip);
      expect(t.id, 'ps-4');
    });
    test('hrm.approval.requested mở Duyệt đơn đúng đơn', () {
      final t = resolve(push(
          module: 'hrm',
          category: 'approval',
          sourceType: 'hrm_approval',
          sourceId: 'r-1',
          deepLink: '/modules/hrm/approvals?request=r-1'));
      expect(t.kind, NotificationTargetKind.hrmApproval);
      expect(t.id, 'r-1');
    });
    test('hrm.request.comment.mentioned (người duyệt) giữ comment', () {
      final t = resolve(push(
          module: 'hrm',
          category: 'request-comment',
          sourceType: 'hrm_request_comment_mention',
          sourceId: 'c-1',
          deepLink: '/modules/hrm/approvals?request=r-2&comment=c-1'));
      expect(t.kind, NotificationTargetKind.hrmApproval);
      expect(t.id, 'r-2');
      expect(t.commentId, 'c-1');
    });
    test('hrm.request.status-changed mở Đơn của tôi đúng đơn', () {
      final t = resolve(push(
          module: 'hrm',
          category: 'request-status',
          sourceType: 'hrm_request',
          sourceId: 'r-3',
          deepLink: '/hrm/requests/r-3'));
      expect(t.kind, NotificationTargetKind.hrmMyRequest);
      expect(t.id, 'r-3');
    });
    test('hrm.request.comment.to-requester mở Đơn của tôi', () {
      final t = resolve(push(
          module: 'hrm',
          category: 'request-comment',
          sourceType: 'hrm_request_comment',
          sourceId: 'c-2',
          deepLink: '/modules/hrm/requests?request=r-4&comment=c-2'));
      expect(t.kind, NotificationTargetKind.hrmMyRequest);
      expect(t.id, 'r-4');
    });
    test('hrm.request.adjustment_requested mở form điều chỉnh', () {
      final t = resolve(push(
          module: 'hrm',
          category: 'assignment',
          sourceType: 'hrm_request',
          sourceId: 'r-5:adjustment',
          deepLink: '/modules/hrm/requests?adjust=leave:r-5'));
      expect(t.kind, NotificationTargetKind.hrmMyRequest);
      expect(t.adjust, 'leave:r-5');
      expect(t.id, 'r-5');
    });
    test('hrm.secondment.updated mở đúng lệnh', () {
      final t = resolve(push(
          module: 'hrm',
          category: 'request-status',
          sourceType: 'hrm_secondment',
          sourceId: 'o-1:ev-1',
          deepLink: '/modules/hrm/secondments?order=o-1'));
      expect(t.kind, NotificationTargetKind.hrmSecondment);
      expect(t.id, 'o-1');
    });
  });

  group('Kho', () {
    test('inventory.stock.low mở vật tư', () {
      final t = resolve(push(
          module: 'inventory',
          category: 'low-stock',
          sourceType: 'inventory_material',
          sourceId: 'alert-1',
          deepLink: '/inventory/materials/m-7'));
      expect(t.kind, NotificationTargetKind.inventoryStock);
      expect(t.id, 'm-7');
    });
    test('inventory.document.pending-approval (category approval) không bị mở nhầm sang HRM', () {
      final t = resolve(push(
          module: 'inventory',
          category: 'approval',
          sourceType: 'inventory_stock_document',
          sourceId: 'd-1:e',
          deepLink: '/modules/inventory#stock/movements/d-1'));
      expect(t.kind, NotificationTargetKind.inventoryMovements);
      expect(t.id, 'd-1');
    });
    test('inventory.stocktake.pending', () {
      final t = resolve(push(
          module: 'inventory',
          category: 'stocktake',
          sourceType: 'inventory_stocktake',
          sourceId: 's-1:e',
          deepLink: '/modules/inventory#stock/stocktakes'));
      expect(t.kind, NotificationTargetKind.inventoryStock);
      expect(t.view, 'stocktakes');
      expect(t.id, isNull);
    });
    test('#stock/<tab con> không bị hiểu là id mặt hàng', () {
      final t = resolve({'module': 'inventory', 'webLink': '/modules/inventory#stock/goods'});
      expect(t.kind, NotificationTargetKind.inventoryStock);
      expect(t.id, isNull);
      expect(t.view, 'goods');
    });
    test('inventory.return-request.created → Yêu cầu xuất', () {
      final t = resolve(push(
          module: 'inventory',
          category: 'task',
          sourceType: 'inventory_stock_document',
          sourceId: 'd-2:e',
          deepLink: '/modules/inventory#issue-requests'));
      expect(t.kind, NotificationTargetKind.inventoryMovements);
      expect(t.view, 'requests');
    });
  });

  group('CRM', () {
    test('crm.receivable-adjustment.approval-requested → #tasks/<id>', () {
      final t = resolve(push(
          module: 'crm',
          category: 'approval',
          sourceType: 'crm_receivable_adjustment',
          sourceId: 'a-1:x:e',
          deepLink: '/modules/crm#tasks/a-1'));
      expect(t.kind, NotificationTargetKind.crm);
      expect(t.link, '/modules/crm#tasks/a-1');
    });
    test('crm.quote.approval-requested giữ hoa thường của id', () {
      final t = resolve(push(
          module: 'crm', category: 'approval', sourceType: 'crm_quote', sourceId: 'Q:1', deepLink: '/modules/crm#quotes/QabC'));
      expect(t.kind, NotificationTargetKind.crm);
      expect(t.link, '/modules/crm#quotes/QabC');
    });
    test('CRM không có hash → trang mặc định', () {
      final t = resolve({'module': 'crm', 'deepLink': '/modules/crm'});
      expect(t.kind, NotificationTargetKind.crm);
      expect(t.link, isNull);
    });
  });

  group('Mạng nội bộ', () {
    test('social.report.created ngoài nhóm → Chờ duyệt › Báo cáo, đúng báo cáo', () {
      final t = resolve(push(
          module: 'social',
          category: 'moderation',
          sourceType: 'social_report',
          sourceId: 'rp-1',
          deepLink: '/modules/social/pending?tab=reports&report=rp-1'));
      expect(t.kind, NotificationTargetKind.socialPending);
      expect(t.view, 'reports');
      expect(t.reportId, 'rp-1');
    });
    test('social.report.created trong nhóm', () {
      final t = resolve(push(
          module: 'social',
          category: 'moderation',
          sourceType: 'social_report',
          sourceId: 'rp-2',
          deepLink: '/modules/social/groups/g-1/reports?report=rp-2'));
      expect(t.kind, NotificationTargetKind.socialGroup);
      expect(t.id, 'g-1');
      expect(t.view, 'reports');
      expect(t.reportId, 'rp-2');
    });
    test('social.post.moderated bị từ chối → thẻ Bị từ chối', () {
      final t = resolve(push(
          module: 'social',
          category: 'moderation',
          sourceType: 'social_post_moderated',
          sourceId: 'p-1:e',
          deepLink: '/modules/social/pending?tab=rejected'));
      expect(t.kind, NotificationTargetKind.socialPending);
      expect(t.view, 'rejected');
    });
    test('social.comment.created mở bài kèm bình luận', () {
      final t = resolve(push(
          module: 'social',
          category: 'comment',
          sourceType: 'social_comment',
          sourceId: 'p-2',
          deepLink: '/modules/social/posts/p-2/comments/c-9'));
      expect(t.kind, NotificationTargetKind.socialPost);
      expect(t.id, 'p-2');
      expect(t.openComments, isTrue);
    });
    test('social.post.pending → Chờ duyệt', () {
      final t = resolve(push(
          module: 'social',
          category: 'moderation',
          sourceType: 'social_post_pending',
          sourceId: 'p-3:e',
          deepLink: '/modules/social/pending'));
      expect(t.kind, NotificationTargetKind.socialPending);
      expect(t.view, isNull);
    });
    test('social.group.join.requested', () {
      final t = resolve(push(
          module: 'social',
          category: 'group',
          sourceType: 'social_group',
          sourceId: 'g-2',
          deepLink: '/modules/social/groups/g-2/requests'));
      expect(t.kind, NotificationTargetKind.socialGroup);
      expect(t.view, 'requests');
    });
  });

  group('Tài liệu công ty', () {
    test('link thư mục Tài liệu công ty của Trợ lý mở màn Tài liệu', () {
      final t = resolve({'webLink': '/modules/shared#library/folder-7'});
      expect(t.kind, NotificationTargetKind.sharedLibrary);
      expect(t.link, '/modules/shared#library/folder-7');
    });

    test('liên kết Kho NAS (dán trong chat) mở màn Kho NAS, không nhầm thành Tài liệu công ty', () {
      const link = '/modules/shared/nas?share=SAVINA&path=01.%20H%E1%BB%A2P%20%C4%90%E1%BB%92NG/H%C4%90%2001.pdf';
      final t = resolve({'webLink': link, 'deepLink': link});
      expect(t.kind, NotificationTargetKind.sharedNas);
      expect(t.link, link);
      expect(resolve({'webLink': '/modules/shared/nas/?share=X'}).kind, NotificationTargetKind.sharedNas);
      // Tiền tố giống nhưng không phải trang Kho NAS.
      expect(resolve({'webLink': '/modules/shared/nasx?share=X'}).kind, NotificationTargetKind.sharedLibrary);
    });
  });

  group('Lịch biểu', () {
    test('core.calendar-fleet.dispatched → điều xe đúng lịch', () {
      final t = resolve(push(
          module: 'calendar',
          category: 'calendar',
          sourceType: 'calendar_fleet_dispatch',
          sourceId: 'e-1:dispatched',
          deepLink: '/calendar?dispatch=d-1&at=2026-12-05T01%3A00%3A00.000Z'));
      expect(t.kind, NotificationTargetKind.calendarDispatch);
      expect(t.id, 'd-1');
      expect(t.at, '2026-12-05T01:00:00.000Z');
    });
    test('core.calendar-fleet.trip-notified (tài xế được điều, đổi, huỷ) → mở đúng chuyến; thiếu link dùng data.eventId', () {
      final t = resolve(push(
          module: 'calendar',
          category: 'calendar-fleet',
          sourceType: 'calendar_fleet_trip',
          sourceId: 'd-9:driver:assigned:1',
          deepLink: '/calendar?dispatch=d-9&at=2026-12-05T01%3A00%3A00.000Z'));
      expect(t.kind, NotificationTargetKind.calendarDispatch);
      expect(t.id, 'd-9');
      final noLink = resolve({'module': 'calendar', 'sourceType': 'calendar_fleet_trip', 'deepLink': '/calendar', 'eventId': 'd-10'});
      expect(noLink.kind, NotificationTargetKind.calendarDispatch);
      expect(noLink.id, 'd-10');
    });
    test('core.calendar-fleet.request-notified (đăng ký xe: mới, duyệt, từ chối, trả lại) → mở đúng đăng ký, không mở như chuyến hay lịch', () {
      final t = resolve(push(
          module: 'calendar',
          category: 'calendar-fleet',
          sourceType: 'calendar_fleet_request',
          sourceId: 'r-1:submitted:1',
          deepLink: '/calendar?fleetRequest=r-1'));
      expect(t.kind, NotificationTargetKind.calendarFleetRequest);
      expect(t.id, 'r-1');
      final noLink = resolve({'module': 'calendar', 'sourceType': 'calendar_fleet_request', 'deepLink': '/calendar', 'requestId': 'r-2'});
      expect(noLink.kind, NotificationTargetKind.calendarFleetRequest);
      expect(noLink.id, 'r-2');
      final typeOnly = resolve({'type': 'core.calendar-fleet.request-notified', 'webLink': '/calendar?fleetRequest=r-3'});
      expect(typeOnly.kind, NotificationTargetKind.calendarFleetRequest);
      expect(typeOnly.id, 'r-3');
    });
    test('core.calendar-event.invited → đúng sự kiện và lần lặp', () {
      final t = resolve(push(
          module: 'calendar',
          category: 'calendar',
          sourceType: 'calendar_event',
          sourceId: 'ev-1:invited:x',
          deepLink: '/calendar?event=ev-1&at=2026-12-06T02:00:00Z'));
      expect(t.kind, NotificationTargetKind.calendarEvent);
      expect(t.id, 'ev-1');
      expect(t.at, '2026-12-06T02:00:00Z');
    });
    test('link ?dispatch= thiếu type/sourceType vẫn là điều xe (không mở như lịch thường)', () {
      final t = resolve({'webLink': '/calendar?dispatch=d-2&at=2026-12-07T00:00:00Z', 'targetId': 'd-2:dispatched'});
      expect(t.kind, NotificationTargetKind.calendarDispatch);
      expect(t.id, 'd-2');
    });
    test('điều xe cũ chỉ có /calendar dùng data.eventId', () {
      final t = resolve({
        'module': 'calendar',
        'sourceType': 'calendar_fleet_dispatch',
        'deepLink': '/calendar',
        'eventId': 'd-3',
      });
      expect(t.kind, NotificationTargetKind.calendarDispatch);
      expect(t.id, 'd-3');
    });
    test('core.calendar-event.reminder', () {
      final t = resolve(push(
          module: 'calendar',
          category: 'calendar-reminder',
          sourceType: 'calendar_event',
          sourceId: 'ev-2:reminder:x',
          deepLink: '/calendar?event=ev-2'));
      expect(t.kind, NotificationTargetKind.calendarEvent);
      expect(t.id, 'ev-2');
    });
  });

  group('Quy trình, Tài chính, Bảo trì, Công văn', () {
    test('procedure.assignment.created', () {
      final t = resolve(push(
          module: 'procedure',
          category: 'assignment',
          sourceType: 'procedure_assignment',
          sourceId: 'x',
          deepLink: '/procedures/instances/pi-1'));
      expect(t.kind, NotificationTargetKind.procedure);
      expect(t.id, 'pi-1');
    });
    test('procedure.instance.adjustment_requested', () {
      final t = resolve(push(
          module: 'procedure',
          category: 'assignment',
          sourceType: 'procedure_instance',
          sourceId: 'pi-2:adjustment',
          deepLink: '/modules/procedure?adjustFrom=pi-2#workspace'));
      expect(t.kind, NotificationTargetKind.procedure);
      expect(t.id, 'pi-2');
      expect(t.view, 'adjust');
    });
    test('finance.approval.requested (category approval) mở đúng phiếu', () {
      const id = '0f8fad5b-d9cb-469f-a165-70867728950e';
      final t = resolve(push(
          module: 'finance',
          category: 'approval',
          sourceType: 'finance_voucher',
          sourceId: '$id:ev',
          deepLink: '/modules/finance/payments/$id'));
      expect(t.kind, NotificationTargetKind.financeVoucher);
      expect(t.id, id);
    });
    test('maintenance.occurrence.assigned → Lịch sử, đúng phiếu', () {
      final t = resolve(push(
          module: 'maintenance',
          category: 'assignment',
          sourceType: 'maintenance_occurrence',
          sourceId: 'oc-1:maintenance.occurrence.assigned',
          deepLink: '/maintenance/occurrences/oc-1'));
      expect(t.kind, NotificationTargetKind.maintenance);
      expect(t.view, 'history');
      expect(t.id, 'oc-1');
    });
    test('correspondence.letter.step-assigned (category approval) không bị mở nhầm sang HRM', () {
      final t = resolve(push(
          module: 'correspondence',
          category: 'approval',
          sourceType: 'correspondence_letter',
          sourceId: 'L-1:correspondence.letter.step-assigned:e',
          deepLink: '/modules/correspondence#letters/L-1'));
      expect(t.kind, NotificationTargetKind.correspondence);
      expect(t.id, 'L-1');
    });
    test('correspondence.letter.commented (category comment) không bị mở nhầm sang Workspace', () {
      final t = resolve(push(
          module: 'correspondence',
          category: 'comment',
          sourceType: 'correspondence_letter',
          sourceId: 'L-2:x:e',
          deepLink: '/modules/correspondence'));
      expect(t.kind, NotificationTargetKind.correspondence);
      expect(t.id, 'L-2');
    });
  });

  group('Workspace, chat, ứng dụng', () {
    test('workspace.work-item.assigned', () {
      final t = resolve(push(
          module: 'workspace',
          category: 'assignment',
          sourceType: 'workspace_work_item',
          sourceId: 'w-1',
          deepLink: '/modules/workspace?project=pr-1#projects/work-item/w-1'));
      expect(t.kind, NotificationTargetKind.workspace);
      expect(t.view, 'work-item');
      expect(t.projectId, 'pr-1');
      expect(t.id, 'w-1');
    });
    test('workspace.standalone-task.review-requested (category approval) → Việc, không sang HRM', () {
      final t = resolve(push(
          module: 'workspace',
          category: 'approval',
          sourceType: 'workspace_standalone_task',
          sourceId: 't-1:e',
          deepLink: '/modules/workspace#tasks/t-1'));
      expect(t.kind, NotificationTargetKind.workspace);
      expect(t.view, 'task');
      expect(t.id, 't-1');
    });
    test('workspace.calendar-event.scheduled', () {
      final t = resolve(push(
          module: 'workspace',
          category: 'calendar',
          sourceType: 'workspace_calendar_event',
          sourceId: 'c-1',
          deepLink: '/modules/workspace?project=pr-2#projects/calendar/c-1'));
      // module 'workspace' nhưng category 'calendar': link Workspace quyết định (không phải Lịch biểu lõi).
      expect(t.kind, NotificationTargetKind.workspace);
      expect(t.view, 'calendar');
      expect(t.id, 'c-1');
    });
    test('workspace.project.completed', () {
      final t = resolve(push(
          module: 'workspace',
          category: 'project',
          sourceType: 'workspace_project',
          sourceId: 'pr-3',
          deepLink: '/workspace/projects/pr-3'));
      expect(t.kind, NotificationTargetKind.workspace);
      expect(t.view, 'project');
      expect(t.projectId, 'pr-3');
    });
    test('workspace.mention.created (link mới #my-work/mention)', () {
      final t = resolve(push(
          module: 'workspace',
          category: 'mention',
          sourceType: 'workspace_chat_message',
          sourceId: 'm-1',
          deepLink: '/workspace/chat/k-1?message=m-1'));
      expect(t.kind, NotificationTargetKind.workspaceMention);
      expect(t.messageId, 'm-1');
    });
    test('workspace.chat.message.created → chat công việc', () {
      final t = resolve(push(
          module: 'workspace',
          category: 'comment',
          sourceType: 'workspace_chat_message',
          sourceId: 'm-2',
          deepLink: '/dashboard#chat/work/w-9'));
      expect(t.kind, NotificationTargetKind.workChat);
      expect(t.id, 'w-9');
    });
    test('core.chat.reminder.due → chat nội bộ', () {
      final t = resolve(push(
          module: 'chat', category: 'chat-reminder', sourceType: 'chat_reminder', sourceId: 'x:y', deepLink: '/chat/cv-1'));
      expect(t.kind, NotificationTargetKind.coreChat);
      expect(t.id, 'cv-1');
    });
    test('platform.entitlement.changed → Ứng dụng', () {
      final t = resolve(push(
          module: 'identity',
          category: 'entitlement',
          sourceType: 'platform_entitlement',
          sourceId: 'x',
          deepLink: '/settings/modules'));
      expect(t.kind, NotificationTargetKind.applications);
    });
    test('không nhận ra → trung tâm thông báo', () {
      expect(resolve({'module': 'unknown', 'deepLink': '/xyz'}).kind, NotificationTargetKind.notificationCenter);
    });
  });

  group('cuộc gọi nhỡ (FCM call.missed)', () {
    test('bấm thông báo mở đúng hội thoại theo deepLink/conversationId', () {
      final data = {
        'type': 'call.missed',
        'callId': 'c9',
        'conversationId': 'conv-1',
        'fromUserId': 'u-bob',
        'fromName': 'Bob',
        'media': 'video',
        'deepLink': '/chat/conv-1',
        'webLink': '/dashboard#chat/conv-1',
      };
      final target = resolve(data);
      expect(target.kind, NotificationTargetKind.coreChat);
      expect(target.id, 'conv-1');
    });

    test('thiếu conversationId vẫn mở được từ deepLink', () {
      final target = resolve({'type': 'call.missed', 'callId': 'c9', 'deepLink': '/chat/conv-2'});
      expect(target.kind, NotificationTargetKind.coreChat);
      expect(target.id, 'conv-2');
    });
  });
}
