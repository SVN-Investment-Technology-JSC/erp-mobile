import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/core/utils/payslip_view.dart';
import 'package:power_quality_analysis/features/hrm/presentation/widgets/components/payslip_penalty_events.dart';

void main() {
  const late = {
    'name': 'Phạt đi muộn',
    'type': 'OTHER_DEDUCTION',
    'amount': 50000,
    'penaltyEvents': [
      {'date': '2026-11-03', 'minutes': 5, 'occurrence': 1, 'amount': 10000},
      {'date': '2026-11-12', 'minutes': 8, 'occurrence': 2, 'amount': 20000},
    ],
  };

  test('đọc penaltyEvents; máy chủ cũ / khoản khác không có trường thì rỗng', () {
    final lines = parsePayslipLines({
      'lines': [
        late,
        {'name': 'Lương cơ bản', 'type': 'EARNING', 'amount': 10000000},
      ],
    });
    expect(lines[0].penaltyEvents, hasLength(2));
    expect(lines[0].penaltyEvents[1].minutes, 8);
    expect(lines[0].penaltyEvents[1].occurrence, 2);
    expect(lines[0].penaltyEvents[1].amount, 20000);
    expect(lines[0].penaltyEvents[0].dateLabel, '03/11/2026');
    expect(lines[1].penaltyEvents, isEmpty);
  });

  Future<void> pump(WidgetTester tester, List<PayslipPenaltyEvent> events) => tester.pumpWidget(
        MaterialApp(home: Scaffold(body: PayslipPenaltyEvents(events: events))),
      );

  testWidgets('mặc định thu gọn; bấm "Xem chi tiết (n lần)" mở bảng có cột Phút muộn', (tester) async {
    await pump(tester, PayslipLine.tryParse(late)!.penaltyEvents);
    expect(find.text('Xem chi tiết (2 lần)'), findsOneWidget);
    expect(find.byKey(const Key('payslipPenaltyTable')), findsNothing);
    await tester.tap(find.byKey(const Key('payslipPenaltyToggle')));
    await tester.pump();
    expect(find.text('Phút muộn'), findsOneWidget);
    expect(find.text('12/11/2026'), findsOneWidget);
    expect(find.text('20.000 đ'), findsOneWidget);
    await tester.tap(find.byKey(const Key('payslipPenaltyToggle')));
    await tester.pump();
    expect(find.byKey(const Key('payslipPenaltyTable')), findsNothing);
  });

  testWidgets('phạt không theo phút (không có minutes): không có cột Phút muộn; danh sách rỗng không hiện gì', (tester) async {
    await pump(tester, const [PayslipPenaltyEvent(date: '2026-11-05', occurrence: 1, amount: 50000)]);
    await tester.tap(find.byKey(const Key('payslipPenaltyToggle')));
    await tester.pump();
    expect(find.text('Phút muộn'), findsNothing);
    expect(find.text('50.000 đ'), findsOneWidget);
    await pump(tester, const []);
    expect(find.byKey(const Key('payslipPenaltyToggle')), findsNothing);
  });
}
