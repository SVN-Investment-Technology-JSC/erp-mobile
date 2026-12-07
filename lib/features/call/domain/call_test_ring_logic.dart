/// Logic thuần của nút "Thử cuộc gọi đến": máy chủ hẹn gửi một push cuộc gọi thử tới chính người dùng sau [kCallTestRingDelay];
/// người dùng vuốt tắt app trong lúc chờ để kiểm nghiệm cuộc gọi có đổ chuông khi app đã tắt không.
library;

const Duration kCallTestRingDelay = Duration(seconds: 10);

enum CallTestRingResult {
  /// Máy chủ đã hẹn gửi.
  scheduled,

  /// Máy chủ chưa có API này (bản cũ).
  unsupported,

  /// Thử quá dày (máy chủ giới hạn tần suất).
  tooSoon,

  /// Lỗi khác (mạng, phiên hết hạn, máy chủ lỗi).
  failed,
}

/// Mã HTTP trả về của `POST /api/realtime/v1/calls/test-ring` → kết quả; `null` = không tới được máy chủ.
CallTestRingResult classifyCallTestRingStatus(int? status) {
  if (status == null) return CallTestRingResult.failed;
  if (status >= 200 && status < 300) return CallTestRingResult.scheduled;
  if (status == 404 || status == 405 || status == 501) return CallTestRingResult.unsupported;
  if (status == 429) return CallTestRingResult.tooSoon;
  return CallTestRingResult.failed;
}

String callTestRingMessageKey(CallTestRingResult result) => switch (result) {
      CallTestRingResult.scheduled => 'call.guide.test_scheduled',
      CallTestRingResult.unsupported => 'call.guide.test_unsupported',
      CallTestRingResult.tooSoon => 'call.guide.test_wait',
      CallTestRingResult.failed => 'call.guide.test_failed',
    };
