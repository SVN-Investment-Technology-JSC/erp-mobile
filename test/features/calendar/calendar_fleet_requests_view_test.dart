import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/calendar/data/calendar_service.dart';
import 'package:power_quality_analysis/features/calendar/domain/calendar_fleet_request.dart';
import 'package:power_quality_analysis/features/calendar/domain/calendar_models.dart';
import 'package:power_quality_analysis/features/calendar/presentation/widgets/calendar_fleet_requests_view.dart';

class FakeService extends Fake implements CalendarService {
  final List<CalendarFleetRequest> queue;
  final List<CalendarFleetRequest> mine;
  final calls = <String>[];
  Map<String, dynamic>? batchPayload;

  FakeService({this.queue = const [], this.mine = const []});

  @override
  Future<List<CalendarFleetRequest>> getFleetRequests(String view, {String? status}) async {
    calls.add('list:$view');
    return view == 'queue' ? queue : view == 'mine' ? mine : const [];
  }

  @override
  Future<CalendarFleetRequest> approveFleetRequest(String id, {required String vehicleId, String? driverId}) async {
    calls.add('approve:$id:$vehicleId:${driverId ?? ''}');
    return queue.first;
  }

  @override
  Future<CalendarFleetRequest> rejectFleetRequest(String id, String reason) async {
    calls.add('reject:$id:$reason');
    return queue.first;
  }

  @override
  Future<List<CalendarFleetRequest>> approveFleetRequestsBatch(Map<String, dynamic> payload) async {
    batchPayload = payload;
    return queue;
  }
}

const vehicles = [
  CalendarFleetVehicle(id: 'v1', plateNo: '51A-111.11', name: 'Innova', seats: 7),
  CalendarFleetVehicle(id: 'v2', plateNo: '51B-222.22', name: 'Transit', seats: 16),
];
const drivers = [CalendarFleetDriver(id: 'dr1', name: 'Anh Tài')];

CalendarFleetRequest pending(String id, String name, {String priority = 'NORMAL', String? preferred, List<CalendarFleetRequestRival> rivals = const [], List<CalendarFleetRequestBusy> busy = const []}) => CalendarFleetRequest(
      id: id,
      requesterUserId: 'u-$id',
      requesterName: name,
      startAt: DateTime(2026, 12, 21, 8),
      endAt: DateTime(2026, 12, 21, 17),
      destination: 'Tây Ninh',
      purpose: 'Khảo sát',
      priority: priority,
      preferredVehicleId: preferred,
      rivals: rivals,
      busy: busy,
    );

Future<void> mountSheet(WidgetTester tester, Widget child) async {
  tester.view.physicalSize = const Size(800, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(home: Scaffold(body: child)));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Hộp duyệt: đăng ký trùng giờ và chuyến đã xếp xếp dọc kèm ưu tiên, dự án; duyệt gửi xe đã chọn', (tester) async {
    final service = FakeService(queue: [pending('r1', 'Nguyễn Văn An', preferred: 'v1')]);
    final request = CalendarFleetRequest(
      id: 'r1',
      requesterUserId: 'u1',
      requesterName: 'Nguyễn Văn An',
      startAt: DateTime(2026, 12, 21, 8),
      endAt: DateTime(2026, 12, 21, 17),
      destination: 'Tây Ninh',
      purpose: 'Khảo sát',
      preferredVehicleId: 'v1',
      rivals: [
        CalendarFleetRequestRival(requestId: 'r2', requesterName: 'Trần Thị Bình', priority: 'URGENT', startAt: DateTime(2026, 12, 21, 9), endAt: DateTime(2026, 12, 21, 12), destination: 'Biên Hoà', projects: const ['DA09'], sameVehicle: true),
      ],
      busy: [
        CalendarFleetRequestBusy(dispatchId: 'd9', vehicleId: 'v2', plateNo: '51B-222.22', driverId: 'dr1', driverName: 'Anh Tài', startAt: DateTime(2026, 12, 21, 7), endAt: DateTime(2026, 12, 21, 10), destination: 'Vũng Tàu'),
      ],
    );
    await mountSheet(tester, FleetRequestReviewSheet(service: service, request: request, vehicles: vehicles, drivers: drivers));
    expect(find.text('Trùng giờ: so sánh để chọn (2)'), findsOneWidget);
    expect(find.text('Đăng ký đang xem'), findsOneWidget);
    expect(find.text('Trần Thị Bình'), findsOneWidget);
    expect(find.text('Khẩn'), findsWidgets);
    expect(find.text('Cùng chọn một xe mong muốn'), findsOneWidget);
    expect(find.text('Xe 51B-222.22, tài xế Anh Tài'), findsOneWidget);
    expect(find.text('Chuyến đã xếp, xe này đang bận'), findsOneWidget);
    await tester.tap(find.text('Duyệt và xếp xe'));
    await tester.pumpAndSettle();
    expect(service.calls, ['approve:r1:v1:']);
  });

  testWidgets('Hộp duyệt: từ chối cần lý do rồi mới gửi', (tester) async {
    final service = FakeService(queue: [pending('r1', 'An')]);
    await mountSheet(tester, FleetRequestReviewSheet(service: service, request: pending('r1', 'An'), vehicles: vehicles, drivers: drivers));
    await tester.tap(find.text('Từ chối'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Xác nhận từ chối'));
    await tester.pumpAndSettle();
    expect(find.text('Nhập lý do.'), findsOneWidget);
    expect(service.calls, isEmpty);
    await tester.enterText(find.byType(TextField), 'Trùng chuyến khẩn');
    await tester.tap(find.text('Xác nhận từ chối'));
    await tester.pumpAndSettle();
    expect(service.calls, ['reject:r1:Trùng chuyến khẩn']);
  });

  testWidgets('Hộp duyệt: chưa chọn xe thì báo, không gọi máy chủ', (tester) async {
    final service = FakeService(queue: [pending('r1', 'An')]);
    await mountSheet(tester, FleetRequestReviewSheet(service: service, request: pending('r1', 'An'), vehicles: vehicles, drivers: drivers));
    await tester.tap(find.text('Duyệt và xếp xe'));
    await tester.pumpAndSettle();
    expect(find.text('Chọn xe để duyệt.'), findsOneWidget);
    expect(service.calls, isEmpty);
  });

  testWidgets('Màn Đăng ký xe: người duyệt có ba tab, người chỉ đăng ký chỉ có Đăng ký của tôi và nút đăng ký theo luồng bật', (tester) async {
    final service = FakeService(queue: [pending('a', 'An', priority: 'URGENT', preferred: 'v1'), pending('b', 'Bình')]);
    await tester.pumpWidget(MaterialApp(home: FleetRequestsScreen(service: service, vehicles: vehicles, drivers: drivers, canRequest: true, canApprove: true, enabled: true)));
    await tester.pumpAndSettle();
    expect(find.text('Chờ duyệt (2)'), findsOneWidget);
    expect(find.text('Của tôi'), findsOneWidget);
    expect(find.text('Lịch sử'), findsOneWidget);
    expect(find.text('Đăng ký xe'), findsWidgets);
    expect(service.calls, ['list:queue']);

    await tester.pumpWidget(const SizedBox());
    final only = FakeService(mine: [pending('m', 'Tôi')]);
    await tester.pumpWidget(MaterialApp(home: FleetRequestsScreen(service: only, vehicles: vehicles, drivers: drivers, canRequest: true, canApprove: false, enabled: false)));
    await tester.pumpAndSettle();
    expect(find.byType(TabBar), findsNothing);
    expect(find.text('Lịch sử'), findsNothing);
    expect(only.calls, ['list:mine']);
    expect(find.text('Luồng đăng ký xe đang tắt: không nhận đăng ký mới. Đăng ký đang chờ vẫn duyệt được.'), findsOneWidget);
    expect(find.byType(FloatingActionButton), findsNothing);
  });

  testWidgets('Duyệt nhiều: tick hai đăng ký, thiếu xe thì báo; đủ xe thì gửi một yêu cầu batch', (tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final service = FakeService(queue: [pending('a', 'An', preferred: 'v1'), pending('b', 'Bình')]);
    await tester.pumpWidget(MaterialApp(home: FleetRequestsScreen(service: service, vehicles: vehicles, drivers: drivers, canRequest: false, canApprove: true, enabled: true)));
    await tester.pumpAndSettle();
    final boxes = find.byType(Checkbox);
    expect(boxes, findsNWidgets(2));
    await tester.tap(boxes.first);
    await tester.tap(boxes.last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Duyệt đã chọn (2)'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Chọn xe cho đăng ký của Bình'), findsOneWidget);
    expect(service.batchPayload, isNull);
    await tester.tap(boxes.last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Duyệt đã chọn (1)'));
    await tester.pumpAndSettle();
    expect(service.batchPayload, {
      'items': [
        {'requestId': 'a', 'vehicleId': 'v1', 'driverId': null}
      ]
    });
  });
}
