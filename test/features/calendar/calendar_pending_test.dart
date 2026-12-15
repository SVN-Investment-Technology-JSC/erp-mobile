import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/calendar/domain/calendar_pending.dart';

Map<String, dynamic> row({String kind = 'LEAVE', String id = 'p1', String from = '2026-12-10', String to = '2026-12-10', bool half = false, List<String> approvers = const [], String? user, String? link}) => {
      'key': '$kind:$id',
      'kind': kind,
      'requestId': id,
      'subjectUserId': user ?? 'u-an',
      'subjectName': 'Nguyễn Văn An',
      'title': kind == 'TRIP' ? 'Công tác' : 'Phép năm',
      'fromDate': from,
      'toDate': to,
      'halfDay': half,
      'approverNames': approvers,
      'color': '#f59e0b',
      'link': link ?? '/modules/hrm/approvals?type=leave&request=$id',
    };

void main() {
  pendingOnDayTests();
  group('CalendarPendingItem.tryParse', () {
    test('đọc đủ trường; ngày giữ theo ngày địa phương', () {
      final item = CalendarPendingItem.tryParse(row(from: '2026-12-10', to: '2026-12-12', approvers: ['Hồ Thọ']))!;
      expect(item.kind, 'LEAVE');
      expect(item.fromDate, DateTime(2026, 12, 10));
      expect(item.toDate, DateTime(2026, 12, 12));
      expect(item.approverNames, ['Hồ Thọ']);
      expect(item.title, 'Phép năm');
    });

    test('dòng sai hình dạng bị bỏ', () {
      expect(CalendarPendingItem.tryParse({'kind': 'EVENT', 'requestId': 'x', 'fromDate': '2026-12-10', 'toDate': '2026-12-10'}), isNull);
      expect(CalendarPendingItem.tryParse({...row(), 'requestId': ''}), isNull);
      expect(CalendarPendingItem.tryParse({...row(), 'fromDate': 'abc'}), isNull);
    });

    test('ngày kết thúc trước ngày bắt đầu thì lấy ngày bắt đầu', () {
      final item = CalendarPendingItem.tryParse(row(from: '2026-12-10', to: '2026-12-08'))!;
      expect(item.toDate, item.fromDate);
    });
  });

  group('nhóm và nhãn', () {
    test('nhóm theo ngày bắt đầu tăng dần, nhãn có thứ', () {
      final items = [
        CalendarPendingItem.tryParse(row(id: 'b', from: '2026-12-14', to: '2026-12-14'))!,
        CalendarPendingItem.tryParse(row(id: 'a', from: '2026-12-10', to: '2026-12-10'))!,
        CalendarPendingItem.tryParse(row(id: 'c', from: '2026-12-10', to: '2026-12-10'))!,
      ];
      final groups = groupPendingByStart(items);
      expect(groups.map((g) => pendingGroupLabel(g.date)), ['T5 10/12', 'T2 14/12']);
      expect(groups.first.items.map((i) => i.requestId), ['a', 'c']);
    });

    test('khoảng ngày và người chờ duyệt', () {
      expect(pendingRangeLabel(CalendarPendingItem.tryParse(row(half: true))!), 'Nửa ngày');
      expect(pendingRangeLabel(CalendarPendingItem.tryParse(row(from: '2026-12-10', to: '2026-12-12'))!), '10/12 - 12/12 (3 ngày)');
      expect(pendingRangeLabel(CalendarPendingItem.tryParse(row())!), '');
      expect(pendingApproverLabel(const []), '');
      expect(pendingApproverLabel(const ['A']), 'Chờ A');
      expect(pendingApproverLabel(const ['A', 'B', 'C', 'D']), 'Chờ A, B +2');
    });

    test('đơn của mình mở Đơn từ, đơn người khác mở Duyệt đơn', () {
      expect(CalendarPendingItem.tryParse(row(user: 'u-me'))!.isOwn('u-me'), isTrue);
      expect(CalendarPendingItem.tryParse(row())!.isOwn('u-me'), isFalse);
      expect(CalendarPendingItem.tryParse(row(link: '/modules/hrm/requests?request=p1'))!.isOwn('u-me'), isTrue);
    });

    test('hiện khối khi là quản lý hoặc có đơn; nhân viên không có đơn thì ẩn', () {
      expect(pendingEligible(peopleCount: 1, pendingCount: 0), isFalse);
      expect(pendingEligible(peopleCount: 1, pendingCount: 1), isTrue);
      expect(pendingEligible(peopleCount: 4, pendingCount: 0), isTrue);
    });
  });
}

void pendingOnDayTests() {
  test('dòng phụ: công tác có nơi đến thì "Công tác · Nơi đến", nghỉ phép giữ tên loại', () {
    final trip = CalendarPendingItem.tryParse({...row(kind: 'TRIP'), 'destination': ' Bình Phước '})!;
    expect(trip.destination, 'Bình Phước');
    expect(pendingSubtitle(trip), 'Công tác · Bình Phước');
    expect(pendingSubtitle(CalendarPendingItem.tryParse(row(kind: 'TRIP'))!), 'Công tác');
    expect(pendingSubtitle(CalendarPendingItem.tryParse(row())!), 'Phép năm');
  });

  group('pendingOnDay', () {
    test('đơn nhiều ngày hiện ở mọi ngày nó phủ, kể cả hai đầu; ngày khác thì không', () {
      final items = [
        CalendarPendingItem.tryParse(row(id: 'a', from: '2026-12-10', to: '2026-12-12'))!,
        CalendarPendingItem.tryParse(row(id: 'b', from: '2026-12-12', to: '2026-12-12'))!,
      ];
      expect(pendingOnDay(items, DateTime(2026, 12, 9)), isEmpty);
      expect(pendingOnDay(items, DateTime(2026, 12, 10)).map((i) => i.requestId), ['a']);
      expect(pendingOnDay(items, DateTime(2026, 12, 12, 15)).map((i) => i.requestId), ['a', 'b']);
      expect(pendingOnDay(items, DateTime(2026, 12, 13)), isEmpty);
    });
  });
}
