// Port spec web: maintenance schedule-rules.spec.ts, matrix-draft.spec.ts, occurrence-rules.spec.ts (tiến độ quy trình),
// cùng cách màn Bảo trì nạp lịch sử phân trang phía máy chủ.
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/maintenance/domain/maintenance_plan.dart';
import 'package:power_quality_analysis/features/maintenance/presentation/widgets/maintenance_matrix_controller.dart';
import 'package:power_quality_analysis/features/maintenance/presentation/widgets/maintenance_ui.dart';

MaintSchedule _sched({
  String status = 'active',
  String frequency = 'month',
  String priority = 'Normal',
  String? pausedReason,
  String? procedureId,
  String? assigneeId,
  String? nextDueAt,
  String assetCode = 'MBA-01',
}) =>
    MaintSchedule.fromJson({
      'id': 's1',
      'code': 'LBT-0001',
      'title': 'Bảo trì MBA',
      'assetCode': assetCode,
      'frequency': frequency,
      'priority': priority,
      'status': status,
      'startDate': '2026-11-01',
      'pausedReason': pausedReason,
      'procedureDefinitionId': procedureId,
      'assigneeId': assigneeId,
      'nextDueAt': nextDueAt,
    });

const _published = MaintProcedureEntry(definitionId: 'p1', code: 'QT-01', name: 'Bảo dưỡng', status: 'published');
const _archived = MaintProcedureEntry(definitionId: 'p2', code: 'QT-02', name: 'Cũ', status: 'archived');

List<String> _walk(String start, String unit, int count, int steps, [int? anchor]) {
  var due = DateTime.parse('${start}T00:00:00.000Z').subtract(const Duration(hours: 7));
  final out = <String>[];
  for (var i = 0; i < steps; i++) {
    due = addCycle(due, unit, count, anchor);
    out.add(due.toUtc().add(const Duration(hours: 7)).toIso8601String().substring(0, 10));
  }
  return out;
}

void main() {
  group('Danh mục tần suất', () {
    test('đọc catalog.frequency từ settings, thiếu thì dùng 5 mặc định', () {
      final list = parseFrequencyCatalog({
        'catalog.frequency': {
          'value': {
            'options': [
              {'code': 'month', 'label': 'Tháng', 'intervalUnit': 'month', 'intervalCount': 1, 'sortOrder': 3, 'isActive': true},
              {'code': 'half', 'label': '6 tháng', 'intervalUnit': 'month', 'intervalCount': 6, 'sortOrder': 1, 'isActive': false},
            ],
          },
        },
      });
      expect(list.map((e) => e.code), ['month', 'half']);
      // Chỉ tần suất đang bật mới chọn được cho lịch mới.
      expect(selectableFrequencies(list).map((e) => e.code), ['month']);
      expect(parseFrequencyCatalog(null), isEmpty);
      expect(selectableFrequencies(const []).map((e) => e.code), ['day', 'week', 'month', 'quarter', 'year']);
    });

    test('tra tần suất: đã tắt vẫn có, mã lạ hiện nguyên mã', () {
      final lookup = makeFrequencyLookup(const [
        MaintFrequency(code: 'half', label: '6 tháng', intervalUnit: 'month', intervalCount: 6, sortOrder: 1, isActive: false),
      ]);
      final half = lookup('half');
      expect(half.active, isFalse);
      expect(half.known, isTrue);
      expect(half.cycle?.key, 'maintenance.plan.cycle_many_month');
      expect(half.cycle?.args['n'], 6);
      expect(lookup('week').cycle?.key, 'maintenance.plan.cycle_one_week');
      final unknown = lookup('zzz');
      expect(unknown.known, isFalse);
      expect(unknown.label, 'zzz');
    });
  });

  group('Ngày đến hạn (khớp máy chủ next-due)', () {
    test('cộng chu kỳ, tháng ngắn lấy ngày cuối tháng', () {
      expect(_walk('2026-11-29', 'week', 2, 1), ['2026-12-13']);
      expect(_walk('2026-11-15', 'month', 3, 1), ['2027-02-15']);
      expect(_walk('2026-11-29', 'month', 3, 1), ['2027-02-28']);
      expect(_walk('2026-11-29', 'year', 1, 1), ['2027-11-29']);
      expect(upcomingDueDates('2026-11-29', 'month', 1), ['2026-11-29', '2026-12-29', '2027-01-29']);
      expect(upcomingDueDates('', 'month', 1), isEmpty);
    });

    test('giữ ngày neo: 31/01 → 28/02 → 31/03 → 30/04', () {
      expect(upcomingDueDates('2027-01-31', 'month', 1, take: 5), ['2027-01-31', '2027-02-28', '2027-03-31', '2027-04-30', '2027-05-31']);
      expect(upcomingDueDates('2026-11-30', 'month', 3), ['2026-11-30', '2027-02-28', '2027-05-30']);
      expect(_walk('2026-01-31', 'month', 1, 5, 31), ['2026-02-28', '2026-03-31', '2026-04-30', '2026-05-31', '2026-06-30']);
      expect(_walk('2028-01-31', 'month', 1, 2, 31), ['2028-02-29', '2028-03-31']);
    });

    test('29/02, tuần, ngày, count sai, ngày neo ngoài 1..31', () {
      expect(upcomingDueDates('2028-02-29', 'year', 1, take: 5), ['2028-02-29', '2029-02-28', '2030-02-28', '2031-02-28', '2032-02-29']);
      expect(upcomingDueDates('2028-02-29', 'week', 1, take: 2), ['2028-02-29', '2028-03-07']);
      expect(_walk('2026-02-27', 'day', 3, 2), ['2026-03-02', '2026-03-05']);
      expect(_walk('2026-12-30', 'week', 2, 1), ['2027-01-13']);
      expect(_walk('2026-01-10', 'month', 0, 1, 10), ['2026-02-10']);
      expect(_walk('2026-01-20', 'month', 1, 1, 0), ['2026-02-20']);
      expect(_walk('2026-01-20', 'month', 1, 1, 40), ['2026-02-20']);
    });

    test('hạn lưu 00:00 hoặc 07:00 giờ Việt Nam đều không lệch ngày', () {
      expect(addCycle(DateTime.parse('2026-01-30T17:00:00.000Z'), 'month', 1, 31).toUtc().toIso8601String(), '2026-02-27T17:00:00.000Z');
      expect(addCycle(DateTime.parse('2026-01-31T00:00:00.000Z'), 'month', 1, 31).toUtc().toIso8601String(), '2026-02-28T00:00:00.000Z');
    });

    test('ngày bắt đầu đã qua dời tới mốc chu kỳ sắp tới (không sinh bù)', () {
      expect(firstDueOnOrAfter('2026-10-05', 'week', 1, '2026-11-29'), '2026-11-30');
      expect(firstDueOnOrAfter('2026-10-05', 'week', 1, '2026-11-30'), '2026-11-30');
      expect(firstDueOnOrAfter('2026-11-20', 'day', 3, '2026-11-30'), '2026-12-02');
      expect(firstDueOnOrAfter('2026-01-31', 'month', 1, '2026-11-29'), '2026-11-30');
      expect(firstDueOnOrAfter('2026-01-31', 'month', 1, '2026-12-01'), '2026-12-31');
      expect(firstDueOnOrAfter('2024-02-29', 'year', 1, '2026-11-29'), '2027-02-28');
      expect(firstDueOnOrAfter('abc', 'week', 1, '2026-11-29'), isNull);
    });

    test('kiểm tra ngày YYYY-MM-DD', () {
      expect(isValidDayISO('2026-12-05'), isTrue);
      expect(isValidDayISO('2026-02-30'), isFalse);
      expect(isValidDayISO('05/12/2026'), isFalse);
      expect(isValidDayISO(null), isFalse);
      expect(todayLocalISO(DateTime(2026, 1, 5)), '2026-01-05');
    });
  });

  group('Lịch: quy quy trình, trạng thái, hạn', () {
    test('tình trạng quy trình gắn với lịch', () {
      final catalog = [_published, _archived];
      expect(procedureHealth(_sched(), catalog), 'none');
      expect(procedureHealth(_sched(procedureId: 'p1'), catalog), 'ok');
      expect(procedureHealth(_sched(procedureId: 'p2'), catalog), 'archived');
      expect(procedureHealth(_sched(procedureId: 'zz'), catalog), 'missing');
      expect(procedureHealth(_sched(procedureId: 'p1', status: 'paused', pausedReason: 'PROCEDURE_ENTITLEMENT_DISABLED'), catalog), 'module_off');
      expect(needsProcedureRepick('archived'), isTrue);
      expect(needsProcedureRepick('module_off'), isFalse);
      expect(hasProcedureProblem('module_off'), isTrue);
      expect(hasProcedureProblem('ok'), isFalse);
    });

    test('chọn quy trình: chỉ bản đang công bố', () {
      final catalog = [_published, _archived];
      expect(describeProcedureChoice('p1', catalog), isNull);
      expect(describeProcedureChoice('', catalog), isNull);
      expect(describeProcedureChoice('p2', catalog)?.key, 'maintenance.plan.choice_archived');
      expect(describeProcedureChoice('p2', catalog)?.args['code'], 'QT-02');
      expect(describeProcedureChoice('zz', catalog)?.key, 'maintenance.plan.choice_missing');
      expect(isProcedureUsable('p1', catalog), isTrue);
      expect(isProcedureUsable('p2', catalog), isFalse);
      expect(publishedProcedures(catalog).map((e) => e.code), ['QT-01']);
    });

    test('trạng thái hiển thị và lý do tạm dừng', () {
      expect(describeScheduleStatus(_sched(), 'none').tone, 'running');
      expect(describeScheduleStatus(_sched(status: 'draft'), 'none').note?.key, 'maintenance.plan.note_draft');
      expect(describeScheduleStatus(_sched(status: 'paused', pausedReason: 'ASSET_DISPOSED'), 'none').note?.key, 'maintenance.plan.note_paused_disposed');
      expect(describeScheduleStatus(_sched(status: 'paused', pausedReason: 'PROCEDURE_DEFINITION_UNAVAILABLE'), 'ok').note?.key,
          'maintenance.plan.note_paused_def_ok');
      expect(describeScheduleStatus(_sched(status: 'paused', pausedReason: 'PROCEDURE_DEFINITION_UNAVAILABLE'), 'archived').note?.key,
          'maintenance.plan.note_paused_def');
      expect(describeScheduleStatus(_sched(status: 'paused'), 'none').note, isNull);
    });

    test('hạn kế tiếp bằng lời', () {
      final now = DateTime(2026, 12, 5, 9);
      String key(MaintSchedule s) => describeScheduleDue(s, now).text.key;
      expect(key(_sched(status: 'paused')), 'maintenance.plan.due_untracked');
      expect(key(_sched(status: 'draft')), 'maintenance.plan.due_untracked');
      expect(key(_sched()), 'maintenance.plan.due_unknown');
      final today = describeScheduleDue(_sched(nextDueAt: DateTime(2026, 12, 5).toIso8601String()), now);
      expect(today.text.key, 'maintenance.plan.due_today');
      expect(today.tone, 'soon');
      expect(today.date, '05/12/2026');
      expect(key(_sched(nextDueAt: DateTime(2026, 12, 6).toIso8601String())), 'maintenance.plan.due_tomorrow');
      final late = describeScheduleDue(_sched(nextDueAt: DateTime(2026, 12, 2).toIso8601String()), now);
      expect(late.text.key, 'maintenance.plan.due_overdue');
      expect(late.text.args['n'], 3);
      expect(late.tone, 'late');
      final far = describeScheduleDue(_sched(nextDueAt: DateTime(2026, 12, 20).toIso8601String()), now);
      expect(far.text.args['n'], 15);
      expect(far.tone, 'normal');
      expect(describeScheduleDue(_sched(nextDueAt: DateTime(2026, 12, 10).toIso8601String()), now).tone, 'soon');
      expect(scheduleDueState(_sched(nextDueAt: DateTime(2026, 12, 2).toIso8601String()), now), 'OVERDUE');
      expect(scheduleDueState(_sched(nextDueAt: DateTime(2026, 12, 5).toIso8601String()), now), 'DUE');
      expect(scheduleDueState(_sched(status: 'paused'), now), 'SCHEDULED');
    });

    test('tìm lịch theo mã, thiết bị, quy trình, người phụ trách', () {
      final s = MaintSchedule.fromJson({
        'id': 's1',
        'code': 'LBT-0007',
        'assetCode': 'MBA-01',
        'procedureDefinitionName': 'Bảo dưỡng máy biến áp',
        'assigneeName': 'Nguyễn Văn An',
      });
      final text = maintNormalize(scheduleSearchText(s, 'Máy biến áp 110kV'));
      expect(text.contains('lbt-0007'), isTrue);
      expect(text.contains('may bien ap'), isTrue);
      expect(text.contains('nguyen van an'), isTrue);
      expect(maintNormalize('Đường Đỏ Ơi'), 'duong do oi');
    });
  });

  group('Tạo và sửa lịch', () {
    MaintScheduleErrors check({String asset = 'MBA-01', String frequency = 'month', String start = '2026-12-05', String procedure = '', List<MaintSchedule> schedules = const []}) =>
        validateScheduleDraft(
          assetCode: asset,
          frequency: frequency,
          startDate: start,
          procedureDefinitionId: procedure,
          assetCodes: {'MBA-01', 'MC-901'},
          activeFrequencies: {'month', 'week'},
          frequencyLabel: (c) => c == 'month' ? 'Tháng' : c,
          schedules: schedules,
          procedureCatalog: [_published, _archived],
        );

    test('biểu mẫu hợp lệ không có lỗi', () {
      expect(check(), isEmpty);
    });

    test('thiếu hoặc sai thiết bị, tần suất, ngày', () {
      expect(check(asset: '')['asset']?.key, 'maintenance.plan.err_asset_required');
      expect(check(asset: 'XX')['asset']?.key, 'maintenance.plan.err_asset_unknown');
      expect(check(frequency: '')['frequency']?.key, 'maintenance.plan.err_frequency_required');
      expect(check(frequency: 'year')['frequency']?.key, 'maintenance.plan.err_frequency_required');
      expect(check(start: '')['startDate']?.key, 'maintenance.plan.err_start_required');
      expect(check(start: '2026-02-30')['startDate']?.key, 'maintenance.plan.err_start_invalid');
      expect(check(procedure: 'p2')['procedure']?.key, 'maintenance.plan.choice_archived');
    });

    test('máy chủ chỉ cho một lịch cho mỗi cặp thiết bị và tần suất', () {
      expect(check(schedules: [_sched()])['frequency']?.key, 'maintenance.plan.err_dup_active');
      expect(check(schedules: [_sched(status: 'paused')])['frequency']?.key, 'maintenance.plan.err_dup_paused');
      expect(check(schedules: [_sched(status: 'draft')])['frequency']?.key, 'maintenance.plan.err_dup_draft');
      expect(check(schedules: [_sched(frequency: 'week')]), isEmpty);
      expect(check(schedules: [_sched(assetCode: 'MC-901')]), isEmpty);
    });

    test('nội dung tạo lịch chỉ gửi trường có giá trị', () {
      expect(
        buildCreateScheduleBody(assetCode: 'MBA-01', frequency: 'month', startDate: '2026-12-05', priority: 'High', activate: true),
        {'assetCode': 'MBA-01', 'frequency': 'month', 'startDate': '2026-12-05', 'priority': 'High', 'activate': true},
      );
      final full = buildCreateScheduleBody(
        assetCode: 'MBA-01',
        frequency: 'week',
        startDate: '2026-12-05',
        priority: 'Low',
        activate: false,
        procedureDefinitionId: 'p1',
        assigneeId: 'u1',
        assigneeName: 'An',
      );
      expect(full['procedureDefinitionId'], 'p1');
      expect(full['assigneeId'], 'u1');
      expect(full['assigneeName'], 'An');
      expect(full['activate'], isFalse);
    });

    test('yêu cầu sửa chỉ chứa phần đổi; bật lại đi chung một yêu cầu', () {
      final s = _sched(status: 'paused', procedureId: 'p1', assigneeId: 'u1');
      Map<String, dynamic> patch({String priority = 'Normal', String procedure = 'p1', String assignee = 'u1', bool resume = false}) => buildSchedulePatch(
            s,
            priority: priority,
            procedureDefinitionId: procedure,
            assigneeId: assignee,
            resume: resume,
            memberName: (id) => id == 'u2' ? 'Bình' : null,
          );
      expect(patch(), isEmpty);
      expect(patch(priority: 'High'), {'priority': 'High'});
      expect(patch(procedure: ''), {'procedureDefinitionId': null});
      expect(patch(assignee: ''), {'assigneeId': null, 'assigneeName': null});
      expect(patch(assignee: 'u2'), {'assigneeId': 'u2', 'assigneeName': 'Bình'});
      expect(patch(resume: true, procedure: 'p9'), {'procedureDefinitionId': 'p9', 'status': 'active'});
      // Lịch đang chạy thì "chạy lại" không có nghĩa.
      expect(buildSchedulePatch(_sched(), priority: 'Normal', procedureDefinitionId: '', assigneeId: '', resume: true), isEmpty);
    });
  });

  group('Ma trận', () {
    final matrix = MaintMatrix.fromJson({
      'assetDirectoryAvailable': true,
      'availableAssets': [
        {'code': 'MC-901', 'name': 'Máy cắt 901'},
      ],
      'rows': [
        {
          'asset': {'code': 'MBA-01', 'name': 'Máy biến áp 1', 'orgUnitId': 'u-1', 'taskCount': 4},
          'assigneeId': 'user-1',
          'assigneeName': 'An',
          'priority': 'High',
          'procedureDefinitionId': 'p1',
          'cells': {
            'month': {'scheduleId': 's1', 'status': 'active', 'nextDueAt': '2026-12-20T00:00:00.000Z'},
          },
        },
      ],
      'procedureCatalog': [
        {'definitionId': 'p1', 'code': 'QT-01', 'name': 'Bảo dưỡng', 'status': 'published'},
      ],
    });

    test('đọc ma trận, thiết bị chọn được và tên thiết bị', () {
      expect(matrix.rows.single.asset.taskCount, 4);
      expect(matrix.rows.single.cells['month']?.scheduleId, 's1');
      expect(matrix.scheduleAssets.map((a) => a.code), ['MBA-01', 'MC-901']);
      expect(matrix.assetNames['MC-901'], 'Máy cắt 901');
      expect(matrix.procedureCatalog.single.label, 'QT-01 — Bảo dưỡng');
      expect(MaintMatrix.fromJson({}).assetDirectoryAvailable, isTrue);
      expect(MaintMatrix.fromJson({'assetDirectoryAvailable': false}).assetDirectoryAvailable, isFalse);
    });

    test('bản nháp: bật tắt chu kỳ, so sánh, nội dung lưu', () {
      final row = matrix.rows.single;
      final base = MaintDraft.fromRow(row);
      expect(base.frequencies, {'month'});
      expect(base.sameAs(MaintDraft.fromRow(row)), isTrue);

      final on = base.toggle('week', '2026-12-05');
      expect(on.frequencies, {'month', 'week'});
      expect(on.startDates, {'week': '2026-12-05'});
      expect(on.sameAs(base), isFalse);
      final off = on.toggle('week', '2026-12-05');
      expect(off.sameAs(base), isTrue);
      expect(off.startDates, isEmpty);
      expect(base.toggle('month', '2026-12-05').frequencies, isEmpty);
      expect(isIdleDraft(base.toggle('month', '2026-12-05')), isTrue);

      final entry = buildMatrixEntry('MBA-01', on.copyWith(priority: 'Low', assigneeId: ''), assigneeName: 'An');
      expect(entry['assetCode'], 'MBA-01');
      expect(entry['frequencies'], containsAll(['month', 'week']));
      expect(entry['startDates'], {'week': '2026-12-05'});
      expect(entry['priority'], 'Low');
      expect(entry['assigneeId'], isNull);
      expect(entry['assigneeName'], isNull);
      expect(buildMatrixEntry('MBA-01', base, assigneeName: 'An')['assigneeName'], 'An');
      expect(buildMatrixEntry('MBA-01', base.copyWith(procedureDefinitionId: ''))['procedureDefinitionId'], isNull);
    });

    test('nạp lại ma trận không xoá thay đổi chưa lưu', () {
      final row = matrix.rows.single;
      final ctrl = MatrixDraftController()..sync(matrix.rows);
      expect(ctrl.isDirty(row), isFalse);
      ctrl.mutate(row, (d) => d.toggle('week', '2026-12-05'));
      expect(ctrl.isDirty(row), isTrue);
      expect(ctrl.dirtyRows(matrix.rows), [row]);
      // Máy chủ trả bản mới nhưng chưa đổi gì: giữ bản nháp.
      ctrl.sync(matrix.rows);
      expect(ctrl.draftOf(row).frequencies, {'month', 'week'});
      // Lưu xong: hàng đã có chu kỳ week thì bản nháp trùng bản máy chủ.
      final saved = MaintMatrixRow.fromJson({
        'asset': {'code': 'MBA-01', 'name': 'Máy biến áp 1'},
        'priority': 'High',
        'procedureDefinitionId': 'p1',
        'assigneeId': 'user-1',
        'cells': {
          'month': {'scheduleId': 's1', 'status': 'active'},
          'week': {'scheduleId': 's2', 'status': 'active'},
        },
      });
      ctrl.sync([saved]);
      expect(ctrl.isDirty(saved), isFalse);
      ctrl.discard([saved]);
      expect(ctrl.draftOf(saved).frequencies, {'month', 'week'});
      ctrl.dispose();
    });

    test('lý do hệ thống tự tạm dừng thiết bị', () {
      expect(matrixPausedReasonText('ASSET_DISPOSED')?.key, 'maintenance.plan.mx_paused_disposed');
      expect(matrixPausedReasonText('PROCEDURE_ENTITLEMENT_DISABLED')?.key, 'maintenance.plan.mx_paused_module');
      expect(matrixPausedReasonText(null), isNull);
      expect(priorityRank('High') > priorityRank('Normal'), isTrue);
      expect(priorityRank('Low') < priorityRank('Normal'), isTrue);
    });
  });

  group('Lịch sử phân trang phía máy chủ', () {
    test('tham số truy vấn bỏ ô trống, cắt chuỗi tìm, kèm con trỏ', () {
      expect(const MaintHistoryFilter().toQuery(), {'limit': '30'});
      final f = MaintHistoryFilter(assetCode: ' MBA-01 ', kind: 'incident', status: 'completed', from: '2026-12-01', to: '2026-12-31', q: '  máy cắt ', limit: 50);
      final q = f.toQuery(cursor: '2026-12-05T00:00:00.000Z|abc');
      expect(q['assetCode'], 'MBA-01');
      expect(q['kind'], 'incident');
      expect(q['status'], 'completed');
      expect(q['from'], '2026-12-01');
      expect(q['to'], '2026-12-31');
      expect(q['q'], 'máy cắt');
      expect(q['limit'], '50');
      expect(q['cursor'], '2026-12-05T00:00:00.000Z|abc');
      expect(MaintHistoryFilter(q: 'a' * 150).toQuery()['q']!.length, 100);
      expect(const MaintHistoryFilter(q: '   ').toQuery().containsKey('q'), isFalse);
    });

    test('đang lọc hay không, đổi từng ô', () {
      expect(const MaintHistoryFilter().isFiltering, isFalse);
      expect(const MaintHistoryFilter(q: '  ').isFiltering, isFalse);
      final f = const MaintHistoryFilter().copyWith(status: () => 'failed', q: () => 'x');
      expect(f.isFiltering, isTrue);
      expect(f.status, 'failed');
      final g = f.copyWith(status: () => null);
      expect(g.status, isNull);
      expect(g.q, 'x');
      expect(const MaintHistoryFilter(assetCode: 'A').copyWith(assetCode: () => null).isFiltering, isFalse);
    });

    test('trang kế tiếp nối vào sau, thống kê lấy của trang mới', () {
      final a = MaintHistoryPage.fromJson({
        'items': [
          {'id': '1'},
          {'id': '2'},
        ],
        'nextCursor': 'c1',
        'stats': {'total': 5, 'completed': 2, 'onTimeRate': 80},
      });
      expect(a.nextCursor, 'c1');
      expect(a.stats.onTimeRate, 80);
      final b = MaintHistoryPage.fromJson({
        'items': [
          {'id': '3'},
        ],
        'stats': {'total': 5, 'completed': 3, 'onTimeRate': 75},
      });
      final all = a.append(b);
      expect(all.items.map((e) => e['id']), ['1', '2', '3']);
      expect(all.nextCursor, isNull);
      expect(all.stats.completed, 3);
      expect(MaintHistoryPage.fromJson({}).items, isEmpty);
    });
  });

  group('Tiến độ quy trình của phiếu', () {
    final progress = MaintProcedureProgress.fromJson({
      'summary': {'attempt': 2, 'instanceId': 'pi-1', 'instanceCode': 'QT-0001', 'status': 'running', 'checklistDone': 1, 'checklistTotal': 3},
      'steps': [
        {'id': 'b2', 'name': 'Duyệt', 'order': 2, 'status': 'ready', 'roleTitle': 'Quản lý'},
        {'id': 'b1', 'name': 'Thực hiện', 'order': 1, 'status': 'completed', 'completedByName': 'An', 'completedAt': '2026-12-02T01:00:00Z'},
        {'id': 'b3', 'name': 'Xác nhận', 'order': 3, 'status': 'pending'},
      ],
      'stepsEstimated': true,
      'checklist': [
        {'id': 't1', 'title': 'Đo cách điện', 'done': true, 'assigneeName': 'An'},
        {'id': 't2', 'title': 'Vệ sinh', 'done': false, 'status': 'in_progress', 'assigneeName': 'Bình'},
        {'id': 't3', 'title': 'Thay dầu', 'done': false, 'status': 'cancelled', 'doneByName': 'Chi'},
        {'id': 't4', 'title': 'Ghi biên bản', 'done': false},
      ],
      'plannedTasks': {'stepName': 'Thực hiện', 'count': 3},
      'source': 'projection',
      'fetchedAt': '2026-12-03T00:00:00Z',
    });

    test('đọc các bước theo thứ tự, đếm bước đã xong', () {
      expect(progress.steps.map((s) => s.id), ['b1', 'b2', 'b3']);
      expect(progress.stepsDone, 1);
      expect(progress.steps[1].isWaiting, isTrue);
      expect(progress.steps[2].isWaiting, isFalse);
      expect(progress.stepsEstimated, isTrue);
      expect(progress.source, 'projection');
      expect(progress.summary?.attempt, 2);
      expect(progress.plannedCount, 3);
      expect(progress.plannedStepName, 'Thực hiện');
    });

    test('đầu việc: trạng thái hiệu lực, việc huỷ không tính, người tham gia', () {
      expect(progress.checklist.map((i) => i.effectiveStatus), ['completed', 'in_progress', 'cancelled', 'open']);
      final stats = summarizeChecklist(progress.checklist);
      expect(stats.total, 3);
      expect(stats.done, 1);
      expect(stats.cancelled, 1);
      // An, Bình; Chi chỉ nằm ở việc đã huỷ nên không tính.
      expect(stats.people, 2);
      expect(summarizeChecklist(const []).total, 0);
    });

    test('hạn xử lý của bước bằng lời', () {
      final now = DateTime.utc(2026, 12, 5, 8);
      expect(describeSla(null, now), isNull);
      expect(describeSla('không phải ngày', now), isNull);
      final soon = describeSla('2026-12-05T08:30:00Z', now)!;
      expect(soon.text.key, 'maintenance.plan.sla_left_minutes');
      expect(soon.text.args['n'], 30);
      expect(soon.late, isFalse);
      final hours = describeSla('2026-12-05T11:00:00Z', now)!;
      expect(hours.text.key, 'maintenance.plan.sla_left_hours');
      expect(hours.text.args['n'], 3);
      final days = describeSla('2026-12-02T08:00:00Z', now)!;
      expect(days.text.key, 'maintenance.plan.sla_late_days');
      expect(days.text.args['n'], 3);
      expect(days.late, isTrue);
      expect(describeSla('2026-12-05T07:59:50Z', now)!.text.args['n'], 1);
    });

    test('phản hồi rỗng không làm hỏng', () {
      final empty = MaintProcedureProgress.fromJson({});
      expect(empty.steps, isEmpty);
      expect(empty.checklist, isEmpty);
      expect(empty.summary, isNull);
      expect(empty.source, 'live');
    });
  });

  group('Quyền và workspace', () {
    test('đọc quyền quản lý lịch và danh mục quy trình', () {
      final w = MaintWorkspace.fromJson({
        'permissions': {'canManageSchedules': true, 'canDeleteSchedules': false},
        'schedules': [
          {'id': 's1', 'assetCode': 'MBA-01', 'frequency': 'month', 'status': 'active'},
        ],
        'procedureCatalog': [
          {'definitionId': 'p1', 'code': 'QT-01', 'name': 'A', 'status': 'published'},
        ],
      });
      expect(w.canManageSchedules, isTrue);
      expect(w.canDeleteSchedules, isFalse);
      expect(w.schedules.single.isActive, isTrue);
      expect(w.procedureCatalog.single.isPublished, isTrue);
      final none = MaintWorkspace.fromJson({});
      expect(none.canManageSchedules, isFalse);
      expect(none.schedules, isEmpty);
    });
  });
}
