import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/core/permissions/hrm_permissions.dart';
import 'package:power_quality_analysis/features/procedure/presentation/widgets/tabs/procedure_instance_comments_tab.dart';
import 'package:power_quality_analysis/features/workspace/data/repositories/workspace_repository_impl.dart';
import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('khu vực mới của phạm vi xem theo nhánh (PR web #311)', () {
    test('hrm.decision mở tab Quyết định (xem theo đơn vị); hrm.contract không mở màn nào; khoá lạ bỏ qua', () {
      expect(hrmViewActionsOf(const [], const ['hrm.decision']), {'hrm.appointment.read.unit'});
      expect(hrmViewActionsOf(const [], const ['hrm.contract']), isEmpty);
      expect(hrmViewActionsOf(const [], const ['procedure.instance', 'workspace.task', 'workspace.project']), isEmpty);
    });

    test('thứ tự dataScopes không quan trọng; chỉ có nhánh quyết định thì vẫn không có nút lập/duyệt', () {
      final caps = HrmCapabilities.instance;
      addTearDown(() => caps.debugSetActions(const []));
      const scopes = ['hrm.decision', 'hrm.contract', 'hrm.employee', 'procedure.instance', 'hrm.request'];
      final results = <List<bool>>[];
      for (final order in [scopes, scopes.reversed.toList(), [...scopes]..sort()]) {
        caps.debugSetActions(const ['hrm.self.read'], dataScopes: order);
        results.add([
          caps.pageAllowed('/employees'),
          caps.tabAllowed('/employees', 'employees'),
          caps.tabAllowed('/employees', 'decisions'),
          caps.pageAllowed('/approvals'),
          caps.can('hrm.appointment.manage'),
          caps.can('hrm.appointment.approve'),
          caps.can('hrm.contract.manage'),
        ]);
      }
      expect(results.map((r) => r.join(',')).toSet().length, 1, reason: 'kết quả như nhau với mọi thứ tự');
      expect(results.first, [true, true, true, true, false, false, false]);
    });

    test('backend cũ chưa có khoá mới: tab Quyết định vẫn theo quyền thật như trước', () {
      final caps = HrmCapabilities.instance;
      addTearDown(() => caps.debugSetActions(const []));
      caps.debugSetActions(const ['hrm.appointment.read'], dataScopes: const ['hrm.employee']);
      expect(caps.tabAllowed('/employees', 'decisions'), isTrue);
      caps.debugSetActions(const ['hrm.self.read'], dataScopes: const ['hrm.employee']);
      expect(caps.tabAllowed('/employees', 'decisions'), isFalse);
    });
  });

  group('Công việc ngoài dự án: ngăn "Trong nhánh" (workspace.task)', () {
    test('đọc branchAvailable trong {data: {items, branchAvailable}} hoặc dạng phẳng', () {
      final a = parseStandaloneTaskList({
        'data': {
          'items': [
            {'id': 't1', 'code': 'CV-1', 'title': 'Việc 1'},
          ],
          'branchAvailable': true,
        },
      });
      expect(a.items.single.id, 't1');
      expect(a.branchAvailable, isTrue);
      final b = parseStandaloneTaskList({
        'items': const [],
        'branchAvailable': true,
      });
      expect(b.branchAvailable, isTrue);
    });

    test('máy chủ cũ (không có cờ / trả mảng): không hiện ngăn nhánh', () {
      expect(parseStandaloneTaskList({'data': {'items': const []}}).branchAvailable, isFalse);
      final c = parseStandaloneTaskList([
        {'id': 't2', 'code': 'CV-2', 'title': 'Việc 2'},
      ]);
      expect(c.items.single.id, 't2');
      expect(c.branchAvailable, isFalse);
      expect(parseStandaloneTaskList(null).items, isEmpty);
    });
  });

  testWidgets('hồ sơ quy trình chỉ xem theo nhánh: ẩn ô gửi trao đổi', (tester) async {
    final ctrl = TextEditingController();
    addTearDown(ctrl.dispose);
    Widget host(bool canComment) => MaterialApp(
          home: Scaffold(
            body: ProcedureInstanceCommentsTab(
              dio: Dio(),
              instanceId: 'i-1',
              comments: const [],
              chatController: ctrl,
              onSendComment: (_) async {},
              onInstanceUpdated: (_) {},
              canComment: canComment,
            ),
          ),
        );
    await tester.pumpWidget(host(false));
    expect(find.byKey(const Key('procedureCommentsReadOnly')), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    await tester.pumpWidget(host(true));
    expect(find.byKey(const Key('procedureCommentsReadOnly')), findsNothing);
    expect(find.byType(TextField), findsOneWidget);
  });
}
