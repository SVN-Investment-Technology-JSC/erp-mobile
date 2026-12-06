import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';

void main() {
  testWidgets('sheet được nâng lên trên bàn phím và con thấy viewInsets = 0', (tester) async {
    double? childInset;
    await tester.pumpWidget(MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(viewInsets: const EdgeInsets.only(bottom: 300)),
        child: child!,
      ),
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => showAppModalBottomSheet<void>(
              context: context,
              isScrollControlled: true,
              builder: (ctx) {
                childInset = MediaQuery.viewInsetsOf(ctx).bottom;
                return const SizedBox(key: Key('sheet'), height: 100);
              },
            ),
            child: const Text('mở'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('mở'));
    await tester.pumpAndSettle();
    expect(childInset, 0);
    final bottom = tester.getBottomLeft(find.byKey(const Key('sheet'))).dy;
    expect(bottom, lessThanOrEqualTo(tester.view.physicalSize.height / tester.view.devicePixelRatio - 300 + 0.5));
  });
}
