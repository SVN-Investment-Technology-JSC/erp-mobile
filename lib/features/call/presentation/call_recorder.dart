import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/utils/app_toast.dart';
import '../domain/call_controller.dart';
import '../domain/call_recording_logic.dart';
import 'call_recording_native.dart';
import 'call_service.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';

/// Ghi âm cuộc gọi/cuộc họp, lưu về máy người ghi (không tải lên máy chủ, không báo cho người khác).
///
/// Một bộ ghi cho cả app (một người chỉ ở một cuộc gọi). Bấm Ghi âm → [start]; bấm Dừng ghi → [stop]; cuộc gọi kết thúc / mình
/// rời / mất kết nối hẳn / đăng xuất → tự dừng. Dừng xong hỏi "Lưu bản ghi âm vào đâu?" rồi mở hộp lưu tệp của hệ điều hành
/// (Android: "Lưu dưới dạng" SAF; iOS: bảng chia sẻ, chọn "Lưu vào Tệp"); huỷ thì hỏi "Bỏ bản ghi âm này?". Tệp tạm bị xoá sau
/// khi lưu hoặc bỏ. Ghi âm lỗi không bao giờ làm hỏng cuộc gọi: chỉ báo "Không ghi âm được: ...".
class CallRecorder extends ChangeNotifier {
  CallRecorder._();

  static final CallRecorder instance = CallRecorder._();

  static const String _dirName = 'ep_call_rec';

  CallRecordingState _state = CallRecordingState.idle;
  CallRecordingCapability? _capability;
  CallController? _watched;
  bool _watchingService = false;
  bool? _lastMic;
  String _title = '';
  bool _saving = false;

  CallRecordingState get state => _state;

  /// Ghi được gì trên máy này (`null` khi chưa hỏi nền tảng).
  CallRecordingCapability? get capability => _capability;

  /// Đang hỏi lưu bản ghi trước (chưa cho ghi bản mới để khỏi lẫn).
  bool get saving => _saving;

  /// Hỏi trước nền tảng ghi được gì (để nút ghi âm hiện đúng chú thích). Gọi nhiều lần không sao.
  Future<CallRecordingCapability> ensureCapability() async {
    final known = _capability;
    if (known != null) return known;
    final cap = await CallRecordingNative.capability();
    _capability = cap;
    notifyListeners();
    return cap;
  }

  void _apply(CallRecordingEvent event, {DateTime? at}) {
    final next = nextCallRecordingState(_state, event, at: at);
    if (next == _state) return;
    _state = next;
    notifyListeners();
  }

  /// Bắt đầu ghi cuộc gọi đang diễn ra của [c].
  Future<void> start(CallController c) async {
    if (_state.isActive || _saving) return;
    if (c.phase != CallPhase.inCall) return;
    _apply(CallRecordingEvent.start);
    try {
      final cap = await ensureCapability();
      if (cap == CallRecordingCapability.none) {
        throw StateError('máy này chưa hỗ trợ ghi âm cuộc gọi.');
      }
      final dir = Directory('${(await getTemporaryDirectory()).path}/$_dirName');
      await dir.create(recursive: true);
      await _cleanupStale(dir);
      final path = '${dir.path}/rec-${DateTime.now().millisecondsSinceEpoch}.m4a';
      _title = CallService.instance.titleFor(c);
      _lastMic = c.micOn;
      await CallRecordingNative.start(path: path, micOn: c.micOn);
      _apply(CallRecordingEvent.started, at: DateTime.now());
      _watch(c);
      // Cuộc gọi kết thúc đúng lúc đang mở bộ ghi.
      _check();
    } catch (error) {
      _apply(CallRecordingEvent.failed);
      _toast('Không ghi âm được: ${_describe(error)}', isError: true);
    }
  }

  /// Dừng ghi (bấm Dừng ghi hoặc cuộc gọi kết thúc) rồi hỏi nơi lưu.
  Future<void> stop() async {
    if (!_state.isRecording) return;
    final startedAt = _state.startedAt ?? DateTime.now();
    _apply(CallRecordingEvent.stop);
    _unwatch();
    CallRecordingFile? file;
    Object? failure;
    try {
      file = await CallRecordingNative.stop();
    } catch (error) {
      failure = error;
    }
    _apply(CallRecordingEvent.stopped);
    if (failure != null) {
      _toast('Không ghi âm được: ${_describe(failure)}', isError: true);
      return;
    }
    if (file == null || file.bytes <= 0) {
      if (file != null) await _delete(file.path);
      _toast('Bản ghi âm trống (chưa ghi được âm thanh nào).', isError: true);
      return;
    }
    await _promptSave(file, startedAt);
  }

  /* ------------------------------------------------------------ theo dõi cuộc gọi */

  void _watch(CallController c) {
    _unwatch();
    _watched = c;
    c.addListener(_check);
    if (!_watchingService) {
      _watchingService = true;
      CallService.instance.controller.addListener(_check);
    }
  }

  void _unwatch() {
    final c = _watched;
    _watched = null;
    if (c != null) {
      try {
        c.removeListener(_check);
      } catch (_) {}
    }
    if (_watchingService) {
      _watchingService = false;
      CallService.instance.controller.removeListener(_check);
    }
  }

  void _check() {
    if (!_state.isRecording) return;
    final c = _watched;
    final current = CallService.instance.controller.value;
    final alive = c != null && identical(current, c);
    if (callRecordingMustStop(hasController: alive, inCall: alive && c.phase == CallPhase.inCall)) {
      unawaited(stop());
      return;
    }
    final mic = c!.micOn;
    if (mic != _lastMic) {
      _lastMic = mic;
      unawaited(CallRecordingNative.setMic(mic));
    }
  }

  /* ------------------------------------------------------------ lưu / bỏ */

  Future<void> _promptSave(CallRecordingFile file, DateTime startedAt) async {
    _saving = true;
    notifyListeners();
    final name = callRecordingFileName(_title, startedAt);
    final info = '${formatRecordingClock(file.duration)} · ${formatRecordingBytes(file.bytes)}';
    try {
      await runCallRecordingSaveFlow(
        ask: () => _askWhere(name, info),
        save: () => _saveToDevice(file.path, name),
        confirmDiscard: _confirmDiscard,
        cleanup: () => _cleanup(file.path),
        onError: () => _toast('Không lưu được bản ghi âm. Hãy thử lại hoặc chọn nơi khác.', isError: true),
      ).then((outcome) {
        if (outcome == CallRecordingOutcome.saved) _toast('Đã lưu bản ghi âm.');
      });
    } catch (error) {
      debugPrint('[CallRecording] save flow: $error');
    } finally {
      _saving = false;
      notifyListeners();
    }
  }

  Future<BuildContext?> _context() async {
    // Đợi tối đa ~10 giây cho có giao diện (vd. app vừa quay lại từ nền).
    for (var i = 0; i < 20; i++) {
      final context = CallService.instance.navigatorKey?.currentState?.overlay?.context;
      if (context != null && context.mounted) return context;
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
    return null;
  }

  Future<CallRecordingSaveChoice> _askWhere(String name, String info) async {
    final context = await _context();
    if (context == null || !context.mounted) return CallRecordingSaveChoice.discard;
    final choice = await showDialog<CallRecordingSaveChoice>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text('Lưu bản ghi âm vào đâu?'),
        content: Text(
          'Bản ghi âm cuộc gọi ($info) chỉ nằm trên máy này, không tải lên máy chủ.\n\n'
          'Tên tệp: $name\n\n'
          '${Platform.isIOS ? 'Bấm "Chọn nơi lưu" rồi chọn "Lưu vào Tệp".' : 'Bấm "Chọn nơi lưu" để chọn thư mục và tên tệp.'}',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, CallRecordingSaveChoice.discard), child: const Text('Bỏ')),
          FilledButton(onPressed: () => Navigator.pop(ctx, CallRecordingSaveChoice.save), child: const Text('Chọn nơi lưu')),
        ],
      ),
    );
    return choice ?? CallRecordingSaveChoice.discard;
  }

  Future<bool> _confirmDiscard() async {
    final context = await _context();
    if (context == null || !context.mounted) return true;
    final discard = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text('Bỏ bản ghi âm này?'),
        content: const Text('Bản ghi âm chưa được lưu. Nếu bỏ, bản ghi sẽ bị xoá khỏi máy và không lấy lại được.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Bỏ', style: TextStyle(color: WebPalette.danger500)),
          ),
          FilledButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Lưu')),
        ],
      ),
    );
    return discard ?? false;
  }

  Future<CallRecordingSaveResult> _saveToDevice(String path, String name) async {
    try {
      if (Platform.isAndroid) {
        final result = await CallRecordingNative.saveAs(path: path, name: name);
        return result == 'saved' ? CallRecordingSaveResult.saved : CallRecordingSaveResult.cancelled;
      }
      // iOS: bảng chia sẻ của hệ thống ("Lưu vào Tệp"). Đổi tên tệp tạm thành tên mặc định để hộp lưu gợi ý đúng tên.
      final named = await _namedCopy(path, name);
      final context = await _context();
      Rect? origin;
      if (context != null && context.mounted) {
        final size = MediaQuery.sizeOf(context);
        origin = Rect.fromCenter(center: Offset(size.width / 2, size.height / 2), width: 1, height: 1);
      }
      final result = await SharePlus.instance.share(ShareParams(
        files: [XFile(named, mimeType: 'audio/mp4', name: name)],
        sharePositionOrigin: origin,
      ));
      return result.status == ShareResultStatus.success
          ? CallRecordingSaveResult.saved
          : CallRecordingSaveResult.cancelled;
    } catch (error) {
      debugPrint('[CallRecording] save: $error');
      return CallRecordingSaveResult.failed;
    }
  }

  /// Bản sao tên đẹp trong thư mục tạm riêng (iOS lấy tên tệp làm tên gợi ý khi lưu).
  Future<String> _namedCopy(String path, String name) async {
    final dir = Directory('${File(path).parent.path}/out');
    await dir.create(recursive: true);
    final target = File('${dir.path}/$name');
    if (await target.exists()) return target.path;
    try {
      await File(path).rename(target.path);
      return target.path;
    } catch (_) {
      return (await File(path).copy(target.path)).path;
    }
  }

  Future<void> _cleanup(String path) async {
    final file = File(path);
    await _delete(path);
    final out = Directory('${file.parent.path}/out');
    try {
      if (await out.exists()) await out.delete(recursive: true);
    } catch (_) {}
  }

  Future<void> _delete(String path) async {
    try {
      final f = File(path);
      if (await f.exists()) await f.delete();
    } catch (_) {}
  }

  /// Bản ghi tạm sót lại (app bị tắt giữa chừng) quá 1 ngày: xoá.
  Future<void> _cleanupStale(Directory dir) async {
    try {
      final now = DateTime.now();
      await for (final entity in dir.list()) {
        final stat = await entity.stat();
        if (now.difference(stat.modified) > const Duration(days: 1)) {
          await entity.delete(recursive: true);
        }
      }
    } catch (_) {}
  }

  /* ------------------------------------------------------------ tiện ích */

  String _describe(Object error) {
    final text = (error is StateError
            ? error.message
            : error is PlatformException
                ? (error.message ?? error.code)
                : error.toString())
        .trim();
    return text.isEmpty ? 'lỗi không rõ.' : text;
  }

  void _toast(String message, {bool isError = false}) {
    final context = CallService.instance.navigatorKey?.currentState?.overlay?.context;
    if (context == null || !context.mounted) return;
    AppToast.show(context, message, isError: isError, duration: const Duration(seconds: 4));
  }
}
