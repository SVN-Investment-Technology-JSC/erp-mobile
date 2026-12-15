import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/calendar/domain/calendar_fleet_request.dart';
import 'package:power_quality_analysis/features/calendar/domain/calendar_models.dart';

CalendarFleetRequest req(
  String id, {
  String name = 'An',
  DateTime? start,
  DateTime? end,
  String status = 'PENDING',
  String? preferred,
  String? dispatchStatus,
}) =>
    CalendarFleetRequest(
      id: id,
      requesterUserId: 'u-$id',
      requesterName: name,
      startAt: start ?? DateTime(2026, 12, 21, 8),
      endAt: end ?? DateTime(2026, 12, 21, 17),
      destination: 'Tây Ninh',
      purpose: 'Khảo sát',
      status: status,
      preferredVehicleId: preferred,
      dispatchStatus: dispatchStatus,
    );

void main() {
  group('Đăng ký xe: đọc dữ liệu máy chủ', () {
    test('đọc đủ trường: ưu tiên, dự án, người đi cùng, xe đã xếp, đăng ký và chuyến trùng giờ', () {
      final r = CalendarFleetRequest.fromJson({
        'id': 'r1',
        'requesterUserId': 'u1',
        'requesterName': 'Nguyễn Văn An',
        'startAt': '2026-12-21T01:00:00.000Z',
        'endAt': '2026-12-21T10:00:00.000Z',
        'origin': 'Văn phòng',
        'destination': 'Tây Ninh',
        'purpose': 'Khảo sát',
        'passengers': 3,
        'passengerUsers': [
          {'userId': 'u2', 'name': 'Bình'}
        ],
        'priority': 'URGENT',
        'projects': [
          {'id': 'p1', 'code': 'DA01', 'name': 'Dự án một'}
        ],
        'preferredVehicleId': 'v1',
        'preferredVehicleName': '51A-1',
        'notifyBoss': true,
        'notifyUsers': [],
        'status': 'APPROVED',
        'decisionByName': 'Chị Hà',
        'dispatch': {'id': 'd1', 'plateNo': '51A-1', 'vehicleName': 'Innova', 'driverName': 'Tài', 'status': 'CANCELLED'},
        'rivals': [
          {'requestId': 'r2', 'requesterName': 'Bình', 'priority': 'HIGH', 'startAt': '2026-12-21T02:00:00.000Z', 'endAt': '2026-12-21T05:00:00.000Z', 'projects': ['DA09'], 'sameVehicle': true}
        ],
        'busy': [
          {'dispatchId': 'd9', 'vehicleId': 'v2', 'plateNo': '51B-2', 'driverId': 'dr1', 'driverName': 'Tài', 'startAt': '2026-12-21T00:00:00.000Z', 'endAt': '2026-12-21T03:00:00.000Z'}
        ],
      });
      expect(r.priority, 'URGENT');
      expect(r.passengers, 3);
      expect(r.passengerUsers.single.name, 'Bình');
      expect(r.projectCodes, 'DA01');
      expect(r.tripCancelled, isTrue);
      expect(r.statusLabel, 'Đã duyệt, chuyến đã huỷ');
      expect(r.conflictCount, 2);
      expect(r.busyVehicleIds, {'v2'});
      expect(r.busyDriverIds, {'dr1'});
      expect(r.rivals.single.sameVehicle, isTrue);
    });

    test('nhãn trạng thái và ưu tiên tiếng Việt; chỉ chờ duyệt hoặc được trả lại mới sửa được', () {
      expect(['PENDING', 'APPROVED', 'REJECTED', 'RETURNED', 'CANCELLED'].map(fleetRequestStatusLabel), ['Chờ duyệt', 'Đã duyệt', 'Từ chối', 'Cần chỉnh sửa', 'Đã huỷ']);
      expect(kFleetRequestPriorities.map(fleetRequestPriorityLabel), ['Thấp', 'Bình thường', 'Cao', 'Khẩn']);
      expect(fleetRequestPriorityRank('URGENT') > fleetRequestPriorityRank('HIGH'), isTrue);
      expect(req('a').isEditable, isTrue);
      expect(req('a', status: 'RETURNED').isEditable, isTrue);
      expect(['APPROVED', 'REJECTED', 'CANCELLED'].any((s) => req('a', status: s).isEditable), isFalse);
    });

    test('khoảng giờ cùng ngày gọn, khác ngày ghi đủ', () {
      expect(fleetRequestWhen(DateTime(2026, 12, 21, 8), DateTime(2026, 12, 21, 17)), '21/12/2026 08:00 - 17:00');
      expect(fleetRequestWhen(DateTime(2026, 12, 21, 8), DateTime(2026, 12, 22, 12)), '21/12/2026 08:00 - 22/12/2026 12:00');
    });

    test('scope: quyền đăng ký, duyệt và luồng; máy chủ cũ không trả thì tắt hết', () {
      final on = CalendarScope.fromJson({'selfUserId': 'u', 'canRequestFleet': true, 'canApproveFleet': true, 'fleetRequestsEnabled': true, 'fleetRequestsAvailable': true, 'people': []});
      expect([on.canRequestFleet, on.canApproveFleet, on.fleetRequestsEnabled, on.fleetRequestsAvailable], [true, true, true, true]);
      final old = CalendarScope.fromJson({'selfUserId': 'u', 'canDispatch': true, 'people': []});
      expect([old.canRequestFleet, old.canApproveFleet, old.fleetRequestsEnabled, old.fleetRequestsAvailable], [false, false, false, false]);
      expect(CalendarSettings.fromJson({'eventTypes': [], 'rooms': [], 'dayStart': '08:00', 'dayEnd': '18:00'}).dayStart, '08:00');
      expect(CalendarSettings.fromJson({'eventTypes': [], 'rooms': []}).dayEnd, '17:00');
    });
  });

  group('Biểu mẫu đăng ký xe', () {
    test('chọn nhanh cả ngày, buổi sáng, buổi chiều theo giờ làm việc; chọn giờ không có giờ cố định', () {
      expect(fleetDayPartTimes(FleetDayPart.day, '07:30', '17:00'), (start: '07:30', end: '17:00'));
      expect(fleetDayPartTimes(FleetDayPart.morning, '07:30', '17:00'), (start: '07:30', end: '12:00'));
      expect(fleetDayPartTimes(FleetDayPart.afternoon, '07:30', '17:00'), (start: '13:00', end: '17:00'));
      expect(fleetDayPartTimes(FleetDayPart.custom, '07:30', '17:00'), isNull);
      expect(fleetAtTime(DateTime(2026, 12, 21), '07:30'), DateTime(2026, 12, 21, 7, 30));
    });

    test('kiểm tra: giờ về sau giờ đi, điểm đến và mục đích bắt buộc, số người hợp lệ', () {
      final d = FleetRequestDraft(start: DateTime(2026, 12, 21, 8), end: DateTime(2026, 12, 21, 17));
      expect(d.validate(), 'Nhập điểm đến.');
      d.destination = 'Đồng Nai';
      expect(d.validate(), 'Nhập mục đích, nội dung chuyến đi.');
      d.purpose = 'Giao hàng';
      expect(d.validate(), isNull);
      d.passengers = 'abc';
      expect(d.validate(), 'Số người đi phải từ 0 đến 200.');
      d.passengers = '4';
      d.end = DateTime(2026, 12, 21, 7);
      expect(d.validate(), 'Giờ về phải sau giờ đi.');
    });

    test('nội dung gửi: không có tài xế, giờ UTC, trường rỗng thành null, mức ưu tiên và cờ báo lãnh đạo', () {
      final d = FleetRequestDraft(
        start: DateTime.utc(2026, 12, 21, 1),
        end: DateTime.utc(2026, 12, 21, 10),
        destination: ' Đồng Nai ',
        purpose: 'Giao hàng',
        passengers: '4',
        priority: 'HIGH',
        notifyBoss: true,
        preferredVehicleId: '',
        projects: [
          {'id': 'p1', 'code': 'DA01', 'name': 'Dự án'}
        ],
      );
      final p = d.toPayload();
      expect(p['destination'], 'Đồng Nai');
      expect(p['origin'], isNull);
      expect(p['passengers'], 4);
      expect(p['priority'], 'HIGH');
      expect(p['notifyBoss'], true);
      expect(p['preferredVehicleId'], isNull);
      expect(p['startAt'], '2026-12-21T01:00:00.000Z');
      expect(p.containsKey('driverId'), isFalse);
      expect((p['projects'] as List).single, {'id': 'p1', 'code': 'DA01', 'name': 'Dự án'});
    });

    test('sửa đăng ký cũ giữ nguyên các trường', () {
      final d = FleetRequestDraft.fromRequest(req('a', preferred: 'v1'));
      expect(d.destination, 'Tây Ninh');
      expect(d.preferredVehicleId, 'v1');
      expect(d.start, DateTime(2026, 12, 21, 8));
    });

    test('người trong cây đơn vị gom phẳng, không trùng, theo tên', () {
      const tree = CalendarPeopleTree(
        units: [
          CalendarPeopleTreeUnit(id: 'a', name: 'A', people: [CalendarPeopleTreePerson(userId: 'u2', fullName: 'Bình')], children: [
            CalendarPeopleTreeUnit(id: 'a1', name: 'A1', people: [CalendarPeopleTreePerson(userId: 'u1', fullName: 'An')], children: []),
          ]),
        ],
        unassigned: [CalendarPeopleTreePerson(userId: 'u2', fullName: 'Bình'), CalendarPeopleTreePerson(userId: 'u3', fullName: 'Cường')],
      );
      expect(fleetFlattenPeople(tree).map((p) => p.userId), ['u1', 'u2', 'u3']);
    });
  });

  group('Duyệt nhiều đăng ký một lượt', () {
    final a = req('a', name: 'An', start: DateTime(2026, 12, 21, 8), end: DateTime(2026, 12, 21, 12));
    final b = req('b', name: 'Bình', start: DateTime(2026, 12, 21, 10), end: DateTime(2026, 12, 21, 14));
    final c = req('c', name: 'Cường', start: DateTime(2026, 12, 22, 8), end: DateTime(2026, 12, 22, 12));

    test('mỗi đăng ký được chọn phải có xe', () {
      expect(buildFleetBatch([], {}).error, 'Chọn ít nhất một đăng ký để duyệt.');
      expect(buildFleetBatch([a], {}).error, contains('Chọn xe cho đăng ký của An'));
    });

    test('chặn sớm hai đăng ký trùng giờ cùng xe hoặc cùng tài xế; khác ngày cùng xe được', () {
      expect(buildFleetBatch([a, b], {'a': const FleetBatchPick(vehicleId: 'v1'), 'b': const FleetBatchPick(vehicleId: 'v1')}).error, contains('cùng một xe'));
      expect(buildFleetBatch([a, b], {'a': const FleetBatchPick(vehicleId: 'v1', driverId: 'd'), 'b': const FleetBatchPick(vehicleId: 'v2', driverId: 'd')}).error, contains('cùng một tài xế'));
      final ok = buildFleetBatch([a, c], {'a': const FleetBatchPick(vehicleId: 'v1'), 'c': const FleetBatchPick(vehicleId: 'v1')});
      expect(ok.error, isNull);
      expect(ok.payload, {
        'items': [
          {'requestId': 'a', 'vehicleId': 'v1', 'driverId': null},
          {'requestId': 'c', 'vehicleId': 'v1', 'driverId': null},
        ]
      });
    });
  });
}
