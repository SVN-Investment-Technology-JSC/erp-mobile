import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/hrm/requests/data/hrm_post_approval_service.dart';
import 'package:power_quality_analysis/features/hrm/requests/domain/post_approval_edit_logic.dart';

/// Dio giả: ghi lại yêu cầu và trả phản hồi định sẵn (hoặc ném lỗi mạng).
class FakeAdapter implements HttpClientAdapter {
  final List<RequestOptions> calls = [];
  final List<Object?> bodies = [];
  int status;
  dynamic body;
  bool networkError;

  FakeAdapter({this.status = 200, this.body, this.networkError = false});

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    calls.add(options);
    bodies.add(options.data);
    if (networkError) {
      throw DioException(requestOptions: options, type: DioExceptionType.connectionError);
    }
    return ResponseBody.fromString(jsonEncode(body), status, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  @override
  void close({bool force = false}) {}
}

HrmPostApprovalService serviceWith(FakeAdapter adapter) {
  final dio = Dio(BaseOptions(baseUrl: 'https://erp.test/api'))..httpClientAdapter = adapter;
  return HrmPostApprovalService(dio: dio);
}

Map<String, dynamic> record() => {
      'id': 'e-1',
      'requestKind': 'ot',
      'requestId': 'r-1',
      'batchId': 'b-1',
      'editNo': 1,
      'actorName': 'Quản lý A',
      'actorBasis': 'APPROVE_ALL',
      'actorBasisLabel': 'Quyền duyệt mọi đơn',
      'reason': 'Đổi giờ làm',
      'changes': [
        {'field': 'toAt', 'label': 'Đến', 'before': '20:00', 'after': '21:00'},
      ],
      'consequences': [
        {'code': 'OT_MINUTES', 'label': 'Giờ OT', 'detail': '2 giờ -> 3 giờ'},
      ],
      'before': {},
      'after': {},
      'createdAt': '2026-12-07T03:00:00Z',
    };

void main() {
  test('capability: GET đúng đường dẫn, parse record bọc trong data', () async {
    final a = FakeAdapter(body: {
      'data': {
        'requestKind': 'ot',
        'requestId': 'r-1',
        'canEdit': true,
        'editableFields': ['fromAt', 'toAt'],
        'groupMemberIds': ['r-1'],
        'editCount': 0,
        'updatedAt': '2026-12-07T01:00:00Z',
      }
    });
    final cap = await serviceWith(a).capability('ot', 'r-1');
    expect(a.calls.single.method, 'GET');
    expect(a.calls.single.path, '/hrm/v1/requests/ot/r-1/edit-approved/capability');
    expect(cap.canEdit, isTrue);
    expect(cap.updatedAt, '2026-12-07T01:00:00Z');
  });

  test('mã đơn có ký tự đặc biệt được mã hoá trong đường dẫn', () async {
    final a = FakeAdapter(body: {'data': {}});
    await serviceWith(a).capability('business_trip', 'a/b c');
    expect(a.calls.single.path, '/hrm/v1/requests/business_trip/a%2Fb%20c/edit-approved/capability');
  });

  test('preview: POST không có idempotencyKey, body có reason, expectedUpdatedAt, changes', () async {
    final a = FakeAdapter(body: {
      'data': {
        'requestKind': 'ot',
        'requestId': 'r-1',
        'items': [
          {
            'requestId': 'r-1',
            'changes': [
              {'field': 'toAt', 'label': 'Đến', 'before': '20:00', 'after': '21:00'},
            ],
            'consequences': [],
          },
        ],
      }
    });
    final res = await serviceWith(a).preview(
      'ot',
      'r-1',
      reason: '  Đổi   giờ ',
      expectedUpdatedAt: '2026-12-07T01:00:00Z',
      changes: {'toAt': '2026-12-07T21:00'},
    );
    final call = a.calls.single;
    expect(call.method, 'POST');
    expect(call.path, '/hrm/v1/requests/ot/r-1/edit-approved/preview');
    expect(call.data, {
      'reason': 'Đổi giờ',
      'expectedUpdatedAt': '2026-12-07T01:00:00Z',
      'changes': {'toAt': '2026-12-07T21:00'},
    });
    expect(res.allChanges.single.after, '21:00');
  });

  test('edit: POST kèm expectedUpdatedAt và idempotencyKey (uuid), parse edits và versions', () async {
    final a = FakeAdapter(status: 201, body: {
      'data': {
        'requestKind': 'ot',
        'requestId': 'r-1',
        'edits': [record()],
        'versions': {'r-1': '2026-12-07T04:00:00Z'},
        'replayed': false,
      }
    });
    final res = await serviceWith(a).edit(
      'ot',
      'r-1',
      reason: 'Đổi giờ làm',
      expectedUpdatedAt: '2026-12-07T01:00:00Z',
      changes: {'toAt': '2026-12-07T21:00'},
    );
    final body = a.calls.single.data as Map;
    expect(a.calls.single.path, '/hrm/v1/requests/ot/r-1/edit-approved');
    expect(body['expectedUpdatedAt'], '2026-12-07T01:00:00Z');
    expect(body['reason'], 'Đổi giờ làm');
    expect(body['changes'], {'toAt': '2026-12-07T21:00'});
    expect(body['idempotencyKey'], matches(RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$')));
    expect(res.edits.single.editNo, 1);
    expect(res.versions['r-1'], '2026-12-07T04:00:00Z');
    expect(res.replayed, isFalse);
  });

  test('edit dùng lại idempotencyKey được truyền (gửi lại sau lỗi mạng)', () async {
    final a = FakeAdapter(body: {'data': {'edits': [], 'versions': {}, 'replayed': true}});
    final res = await serviceWith(a).edit(
      'leave',
      'r-2',
      reason: 'Lý do chỉnh sửa',
      expectedUpdatedAt: 'v',
      changes: {'description': 'x'},
      idempotencyKey: 'fixed-key',
    );
    expect((a.calls.single.data as Map)['idempotencyKey'], 'fixed-key');
    expect(res.replayed, isTrue);
  });

  test('history: GET, mới nhất trước theo thứ tự máy chủ', () async {
    final a = FakeAdapter(body: {
      'data': {
        'requestKind': 'ot',
        'requestId': 'r-1',
        'edits': [record()..['id'] = 'e-2'..['editNo'] = 2, record()],
      }
    });
    final h = await serviceWith(a).history('ot', 'r-1');
    expect(a.calls.single.path, '/hrm/v1/requests/ot/r-1/edit-approved/history');
    expect(h.edits.map((e) => e.editNo), [2, 1]);
  });

  group('xử lý lỗi', () {
    Future<HrmPostApprovalException> failing(int status, Object? body) async {
      final a = FakeAdapter(status: status, body: body);
      try {
        await serviceWith(a).edit('ot', 'r-1', reason: 'Lý do chỉnh sửa', expectedUpdatedAt: 'v', changes: {'description': 'x'});
      } on HrmPostApprovalException catch (e) {
        return e;
      }
      fail('phải ném HrmPostApprovalException');
    }

    test('409 HRM_STALE_VERSION', () async {
      final e = await failing(409, {'statusCode': 409, 'code': 'HRM_STALE_VERSION', 'message': 'Đơn đã thay đổi'});
      expect(e.isStale, isTrue);
      expect(e.statusCode, 409);
      expect(e.message, kPostApprovalStaleMessage);
    });

    test('409 HRM_PERIOD_LOCKED báo rõ kỳ đã chốt', () async {
      final e = await failing(409, {
        'statusCode': 409,
        'code': 'HRM_PERIOD_LOCKED',
        'message': 'Kỳ công/lương tháng 12/2026 đã chốt, cần mở lại kỳ trước khi sửa.',
      });
      expect(e.isPeriodLocked, isTrue);
      expect(e.message, contains('12/2026'));
      expect(e.message, contains('đã chốt'));
    });

    test('400 các mã còn lại: hiện thông báo tiếng Việt từ máy chủ', () async {
      for (final code in ['HRM_POST_APPROVAL_UNSUPPORTED', 'HRM_EDIT_SELF_EDIT', 'HRM_EDIT_APPROVERS_DISABLED', 'HRM_COMP_OFF_ACCRUED']) {
        final e = await failing(400, {'statusCode': 400, 'code': code, 'message': 'Thông báo cho $code'});
        expect(e.code, code);
        expect(e.message, 'Thông báo cho $code');
        expect(e.kind, PostApprovalErrorKind.other);
      }
    });

    test('lỗi máy chủ 500 và mất mạng', () async {
      final e500 = await failing(500, {'statusCode': 500});
      expect(e500.message, contains('HTTP 500'));
      final net = FakeAdapter(networkError: true);
      await expectLater(
        serviceWith(net).capability('ot', 'r-1'),
        throwsA(isA<HrmPostApprovalException>().having((e) => e.message, 'message', contains('kết nối'))),
      );
    });
  });
}
