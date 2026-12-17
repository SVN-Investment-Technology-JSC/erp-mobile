import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/attendance/data/models/hrm_attendance_models.dart';
import 'package:power_quality_analysis/features/attendance/data/services/linkable_projects.dart';
import 'package:power_quality_analysis/features/requests/presentation/utils/request_adjustment.dart';
import 'package:power_quality_analysis/features/workspace/data/models/workspace_models.dart';

ProjectItem project(String id, String status, {String? role = 'member', String? archivedAt, List<String>? perms}) =>
    ProjectItem.fromJson({
      'id': id,
      'code': 'C-$id',
      'name': 'Dự án $id',
      'status': status,
      'myRole': role,
      'myPermissions': ?perms,
      'archivedAt': ?archivedAt,
    });

void main() {
  group('Dự án gắn đơn (web loadLinkableProjects 2026-12-05)', () {
    test('chỉ dự án đang thực hiện; bỏ hoàn thành, huỷ, tạm dừng, lập kế hoạch, lưu trữ và dự án không tham gia', () {
      final list = filterLinkableProjects([
        project('5', 'cancelled'),
        project('1', 'planning'),
        project('2', 'active'),
        project('3', 'on_hold'),
        project('4', 'completed'),
        project('6', 'active', archivedAt: '2026-11-01T00:00:00Z'),
        project('7', 'active', role: null),
        project('8', 'active', role: 'viewer', perms: const ['project.view']),
        project('9', 'active', role: 'viewer', perms: const ['project.update_related']),
      ]);
      expect(list.map((p) => p.id), ['2', '9']);
    });

    test('không còn dự án nào hợp lệ thì trả rỗng (không rơi về mọi dự án)', () {
      expect(filterLinkableProjects([project('1', 'active', role: null)]), isEmpty);
    });

    test('nhãn trạng thái như web, mã lạ hiện nguyên mã', () {
      expect(hrmProjectStatusLabel('planning'), 'Đang lập kế hoạch');
      expect(hrmProjectStatusLabel('active'), 'Đang thực hiện');
      expect(hrmProjectStatusLabel('on_hold'), 'Tạm dừng');
      expect(hrmProjectStatusLabel('completed'), 'Hoàn thành');
      expect(hrmProjectStatusLabel('cancelled'), 'Đã huỷ');
      expect(hrmProjectStatusLabel('draft'), 'draft');
      expect(hrmProjectLinkStatusLabel('REGISTERING'), 'Đang gửi sang Workspace');
      expect(hrmProjectLinkStatusLabel('REGISTERED'), 'Đã ghi nhận');
      expect(hrmProjectLinkStatusLabel('REJECTED'), 'Workspace từ chối');
    });
  });

  group('Đơn điều chỉnh (?adjust=<loại>:<id>)', () {
    test('tách tham số', () {
      final p = parseAdjustParam('business_trip:abc-1');
      expect(p?.kind, 'business_trip');
      expect(p?.id, 'abc-1');
      expect(parseAdjustParam('abc'), isNull);
      expect(parseAdjustParam(':abc'), isNull);
      expect(parseAdjustParam(null), isNull);
    });

    test('điền sẵn từ đơn công tác gốc', () {
      final original = AttendanceCorrection(
        id: 'r-1',
        code: 'CT-0001',
        kind: 'business_trip',
        employeeId: 'e',
        requestDate: '2026-12-01',
        reason: '',
        description: '',
        status: 'CANCELLED',
        createdAt: '2026-12-01',
        rawDetails: const {
          'fromDate': '2026-12-02',
          'toDate': '2026-12-04',
          'reasonId': 'rs-1',
          'businessTripType': 'INTERSITE',
          'destination': 'Đà Nẵng',
          'projectId': 'p-1',
        },
      );
      final prefill = buildAdjustmentPrefill(original);
      expect(prefill.fromDate, DateTime(2026, 12, 2));
      expect(prefill.toDate, DateTime(2026, 12, 4));
      expect(prefill.reasonId, 'rs-1');
      expect(prefill.leaveTypeId, isNull);
      expect(prefill.description, 'Điều chỉnh đơn CT-0001');
      expect(prefill.businessTripType, 'INTERSITE');
      expect(prefill.destination, 'Đà Nẵng');
      expect(prefill.projectId, 'p-1');
    });

    test('đơn làm thêm giữ giờ, đơn nghỉ dùng loại nghỉ', () {
      AttendanceCorrection make(String kind, Map<String, dynamic> raw) => AttendanceCorrection(
            id: 'r',
            code: 'X-1',
            kind: kind,
            employeeId: 'e',
            requestDate: '2026-12-01',
            reason: '',
            description: '',
            status: 'CANCELLED',
            createdAt: '2026-12-01',
            rawDetails: raw,
          );
      final ot = buildAdjustmentPrefill(make('ot', {'workDate': '2026-12-03', 'startTime': '17:30:00', 'endTime': '20:00'}));
      expect(ot.fromDate, DateTime(2026, 12, 3));
      expect(ot.fromTime, const TimeOfDay(hour: 17, minute: 30));
      expect(ot.toTime, const TimeOfDay(hour: 20, minute: 0));
      final leave = buildAdjustmentPrefill(make('leave', {'fromDate': '2026-12-05', 'leaveTypeId': 'lt-1'}));
      expect(leave.leaveTypeId, 'lt-1');
      expect(leave.reasonId, isNull);
      expect(leave.toDate, DateTime(2026, 12, 5));
    });
  });
}
