import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:power_quality_analysis/features/attendance/data/models/hrm_attendance_models.dart';
import 'package:power_quality_analysis/features/attendance/data/services/hrm_attendance_service.dart';
import 'package:power_quality_analysis/features/requests/domain/leave_fund_preview.dart';
import 'package:power_quality_analysis/features/requests/presentation/widgets/components/leave_fund_summary.dart';
import 'package:power_quality_analysis/features/requests/presentation/widgets/dialogs/request_form_dialog.dart';

const _emp = '11111111-1111-1111-1111-111111111111';
const _annualId = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa';
const _compId = 'cccccccc-cccc-cccc-cccc-cccccccccccc';

class _FundAdapter implements HttpClientAdapter {
  final List<RequestOptions> calls = [];
  final Map<String, dynamic> balanceRow;
  final Map<String, dynamic> compOff;
  _FundAdapter({required this.balanceRow, required this.compOff});

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    calls.add(options);
    final path = options.path;
    final Object body;
    if (path.contains('/leave-balances')) {
      body = {
        'data': [balanceRow],
      };
    } else if (path.contains('/comp-off/availability')) {
      body = {'data': compOff};
    } else {
      body = {'data': <dynamic>[]};
    }
    return ResponseBody.fromString(jsonEncode(body), 200, headers: {
      Headers.contentTypeHeader: ['application/json'],
    });
  }

  @override
  void close({bool force = false}) {}
}

LeaveType _annual() => LeaveType(
      id: _annualId,
      code: 'AL',
      name: 'Nghỉ phép năm',
      isAnnual: true,
      deductBalance: true,
    );

LeaveType _comp() => LeaveType(id: _compId, code: 'COMP_OFF', name: 'Nghỉ bù', isCompOff: true);

AttendanceContext _ctx() => AttendanceContext.fromJson({'employeeId': _emp});

Future<_FundAdapter> _openForm(
  WidgetTester tester, {
  required String leaveTypeId,
  Map<String, dynamic>? balanceRow,
  Map<String, dynamic>? compOff,
}) async {
  final adapter = _FundAdapter(
    balanceRow: balanceRow ?? {'leaveTypeId': _annualId, 'remaining': 0, 'pending': 0, 'available': 0},
    compOff: compOff ?? {'enabled': false},
  );
  final dio = Dio(BaseOptions(baseUrl: 'http://localhost'))..httpClientAdapter = adapter;
  final service = HrmAttendanceService(dio: dio);
  await tester.pumpWidget(MaterialApp(
    home: Builder(
      builder: (context) => Scaffold(
        body: TextButton(
          onPressed: () => showCorrectionFormDialog(
            context: context,
            service: service,
            initialType: 'leave',
            attendanceContext: _ctx(),
            availableLeaveTypes: [_annual(), _comp()],
            prefill: RequestFormPrefill(leaveTypeId: leaveTypeId),
            onSaveDraft: (_) async {},
            onSubmitSuccess: (_) async {},
          ),
          child: const Text('open'),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return adapter;
}

void main() {
  group('Quỹ phép năm (1:1 assessLeave)', () {
    test('đủ quỹ: không chặn, tính số còn sau đơn', () {
      final p = annualFundPreview(
        year: 2026,
        balanceRow: {'leaveTypeId': _annualId, 'remaining': 6, 'pending': 1, 'available': 5},
        requested: 2,
      );
      expect(p.available, 5);
      expect(p.held, 1);
      expect(p.after, 3);
      expect(p.blocked, isFalse);
    });

    test('vượt quỹ: chặn (phép năm không cho âm)', () {
      final p = annualFundPreview(
        year: 2026,
        balanceRow: {'leaveTypeId': _annualId, 'available': 1.5},
        requested: 2,
      );
      expect(p.problem, 'Vượt quỹ phép năm 2026: còn 1,5, đơn này 2 ngày');
    });

    test('quỹ bằng 0: chặn dù loại nghỉ có hạn mức âm', () {
      final p = annualFundPreview(
        year: 2026,
        balanceRow: {'leaveTypeId': _annualId, 'available': 0},
        requested: 0.5,
        negativeLimit: 2,
      );
      expect(p.problem, 'Chưa có quỹ phép năm 2026');
    });

    test('loại nghỉ khác dùng hạn mức âm của chính nó', () {
      final p = annualFundPreview(
        year: 2026,
        balanceRow: {'leaveTypeId': _annualId, 'available': 1},
        requested: 2.5,
        negativeLimit: 2,
      );
      expect(p.blocked, isFalse);
      expect(p.after, -1.5);
    });

    test('không có available: lấy còn lại trừ chờ duyệt', () {
      final p = annualFundPreview(
        year: 2026,
        balanceRow: {'leave_type_id': _annualId, 'remaining': '4', 'pending': '1.5'},
        requested: 0,
      );
      expect(p.available, 2.5);
      expect(p.blocked, isFalse);
    });

    test('chỉ loại trừ quỹ, có lương, không phải nghỉ bù', () {
      expect(deductsAnnualFund(_annual()), isTrue);
      expect(deductsAnnualFund(_comp()), isFalse);
      expect(deductsAnnualFund(LeaveType(id: 'x', code: 'UNPAID', name: 'Nghỉ không lương', isPaid: false)), isFalse);
      expect(deductsAnnualFund(LeaveType(id: 'x', code: 'SICK', name: 'Nghỉ ốm', deductBalance: false)), isFalse);
      expect(deductsAnnualFund(LeaveType(id: 'x', code: 'X', name: 'Phép năm cũ', isAnnual: true)), isTrue);
    });

    test('chia số ngày theo năm của ngày bắt đầu khoảng', () {
      final m = leaveDaysByYear([
        (from: DateTime(2026, 12, 30), days: 1.0),
        (from: DateTime(2027, 1, 2), days: 0.5),
        (from: DateTime(2027, 1, 5), days: 1.0),
      ]);
      expect(m, {2026: 1.0, 2027: 1.5});
    });
  });

  group('Quỹ nghỉ bù (1:1 reserveCompOff)', () {
    test('quỹ tắt: không kiểm', () {
      expect(compOffFundPreview(availability: {'enabled': false, 'available': 0}, rangeDays: [1]), isNull);
      expect(isManagedCompOffType({'enabled': false, 'leaveTypeId': _compId}, _compId), isFalse);
      expect(isManagedCompOffType({'enabled': true, 'leaveTypeId': _compId}, _compId), isTrue);
    });

    test('vượt số dư khả dụng: chặn', () {
      final p = compOffFundPreview(
        availability: {'enabled': true, 'available': 1, 'reserved': 0.5, 'usageStepDays': 0.5},
        rangeDays: [1, 0.5],
      )!;
      expect(p.held, 0.5);
      expect(p.problem, 'Vượt quỹ nghỉ bù: còn 1, đơn này 1,5 ngày');
    });

    test('sai bước dùng: chặn', () {
      final p = compOffFundPreview(
        availability: {'enabled': true, 'available': 5, 'usageStepDays': 1},
        rangeDays: [0.5],
      )!;
      expect(p.problem, 'Nghỉ bù theo bước 1 ngày');
    });

    test('đủ số dư', () {
      final p = compOffFundPreview(
        availability: {'enabled': true, 'available': 3, 'usageStepDays': 0.5},
        rangeDays: [1],
      )!;
      expect(p.blocked, isFalse);
      expect(p.after, 2);
    });
  });

  group('Ô quỹ trên form', () {
    testWidgets('320px, chữ to: không tràn', (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(size: Size(320, 640), textScaler: TextScaler.linear(1.8)),
          child: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(16),
              child: LeaveFundSummary(previews: [
                annualFundPreview(
                  year: 2026,
                  balanceRow: {'leaveTypeId': _annualId, 'available': 1.5, 'pending': 2},
                  requested: 12.5,
                ),
              ]),
            ),
          ),
        ),
      ));
      expect(tester.takeException(), isNull);
      expect(find.textContaining('Còn 1,5 ngày'), findsOneWidget);
      expect(find.text('Chờ duyệt 2 ngày'), findsOneWidget);
      expect(find.byKey(const Key('leave-fund-problem')), findsOneWidget);
    });

    testWidgets('chọn phép năm: hiện số còn lại ngay, vượt quỹ thì không gửi', (tester) async {
      final adapter = await _openForm(
        tester,
        leaveTypeId: _annualId,
        balanceRow: {'leaveTypeId': _annualId, 'remaining': 0.5, 'pending': 0, 'available': 0.5},
      );
      expect(find.text('Quỹ phép năm ${DateTime.now().year}'), findsOneWidget);
      expect(find.textContaining('Còn 0,5 ngày · Đơn này 1 ngày'), findsOneWidget);
      expect(find.byKey(const Key('leave-fund-problem')), findsOneWidget);
      expect(
        adapter.calls.any((c) => c.path == '/api/hrm/v1/employees/$_emp/leave-balances?year=${DateTime.now().year}'),
        isTrue,
      );

      await tester.tap(find.text('Gửi duyệt đơn'));
      await tester.pumpAndSettle();
      expect(adapter.calls.where((c) => c.method == 'POST' && c.path.contains('leave')), isEmpty);
      expect(find.textContaining('Vượt quỹ phép năm'), findsAtLeastNWidgets(2));
    });

    testWidgets('chọn nghỉ bù: hiện quỹ nghỉ bù', (tester) async {
      final adapter = await _openForm(
        tester,
        leaveTypeId: _compId,
        compOff: {'enabled': true, 'available': 3, 'reserved': 1, 'usageStepDays': 0.5, 'leaveTypeId': _compId},
      );
      expect(find.text('Quỹ nghỉ bù'), findsOneWidget);
      expect(find.text('Giữ chỗ 1 ngày'), findsOneWidget);
      expect(find.textContaining('Còn 3 ngày · Đơn này 1 ngày'), findsOneWidget);
      expect(find.byKey(const Key('leave-fund-problem')), findsNothing);
      expect(adapter.calls.any((c) => c.path == '/hrm/v1/comp-off/availability'), isTrue);
    });
  });
}
