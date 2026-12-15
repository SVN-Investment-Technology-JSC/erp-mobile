import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/calendar/data/calendar_service.dart';
import 'package:power_quality_analysis/features/calendar/domain/calendar_fleet_history.dart';
import 'package:power_quality_analysis/features/calendar/domain/calendar_models.dart';
import 'package:power_quality_analysis/features/calendar/presentation/widgets/calendar_fleet_history_view.dart';

class FakeService extends Fake implements CalendarService {
  final Future<CalendarDispatchHistory> Function() load;
  FakeService(this.load);

  @override
  Future<CalendarDispatchHistory> getFleetDispatchHistory(String id) => load();
}

void main() {
  group('Lịch sử điều chỉnh chuyến: đọc dữ liệu', () {
    test('đọc đủ: hành động, lúc nào, người làm, lý do, trường đổi cũ sang mới; bắt buộc lý do khi chuyến từ đăng ký', () {
      final h = CalendarDispatchHistory.fromJson({
        'available': true,
        'level': 'full',
        'requestId': 'r1',
        'entries': [
          {
            'id': 'h2',
            'action': 'UPDATED',
            'createdAt': '2026-12-21T03:00:00.000Z',
            'actorName': 'Chị Hà',
            'reason': 'Khách đổi giờ',
            'changes': [
              {'field': 'vehicle', 'label': 'Xe', 'from': '51A-1 (Innova)', 'to': '51B-2 (Transit)'},
              {'field': 'driver', 'label': 'Tài xế', 'from': null, 'to': 'Anh Tài'},
            ],
          },
          {'id': 'h1', 'action': 'APPROVED', 'createdAt': '2026-12-20T02:00:00.000Z', 'changes': []},
        ],
      });
      expect(h.reasonRequired, isTrue);
      expect(h.entries.map((e) => fleetHistoryActionLabel(e.action)), ['Điều chỉnh', 'Duyệt đăng ký, tạo chuyến']);
      expect(h.entries.first.changes.map((c) => c.text), ['Xe: 51A-1 (Innova) → 51B-2 (Transit)', 'Tài xế: Trống → Anh Tài']);
      expect(h.entries.first.whenText, endsWith(' · Chị Hà'));
      expect(h.entries.last.whenText.contains('·'), isFalse);
    });

    test('chuyến xếp trực tiếp hoặc chưa có bảng lịch sử: lý do không bắt buộc', () {
      expect(CalendarDispatchHistory.fromJson({'available': true, 'requestId': null, 'entries': []}).reasonRequired, isFalse);
      final off = CalendarDispatchHistory.fromJson({'available': false, 'requestId': 'r1', 'entries': []});
      expect(off.reasonRequired, isFalse);
      expect(off.entries, isEmpty);
    });

    test('lý do điều chỉnh: 3 đến 500 ký tự; bắt buộc hay không tuỳ chuyến', () {
      expect(fleetAdjustReasonError('  ', required: true), contains('Nhập lý do điều chỉnh'));
      expect(fleetAdjustReasonError('', required: false), isNull);
      expect(fleetAdjustReasonError('ab', required: false), 'Lý do điều chỉnh tối thiểu 3 ký tự.');
      expect(fleetAdjustReasonError('Khách đổi giờ', required: true), isNull);
      expect(fleetAdjustReasonError('x' * 501, required: true), 'Lý do điều chỉnh tối đa 500 ký tự.');
    });

    test('sửa chuyến gửi lại người dùng xe, số người, dự án nguyên gốc để không bị gỡ', () {
      final d = CalendarFleetDispatch.fromJson({
        'id': 'd1',
        'vehicleId': 'v1',
        'startAt': '2026-12-21T01:00:00.000Z',
        'endAt': '2026-12-21T10:00:00.000Z',
        'passengers': 4,
        'requesterUserId': 'u-an',
        'projects': [
          {'id': 'p1', 'code': 'DA01', 'name': 'Dự án'}
        ],
      });
      expect(d.passengersCount, 4);
      expect(d.projectItems, [
        {'id': 'p1', 'code': 'DA01', 'name': 'Dự án'}
      ]);
      expect(d.projects, ['DA01 · Dự án']);
    });
  });

  group('Lịch sử điều chỉnh chuyến: hiển thị', () {
    Future<void> mount(WidgetTester tester, Future<CalendarDispatchHistory> Function() load) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(child: FleetHistoryView(service: FakeService(load), dispatchId: 'd1')))));
      await tester.pumpAndSettle();
    }

    testWidgets('mới nhất trên cùng, hiện người làm, lý do và cũ sang mới', (tester) async {
      await mount(
        tester,
        () async => CalendarDispatchHistory.fromJson({
          'available': true,
          'requestId': 'r1',
          'entries': [
            {
              'id': 'h2',
              'action': 'UPDATED',
              'createdAt': '2026-12-21T03:00:00.000Z',
              'actorName': 'Chị Hà',
              'reason': 'Xe cũ hỏng',
              'changes': [
                {'field': 'vehicle', 'label': 'Xe', 'from': '51A-1', 'to': '51B-2'}
              ],
            },
            {'id': 'h1', 'action': 'APPROVED', 'createdAt': '2026-12-20T02:00:00.000Z', 'actorName': 'Anh Duyệt', 'changes': []},
          ],
        }),
      );
      expect(find.text('Điều chỉnh'), findsOneWidget);
      expect(find.text('Lý do: Xe cũ hỏng'), findsOneWidget);
      expect(find.text('Xe: 51A-1 → 51B-2'), findsOneWidget);
      expect(find.text('Duyệt đăng ký, tạo chuyến'), findsOneWidget);
      final first = tester.getTopLeft(find.text('Điều chỉnh')).dy;
      final second = tester.getTopLeft(find.text('Duyệt đăng ký, tạo chuyến')).dy;
      expect(first < second, isTrue);
    });

    testWidgets('chưa có bảng, chưa có điều chỉnh, không có quyền xem: báo một dòng', (tester) async {
      await mount(tester, () async => const CalendarDispatchHistory(available: false));
      expect(find.textContaining('chưa khả dụng'), findsOneWidget);
      await mount(tester, () async => const CalendarDispatchHistory(available: true));
      expect(find.text('Chưa có điều chỉnh nào.'), findsOneWidget);
      await mount(tester, () async => throw Exception('Bạn không có quyền xem lịch sử chuyến này.'));
      expect(find.text('Bạn không có quyền xem lịch sử chuyến này.'), findsOneWidget);
    });
  });
}
