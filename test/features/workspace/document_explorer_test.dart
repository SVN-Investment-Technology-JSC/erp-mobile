import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/workspace/data/datasources/workspace_document_explorer_api.dart';
import 'package:power_quality_analysis/features/workspace/data/models/workspace_models.dart';
import 'package:power_quality_analysis/features/workspace/domain/models/document_explorer_models.dart';

/// Dio giả: ghi lại yêu cầu, trả theo bộ xử lý.
class FakeAdapter implements HttpClientAdapter {
  final List<RequestOptions> requests = [];
  final ({int status, Object body}) Function(RequestOptions o) handler;
  FakeAdapter(this.handler);

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<List<int>>? requestStream, Future<void>? cancelFuture) async {
    requests.add(options);
    final r = handler(options);
    return ResponseBody.fromString(jsonEncode(r.body), r.status, headers: {
      Headers.contentTypeHeader: ['application/json'],
    });
  }

  @override
  void close({bool force = false}) {}
}

Dio fakeDio(FakeAdapter a) => Dio(BaseOptions(baseUrl: 'http://test'))..httpClientAdapter = a;

WorkspaceFolderItem folder(String id, String name, {String? parent, String? project}) =>
    WorkspaceFolderItem(id: id, name: name, parentId: parent, projectId: project);

WorkspaceDocumentItem doc(String id, String name, {String? folder, String? project, DateTime? at, String type = 'application/pdf'}) =>
    WorkspaceDocumentItem(id: id, name: name, folderId: folder, projectId: project, updatedAt: at, fileName: '$name.pdf', contentType: type);

void main() {
  group('projectGroupLabel', () {
    test('MÃ · Tên, thiếu một phần thì lấy phần còn lại', () {
      expect(projectGroupLabel('TA-01', 'Tân Ân'), 'TA-01 · Tân Ân');
      expect(projectGroupLabel('', 'Tân Ân'), 'Tân Ân');
      expect(projectGroupLabel('TA-01', null), 'TA-01');
      expect(projectGroupLabel(null, null), '');
    });
    test('nút nhóm dự án thiếu tên thì dựng lại từ mã và tên dự án', () {
      final n = DocFolderNode.fromJson({'kind': 'project', 'id': 'p1', 'name': '', 'projectCode': 'TA-01', 'projectName': 'Tân Ân'});
      expect(n.name, 'TA-01 · Tân Ân');
      expect(n.projectId, 'p1');
    });
    test('nhóm chỉ có một thư mục thì mở thẳng thư mục đó', () {
      final n = DocFolderNode.fromJson({'kind': 'project', 'id': 'p1', 'name': 'A · B', 'onlyFolderId': 'f9'});
      expect(n.target, DocLocation.folder('f9'));
      final m = DocFolderNode.fromJson({'kind': 'project', 'id': 'p2', 'name': 'A · C'});
      expect(m.target, DocLocation.project('p2'));
    });
  });

  group('DocBrowseQuery.toQuery', () {
    test('gốc: chỉ trang và sắp xếp', () {
      expect(const DocBrowseQuery().toQuery(), {'sort': 'updated', 'offset': 0, 'limit': kDocumentPageSize});
    });
    test('thư mục dùng parentId, nhóm dự án dùng projectId', () {
      expect(DocBrowseQuery(location: DocLocation.folder('f1')).toQuery()['parentId'], 'f1');
      final p = DocBrowseQuery(location: DocLocation.project('p1')).toQuery();
      expect(p['projectId'], 'p1');
      expect(p.containsKey('parentId'), isFalse);
    });
    test('tab dự án: gốc là chính dự án', () {
      expect(const DocBrowseQuery(scopeProjectId: 'p9').toQuery()['projectId'], 'p9');
    });
    test('tìm/lọc: phẳng, thu hẹp theo dự án của đường dẫn, không gửi parentId', () {
      final q = DocBrowseQuery(location: DocLocation.folder('f1'), search: '  hợp đồng ', kind: 'pdf', mine: true, sort: 'name', dir: 'desc', offset: 30);
      final m = q.toQuery(path: const [DocLocationStep(kind: DocNodeKind.project, id: 'p1', name: 'A · B', projectId: 'p1')]);
      expect(m, {'projectId': 'p1', 'search': 'hợp đồng', 'kind': 'pdf', 'mine': 'true', 'sort': 'name', 'dir': 'desc', 'offset': 30, 'limit': kDocumentPageSize});
      expect(q.isFlat, isTrue);
    });
    test('limit bị chặn ở trần máy chủ', () {
      expect(const DocBrowseQuery(limit: 999).toQuery()['limit'], kDocumentPageSizeMax);
    });
  });

  group('DocBrowsePage', () {
    test('đọc JSON, tổng và đường dẫn', () {
      final p = DocBrowsePage.fromJson({
        'folders': [
          {'kind': 'folder', 'id': 'f1', 'name': 'Hợp đồng', 'childCount': 2, 'documentCount': 5}
        ],
        'documents': [
          {'id': 'd1', 'name': 'HD 01', 'folderId': 'f1', 'currentVersion': {'fileName': 'a.pdf', 'contentType': 'application/pdf'}, 'projectName': 'Tân Ân', 'folderName': 'Hợp đồng'}
        ],
        'foldersTotal': 1,
        'documentsTotal': 61,
        'total': 62,
        'offset': 0,
        'limit': 30,
        'path': [
          {'kind': 'project', 'id': 'p1', 'name': 'TA · Tân Ân', 'projectId': 'p1'}
        ],
      });
      expect(p.loaded, 2);
      expect(p.hasMore, isTrue);
      expect(p.path.single.target, DocLocation.project('p1'));
      expect(p.documents.single.projectName, 'Tân Ân');
    });
    test('ghép trang bỏ trùng và giữ tổng mới', () {
      final a = DocBrowsePage(documents: [doc('1', 'A'), doc('2', 'B')], documentsTotal: 3, total: 3);
      final b = DocBrowsePage(documents: [doc('2', 'B'), doc('3', 'C')], documentsTotal: 3, total: 3, offset: 2);
      final m = a.merge(b);
      expect(m.documents.map((d) => d.id), ['1', '2', '3']);
      expect(m.hasMore, isFalse);
    });
  });

  group('quyết định API mới hay đường cũ', () {
    test('404 kiểu máy chủ cũ thì rơi về đường cũ, lỗi quyền của máy chủ mới thì không', () {
      expect(looksLikeOldServer(404, 'DOCUMENT_NOT_FOUND'), isTrue);
      expect(looksLikeOldServer(404, null), isTrue);
      expect(looksLikeOldServer(405, null), isTrue);
      expect(looksLikeOldServer(404, 'FOLDER_NOT_FOUND'), isFalse);
      expect(looksLikeOldServer(403, 'PROJECT_FORBIDDEN'), isFalse);
      expect(looksLikeOldServer(500, null), isFalse);
      expect(looksLikeOldServer(null, null), isFalse);
    });
    test('đã có một lần thành công thì không hạ cấp nữa', () {
      final t = DocApiModeTracker();
      expect(t.shouldFallBack(const DocExplorerException(statusCode: 404, code: 'DOCUMENT_NOT_FOUND')), isTrue);
      expect(t.useLegacy, isTrue);
      t.reset();
      t.markSuccess();
      expect(t.shouldFallBack(const DocExplorerException(statusCode: 404, code: 'DOCUMENT_NOT_FOUND')), isFalse);
      expect(t.useLegacy, isFalse);
    });
    test('phân loại lỗi để hiện lời nhắn', () {
      expect(classifyDocError(404, 'FOLDER_NOT_FOUND'), DocErrorKind.noFolder);
      expect(classifyDocError(404, 'DOCUMENT_NOT_FOUND'), DocErrorKind.noDocument);
      expect(classifyDocError(403, 'PROJECT_FORBIDDEN'), DocErrorKind.noProject);
      expect(classifyDocError(403, null), DocErrorKind.forbidden);
      expect(classifyDocError(0, null), DocErrorKind.network);
      expect(classifyDocError(500, null), DocErrorKind.generic);
    });
  });

  group('LegacyDocumentBrowser (máy chủ cũ)', () {
    final folders = [
      folder('u1', 'Quy định'),
      folder('u2', 'Biểu mẫu'),
      folder('a1', 'TA-01 · Tân Ân', project: 'p1'),
      folder('a2', 'Hợp đồng', parent: 'a1', project: 'p1'),
      folder('b1', 'Hồ sơ', project: 'p2'),
      folder('b2', 'Bản vẽ', project: 'p2'),
    ];
    final docs = [
      doc('d1', 'HD 01', folder: 'a2', project: 'p1', at: DateTime(2026, 12, 1)),
      doc('d2', 'HD 02', folder: 'a2', project: 'p1', at: DateTime(2026, 12, 5)),
      doc('d3', 'Nội quy', folder: 'u1', at: DateTime(2026, 11, 1)),
    ];
    final projects = [
      ProjectItem(id: 'p1', name: 'Tân Ân', code: 'TA-01', status: 'active'),
      ProjectItem(id: 'p2', name: 'Astro', code: 'AS-02', status: 'active'),
    ];
    final browser = LegacyDocumentBrowser(folders: folders, documents: docs, projects: projects);

    test('gốc: kho đơn vị rồi nhóm dự án mang tên "MÃ · Tên"', () {
      final p = browser.browse(const DocBrowseQuery());
      expect(p.folders.map((f) => f.name), ['Biểu mẫu', 'Quy định', 'AS-02 · Astro', 'TA-01 · Tân Ân']);
      final ta = p.folders.last;
      expect(ta.isProject, isTrue);
      expect(ta.onlyFolderId, 'a1');
      expect(p.folders[2].onlyFolderId, isNull);
      expect(p.total, 4);
    });
    test('nhóm dự án: thư mục cấp dự án', () {
      final p = browser.browse(DocBrowseQuery(location: DocLocation.project('p2')));
      expect(p.folders.map((f) => f.name), ['Bản vẽ', 'Hồ sơ']);
      expect(p.path.single.name, 'AS-02 · Astro');
    });
    test('thư mục: thư mục con trước rồi tài liệu, đường dẫn bỏ thư mục lặp tên dự án', () {
      final p = browser.browse(DocBrowseQuery(location: DocLocation.folder('a2')));
      expect(p.path.map((s) => s.name), ['TA-01 · Tân Ân', 'Hợp đồng']);
      expect(p.documents.map((d) => d.name), ['HD 02', 'HD 01']); // Cập nhật giảm dần
      final a1 = browser.browse(DocBrowseQuery(location: DocLocation.folder('a1')));
      expect(a1.folders.single.name, 'Hợp đồng');
      expect(a1.path.map((s) => s.name), ['TA-01 · Tân Ân']);
    });
    test('cắt trang trên dãy ghép thư mục + tài liệu', () {
      final first = browser.browse(DocBrowseQuery(location: DocLocation.folder('a1'), limit: 1));
      expect(first.folders.length, 1);
      expect(first.documents, isEmpty);
      final second = browser.browse(DocBrowseQuery(location: DocLocation.folder('a2'), limit: 1, offset: 1));
      expect(second.documents.single.name, 'HD 01');
      expect(second.total, 2);
    });
    test('tìm và lọc loại trả danh sách phẳng, sắp theo tên', () {
      final p = browser.browse(const DocBrowseQuery(search: 'hd', sort: 'name'));
      expect(p.folders, isEmpty);
      expect(p.documents.map((d) => d.name), ['HD 01', 'HD 02']);
      expect(browser.browse(const DocBrowseQuery(kind: 'image')).total, 0);
      expect(browser.browse(const DocBrowseQuery(kind: 'pdf')).total, 3);
    });
    test('tab dự án: gốc là các thư mục của dự án, tìm chỉ trong dự án', () {
      final p = browser.browse(const DocBrowseQuery(scopeProjectId: 'p1'));
      expect(p.folders.single.name, 'TA-01 · Tân Ân');
      expect(browser.browse(const DocBrowseQuery(scopeProjectId: 'p1', search: 'nội')).total, 0);
    });
    test('tìm thư mục cục bộ kèm đường dẫn', () {
      final hits = browser.searchFolders('hợp');
      expect(hits.single.path, 'TA-01 · Tân Ân / Hợp đồng');
    });
  });

  group('WorkspaceDocumentExplorerApi', () {
    test('browse gửi đúng đường dẫn và tham số, đọc trang', () async {
      final adapter = FakeAdapter((o) => (status: 200, body: {'folders': [], 'documents': [], 'total': 0, 'path': []}));
      final api = WorkspaceDocumentExplorerApi(dio: fakeDio(adapter));
      await api.browse(DocBrowseQuery(location: DocLocation.folder('f1'), sort: 'name', offset: 30));
      final r = adapter.requests.single;
      expect(r.path, '/api/workspace/v1/documents/browse');
      expect(r.queryParameters, {'parentId': 'f1', 'sort': 'name', 'offset': 30, 'limit': kDocumentPageSize});
    });
    test('lỗi 404 mang mã và trạng thái', () async {
      final adapter = FakeAdapter((o) => (status: 404, body: {'code': 'FOLDER_NOT_FOUND', 'message': 'x'}));
      final api = WorkspaceDocumentExplorerApi(dio: fakeDio(adapter));
      await expectLater(
        api.browse(DocBrowseQuery(location: DocLocation.folder('zz'))),
        throwsA(isA<DocExplorerException>().having((e) => e.kind, 'kind', DocErrorKind.noFolder)),
      );
    });
    test('searchFolders và folderTree', () async {
      final adapter = FakeAdapter((o) {
        if (o.path.endsWith('/folders/search')) {
          return (status: 200, body: {'items': [{'id': 'f1', 'name': 'Hợp đồng', 'projectId': 'p1', 'path': 'TA · Tân Ân / Hợp đồng'}]});
        }
        return (status: 200, body: {'items': [{'kind': 'project', 'id': 'p1', 'name': 'TA · Tân Ân', 'childCount': 2}], 'total': 150, 'offset': 0, 'limit': 100});
      });
      final api = WorkspaceDocumentExplorerApi(dio: fakeDio(adapter));
      final hits = await api.searchFolders(search: ' hợp ', excludeBranchOf: 'x', maxDepth: 3, sharedOnly: true);
      expect(hits.single.path, 'TA · Tân Ân / Hợp đồng');
      expect(adapter.requests.last.queryParameters, {'search': 'hợp', 'sharedOnly': 'true', 'maxDepth': 3, 'excludeBranchOf': 'x', 'limit': 30});
      final page = await api.folderTree(limit: 100);
      expect(page.hasMore, isTrue);
      expect(page.items.single.isProject, isTrue);
    });
  });
}
