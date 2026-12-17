import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:power_quality_analysis/features/attendance/data/models/hrm_attendance_models.dart';
import 'package:power_quality_analysis/features/attendance/data/services/hrm_attendance_service.dart';
import 'package:power_quality_analysis/features/hrm/data/models/hrm_models.dart';
import 'package:power_quality_analysis/features/requests/domain/request_group_logic.dart';

class _RecordingAdapter implements HttpClientAdapter {
  final List<RequestOptions> calls = [];

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    calls.add(options);
    final body = options.method == 'POST'
        ? {
            'data': {
              'id': 'ot-1',
              'status': 'PENDING',
              'workDate': '2026-12-02',
              'groupId': 'ot-1',
            }
          }
        : {'data': <dynamic>[]};
    return ResponseBody.fromString(jsonEncode(body), 200, headers: {
      Headers.contentTypeHeader: ['application/json'],
    });
  }

  @override
  void close({bool force = false}) {}
}

Map<String, dynamic> _range(String id, String from, String to, int minutes, {String? rest}) => {
      'id': id,
      'workDate': from.substring(0, 10),
      'fromAt': from,
      'toAt': to,
      'plannedMinutes': minutes,
      'status': 'PENDING',
      'nextDayRest': ?rest,
    };

void main() {
  group('Tạo đơn làm thêm nhiều khoản', () {
    test('3 khoảng -> đúng MỘT lần POST ot-requests kèm extraRanges', () async {
      final adapter = _RecordingAdapter();
      final dio = Dio(BaseOptions(baseUrl: 'http://localhost'))..httpClientAdapter = adapter;
      final service = HrmAttendanceService(dio: dio);

      final drafts = [
        const OtRangeDraft(fromAt: '2026-12-02T10:00:00.000Z', toAt: '2026-12-02T18:00:00.000Z', nextDayRest: 'FULL'),
        const OtRangeDraft(fromAt: '2026-12-03T10:00:00.000Z', toAt: '2026-12-03T17:00:00.000Z'),
        const OtRangeDraft(fromAt: '2026-12-04T10:00:00.000Z', toAt: '2026-12-04T17:00:00.000Z', nextDayRest: 'HALF'),
      ];
      await service.createCorrection(
        employeeId: '11111111-1111-1111-1111-111111111111',
        reasonId: '22222222-2222-2222-2222-222222222222',
        requestDate: '2026-12-02',
        fromDate: '2026-12-02',
        toDate: '2026-12-03',
        newCheckInAt: drafts.first.fromAt,
        newCheckOutAt: drafts.first.toAt,
        reason: '[Làm thêm giờ] Chạy tiến độ',
        duration: 8,
        requestKind: 'OVERTIME',
        nextDayRest: 'FULL',
        extraRanges: buildOtExtraRanges(drafts),
      );

      final posts = adapter.calls.where((c) => c.method == 'POST' && c.path.contains('ot-requests')).toList();
      expect(posts.length, 1, reason: 'đơn nhiều khoản chỉ được gửi MỘT yêu cầu');
      expect(posts.single.path, contains('/hrm/v1/ot-requests'));
      final body = posts.single.data as Map<String, dynamic>;
      expect(body['nextDayRest'], 'FULL');
      final extras = body['extraRanges'] as List;
      expect(extras.length, 2);
      expect(extras[0]['fromAt'], '2026-12-03T10:00:00.000Z');
      expect(extras[0]['nextDayRest'], 'NONE');
      expect(extras[1]['toAt'], '2026-12-04T17:00:00.000Z');
      expect(extras[1]['nextDayRest'], 'HALF');
    });

    test('một khoảng -> một POST, không gửi extraRanges', () async {
      final adapter = _RecordingAdapter();
      final service = HrmAttendanceService(dio: Dio(BaseOptions(baseUrl: 'http://localhost'))..httpClientAdapter = adapter);
      await service.createCorrection(
        employeeId: '11111111-1111-1111-1111-111111111111',
        reasonId: '22222222-2222-2222-2222-222222222222',
        requestDate: '2026-12-02',
        newCheckInAt: '2026-12-02T10:00:00.000Z',
        newCheckOutAt: '2026-12-02T13:00:00.000Z',
        reason: '[Làm thêm giờ] x',
        duration: 3,
        requestKind: 'OVERTIME',
        extraRanges: buildOtExtraRanges(const [
          OtRangeDraft(fromAt: '2026-12-02T10:00:00.000Z', toAt: '2026-12-02T13:00:00.000Z'),
        ]),
      );
      final posts = adapter.calls.where((c) => c.method == 'POST' && c.path.contains('ot-requests')).toList();
      expect(posts.length, 1);
      expect((posts.single.data as Map).containsKey('extraRanges'), isFalse);
    });

    test('nextDayRest lạ được đưa về NONE', () {
      final r = buildOtExtraRanges(const [
        OtRangeDraft(fromAt: 'a', toAt: 'b'),
        OtRangeDraft(fromAt: 'c', toAt: 'd', nextDayRest: 'WHATEVER'),
      ])!;
      expect(r.single['nextDayRest'], 'NONE');
    });
  });

  group('Gom nhóm hiển thị', () {
    test('khoản bổ sung bị ẩn, khoản chính và đơn rời giữ nguyên', () {
      expect(isGroupFollower('b', 'a'), isTrue);
      expect(isGroupFollower('a', 'a'), isFalse);
      expect(isGroupFollower('c', null), isFalse);
      expect(isGroupFollower('c', ''), isFalse);
      expect(isGroupFollowerJson({'id': 'x', 'groupId': 'a'}), isTrue);
      expect(isGroupFollowerJson({'id': 'x', 'group_id': 'a'}), isTrue);
      expect(isGroupFollowerJson({'id': 'a', 'groupId': 'a'}), isFalse);
      expect(isGroupFollowerJson({'id': 'x'}), isFalse);
    });

    test('tóm tắt nhóm: số khoản và tổng giờ', () {
      final ranges = [
        HrmLeaveGroupRange.fromJson(_range('a', '2026-12-02T10:00:00.000Z', '2026-12-02T18:00:00.000Z', 480)),
        HrmLeaveGroupRange.fromJson(_range('b', '2026-12-03T10:00:00.000Z', '2026-12-03T15:30:00.000Z', 330)),
        HrmLeaveGroupRange.fromJson(_range('c', '2026-12-04T10:00:00.000Z', '2026-12-04T17:00:00.000Z', 420)),
      ];
      final s = summarizeOtGroup(ranges)!;
      expect(s.count, 3);
      expect(s.totalHours, closeTo(20.5, 1e-9));
      expect(s.periods.length, 3);
      expect(s.title, 'Làm thêm giờ — 3 khoản · 20,5 giờ');
    });

    test('thiếu dữ liệu hoặc một khoản -> null (rơi về hiển thị cũ)', () {
      expect(summarizeOtGroup(null), isNull);
      expect(summarizeOtGroup(const []), isNull);
      expect(
        summarizeOtGroup([HrmLeaveGroupRange.fromJson(_range('a', '2026-12-02T10:00:00.000Z', '2026-12-02T18:00:00.000Z', 480))]),
        isNull,
      );
    });

    test('HrmRequestItem: tổng giờ OT của nhóm và đơn rời', () {
      HrmRequestItem make(Map<String, dynamic> json) => HrmRequestItem.fromJson(json, forcedType: HrmRequestType.overtime);
      final grouped = make({
        'id': 'a',
        'groupId': 'a',
        'employeeId': 'e',
        'status': 'PENDING',
        'workDate': '2026-12-02',
        'plannedMinutes': 480,
        'groupRanges': [
          _range('a', '2026-12-02T10:00:00.000Z', '2026-12-02T18:00:00.000Z', 480),
          _range('b', '2026-12-03T10:00:00.000Z', '2026-12-03T17:00:00.000Z', 420),
        ],
      });
      expect(grouped.groupRanges!.length, 2);
      expect(grouped.totalOtHours, closeTo(15, 1e-9));

      final single = make({
        'id': 's',
        'employeeId': 'e',
        'status': 'PENDING',
        'workDate': '2026-12-02',
        'plannedMinutes': 180,
      });
      expect(single.groupRanges == null || single.groupRanges!.isEmpty, isTrue);
      expect(single.groupId, isNull);
    });
  });
}
