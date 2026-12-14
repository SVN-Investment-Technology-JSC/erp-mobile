import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/inventory/domain/documents/stock_document_logic.dart';
import 'package:power_quality_analysis/features/inventory/domain/documents/stock_document_models.dart';

void main() {
  test('nhập mua, xuất dự án luôn phải duyệt, kể cả khi có chứng từ nguồn (như server, ISS-BE-006)', () {
    for (final type in ['RECEIPT_PURCHASE', 'ISSUE_PROJECT']) {
      expect(requiresApproval(type), isTrue);
      expect(requiresApproval(type, '8d0f6c1e-2b8e-4f55-9d64-2f0d9a1c7e11'), isTrue);
    }
    for (final type in ['RECEIPT_OTHER', 'ISSUE_OTHER', 'ADJUSTMENT']) {
      expect(requiresApproval(type, 'src'), isTrue);
    }
    for (final type in ['ISSUE_SALES', 'ISSUE_WARRANTY', 'RECEIPT_SALES_RETURN', 'TRANSFER']) {
      expect(requiresApproval(type), isFalse);
    }
  });

  test('đọc nhật ký xử lý phiếu kho: người lập tự duyệt được đánh dấu', () {
    final doc = StockDoc.fromJson({
      'id': 'd1',
      'code': 'PN-2026-12-0001',
      'docType': 'RECEIPT_OTHER',
      'status': 'POSTED',
      'lines': [],
      'events': [
        {'action': 'CREATED', 'actorId': 'u1', 'selfApproved': false, 'occurredAt': '2026-12-13T01:00:00Z'},
        {'action': 'APPROVED', 'actorId': 'u1', 'selfApproved': true, 'occurredAt': '2026-12-13T01:05:00Z'},
      ],
    });
    expect(doc.events.map((e) => e.action), ['CREATED', 'APPROVED']);
    expect(doc.events.last.selfApproved, isTrue);
    expect(StockDoc.fromJson({'id': 'd2', 'lines': []}).events, isEmpty);
  });
}
