import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/core/i18n/app_i18n.dart';
import 'package:power_quality_analysis/features/hrm/data/services/hrm_service.dart';
import 'package:power_quality_analysis/features/hrm/requests/data/hrm_approval_progress_service.dart';
import 'package:power_quality_analysis/features/hrm/requests/domain/approval_progress_logic.dart';
import 'package:power_quality_analysis/features/hrm/requests/presentation/widgets/hrm_multi_approver_section.dart';

class _Server implements HttpClientAdapter {
  final Map<String, ({int status, dynamic body})> routes;
  final List<RequestOptions> calls = [];
  _Server(this.routes);

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    calls.add(options);
    final key = routes.keys.firstWhere((k) => '${options.method} ${options.path}'.endsWith(k), orElse: () => '');
    final r = key.isEmpty ? (status: 404, body: {'statusCode': 404}) : routes[key]!;
    return ResponseBody.fromString(jsonEncode(r.body), r.status, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  @override
  void close({bool force = false}) {}
}

HrmApprovalProgressService _svc(_Server s) =>
    HrmApprovalProgressService(dio: Dio(BaseOptions(baseUrl: 'https://erp.test/api'))..httpClientAdapter = s);

Map<String, dynamic> _summary({bool myPartDone = true}) => {
      'requestKind': 'ot',
      'requestId': 'ot-1',
      'approvedCount': 1,
      'requiredCount': 2,
      'myPartDone': myPartDone,
      'approvedByMe': myPartDone,
      'waitingFor': ['Giám đốc (Trần Văn B)'],
      'approvers': [
        {
          'slotId': 'PRIMARY',
          'label': 'Quản lý trực tiếp (Nguyễn Văn A)',
          'status': 'approved',
          'actorName': 'Nguyễn Văn A',
          'at': '2026-12-07T03:30:00Z',
          'isMe': true,
          'comment': 'Đồng ý',
        },
        {'slotId': 'FALLBACK', 'label': 'Giám đốc (Trần Văn B)', 'status': 'pending', 'isMe': false},
      ],
    };

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await AppI18n.instance.init();
  });

  group('số ở bốn tab', () {
    test('đọc phản hồi hợp lệ', () {
      final c = parseApprovalTabCounts({
        'data': {'all': 10, 'mine': 3, 'processing': 4, 'done': 3, 'byKind': {}},
      });
      expect(c, const ApprovalTabCounts(all: 10, mine: 3, processing: 4, done: 3));
    });

    test('sai hình dạng thì null', () {
      expect(parseApprovalTabCounts(null), isNull);
      expect(parseApprovalTabCounts({'data': {'foo': 1}}), isNull);
      expect(parseApprovalTabCounts('lỗi'), isNull);
    });

    test('nhãn tab kèm số', () => expect(tabLabelWithCount('Chờ tôi duyệt', 3), 'Chờ tôi duyệt (3)'));

    test('dùng số máy chủ cho Chờ tôi duyệt khi chưa lọc; có lọc hoặc máy chủ cũ thì tự đếm', () {
      const local = ApprovalTabCounts(all: 20, mine: 5, processing: 6, done: 9);
      const server = ApprovalTabCounts(all: 99, mine: 4, processing: 50, done: 45);
      expect(resolveTabCounts(local: local, server: server, filtered: false),
          const ApprovalTabCounts(all: 20, mine: 4, processing: 6, done: 9));
      expect(resolveTabCounts(local: local, server: server, filtered: true), local);
      expect(resolveTabCounts(local: local, server: null, filtered: false), local);
    });
  });

  group('tiến độ và người duyệt', () {
    test('tên người trong nhãn suất', () {
      expect(personNameOf('Quản lý trực tiếp (Nguyễn Tấn Thịnh)'), 'Nguyễn Tấn Thịnh');
      expect(personNameOf('Giám đốc'), 'Giám đốc');
      expect(waitingNames(['Quản lý (A)', 'Giám đốc (B)']), 'A, B');
      expect(waitingNames(const []), '');
    });

    test('1/2 đã duyệt chỉ cho đơn từ 2 người duyệt', () {
      expect(approvalProgress(approvedCount: 1, requiredCount: 2, approverCount: 2), (done: 1, total: 2));
      expect(approvalProgress(approvedCount: 5, requiredCount: 2, approverCount: 2), (done: 2, total: 2));
      expect(approvalProgress(approvedCount: 1, requiredCount: 1, approverCount: 1), isNull);
      expect(approvalProgress(approvedCount: 0, requiredCount: 2, approverCount: 0), isNull);
    });

    test('parse danh sách tóm tắt', () {
      final map = parseDirectApprovals({
        'data': [_summary(), {'requestKind': '', 'requestId': 'x'}, 'rác'],
      });
      expect(map.length, 1);
      final s = map[directApprovalKey('OT', 'ot-1')]!;
      expect(s.myPartDone, isTrue);
      expect(s.waitingFor, ['Giám đốc (Trần Văn B)']);
      expect(s.progress, (done: 1, total: 2));
      expect(s.approvers[0].isMe, isTrue);
      expect(s.approvers[0].comment, 'Đồng ý');
      expect(s.approvers[0].at, isNotNull);
      expect(s.approvers[1].approved, isFalse);
      expect(s.approvers[1].displayName, 'Trần Văn B');
    });

    test('khoá cũ approvedByMe vẫn được nhận', () {
      final s = DirectApprovalSummary.fromJson({'requestKind': 'ot', 'requestId': '1', 'approvedByMe': true});
      expect(s.myPartDone, isTrue);
    });
  });

  group('nút theo myPartDone', () {
    test('quyết định chế độ', () {
      expect(approvalActionMode(isPending: true, canDecide: true, myPartDone: false), ApprovalActionMode.decide);
      expect(approvalActionMode(isPending: true, canDecide: true, myPartDone: true), ApprovalActionMode.myPartDone);
      expect(approvalActionMode(isPending: true, canDecide: false, myPartDone: false), ApprovalActionMode.none);
      expect(approvalActionMode(isPending: false, canDecide: true, myPartDone: true), ApprovalActionMode.none);
    });
  });

  group('lỗi 409', () {
    test('HRM_ALREADY_APPROVED_BY_ME giữ nguyên thông điệp máy chủ', () {
      final f = parseApprovalFailure(409, {
        'code': 'HRM_ALREADY_APPROVED_BY_ME',
        'message': 'Bạn đã duyệt phần của mình; đơn đang chờ Giám đốc (B) duyệt.',
        'waitingFor': ['Giám đốc (B)'],
        'approvedCount': 1,
        'requiredCount': 2,
      })!;
      expect(f.alreadyApprovedByMe, isTrue);
      expect(f.message, contains('đang chờ Giám đốc (B)'));
      expect(f.waitingFor, ['Giám đốc (B)']);
      expect(f.requiredCount, 2);
    });

    test('lỗi bọc trong error và lỗi không có thông điệp', () {
      expect(parseApprovalFailure(400, {'error': {'code': 'X', 'message': 'Kỳ lương đã chốt'}})!.message, 'Kỳ lương đã chốt');
      expect(parseApprovalFailure(500, {'statusCode': 500}), isNull);
      expect(parseApprovalFailure(500, null), isNull);
    });

    test('dựng body rút lại duyệt', () {
      expect(buildWithdrawBody('  Nhầm đơn  '), {'reason': 'Nhầm đơn'});
      expect(buildWithdrawBody('   '), isNull);
    });
  });

  group('dịch vụ (Dio giả)', () {
    test('đếm tab: gửi bộ lọc, đọc số; 404 (máy chủ cũ) thì null', () async {
      final ok = _Server({
        'GET /hrm/v1/request-approval-counts': (status: 200, body: {'data': {'all': 4, 'mine': 1, 'processing': 2, 'done': 1}}),
      });
      final c = await _svc(ok).fetchCounts(search: ' an ', department: 'KT');
      expect(c, const ApprovalTabCounts(all: 4, mine: 1, processing: 2, done: 1));
      expect(ok.calls.single.queryParameters, {'search': 'an', 'department': 'KT'});
      expect(await _svc(_Server({})).fetchCounts(), isNull);
    });

    test('danh sách duyệt trực tiếp: 404 thì rỗng, không lỗi', () async {
      expect(await _svc(_Server({})).fetchDirectApprovals(), isEmpty);
      final s = _Server({
        'GET /hrm/v1/request-direct-approvals': (status: 200, body: {'data': [_summary()]}),
      });
      expect((await _svc(s).fetchDirectApprovals()).length, 1);
    });

    test('rút lại duyệt: gửi đúng đường dẫn và body', () async {
      final s = _Server({
        'POST /hrm/v1/requests/ot/ot-1/withdraw-approval': (
          status: 200,
          body: {'data': {'requestKind': 'ot', 'requestId': 'ot-1', 'withdrawnSlots': ['PRIMARY'], 'approvedCount': 0, 'requiredCount': 2}},
        ),
      });
      final r = await _svc(s).withdrawApproval('OT', 'ot-1', ' Nhầm ');
      expect(r.withdrawnSlots, ['PRIMARY']);
      expect(r.requiredCount, 2);
      expect(s.calls.single.data, {'reason': 'Nhầm'});
    });

    test('rút lại duyệt: 409 hiện đúng thông điệp máy chủ', () async {
      final s = _Server({
        'withdraw-approval': (
          status: 409,
          body: {'code': 'HRM_REQUEST_NOT_PENDING', 'message': 'Đơn không còn chờ duyệt; hãy dùng Hoàn duyệt.'},
        ),
      });
      await expectLater(
        _svc(s).withdrawApproval('ot', 'ot-1', 'x'),
        throwsA(isA<HrmApprovalException>().having((e) => e.message, 'message', contains('Hoàn duyệt'))),
      );
    });

    test('rút lại duyệt: thiếu lý do thì không gọi máy chủ', () async {
      final s = _Server({});
      await expectLater(_svc(s).withdrawApproval('ot', 'ot-1', '  '), throwsA(isA<HrmApprovalException>()));
      expect(s.calls, isEmpty);
    });
  });

  group('danh sách người duyệt (widget)', () {
    testWidgets('hiện từng người, nhãn bạn, ý kiến, 1/2 đã duyệt và báo lại tóm tắt', (tester) async {
      final s = _Server({
        'GET /hrm/v1/request-direct-approvals': (status: 200, body: {'data': [_summary()]}),
      });
      DirectApprovalSummary? got;
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: HrmMultiApproverSection(
            hrmService: HrmService(),
            kind: 'ot',
            requestId: 'ot-1',
            progressService: _svc(s),
            onSummary: (v) => got = v,
          ),
        ),
      ));
      await tester.pumpAndSettle();
      expect(find.text('1/2 đã duyệt'), findsOneWidget);
      expect(find.textContaining('Nguyễn Văn A'), findsWidgets);
      expect(find.textContaining('(bạn)'), findsOneWidget);
      expect(find.text('"Đồng ý"'), findsOneWidget);
      expect(find.text('Đã duyệt'), findsOneWidget);
      expect(find.text('Đang chờ'), findsOneWidget);
      expect(got?.myPartDone, isTrue);
    });

    testWidgets('máy chủ cũ (404): không hiện gì, không lỗi', (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: HrmMultiApproverSection(hrmService: HrmService(), kind: 'ot', requestId: 'ot-1', progressService: _svc(_Server({}))),
        ),
      ));
      await tester.pumpAndSettle();
      expect(find.text('Người duyệt'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('ApproveOutcome', () {
    test('partial: thành công nhưng đơn còn chờ, mang thông điệp máy chủ', () {
      const outcome = ApproveOutcome.partial('Đã ghi nhận lượt duyệt của bạn (1/2)');
      expect(outcome.ok, isTrue);
      expect(outcome.isPartial, isTrue);
      expect(outcome.partialMessage, contains('1/2'));
      expect(const ApproveOutcome.success().isPartial, isFalse);
      expect(const ApproveOutcome.failed().isPartial, isFalse);
    });
  });

  group('isPartlyApproved: Chờ duyệt (0/2) khác Đang duyệt (1/2)', () {
    test('chỉ khi đã có người duyệt và chưa đủ', () {
      bool f(int done, int need, int people) => isPartlyApproved(approvedCount: done, requiredCount: need, approverCount: people);
      expect(f(0, 2, 2), isFalse);
      expect(f(1, 2, 2), isTrue);
      expect(f(2, 2, 2), isFalse);
      expect(f(1, 3, 3), isTrue);
      expect(f(2, 3, 3), isTrue);
    });

    test('đơn một người duyệt hoặc thiếu dữ liệu không bao giờ là Đang duyệt', () {
      expect(isPartlyApproved(approvedCount: 1, requiredCount: 1, approverCount: 1), isFalse);
      expect(isPartlyApproved(approvedCount: 1, requiredCount: 2, approverCount: 1), isFalse);
      expect(isPartlyApproved(approvedCount: 0, requiredCount: 0, approverCount: 0), isFalse);
    });
  });
}
