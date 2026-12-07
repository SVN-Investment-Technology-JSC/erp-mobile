import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/core/i18n/app_i18n.dart';
import 'package:power_quality_analysis/features/workspace/data/datasources/workspace_project_delete_api.dart';
import 'package:power_quality_analysis/features/workspace/presentation/widgets/project_detail/project_delete_sheet.dart';

/// Máy chủ giả theo (phương thức, đuôi đường dẫn); không khớp thì 404 như máy chủ cũ.
class _Server implements HttpClientAdapter {
  final Map<String, ({int status, Object body})> routes;
  final List<RequestOptions> calls = [];
  _Server(this.routes);

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    calls.add(options);
    final key = routes.keys.firstWhere((k) => '${options.method} ${options.path}'.endsWith(k), orElse: () => '');
    final r = key.isEmpty ? (status: 404, body: <String, dynamic>{'statusCode': 404, 'message': 'Cannot GET'}) : routes[key]!;
    return ResponseBody.fromString(jsonEncode(r.body), r.status, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  @override
  void close({bool force = false}) {}
}

WorkspaceProjectDeleteApi _api(_Server server) {
  final api = WorkspaceProjectDeleteApi();
  api.dio.interceptors.clear();
  api.dio.options.baseUrl = 'https://erp.test';
  api.dio.httpClientAdapter = server;
  return api;
}

const _check = '/api/workspace/v1/projects/p1/delete-check';
const _delete = '/api/workspace/v1/projects/p1/delete';

Map<String, dynamic> _checkBody({bool can = true, List<Map<String, dynamic>> blockers = const [], List<Map<String, dynamic>> warnings = const []}) => {
      'projectId': 'p1',
      'code': 'DA-0001',
      'canDelete': can,
      'blockers': blockers,
      'warnings': warnings,
      'workItemCount': 4,
      'memberCount': 1,
      'documentCount': 0,
    };

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await AppI18n.instance.init();
  });

  group('logic xoá dự án', () {
    test('máy chủ cũ (404/405) coi là chưa hỗ trợ, lỗi khác thì không', () async {
      final old = _api(_Server({}));
      expect(WorkspaceProjectDeleteApi.isUnsupported(await old.check('p1')), isTrue);
      final blocked = _api(_Server({'GET $_check': (status: 403, body: {'message': 'Không có quyền'})}));
      expect(WorkspaceProjectDeleteApi.isUnsupported(await blocked.check('p1')), isFalse);
      final fine = _api(_Server({'GET $_check': (status: 200, body: _checkBody())}));
      final res = await fine.check('p1');
      expect(WorkspaceProjectDeleteApi.isUnsupported(res), isFalse);
      expect(res.data?.canDelete, isTrue);
      expect(res.data?.workItemCount, 4);
    });

    test('chỉ bấm xoá được khi có lý do, gõ đúng mã (phân biệt hoa thường) và không bị chặn', () {
      const ok = ProjectDeletionCheck(canDelete: true);
      const blocked = ProjectDeletionCheck(canDelete: false);
      bool can(ProjectDeletionCheck? c, String reason, String typed) =>
          WorkspaceProjectDeleteApi.canSubmit(check: c, reason: reason, typedCode: typed, code: 'DA-0001');
      expect(can(ok, 'Tạo nhầm', 'DA-0001'), isTrue);
      expect(can(ok, ' Nhầm ', ' DA-0001 '), isTrue);
      expect(can(ok, 'ab', 'DA-0001'), isFalse);
      expect(can(ok, 'Tạo nhầm', 'da-0001'), isFalse);
      expect(can(blocked, 'Tạo nhầm', 'DA-0001'), isFalse);
      expect(can(null, 'Tạo nhầm', 'DA-0001'), isFalse);
    });

    test('xoá gửi đúng thân; bị chặn 409 thì đọc được từng lý do', () async {
      final server = _Server({
        'POST $_delete': (
          status: 409,
          body: {
            'statusCode': 409,
            'code': 'PROJECT_DELETE_BLOCKED',
            'message': 'Chưa xoá được dự án: Còn 1 phiếu thu/chi đã ghi sổ.',
            'details': {
              'blockers': [
                {'key': 'finance', 'message': 'Còn 1 phiếu thu/chi đã ghi sổ.', 'count': 1}
              ]
            },
          },
        ),
      });
      final res = await _api(server).delete('p1', reason: '  Tạo nhầm ', confirmCode: ' DA-0001 ');
      expect(res.ok, isFalse);
      expect(res.statusCode, 409);
      final blockers = WorkspaceProjectDeleteApi.blockersOf(res);
      expect(blockers.single.key, 'finance');
      expect(blockers.single.count, 1);
      final sent = server.calls.single.data as Map;
      expect(sent, {'reason': 'Tạo nhầm', 'confirmCode': 'DA-0001'});
    });
  });

  group('hộp Xoá dự án', () {
    Future<ValueNotifier<bool?>> open(WidgetTester tester, _Server server) async {
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final result = ValueNotifier<bool?>(null);
      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async => result.value = await showDeleteProjectSheet(
                context,
                projectId: 'p1',
                code: 'DA-0001',
                name: 'THO DEMO',
                api: _api(server),
              ),
              child: const Text('mở'),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('mở'));
      await tester.pumpAndSettle();
      return result;
    }

    Finder deleteButton() => find.widgetWithText(FilledButton, 'Xoá dự án');

    testWidgets('nêu hậu quả, khoá nút tới khi nhập lý do và đúng mã, rồi xoá thành công', (tester) async {
      final server = _Server({
        'GET $_check': (status: 200, body: _checkBody(warnings: [
          {'key': 'finance', 'message': 'Chưa kiểm tra được phiếu thu/chi.'}
        ])),
        'POST $_delete': (status: 200, body: {'id': 'p1'}),
      });
      final result = await open(tester, server);
      expect(find.textContaining('4 công việc'), findsOneWidget);
      expect(find.text('Chưa kiểm tra được phiếu thu/chi.', findRichText: true), findsNothing);
      expect(find.textContaining('Chưa kiểm tra được phiếu thu/chi.'), findsOneWidget);
      expect(tester.widget<FilledButton>(deleteButton()).onPressed, isNull);

      await tester.enterText(find.widgetWithText(TextField, 'Lý do xoá'), 'Tạo nhầm');
      await tester.enterText(find.widgetWithText(TextField, 'Gõ mã dự án DA-0001 để xác nhận'), 'DA-0002');
      await tester.pump();
      expect(tester.widget<FilledButton>(deleteButton()).onPressed, isNull);
      await tester.enterText(find.widgetWithText(TextField, 'Gõ mã dự án DA-0001 để xác nhận'), 'DA-0001');
      await tester.pump();
      expect(tester.widget<FilledButton>(deleteButton()).onPressed, isNotNull);

      await tester.tap(deleteButton());
      await tester.pumpAndSettle();
      expect(result.value, isTrue);
      expect(server.calls.where((c) => c.method == 'POST'), hasLength(1));
    });

    testWidgets('còn dữ liệu liên kết: hiện lý do bị chặn và không cho xoá', (tester) async {
      final server = _Server({
        'GET $_check': (status: 200, body: _checkBody(can: false, blockers: [
          {'key': 'crm', 'message': 'Còn 1 hợp đồng CRM đang hiệu lực.'}
        ])),
      });
      await open(tester, server);
      expect(find.textContaining('Chưa xoá được dự án'), findsOneWidget);
      expect(find.textContaining('Còn 1 hợp đồng CRM đang hiệu lực.'), findsOneWidget);
      expect(tester.widget<FilledButton>(deleteButton()).onPressed, isNull);
      expect(tester.widget<TextField>(find.widgetWithText(TextField, 'Lý do xoá')).enabled, isFalse);
    });
  });
}
