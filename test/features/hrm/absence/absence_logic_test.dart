import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/core/i18n/app_i18n.dart';
import 'package:power_quality_analysis/features/attendance/data/models/hrm_attendance_models.dart';
import 'package:power_quality_analysis/features/hrm/absence/domain/absence_logic.dart';
import 'package:power_quality_analysis/features/hrm/absence/domain/absence_models.dart';
import 'package:power_quality_analysis/features/hrm/data/models/hrm_models.dart';

const _shift = AbsenceShift(start: '07:30', end: '17:00', breakStart: '11:30', breakEnd: '13:00');

Map<String, dynamic> _requestJson({bool paid = false, String status = 'PENDING'}) => {
      'id': '11111111-aaaa-bbbb-cccc-000000000001',
      'employeeId': 'emp-1',
      'workDate': '2026-11-03',
      'fromAt': '2026-11-03T00:30:00.000Z',
      'toAt': '2026-11-03T01:30:00.000Z',
      'durationMinutes': 60,
      'paid': paid,
      'countsAsWork': paid,
      'status': status,
      'reasonId': 'r1',
      'reasonName': 'Bận việc gia đình',
      'description': 'Đón con',
      'reason': 'Đón con',
      'createdOnBehalf': false,
      'currentAssigneeName': 'Trần Văn B',
      'createdAt': '2026-11-02T10:00:00.000Z',
    };

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await AppI18n.instance.init();
  });

  group('giờ và khoảng vắng', () {
    test('đổi HH:mm sang phút và ngược lại', () {
      expect(absenceTimeToMinutes('07:30'), 450);
      expect(absenceTimeToMinutes('24:00'), isNull);
      expect(absenceTimeToMinutes('7:30'), isNull);
      expect(absenceTimeToMinutes(null), isNull);
      expect(absenceMinutesToTime(450), '07:30');
      expect(absenceMinutesToTime(1500), '01:00');
    });

    test('phút làm việc trong ca trừ giờ nghỉ giữa ca', () {
      expect(absenceShiftMinutes('07:30', '08:30', _shift), 60);
      expect(absenceShiftMinutes('11:00', '13:30', _shift), 60);
      expect(absenceShiftMinutes('11:30', '13:00', _shift), 0);
      expect(absenceShiftMinutes('05:00', '07:00', _shift), 0);
      expect(absenceShiftMinutes('07:30', '08:00', null), 30);
    });

    test('độ dài dễ đọc', () {
      expect(absenceRangeLength(60), '1 giờ');
      expect(absenceRangeLength(90), '1 giờ 30 phút');
      expect(absenceRangeLength(20), '20 phút');
      expect(absenceRangeText('07:30', '08:30'), '07:30 – 08:30 (1 giờ)');
      expect(absenceRangeText('22:00', '06:00'), '22:00 – 06:00 (8 giờ)');
    });
  });

  group('kiểm hợp lệ khoảng vắng', () {
    test('hợp lệ trong ca', () {
      expect(absenceWindowProblem('2026-11-03', '07:30', '08:30', _shift), isNull);
    });

    test('thiếu ngày hoặc giờ', () {
      expect(absenceWindowProblem('', '07:30', '08:30', _shift), 'Chọn ngày vắng mặt.');
      expect(absenceWindowProblem('2026-11-03', '', '08:30', _shift), 'Chọn giờ bắt đầu vắng.');
      expect(absenceWindowProblem('2026-11-03', '07:30', 'x', _shift), 'Chọn giờ kết thúc vắng.');
    });

    test('giờ về không sau giờ đi', () {
      expect(absenceWindowProblem('2026-11-03', '09:00', '08:00', _shift), 'Giờ kết thúc phải sau giờ bắt đầu.');
      expect(absenceWindowProblem('2026-11-03', '09:00', '09:00', null), 'Giờ kết thúc phải sau giờ bắt đầu.');
    });

    test('ngoài ca và nằm trọn trong giờ nghỉ', () {
      expect(
        absenceWindowProblem('2026-11-03', '06:00', '08:00', _shift),
        'Khoảng vắng phải nằm trong ca làm việc (07:30 - 17:00).',
      );
      expect(
        absenceWindowProblem('2026-11-03', '11:30', '13:00', _shift),
        'Khoảng vắng nằm trọn trong giờ nghỉ giữa ca nên không cần đơn.',
      );
    });

    test('ca qua đêm: giờ kết thúc nhỏ hơn giờ bắt đầu vẫn hợp lệ', () {
      const night = AbsenceShift(start: '22:00', end: '06:00');
      expect(absenceWindowProblem('2026-11-03', '22:00', '23:00', night), isNull);
      expect(absenceWindowProblem('2026-11-03', '04:00', '02:00', night), isNull);
      expect(absenceWindowProblem('2026-11-03', '22:00', '22:00', night), 'Giờ kết thúc phải khác giờ bắt đầu.');
    });
  });

  group('biểu mẫu', () {
    const paid = AbsenceReason(id: 'r1', name: 'Khám bệnh');
    const other = AbsenceReason(id: 'r2', name: 'Khác', requiresDescription: true);

    String? problem({AbsenceReason? reason, String description = '', bool onBehalf = false, String behalf = ''}) =>
        absenceFormProblem(
          date: '2026-11-03',
          from: '07:30',
          to: '08:30',
          shift: _shift,
          reason: reason,
          description: description,
          onBehalf: onBehalf,
          onBehalfReason: behalf,
        );

    test('đủ thông tin thì hợp lệ', () => expect(problem(reason: paid), isNull));
    test('thiếu lý do', () => expect(problem(), 'Chọn lý do vắng mặt.'));
    test('lý do "Khác" bắt buộc mô tả', () {
      expect(problem(reason: other), 'Nhập mô tả cho lý do này.');
      expect(problem(reason: other, description: 'Việc riêng'), isNull);
    });
    test('tạo hộ bắt buộc lý do tạo hộ', () {
      expect(problem(reason: paid, onBehalf: true), 'Nhập lý do tạo hộ.');
      expect(problem(reason: paid, onBehalf: true, behalf: 'HR nhập hộ'), isNull);
    });
  });

  group('thân gửi và ngày kết thúc', () {
    test('cùng ngày', () {
      final body = absencePayload(
        date: '2026-11-03',
        from: '07:30',
        to: '08:30',
        reasonId: 'r1',
        description: '  Đón con  ',
      );
      expect(body, {
        'fromAt': '2026-11-03T07:30',
        'toAt': '2026-11-03T08:30',
        'reasonId': 'r1',
        'description': 'Đón con',
      });
    });

    test('qua nửa đêm thì ngày kết thúc là hôm sau, kể cả cuối tháng và cuối năm', () {
      expect(absenceEndDate('2026-11-03', '22:00', '06:00'), '2026-11-04');
      expect(absenceEndDate('2026-11-30', '23:00', '01:00'), '2026-12-01');
      expect(absenceEndDate('2026-12-31', '23:00', '01:00'), '2027-01-01');
      expect(absenceEndDate('2026-11-03', '07:30', '08:30'), '2026-11-03');
    });

    test('tạo hộ gửi kèm nhân viên và lý do tạo hộ', () {
      final body = absencePayload(
        employeeId: 'emp-9',
        date: '2026-11-03',
        from: '07:30',
        to: '08:30',
        reasonId: 'r1',
        onBehalfReason: ' HR nhập hộ ',
      );
      expect(body['employeeId'], 'emp-9');
      expect(body['onBehalfReason'], 'HR nhập hộ');
      expect(body.containsKey('description'), isFalse);
    });
  });

  group('giờ Việt Nam của mốc ISO', () {
    test('UTC cộng 7 giờ', () {
      expect(absenceTimeOf('2026-11-03T00:30:00.000Z'), '07:30');
      expect(absenceDateTextOf('2026-11-03T18:00:00.000Z'), '04/11/2026');
      expect(absenceTimeOf('2026-11-03T18:00:00.000Z'), '01:00');
    });
    test('có múi giờ +07:00 và chuỗi không múi giờ', () {
      expect(absenceTimeOf('2026-11-03T07:30:00+07:00'), '07:30');
      expect(absenceTimeOf('2026-11-03T07:30'), '07:30');
      expect(absenceTimeOf(null), '');
      expect(absenceTimeOf('rác'), '');
    });
    test('thời gian của đơn, kể cả qua nửa đêm', () {
      expect(absenceEffectiveText('2026-11-03T00:30:00Z', '2026-11-03T01:30:00Z'), '03/11/2026 07:30 – 08:30');
      expect(
        absenceEffectiveText('2026-11-03T15:00:00Z', '2026-11-03T23:00:00Z'),
        '03/11/2026 22:00 – 04/11/2026 06:00',
      );
    });
  });

  group('nhãn ngắn', () {
    test('đơn vắng ở ngày công', () {
      expect(
        absenceDayLabel(
          fromAt: '2026-11-03T00:30:00Z',
          toAt: '2026-11-03T01:30:00Z',
          reasonName: 'Khám bệnh',
          treatment: AbsenceTreatment.paid,
        ),
        'Vắng 07:30–08:30 · Khám bệnh · có lương',
      );
      expect(
        absenceDayLabel(
          fromAt: '2026-11-03T00:30:00Z',
          toAt: '2026-11-03T01:30:00Z',
          reasonName: 'Việc cá nhân',
          treatment: AbsenceTreatment.unpaid,
        ),
        'Vắng 07:30–08:30 · Việc cá nhân · không lương',
      );
    });

    test('gợi ý', () {
      expect(
        absenceSuggestionLabel(const AbsenceSuggestion(kind: AbsenceSuggestionKind.late, from: '07:30', to: '08:30')),
        'đi trễ 07:30 – 08:30',
      );
      expect(
        absenceSuggestionLabel(const AbsenceSuggestion(kind: AbsenceSuggestionKind.absent, from: '07:30', to: '17:00')),
        'cả ca 07:30 – 17:00',
      );
    });
  });

  group('điền sẵn từ gợi ý', () {
    test('cùng ngày', () {
      final p = AbsencePreset.fromSuggestion(
        '2026-11-03',
        const AbsenceSuggestion(kind: AbsenceSuggestionKind.late, from: '07:30', to: '08:30'),
      );
      expect(p.window, (fromAt: '2026-11-03T07:30', toAt: '2026-11-03T08:30'));
    });

    test('ca đêm: to <= from nghĩa là hôm sau', () {
      final p = AbsencePreset.fromSuggestion(
        '2026-11-03',
        const AbsenceSuggestion(kind: AbsenceSuggestionKind.absent, from: '22:00', to: '06:00'),
      );
      expect(p.window, (fromAt: '2026-11-03T22:00', toAt: '2026-11-04T06:00'));
      expect(p.from, '22:00');
      expect(p.to, '06:00');
    });

    test('gợi ý đúng bằng nhau cũng sang hôm sau (cả ngày)', () {
      final p = AbsencePreset.fromSuggestion(
        '2026-12-31',
        const AbsenceSuggestion(kind: AbsenceSuggestionKind.absent, from: '08:00', to: '08:00'),
      );
      expect(p.window.toAt, '2027-01-01T08:00');
    });
  });

  group('parse dữ liệu máy chủ', () {
    test('HrmAbsenceRequest', () {
      final r = HrmAbsenceRequest.fromJson(_requestJson());
      expect(r.workDate, '2026-11-03');
      expect(r.durationMinutes, 60);
      expect(r.paid, isFalse);
      expect(r.treatment, AbsenceTreatment.unpaid);
      expect(r.reasonName, 'Bận việc gia đình');
      expect(r.currentAssigneeName, 'Trần Văn B');
      expect(r.status, 'PENDING');
      expect(HrmAbsenceRequest.fromJson(_requestJson(paid: true)).treatment, AbsenceTreatment.paid);
    });

    test('lý do trong danh mục chỉ dùng paid', () {
      final unpaid = AbsenceReason.fromJson({'id': 'a', 'name': 'Việc cá nhân', 'paid': false, 'countsAsWork': false});
      final paid = AbsenceReason.fromJson({'id': 'b', 'name': 'Đi việc công ty', 'paid': true, 'countsAsWork': true});
      final missing = AbsenceReason.fromJson({'id': 'c', 'name': 'Khác', 'requiresDescription': true});
      expect(unpaid.treatment, AbsenceTreatment.unpaid);
      expect(paid.treatment, AbsenceTreatment.paid);
      expect(missing.paid, isTrue);
      expect(missing.requiresDescription, isTrue);
    });

    test('HrmBoardDay: vắng có phép, không phép và gợi ý', () {
      final day = HrmBoardDay.fromJson({
        'date': '2026-11-03',
        'kind': 'WORK',
        'status': 'LATE',
        'lateMinutes': 15,
        'earlyLeaveMinutes': 10,
        'gapMinutes': 20,
        'absentMinutes': 5,
        'absentDays': 0.5,
        'absence': {'workMinutes': 60, 'paidMinutes': 60, 'unpaidMinutes': 60, 'authorizedMinutes': 120},
        'halfDayAbsent': {'late': true, 'early': false, 'extraMinutes': 40},
        'absenceSuggestions': [
          {'kind': 'LATE', 'from': '07:30', 'to': '07:45'},
          {'kind': 'ABSENT', 'from': '22:00', 'to': '06:00'},
          {'kind': 'LẠ', 'from': '1', 'to': '2'},
          'rác',
        ],
        'requests': [
          {
            'kind': 'ABSENCE',
            'id': 'x',
            'status': 'APPROVED',
            'label': 'Khám bệnh',
            'fromAt': '2026-11-03T00:30:00Z',
            'toAt': '2026-11-03T01:30:00Z',
            'reasonName': 'Khám bệnh',
            'absenceTreatment': 'WORK',
          },
        ],
      });
      expect(day.unauthorizedMinutes, 90); // 15 + 10 + 20 + 5 + 40 vắng nửa ca
      expect(day.halfDayAbsent!.late, isTrue);
      expect(day.halfDayAbsent!.early, isFalse);
      expect(day.absentDays, 0.5);
      expect(day.absence!.authorizedMinutes, 120);
      expect(day.absence!.withPayMinutes, 60); // workMinutes = paidMinutes, không cộng đôi
      expect(day.absence!.unpaidMinutes, 60);
      expect(day.absenceSuggestions, const [
        AbsenceSuggestion(kind: AbsenceSuggestionKind.late, from: '07:30', to: '07:45'),
        AbsenceSuggestion(kind: AbsenceSuggestionKind.absent, from: '22:00', to: '06:00'),
      ]);
      // WORK cũ được coi là có lương: giao diện không còn nhóm "tính công".
      expect(day.requests.single.absenceTreatment, AbsenceTreatment.paid);
    });

    test('halfDayAbsent không vượt thì bỏ qua', () {
      expect(AbsenceHalfDay.tryParse({'late': false, 'early': false, 'extraMinutes': 0}), isNull);
      expect(AbsenceHalfDay.tryParse('rác'), isNull);
    });

    test('ngày không có đơn: mặc định rỗng', () {
      final day = HrmBoardDay.fromJson({'date': '2026-11-03', 'kind': 'WORK', 'status': 'PRESENT'});
      expect(day.absence, isNull);
      expect(day.absenceSuggestions, isEmpty);
      expect(day.halfDayAbsent, isNull);
      expect(day.unauthorizedMinutes, 0);
    });

    test('tổng tháng', () {
      final t = HrmBoardTotals.fromJson({
        'absenceWorkMinutes': 60,
        'absencePaidMinutes': 30,
        'absenceUnpaidMinutes': 45,
        'absenceAuthorizedMinutes': 135,
        'absenceUnauthorizedMinutes': 80,
        'absentUnauthorizedDays': 1,
      });
      expect(t.absenceAuthorizedMinutes, 135);
      expect(t.absenceUnauthorizedMinutes, 80);
      expect(t.absentUnauthorizedDays, 1);
      expect(HrmBoardTotals.fromJson({}).absenceUnauthorizedMinutes, 0);
    });

    test('tóm tắt tháng gộp có lương', () {
      final emp = HrmBoardEmployee.fromJson({
        'employeeId': 'e',
        'totals': {'absenceWorkMinutes': 30, 'absencePaidMinutes': 30, 'absenceUnpaidMinutes': 45, 'absenceUnauthorizedMinutes': 80},
        'days': <String, dynamic>{},
      });
      final row = MonthlyTimesheetRow.fromBoardEmployee(emp);
      expect(row.summary.absenceWithPayMinutes, 30); // chỉ paidMinutes, workMinutes là bản sao
      expect(row.summary.absenceUnpaidMinutes, 45);
      expect(row.summary.absenceUnauthorizedMinutes, 80);
    });

    test('đơn của tôi (AttendanceCorrection) đọc đúng ngày, giờ và thời lượng', () {
      final c = AttendanceCorrection.fromJson(_requestJson(), defaultKind: 'absence', defaultCodePrefix: 'ABS-');
      expect(c.kind, 'absence');
      expect(c.typeName, 'Đơn vắng mặt');
      expect(c.code, startsWith('ABS-'));
      expect(c.fromDate, '2026-11-03');
      expect(c.effectiveDate, '03/11/2026 07:30 – 08:30');
      expect(c.durationText, '1 giờ · Không lương');
      expect(c.reason, 'Bận việc gia đình');
      expect(c.description, 'Đón con');
    });

    test('đơn cần duyệt (HrmRequestItem) là loại vắng mặt, lý do là tên lý do', () {
      final item = HrmRequestItem.fromJson(_requestJson(), forcedType: HrmRequestType.absence);
      expect(item.type, HrmRequestType.absence);
      expect(item.apiKind, 'absence');
      expect(item.typeLabel, 'Đơn vắng mặt');
      expect(item.reason, 'Bận việc gia đình');
      expect(item.note, 'Đón con');
      expect(item.status, HrmRequestStatus.pending);
      expect(HrmRequestItem.fromJson({'id': 'z', 'kind': 'ABSENCE', 'status': 'APPROVED'}).type, HrmRequestType.absence);
    });
  });

  group('vắng nửa ca và ngày vắng cả ca', () {
    test('nhãn có N phút khi biết ngưỡng, "quá ngưỡng" khi chưa biết', () {
      const half = AbsenceHalfDay(late: true, early: true, extraMinutes: 60);
      expect(absenceHalfDayNotes(half, const AbsenceHalfDayThresholds(lateAfter: 30, earlyAfter: 45)), [
        'Trễ quá 30 phút: tính vắng nửa ca',
        'Về sớm quá 45 phút: tính vắng nửa ca',
      ]);
      expect(absenceHalfDayNotes(const AbsenceHalfDay(late: true, extraMinutes: 60)), ['Trễ quá ngưỡng: tính vắng nửa ca']);
      expect(absenceHalfDayNotes(null), isEmpty);
    });

    test('đọc ngưỡng từ cấu hình chấm công', () {
      final t = AbsenceHalfDayThresholds.fromTimeSettings({
        'data': {
          'lateEarly': {'allowedPerMonth': 3, 'lateAsHalfDayAfterMinutes': 30, 'earlyAsHalfDayAfterMinutes': null},
        },
      });
      expect(t!.lateAfter, 30);
      expect(t.earlyAfter, isNull);
      expect(AbsenceHalfDayThresholds.fromTimeSettings({'lateEarly': {'lateAsHalfDayAfterMinutes': 15}})!.lateAfter, 15);
      expect(AbsenceHalfDayThresholds.fromTimeSettings({'x': 1}), isNull);
    });

    test('nhãn ngày vắng cả ca', () => expect(absenceFullDayLabel(), 'Nghỉ không lương · không phép'));

    test('blocker chốt công: lời máy chủ nguyên văn, không thêm số lần nữa', () {
      final b = HrmMonthCloseBlocker.fromJson({
        'code': 'ABSENT_DAYS_UNCONFIRMED',
        'message': 'Không thể chốt công: còn 3 ngày vắng cả ca chờ xác nhận',
        'count': 3,
      });
      expect(b.displayText, 'Không thể chốt công: còn 3 ngày vắng cả ca chờ xác nhận');
      final other = HrmMonthCloseBlocker.fromJson({'code': 'X', 'message': 'Còn đơn chờ duyệt', 'count': 2});
      expect(other.displayText, 'Còn đơn chờ duyệt (2)');
    });
  });
}
