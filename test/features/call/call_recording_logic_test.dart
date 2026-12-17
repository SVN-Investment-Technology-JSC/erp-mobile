import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/call/domain/call_recording_logic.dart';

void main() {
  group('máy trạng thái ghi', () {
    final at = DateTime(2026, 12, 7, 9, 30);

    test('idle → starting → recording → stopping → idle', () {
      var s = CallRecordingState.idle;
      s = nextCallRecordingState(s, CallRecordingEvent.start);
      expect(s.status, CallRecordingStatus.starting);
      expect(s.isActive, isTrue);
      expect(s.isRecording, isFalse);
      s = nextCallRecordingState(s, CallRecordingEvent.started, at: at);
      expect(s.status, CallRecordingStatus.recording);
      expect(s.startedAt, at);
      s = nextCallRecordingState(s, CallRecordingEvent.stop);
      expect(s.status, CallRecordingStatus.stopping);
      expect(s.startedAt, at);
      s = nextCallRecordingState(s, CallRecordingEvent.stopped);
      expect(s, CallRecordingState.idle);
    });

    test('sự kiện sai thứ tự giữ nguyên trạng thái', () {
      expect(nextCallRecordingState(CallRecordingState.idle, CallRecordingEvent.stop), CallRecordingState.idle);
      expect(nextCallRecordingState(CallRecordingState.idle, CallRecordingEvent.started, at: at), CallRecordingState.idle);
      expect(nextCallRecordingState(CallRecordingState.idle, CallRecordingEvent.stopped), CallRecordingState.idle);
      final recording = CallRecordingState(CallRecordingStatus.recording, startedAt: at);
      // Bấm Ghi âm lần hai khi đang ghi.
      expect(nextCallRecordingState(recording, CallRecordingEvent.start), recording);
      const starting = CallRecordingState(CallRecordingStatus.starting);
      // Cuộc gọi kết thúc đúng lúc đang mở bộ ghi: chưa dừng được, đợi `started` rồi mới dừng.
      expect(nextCallRecordingState(starting, CallRecordingEvent.stop), starting);
      final stopping = CallRecordingState(CallRecordingStatus.stopping, startedAt: at);
      expect(nextCallRecordingState(stopping, CallRecordingEvent.stop), stopping);
      expect(nextCallRecordingState(stopping, CallRecordingEvent.start), stopping);
    });

    test('failed từ bất kỳ đâu về idle', () {
      for (final status in CallRecordingStatus.values) {
        expect(nextCallRecordingState(CallRecordingState(status, startedAt: at), CallRecordingEvent.failed), CallRecordingState.idle);
      }
    });

    test('thời lượng đã ghi', () {
      final s = CallRecordingState(CallRecordingStatus.recording, startedAt: at);
      expect(s.elapsed(at.add(const Duration(seconds: 75))), const Duration(seconds: 75));
      expect(s.elapsed(at.subtract(const Duration(seconds: 5))), Duration.zero);
      expect(CallRecordingState.idle.elapsed(at), Duration.zero);
    });

    test('khi nào phải tự dừng', () {
      expect(callRecordingMustStop(hasController: true, inCall: true), isFalse);
      expect(callRecordingMustStop(hasController: true, inCall: false), isTrue);
      expect(callRecordingMustStop(hasController: false, inCall: false), isTrue);
    });
  });

  group('đồng hồ', () {
    test('mm:ss và h:mm:ss', () {
      expect(formatRecordingClock(Duration.zero), '00:00');
      expect(formatRecordingClock(const Duration(seconds: 9)), '00:09');
      expect(formatRecordingClock(const Duration(minutes: 12, seconds: 5)), '12:05');
      expect(formatRecordingClock(const Duration(hours: 1, minutes: 2, seconds: 3)), '1:02:03');
      expect(formatRecordingClock(const Duration(seconds: -3)), '00:00');
    });
  });

  group('tên tệp', () {
    final at = DateTime(2026, 12, 7, 9, 5);

    test('bỏ dấu tiếng Việt, nối bằng gạch ngang', () {
      expect(recordingSlug('Nguyễn Văn Đức'), 'nguyen-van-duc');
      expect(recordingSlug('  Họp giao ban — Tuần 49!  '), 'hop-giao-ban-tuan-49');
      expect(recordingSlug('ỨNG DỤNG Ưu Tiên'), 'ung-dung-uu-tien');
      expect(recordingSlug('***'), '');
      // Dấu rời (NFD).
      expect(recordingSlug('Hà Nội'), 'ha-noi');
    });

    test('cắt tối đa 60 ký tự, không để gạch cuối', () {
      final slug = recordingSlug('${'a' * 59} bcd');
      expect(slug.length, lessThanOrEqualTo(60));
      expect(slug.endsWith('-'), isFalse);
      expect(slug, 'a' * 59);
    });

    test('tên mặc định theo hợp đồng', () {
      expect(callRecordingFileName('Trần Thị Bích', at), 'ghi-am-tran-thi-bich-20261207-0905.m4a');
      expect(callRecordingFileName('', at), 'ghi-am-cuoc-goi-20261207-0905.m4a');
      expect(callRecordingFileName('Họp', at, extension: '.WEBM'), 'ghi-am-hop-20261207-0905.webm');
      expect(callRecordingFileName('Họp', at, extension: '..'), 'ghi-am-hop-20261207-0905.m4a');
      expect(recordingStamp(DateTime(2027, 1, 2, 23, 59)), '20270102-2359');
    });

    test('dung lượng dễ đọc', () {
      expect(formatRecordingBytes(10), '1 KB');
      expect(formatRecordingBytes(512 * 1024), '512 KB');
      expect(formatRecordingBytes(3 * 1024 * 1024 + 400 * 1024), '3,4 MB');
    });
  });

  group('luồng lưu / bỏ', () {
    late List<String> log;
    late int cleanups;

    Future<CallRecordingOutcome> run({
      required List<CallRecordingSaveChoice> asks,
      required List<CallRecordingSaveResult> saves,
      required List<bool> discards,
      bool throwOnSave = false,
    }) {
      return runCallRecordingSaveFlow(
        ask: () async {
          log.add('ask');
          return asks.removeAt(0);
        },
        save: () async {
          log.add('save');
          if (throwOnSave) throw StateError('x');
          return saves.removeAt(0);
        },
        confirmDiscard: () async {
          log.add('confirm');
          return discards.removeAt(0);
        },
        cleanup: () async => cleanups++,
        onError: () => log.add('error'),
      );
    }

    setUp(() {
      log = [];
      cleanups = 0;
    });

    test('chọn nơi lưu, lưu xong là hết và xoá tệp tạm', () async {
      final r = await run(asks: [CallRecordingSaveChoice.save], saves: [CallRecordingSaveResult.saved], discards: []);
      expect(r, CallRecordingOutcome.saved);
      expect(log, ['ask', 'save']);
      expect(cleanups, 1);
    });

    test('huỷ hộp lưu thì hỏi "Bỏ bản ghi âm này?"; chọn Lưu thì mở lại hộp lưu', () async {
      final r = await run(
        asks: [CallRecordingSaveChoice.save],
        saves: [CallRecordingSaveResult.cancelled, CallRecordingSaveResult.saved],
        discards: [false],
      );
      expect(r, CallRecordingOutcome.saved);
      expect(log, ['ask', 'save', 'confirm', 'save']);
      expect(cleanups, 1);
    });

    test('huỷ rồi chọn Bỏ: bỏ bản ghi', () async {
      final r = await run(asks: [CallRecordingSaveChoice.save], saves: [CallRecordingSaveResult.cancelled], discards: [true]);
      expect(r, CallRecordingOutcome.discarded);
      expect(log, ['ask', 'save', 'confirm']);
      expect(cleanups, 1);
    });

    test('bấm Bỏ ở hộp đầu vẫn hỏi lại cho chắc', () async {
      final r = await run(asks: [CallRecordingSaveChoice.discard], saves: [CallRecordingSaveResult.saved], discards: [false]);
      expect(r, CallRecordingOutcome.saved);
      expect(log, ['ask', 'confirm', 'save']);
    });

    test('lưu lỗi: báo lỗi rồi hỏi lại nơi lưu', () async {
      final r = await run(
        asks: [CallRecordingSaveChoice.save, CallRecordingSaveChoice.save],
        saves: [CallRecordingSaveResult.failed, CallRecordingSaveResult.saved],
        discards: [],
      );
      expect(r, CallRecordingOutcome.saved);
      expect(log, ['ask', 'save', 'error', 'ask', 'save']);
    });

    test('một bước ném lỗi vẫn xoá tệp tạm', () async {
      await expectLater(
        run(asks: [CallRecordingSaveChoice.save], saves: [], discards: [], throwOnSave: true),
        throwsStateError,
      );
      expect(cleanups, 1);
    });
  });
}
