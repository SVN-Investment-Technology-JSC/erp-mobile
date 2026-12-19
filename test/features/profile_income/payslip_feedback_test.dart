// Trao đổi với nhân sự trên phiếu lương: nút hiện khi còn hạn hoặc đã có trao đổi, trạng thái trên thẻ, gửi tin dạng chat.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/hrm/presentation/widgets/dialogs/payslip_feedback_sheet.dart';
import 'package:power_quality_analysis/features/payroll/widgets/payslip_item_card.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

void main() {
  group('payslipFeedbackAvailable / payslipFeedbackStatusText', () {
    test('còn hạn gửi hoặc đã có trao đổi thì có nút', () {
      expect(payslipFeedbackAvailable({'feedback': {'canSend': true, 'count': 0}}), isTrue);
      expect(payslipFeedbackAvailable({'feedback': {'canSend': false, 'count': 2}}), isTrue);
      expect(payslipFeedbackAvailable({'feedback': {'canSend': false, 'count': 0}}), isFalse);
      // Máy chủ cũ chưa gửi `feedback`: không hiện nút.
      expect(payslipFeedbackAvailable({'id': 'p1'}), isFalse);
    });

    test('nhãn trạng thái', () {
      expect(payslipFeedbackStatusText({'feedback': {'status': 'OPEN'}}), 'payslip_feedback.status_open');
      expect(payslipFeedbackStatusText({'feedback': {'status': 'ANSWERED'}}), 'payslip_feedback.status_answered');
      expect(payslipFeedbackStatusText({'feedback': {'status': null}}), '');
    });
  });

  testWidgets('thẻ phiếu hiện trạng thái trao đổi', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: PayslipItemCard(
            item: {
              'id': 'p1',
              'payslipNo': 'PS-1',
              'snapshotJson': {
                'total': {'net_salary': 10000000, 'gross_salary': 12000000},
              },
              'feedback': {'status': 'OPEN', 'count': 1, 'canSend': true},
            },
            userName: 'A',
            employeeCode: 'NV1',
            department: 'P',
            position: 'C',
          ),
        ),
      ),
    ));
    expect(find.text('payslip_feedback.status_open'), findsOneWidget);
  });

  testWidgets('gửi tin: hiện tin vừa gửi và ghi trạng thái vào phiếu', (tester) async {
    final item = <String, dynamic>{'id': 'p1'};
    final sent = <String>[];
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: PayslipFeedbackSheet(
          item: item,
          load: (_) async => {'status': null, 'count': 0, 'canSend': true, 'deadline': null, 'messages': []},
          send: (id, message) async {
            sent.add('$id:$message');
            return (
              thread: <String, dynamic>{
                'status': 'OPEN',
                'count': 1,
                'canSend': true,
                'deadline': null,
                'messages': [
                  {'id': 'm1', 'side': 'EMPLOYEE', 'authorName': 'An', 'body': message, 'createdAt': '2026-12-14T01:00:00.000Z'},
                ],
              },
              error: null,
            );
          },
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('payslip_feedback.empty_hint'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Thiếu 2 ngày làm thêm');
    await tester.tap(find.byIcon(LucideIcons.send));
    await tester.pumpAndSettle();
    expect(sent, ['p1:Thiếu 2 ngày làm thêm']);
    expect(find.text('Thiếu 2 ngày làm thêm'), findsOneWidget);
    expect((item['feedback'] as Map)['status'], 'OPEN');
  });

  testWidgets('hết hạn: không còn ô nhập', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: PayslipFeedbackSheet(
          item: const {'id': 'p1'},
          load: (_) async => {
            'status': 'ANSWERED',
            'count': 2,
            'canSend': false,
            'deadline': '2026-12-08T03:00:00.000Z',
            'messages': [
              {'id': 'm1', 'side': 'EMPLOYEE', 'authorName': 'An', 'body': 'Hỏi', 'createdAt': '2026-12-02T01:00:00.000Z'},
              {'id': 'm2', 'side': 'HR', 'authorName': 'Kế toán', 'body': 'Đã bổ sung', 'createdAt': '2026-12-03T01:00:00.000Z'},
            ],
          },
          send: (_, _) async => (thread: null, error: null),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Đã bổ sung'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(find.text('payslip_feedback.closed_deadline'), findsOneWidget);
  });
}
