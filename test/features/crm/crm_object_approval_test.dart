// Duyệt hợp đồng, đơn bán theo Quy trình duyệt của Kinh doanh trên mobile.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/crm/domain/common/crm_object_approval.dart';
import 'package:power_quality_analysis/features/crm/domain/contracts/crm_contract_models.dart';
import 'package:power_quality_analysis/features/crm/domain/orders/crm_order_models.dart';
import 'package:power_quality_analysis/features/crm/domain/quotes/crm_quote_models.dart';
import 'package:power_quality_analysis/features/crm/presentation/common/crm_object_approval_card.dart';

Map<String, dynamic> _approval(String status, {bool required = true, bool canSubmit = false, String? reason, String? instanceId}) => {
      'required': required,
      'status': status,
      'flowName': 'Duyệt hợp đồng',
      'reason': reason,
      'instanceId': instanceId,
      'instanceCode': instanceId == null ? null : 'PR-1',
      'canSubmit': canSubmit,
    };

void main() {
  group('CrmObjectApproval', () {
    test('đọc trạng thái và cờ trình duyệt do máy chủ tính', () {
      final a = CrmObjectApproval.fromJson(_approval('NONE', canSubmit: true));
      expect(a.canSubmit, isTrue);
      expect(a.status, 'NONE');
      expect(a.flowName, 'Duyệt hợp đồng');
    });

    test('Xác nhận bị chặn khi cần duyệt mà chưa duyệt xong hoặc đang chờ; không chặn khi đã duyệt hoặc không có luồng', () {
      bool blocks(String status, {bool required = true}) => CrmObjectApproval.fromJson(_approval(status, required: required)).blocksConfirm;
      expect(blocks('NONE'), isTrue);
      expect(blocks('REJECTED'), isTrue);
      expect(blocks('PENDING'), isTrue);
      expect(blocks('PENDING', required: false), isTrue);
      expect(blocks('APPROVED'), isFalse);
      expect(blocks('NONE', required: false), isFalse);
    });

    test('chi tiết hợp đồng và đơn đọc `approval` (rỗng khi không có)', () {
      final contract = CrmContractDetail.fromJson({
        'id': 'k1',
        'code': 'HD1',
        'type': 'SALE',
        'title': 'HĐ',
        'customerId': 'c',
        'customerCode': 'KH',
        'customerName': 'Khách',
        'status': 'DRAFT',
        'validFrom': '2026-12-01',
        'value': 1000,
        'ownerUserId': 'u',
        'revision': 1,
        'approval': _approval('PENDING', instanceId: 'i1'),
      });
      expect(contract.approval?.pending, isTrue);
      expect(contract.approval?.instanceId, 'i1');
      final order = CrmOrderDetail.fromJson({
        'id': 'o1',
        'code': 'DH1',
        'status': 'DRAFT',
        'source': 'DIRECT',
        'customerId': 'c',
        'customerCode': 'KH',
        'customerName': 'Khách',
        'ownerUserId': 'u',
        'revision': 1,
      });
      expect(order.approval, isNull);
    });
  });

  group('CrmObjectApprovalCard', () {
    Future<void> pump(WidgetTester tester, Map<String, dynamic>? approval, {VoidCallback? onSubmit, VoidCallback? onWithdraw, bool canWrite = true}) =>
        tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: CrmObjectApprovalCard(
                  approval: approval == null ? null : CrmObjectApproval.fromJson(approval),
                  isContract: true,
                  canWrite: canWrite,
                  busy: false,
                  onSubmit: onSubmit ?? () {},
                  onWithdraw: onWithdraw ?? () {},
                  loadProgress: () async => const CrmApprovalProgress(
                    flowName: 'Luồng A',
                    status: 'running',
                    steps: [CrmApprovalProgressStep(name: 'Tổng giám đốc duyệt', assignee: 'Bình', state: 'current')],
                  ),
                ),
              ),
            ),
          ),
        );

    testWidgets('chưa trình: nút Trình duyệt gọi onSubmit', (tester) async {
      var submitted = 0;
      await pump(tester, _approval('NONE', canSubmit: true), onSubmit: () => submitted++);
      await tester.tap(find.text('crm.approval.submit'));
      expect(submitted, 1);
      expect(find.text('crm.approval.withdraw'), findsNothing);
    });

    testWidgets('chờ duyệt: có Thu hồi và thanh tiến trình; không có nút Trình duyệt', (tester) async {
      var withdrawn = 0;
      await pump(tester, _approval('PENDING', instanceId: 'i1'), onWithdraw: () => withdrawn++);
      await tester.pumpAndSettle();
      expect(find.text('crm.approval.submit'), findsNothing);
      await tester.tap(find.text('crm.approval.withdraw'));
      expect(withdrawn, 1);
      expect(find.text('Luồng A'), findsOneWidget);
      expect(find.text('Tổng giám đốc duyệt'), findsOneWidget);
    });

    testWidgets('không có quyền ghi: không Thu hồi; đã duyệt: không nút; không có thông tin duyệt: rỗng', (tester) async {
      await pump(tester, _approval('PENDING', instanceId: 'i1'), canWrite: false);
      expect(find.text('crm.approval.withdraw'), findsNothing);
      await pump(tester, _approval('APPROVED', instanceId: 'i1'));
      expect(find.text('crm.approval.submit'), findsNothing);
      await pump(tester, null);
      expect(find.byType(CrmObjectApprovalCard), findsOneWidget);
      expect(find.text('crm.approval.submit'), findsNothing);
    });
  });
}
