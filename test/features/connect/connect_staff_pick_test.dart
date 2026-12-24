import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_models.dart';
import 'package:power_quality_analysis/features/connect/presentation/inbox/connect_staff_widgets.dart';

import 'connect_test_support.dart';

void main() {
  setUp(() async => setUpConnectEnv());

  const staff = [
    ConnectStaffMember(id: 'u1', name: 'Nguyễn Văn An'),
    ConnectStaffMember(id: 'u2', name: 'Trần Thị Bích'),
    ConnectStaffMember(id: 'u3', name: 'Lê Văn Cường'),
  ];

  for (final scale in [1.0, 1.3]) {
    testWidgets('chọn nhân viên: tìm tên không dấu, chọn nhiều, chip giữ người đã chọn khi lọc (320px, chữ ${scale}x)', (tester) async {
      await setScreen(tester, width: 320, height: 640);
      final picked = <String>{};
      await tester.pumpWidget(wrapApp(
        auth: TestAuth(staff: true),
        home: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
            child: Scaffold(body: StatefulBuilder(builder: (_, setS) => ConnectStaffPickList(staff: staff, picked: picked, onChanged: () => setS(() {})))),
          ),
        ),
      ));
      await settle(tester);
      expect(find.byKey(const Key('pickSearch')), findsOneWidget);
      expect(find.byKey(const Key('pick_u1')), findsOneWidget);
      expect(find.byKey(const Key('pick_u3')), findsOneWidget);

      await tester.enterText(find.byKey(const Key('pickSearch')), 'van');
      await settle(tester);
      expect(find.byKey(const Key('pick_u1')), findsOneWidget);
      expect(find.byKey(const Key('pick_u3')), findsOneWidget);
      expect(find.byKey(const Key('pick_u2')), findsNothing);

      await tester.tap(find.byKey(const Key('pick_u1')));
      await tester.tap(find.byKey(const Key('pick_u3')));
      await settle(tester);
      expect(picked, {'u1', 'u3'});

      await tester.enterText(find.byKey(const Key('pickSearch')), 'bich');
      await settle(tester);
      expect(find.byKey(const Key('pick_u2')), findsOneWidget);
      expect(find.byKey(const Key('pickChip_u1')), findsOneWidget, reason: 'người đã chọn vẫn hiện thành chip khi lọc');
      await tester.tap(find.byKey(const Key('pick_u2')));
      await settle(tester);
      expect(picked, {'u1', 'u2', 'u3'});

      await tester.enterText(find.byKey(const Key('pickSearch')), 'khong co');
      await settle(tester);
      expect(find.byKey(const Key('pickNoMatch')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('chọn một người (Chuyển phụ trách): có ô tìm, bấm tên là chọn', (tester) async {
    await setScreen(tester, width: 360);
    String? one;
    await tester.pumpWidget(wrapApp(
      auth: TestAuth(staff: true),
      home: Scaffold(body: ConnectStaffPickList(staff: staff, picked: <String>{}, multiple: false, onChanged: () {}, onPickOne: (id) => one = id)),
    ));
    await settle(tester);
    await tester.enterText(find.byKey(const Key('pickSearch')), 'cuong');
    await settle(tester);
    expect(find.byKey(const Key('pick_u1')), findsNothing);
    await tester.tap(find.byKey(const Key('pick_u3')));
    expect(one, 'u3');
  });
}
