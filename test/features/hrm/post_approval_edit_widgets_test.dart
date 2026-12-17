import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/core/i18n/app_i18n.dart';
import 'package:power_quality_analysis/features/hrm/data/models/hrm_models.dart';
import 'package:power_quality_analysis/features/hrm/requests/data/hrm_post_approval_service.dart';
import 'package:power_quality_analysis/features/hrm/requests/domain/post_approval_edit_models.dart';
import 'package:power_quality_analysis/features/hrm/requests/presentation/widgets/hrm_post_approval_edit_action.dart';
import 'package:power_quality_analysis/features/hrm/requests/presentation/widgets/hrm_post_approval_edit_sheet.dart';
import 'package:power_quality_analysis/features/hrm/requests/presentation/widgets/hrm_post_approval_history_section.dart';

/// Máy chủ giả theo (phương thức, đuôi đường dẫn).
class _Server implements HttpClientAdapter {
  final Map<String, ({int status, dynamic body})> routes;
  final List<RequestOptions> calls = [];
  _Server(this.routes);

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    calls.add(options);
    final key = routes.keys.firstWhere(
      (k) => '${options.method} ${options.path}'.endsWith(k),
      orElse: () => '',
    );
    final r = key.isEmpty ? (status: 404, body: {'statusCode': 404}) : routes[key]!;
    return ResponseBody.fromString(jsonEncode(r.body), r.status, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  @override
  void close({bool force = false}) {}

  List<RequestOptions> to(String suffix) => calls.where((c) => c.path.endsWith(suffix)).toList();
}

HrmPostApprovalService _service(_Server server) =>
    HrmPostApprovalService(dio: Dio(BaseOptions(baseUrl: 'https://erp.test/api'))..httpClientAdapter = server);

HrmRequestItem _advance({String status = 'APPROVED'}) => HrmRequestItem.fromJson({
      'id': 'adv-1',
      'type': 'ADVANCE',
      'status': status,
      'employeeName': 'Nguyễn Văn A',
      'amount': 5000000,
      'requestedAmount': 5000000,
      'approvedAmount': 5000000,
      'description': 'Ứng lương tháng 12',
      'updatedAt': '2026-12-07T01:00:00.000Z',
    });

Map<String, dynamic> _cap({bool canEdit = true, String? code, String? reason, List<String>? fields}) => {
      'data': {
        'requestKind': 'advance',
        'requestId': 'adv-1',
        'canEdit': canEdit,
        'reason': reason,
        'reasonCode': code,
        'editableFields': fields ?? ['approvedAmount', 'description'],
        'groupMemberIds': ['adv-1'],
        'editCount': 0,
        'updatedAt': '2026-12-07T01:00:00.000Z',
      }
    };

Map<String, dynamic> _record() => {
      'id': 'e-1',
      'requestKind': 'advance',
      'requestId': 'adv-1',
      'batchId': 'b',
      'editNo': 1,
      'actorName': 'Lê Nhân Sự',
      'actorBasis': 'APPROVE_ALL',
      'actorBasisLabel': 'Quyền duyệt mọi đơn',
      'reason': 'Giảm số tiền ứng',
      'changes': [
        {'field': 'approvedAmount', 'label': 'Số tiền duyệt', 'before': '5.000.000', 'after': '3.000.000'},
      ],
      'consequences': [
        {'code': 'ADVANCE_AMOUNT', 'label': 'Số tiền ứng', 'detail': 'Giảm 2.000.000 đ'},
      ],
      'before': {},
      'after': {},
      'createdAt': '2026-12-07T03:30:00.000Z',
    };

Future<void> _bigScreen(WidgetTester tester) async {
  tester.view.physicalSize = const Size(800, 2600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await AppI18n.instance.init();
  });

  group('nút Chỉnh sửa đơn đã duyệt', () {
    Future<void> pumpAction(WidgetTester tester, _Server server, HrmRequestItem item) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: HrmPostApprovalEditAction(request: item, service: _service(server), onChanged: (_) {}),
        ),
      ));
      await tester.pumpAndSettle();
    }

    testWidgets('hiện khi đơn đã duyệt và capability.canEdit', (tester) async {
      final server = _Server({'GET /hrm/v1/requests/advance/adv-1/edit-approved/capability': (status: 200, body: _cap())});
      await pumpAction(tester, server, _advance());
      expect(find.byKey(const ValueKey('post-approval-edit-button')), findsOneWidget);
      expect(find.text('Chỉnh sửa đơn đã duyệt'), findsOneWidget);
    });

    testWidgets('chủ đơn (SELF_EDIT) không có nút', (tester) async {
      final server = _Server({
        'GET /hrm/v1/requests/advance/adv-1/edit-approved/capability': (status: 200, body: _cap(canEdit: false, code: 'SELF_EDIT')),
      });
      await pumpAction(tester, server, _advance());
      expect(find.byKey(const ValueKey('post-approval-edit-button')), findsNothing);
      expect(find.byKey(const ValueKey('post-approval-edit-locked')), findsNothing);
    });

    testWidgets('đơn chưa duyệt không gọi capability và không có nút', (tester) async {
      final server = _Server({'GET /hrm/v1/requests/advance/adv-1/edit-approved/capability': (status: 200, body: _cap())});
      await pumpAction(tester, server, _advance(status: 'PENDING'));
      expect(server.calls, isEmpty);
      expect(find.byKey(const ValueKey('post-approval-edit-button')), findsNothing);
    });

    testWidgets('kỳ đã chốt: báo lý do thay vì nút', (tester) async {
      final server = _Server({
        'GET /hrm/v1/requests/advance/adv-1/edit-approved/capability': (
          status: 200,
          body: _cap(canEdit: false, code: 'PERIOD_LOCKED', reason: 'Kỳ công/lương tháng 12/2026 đã chốt, cần mở lại kỳ trước khi sửa.'),
        ),
      });
      await pumpAction(tester, server, _advance());
      expect(find.byKey(const ValueKey('post-approval-edit-button')), findsNothing);
      expect(find.textContaining('12/2026 đã chốt'), findsOneWidget);
    });

    testWidgets('máy chủ chưa có API (404): ẩn lặng lẽ, không lỗi', (tester) async {
      await pumpAction(tester, _Server({}), _advance());
      expect(find.byKey(const ValueKey('post-approval-edit-button')), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('form chỉnh sửa (tạm ứng)', () {
    const capability = HrmPostApprovalCapability(
      requestKind: 'advance',
      requestId: 'adv-1',
      canEdit: true,
      editableFields: ['approvedAmount', 'description'],
      groupMemberIds: ['adv-1'],
      updatedAt: '2026-12-07T01:00:00.000Z',
    );

    Future<_Server> pumpSheet(WidgetTester tester, {Map<String, ({int status, dynamic body})>? extra}) async {
      await _bigScreen(tester);
      final server = _Server({
        'POST /hrm/v1/requests/advance/adv-1/edit-approved/preview': (
          status: 200,
          body: {
            'data': {
              'requestKind': 'advance',
              'requestId': 'adv-1',
              'items': [
                {
                  'requestId': 'adv-1',
                  'changes': [
                    {'field': 'approvedAmount', 'label': 'Số tiền duyệt', 'before': '5.000.000', 'after': '3.000.000'},
                  ],
                  'consequences': [
                    {'code': 'ADVANCE_AMOUNT', 'label': 'Số tiền ứng', 'detail': 'Giảm 2.000.000 đ'},
                  ],
                },
              ],
            }
          },
        ),
        'POST /hrm/v1/requests/advance/adv-1/edit-approved': (
          status: 201,
          body: {
            'data': {
              'requestKind': 'advance',
              'requestId': 'adv-1',
              'edits': [_record()],
              'versions': {'adv-1': '2026-12-07T04:00:00.000Z'},
              'replayed': false,
            }
          },
        ),
        ...?extra,
      });
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: HrmPostApprovalEditSheet(request: _advance(), capability: capability, service: _service(server)),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      return server;
    }

    testWidgets('chỉ hiện trường được phép; số tiền định dạng ngay khi gõ', (tester) async {
      await pumpSheet(tester);
      expect(find.byKey(const ValueKey('post-edit-amount')), findsOneWidget);
      expect(find.byKey(const ValueKey('post-edit-description')), findsOneWidget);
      expect(find.byKey(const ValueKey('post-edit-destination')), findsNothing);
      expect(find.byKey(const ValueKey('post-edit-from-date')), findsNothing);
      // Điền sẵn số tiền hiện tại, đã có dấu chấm ngăn nghìn.
      expect(find.widgetWithText(TextField, '5.000.000'), findsOneWidget);
      await tester.enterText(find.byKey(const ValueKey('post-edit-amount')), '3000000');
      await tester.pump();
      expect(find.widgetWithText(TextField, '3.000.000'), findsOneWidget);
    });

    testWidgets('bắt buộc lý do chỉnh sửa (không gọi máy chủ khi thiếu hoặc dưới 5 ký tự)', (tester) async {
      final server = await pumpSheet(tester);
      await tester.enterText(find.byKey(const ValueKey('post-edit-amount')), '3000000');
      await tester.tap(find.byKey(const ValueKey('post-edit-save-btn')));
      await tester.pump();
      expect(find.text('Nhập lý do chỉnh sửa.'), findsOneWidget);

      await tester.enterText(find.byKey(const ValueKey('post-edit-reason')), 'abc');
      await tester.tap(find.byKey(const ValueKey('post-edit-save-btn')));
      await tester.pump();
      expect(find.text('Lý do chỉnh sửa cần ít nhất 5 ký tự.'), findsOneWidget);
      expect(server.calls, isEmpty);
    });

    testWidgets('chưa đổi gì thì báo, không gọi máy chủ', (tester) async {
      final server = await pumpSheet(tester);
      await tester.enterText(find.byKey(const ValueKey('post-edit-reason')), 'Lý do chỉnh sửa');
      await tester.tap(find.byKey(const ValueKey('post-edit-preview-btn')));
      await tester.pump();
      expect(find.text('Chưa có thay đổi nào so với đơn hiện tại.'), findsOneWidget);
      expect(server.calls, isEmpty);
    });

    testWidgets('số tiền vượt số đề nghị bị chặn', (tester) async {
      final server = await pumpSheet(tester);
      await tester.enterText(find.byKey(const ValueKey('post-edit-amount')), '6000000');
      await tester.enterText(find.byKey(const ValueKey('post-edit-reason')), 'Lý do chỉnh sửa');
      await tester.tap(find.byKey(const ValueKey('post-edit-save-btn')));
      await tester.pump();
      expect(find.textContaining('không được vượt'), findsOneWidget);
      expect(server.calls, isEmpty);
    });

    testWidgets('Xem hậu quả gọi preview rồi Lưu gọi POST với expectedUpdatedAt và idempotencyKey', (tester) async {
      final server = await pumpSheet(tester);
      await tester.enterText(find.byKey(const ValueKey('post-edit-amount')), '3000000');
      await tester.enterText(find.byKey(const ValueKey('post-edit-reason')), 'Giảm số tiền ứng');

      await tester.tap(find.byKey(const ValueKey('post-edit-preview-btn')));
      await tester.pumpAndSettle();
      final preview = server.to('/edit-approved/preview');
      expect(preview.length, 1);
      expect((preview.single.data as Map)['changes'], {'approvedAmount': 3000000});
      expect(find.byKey(const ValueKey('post-approval-edit-preview')), findsOneWidget);
      expect(find.text('Số tiền ứng: Giảm 2.000.000 đ'), findsOneWidget);
      expect(find.text('3.000.000'), findsWidgets);

      await tester.tap(find.byKey(const ValueKey('post-edit-save-btn')));
      await tester.pumpAndSettle();
      final saves = server.calls.where((c) => c.method == 'POST' && c.path.endsWith('/adv-1/edit-approved')).toList();
      expect(saves.length, 1);
      final body = saves.single.data as Map;
      expect(body['reason'], 'Giảm số tiền ứng');
      expect(body['expectedUpdatedAt'], '2026-12-07T01:00:00.000Z');
      expect(body['changes'], {'approvedAmount': 3000000});
      expect(body['idempotencyKey'], isA<String>());
      expect(find.byKey(const ValueKey('post-approval-edit-result')), findsOneWidget);
      expect(find.text('Đã chỉnh sửa đơn'), findsOneWidget);
    });

    testWidgets('409 kỳ đã chốt: hiện thông báo kỳ đã chốt, vẫn ở lại form', (tester) async {
      final server = await pumpSheet(tester, extra: {
        'POST /hrm/v1/requests/advance/adv-1/edit-approved': (
          status: 409,
          body: {
            'statusCode': 409,
            'code': 'HRM_PERIOD_LOCKED',
            'message': 'Kỳ công/lương tháng 12/2026 đã chốt, cần mở lại kỳ trước khi sửa.',
          },
        ),
      });
      await tester.enterText(find.byKey(const ValueKey('post-edit-amount')), '3000000');
      await tester.enterText(find.byKey(const ValueKey('post-edit-reason')), 'Giảm số tiền ứng');
      await tester.tap(find.byKey(const ValueKey('post-edit-save-btn')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('post-approval-edit-error')), findsOneWidget);
      expect(find.textContaining('12/2026 đã chốt'), findsOneWidget);
      expect(server.to('/adv-1/edit-approved').length, 1);
    });
  });

  group('luồng đầy đủ từ nút', () {
    testWidgets('409 HRM_STALE_VERSION: đóng form, báo đã nạp lại và gọi onChanged(stale)', (tester) async {
      await _bigScreen(tester);
      final server = _Server({
        'GET /hrm/v1/requests/advance/adv-1/edit-approved/capability': (status: 200, body: _cap()),
        'POST /hrm/v1/requests/advance/adv-1/edit-approved': (
          status: 409,
          body: {'statusCode': 409, 'code': 'HRM_STALE_VERSION', 'message': 'Đơn đã thay đổi'},
        ),
      });
      PostApprovalEditOutcome? outcome;
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: HrmPostApprovalEditAction(request: _advance(), service: _service(server), onChanged: (o) => outcome = o),
        ),
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('post-approval-edit-button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('post-approval-edit-sheet')), findsOneWidget);

      await tester.enterText(find.byKey(const ValueKey('post-edit-amount')), '3000000');
      await tester.enterText(find.byKey(const ValueKey('post-edit-reason')), 'Giảm số tiền ứng');
      await tester.tap(find.byKey(const ValueKey('post-edit-save-btn')));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('post-approval-edit-sheet')), findsNothing);
      expect(outcome, PostApprovalEditOutcome.stale);
      expect(find.textContaining('nạp lại dữ liệu'), findsOneWidget);
    });

    testWidgets('công tác: chỉ hiện nơi công tác và mô tả khi máy chủ chỉ cho phép hai trường đó', (tester) async {
      await _bigScreen(tester);
      final trip = HrmRequestItem.fromJson({
        'id': 'bt-1',
        'type': 'BUSINESS_TRIP',
        'status': 'APPROVED',
        'destination': 'Hà Nội',
        'fromAt': '2026-12-10T08:00',
        'toAt': '2026-12-12T17:00',
        'description': 'Họp khách',
        'reasonId': 'rs-1',
        'updatedAt': '2026-12-07T01:00:00.000Z',
      });
      final server = _Server({
        'POST /hrm/v1/requests/business_trip/bt-1/edit-approved': (
          status: 200,
          body: {
            'data': {'requestKind': 'business_trip', 'requestId': 'bt-1', 'edits': [], 'versions': {}, 'replayed': false}
          },
        ),
      });
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: HrmPostApprovalEditSheet(
              request: trip,
              capability: const HrmPostApprovalCapability(
                canEdit: true,
                editableFields: ['destination', 'description'],
                updatedAt: '2026-12-07T01:00:00.000Z',
              ),
              service: _service(server),
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('post-edit-from-date')), findsNothing);
      expect(find.widgetWithText(TextField, 'Hà Nội'), findsOneWidget);
      await tester.enterText(find.byKey(const ValueKey('post-edit-destination')), 'Đà Nẵng');
      await tester.enterText(find.byKey(const ValueKey('post-edit-reason')), 'Khách đổi địa điểm');
      await tester.tap(find.byKey(const ValueKey('post-edit-save-btn')));
      await tester.pumpAndSettle();
      final body = server.calls.single.data as Map;
      expect(body['changes'], {'destination': 'Đà Nẵng'});
      expect(body['expectedUpdatedAt'], '2026-12-07T01:00:00.000Z');
    });
  });

  group('Đã chỉnh sửa sau duyệt (lịch sử)', () {
    Future<void> pumpHistory(WidgetTester tester, _Server server) async {
      await _bigScreen(tester);
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: HrmPostApprovalHistorySection(kind: 'advance', requestId: 'adv-1', service: _service(server)),
          ),
        ),
      ));
      await tester.pumpAndSettle();
    }

    testWidgets('liệt kê các lần sửa, mở ra xem cũ -> mới, hậu quả, lý do, căn cứ', (tester) async {
      final server = _Server({
        'GET /hrm/v1/requests/advance/adv-1/edit-approved/history': (
          status: 200,
          body: {
            'data': {
              'requestKind': 'advance',
              'requestId': 'adv-1',
              'edits': [_record()..['id'] = 'e-2'..['editNo'] = 2, _record()],
            }
          },
        ),
      });
      await pumpHistory(tester, server);
      expect(find.text('Đã chỉnh sửa sau duyệt (2)'), findsOneWidget);
      expect(find.text('Lần 2 · Lê Nhân Sự'), findsOneWidget);
      expect(find.textContaining('Quyền duyệt mọi đơn'), findsWidgets);
      expect(find.textContaining('07/12/2026 10:30'), findsWidgets);

      await tester.tap(find.text('Lần 2 · Lê Nhân Sự'));
      await tester.pumpAndSettle();
      expect(find.text('Số tiền duyệt'), findsOneWidget);
      expect(find.text('5.000.000'), findsOneWidget);
      expect(find.text('Số tiền ứng: Giảm 2.000.000 đ'), findsOneWidget);
    });

    testWidgets('chưa có lần nào hoặc API chưa có: không hiện gì', (tester) async {
      await pumpHistory(
        tester,
        _Server({
          'GET /hrm/v1/requests/advance/adv-1/edit-approved/history': (
            status: 200,
            body: {'data': {'requestKind': 'advance', 'requestId': 'adv-1', 'edits': []}},
          ),
        }),
      );
      expect(find.byKey(const ValueKey('post-approval-history')), findsNothing);
      await pumpHistory(tester, _Server({}));
      expect(find.byKey(const ValueKey('post-approval-history')), findsNothing);
    });
  });
}
