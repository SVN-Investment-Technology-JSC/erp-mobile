// Hiển thị: mốc quá trình công tác (cũ / mới), tab Mức lương.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/profile_income/data/models/self_service_models.dart';
import 'package:power_quality_analysis/features/profile_income/presentation/widgets/components/career_event_timeline_item.dart';
import 'package:power_quality_analysis/features/profile_income/presentation/widgets/tabs/profile_salary_tab.dart';

String _fmt(dynamic raw) {
  final s = raw?.toString() ?? '';
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(s);
  return m == null ? '----' : '${m[3]}/${m[2]}/${m[1]}';
}

Widget _wrap(Widget child) => MaterialApp(home: Scaffold(body: SingleChildScrollView(child: child)));

void main() {
  testWidgets('mốc quyết định của máy chủ cũ: không nhãn, không ngày ban hành', (tester) async {
    await tester.pumpWidget(_wrap(CareerEventTimelineItem(
      event: CareerEventView.fromJson({
        'id': 'd1',
        'source': 'DECISION',
        'title': 'Bổ nhiệm',
        'effectiveDate': '2025-01-01',
        'positionName': 'Trưởng phòng',
      }),
      isFirst: true,
      formatDate: _fmt,
    )));
    expect(find.text('Bổ nhiệm: Trưởng phòng'), findsOneWidget);
    expect(find.text('profile.work.badge_pending'), findsNothing);
    expect(find.text('profile.work.issue_date'), findsNothing);
  });

  testWidgets('mốc quyết định chờ hiệu lực có nhãn và ngày ban hành; mốc lương hiện số tiền', (tester) async {
    await tester.pumpWidget(_wrap(Column(children: [
      CareerEventTimelineItem(
        event: CareerEventView.fromJson({
          'id': 'd2',
          'source': 'DECISION',
          'title': 'Điều chuyển',
          'effectiveDate': '2027-01-01',
          'issueDate': '2026-12-01',
          'effectiveTo': '2027-06-30',
          'status': 'APPROVED',
          'pending': true,
        }),
        isFirst: true,
        formatDate: _fmt,
      ),
      CareerEventTimelineItem(
        event: CareerEventView.fromJson({
          'id': 's1',
          'source': 'SALARY',
          'title': 'Thay đổi lương',
          'effectiveDate': '2026-01-01',
          'baseSalary': 12000000,
          'salaryType': 'GROSS',
        }),
        isFirst: false,
        formatDate: _fmt,
      ),
    ])));
    expect(find.text('profile.work.badge_pending'), findsOneWidget);
    expect(find.text('profile.work.issue_date'), findsOneWidget);
    expect(find.text('profile.work.tag_salary'), findsOneWidget);
    expect(find.textContaining('12.000.000'), findsOneWidget);
  });

  testWidgets('tab Mức lương: mức hiện hành, sắp tới, lịch sử', (tester) async {
    final salary = MySalary.fromJson({
      'current': {'baseSalary': 12000000, 'salaryType': 'GROSS', 'effectiveFrom': '2026-01-01'},
      'upcoming': {'baseSalary': 15000000, 'salaryType': 'GROSS', 'effectiveFrom': '2027-01-01'},
      'history': [
        {'baseSalary': 15000000, 'salaryType': 'GROSS', 'effectiveFrom': '2027-01-01'},
        {'baseSalary': 12000000, 'salaryType': 'GROSS', 'effectiveFrom': '2026-01-01', 'effectiveTo': '2026-12-31'},
      ],
    });
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ProfileSalaryTabContent(salary: salary, loading: false, error: null, onRefresh: () async {}),
      ),
    ));
    expect(find.text('12.000.000 đ'), findsNWidgets(2));
    expect(find.text('15.000.000 đ'), findsNWidgets(2));
    expect(find.text('profile.salary.current_empty'), findsNothing);
  });

  testWidgets('tab Mức lương khi chưa có hồ sơ lương', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ProfileSalaryTabContent(salary: const MySalary(), loading: false, error: null, onRefresh: () async {}),
      ),
    ));
    expect(find.text('profile.salary.current_empty'), findsOneWidget);
    expect(find.text('profile.salary.upcoming_empty'), findsOneWidget);
    expect(find.text('profile.salary.history_empty'), findsOneWidget);
  });
}
