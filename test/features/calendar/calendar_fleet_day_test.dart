import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/calendar/domain/calendar_fleet_day.dart';
import 'package:power_quality_analysis/features/calendar/domain/calendar_models.dart';

CalendarFleetDispatch trip(String id, DateTime start, DateTime end, {String plate = '51A', String? color = '#0ea5e9', String status = 'ACTIVE'}) =>
    CalendarFleetDispatch(id: id, vehicleId: 'v', vehiclePlateNo: plate, startAt: start, endAt: end, vehicleColor: color, status: status);

void main() {
  final d7 = DateTime(2026, 12, 7);
  group('fleetDispatchesOnDay', () {
    final list = [
      trip('b', DateTime(2026, 12, 7, 13), DateTime(2026, 12, 7, 15), plate: '51B'),
      trip('a', DateTime(2026, 12, 7, 8), DateTime(2026, 12, 7, 10)),
      trip('night', DateTime(2026, 12, 6, 22), DateTime(2026, 12, 8, 6)),
      trip('ends-midnight', DateTime(2026, 12, 6, 8), DateTime(2026, 12, 7, 0)),
      trip('huy', DateTime(2026, 12, 7, 9), DateTime(2026, 12, 7, 10), status: 'CANCELLED'),
    ];
    test('mọi chuyến đi qua ngày, kể cả qua đêm; sớm trước; bỏ chuyến đã huỷ; giờ về đúng 0 giờ không tính sang ngày sau', () {
      expect(fleetDispatchesOnDay(list, d7).map((e) => e.id), ['night', 'a', 'b']);
      expect(fleetDispatchesOnDay(list, DateTime(2026, 12, 6)).map((e) => e.id), ['ends-midnight', 'night']);
      expect(fleetDispatchesOnDay(list, DateTime(2026, 12, 9)), isEmpty);
    });
    test('chấm màu: không trùng màu, tối đa 3, kèm tổng số chuyến', () {
      final many = [
        trip('1', DateTime(2026, 12, 7, 1), DateTime(2026, 12, 7, 2), color: '#111111'),
        trip('2', DateTime(2026, 12, 7, 2), DateTime(2026, 12, 7, 3), color: '#111111'),
        trip('3', DateTime(2026, 12, 7, 3), DateTime(2026, 12, 7, 4), color: '#222222'),
        trip('4', DateTime(2026, 12, 7, 4), DateTime(2026, 12, 7, 5), color: '#333333'),
        trip('5', DateTime(2026, 12, 7, 5), DateTime(2026, 12, 7, 6), color: '#444444'),
      ];
      final dots = fleetDayDots(many, d7);
      expect(dots.count, 5);
      expect(dots.colors, ['#111111', '#222222', '#333333']);
    });
  });

  test('giờ đi - về nhìn từ từng ngày của chuyến nhiều ngày', () {
    final multi = trip('x', DateTime(2026, 12, 7, 8), DateTime(2026, 12, 9, 17));
    expect(fleetTripTimeLabel(multi, DateTime(2026, 12, 7)), '08:00 - 17:00 09/12');
    expect(fleetTripTimeLabel(multi, DateTime(2026, 12, 8)), 'Cả ngày');
    expect(fleetTripTimeLabel(multi, DateTime(2026, 12, 9)), '07/12 08:00 - 17:00');
    expect(fleetTripTimeLabel(trip('y', DateTime(2026, 12, 7, 8), DateTime(2026, 12, 7, 17)), d7), '08:00 - 17:00');
  });

  test('trạng thái chuyến: sắp đi, đang đi, đã về', () {
    final t = trip('x', DateTime(2026, 12, 7, 8), DateTime(2026, 12, 7, 17));
    expect(fleetTripPhaseLabel(t, DateTime(2026, 12, 7, 7)), 'Sắp đi');
    expect(fleetTripPhaseLabel(t, DateTime(2026, 12, 7, 9)), 'Đang đi');
    expect(fleetTripPhaseLabel(t, DateTime(2026, 12, 7, 17)), 'Đã về');
  });

  test('CalendarFleetDispatch.fromJson đọc màu xe và dự án', () {
    final d = CalendarFleetDispatch.fromJson({
      'id': 'd1',
      'vehicleId': 'v1',
      'plateNo': '51A-1',
      'vehicleName': 'Innova',
      'vehicleColor': '#14b8a6',
      'startAt': '2026-12-07T01:00:00.000Z',
      'endAt': '2026-12-07T10:00:00.000Z',
      'projects': [
        {'id': 'p1', 'code': 'DA-001', 'name': 'Dự án A'},
        {'id': 'p2', 'code': '', 'name': 'Chỉ có tên'},
        'rác',
      ],
    });
    expect(d.vehicleColor, '#14b8a6');
    expect(d.projects, ['DA-001 · Dự án A', 'Chỉ có tên']);
  });
}
