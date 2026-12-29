import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/core/i18n/app_i18n.dart';
import 'package:power_quality_analysis/features/attendance/data/models/hrm_attendance_models.dart';
import 'package:power_quality_analysis/features/attendance/data/services/hrm_attendance_service.dart';
import 'package:power_quality_analysis/features/hrm/data/models/hrm_models.dart';
import 'package:power_quality_analysis/features/hrm/data/services/hrm_service.dart';
import 'package:power_quality_analysis/features/hrm/requests/data/hrm_post_approval_service.dart';
import 'package:power_quality_analysis/features/hrm/requests/domain/post_approval_edit_models.dart';
import 'package:power_quality_analysis/features/hrm/requests/presentation/widgets/hrm_post_approval_edit_sheet.dart';
import 'package:power_quality_analysis/features/hrm/requests/presentation/widgets/hrm_request_revise_sheet.dart';
import 'package:power_quality_analysis/features/requests/domain/leave_fund_preview.dart';
import 'package:power_quality_analysis/features/requests/presentation/widgets/components/leave_edit_fund_box.dart';

const _emp = '11111111-1111-1111-1111-111111111111';
const _annualId = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa';
const _unpaidId = 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb';
const _compId = 'cccccccc-cccc-cccc-cccc-cccccccccccc';

LeaveType _annual() => LeaveType(id: _annualId, code: 'AL', name: 'Nghỉ phép năm', isAnnual: true, deductBalance: true);
LeaveType _unpaid() => LeaveType(id: _unpaidId, code: 'UL', name: 'Nghỉ không lương', isPaid: false, deductBalance: false);
LeaveType _comp() => LeaveType(id: _compId, code: 'COMP_OFF', name: 'Nghỉ bù', isCompOff: true);

Map<String, dynamic> _row(num available, {num pending = 0}) =>
    {'leaveTypeId': _annualId, 'remaining': available + pending, 'pending': pending, 'available': available};

/// Nguồn quỹ giả: số dư theo năm, nghỉ bù, số ngày theo ca của mỗi khoảng (`totalDays` theo hàm [daysOf]).
class _FakeSource implements LeaveFundSource {
  final Map<int, Map<String, dynamic>> balanceByYear;
  final Map<String, dynamic>? compOffData;
  final double Function(DateTime from, DateTime to) daysOf;
  final List<String> calls = [];

  _FakeSource({this.balanceByYear = const {}, this.compOffData, required this.daysOf});

  @override
  Future<String?> selfEmployeeId() async => _emp;

  @override
  Future<List<Map<String, dynamic>>> balances(String employeeId, int year) async {
    calls.add('balances $year');
    final row = balanceByYear[year];
    return row == null ? const [] : [row];
  }

  @override
  Future<Map<String, dynamic>?> compOff(String employeeId, String date) async {
    calls.add('compOff $date');
    return compOffData;
  }

  @override
  Future<Map<String, dynamic>?> timePreview({
    required String employeeId,
    required String leaveTypeId,
    required DateTime fromAt,
    required DateTime toAt,
  }) async {
    calls.add('preview ${fromAt.toIso8601String()}');
    final d = daysOf(fromAt, toAt);
    final date = '${fromAt.year}-${fromAt.month.toString().padLeft(2, '0')}-${fromAt.day.toString().padLeft(2, '0')}';
    return {
      'fromAt': fromAt.toIso8601String(),
      'totalDays': d,
      'days': [
        {'date': date, 'quantity': d},
      ],
    };
  }
}

/// Máy chủ giả cho danh mục loại nghỉ.
class _TypesAdapter implements HttpClientAdapter {
  final List<LeaveType> types;
  _TypesAdapter(this.types);

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    final body = options.path.contains('leave-types')
        ? {
            'data': [
              for (final t in types)
                {
                  'id': t.id,
                  'code': t.code,
                  'name': t.name,
                  'paid': t.isPaid,
                  'is_annual': t.isAnnual,
                  'comp_off': t.isCompOff,
                  'deduct_balance': t.deductBalance,
                },
            ],
          }
        : {'data': <dynamic>[]};
    return ResponseBody.fromString(jsonEncode(body), 200, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  @override
  void close({bool force = false}) {}
}

HrmAttendanceService _typesService() =>
    HrmAttendanceService(dio: Dio(BaseOptions(baseUrl: 'http://localhost'))..httpClientAdapter = _TypesAdapter([_annual(), _unpaid(), _comp()]));

Finder _rich(String s) => find.textContaining(s, findRichText: true);

Future<void> _bigScreen(WidgetTester tester) async {
  tester.view.physicalSize = const Size(480, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await AppI18n.instance.init();
  });

  group('Quỹ khi sửa đơn: cộng lại phần đơn cũ đang chiếm', () {
    test('đơn chờ duyệt cùng loại: cộng lại vào số dùng được, bớt khỏi chờ duyệt', () {
      // available 1 = còn 3 - chờ duyệt 2 (chính là đơn đang sửa).
      final out = annualEditFundPreviews(
        type: _annual(),
        years: [2026],
        requestedByYear: {2026: 3},
        balancesByYear: {
          2026: [_row(1, pending: 2)],
        },
        own: const OwnLeaveFund(leaveTypeId: _annualId, approved: false, daysByYear: {2026: 2}),
      );
      expect(out.single.available, 3);
      expect(out.single.held, 0);
      expect(out.single.after, 0);
      expect(out.single.blocked, isFalse);
    });

    test('không cộng lại thì đơn sửa 3 ngày bị coi là vượt quỹ (lý do phải cộng lại)', () {
      final out = annualEditFundPreviews(
        type: _annual(),
        years: [2026],
        requestedByYear: {2026: 3},
        balancesByYear: {
          2026: [_row(1, pending: 2)],
        },
      );
      expect(out.single.blocked, isTrue);
    });

    test('đơn đã duyệt đã trừ quỹ: trả lại số ngày cũ rồi trừ số ngày mới', () {
      final own = const OwnLeaveFund(leaveTypeId: _annualId, approved: true, deducted: true, daysByYear: {2026: 2});
      final ok = annualEditFundPreviews(
        type: _annual(),
        years: [2026],
        requestedByYear: {2026: 2.5},
        balancesByYear: {
          2026: [_row(0.5)],
        },
        own: own,
      ).single;
      expect(ok.available, 2.5);
      expect(ok.after, 0);
      expect(ok.blocked, isFalse);

      final over = annualEditFundPreviews(
        type: _annual(),
        years: [2026],
        requestedByYear: {2026: 3},
        balancesByYear: {
          2026: [_row(0.5)],
        },
        own: own,
      ).single;
      expect(over.blocked, isTrue);
      expect(over.problem, contains('còn 2,5'));
    });

    test('đơn đã duyệt không trừ quỹ, hoặc đổi sang loại nghỉ khác: không cộng lại', () {
      final notDeducted = annualEditFundPreviews(
        type: _annual(),
        years: [2026],
        requestedByYear: {2026: 1},
        balancesByYear: {
          2026: [_row(4)],
        },
        own: const OwnLeaveFund(leaveTypeId: _annualId, approved: true, deducted: false, daysByYear: {2026: 2}),
      ).single;
      expect(notDeducted.available, 4);

      final otherType = annualEditFundPreviews(
        type: _annual(),
        years: [2026],
        requestedByYear: {2026: 1},
        balancesByYear: {
          2026: [_row(4, pending: 1)],
        },
        own: const OwnLeaveFund(leaveTypeId: _compId, approved: false, daysByYear: {2026: 1}),
      ).single;
      expect(otherType.available, 4);
      expect(otherType.held, 1);
    });

    test('chỉ cộng lại đúng năm của đơn cũ', () {
      final out = annualEditFundPreviews(
        type: _annual(),
        years: [2026, 2027],
        requestedByYear: {2026: 1, 2027: 1},
        balancesByYear: {
          2026: [_row(0, pending: 1)],
          2027: [_row(1)],
        },
        own: const OwnLeaveFund(leaveTypeId: _annualId, approved: false, daysByYear: {2026: 1}),
      );
      expect(out.map((p) => p.available), [1, 1]);
      expect(out.any((p) => p.blocked), isFalse);
    });

    test('chưa biết số ngày của đơn cũ: vẫn hiện số nhưng không chặn', () {
      final out = annualEditFundPreviews(
        type: _annual(),
        years: [2026],
        requestedByYear: {2026: 3},
        balancesByYear: {
          2026: [_row(1, pending: 2)],
        },
        ownKnown: false,
      );
      expect(out.single.available, 1);
      expect(out.single.blocked, isFalse);
    });

    test('nghỉ bù: đơn chờ duyệt nhả phần giữ chỗ, đơn đã duyệt trả phần đã dùng', () {
      final availability = {'enabled': true, 'leaveTypeId': _compId, 'available': 0.5, 'reserved': 1, 'usageStepDays': 0.5};
      final pending = compOffEditFundPreview(
        availability: availability,
        leaveTypeId: _compId,
        rangeDays: [1.5],
        own: const OwnLeaveFund(leaveTypeId: _compId, approved: false, daysByYear: {2026: 1}),
      )!;
      expect(pending.available, 1.5);
      expect(pending.held, 0);
      expect(pending.blocked, isFalse);

      final approved = compOffEditFundPreview(
        availability: availability,
        leaveTypeId: _compId,
        rangeDays: [2],
        own: const OwnLeaveFund(leaveTypeId: _compId, approved: true, daysByYear: {2026: 1}),
      )!;
      expect(approved.available, 1.5);
      expect(approved.held, 1);
      expect(approved.blocked, isTrue);

      expect(
        compOffEditFundPreview(availability: {'enabled': false}, leaveTypeId: _compId, rangeDays: [1]),
        isNull,
      );
    });

    test('số ngày theo năm từ time-preview', () {
      expect(
        daysByYearFromTimePreview({
          'totalDays': 2,
          'days': [
            {'date': '2026-12-31', 'quantity': 1},
            {'date': '2027-01-01', 'quantity': 0.5},
            {'date': '2027-01-02', 'quantity': 0.5},
            {'date': '2027-01-03', 'quantity': 0},
          ],
        }),
        {2026: 1, 2027: 1},
      );
      expect(daysByYearFromTimePreview(null), isNull);
      expect(daysByYearFromTimePreview({'fromAt': '2026-05-04T01:00:00Z', 'totalDays': 1.5}), {2026: 1.5});
    });
  });

  group('Ô quỹ của form sửa', () {
    Future<List<String?>> pumpBox(
      WidgetTester tester, {
      required LeaveType type,
      required _FakeSource source,
      LeaveEditOriginal? original,
    }) async {
      final reports = <String?>[];
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: LeaveEditFundBox(
            employeeId: _emp,
            leaveType: type,
            fromAt: DateTime(2026, 12, 7, 7, 30),
            toAt: DateTime(2026, 12, 9, 17),
            original: original,
            source: source,
            onProblemChanged: reports.add,
          ),
        ),
      ));
      await tester.pumpAndSettle();
      return reports;
    }

    testWidgets('đơn chờ duyệt 2 ngày sửa thành 3 ngày: còn 3 (đã cộng lại), không chặn', (tester) async {
      final source = _FakeSource(balanceByYear: {2026: _row(1, pending: 2)}, daysOf: (_, _) => 3);
      final reports = await pumpBox(
        tester,
        type: _annual(),
        source: source,
        original: LeaveEditOriginal(
          leaveTypeId: _annualId,
          fromAt: DateTime(2026, 12, 7, 7, 30),
          toAt: DateTime(2026, 12, 8, 17),
          days: 2,
          approved: false,
        ),
      );
      expect(_rich('Còn 3 ngày'), findsOneWidget);
      expect(_rich('Đơn này 3 ngày'), findsOneWidget);
      expect(find.byKey(const Key('leave-fund-problem')), findsNothing);
      expect(reports.whereType<String>(), isEmpty);
      // Đơn cũ có số ngày đã lưu, cùng năm: chỉ tính khoảng mới.
      expect(source.calls.where((c) => c.startsWith('preview')).length, 1);
    });

    testWidgets('vượt quỹ sau khi cộng lại: báo đỏ và báo lý do chặn', (tester) async {
      final source = _FakeSource(balanceByYear: {2026: _row(0, pending: 1)}, daysOf: (_, _) => 3);
      final reports = await pumpBox(
        tester,
        type: _annual(),
        source: source,
        original: LeaveEditOriginal(
          leaveTypeId: _annualId,
          fromAt: DateTime(2026, 12, 7, 7, 30),
          toAt: DateTime(2026, 12, 7, 17),
          days: 1,
          approved: false,
        ),
      );
      expect(_rich('Còn 1 ngày'), findsOneWidget);
      expect(find.byKey(const Key('leave-fund-problem')), findsOneWidget);
      expect(reports.last, contains('Vượt quỹ phép năm 2026'));
    });

    testWidgets('loại nghỉ không có quỹ: không hiện gì, không gọi time-preview', (tester) async {
      final source = _FakeSource(compOffData: {'enabled': true, 'leaveTypeId': _compId, 'available': 2}, daysOf: (_, _) => 1);
      await pumpBox(tester, type: _unpaid(), source: source);
      expect(find.byKey(const Key('leave-fund-summary')), findsNothing);
      expect(source.calls.where((c) => c.startsWith('preview')), isEmpty);
    });

    testWidgets('nghỉ bù: hiện số dư khả dụng đã nhả phần giữ chỗ của đơn này', (tester) async {
      final source = _FakeSource(
        compOffData: {'enabled': true, 'leaveTypeId': _compId, 'available': 0.5, 'reserved': 1, 'usageStepDays': 0.5},
        daysOf: (_, _) => 1.5,
      );
      await pumpBox(
        tester,
        type: _comp(),
        source: source,
        original: LeaveEditOriginal(
          leaveTypeId: _compId,
          fromAt: DateTime(2026, 12, 7, 7, 30),
          toAt: DateTime(2026, 12, 7, 17),
          days: 1,
          approved: false,
        ),
      );
      expect(find.text('Quỹ nghỉ bù'), findsOneWidget);
      expect(_rich('Còn 1,5 ngày'), findsOneWidget);
      expect(find.byKey(const Key('leave-fund-problem')), findsNothing);
    });
  });

  group('Form sửa đơn chờ duyệt (HrmRequestReviseSheet)', () {
    Future<void> pumpRevise(WidgetTester tester, _FakeSource source) async {
      await _bigScreen(tester);
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: HrmRequestReviseSheet(
            hrmService: HrmService(),
            kind: 'leave',
            requestId: 'lv-1',
            isApprover: false,
            employeeId: _emp,
            initialFromAt: DateTime(2026, 12, 7, 7, 30),
            initialToAt: DateTime(2026, 12, 8, 17),
            initialLeaveTypeId: _annualId,
            initialDurationDays: 2,
            attendanceService: _typesService(),
            fundSource: source,
            onSuccess: () {},
          ),
        ),
      ));
      await tester.pumpAndSettle();
    }

    testWidgets('hiện quỹ đã cộng lại đơn đang sửa', (tester) async {
      await pumpRevise(tester, _FakeSource(balanceByYear: {2026: _row(1, pending: 2)}, daysOf: (_, _) => 2));
      expect(find.text('Quỹ phép năm 2026'), findsOneWidget);
      expect(_rich('Còn 3 ngày'), findsOneWidget);
      expect(_rich('Đơn này 2 ngày'), findsOneWidget);
    });

    testWidgets('vượt quỹ: bấm Lưu chỉnh sửa thì báo lỗi, không gửi', (tester) async {
      final source = _FakeSource(balanceByYear: {2026: _row(0, pending: 2)}, daysOf: (_, _) => 3);
      await pumpRevise(tester, source);
      expect(find.byKey(const Key('leave-fund-problem')), findsOneWidget);
      await tester.tap(find.text('Lưu chỉnh sửa'));
      await tester.pump();
      // Một lần trong ô quỹ, một lần ở hộp lỗi đầu form.
      expect(find.textContaining('Vượt quỹ phép năm 2026'), findsNWidgets(2));
    });
  });

  group('Form sửa sau duyệt (HrmPostApprovalEditSheet)', () {
    final leave = HrmRequestItem.fromJson({
      'id': 'lv-9',
      'type': 'LEAVE',
      'status': 'APPROVED',
      'employeeId': _emp,
      'leaveTypeId': _annualId,
      'fromAt': '2026-12-07T07:30',
      'toAt': '2026-12-08T17:00',
      'duration': 2,
      'balanceReserved': true,
      'updatedAt': '2026-12-07T01:00:00.000Z',
    });
    const capability = HrmPostApprovalCapability(
      requestKind: 'leave',
      requestId: 'lv-9',
      canEdit: true,
      editableFields: ['fromAt', 'toAt', 'leaveTypeId', 'description'],
      groupMemberIds: ['lv-9'],
      updatedAt: '2026-12-07T01:00:00.000Z',
    );

    Future<List<RequestOptions>> pumpEdit(WidgetTester tester, _FakeSource source) async {
      await _bigScreen(tester);
      final calls = <RequestOptions>[];
      final dio = Dio(BaseOptions(baseUrl: 'https://erp.test/api'))
        ..interceptors.add(InterceptorsWrapper(onRequest: (o, h) {
          calls.add(o);
          h.reject(DioException(requestOptions: o));
        }));
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: HrmPostApprovalEditSheet(
              request: leave,
              capability: capability,
              service: HrmPostApprovalService(dio: dio),
              attendanceService: _typesService(),
              fundSource: source,
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      return calls;
    }

    testWidgets('đơn đã trừ quỹ: số còn lại gồm cả 2 ngày của đơn này', (tester) async {
      await pumpEdit(tester, _FakeSource(balanceByYear: {2026: _row(0.5)}, daysOf: (_, _) => 2));
      expect(_rich('Còn 2,5 ngày'), findsOneWidget);
      expect(_rich('→ 0,5 ngày'), findsOneWidget);
      expect(find.byKey(const Key('leave-fund-problem')), findsNothing);
    });

    testWidgets('nội dung mới vượt quỹ: Lưu báo lỗi, không gọi máy chủ', (tester) async {
      final calls = await pumpEdit(tester, _FakeSource(balanceByYear: {2026: _row(0)}, daysOf: (_, _) => 2.5));
      expect(find.byKey(const Key('leave-fund-problem')), findsOneWidget);
      await tester.enterText(find.byKey(const ValueKey('post-edit-description')), 'Nghỉ việc riêng');
      await tester.enterText(find.byKey(const ValueKey('post-edit-reason')), 'Đổi giờ nghỉ');
      await tester.tap(find.byKey(const ValueKey('post-edit-save-btn')));
      await tester.pump();
      final error = find.byKey(const ValueKey('post-approval-edit-error'));
      expect(find.descendant(of: error, matching: find.textContaining('Vượt quỹ phép năm 2026')), findsOneWidget);
      expect(calls, isEmpty);
    });
  });
}
