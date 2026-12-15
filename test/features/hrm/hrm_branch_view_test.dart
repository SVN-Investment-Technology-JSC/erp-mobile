import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/core/permissions/hrm_permissions.dart';
import 'package:power_quality_analysis/features/hrm/widgets/hrm_unit_filter.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('Phạm vi xem theo nhánh (web viewActionsOf)', () {
    test('mỗi phạm vi mở đúng quyền xem tương ứng, không mở quyền chấm công gốc', () {
      expect(hrmViewActionsOf(const [], const ['hrm.request']), {'hrm.request.read'});
      expect(hrmViewActionsOf(const [], const ['hrm.attendance']), {'hrm.timesheet.read'});
      expect(hrmViewActionsOf(const [], const ['hrm.employee']), {'hrm.employee.read'});
      expect(hrmViewActionsOf(const ['hrm.self.read'], const ['hrm.attendance', 'khac']), {
        'hrm.self.read',
        'hrm.timesheet.read',
      });
    });

    test('phạm vi mở màn/tab XEM nhưng không cấp quyền thao tác', () {
      final caps = HrmCapabilities.instance;
      caps.debugSetActions(
        const ['hrm.self.read'],
        dataScopes: const ['hrm.request', 'hrm.attendance', 'hrm.employee'],
      );
      addTearDown(() => caps.debugSetActions(const []));

      expect(caps.hasDataScopes, isTrue);
      // Màn/tab xem.
      expect(caps.pageAllowed('/approvals'), isTrue);
      expect(caps.pageAllowed('/timekeeping'), isTrue);
      expect(caps.tabAllowed('/timekeeping', 'timesheets'), isTrue);
      expect(caps.pageAllowed('/attendance-monitor'), isTrue);
      expect(caps.pageAllowed('/employees'), isTrue);
      expect(caps.tabAllowed('/employees', 'employees'), isTrue);
      // `hrm.attendance` KHÔNG như `hrm.attendance.read`: tab Dữ liệu chấm công vẫn ẩn.
      expect(caps.tabAllowed('/timekeeping', 'data'), isFalse);
      expect(caps.tabAllowed('/employees', 'decisions'), isFalse);
      expect(caps.pageAllowed('/payroll'), isFalse);
      // Nút thao tác giữ quyền thật.
      expect(caps.can('hrm.request.read'), isFalse);
      expect(caps.can('hrm.request.approve'), isFalse);
      expect(caps.can('hrm.timesheet.export'), isFalse);
      expect(caps.canView('hrm.request.read'), isTrue);
      expect(caps.anyView(const ['hrm.request.approve', 'hrm.request.read']), isTrue);
    });

    test('không có phạm vi thì như cũ', () {
      final caps = HrmCapabilities.instance;
      caps.debugSetActions(const ['hrm.self.read']);
      addTearDown(() => caps.debugSetActions(const []));
      expect(caps.pageAllowed('/approvals'), isFalse);
      expect(caps.pageAllowed('/timekeeping'), isFalse);
      expect(caps.pageAllowed('/employees'), isFalse);
    });
  });

  group('Ô lọc Đơn vị', () {
    test('danh sách đơn vị bỏ trống, bỏ trùng, xếp không dấu', () {
      expect(hrmUnitOptions(const ['Phòng Kỹ thuật', null, '', ' Ban Giám đốc ', 'Phòng Kỹ thuật', 'Đội xe']), [
        'Ban Giám đốc',
        'Đội xe',
        'Phòng Kỹ thuật',
      ]);
      expect(hrmMatchesUnit('Đội xe', null), isTrue);
      expect(hrmMatchesUnit('Đội xe', 'Đội xe'), isTrue);
      expect(hrmMatchesUnit('Phòng A', 'Đội xe'), isFalse);
      expect(hrmMatchesUnit(null, 'Đội xe'), isFalse);
    });

    test('chỉ hiện khi có quyền xem rộng hoặc có phạm vi, và dữ liệu có đơn vị', () {
      final caps = HrmCapabilities.instance;
      addTearDown(() => caps.debugSetActions(const []));
      const wide = ['hrm.timesheet.read', 'hrm.attendance.read'];

      caps.debugSetActions(const ['hrm.request.approve']);
      expect(hrmShowsUnitFilter(const ['A', 'B'], wide), isFalse);

      caps.debugSetActions(const ['hrm.timesheet.read']);
      expect(hrmShowsUnitFilter(const ['A', 'B'], wide), isTrue);
      expect(hrmShowsUnitFilter(const [], wide), isFalse);

      caps.debugSetActions(const ['hrm.self.read'], dataScopes: const ['hrm.attendance']);
      expect(hrmShowsUnitFilter(const ['A'], wide), isTrue);
    });

    testWidgets('nút lọc mở danh sách có ô tìm và trả đơn vị đã chọn', (tester) async {
      String? picked = 'chưa chọn';
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: HrmUnitFilterButton(
                units: const ['Ban Giám đốc', 'Đội xe', 'Phòng Kỹ thuật'],
                selected: null,
                onChanged: (v) => picked = v,
              ),
            ),
          ),
        ),
      );
      expect(find.text('Đơn vị: Tất cả'), findsOneWidget);
      await tester.tap(find.text('Đơn vị: Tất cả'));
      await tester.pumpAndSettle();
      expect(find.text('Tất cả đơn vị'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'doi');
      await tester.pumpAndSettle();
      expect(find.text('Phòng Kỹ thuật'), findsNothing);
      await tester.tap(find.text('Đội xe'));
      await tester.pumpAndSettle();
      expect(picked, 'Đội xe');
    });
  });
}
