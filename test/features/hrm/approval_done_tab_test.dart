import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/hrm/data/models/hrm_models.dart';
import 'package:power_quality_analysis/features/hrm/requests/domain/approval_done_tab_logic.dart';

/// Thẻ "Đã xử lý" của màn Đơn từ cần xử lý khớp tab "Đã xử lý" của web (`approvals-model.ts`).
void main() {
  group('isDoneRequest (web isDone: đơn không còn chờ)', () {
    test('đã duyệt, từ chối, đã rút / hủy là đã xử lý', () {
      expect(isDoneRequest(HrmRequestStatus.approved), isTrue);
      expect(isDoneRequest(HrmRequestStatus.rejected), isTrue);
      expect(isDoneRequest(HrmRequestStatus.cancelled), isTrue);
    });
    test('đơn chờ / đang xử lý / nháp không thuộc "Đã xử lý"', () {
      expect(isDoneRequest(HrmRequestStatus.pending), isFalse);
      expect(isDoneRequest(HrmRequestStatus.processing), isFalse);
      expect(isDoneRequest(HrmRequestStatus.draft), isFalse);
    });
  });

  group('canReverseApproved (web canReverse)', () {
    test('đơn đã duyệt thuộc nghỉ phép, làm thêm, công tác, giải trình công, tạm ứng, có quyền duyệt: có Hoàn duyệt', () {
      for (final type in [
        HrmRequestType.leave,
        HrmRequestType.overtime,
        HrmRequestType.businessTrip,
        HrmRequestType.attendanceCorrection,
        HrmRequestType.advance,
      ]) {
        expect(canReverseApproved(status: HrmRequestStatus.approved, type: type, canApprove: true), isTrue, reason: '$type');
      }
    });
    test('vắng mặt, đổi ca không có Hoàn duyệt (như web)', () {
      expect(canReverseApproved(status: HrmRequestStatus.approved, type: HrmRequestType.absence, canApprove: true), isFalse);
      expect(canReverseApproved(status: HrmRequestStatus.approved, type: HrmRequestType.shiftChange, canApprove: true), isFalse);
    });
    test('chưa duyệt xong hoặc không có quyền duyệt: không có Hoàn duyệt', () {
      expect(canReverseApproved(status: HrmRequestStatus.pending, type: HrmRequestType.leave, canApprove: true), isFalse);
      expect(canReverseApproved(status: HrmRequestStatus.rejected, type: HrmRequestType.leave, canApprove: true), isFalse);
      expect(canReverseApproved(status: HrmRequestStatus.approved, type: HrmRequestType.leave, canApprove: false), isFalse);
    });
  });

  group('doneEmptyMonthLabel (chữ trống theo tháng như web)', () {
    test('xem theo tháng, không lọc: "MM/YYYY"', () {
      expect(doneEmptyMonthLabel(month: DateTime(2026, 3), filtering: false), '03/2026');
    });
    test('đang lọc hoặc không có tháng: dùng chữ trống chung', () {
      expect(doneEmptyMonthLabel(month: DateTime(2026, 3), filtering: true), isNull);
      expect(doneEmptyMonthLabel(month: null, filtering: false), isNull);
    });
  });
}
