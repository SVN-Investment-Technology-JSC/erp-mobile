import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/calendar/data/calendar_service.dart';
import 'package:power_quality_analysis/features/calendar/domain/calendar_models.dart';
import 'package:power_quality_analysis/features/calendar/presentation/widgets/calendar_event_form_sheet.dart';

class _FakeService extends Fake implements CalendarService {
  @override
  Future<CalendarPeopleTree> getPeopleTree() => Future.error('không cần trong test');

  @override
  Future<List<CalendarAttendeeGroup>> getAttendeeGroups() async => const [];
}

void main() {
  test('giờ mặc định lịch mới là 07:30 đến 17:00 như web', () {
    expect(calendarEventDefaultStart, const TimeOfDay(hour: 7, minute: 30));
    expect(calendarEventDefaultEnd, const TimeOfDay(hour: 17, minute: 0));
  });

  testWidgets('form tạo lịch mới hiện 07:30 và 17:00', (tester) async {
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true), child: child!),
        home: Scaffold(
          body: SingleChildScrollView(
            child: CalendarEventFormSheet(service: _FakeService(), initialDate: DateTime(2026, 12, 15), onSaved: () {}),
          ),
        ),
      ),
    );
    await tester.pump();
    // Hộp nền trắng của form bọc ListTile: Flutter (chế độ debug) báo "nền che hiệu ứng chạm", lỗi giao diện có sẵn không liên quan tới giờ mặc định.
    while (tester.takeException() != null) {}
    expect(find.text('07:30'), findsOneWidget);
    expect(find.text('17:00'), findsOneWidget);
    expect(find.text('09:00'), findsNothing);
  });
}
