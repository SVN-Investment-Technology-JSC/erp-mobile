import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/core/network/paced_upload.dart';

void main() {
  group('paceUpload: ưu tiên cuộc gọi khi tải tệp lên', () {
    test('không có cuộc gọi: chia khúc, không chờ, đủ dữ liệu', () async {
      final waits = <Duration>[];
      final out = await paceUpload(
        Stream.value(List<int>.filled(100 * 1024, 1)),
        limited: () => false,
        sleep: (d) async => waits.add(d),
      ).toList();
      expect(out.length, 4, reason: '100 KB / khúc 32 KB');
      expect(out.fold<int>(0, (s, c) => s + c.length), 100 * 1024);
      expect(waits, isEmpty);
    });

    test('đang gọi: mỗi khúc chờ đúng tỉ lệ tốc độ giới hạn; cuộc gọi bắt đầu giữa chừng thì chậm lại từ khúc kế', () async {
      final waits = <Duration>[];
      var chunks = 0;
      await paceUpload(
        Stream.value(List<int>.filled(4 * kUploadChunkBytes, 0)),
        limited: () => ++chunks > 2,
        bytesPerSecond: kUploadChunkBytes,
        sleep: (d) async => waits.add(d),
      ).toList();
      expect(waits, [const Duration(seconds: 1), const Duration(seconds: 1)]);
    });

    test('hạn gửi tính theo dung lượng (tệp lớn lúc gọi không bị cắt sau 2 phút)', () {
      expect(uploadSendTimeout(1024), const Duration(minutes: 2));
      expect(uploadSendTimeout(100 * 1024 * 1024) > const Duration(minutes: 10), isTrue);
    });
  });
}
