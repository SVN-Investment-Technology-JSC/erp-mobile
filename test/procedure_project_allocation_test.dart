import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/procedure/data/models/procedure_models.dart';
import 'package:power_quality_analysis/features/procedure/presentation/widgets/components/procedure_project_allocation_editor.dart';
import 'package:power_quality_analysis/features/procedure/presentation/widgets/dialogs/procedure_modals.dart';

/// Hồ sơ nhiều dự án (mẫu "Tách phiếu theo dự án"): bảng phân bổ trên form tạo đơn và danh sách phiếu theo dự án trên chi tiết.
void main() {
  const projects = [
    ProcedureRelatedProject(id: 'p1', code: 'DA01', name: 'Trạm biến áp Long An mở rộng giai đoạn hai'),
    ProcedureRelatedProject(id: 'p2', code: 'DA02', name: 'Dự án B'),
    ProcedureRelatedProject(id: 'p3', code: 'DA03', name: 'Dự án C'),
  ];

  group('luật bảng phân bổ (khớp server)', () {
    test('trùng dự án, số tiền không dương, quá số dự án', () {
      final rows = [
        ProcedureAllocationDraft(project: projects[0], amountText: '1.000.000'),
        ProcedureAllocationDraft(project: projects[0], amountText: '0'),
        ProcedureAllocationDraft(amountText: '5'),
      ];
      final issues = procedureAllocationIssues(rows, maxProjects: 2);
      expect(issues, contains('Quy trình này cho tối đa 2 dự án trong một hồ sơ (đang có 3).'));
      expect(issues, contains('Dòng 2: dự án DA01 đã có ở dòng 1.'));
      expect(issues, contains('Dòng 2: số tiền phải lớn hơn 0.'));
      expect(issues, contains('Dòng 3: chọn dự án.'));
      expect(procedureAllocationIssues([]), ['Thêm ít nhất một dự án vào bảng phân bổ.']);
    });

    test('gửi lên: "Áp dụng cho toàn bộ phiếu" bật thì không gửi giá trị riêng', () {
      final row = ProcedureAllocationDraft(project: projects[1], amountText: '2.500.000');
      row.counterpartyName.text = 'Nhà thầu B';
      expect(procedureAllocationPayload([row], applyToAll: true), [
        {'projectId': 'p2', 'projectCode': 'DA02', 'projectName': 'Dự án B', 'amount': 2500000},
      ]);
      expect(procedureAllocationPayload([row], applyToAll: false).single['counterpartyName'], 'Nhà thầu B');
    });

    test('đọc hồ sơ: bảng phân bổ và phiếu theo dự án', () {
      final instance = ProcedureInstance.fromJson({
        'id': 'i1',
        'code': 'PR-1',
        'title': 'Thanh toán',
        'status': 'running',
        'startedAt': '2026-12-16T00:00:00Z',
        'projectAllocations': [
          {'key': 'a', 'projectId': 'p1', 'projectCode': 'DA01', 'amount': 1000000},
          {'key': 'b', 'projectId': 'p2', 'projectCode': 'DA02', 'counterpartyName': 'Nhà thầu B'},
        ],
        'steps': [
          {
            'id': 's3',
            'key': 'CHI',
            'name': 'Chi tiền',
            'order': 3,
            'status': 'active',
            'integration': {'module': 'finance', 'action': 'voucher', 'voucherKind': 'PAYMENT', 'splitByProject': true, 'maxProjects': 5},
            'financeVoucher': {
              'activation': 1,
              'state': 'linked',
              'vouchers': [
                {'allocationKey': 'a', 'projectId': 'p1', 'projectCode': 'DA01', 'state': 'posted', 'code': 'PC-1', 'amount': 1000000},
              ],
            },
          },
        ],
      });
      expect(instance.projectAllocations.map((row) => row.projectCode), ['DA01', 'DA02']);
      expect(instance.projectAllocations[1].amount, isNull);
      expect(instance.projectAllocations[1].hasOverrides, isTrue);
      final step = instance.steps.single;
      expect(step.integration?.splitByProject, isTrue);
      expect(step.integration?.maxProjects, 5);
      expect(step.financeVoucher?.vouchers.single.state, 'posted');
      final definition = ProcedureDefinition.fromJson({
        'id': 'd1',
        'code': 'TT',
        'name': 'Thanh toán',
        'status': 'published',
        'steps': [
          {'id': 's3', 'key': 'CHI', 'order': 3, 'name': 'Chi tiền', 'integration': {'module': 'finance', 'action': 'voucher', 'voucherKind': 'PAYMENT', 'splitByProject': true}},
        ],
      });
      expect(definition.splitsByProject, isTrue);
      expect(definition.maxProjects, isNull);
    });
  });

  Future<void> pumpAt(WidgetTester tester, double width, Widget child) async {
    tester.view.physicalSize = Size(width, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(child: child))));
    await tester.pump();
  }

  for (final width in [320.0, 375.0, 600.0]) {
    testWidgets('bảng phân bổ không tràn ở bề ngang $width (bỏ tick hiện ô riêng, thêm/xoá dòng)', (tester) async {
      final rows = [
        ProcedureAllocationDraft(project: projects[0], amountText: '1.000.000.000'),
        ProcedureAllocationDraft(project: projects[1], amountText: '2.500.000'),
      ];
      var applyToAll = true;
      await pumpAt(
        tester,
        width,
        StatefulBuilder(
          builder: (context, setState) => ProcedureProjectAllocationEditor(
            rows: rows,
            projects: projects,
            applyToAll: applyToAll,
            onApplyToAllChanged: (value) => setState(() => applyToAll = value),
            onChanged: () => setState(() {}),
            maxProjects: 10,
            showIssues: true,
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('Tổng: 1.002.500.000 đ'), findsOneWidget);
      expect(find.text('Dự án chính'), findsOneWidget);

      await tester.tap(find.byType(Checkbox));
      await tester.pump();
      expect(find.text('Người nhận'), findsNWidgets(2));
      expect(tester.takeException(), isNull);

      await tester.ensureVisible(find.byKey(const ValueKey('allocation-add')));
      await tester.tap(find.byKey(const ValueKey('allocation-add')));
      await tester.pump();
      expect(rows, hasLength(3));
      expect(find.text('Dòng 3: chọn dự án.'), findsOneWidget);
      await tester.tap(find.byTooltip('Xoá dòng 3'));
      await tester.pump();
      expect(rows, hasLength(2));
      expect(tester.takeException(), isNull);

      // Gõ số tiền: định dạng ngăn nghìn khi gõ.
      await tester.enterText(find.byKey(const ValueKey('allocation-amount-1')), '3000000');
      await tester.pump();
      expect(rows[1].amount.text, '3.000.000');
    });

    testWidgets('danh sách phiếu theo dự án và bảng phân bổ trên chi tiết không tràn ở $width', (tester) async {
      final voucher = ProcedureStepFinanceVoucher.fromJson({
        'activation': 1,
        'state': 'linked',
        'amount': 3500000,
        'vouchers': [
          {'allocationKey': 'a', 'projectId': 'p1', 'projectCode': 'DA01', 'projectName': projects[0].name, 'state': 'posted', 'voucherId': 'v1', 'code': 'PC-2612-0001', 'amount': 1000000},
          {'allocationKey': 'b', 'projectId': 'p2', 'projectCode': 'DA02', 'state': 'linked', 'voucherId': 'v2', 'code': 'NHAP_PC_2612_0002', 'amount': 2500000},
          {'allocationKey': 'c', 'projectId': 'p3', 'projectCode': 'DA03', 'state': 'cancelled', 'code': 'NHAP_PC_3', 'requestedAmount': 500000, 'cancelledReason': 'Chưa nghiệm thu'},
        ],
      });
      await pumpAt(
        tester,
        width,
        Builder(
          builder: (context) => Column(
            children: [
              buildSplitFinanceVoucherList(context, voucher, kindLabel: 'Phiếu chi'),
              ProcedureProjectAllocationList(
                allocations: const [
                  ProcedureProjectAllocation(key: 'a', projectId: 'p1', projectCode: 'DA01', projectName: 'Trạm biến áp Long An mở rộng giai đoạn hai', amount: 1000000),
                  ProcedureProjectAllocation(key: 'b', projectId: 'p2', projectCode: 'DA02', amount: 2500000),
                ],
                vouchers: voucher.vouchers,
              ),
            ],
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(find.textContaining('Đã ghi sổ 1/2 phiếu'), findsOneWidget);
      expect(find.textContaining('Đã huỷ · Chưa nghiệm thu'), findsOneWidget);
      expect(find.textContaining('Phân bổ theo dự án · 3.500.000 đ'), findsOneWidget);
    });
  }
}
