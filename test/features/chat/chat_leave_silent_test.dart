import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/chat/data/models/chat_models.dart';
import 'package:power_quality_analysis/features/chat/presentation/widgets/dialogs/leave_group_dialog.dart';

void main() {
  group('Tin hệ thống rời nhóm', () {
    test('rời bình thường và rời trong im lặng (tin này chỉ trưởng/phó nhóm nhận)', () {
      String name(String id) => id;
      expect(formatChatSystemEvent({'type': 'member.left'}, 'Lan', name), 'Lan đã rời nhóm');
      expect(formatChatSystemEvent({'type': 'member.left', 'silent': true}, 'Lan', name), 'Lan đã rời nhóm trong im lặng');
    });
  });

  group('Hộp xác nhận rời nhóm', () {
    testWidgets('mặc định rời bình thường (false)', (tester) async {
      bool? result;
      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async => result = await showLeaveGroupDialog(context, groupTitle: 'Dự án A'),
              child: const Text('mở'),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('mở'));
      await tester.pumpAndSettle();
      expect(find.text('Rời nhóm trong im lặng'), findsOneWidget);
      await tester.tap(find.text('Rời nhóm'));
      await tester.pumpAndSettle();
      expect(result, isFalse);
    });

    testWidgets('tích "Rời nhóm trong im lặng" thì trả true và hiện giải thích', (tester) async {
      bool? result;
      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async => result = await showLeaveGroupDialog(context, groupTitle: 'Dự án A'),
              child: const Text('mở'),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('mở'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('leaveSilentToggle')));
      await tester.pump();
      expect(find.text(leaveSilentHint), findsOneWidget);
      await tester.tap(find.text('Rời nhóm'));
      await tester.pumpAndSettle();
      expect(result, isTrue);
    });

    testWidgets('bấm Hủy thì trả null (không rời)', (tester) async {
      bool? result = false;
      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async => result = await showLeaveGroupDialog(context, groupTitle: 'Dự án A'),
              child: const Text('mở'),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('mở'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hủy'));
      await tester.pumpAndSettle();
      expect(result, isNull);
    });
  });
}
