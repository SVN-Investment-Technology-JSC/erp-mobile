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
}
