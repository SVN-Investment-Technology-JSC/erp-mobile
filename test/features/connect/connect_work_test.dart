import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_work.dart';
import 'package:power_quality_analysis/features/maintenance/domain/maintenance_occurrence.dart';
import 'package:power_quality_analysis/features/maintenance/domain/maintenance_plan.dart';

ConnectWorkCapabilities caps({List<ConnectWorkKind> allowed = ConnectWorkKind.values, bool suggest = true}) => ConnectWorkCapabilities.fromJson({
  'enabled': true,
  'kinds': [for (final k in ConnectWorkKind.values) {'kind': k.name, 'allowed': allowed.contains(k), 'reason': null}],
  'readableKinds': [for (final k in ConnectWorkKind.values) k.name],
  'settings': {'suggestEnabled': suggest, 'ticketChat': true},
  'canConfigure': false,
  'tenantName': 'SAVINA',
});

void main() {
  group('Gợi ý theo từ khoá (web suggestWorkKind)', () {
    test('tin sự cố của mẫu màn 15 → Maintenance (gấp trước), có cả loại khác khớp', () {
      final s = suggestWorkKind('Máy ép số 3 dừng đột ngột, báo lỗi E42, cần xử lý gấp!')!;
      expect(s.kind, ConnectWorkKind.maintenance);
      expect(s.keyword, 'dừng');
      expect(s.kinds.first, ConnectWorkKind.maintenance);
    });

    test('gõ không dấu vẫn khớp; có dấu thì "lời" không khớp "lỗi"', () {
      expect(suggestWorkKind('may ep bi loi roi anh oi')?.kind, ConnectWorkKind.maintenance);
      expect(suggestWorkKind('Cảm ơn lời khuyên của anh'), isNull);
    });

    test('"xin lỗi" không bị gợi ý thành sự cố; khớp nguyên từ ("nhờ" không khớp "nhờn")', () {
      expect(suggestWorkKind('Em xin lỗi vì trả lời muộn'), isNull);
      expect(suggestWorkKind('Dầu này hơi nhờn tay'), isNull);
      expect(suggestWorkKind('Anh nhờ em gửi lại nhé')?.kind, ConnectWorkKind.task);
    });

    test('hoá đơn / hóa đơn (hai kiểu đặt dấu) đều ra Invoice', () {
      expect(suggestWorkKind('Gửi giúp em hóa đơn tháng 11')?.kind, ConnectWorkKind.invoice);
      expect(suggestWorkKind('Gửi giúp em hoá đơn tháng 11')?.kind, ConnectWorkKind.invoice);
    });

    test('chỉ gợi ý tin chữ của KHÁCH, loại được phép, chưa biến thành gì, gợi ý bật', () {
      const body = 'Máy dừng rồi anh';
      expect(connectMessageSuggestion(body: body, fromCustomer: true, isText: true, caps: caps()), ConnectWorkKind.maintenance);
      expect(connectMessageSuggestion(body: body, fromCustomer: false, isText: true, caps: caps()), isNull);
      expect(connectMessageSuggestion(body: body, fromCustomer: true, isText: true, caps: caps(), linked: true), isNull);
      expect(connectMessageSuggestion(body: body, fromCustomer: true, isText: true, caps: caps(suggest: false)), isNull);
      expect(connectMessageSuggestion(body: body, fromCustomer: true, isText: true, caps: null), isNull);
      // Không được tạo Maintenance mà tin cũng khớp Task ("nhờ") → gợi ý Task.
      expect(
        connectMessageSuggestion(body: 'Máy dừng, nhờ anh xem', fromCustomer: true, isText: true, caps: caps(allowed: const [ConnectWorkKind.task])),
        ConnectWorkKind.task,
      );
    });
  });

  group('DTO (cùng hợp đồng web connect-work.ts)', () {
    test('capabilities: loại được phép theo thứ tự chuẩn, lọc "Tạo ticket từ chat"', () {
      final c = caps(allowed: const [ConnectWorkKind.support, ConnectWorkKind.task, ConnectWorkKind.maintenance]);
      expect(c.allowedKinds(), [ConnectWorkKind.task, ConnectWorkKind.maintenance, ConnectWorkKind.support]);
      expect(c.allowedKinds(connectTicketKinds), [ConnectWorkKind.maintenance, ConnectWorkKind.support]);
      expect(c.tenantName, 'SAVINA');
      expect(c.settings.keywords[ConnectWorkKind.maintenance], contains('dừng'));
    });

    test('draft sự cố: thiết bị, người xử lý rảnh/bận, SLA theo mức', () {
      final d = ConnectWorkDraft.fromJson({
        'kind': 'maintenance',
        'conversationId': 'c1',
        'source': {'id': 'm1', 'body': 'Máy ép số 3 dừng', 'senderName': 'Chị Lan', 'senderType': 'customer', 'createdAt': '2026-12-23T02:12:00Z', 'attachments': [{'id': 'a1', 'fileName': 'loi.jpg', 'contentType': 'image/jpeg', 'sizeBytes': 10, 'isImage': true}]},
        'customer': {'accountId': 'acc', 'name': 'Nhà máy Minh Phát', 'crmCustomerId': 'crm-1'},
        'title': 'Máy ép số 3 dừng',
        'description': 'Máy ép số 3 dừng\n\nTừ chat với Chị Lan',
        'maintenance': {
          'tenantName': 'SAVINA',
          'assets': [{'code': 'MAC-0103', 'name': 'Máy ép #3 – Line B'}],
          'assetDirectoryAvailable': true,
          'assignees': [{'userId': 'u1', 'name': 'KS. Dũng', 'open': 0, 'free': true}, {'userId': 'u2', 'name': 'KS. Thành', 'open': 2, 'free': false}],
          'slaEnabled': true,
          'sla': {'Emergency': {'responseMinutes': 30, 'resolveMinutes': 240}, 'High': {'responseMinutes': 60, 'resolveMinutes': 480}},
          'suggestedPriority': 'Emergency',
        },
        'warnings': ['Kho chưa phản hồi'],
      });
      expect(d.source!.attachments.single.isImage, isTrue);
      expect(d.customerName, 'Nhà máy Minh Phát');
      final m = d.maintenance!;
      expect(m.suggestedPriority, ConnectIncidentPriority.emergency);
      expect(m.assignees.first.free, isTrue);
      expect(m.slaOf(ConnectIncidentPriority.emergency).resolveMinutes, 240);
      // Mức máy chủ không gửi: mặc định như web.
      expect(m.slaOf(ConnectIncidentPriority.normal).responseMinutes, 240);
      expect(d.warnings, ['Kho chưa phản hồi']);
    });

    test('POST work: khối riêng của loại nằm dưới khoá = loại, bỏ trường null', () {
      final body = const ConnectWorkCreateBody(
        kind: ConnectWorkKind.maintenance,
        conversationId: 'c1',
        messageId: 'm1',
        title: 'Máy ép #3',
        details: {'assetCode': null, 'assetLabel': 'Máy ép #3', 'priority': 'Emergency', 'assigneeId': 'u1', 'slaResponseMinutes': 30, 'slaResolveMinutes': 240},
      ).toJson();
      expect(body['kind'], 'maintenance');
      expect(body['messageId'], 'm1');
      expect((body['maintenance'] as Map)['priority'], 'Emergency');
      expect(body.containsKey('description'), isFalse);
      expect(const ConnectWorkCreateBody(kind: ConnectWorkKind.project, conversationId: 'c1').toJson().containsKey('messageId'), isFalse);
    });

    test('Hub: "!" khi khẩn cấp/quá hạn chưa xong, lên đầu; dòng phụ "Đang xử lý · Dũng"; đếm theo loại', () {
      final page = ConnectWorkLinkPage.fromJson({
        'items': [
          {'id': 'l1', 'kind': 'task', 'icon': 'check-circle', 'recordId': 'r1', 'code': 'TASK-771', 'title': 'Gửi báo giá', 'conversationId': 'c1', 'createdAt': '2026-12-23T03:00:00Z', 'urgent': false, 'overdue': false, 'done': false},
          {'id': 'l2', 'kind': 'maintenance', 'icon': 'wrench', 'recordId': 'r2', 'code': 'MT-0381', 'title': 'Máy ép #3', 'statusLabel': 'Đang xử lý', 'ownerName': 'Dũng', 'conversationId': 'c1', 'messageId': 'm1', 'ticketConversationId': 't1', 'createdAt': '2026-12-23T01:00:00Z', 'urgent': true, 'done': false},
          {'id': 'l3', 'kind': 'support', 'recordId': 'r3', 'title': 'Hỏi bảo hành', 'conversationId': 'c1', 'createdAt': '2026-12-23T02:00:00Z', 'overdue': true, 'done': true},
        ],
        'counts': {'task': 4, 'maintenance': 2, 'support': 5},
        'total': 11,
        'nextBefore': 'cursor',
      });
      expect(page.counts[ConnectWorkKind.task], 4);
      expect(page.counts[ConnectWorkKind.invoice], 0);
      expect(page.nextBefore, 'cursor');
      final rows = sortHubRows(page.items);
      expect(rows.map((l) => l.id), ['l2', 'l1', 'l3']);
      expect(workLinkNeedsAttention(rows.first), isTrue);
      expect(workLinkNeedsAttention(page.items[2]), isFalse, reason: 'đã xong thì không "!"');
      expect(workLinkSubtitle(rows.first), 'Đang xử lý · Dũng');
      expect(page.items[2].icon, 'headphones', reason: 'thiếu icon thì theo loại');
      expect(workCountLabel(ConnectWorkKind.maintenance, 1), 'Ticket: 1');
      expect(workCountLabel(ConnectWorkKind.task, 2), 'Task: 2');
    });
  });

  group('Phiếu sự cố trong chat', () {
    final now = DateTime.utc(2026, 12, 23, 9, 0);
    test('SLA còn / quá hạn như mẫu "SLA còn 3h12"', () {
      expect(slaRemainingText('2026-12-23T12:12:00Z', now: now), 'SLA còn 3h12');
      expect(slaRemainingText('2026-12-23T09:45:00Z', now: now), 'SLA còn 45 phút');
      expect(slaRemainingText('2026-12-23T08:35:00Z', now: now), 'Quá hạn SLA 25 phút');
      expect(slaRemainingText('2026-12-25T11:00:00Z', now: now), 'SLA còn 2 ngày 2h');
      expect(slaRemainingText('2026-12-23T12:12:00Z', now: now, done: true), isNull);
      expect(slaRemainingText(null, now: now), isNull);
      expect(maintSlaText('2026-12-23T12:12:00Z', now: now), 'SLA còn 3h12');
    });

    test('giai đoạn Tiếp nhận → Điều người → Đang xử lý → Nghiệm thu', () {
      String states(List<ConnectTicketStage> s) => s.map((x) => x.state[0]).join();
      expect(states(maintenanceTicketStages(status: 'generated')), 'dctt');
      expect(states(maintenanceTicketStages(status: 'in_progress', assigneeName: 'KS. Dũng')), 'ddct');
      expect(states(maintenanceTicketStages(status: 'completed', assigneeName: 'KS. Dũng')), 'dddc');
      expect(states(maintenanceTicketStages(status: 'completed', assigneeName: 'KS. Dũng', acceptanceDecision: 'accepted')), 'dddd');
      expect(maintenanceTicketStages(status: 'generated').map((s) => s.label), ['Tiếp nhận', 'Điều người', 'Đang xử lý', 'Nghiệm thu']);
    });

    test('chữ SLA của form: "30 phút · Hạn xử lý 4 giờ"', () {
      expect('${slaMinutesText(30)} · Hạn xử lý ${slaMinutesText(240)}', '30 phút · Hạn xử lý 4 giờ');
      expect(slaMinutesText(90), '1 giờ 30 phút');
    });
  });

  group('Bảo trì: Khẩn cấp, SLA, check-in', () {
    MaintOccurrence occ(Map<String, dynamic> extra) => MaintOccurrence.fromJson({
      'id': 'o1', 'kind': 'incident', 'title': 'Máy ép #3', 'assetCode': 'MAC-0103', 'dueAt': '', 'priority': 'Emergency', 'status': 'in_progress', 'createdAt': '', ...extra,
    });

    test('đọc chat phiếu, SLA, check-in, nghiệm thu', () {
      final o = occ({
        'connect': {'conversationId': 't1', 'messageId': 'm1'},
        'crmCustomerId': 'crm-1',
        'slaResponseDueAt': '2026-12-23T09:30:00Z',
        'slaResolveDueAt': '2026-12-23T13:00:00Z',
        'checkedInAt': '2026-12-23T09:20:00Z',
        'checkInNote': 'Line B',
        'acceptance': {'decision': 'rejected', 'note': 'Còn rò dầu', 'byName': 'Chị Lan', 'at': '2026-12-23T12:00:00Z'},
        'assigneeId': 'U-1',
      });
      expect(o.connectConversationId, 't1');
      expect(o.checkInNote, 'Line B');
      expect(o.acceptance!.accepted, isFalse);
      expect(o.hasCustomerPanel, isTrue);
      expect(o.canCheckIn(userId: 'u-1', canManage: false), isTrue, reason: 'người được giao (không phân biệt hoa thường)');
      expect(o.canCheckIn(userId: 'u-2', canManage: false), isFalse);
      expect(o.canCheckIn(userId: 'u-2', canManage: true), isTrue);
      expect(occ({'status': 'completed', 'assigneeId': 'u-1'}).canCheckIn(userId: 'u-1', canManage: true), isFalse);
      expect(occ({}).hasCustomerPanel, isFalse, reason: 'sự cố thường không có phần Khách hàng & SLA');
    });

    test('gấp trước: Khẩn cấp > Cao > Thường > Thấp', () {
      final sorted = ['Low', 'Normal', 'Emergency', 'High', 'x']..sort((a, b) => maintPriorityUrgency(a) - maintPriorityUrgency(b));
      expect(sorted.first, 'Emergency');
      expect(sorted[1], 'High');
      expect(sorted.last, 'Low');
      expect(maintPriorities, ['Emergency', 'High', 'Normal', 'Low']);
      expect(priorityRank('Emergency') > priorityRank('High'), isTrue);
    });
  });
}
