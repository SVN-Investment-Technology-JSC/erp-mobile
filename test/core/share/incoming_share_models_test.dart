import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/core/share/incoming_share_models.dart';

void main() {
  group('IncomingSharePayload.tryParse', () {
    test('parses single file and subject/text', () {
      final payload = IncomingSharePayload.tryParse({
        'files': [
          {
            'path': '/cache/incoming_share/1_report.docx',
            'name': 'report.docx',
            'mimeType': 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
            'sizeBytes': 4096,
          },
        ],
        'text': 'Gửi báo cáo',
        'subject': 'Báo cáo tuần',
      });
      expect(payload, isNotNull);
      expect(payload!.files.length, 1);
      expect(payload.files.first.name, 'report.docx');
      expect(payload.files.first.isImage, isFalse);
      expect(payload.totalBytes, 4096);
      expect(payload.text, 'Gửi báo cáo');
      expect(payload.subject, 'Báo cáo tuần');
    });

    test('parses multiple images and computes total size', () {
      final payload = IncomingSharePayload.tryParse({
        'files': [
          {'path': '/tmp/a.jpg', 'name': 'a.jpg', 'mimeType': 'image/jpeg', 'sizeBytes': 1024},
          {'path': '/tmp/b.png', 'name': 'b.png', 'mimeType': 'image/png', 'sizeBytes': 2048},
        ],
        'text': '',
      });
      expect(payload, isNotNull);
      expect(payload!.files.length, 2);
      expect(payload.files.every((f) => f.isImage), isTrue);
      expect(payload.totalBytes, 3072);
    });

    test('returns null for empty payload', () {
      expect(IncomingSharePayload.tryParse({'files': [], 'text': '   '}), isNull);
      expect(IncomingSharePayload.tryParse(null), isNull);
    });
  });

  test('formatSharedFileSize formats B, KB, MB cleanly', () {
    expect(formatSharedFileSize(512), '512 B');
    expect(formatSharedFileSize(2048), '2,0 KB');
    expect(formatSharedFileSize(35 * 1024), '35 KB');
    expect(formatSharedFileSize(2 * 1024 * 1024), '2,0 MB');
  });
}
