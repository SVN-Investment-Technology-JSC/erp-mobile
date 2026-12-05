import 'package:power_quality_analysis/features/workspace/data/datasources/workspace_documents_api.dart';
import 'package:power_quality_analysis/features/workspace/presentation/widgets/task_detail/linked_docs_shared.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('LinkedDocsUtils.isPreviewable (khớp web previewKindOf)', () {
    test('PDF, ảnh, docx, xlsx, csv, video, âm thanh xem được', () {
      for (final t in [
        'application/pdf',
        'image/png',
        'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
        'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
        'text/csv',
        'video/mp4',
        'audio/mpeg',
      ]) {
        expect(LinkedDocsUtils.isPreviewable(t), isTrue, reason: t);
      }
    });
    test('ms-excel chỉ xem được khi đuôi là csv hoặc xlsx', () {
      expect(LinkedDocsUtils.isPreviewable('application/vnd.ms-excel', fileName: 'a.csv'), isTrue);
      expect(LinkedDocsUtils.isPreviewable('application/vnd.ms-excel', fileName: 'a.xlsx'), isTrue);
      expect(LinkedDocsUtils.isPreviewable('application/vnd.ms-excel', fileName: 'a.xls'), isTrue); // xls: Office đời cũ qua PDF
      expect(LinkedDocsUtils.isPreviewable('application/vnd.ms-excel', fileName: 'a.bin'), isFalse);
    });
    test('Office đời cũ xem qua PDF dù loại nội dung lạ', () {
      for (final f in ['a.doc', 'b.ppt', 'c.pptx', 'd.odt', 'e.ods', 'f.odp', 'g.rtf']) {
        expect(LinkedDocsUtils.isPreviewable('application/octet-stream', fileName: f), isTrue, reason: f);
      }
    });
    test('loại không cho xem trước thì phải tải xuống', () {
      expect(LinkedDocsUtils.isPreviewable('application/zip', fileName: 'a.zip'), isFalse);
      expect(LinkedDocsUtils.isPreviewable(null), isFalse);
    });
  });

  group('LinkedDocsUtils.folderRefOptions (khớp web AddFolderRefDialog)', () {
    const folders = [
      LinkedDocFolder(id: 'a', name: 'TÂN ÂN'),
      LinkedDocFolder(id: 'b', name: 'ASTRO', parentId: 'a'),
      LinkedDocFolder(id: 'c', name: 'Hợp đồng', parentId: 'a', projectId: 'p1'),
      LinkedDocFolder(id: 'd', name: 'Khác', projectId: 'p2'),
      LinkedDocFolder(id: 'e', name: 'Kho đơn vị'),
      LinkedDocFolder(id: 'f', name: 'Đã khoá', isActive: false),
    ];

    test('đường dẫn thư mục nối bằng dấu gạch', () {
      expect(LinkedDocsUtils.folderPath(folders, 'b'), 'TÂN ÂN / ASTRO');
      expect(LinkedDocsUtils.folderPath(folders, 'zz'), '');
    });

    test('bỏ thư mục gốc, thư mục cha, thư mục đã thêm và thư mục dự án khác', () {
      const doc = LinkedDoc(id: 'x', name: 'Tài liệu', folderId: 'b', projectId: 'p1', folderRefs: [LinkedDocFolderRef(id: 'r', folderId: 'c')]);
      final ids = LinkedDocsUtils.folderRefOptions(doc, folders).map((o) => o.id).toList();
      expect(ids, ['e']);
    });

    test('tài liệu dùng chung vào được thư mục của mọi dự án', () {
      const doc = LinkedDoc(id: 'x', name: 'Tài liệu', folderId: 'e');
      final ids = LinkedDocsUtils.folderRefOptions(doc, folders).map((o) => o.id).toSet();
      expect(ids, {'a', 'b', 'c', 'd'});
    });
  });
}
