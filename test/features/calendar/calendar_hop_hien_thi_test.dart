import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/calendar/domain/calendar_models.dart';

Map<String, dynamic> _item(String user, String name, {String ref = 'e1', String occ = '2026-12-28T01:00:00.000Z'}) => {
      'key': 'EVENT:$ref@$occ:$user',
      'source': 'EVENT',
      'refId': ref,
      'title': 'HỌP GIAO BAN THỨ 2 HẰNG TUẦN',
      'subjectUserId': user,
      'subjectName': name,
      'startAt': occ,
      'endAt': '2026-12-28T01:45:00.000Z',
      'occurrenceStart': occ,
      'typeName': 'Họp',
      'roomName': 'Phòng họp tầng 4',
    };

void main() {
  test('một lịch họp nhiều người gộp thành một dòng, không gắn tên vào tiêu đề', () {
    final items = [
      CalendarItem.fromJson(_item('u1', 'Hoàng Ngọc Linh')),
      CalendarItem.fromJson(_item('u2', 'Hà Nguyên Hoàng')),
      CalendarItem.fromJson(_item('u3', 'Huỳnh Kim Việt')),
      CalendarItem.fromJson(_item('u1', 'Hoàng Ngọc Linh', occ: '2027-01-04T01:00:00.000Z')),
    ];
    final merged = CalendarItem.mergeForDisplay(items);
    expect(merged, hasLength(2));
    expect(merged.first.subjects, ['Hoàng Ngọc Linh', 'Hà Nguyên Hoàng', 'Huỳnh Kim Việt']);
    expect(merged.first.subjectLabel, 'Hoàng Ngọc Linh +2');
    expect(merged.first.displayTitle(showOwnerPrefix: true), 'HỌP GIAO BAN THỨ 2 HẰNG TUẦN');
    expect(merged.first.eventTypeName, 'Họp');
  });

  test('nghỉ phép vẫn gắn tên người khi xem nhiều người', () {
    final leave = CalendarItem.fromJson({
      'key': 'LEAVE:l1:u1',
      'source': 'LEAVE',
      'refId': 'l1',
      'title': 'Phép năm',
      'subjectUserId': 'u1',
      'subjectName': 'An',
      'startAt': '2026-12-28',
      'endAt': '2026-12-29',
      'allDay': true,
    });
    final merged = CalendarItem.mergeForDisplay([leave]);
    expect(merged.single.displayTitle(showOwnerPrefix: true), 'An: Phép năm');
  });

  test('chi tiết lịch đọc hình thức trực tuyến, link họp, nhắc và phản hồi của mình', () {
    final ev = CalendarEvent.fromJson({
      'id': 'e1',
      'title': 'HỌP GIAO BAN THỨ 2 HẰNG TUẦN',
      'startAt': '2026-12-28T01:00:00.000Z',
      'endAt': '2026-12-28T01:45:00.000Z',
      'mode': 'ONLINE',
      'onlineUrl': 'https://erp.svndts.com/meet/abc123',
      'reminderMinutes': [15],
      'toolIds': ['t1'],
      'expectedAttendees': 50,
      'recurrence': {'frequency': 'WEEKLY', 'interval': 1, 'byWeekday': [1]},
      'attendees': [
        {'userId': 'U-ME', 'fullName': 'Tôi', 'role': 'ATTENDEE', 'response': 'ACCEPTED'},
      ],
    });
    expect(ev.isOnline, isTrue);
    expect(ev.onlineUrl, 'https://erp.svndts.com/meet/abc123');
    expect(ev.reminderMinutesList, [15]);
    expect(ev.toolIds, ['t1']);
    expect(ev.expectedAttendees, 50);
    expect(ev.responseOf('u-me'), 'ACCEPTED');
    expect(ev.recurrence.detailVietnamese, 'Lặp hằng tuần vào T2, tối đa 2 năm');
  });
}
