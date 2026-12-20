import 'dart:async';
import 'dart:math' as math;

/// Tốc độ tải lên tối đa khi máy đang có cuộc gọi: 160 KB/s (~1,3 Mbit/s). Thoại cần ~50 kbit/s, video ~0,5–1,5 Mbit/s; giữ
/// phần còn lại của đường truyền lên cho cuộc gọi để tiếng/hình không giật khi đang gửi video lớn (như Zalo).
const int kCallUploadBytesPerSecond = 160 * 1024;

/// Kích thước mỗi khúc gửi đi; khúc nhỏ để chuyển ngay sang chế độ chậm khi cuộc gọi bắt đầu giữa chừng.
const int kUploadChunkBytes = 32 * 1024;

/// Bọc luồng tải lên: chia khúc [chunkBytes]; khi [limited] trả `true` (đang có cuộc gọi) thì sau mỗi khúc chờ đủ để không vượt
/// [bytesPerSecond]. Hết cuộc gọi là chạy hết tốc độ ngay ở khúc kế tiếp. [sleep] để test thay đồng hồ.
Stream<List<int>> paceUpload(
  Stream<List<int>> source, {
  required bool Function() limited,
  int bytesPerSecond = kCallUploadBytesPerSecond,
  int chunkBytes = kUploadChunkBytes,
  Future<void> Function(Duration)? sleep,
}) async* {
  final wait = sleep ?? (Duration d) => Future<void>.delayed(d);
  await for (final block in source) {
    for (var start = 0; start < block.length; start += chunkBytes) {
      final end = math.min(start + chunkBytes, block.length);
      final chunk = (start == 0 && end == block.length) ? block : block.sublist(start, end);
      yield chunk;
      if (limited() && bytesPerSecond > 0) {
        await wait(Duration(microseconds: (chunk.length * 1000000 / bytesPerSecond).round()));
      }
    }
  }
}

/// Thời gian chờ gửi đủ một tệp [sizeBytes]: tính theo tốc độ chậm nhất (khi có cuộc gọi) cộng 1 phút, tối thiểu 2 phút.
Duration uploadSendTimeout(int sizeBytes) {
  final seconds = 60 + (sizeBytes / (kCallUploadBytesPerSecond * 0.8)).ceil();
  return Duration(seconds: math.max(120, seconds));
}
