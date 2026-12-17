// Thẻ phiếu lương: phiếu điều chỉnh hiện nhãn và số chênh lệch có dấu; phiếu thường giữ như cũ.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/payroll/widgets/payslip_item_card.dart';

Widget _card(Map<String, dynamic> item) => MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: PayslipItemCard(item: item, userName: 'A', employeeCode: 'NV1', department: 'P', position: 'C'),
        ),
      ),
    );

void main() {
  testWidgets('phiếu thường', (tester) async {
    await tester.pumpWidget(_card({
      'id': 'p1',
      'payslipNo': 'PS-1',
      'snapshotJson': {
        'total': {'net_salary': 10000000, 'gross_salary': 12000000},
      },
    }));
    expect(find.text('hrm_modals.payslip.adjustment_badge'), findsNothing);
    expect(find.text('10.000.000 đ'), findsOneWidget);
    expect(find.text('12.000.000 đ'), findsOneWidget);
  });

  testWidgets('phiếu điều chỉnh', (tester) async {
    await tester.pumpWidget(_card({
      'id': 'p2',
      'payslipNo': 'PS-2',
      'kind': 'ADJUSTMENT',
      'snapshotJson': {
        'kind': 'ADJUSTMENT',
        'total': {'net_salary': -300000, 'gross_salary': 500000, 'full_net_salary': 9700000},
      },
    }));
    expect(find.text('hrm_modals.payslip.adjustment_badge'), findsOneWidget);
    expect(find.text('-300.000 đ'), findsOneWidget);
    expect(find.text('+500.000 đ'), findsOneWidget);
  });
}
