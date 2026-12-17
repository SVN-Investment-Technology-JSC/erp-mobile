// Port spec web: maintenance occurrence-rules.spec.ts, maintenance-messages.spec.ts và cách màn Bảo trì mở phiếu từ
// liên kết `#history/<id>`.
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/maintenance/domain/maintenance_occurrence.dart';

MaintOccurrence _occ({
  String status = 'planned',
  String kind = 'preventive',
  String dueAt = '2026-12-10T08:00:00',
  String? completedAt,
  Map<String, dynamic>? procedure,
  String? procedureInstanceId,
  String? procedureInstanceCode,
  String? completionMode,
  String? createdByName,
  String? assigneeName,
}) =>
    MaintOccurrence.fromJson({
      'id': 'occ-1',
      'kind': kind,
      'title': 'Kiểm tra máy biến áp',
      'assetCode': 'MBA-01',
      'dueAt': dueAt,
      'priority': 'High',
      'status': status,
      'createdAt': '2026-12-01T08:00:00',
      'completedAt': ?completedAt,
      'procedure': ?procedure,
      'procedureInstanceId': ?procedureInstanceId,
      'procedureInstanceCode': ?procedureInstanceCode,
      'completionMode': ?completionMode,
      'createdByName': ?createdByName,
      'assigneeName': ?assigneeName,
    });

Map<String, dynamic> _proc(String status, {String? step, int? done, int? total, int attempt = 1, String? reason}) => {
      'attempt': attempt,
      'instanceId': 'pi-1',
      'instanceCode': 'QT-0001',
      'status': status,
      'currentStepName': ?step,
      'checklistDone': ?done,
      'checklistTotal': ?total,
      'stepsDone': 1,
      'stepsTotal': 3,
      'rejectionReason': ?reason,
      'updatedAt': '2026-12-02T00:00:00Z',
    };

void main() {
  group('maintenanceHistoryHashTarget', () {
    test('lấy id phiếu từ hash lịch sử', () {
      expect(maintenanceHistoryHashTarget('/modules/maintenance#history/occ-1'), 'occ-1');
      expect(maintenanceHistoryHashTarget('#history/a%2Fb'), 'a/b');
    });

    test('hash khác hoặc thiếu id thì không mở phiếu', () {
      expect(maintenanceHistoryHashTarget('/modules/maintenance#history'), isNull);
      expect(maintenanceHistoryHashTarget('/modules/maintenance#history/'), isNull);
      expect(maintenanceHistoryHashTarget('/modules/maintenance#occurrences/occ-1'), isNull);
      expect(maintenanceHistoryHashTarget('/modules/maintenance'), isNull);
    });
  });

  group('MaintOccurrence.fromJson', () {
    test('đọc phiếu và hồ sơ Quy trình', () {
      final o = _occ(procedure: _proc('running', step: 'Thực hiện', done: 1, total: 3));
      expect(o.assetLabel, 'MBA-01');
      expect(o.procedure?.instanceCode, 'QT-0001');
      expect(o.procedure?.checklistTotal, 3);
      expect(MaintOccurrence.fromJson({'id': 'x', 'assetName': 'Máy A', 'assetCode': 'A'}).assetLabel, 'Máy A (A)');
    });
  });

  group('MaintRules', () {
    test('phiếu không gắn quy trình: hoàn thành được ngay', () {
      final o = _occ();
      expect(MaintRules.canCompleteNow(o), isTrue);
      expect(MaintRules.completionBlock(o), MaintCompletionBlock.none);
      expect(MaintRules.completionBlockText(o), isNull);
      expect(MaintRules.describeNextStep(o).key, 'maintenance.occ.next_planned');
    });

    test('hồ sơ đang chạy chặn hoàn thành; quản trị đóng tay được', () {
      final o = _occ(status: 'generated', procedure: _proc('running', step: 'Duyệt', done: 1, total: 2));
      expect(MaintRules.completionBlock(o), MaintCompletionBlock.running);
      expect(MaintRules.canCompleteNow(o), isFalse);
      expect(MaintRules.canOverrideComplete(o, true), isTrue);
      expect(MaintRules.canOverrideComplete(o, false), isFalse);
      final text = MaintRules.completionBlockText(o)!;
      expect(text.key, 'maintenance.occ.block_running_step_checklist');
      expect(text.args['step'], 'Duyệt');
      expect(text.args['done'], 1);
      expect(text.args['total'], 2);
    });

    test('hồ sơ bị từ chối: gửi lại quy trình, kèm lý do', () {
      final o = _occ(status: 'in_progress', procedure: _proc('rejected', reason: ' Thiếu biên bản ', attempt: 2));
      expect(MaintRules.canResubmit(o), isTrue);
      expect(MaintRules.rejectionReason(o), 'Thiếu biên bản');
      expect(MaintRules.completionBlock(o), MaintCompletionBlock.rejected);
      final chips = MaintRules.procedureChips(o);
      expect(chips.first.tone, 'red');
      expect(chips.last.parts.single.key, 'maintenance.occ.chip_attempt');
    });

    test('phiếu đã đóng thì không còn việc gì', () {
      final o = _occ(
        status: 'completed',
        completedAt: '2026-12-12T10:00:00',
        completionMode: 'procedure',
        procedure: _proc('rejected'),
      );
      expect(MaintRules.isOpen(o), isFalse);
      expect(MaintRules.canResubmit(o), isFalse);
      expect(MaintRules.canAssign(o, true), isFalse);
      expect(MaintRules.completionBlock(o), MaintCompletionBlock.none);
      expect(MaintRules.describeNextStep(o).key, 'maintenance.occ.next_completed_procedure');
      final done = MaintRules.describeCompletion(o)!;
      expect(done.late, isTrue);
      expect(done.text.args['n'], 2);
    });

    test('thử lại tạo phiếu chỉ khi lỗi và chưa có hồ sơ', () {
      expect(MaintRules.canRetryDispatch(_occ(status: 'failed')), isTrue);
      expect(MaintRules.canRetryDispatch(_occ(status: 'failed', procedureInstanceCode: 'QT-1')), isFalse);
      expect(MaintRules.canRetryDispatch(_occ(status: 'planned')), isFalse);
      expect(MaintRules.describeNextStep(_occ(status: 'failed')).key, 'maintenance.occ.next_failed_retry');
    });

    test('hạn xử lý bằng lời', () {
      final now = DateTime(2026, 12, 8, 15);
      expect(MaintRules.describeDue(_occ(dueAt: '2026-12-08T01:00:00'), now)?.text.key, 'maintenance.occ.due_today');
      expect(MaintRules.describeDue(_occ(dueAt: '2026-12-09T23:00:00'), now)?.text.key, 'maintenance.occ.due_tomorrow');
      final later = MaintRules.describeDue(_occ(dueAt: '2026-12-13T00:00:00'), now)!;
      expect(later.text.key, 'maintenance.occ.due_remaining');
      expect(later.text.args['n'], 5);
      final overdue = MaintRules.describeDue(_occ(dueAt: '2026-12-05T00:00:00'), now)!;
      expect(overdue.late, isTrue);
      expect(overdue.text.args['n'], 3);
      expect(MaintRules.describeDue(_occ(dueAt: ''), now), isNull);
    });

    test('mốc thời gian dựng từ phiếu', () {
      final o = _occ(kind: 'incident', status: 'failed', createdByName: 'An', assigneeName: 'Bình');
      final keys = MaintRules.describeTimeline(o).map((e) => e.text.key).toList();
      expect(keys, [
        'maintenance.occ.tl_incident_by',
        'maintenance.occ.tl_assigned',
        'maintenance.occ.tl_procedure_failed',
      ]);
    });
  });

  group('describeDispatchFailure', () {
    test('các lý do quen thuộc', () {
      expect(describeDispatchFailure(null), isEmpty);
      expect(describeDispatchFailure('Procedure API trả về 409: Quy trình chưa được công bố.').single.key,
          'maintenance.occ.dispatch_unpublished');
      expect(describeDispatchFailure('Procedure API trả về 403').single.key, 'maintenance.occ.dispatch_forbidden');
      expect(describeDispatchFailure('Procedure API trả về 404').single.key, 'maintenance.occ.dispatch_not_found');
      expect(describeDispatchFailure('Procedure API trả về 503').single.key, 'maintenance.occ.dispatch_busy');
      expect(describeDispatchFailure('Procedure API trả về 422: Thiếu người duyệt').single.args['detail'],
          'Thiếu người duyệt');
      expect(describeDispatchFailure('fetch failed').single.key, 'maintenance.occ.dispatch_network');
      expect(describeDispatchFailure('Lý do tự viết').single.args['text'], 'Lý do tự viết');
    });

    test('đang thử lại: thêm câu lượt thử', () {
      final parts = describeDispatchFailure('Đang thử lại (2/5): fetch failed');
      expect(parts.map((p) => p.key), ['maintenance.occ.dispatch_retrying', 'maintenance.occ.dispatch_network']);
      expect(parts.first.args, {'n': '2', 'total': '5'});
    });
  });

  group('tệp đính kèm', () {
    test('kiểm tra đuôi và dung lượng như web', () {
      expect(checkMaintenanceAttachment('anh.JPG', 1000), isNull);
      expect(checkMaintenanceAttachment('bao-cao.exe', 10)?.key, 'maintenance.occ.attach_bad_type');
      expect(checkMaintenanceAttachment('video.mp4', 26 * 1024 * 1024)?.key, 'maintenance.occ.attach_too_large');
      expect(maintenanceAttachmentContentType('a.docx'),
          'application/vnd.openxmlformats-officedocument.wordprocessingml.document');
      expect(maintenanceAttachmentContentType('khong-duoi'), 'application/octet-stream');
      expect(formatMaintenanceFileSize(2048), '2.0 KB');
      expect(formatMaintenanceFileSize(3 * 1024 * 1024), '3.0 MB');
    });
  });

  test('quyền đọc từ workspace', () {
    final p = MaintPermissions.fromWorkspace({
      'permissions': {'canManageOccurrences': true, 'canDeleteAttachments': true},
    });
    expect(p.canManageOccurrences, isTrue);
    expect(p.canDeleteAttachments, isTrue);
    expect(p.canOverrideOccurrences, isFalse);
    expect(MaintPermissions.fromWorkspace(null).canManageOccurrences, isFalse);
  });
}
