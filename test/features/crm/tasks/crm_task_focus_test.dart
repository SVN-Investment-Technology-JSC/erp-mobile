// Port spec web: tasks/tasks-page.spec.tsx (liên kết #tasks/<id> từ thông báo chờ duyệt).
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/crm/domain/tasks/crm_task_models.dart';

void main() {
  CrmTaskList list() => CrmTaskList.fromJson({
        'awaitingMe': [
          {'kind': 'QUOTE_APPROVAL', 'quoteId': 'q1', 'versionNo': 2},
          {'kind': 'ADJUSTMENT_APPROVAL', 'subjectType': 'ADJUSTMENT', 'subjectId': 'adj-1', 'quoteId': ''},
        ],
        'mine': [
          {'kind': 'QUOTE_REJECTED', 'quoteId': 'q2', 'versionNo': 1},
        ],
        'waiting': [
          {'kind': 'ORDER_CREDIT_PENDING', 'subjectType': 'ORDER_CREDIT', 'subjectId': 'o 1', 'quoteId': ''},
        ],
      });

  test('khớp subjectId của điều chỉnh công nợ ở Chờ tôi duyệt', () {
    final hit = crmFocusedTask(list(), 'adj-1');
    expect(hit?.group, 0);
    expect(hit?.rowKey, 'ADJUSTMENT_APPROVAL:adj-1:1');
  });

  test('khớp quoteId ở Việc của tôi', () {
    expect(crmFocusedTask(list(), 'q2')?.group, 1);
  });

  test('giải mã id trong hash và tìm ở Đang chờ người khác duyệt', () {
    expect(crmFocusedTask(list(), 'o%201')?.group, 2);
  });

  test('không thấy hoặc rỗng thì null', () {
    expect(crmFocusedTask(list(), 'khong-co'), isNull);
    expect(crmFocusedTask(list(), '  '), isNull);
  });
}
