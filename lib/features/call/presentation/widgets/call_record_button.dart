import 'dart:async';

import 'package:flutter/material.dart';

import '../../domain/call_controller.dart';
import '../../domain/call_recording_logic.dart';
import '../call_recorder.dart';
import '../call_recording_native.dart';
import '../../../../core/lifecycle/polling_controller.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';

const Color _recRed = WebPalette.danger400Xef4444;

/// Nút Ghi âm / Dừng ghi trên thanh điều khiển cuộc gọi/họp. Đang ghi: nút đỏ hình vuông (dừng) + đồng hồ `mm:ss` đỏ nhấp
/// nháy. Chỉ người ghi thấy; người khác trong phòng không được báo.
class CallRecordButton extends StatefulWidget {
  const CallRecordButton({super.key, required this.controller});

  final CallController controller;

  @override
  State<CallRecordButton> createState() => _CallRecordButtonState();
}

class _CallRecordButtonState extends State<CallRecordButton> {
  final CallRecorder _recorder = CallRecorder.instance;

  @override
  void initState() {
    super.initState();
    unawaited(_recorder.ensureCapability());
  }

  Future<void> _onTap() async {
    final state = _recorder.state;
    if (state.isRecording) {
      await _recorder.stop();
      return;
    }
    if (state.isActive || _recorder.saving) return;
    final cap = await _recorder.ensureCapability();
    if (!mounted) return;
    if (cap == CallRecordingCapability.micOnly) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Chỉ ghi được giọng của bạn'),
          content: const Text(
            'Trên máy này ứng dụng chỉ ghi được tiếng từ micro của bạn, chưa ghi được tiếng của người khác. Vẫn ghi?',
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Huỷ')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Vẫn ghi')),
          ],
        ),
      );
      if (ok != true) return;
    }
    await _recorder.start(widget.controller);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _recorder,
      builder: (context, _) {
        final state = _recorder.state;
        final cap = _recorder.capability;
        final recording = state.isRecording;
        final busy = (state.isActive && !recording) || _recorder.saving;
        final unsupported = cap == CallRecordingCapability.none;
        final label = recording
            ? 'Dừng ghi âm'
            : _recorder.saving
                ? 'Đang chờ lưu bản ghi âm trước'
                : unsupported
                    ? 'Máy này chưa hỗ trợ ghi âm cuộc gọi'
                    : cap == CallRecordingCapability.micOnly
                        ? 'Ghi âm (chỉ ghi được giọng của bạn), lưu về máy này'
                        : 'Ghi âm cuộc gọi (cả bạn và mọi người), lưu về máy này';
        final button = Opacity(
          opacity: busy || unsupported ? 0.45 : 1,
          child: Material(
            color: recording ? _recRed : WebPalette.neutral700,
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: busy || unsupported ? null : () => unawaited(_onTap()),
              child: SizedBox(
                width: 54,
                height: 54,
                child: Center(
                  child: recording
                      ? Container(
                          width: 18,
                          height: 18,
                          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(3)),
                        )
                      : Container(
                          width: 20,
                          height: 20,
                          decoration: BoxDecoration(
                            color: _recRed,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 2.5),
                          ),
                        ),
                ),
              ),
            ),
          ),
        );
        return Tooltip(
          message: label,
          child: Semantics(
            button: true,
            label: label,
            child: recording
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      button,
                      const SizedBox(width: 6),
                      CallRecordingClock(startedAt: state.startedAt),
                    ],
                  )
                : button,
          ),
        );
      },
    );
  }
}

/// Đồng hồ thời lượng ghi `mm:ss` màu đỏ, chấm đỏ nhấp nháy.
class CallRecordingClock extends StatefulWidget {
  const CallRecordingClock({super.key, required this.startedAt, this.compact = false});

  final DateTime? startedAt;
  final bool compact;

  @override
  State<CallRecordingClock> createState() => _CallRecordingClockState();
}

class _CallRecordingClockState extends State<CallRecordingClock> {
  late final PollingController _tick;
  bool _on = true;

  @override
  void initState() {
    super.initState();
    _tick = PollingController(
      name: 'call_record_clock',
      interval: const Duration(milliseconds: 500),
      onTick: () {
        if (mounted) setState(() => _on = !_on);
      },
    )..start();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    syncPollingVisibility(_tick, context);
  }

  @override
  void dispose() {
    _tick.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final at = widget.startedAt;
    final elapsed = at == null ? Duration.zero : DateTime.now().difference(at);
    final text = formatRecordingClock(elapsed);
    return Container(
      padding: EdgeInsets.symmetric(horizontal: widget.compact ? 6 : 8, vertical: widget.compact ? 2 : 4),
      decoration: BoxDecoration(
        color: WebPalette.danger400Xef4444A33,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: _recRed),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedOpacity(
            opacity: _on ? 1 : 0.2,
            duration: const Duration(milliseconds: 250),
            child: Container(
              width: 8,
              height: 8,
              decoration: const BoxDecoration(color: _recRed, shape: BoxShape.circle),
            ),
          ),
          const SizedBox(width: 5),
          Text(
            text,
            style: TextStyle(
              color: WebPalette.danger200Xfca5a5,
              fontSize: widget.compact ? 11.5 : 13,
              fontWeight: FontWeight.w700,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

/// Dấu "đang ghi" nhỏ cho thanh cuộc gọi thu nhỏ (chỉ hiện khi đang ghi).
class CallRecordingBadge extends StatelessWidget {
  const CallRecordingBadge({super.key});

  @override
  Widget build(BuildContext context) {
    final recorder = CallRecorder.instance;
    return ListenableBuilder(
      listenable: recorder,
      builder: (context, _) {
        final state = recorder.state;
        if (!state.isRecording) return const SizedBox.shrink();
        return Semantics(
          label: 'Đang ghi âm',
          child: Padding(
            padding: const EdgeInsets.only(left: 4),
            child: CallRecordingClock(startedAt: state.startedAt, compact: true),
          ),
        );
      },
    );
  }
}
