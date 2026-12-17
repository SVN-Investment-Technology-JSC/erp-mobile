/// Ghi âm cuộc gọi/cuộc họp trên máy người dùng: phần logic thuần (không đụng nền tảng) để thử nghiệm được. Bản ghi chỉ nằm
/// trong bộ nhớ máy người ghi cho tới khi người đó lưu về máy; không tải lên máy chủ. Chỉ người ghi thấy mình đang ghi; người
/// khác trong phòng không được báo (không gửi tín hiệu nào). Cùng hợp đồng với web (`call-recording.ts`, docs/internal-calls.md
/// mục "Ghi âm cuộc gọi").
library;

/* ------------------------------------------------------------ trạng thái ghi */

enum CallRecordingStatus { idle, starting, recording, stopping }

/// Sự kiện của máy trạng thái ghi.
enum CallRecordingEvent { start, started, failed, stop, stopped }

class CallRecordingState {
  const CallRecordingState(this.status, {this.startedAt});

  static const CallRecordingState idle = CallRecordingState(CallRecordingStatus.idle);

  final CallRecordingStatus status;

  /// Lúc bắt đầu ghi, có khi `recording` / `stopping`.
  final DateTime? startedAt;

  bool get isActive => status != CallRecordingStatus.idle;
  bool get isRecording => status == CallRecordingStatus.recording;

  /// Thời lượng đã ghi tới [now] (0 khi chưa ghi).
  Duration elapsed(DateTime now) {
    final at = startedAt;
    if (at == null) return Duration.zero;
    final d = now.difference(at);
    return d.isNegative ? Duration.zero : d;
  }

  @override
  bool operator ==(Object other) => other is CallRecordingState && other.status == status && other.startedAt == startedAt;

  @override
  int get hashCode => Object.hash(status, startedAt);

  @override
  String toString() => 'CallRecordingState($status, $startedAt)';
}

/// Máy trạng thái ghi: `idle → starting → recording → stopping → idle`. Sự kiện không hợp lệ với trạng thái hiện tại thì giữ
/// nguyên (bấm hai lần, cuộc gọi kết thúc đúng lúc đang dừng...). `failed` từ bất kỳ đâu về `idle`. [at] là lúc bắt đầu ghi
/// (chỉ dùng cho `started`).
CallRecordingState nextCallRecordingState(CallRecordingState state, CallRecordingEvent event, {DateTime? at}) {
  switch (event) {
    case CallRecordingEvent.start:
      return state.status == CallRecordingStatus.idle ? const CallRecordingState(CallRecordingStatus.starting) : state;
    case CallRecordingEvent.started:
      return state.status == CallRecordingStatus.starting
          ? CallRecordingState(CallRecordingStatus.recording, startedAt: at ?? DateTime.now())
          : state;
    case CallRecordingEvent.failed:
      return CallRecordingState.idle;
    case CallRecordingEvent.stop:
      return state.status == CallRecordingStatus.recording
          ? CallRecordingState(CallRecordingStatus.stopping, startedAt: state.startedAt)
          : state;
    case CallRecordingEvent.stopped:
      return state.status == CallRecordingStatus.stopping ? CallRecordingState.idle : state;
  }
}

/// Cuộc gọi đã kết thúc / mình rời / mất kết nối hẳn: phải dừng ghi. [inCall] = cuộc gọi đang ở giai đoạn trong phòng (hoặc
/// đang vào); [hasController] = còn phiên đăng nhập.
bool callRecordingMustStop({required bool hasController, required bool inCall}) => !hasController || !inCall;

/// Đồng hồ `mm:ss` (quá 1 giờ thì `h:mm:ss`).
String formatRecordingClock(Duration d) {
  final total = d.isNegative ? 0 : d.inSeconds;
  final h = total ~/ 3600;
  final m = (total % 3600) ~/ 60;
  final s = total % 60;
  String two(int v) => v.toString().padLeft(2, '0');
  return h > 0 ? '$h:${two(m)}:${two(s)}' : '${two(m)}:${two(s)}';
}

/* ------------------------------------------------------------ tên tệp */

const int _maxSlug = 60;

const Map<String, String> _vnMap = {
  'à': 'a', 'á': 'a', 'ả': 'a', 'ã': 'a', 'ạ': 'a', 'ă': 'a', 'ằ': 'a', 'ắ': 'a', 'ẳ': 'a', 'ẵ': 'a', 'ặ': 'a', //
  'â': 'a', 'ầ': 'a', 'ấ': 'a', 'ẩ': 'a', 'ẫ': 'a', 'ậ': 'a', 'è': 'e', 'é': 'e', 'ẻ': 'e', 'ẽ': 'e', 'ẹ': 'e', //
  'ê': 'e', 'ề': 'e', 'ế': 'e', 'ể': 'e', 'ễ': 'e', 'ệ': 'e', 'ì': 'i', 'í': 'i', 'ỉ': 'i', 'ĩ': 'i', 'ị': 'i', //
  'ò': 'o', 'ó': 'o', 'ỏ': 'o', 'õ': 'o', 'ọ': 'o', 'ô': 'o', 'ồ': 'o', 'ố': 'o', 'ổ': 'o', 'ỗ': 'o', 'ộ': 'o', //
  'ơ': 'o', 'ờ': 'o', 'ớ': 'o', 'ở': 'o', 'ỡ': 'o', 'ợ': 'o', 'ù': 'u', 'ú': 'u', 'ủ': 'u', 'ũ': 'u', 'ụ': 'u', //
  'ư': 'u', 'ừ': 'u', 'ứ': 'u', 'ử': 'u', 'ữ': 'u', 'ự': 'u', 'ỳ': 'y', 'ý': 'y', 'ỷ': 'y', 'ỹ': 'y', 'ỵ': 'y', //
  'đ': 'd',
};

/// Bỏ dấu tiếng Việt, chữ thường, chỉ giữ chữ/số, nối bằng `-` (tên tệp đi được trên mọi hệ điều hành). Giống `slugForFile`
/// của web.
String recordingSlug(String text) {
  final lower = text.toLowerCase();
  final buf = StringBuffer();
  for (final rune in lower.runes) {
    final ch = String.fromCharCode(rune);
    buf.write(_vnMap[ch] ?? ch);
  }
  final plain = buf
      .toString()
      // Dấu thanh rời (dạng NFD) còn sót.
      .replaceAll(RegExp('[̀-ͯ]'), '')
      .replaceAll(RegExp('[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');
  final cut = plain.length > _maxSlug ? plain.substring(0, _maxSlug) : plain;
  return cut.replaceAll(RegExp(r'-+$'), '');
}

/// `yyyyMMdd-HHmm` theo giờ máy người dùng.
String recordingStamp(DateTime at) {
  String two(int v) => v.toString().padLeft(2, '0');
  return '${at.year.toString().padLeft(4, '0')}${two(at.month)}${two(at.day)}-${two(at.hour)}${two(at.minute)}';
}

/// Tên mặc định của bản ghi: `ghi-am-<tên cuộc gọi hoặc người kia>-<yyyyMMdd-HHmm>.<đuôi>`.
String callRecordingFileName(String title, DateTime at, {String extension = 'm4a'}) {
  final slug = recordingSlug(title);
  var ext = extension.replaceAll(RegExp(r'^\.+'), '').replaceAll(RegExp('[^a-zA-Z0-9]'), '').toLowerCase();
  if (ext.isEmpty) ext = 'm4a';
  return 'ghi-am-${slug.isEmpty ? 'cuoc-goi' : slug}-${recordingStamp(at)}.$ext';
}

/// Dung lượng dễ đọc cho hộp lưu (`512 KB`, `3,4 MB`).
String formatRecordingBytes(int bytes) {
  if (bytes < 1024 * 1024) {
    final kb = (bytes / 1024).round();
    return '${kb < 1 ? 1 : kb} KB';
  }
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1).replaceAll('.', ',')} MB';
}

/* ------------------------------------------------------------ lưu / bỏ */

/// Kết quả một lần mở hộp lưu của hệ điều hành.
enum CallRecordingSaveResult { saved, cancelled, failed }

/// Người dùng chọn gì ở hộp "Lưu bản ghi âm vào đâu?": mở hộp lưu, hay bỏ.
enum CallRecordingSaveChoice { save, discard }

/// Kết cục của cả luồng lưu.
enum CallRecordingOutcome { saved, discarded }

/// Luồng hỏi lưu sau khi dừng ghi (thuần, các bước giao diện/nền tảng được tiêm vào để thử nghiệm):
/// 1. [ask]: "Lưu bản ghi âm vào đâu?" (Chọn nơi lưu / Bỏ). Bấm Bỏ thì sang bước 3.
/// 2. [save]: hộp lưu tệp của hệ điều hành. Lưu xong là hết. Huỷ thì sang bước 3. Lỗi thì [onError] rồi hỏi lại bước 1.
/// 3. [confirmDiscard]: "Bỏ bản ghi âm này?" — `true` (Bỏ) là hết, `false` (Lưu) quay lại bước 2.
/// Luôn gọi [cleanup] (xoá tệp tạm) khi xong, kể cả khi một bước ném lỗi.
Future<CallRecordingOutcome> runCallRecordingSaveFlow({
  required Future<CallRecordingSaveChoice> Function() ask,
  required Future<CallRecordingSaveResult> Function() save,
  required Future<bool> Function() confirmDiscard,
  required Future<void> Function() cleanup,
  void Function()? onError,
  int maxRounds = 20,
}) async {
  try {
    var choice = await ask();
    for (var round = 0; round < maxRounds; round++) {
      if (choice == CallRecordingSaveChoice.save) {
        final result = await save();
        if (result == CallRecordingSaveResult.saved) return CallRecordingOutcome.saved;
        if (result == CallRecordingSaveResult.failed) {
          onError?.call();
          choice = await ask();
          continue;
        }
      }
      // Huỷ hộp lưu hoặc bấm Bỏ: hỏi lại để không mất nhầm.
      if (await confirmDiscard()) return CallRecordingOutcome.discarded;
      choice = CallRecordingSaveChoice.save;
    }
    return CallRecordingOutcome.discarded;
  } finally {
    await cleanup();
  }
}
