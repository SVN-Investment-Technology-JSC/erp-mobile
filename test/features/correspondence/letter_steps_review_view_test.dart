import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/core/i18n/app_i18n.dart';
import 'package:power_quality_analysis/features/correspondence/domain/models/correspondence_models.dart';
import 'package:power_quality_analysis/features/correspondence/presentation/widgets/detail/letter_steps_review_view.dart';

LetterStep _step(int seq, String name, String type, String status, {String? decision}) => LetterStep.fromJson({
      'id': 's$seq',
      'seq': seq,
      'name': name,
      'type': type,
      'status': status,
      if (decision != null) 'decision': decision,
      'assignees': <Map<String, dynamic>>[],
    });

void main() {
  setUpAll(() async {
    await AppI18n.instance.init();
  });

  testWidgets('Bước phòng ban xử lý đang chạy ghi "Đang xử lý"; chỉ bước duyệt mới "Đang chờ duyệt"; bước bị trả lại "Không đạt"', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: LetterStepsReviewView(steps: [
            _step(1, 'Giao phòng ban', 'approve', 'done', decision: 'approved'),
            _step(2, 'Phòng ban xử lý', 'process', 'active'),
            _step(3, 'Lãnh đạo duyệt và ký', 'approve', 'waiting', decision: 'returned'),
            _step(4, 'Văn thư kiểm tra', 'check', 'active'),
            _step(5, 'Tổng Giám đốc duyệt', 'approve', 'active'),
          ]),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Đang xử lý'), findsOneWidget);
    expect(find.text('Đang kiểm tra'), findsOneWidget);
    expect(find.text('Đang chờ duyệt'), findsOneWidget);
    expect(find.text('Không đạt'), findsOneWidget);
    expect(find.text('Đạt'), findsOneWidget);
  });
}
