import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/home/presentation/widgets/components/pending_request_heading.dart';

void main() {
  Future<Size> sizeOfName(WidgetTester tester, double width, String name, String department) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Row(
          children: [
            SizedBox(width: width, child: PendingRequestHeading(name: name, department: department)),
          ],
        ),
      ),
    ));
    return tester.getSize(find.text(name));
  }

  testWidgets('đơn vị dài không ép tên người thành từng chữ cái một dòng', (tester) async {
    final name = await sizeOfName(tester, 200, 'Trần Cao Vũ', 'Văn phòng Đại diện Tây Nguyên Khu vực miền Trung');
    // Tên Việt 11 ký tự cỡ 13.5 chỉ cần một dòng (~20px cao), không phải 11 dòng.
    expect(name.height, lessThan(40));
    expect(tester.takeException(), isNull);
  });

  testWidgets('đơn vị dài chỉ chiếm một dòng cắt chữ, tên dài tối đa hai dòng', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: SizedBox(
          width: 180,
          child: PendingRequestHeading(
            name: 'Nguyễn Thị Phương Thảo Nguyên Anh Khôi',
            department: 'Văn phòng Đại diện Tây Nguyên Khu vực miền Trung và các tỉnh lân cận',
          ),
        ),
      ),
    ));
    final dept = tester.getSize(find.textContaining('Văn phòng'));
    final name = tester.getSize(find.textContaining('Nguyễn Thị'));
    expect(dept.height, lessThan(20));
    expect(name.height, lessThan(44));
    expect(tester.takeException(), isNull);
  });

  testWidgets('không có đơn vị thì chỉ hiện tên', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: PendingRequestHeading(name: 'Lê Văn A'))));
    expect(find.text('Lê Văn A'), findsOneWidget);
  });
}
