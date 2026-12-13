import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/inventory/domain/documents/stock_document_logic.dart';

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
}
