import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:power_quality_analysis/core/i18n/app_i18n.dart';
import 'package:power_quality_analysis/features/hrm/data/models/hrm_personnel_decision_model.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await AppI18n.instance.init();
  });

  test('khen thưởng nhiều người: tên gọn, hình thức, tổng tiền, cách thanh toán; đã áp dụng thì không sửa, hủy được khi đã áp dụng', () {
    final d = HrmPersonnelDecision.fromJson({
      'id': 'd-1',
      'employeeId': 'e-1',
      'decisionType': 'REWARD',
      'status': 'APPLIED',
      'decisionForm': 'CASH',
      'payrollMode': 'PAYROLL',
      'totalAmount': 1500000,
      'members': [
        {'employeeId': 'e-1', 'employeeName': 'An', 'amount': 1000000, 'unitName': 'Phòng Kỹ thuật'},
        {'employeeId': 'e-2', 'employeeName': 'Bình', 'amount': '500000'},
      ],
    });
    expect(d.typeLabel, isNot('REWARD'));
    expect(d.members, hasLength(2));
    expect(d.members[1].amount, 500000);
    expect(d.peopleText, contains('An'));
    expect(d.peopleText, isNot('An'));
    expect(d.formLabel, isNot('CASH'));
    expect(d.changeSummary, contains('1.500.000 đ'));
    expect(d.unitName, 'Phòng Kỹ thuật');
    expect(d.canEdit, isFalse); // đã áp dụng
    expect(d.canCancel, isTrue);
  });

  test('chấm dứt HĐLĐ và phụ cấp: đọc được kiểu chấm dứt và thay đổi phụ cấp', () {
    final t = HrmPersonnelDecision.fromJson({
      'id': 'd-2',
      'employeeId': 'e-1',
      'employeeName': 'An',
      'decisionType': 'TERMINATION',
      'status': 'DRAFT',
      'decisionForm': 'MUTUAL',
    });
    expect(t.isTermination, isTrue);
    expect(t.peopleText, 'An');
    expect(t.changeSummary, isNot(contains('MUTUAL')));
    expect(t.canApprove, isTrue);
    expect(t.canEdit, isTrue); // nháp: sửa được trên mobile

    final a = HrmPersonnelDecision.fromJson({
      'id': 'd-3',
      'employeeId': 'e-1',
      'decisionType': 'SALARY_ADJUST',
      'status': 'DRAFT',
      'allowanceChanges': [
        {'payItemId': 'p1', 'payItemName': 'Ăn trưa', 'fromAmount': 800000, 'toAmount': 900000},
        {'payItemId': 'p2', 'payItemName': 'Điện thoại', 'fromAmount': 300000, 'toAmount': null},
      ],
    });
    expect(a.allowanceChanges.map((c) => c.toAmount), [900000, null]);
    expect(a.canEdit, isTrue);
    expect(a.changeSummary, contains('2'));
  });
}
