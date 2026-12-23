import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/core/i18n/app_i18n.dart';
import 'package:power_quality_analysis/features/attendance/data/models/hrm_attendance_models.dart';

/// Công tác vào ngày nghỉ tuần / ngày lễ (đơn đã duyệt): máy chủ trả status TRIP, kind giữ OFF / HOLIDAY; app hiện CT,
/// không cộng công. Công chuẩn động chỉ tính các ngày đã phân ca.
HrmBoardDay _day(Map<String, dynamic> over) => HrmBoardDay.fromJson({
  'date': '2026-12-06',
  'kind': 'WORK',
  'status': 'PRESENT',
  'scheduledMinutes': 480,
  'workdayUnits': 1,
  ...over,
});

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await AppI18n.instance.init();
  });

  group('HrmBoardDay: công tác ngày nghỉ / lễ', () {
    test('isRestDayTrip chỉ đúng với TRIP rơi vào ngày OFF / HOLIDAY', () {
      expect(
        _day({
          'kind': 'OFF',
          'status': 'TRIP',
          'scheduledMinutes': 0,
          'workdayUnits': 0,
        }).isRestDayTrip,
        isTrue,
      );
      expect(_day({'kind': 'HOLIDAY', 'status': 'TRIP'}).isRestDayTrip, isTrue);
      expect(_day({'status': 'TRIP'}).isRestDayTrip, isFalse);
      expect(
        _day({
          'kind': 'OFF',
          'status': 'OFF',
          'scheduledMinutes': 0,
          'workdayUnits': 0,
        }).isRestDayTrip,
        isFalse,
      );
    });

    test(
      'tripCellLabel đồng bộ Web: CT ngày nghỉ, 1CT lễ có lương, <công>CT ngày làm việc',
      () {
        expect(
          _day({
            'kind': 'OFF',
            'status': 'TRIP',
            'scheduledMinutes': 0,
            'workdayUnits': 0,
          }).tripCellLabel,
          'CT',
        );
        expect(
          _day({
            'kind': 'HOLIDAY',
            'status': 'TRIP',
            'workdayUnits': 0,
          }).tripCellLabel,
          'CT',
        );
        expect(
          _day({
            'kind': 'HOLIDAY',
            'status': 'TRIP',
            'workdayUnits': 1,
          }).tripCellLabel,
          '1CT',
        );
        expect(
          _day({'status': 'TRIP', 'workdayUnits': 0.5}).tripCellLabel,
          '0.5CT',
        );
        expect(
          _day({'status': 'TRIP', 'workdayUnits': 0}).tripCellLabel,
          '1CT',
        );
        expect(_day({}).tripCellLabel, isNull);
      },
    );
  });

  group('công chuẩn động: chỉ ngày đã phân ca', () {
    test('dayCapacityUnits: ca đủ 1, ca 4 giờ 0,5, không ca 0', () {
      expect(dayCapacityUnits(480), 1);
      expect(dayCapacityUnits(240), 0.5);
      expect(dayCapacityUnits(0), 0);
    });

    test(
      'Chủ nhật, ngày chưa phân ca, ngày nghỉ có công tác không tính; lễ còn ca vẫn tính',
      () {
        final days = [
          _day({'date': '2026-12-01'}),
          _day({
            'date': '2026-12-05',
            'scheduledMinutes': 240,
            'workdayUnits': 0.5,
          }),
          _day({
            'date': '2026-12-06',
            'kind': 'OFF',
            'status': 'OFF',
            'scheduledMinutes': 0,
            'workdayUnits': 0,
          }),
          _day({
            'date': '2026-12-13',
            'kind': 'OFF',
            'status': 'TRIP',
            'scheduledMinutes': 0,
            'workdayUnits': 0,
          }),
          _day({
            'date': '2026-12-02',
            'kind': 'NO_SCHEDULE',
            'status': 'NO_SCHEDULE',
            'scheduledMinutes': 0,
            'workdayUnits': 0,
          }),
          _day({'date': '2026-12-03', 'kind': 'HOLIDAY', 'status': 'HOLIDAY'}),
        ];
        expect(standardScheduledUnits(days), 2.5);
      },
    );

    test(
      'máy chủ có công chuẩn thì dùng; thiếu thì tự tính theo ngày đã phân ca (không còn mặc định 22)',
      () {
        final days = {
          '2026-12-01': _day({'date': '2026-12-01'}),
          '2026-12-06': _day({
            'date': '2026-12-06',
            'kind': 'OFF',
            'status': 'TRIP',
            'scheduledMinutes': 0,
            'workdayUnits': 0,
          }),
        };
        final emp = HrmBoardEmployee(
          employeeId: 'e1',
          employeeCode: 'NV1',
          employeeName: 'A',
          days: days,
          totals: HrmBoardTotals(),
        );
        expect(
          MonthlyTimesheetRow.fromBoardEmployee(emp).summary.standardWorkDays,
          1,
        );
        expect(
          MonthlyTimesheetRow.fromBoardEmployee(
            emp,
            HrmBoardStandard(mode: 'FIXED', workdays: 26),
          ).summary.standardWorkDays,
          26,
        );
      },
    );
  });

  test('khoá dịch mới có ở cả vi và en', () {
    final keys = [
      'attendance.day.status.trip',
      'attendance.day.status.trip_holiday',
      'attendance.day.status.trip_off',
      'attendance.day.subtitle.rest_trip',
      'attendance.day.subtitle.rest_trip_holiday',
      'attendance.matrix.code_trip',
    ];
    for (final lang in ['vi', 'en']) {
      final map =
          jsonDecode(File('assets/translations/$lang.json').readAsStringSync())
              as Map<String, dynamic>;
      for (final k in keys) {
        expect(map.containsKey(k), isTrue, reason: '$lang thiếu $k');
      }
    }
  });
}
