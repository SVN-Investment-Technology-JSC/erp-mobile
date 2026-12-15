import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/calendar/domain/calendar_link.dart';

void main() {
  group('CalendarLink.parse', () {
    test('lịch điều xe: dispatch + at (fleetDispatchLink)', () {
      final link = CalendarLink.parse('/calendar?dispatch=d-1&at=2026-12-07T01%3A30%3A00.000Z');
      expect(link.isDispatch, isTrue);
      expect(link.dispatchId, 'd-1');
      expect(link.eventId, isNull);
      expect(link.at, '2026-12-07T01:30:00.000Z');
      expect(link.atLocal, DateTime.utc(2026, 12, 7, 1, 30).toLocal());
    });

    test('đăng ký xe: chỉ mang mã đăng ký (fleetRequestLink)', () {
      final link = CalendarLink.parse('/calendar?fleetRequest=r-7');
      expect(link.fleetRequestId, 'r-7');
      expect(link.isDispatch, isFalse);
      expect(link.eventId, isNull);
    });

    test('lịch thường: event + lần lặp', () {
      final link = CalendarLink.parse('https://erp.svndts.com/calendar?event=e-9&at=2026-12-10T02:00:00Z');
      expect(link.isDispatch, isFalse);
      expect(link.eventId, 'e-9');
      expect(link.at, '2026-12-10T02:00:00Z');
    });

    test('liên kết cũ /calendar và at hỏng', () {
      final plain = CalendarLink.parse('/calendar');
      expect(plain.eventId, isNull);
      expect(plain.dispatchId, isNull);
      expect(plain.atLocal, isNull);
      expect(CalendarLink.parse('/calendar?dispatch=x&at=khong-phai-ngay').atLocal, isNull);
    });
  });
}
