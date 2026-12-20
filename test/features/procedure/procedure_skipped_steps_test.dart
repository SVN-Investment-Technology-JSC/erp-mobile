import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/core/i18n/app_i18n.dart';
import 'package:power_quality_analysis/features/procedure/data/models/procedure_models.dart';
import 'package:power_quality_analysis/features/procedure/presentation/widgets/components/procedure_skipped_branch.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> _step(int order, String status, String name) => {
      'id': 's$order',
      'definitionStepId': 'd$order',
      'key': 'step$order',
      'order': order,
      'name': name,
      'status': status,
    };

/// Hồ sơ "Duyệt báo giá theo cấp": quy trình có 13 bước gồm nhiều tuyến duyệt theo cấp, chỉ một tuyến chạy
/// (bước 1 gửi duyệt, 12 Trưởng phòng, 13 Tổng giám đốc); 10 bước còn lại ở nhánh không đi.
Map<String, dynamic> _quote({Map<String, dynamic>? progress}) => {
      'id': 'I1',
      'code': 'PR-20261218-E79052',
      'title': 'Duyệt báo giá BG2600031 v1',
      'status': 'running',
      'startedAt': '2026-12-18T00:40:54Z',
      'currentStepId': 's13',
      'steps': [
        _step(1, 'completed', 'Người lập gửi duyệt'),
        for (var order = 2; order <= 11; order++) _step(order, 'skipped', 'Bước ${order - 1}: Người duyệt tuyến khác $order'),
        _step(12, 'completed', 'Bước 1: Trưởng phòng Kinh doanh duyệt'),
        _step(13, 'active', 'Bước 2: Tổng Giám đốc duyệt'),
      ],
      'progress': ?progress,
    };

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await AppI18n.instance.init();
  });

  group('Bước ở nhánh không đi không nằm trong tiến trình hồ sơ', () {
    test('đường đi chỉ gồm bước thật, nhánh không đi gom riêng, giữ thứ tự', () {
      final instance = ProcedureInstance.fromJson(_quote());
      expect(instance.steps, hasLength(13));
      expect(instance.pathSteps.map((step) => step.order), [1, 12, 13]);
      expect(instance.skippedSteps, hasLength(10));
      expect(instance.skippedSteps.every((step) => step.isSkipped), isTrue);
    });

    test('nhãn tiến độ lấy số máy chủ tính (2/3), không phải 2/13', () {
      final instance = ProcedureInstance.fromJson(_quote(progress: {'completed': 2, 'total': 3, 'isEstimate': false}));
      expect(instance.progressLabel, '2/3');
    });

    test('máy chủ chưa tính (hồ sơ cũ) thì đếm trên đường đi, vẫn không tính nhánh không đi', () {
      expect(ProcedureInstance.fromJson(_quote()).progressLabel, '2/3');
    });

    test('điểm rẽ nhánh chưa quyết thì tổng chỉ là ước lượng', () {
      final instance = ProcedureInstance.fromJson(_quote(progress: {'completed': 1, 'total': 4, 'isEstimate': true}));
      expect(instance.progressLabel, '1/~4');
    });

    test('quy trình tuyến tính không đổi: mọi bước đều là đường đi', () {
      final instance = ProcedureInstance.fromJson({
        'id': 'I2',
        'code': 'HS-2',
        'title': 'Tuyến tính',
        'status': 'running',
        'startedAt': '2026-12-18T00:00:00Z',
        'steps': [_step(1, 'completed', 'A'), _step(2, 'active', 'B'), _step(3, 'pending', 'C')],
      });
      expect(instance.pathSteps, hasLength(3));
      expect(instance.skippedSteps, isEmpty);
      expect(instance.progressLabel, '1/3');
    });

    test('progress sai kiểu thì bỏ qua, không văng', () {
      expect(ProcedureProgress.fromJson('rác'), isNull);
      expect(ProcedureProgress.fromJson({'completed': 'x'}), isNull);
    });
  });

  group('Dòng "Nhánh không đi"', () {
    testWidgets('thu gọn sẵn: chỉ thấy số bước; bấm mới xổ tên các bước', (tester) async {
      final steps = ProcedureInstance.fromJson(_quote()).skippedSteps;
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(child: ProcedureSkippedBranch(steps: steps)))));

      expect(find.textContaining('10'), findsOneWidget);
      expect(find.text('Bước 1: Người duyệt tuyến khác 2'), findsNothing);

      await tester.tap(find.byType(InkWell).first);
      await tester.pump();
      expect(find.text('Bước 1: Người duyệt tuyến khác 2'), findsOneWidget);

      await tester.tap(find.byType(InkWell).first);
      await tester.pump();
      expect(find.text('Bước 1: Người duyệt tuyến khác 2'), findsNothing);
    });

    testWidgets('không có bước nào ở nhánh không đi thì không hiện gì', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: Scaffold(body: ProcedureSkippedBranch(steps: []))));
      expect(find.byType(InkWell), findsNothing);
    });
  });
}
