import 'package:dio/dio.dart' show RequestOptions;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/core/i18n/app_i18n.dart';
import 'package:power_quality_analysis/features/workspace/data/datasources/workspace_document_explorer_api.dart';
import 'package:power_quality_analysis/features/workspace/data/models/workspace_models.dart';
import 'package:power_quality_analysis/features/workspace/presentation/widgets/components/workspace_documents_reports_view.dart';

import 'document_explorer_test.dart' show FakeAdapter, fakeDio;

Map<String, dynamic> node(String kind, String id, String name, {int children = 1, int docs = 0, String? only}) => {
      'kind': kind,
      'id': id,
      'name': name,
      'childCount': children,
      'documentCount': docs,
      'onlyFolderId': ?only,
    };

Map<String, dynamic> docJson(String id, String name) => {
      'id': id,
      'name': name,
      'folderId': 'f1',
      'projectId': 'p1',
      'versionCount': 1,
      'currentVersion': {'fileName': '$name.pdf', 'contentType': 'application/pdf', 'sizeBytes': 2048},
    };

Map<String, dynamic> page({List<Map<String, dynamic>> folders = const [], List<Map<String, dynamic>> docs = const [], int? foldersTotal, int? docsTotal, int offset = 0, List<Map<String, dynamic>> path = const []}) {
  final ft = foldersTotal ?? folders.length;
  final dt = docsTotal ?? docs.length;
  return {'folders': folders, 'documents': docs, 'foldersTotal': ft, 'documentsTotal': dt, 'total': ft + dt, 'offset': offset, 'limit': 30, 'path': path};
}

Future<FakeAdapter> pumpView(WidgetTester tester, ({int status, Object body}) Function(RequestOptions o) handler, {List<ProjectItem> projects = const []}) async {
  final adapter = FakeAdapter(handler);
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: WorkspaceDocumentsView(
        projects: projects,
        onRefresh: () {},
        explorerApi: WorkspaceDocumentExplorerApi(dio: fakeDio(adapter)),
        access: null,
      ),
    ),
  ));
  await tester.pumpAndSettle();
  return adapter;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async => AppI18n.instance.init());

  List<RequestOptions> browses(FakeAdapter a) => a.requests.where((r) => r.path.endsWith('/documents/browse')).toList();

  testWidgets('gốc: kho đơn vị và nhóm dự án "MÃ · Tên", không còn nhãn chung "Dự án"', (tester) async {
    final a = await pumpView(tester, (o) => (
          status: 200,
          body: page(folders: [node('folder', 'u1', 'Quy định', docs: 3), node('project', 'p1', 'TA-01 · Tân Ân', children: 2, docs: 40)])
        ));
    expect(find.text('Quy định'), findsOneWidget);
    expect(find.text('TA-01 · Tân Ân'), findsOneWidget);
    expect(find.text('Dự án'), findsNothing);
    final q = browses(a).single.queryParameters;
    expect(q.containsKey('parentId'), isFalse);
    expect(q.containsKey('projectId'), isFalse);
    expect(q['limit'], 30);
    expect(q['offset'], 0);
  });

  testWidgets('bấm nhóm dự án mở con bằng projectId và hiện đường dẫn', (tester) async {
    final a = await pumpView(tester, (o) {
      if (o.queryParameters['projectId'] == 'p1') {
        return (
          status: 200,
          body: page(folders: [node('folder', 'f1', 'Hợp đồng')], path: [
            {'kind': 'project', 'id': 'p1', 'name': 'TA-01 · Tân Ân', 'projectId': 'p1'}
          ])
        );
      }
      return (status: 200, body: page(folders: [node('project', 'p1', 'TA-01 · Tân Ân', children: 2)]));
    });
    await tester.tap(find.byKey(const ValueKey('node-project-p1')));
    await tester.pumpAndSettle();
    expect(find.text('Hợp đồng'), findsOneWidget);
    expect(find.text('TA-01 · Tân Ân'), findsOneWidget); // chỉ còn ở thanh đường dẫn
    expect(browses(a).last.queryParameters['projectId'], 'p1');
  });

  testWidgets('phân trang: cuộn tới cuối nạp trang kế bằng offset đã nạp, hiện tổng', (tester) async {
    final a = await pumpView(tester, (o) {
      final off = o.queryParameters['offset'] as int;
      final n = off == 0 ? 30 : 15;
      return (
        status: 200,
        body: page(folders: [for (var i = 0; i < n; i++) node('folder', 'f${off + i}', 'TM ${off + i}', children: 0)], foldersTotal: 45, offset: off)
      );
    });
    expect(find.text('45 thư mục · 0 tài liệu'), findsOneWidget);
    await tester.drag(find.byType(ListView).first, const Offset(0, -6000));
    await tester.pumpAndSettle();
    final offsets = browses(a).map((r) => r.queryParameters['offset']).toList();
    expect(offsets, [0, 30]);
    // Đã đủ 45: không gọi thêm.
    await tester.drag(find.byType(ListView).first, const Offset(0, -6000));
    await tester.pumpAndSettle();
    expect(browses(a).length, 2);
  });

  testWidgets('tìm kiếm debounce 300ms rồi gọi máy chủ danh sách phẳng', (tester) async {
    final a = await pumpView(tester, (o) {
      if (o.queryParameters['search'] == 'hợp đồng') {
        return (status: 200, body: page(docs: [docJson('d1', 'Hợp đồng A'), docJson('d2', 'Hợp đồng B')]));
      }
      return (status: 200, body: page(folders: [node('folder', 'u1', 'Quy định')]));
    });
    await tester.enterText(find.byKey(const ValueKey('docs-search')), 'hợp đồng');
    await tester.pump(const Duration(milliseconds: 200));
    expect(browses(a).length, 1); // chưa gọi
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pumpAndSettle();
    expect(browses(a).length, 2);
    expect(browses(a).last.queryParameters['search'], 'hợp đồng');
    expect(find.text('Hợp đồng A'), findsOneWidget);
    expect(find.text('Quy định'), findsNothing);
  });

  testWidgets('lọc loại và "Của tôi" gửi tham số lên máy chủ', (tester) async {
    final a = await pumpView(tester, (o) => (status: 200, body: page(docs: [docJson('d1', 'Bản vẽ')])));
    await tester.tap(find.byKey(const ValueKey('kind-pdf')));
    await tester.pumpAndSettle();
    expect(browses(a).last.queryParameters['kind'], 'pdf');
    await tester.tap(find.byKey(const ValueKey('mine')));
    await tester.pumpAndSettle();
    expect(browses(a).last.queryParameters['mine'], 'true');
    await tester.tap(find.byKey(const ValueKey('sort-name')));
    await tester.pumpAndSettle();
    expect(browses(a).last.queryParameters['sort'], 'name');
  });

  testWidgets('thư mục không có quyền: báo tiếng Việt, không lặp lại, về gốc được', (tester) async {
    final a = await pumpView(tester, (o) {
      if (o.queryParameters['parentId'] == 'f9') {
        return (status: 404, body: {'code': 'FOLDER_NOT_FOUND', 'message': 'not found'});
      }
      return (status: 200, body: page(folders: [node('folder', 'f9', 'Nội bộ')]));
    });
    await tester.tap(find.byKey(const ValueKey('node-folder-f9')));
    await tester.pumpAndSettle();
    expect(find.text('Thư mục không còn hoặc bạn không có quyền xem.'), findsOneWidget);
    final count = browses(a).length;
    await tester.pump(const Duration(seconds: 3));
    expect(browses(a).length, count); // không tự thử lại
    await tester.tap(find.text('Về gốc Tài liệu'));
    await tester.pumpAndSettle();
    expect(find.text('Nội bộ'), findsOneWidget);
  });

  testWidgets('dự án không có quyền (403) hiện lời nhắn về dự án', (tester) async {
    await pumpView(tester, (o) => (status: 403, body: {'code': 'PROJECT_FORBIDDEN', 'message': 'forbidden'}));
    expect(find.text('Bạn không có quyền xem tài liệu của dự án này.'), findsOneWidget);
  });

  testWidgets('máy chủ cũ (404 ở API mới): rơi về đường cũ, vẫn thấy nhóm dự án', (tester) async {
    final a = await pumpView(
      tester,
      (o) {
        if (o.path.endsWith('/documents/browse')) return (status: 404, body: {'code': 'DOCUMENT_NOT_FOUND', 'message': 'x'});
        if (o.path.endsWith('/folders')) {
          return (
            status: 200,
            body: {
              'items': [
                {'id': 'u1', 'name': 'Quy định'},
                {'id': 'a1', 'name': 'Hồ sơ', 'projectId': 'p1'},
                {'id': 'a2', 'name': 'Bản vẽ', 'projectId': 'p1'},
              ]
            }
          );
        }
        return (status: 200, body: {'items': <Object>[]});
      },
      projects: [ProjectItem(id: 'p1', name: 'Tân Ân', code: 'TA-01', status: 'active')],
    );
    expect(find.text('Quy định'), findsOneWidget);
    expect(find.text('TA-01 · Tân Ân'), findsOneWidget);
    expect(a.requests.where((r) => r.path.endsWith('/documents') || r.path.endsWith('/folders')).length, 2);
    // Bấm vào nhóm không gọi lại máy chủ cho API mới.
    final before = browses(a).length;
    await tester.tap(find.byKey(const ValueKey('node-project-p1')));
    await tester.pumpAndSettle();
    expect(find.text('Bản vẽ'), findsOneWidget);
    expect(browses(a).length, before);
  });
}
