import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/core/i18n/app_i18n.dart';
import 'package:power_quality_analysis/features/procedure/data/models/procedure_models.dart';
import 'package:power_quality_analysis/features/procedure/presentation/widgets/components/procedure_linked_refs.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> _json(Map<String, dynamic> extra) => {
      'id': 'C1',
      'code': 'HS-CON',
      'title': 'Quyết toán tạm ứng — nối tiếp HS-CHA',
      'status': 'running',
      'startedAt': '2026-12-15T00:00:00Z',
      'steps': const [],
      ...extra,
    };

Future<void> _pump(WidgetTester tester, Widget child) =>
    tester.pumpWidget(MaterialApp(home: Scaffold(body: child)));

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await AppI18n.instance.init();
  });

  group('Mô hình liên kết hồ sơ nối tiếp', () {
    test('đọc linkedFrom / linkedChildren và nguồn linked_procedure', () {
      final child = ProcedureInstance.fromJson(_json({
        'sourceType': 'linked_procedure',
        'sourceId': 'P1',
        'linkedFrom': {'instanceId': 'P1', 'code': 'HS-CHA', 'stepName': 'Chi tạm ứng', 'status': 'completed', 'canView': true},
      }));
      expect(child.isLinkedProcedure, isTrue);
      expect(child.linkedFrom?.code, 'HS-CHA');
      expect(child.linkedFrom?.canOpen(), isTrue);

      final parent = ProcedureInstance.fromJson(_json({
        'linkedChildren': [
          {'instanceId': 'C1', 'code': 'HS-CON', 'status': 'running', 'canView': false},
          {'instanceId': '', 'code': 'bỏ'},
          'rác',
        ],
      }));
      expect(parent.isLinkedProcedure, isFalse);
      expect(parent.linkedChildren.map((ref) => ref.code), ['HS-CON']);
      expect(parent.linkedChildren.single.canOpen({'C1'}), isFalse);
    });

    test('server chưa ghi quyền xem thì dựa vào danh sách đang thấy, không rõ thì không mở', () {
      const ref = ProcedureLinkedRef(instanceId: 'P1', code: 'HS-CHA');
      expect(ref.canOpen({'P1'}), isTrue);
      expect(ref.canOpen({'X'}), isFalse);
      expect(ref.canOpen(), isFalse);
    });
  });

  group('Dòng liên kết trong chi tiết hồ sơ', () {
    testWidgets('hồ sơ con: "Nối tiếp từ HS-CHA (bước …)", bấm mở khi có quyền xem', (tester) async {
      String? opened;
      await _pump(
        tester,
        ProcedureLinkedFromMeta(
          parent: const ProcedureLinkedRef(instanceId: 'P1', code: 'HS-CHA', stepName: 'Chi tạm ứng', canView: true),
          onOpen: (id) => opened = id,
        ),
      );
      expect(find.text('Nối tiếp từ '), findsOneWidget);
      expect(find.text(' (bước “Chi tạm ứng”)'), findsOneWidget);
      await tester.tap(find.text('HS-CHA'));
      expect(opened, 'P1');
    });

    testWidgets('hồ sơ cha: danh sách hồ sơ nối tiếp; không có quyền xem thì chỉ hiện mã', (tester) async {
      String? opened;
      await _pump(
        tester,
        ProcedureLinkedChildrenMeta(
          children: const [
            ProcedureLinkedRef(instanceId: 'C1', code: 'HS-CON', status: 'running', canView: false),
          ],
          onOpen: (id) => opened = id,
        ),
      );
      expect(find.text('Hồ sơ nối tiếp '), findsOneWidget);
      expect(find.text(' (Đang xử lý)'), findsOneWidget);
      expect(find.byKey(const ValueKey('linked-C1')), findsNothing);
      await tester.tap(find.text('HS-CON'));
      expect(opened, isNull);
    });
  });
}
