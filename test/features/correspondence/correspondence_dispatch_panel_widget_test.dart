import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/core/i18n/app_i18n.dart';
import 'package:power_quality_analysis/features/correspondence/domain/models/correspondence_models.dart';
import 'package:power_quality_analysis/features/correspondence/domain/repositories/i_correspondence_repository.dart';
import 'package:power_quality_analysis/features/correspondence/presentation/widgets/detail/dispatch_letter_panel.dart';
import 'package:power_quality_analysis/features/procedure/presentation/widgets/sheets/procedure_wbs_editor_sheet.dart';
import 'package:power_quality_analysis/features/procedure/utils/procedure_wbs_logic.dart';

LetterDetail _letter() => LetterDetail.fromJson({
      'id': 'L1',
      'direction': 'incoming',
      'displayNo': '12/CV',
      'receivedOn': '2026-12-01',
      'senderOrg': 'Sở X',
      'subject': 'Trích yếu',
      'stage': 'received',
      'stageLabel': 'Tiếp nhận',
      'kind': 'cv',
      'urgency': 'normal',
      'confidentiality': 'none',
      'actions': {'dispatch': true},
      'flow': [
        {'key': 'received', 'label': 'Văn thư tiếp nhận', 'kind': 'start', 'state': 'current'},
        {'key': 'p', 'label': 'Phòng ban xử lý', 'kind': 'process', 'state': 'todo'},
        {'key': 'closing', 'label': 'Hoàn tất', 'kind': 'end', 'state': 'todo'},
      ],
    });

CorrespondenceConfig _config() => CorrespondenceConfig.fromJson({
      'catalog': [
        {'id': '1', 'kind': 'letter_type', 'code': 'cv', 'name': 'Công văn', 'defaultUnitIds': ['u1']},
        {'id': '2', 'kind': 'urgency', 'code': 'normal', 'name': 'Thường'},
        {'id': '3', 'kind': 'confidentiality', 'code': 'none', 'name': 'Thường (độ mật)'},
      ],
      'workflows': [
        {
          'id': 'w',
          'name': 'QT mặc định',
          'direction': 'incoming',
          'isDefault': true,
          'steps': [
            {'key': 'p', 'name': 'Phòng ban xử lý', 'type': 'process'},
          ],
        },
      ],
    });

/// Kho giả: chỉ trả lời việc đọc người duyệt bước sắp tới (không cần chọn).
class _FakeRepository implements ICorrespondenceRepository {
  @override
  Future<StepChoice?> getStepChoice(String letterId, {String? kind}) async => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await AppI18n.instance.init();
  });

  testWidgets('Ô giao của văn thư hiện phân loại, quy trình và chọn phòng ban theo bước kế tiếp', (tester) async {
    tester.view.physicalSize = const Size(900, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Map<String, dynamic>? sent;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: DispatchLetterPanel(
            letter: _letter(),
            config: _config(),
            directory: CorrespondenceDirectory.fromJson({
              'units': [
                {'id': 'u1', 'name': 'Phòng Kinh doanh', 'members': []},
              ],
            }),
            canQuickAdd: true,
            repository: _FakeRepository(),
            onDispatch: (body) async => sent = body,
            onReturn: (_) async {},
            onCancel: (_) async {},
          ),
        ),
      ),
    ));
    await tester.pump();
    expect(find.text('Công văn'), findsWidgets);
    expect(find.text('Thường'), findsWidgets);
    expect(find.textContaining('QT mặc định'), findsWidgets);
    // Bước kế tiếp là phòng ban xử lý: phòng gợi ý của loại văn bản đã được chọn sẵn
    expect(find.text('Phòng Kinh doanh'), findsWidgets);
    expect(sent, isNull);
  });

  testWidgets('Trình sửa phân rã: tổng trọng số phải đúng 100 mới lưu được', (tester) async {
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    ProcedureWbsEditorResult? result;
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: ElevatedButton(
            onPressed: () async {
              result = await showProcedureWbsEditor(
                context,
                stepName: 'Bước 1',
                initial: [
                  ProcedureSubtaskDraft(title: 'Việc A', weight: 60),
                  ProcedureSubtaskDraft(title: 'Việc B', weight: 30),
                ],
                initialMode: 'parallel',
                assignees: const [],
                materials: const [],
              );
            },
            child: const Text('mở'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('mở'));
    await tester.pumpAndSettle();
    expect(find.text('Việc A'), findsOneWidget);
    expect(find.textContaining('90'), findsWidgets);

    // Sửa trọng số việc B thành 40 thì đủ 100 và lưu được
    final weightField = find.byType(TextField).at(3);
    await tester.enterText(weightField, '40');
    await tester.pump();
    await tester.tap(find.byType(ElevatedButton).last);
    await tester.pumpAndSettle();
    expect(result, isNotNull);
    expect(result!.items.map((e) => e['title']), ['Việc A', 'Việc B']);
    expect(result!.items.map((e) => e['weight']), [60.0, 40.0]);
    expect(result!.executionMode, 'parallel');
  });
}
