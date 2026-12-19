// Luồng duyệt của Kinh doanh trên mobile: đọc `approvalFlow` của chi tiết báo giá và `approval-progress`.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/crm/domain/quotes/crm_quote_models.dart';
import 'package:power_quality_analysis/features/crm/presentation/quotes/crm_quote_panels.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

Map<String, dynamic> _detailJson({Object? approvalFlow, String status = 'DRAFT'}) => {
      'id': 'q1',
      'code': 'BG1',
      'customerId': 'c1',
      'customerCode': 'KH1',
      'customerName': 'Khách 1',
      'ownerUserId': 'u1',
      'status': status,
      'currentVersion': 1,
      'totalAmount': 0,
      'updatedAt': '2026-11-01T00:00:00Z',
      'createdAt': '2026-11-01T00:00:00Z',
      'versions': const [],
      'version': {
        'id': 'v1',
        'versionNo': 1,
        'status': status,
        'revision': 1,
        'createdAt': '2026-11-01T00:00:00Z',
        'shipping': {'amount': 0, 'vatRate': 10, 'cost': 0},
        'totals': const {},
        'form': const {},
        'lines': const [],
      },
      'procedure': null,
      'history': const [],
      'approvalCheck': const [],
      'approvalFlow': ?approvalFlow,
    };

void main() {
  group('CrmQuoteDetail.approvalFlow', () {
    test('đọc tên luồng và cờ hiện sơ đồ', () {
      final detail = CrmQuoteDetail.fromJson(
        _detailJson(approvalFlow: {'id': 'f1', 'name': 'Duyệt báo giá chuẩn', 'showDiagram': false}),
      );
      expect(detail.approvalFlow?.id, 'f1');
      expect(detail.approvalFlow?.name, 'Duyệt báo giá chuẩn');
      expect(detail.approvalFlow?.showDiagram, isFalse);
    });

    test('chưa có luồng thì rỗng (giữ cách duyệt theo ngưỡng), và copyWith giữ luồng', () {
      expect(CrmQuoteDetail.fromJson(_detailJson()).approvalFlow, isNull);
      final withFlow = CrmQuoteDetail.fromJson(_detailJson(approvalFlow: {'id': 'f1', 'name': 'A'}));
      expect(withFlow.copyWith(code: 'BG2').approvalFlow?.name, 'A');
      expect(withFlow.approvalFlow?.showDiagram, isTrue);
    });
  });

  group('CrmApprovalProgress', () {
    test('đọc các bước, nhánh đã chọn và bước đang chờ', () {
      final progress = CrmApprovalProgress.fromJson({
        'flowName': 'Luồng A',
        'status': 'running',
        'branchLabel': 'Đơn lớn',
        'steps': [
          {'name': 'Giám đốc duyệt', 'assignee': 'Giám đốc', 'state': 'done'},
          {'name': 'Kế toán', 'assignee': 'Kế toán 1', 'state': 'current'},
          {'name': 'Cuối', 'assignee': '', 'state': 'waiting'},
        ],
      });
      expect(progress.steps, hasLength(3));
      expect(progress.branchLabel, 'Đơn lớn');
      expect(progress.current?.name, 'Kế toán');
      expect(progress.completed, isFalse);
      expect(progress.failed, isFalse);
      expect(CrmApprovalProgress.fromJson({'flowName': 'A', 'status': 'completed'}).completed, isTrue);
      for (final status in ['rejected', 'cancelled', 'reversed']) {
        expect(CrmApprovalProgress.fromJson({'flowName': 'A', 'status': status}).failed, isTrue);
      }
    });
  });

  group('CrmApprovalProgressView', () {
    Future<void> pump(WidgetTester tester, CrmApprovalProgress progress) => tester.pumpWidget(
          MaterialApp(home: Scaffold(body: SingleChildScrollView(child: CrmApprovalProgressView(progress: progress)))),
        );

    testWidgets('hiện tên luồng, từng bước, người duyệt và biểu tượng theo trạng thái', (tester) async {
      await pump(
        tester,
        CrmApprovalProgress.fromJson({
          'flowName': 'Luồng A',
          'status': 'running',
          'branchLabel': 'Đơn lớn',
          'steps': [
            {'name': 'Giám đốc duyệt', 'assignee': 'Giám đốc', 'state': 'done'},
            {'name': 'Kế toán', 'assignee': 'Kế toán 1', 'state': 'current'},
          ],
        }),
      );
      expect(find.text('Luồng A'), findsOneWidget);
      expect(find.text('Giám đốc duyệt'), findsOneWidget);
      expect(find.text('Kế toán 1'), findsOneWidget);
      expect(find.byIcon(LucideIcons.circleCheck), findsNWidgets(2)); // Gửi duyệt + bước đã duyệt
      expect(find.byIcon(LucideIcons.clock), findsOneWidget);
      expect(find.byIcon(LucideIcons.circle), findsOneWidget); // kết quả chưa tới
    });

    testWidgets('bị từ chối: bước và kết quả màu đỏ', (tester) async {
      await pump(
        tester,
        CrmApprovalProgress.fromJson({
          'flowName': 'Luồng A',
          'status': 'rejected',
          'steps': [
            {'name': 'Giám đốc duyệt', 'assignee': 'Giám đốc', 'state': 'rejected'},
          ],
        }),
      );
      expect(find.byIcon(LucideIcons.circleX), findsNWidgets(2));
    });
  });
}
