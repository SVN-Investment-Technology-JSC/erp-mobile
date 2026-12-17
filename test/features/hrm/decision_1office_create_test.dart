import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/hrm/data/models/hrm_models.dart';
import 'package:power_quality_analysis/features/hrm/decisions/domain/decision_1office_rules.dart';
import 'package:power_quality_analysis/features/hrm/decisions/presentation/widgets/dialog_parts/decision_1office_sections.dart';
import 'package:power_quality_analysis/features/hrm/decisions/presentation/widgets/personnel_decision_dialog.dart';
import 'package:power_quality_analysis/core/i18n/app_i18n.dart';
import 'package:power_quality_analysis/core/permissions/hrm_permissions.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await AppI18n.instance.init();
  });

  testWidgets('hộp lập quyết định: chọn Khen thưởng ra khung nhiều người, cách lưu; lưu khi thiếu thì báo lỗi', (tester) async {
    HrmCapabilities.instance.debugSetActions(const ['hrm.appointment.manage', 'hrm.salary.read']);
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: PersonnelDecisionDialog(
          employees: const [],
          positions: const [],
          onSuccess: () {},
          initialType: 'REWARD',
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('decisionMembersPicker')), findsOneWidget);
    expect(find.text('Cách lưu'), findsOneWidget);
    // Mặc định tiền mặt cộng vào kỳ lương nên phải duyệt rồi áp dụng.
    expect(find.byKey(const Key('decisionCommonAmount')), findsOneWidget);
    await tester.ensureVisible(find.text('hrm_decisions.create_decision'.tr()));
    await tester.tap(find.text('hrm_decisions.create_decision'.tr()));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('decisionFormErrors')), findsOneWidget);
    expect(find.textContaining('Chọn người được khen thưởng.'), findsOneWidget);
    expect(find.textContaining('Nhập lý do / căn cứ.'), findsOneWidget);

  });

  testWidgets('hộp lập chấm dứt HĐLĐ: một nhân viên, kiểu chấm dứt, nghỉ việc từ ngày', (tester) async {
    HrmCapabilities.instance.debugSetActions(const ['hrm.appointment.manage']);
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: PersonnelDecisionDialog(
          employees: const [],
          positions: const [],
          onSuccess: () {},
          initialType: 'TERMINATION',
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Nghỉ việc từ ngày'), findsOneWidget);
    expect(find.text('Kiểu chấm dứt'), findsOneWidget);
    expect(find.byKey(const Key('decisionMembersPicker')), findsNothing);
  });

  group('luật lập quyết định chuẩn 1Office (theo web + máy chủ)', () {
    const base = Decision1OfficeDraft(type: 'REWARD', effectiveDate: '2026-12-15', reason: 'Hoàn thành dự án');

    test('khen thưởng tiền mặt vào kỳ lương: mỗi người phải có tiền (riêng hoặc mức chung) và phải duyệt', () {
      final d = Decision1OfficeDraft(
        type: 'REWARD',
        members: const [DecisionMemberDraft('e1'), DecisionMemberDraft('e2', '500.000')],
        decisionForm: 'CASH',
        mode: 'RECORD',
        effectiveDate: '2026-12-15',
        reason: 'Hoàn thành dự án',
      );
      final errors = validateDecision1Office(d);
      expect(errors, contains('Nhập số tiền cho từng người (hoặc mức chung).'));
      expect(errors, contains('Tiền vào kỳ lương phải lập để duyệt và áp dụng.'));

      final ok = Decision1OfficeDraft(
        type: 'REWARD',
        members: d.members,
        commonAmountText: '1.000.000',
        decisionForm: 'CASH',
        mode: 'APPLY',
        effectiveDate: d.effectiveDate,
        reason: d.reason,
      );
      expect(validateDecision1Office(ok), isEmpty);
      expect(decisionMembersTotal(ok), 1500000);

      final body = buildDecision1OfficePayload(ok, withSalary: true);
      expect(body['decisionType'], 'REWARD');
      expect(body['employeeId'], 'e1');
      expect(body['members'], [
        {'employeeId': 'e1', 'amount': 1000000},
        {'employeeId': 'e2', 'amount': 500000},
      ]);
      expect(body['decisionForm'], 'CASH');
      expect(body['payrollMode'], 'PAYROLL');
      expect(body['mode'], 'APPLY');
      expect(body['toPositionNodeId'], isNull);
      expect(body.containsKey('salaryChanged'), isFalse);
    });

    test('kỷ luật khiển trách: không tiền, không cách thanh toán; thiếu người / hình thức / lý do thì báo', () {
      expect(
        validateDecision1Office(const Decision1OfficeDraft(type: 'DISCIPLINE', effectiveDate: '2026-12-15')),
        ['Chọn người bị kỷ luật.', 'Chọn hình thức.', 'Nhập lý do / căn cứ.'],
      );
      final d = Decision1OfficeDraft(
        type: 'DISCIPLINE',
        members: const [DecisionMemberDraft('e1', '200.000')],
        decisionForm: 'REPRIMAND',
        effectiveDate: '2026-12-15',
        reason: 'Đi muộn',
      );
      expect(validateDecision1Office(d), isEmpty);
      final body = buildDecision1OfficePayload(d, withSalary: true);
      expect((body['members'] as List).single, {'employeeId': 'e1', 'amount': null});
      expect(body['payrollMode'], isNull);
      expect(body['mode'], 'RECORD');
    });

    test('người không xem được lương: không gửi cách thanh toán', () {
      final d = Decision1OfficeDraft(
        type: 'REWARD',
        members: const [DecisionMemberDraft('e1')],
        decisionForm: 'CERTIFICATE',
        effectiveDate: base.effectiveDate,
        reason: base.reason,
      );
      expect(buildDecision1OfficePayload(d, withSalary: false).containsKey('payrollMode'), isFalse);
      expect(defaultDecisionForm('REWARD', seesSalary: false), 'CERTIFICATE');
      expect(defaultDecisionForm('REWARD', seesSalary: true), 'CASH');
    });

    test('số tiền sai, trùng người, quá 500 người', () {
      final bad = Decision1OfficeDraft(
        type: 'DISCIPLINE',
        members: const [DecisionMemberDraft('e1', 'abc'), DecisionMemberDraft('e1', '1')],
        decisionForm: 'FINE',
        payrollMode: 'PAID',
        effectiveDate: base.effectiveDate,
        reason: base.reason,
      );
      final errors = validateDecision1Office(bad);
      expect(errors, contains('Một người chỉ có một dòng trong quyết định.'));
      expect(errors, contains('Số tiền không hợp lệ.'));
      final many = Decision1OfficeDraft(
        type: 'REWARD',
        members: [for (var i = 0; i < 501; i++) DecisionMemberDraft('e$i')],
        decisionForm: 'GIFT',
        effectiveDate: base.effectiveDate,
        reason: base.reason,
      );
      expect(validateDecision1Office(many), contains('Một quyết định tối đa 500 người.'));
    });

    test('tiếp nhận: cần chức danh; áp dụng mà nhân viên chưa có tài khoản thì chặn; gửi lương khi đổi', () {
      const d = Decision1OfficeDraft(
        type: 'RECEPTION',
        employeeId: 'e1',
        mode: 'APPLY',
        effectiveDate: '2026-12-15',
        reason: 'Tiếp nhận từ công ty mẹ',
      );
      expect(validateDecision1Office(d, hasAccount: false), [
        'Chọn chức danh mới.',
        'Nhân viên chưa liên kết tài khoản, không thể bổ nhiệm vào chức danh ở Core.',
      ]);
      const ok = Decision1OfficeDraft(
        type: 'RECEPTION',
        employeeId: 'e1',
        mode: 'RECORD',
        effectiveDate: '2026-12-15',
        reason: 'Tiếp nhận',
        toPositionNodeId: 'pos-1',
        salaryChanged: true,
        toBaseSalaryText: '12.000.000',
      );
      expect(validateDecision1Office(ok, hasAccount: false), isEmpty);
      final body = buildDecision1OfficePayload(ok, withSalary: true);
      expect(body['toPositionNodeId'], 'pos-1');
      expect(body['salaryChanged'], isTrue);
      expect(body['toBaseSalary'], 12000000);
      expect(body.containsKey('members'), isFalse);
      expect(body.containsKey('decisionForm'), isFalse);
    });

    test('chấm dứt HĐLĐ: luôn duyệt rồi áp dụng, gửi kiểu chấm dứt; sửa thì bỏ loại, nhân viên, cách lưu', () {
      const d = Decision1OfficeDraft(
        type: 'TERMINATION',
        employeeId: 'e1',
        decisionForm: 'MUTUAL',
        mode: 'RECORD',
        effectiveDate: '2026-12-31',
        reason: 'Thoả thuận',
      );
      expect(validateDecision1Office(d), ['Chấm dứt HĐLĐ phải lập để duyệt và áp dụng.']);
      expect(decisionRequiresApply('TERMINATION'), isTrue);
      const ok = Decision1OfficeDraft(
        type: 'TERMINATION',
        employeeId: 'e1',
        decisionForm: 'MUTUAL',
        mode: 'APPLY',
        effectiveDate: '2026-12-31',
        reason: 'Thoả thuận',
      );
      expect(validateDecision1Office(ok), isEmpty);
      final body = buildDecision1OfficePayload(ok, withSalary: true);
      expect(body['decisionForm'], 'MUTUAL');
      expect(body.containsKey('salaryChanged'), isFalse);
      final patch = buildDecision1OfficeUpdate(ok, withSalary: true, version: 3);
      expect(patch.containsKey('decisionType'), isFalse);
      expect(patch.containsKey('employeeId'), isFalse);
      expect(patch.containsKey('mode'), isFalse);
      expect(patch['version'], 3);
    });
  });

  testWidgets('khung khen thưởng: chọn nhiều người có tìm, tiền gõ ra 10.000, tổng cộng theo mức chung', (tester) async {
    final employees = [
      HrmEmployeeItem.fromJson({'id': 'e1', 'code': 'NV01', 'fullName': 'Nguyễn An', 'department': 'Kỹ thuật'}),
      HrmEmployeeItem.fromJson({'id': 'e2', 'code': 'NV02', 'fullName': 'Trần Bình', 'department': 'Kinh doanh'}),
    ];
    var members = <DecisionMemberDraft>[];
    final common = TextEditingController();
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: StatefulBuilder(
          builder: (context, setState) => SingleChildScrollView(
            child: DecisionMemberSection(
              type: 'REWARD',
              employees: employees,
              members: members,
              onMembersChanged: (list) => setState(() => members = list),
              decisionForm: 'CASH',
              onFormChanged: (_) {},
              commonAmountCtrl: common,
              onCommonAmountChanged: () => setState(() {}),
              payrollMode: 'PAYROLL',
              onPayrollModeChanged: (_) {},
              seesSalary: true,
            ),
          ),
        ),
      ),
    ));

    await tester.tap(find.byKey(const Key('decisionMembersPicker')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'binh');
    await tester.pumpAndSettle();
    expect(find.text('Nguyễn An · NV01'), findsNothing);
    await tester.tap(find.text('Trần Bình · NV02'));
    await tester.pumpAndSettle();
    // Bấm ra ngoài để đóng vẫn giữ người đã chọn.
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(members.map((m) => m.employeeId), ['e2']);
    expect(find.text('Đã chọn 1 người'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('decisionCommonAmount')), '2000000');
    await tester.pumpAndSettle();
    expect(common.text, '2.000.000');
    expect(find.text('2.000.000 đ'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('decisionMemberAmount-e2')), '350000');
    await tester.pumpAndSettle();
    expect(members.single.amountText, '350.000');
    expect(find.text('350.000 đ'), findsOneWidget);
  });
}
