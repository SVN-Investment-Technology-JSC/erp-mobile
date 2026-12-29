import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:livekit_client/livekit_client.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../../connect/call/connect_add_people_sheet.dart';
import '../../../connect/call/connect_customer_call_view.dart';
import '../../../connect/call/connect_meeting_room_view.dart';
import '../../../../shared/widgets/user_avatar.dart';
import '../../domain/call_audio_logic.dart';
import '../../domain/call_connect_logic.dart';
import '../../domain/call_controller.dart';
import '../../domain/call_models.dart';
import '../../domain/call_room.dart';
import '../../domain/call_video_layout.dart';
import '../../domain/meeting_logic.dart';
import '../call_headset_watcher.dart';
import '../call_service.dart';
import '../call_status_text.dart';
import '../widgets/call_audio_route_sheet.dart';
import '../widgets/call_chat_sheet.dart';
import '../widgets/call_people_sheets.dart';
import '../widgets/call_pair_view.dart';
import '../widgets/call_record_button.dart';
import '../widgets/call_tile.dart';
import '../widgets/meeting_share.dart';
import '../../../../core/lifecycle/polling_controller.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

const Color _bg = WebPalette.info950X0b1220;

/// Màn cuộc gọi (một route duy nhất, đổi nội dung theo giai đoạn): xem trước → đang vào → trong cuộc gọi → đã kết thúc.
/// Bấm Quay lại khi đang gọi thì hỏi: thu nhỏ (thanh nổi, vẫn gọi tiếp) hay rời cuộc gọi.
class CallScreen extends StatefulWidget {
  const CallScreen({super.key});

  static const String routeName = '/ep-call';

  @override
  State<CallScreen> createState() => _CallScreenState();
}

class _CallScreenState extends State<CallScreen> {
  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<CallController?>(
      valueListenable: CallService.instance.controller,
      builder: (context, controller, _) {
        if (controller == null) return const Scaffold(backgroundColor: _bg);
        return ListenableBuilder(
          listenable: controller,
          builder: (context, _) => PopScope(
            canPop: controller.phase == CallPhase.ended || controller.phase == CallPhase.idle,
            onPopInvokedWithResult: (didPop, _) {
              if (!didPop) unawaited(_onBack(controller));
            },
            child: Scaffold(
              backgroundColor: _bg,
              body: Stack(
                children: [
                  Positioned.fill(child: _body(controller)),
                  if (controller.error != null) _ErrorBanner(text: controller.error!, onClose: controller.dismissError),
                  if (controller.error == null && controller.notice != null) _ErrorBanner(text: controller.notice!, info: true),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _body(CallController c) {
    // KHÁCH ERP Connect: màn cuộc gọi theo mẫu màn 13 (khách chỉ có cuộc gọi với doanh nghiệp) và phòng họp theo mẫu màn 14.
    final customer = CallService.instance.isCustomer;
    if (customer && (c.phase == CallPhase.joining || c.phase == CallPhase.inCall)) {
      // Màu ERP của doanh nghiệp của cuộc gọi (nút đang bật, ô ảnh, thanh phòng họp).
      return connectCustomerCallBrand(c.call, c.isMeeting ? ConnectMeetingRoomView(controller: c) : ConnectCustomerCallView(controller: c));
    }
    switch (c.phase) {
      case CallPhase.preview:
        return _PreviewView(key: ValueKey(c.preview), controller: c);
      case CallPhase.joining:
        return _JoiningView(controller: c);
      case CallPhase.inCall:
        return _InCallView(controller: c, onBack: () => _onBack(c));
      case CallPhase.ended:
        return _EndedView(controller: c);
      case CallPhase.idle:
        return const SizedBox.shrink();
    }
  }

  Future<void> _onBack(CallController c) async {
    if (c.phase == CallPhase.preview) {
      c.cancelPreview();
      return;
    }
    if (c.phase != CallPhase.inCall && c.phase != CallPhase.joining) {
      if (mounted) Navigator.of(context).maybePop();
      return;
    }
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Bạn đang trong cuộc gọi'),
        content: const Text('Thu nhỏ để dùng tiếp ứng dụng, hay rời cuộc gọi?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, 'stay'), child: const Text('Ở lại')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'leave'),
            child: const Text('Rời cuộc gọi', style: TextStyle(color: WebPalette.danger500)),
          ),
          FilledButton(onPressed: () => Navigator.pop(ctx, 'minimize'), child: const Text('Thu nhỏ')),
        ],
      ),
    );
    if (choice == 'minimize') {
      CallService.instance.minimize();
    } else if (choice == 'leave') {
      await c.hangup();
    }
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.text, this.onClose, this.info = false});

  final String text;
  final VoidCallback? onClose;
  final bool info;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: 12,
      right: 12,
      top: MediaQuery.of(context).padding.top + 64,
      child: Material(
        color: info ? WebPalette.info800X1e3a8a : WebPalette.danger800X7f1d1d,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 8, 4, 8),
          child: Row(
            children: [
              Icon(info ? LucideIcons.info : LucideIcons.circleAlert, color: Colors.white, size: 20),
              const SizedBox(width: 10),
              Expanded(child: Text(text, style: const TextStyle(color: Colors.white, fontSize: 13))),
              if (onClose != null)
                IconButton(tooltip: 'Đóng thông báo', onPressed: onClose, icon: const Icon(LucideIcons.x, color: Colors.white, size: 18)),
            ],
          ),
        ),
      ),
    );
  }
}

/* ------------------------------------------------------------------ xem trước */

class _PreviewView extends StatefulWidget {
  const _PreviewView({super.key, required this.controller});

  final CallController controller;

  @override
  State<_PreviewView> createState() => _PreviewViewState();
}

class _PreviewViewState extends State<_PreviewView> {
  static const String _grantedKey = 'ep_call_media_permission_ok';

  LocalVideoTrack? _video;
  bool _explained = false;
  bool _checking = true;
  bool _starting = false;
  String? _problem;

  CallController get c => widget.controller;

  @override
  void initState() {
    super.initState();
    unawaited(_init());
  }

  Future<void> _init() async {
    var granted = false;
    try {
      granted = (await SharedPreferences.getInstance()).getBool(_grantedKey) ?? false;
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _explained = granted;
      _checking = false;
    });
    if (granted) await _startPreview();
  }

  @override
  void dispose() {
    unawaited(_stopPreview());
    super.dispose();
  }

  Future<void> _stopPreview() async {
    final video = _video;
    _video = null;
    if (video != null) {
      try {
        await video.stop();
        await video.dispose();
      } catch (_) {}
    }
  }

  /// Xin quyền (hệ điều hành hỏi lần đầu) bằng cách mở micro/camera để xem trước.
  Future<void> _startPreview() async {
    if (_starting) return;
    setState(() {
      _starting = true;
      _problem = null;
    });
    final prefs = c.prefs;
    var ok = true;
    try {
      if (prefs.micOn) {
        final audio = await LocalAudioTrack.create(const AudioCaptureOptions());
        await audio.stop();
        await audio.dispose();
      }
    } catch (error) {
      ok = false;
      _problem = describeCallMediaProblem(error, 'mic');
    }
    await _stopPreview();
    if (prefs.cameraOn) {
      try {
        final video = await LocalVideoTrack.createCameraTrack(CameraCaptureOptions(
          cameraPosition: prefs.frontCamera ? CameraPosition.front : CameraPosition.back,
          params: VideoParametersPresets.h540_169,
        ));
        await video.start();
        if (!mounted) {
          await video.stop();
          await video.dispose();
          return;
        }
        _video = video;
      } catch (error) {
        ok = false;
        _problem = describeCallMediaProblem(error, 'camera');
      }
    }
    if (ok) {
      try {
        await (await SharedPreferences.getInstance()).setBool(_grantedKey, true);
      } catch (_) {}
    }
    if (mounted) {
      setState(() {
        _starting = false;
        _explained = true;
      });
    }
  }

  Future<void> _update(CallPrefs next) async {
    final cameraChanged = next.cameraOn != c.prefs.cameraOn || next.frontCamera != c.prefs.frontCamera;
    final micChanged = next.micOn != c.prefs.micOn;
    c.updatePreviewPrefs(next);
    if (!_explained) return;
    if (cameraChanged || (micChanged && next.micOn)) {
      if (!next.cameraOn) await _stopPreview();
      await _startPreview();
    }
    if (mounted) setState(() {});
  }

  Future<void> _join(CallPrefs choice) async {
    await _stopPreview();
    await c.confirmPreview(choice);
  }

  @override
  Widget build(BuildContext context) {
    final intent = c.preview;
    if (intent == null) return const SizedBox.shrink();
    final prefs = c.prefs;
    final video = intent.media == CallMedia.video;
    final title = CallService.instance.titleFor(c);
    final heading = c.isMeeting
        ? 'meeting.preview.heading'.tr(args: {'title': title})
        : intent.isAccept
        ? 'Cuộc gọi ${intent.media.label} từ ${c.nameOf(intent.call!.initiatorId)}'
        : 'Gọi ${intent.media.label} tới $title';
    return SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 4, 16, 0),
            child: Row(
              children: [
                IconButton(
                  tooltip: intent.isAccept ? 'Từ chối cuộc gọi' : 'Huỷ',
                  onPressed: c.cancelPreview,
                  icon: const Icon(LucideIcons.x, color: Colors.white),
                ),
                Expanded(
                  child: Text(heading,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700)),
                ),
              ],
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: Container(
                  color: WebPalette.neutral800,
                  width: double.infinity,
                  child: _previewContent(prefs),
                ),
              ),
            ),
          ),
          if (_problem != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Text(_problem!, textAlign: TextAlign.center, style: const TextStyle(color: WebPalette.danger200Xfca5a5, fontSize: 13)),
            ),
          const SizedBox(height: 8),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 14,
            runSpacing: 10,
            children: [
              _ControlButton(
                slot: MobileIconSlots.callControlMic,
                icon: prefs.micOn ? LucideIcons.mic : LucideIcons.micOff,
                label: prefs.micOn ? 'Tắt micro' : 'Bật micro',
                active: prefs.micOn,
                onTap: () => _update(prefs.copyWith(micOn: !prefs.micOn)),
              ),
              _ControlButton(
                slot: MobileIconSlots.callControlCamera,
                icon: prefs.cameraOn ? LucideIcons.video : LucideIcons.videoOff,
                label: prefs.cameraOn ? 'Tắt camera' : 'Bật camera',
                active: prefs.cameraOn,
                onTap: () => _update(prefs.copyWith(cameraOn: !prefs.cameraOn)),
              ),
              _ControlButton(
                slot: MobileIconSlots.callControlSwitchCamera,
                icon: LucideIcons.switchCamera,
                label: prefs.frontCamera ? 'Đổi sang camera sau' : 'Đổi sang camera trước',
                active: true,
                onTap: prefs.cameraOn ? () => _update(prefs.copyWith(frontCamera: !prefs.frontCamera)) : null,
              ),
              _speakerButton(prefs, (route) => unawaited(_update(prefs.withAudioRoute(route)))),
            ],
          ),
          const SizedBox(height: 18),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: const BorderSide(color: WebPalette.neutral600),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    onPressed: c.cancelPreview,
                    child: Text(intent.isAccept ? 'Từ chối' : 'Huỷ'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: WebPalette.success500X10b981,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    onPressed: _starting ? null : () => _join(prefs),
                    icon: BrandSlotIcon.lucide(MobileIconSlots.callPrejoinJoin, video ? LucideIcons.video : LucideIcons.phone),
                    label: Text(intent.isAccept || intent.isMeeting ? 'Tham gia' : 'Gọi'),
                  ),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: _starting ? null : () => _join(prefs.copyWith(micOn: false, cameraOn: false)),
            child: const Text('Vào không dùng micro/camera', style: TextStyle(color: WebPalette.info300X93c5fd)),
          ),
          const SizedBox(height: 6),
        ],
      ),
    );
  }

  Widget _previewContent(CallPrefs prefs) {
    if (_checking) return const Center(child: CircularProgressIndicator(color: Colors.white));
    if (!_explained) {
      return SingleChildScrollView(
        padding: const EdgeInsets.all(22),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(LucideIcons.video, color: WebPalette.info300X93c5fd, size: 54),
            const SizedBox(height: 14),
            const Text(
              'Cho phép micro và camera',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: _starting ? null : _startPreview,
              icon: BrandSlotIcon.lucide(MobileIconSlots.callAllowMedia, LucideIcons.check),
              label: const Text('Cho phép micro/camera'),
            ),
          ],
        ),
      );
    }
    final video = _video;
    if (prefs.cameraOn && video != null) {
      return VideoTrackRenderer(
        video,
        fit: VideoViewFit.cover,
        mirrorMode: prefs.frontCamera ? VideoViewMirrorMode.mirror : VideoViewMirrorMode.off,
      );
    }
    if (_starting) return const Center(child: CircularProgressIndicator(color: Colors.white));
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          UserAvatar(userId: c.me, name: null, size: 88),
          const SizedBox(height: 12),
          Text(prefs.cameraOn ? 'Chưa mở được camera' : 'Camera đang tắt', style: const TextStyle(color: WebPalette.neutral300)),
        ],
      ),
    );
  }
}

/* ------------------------------------------------------------------ đang vào */

class _JoiningView extends StatelessWidget {
  const _JoiningView({required this.controller});

  final CallController controller;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(color: Colors.white),
            const SizedBox(height: 18),
            Text(
              controller.isConnectingRemote
                  ? (controller.remoteCaller.isNotEmpty ? controller.remoteCaller : 'Cuộc gọi đến')
                  : CallService.instance.titleFor(controller),
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            Text(
              controller.waitingForHost
                  ? 'Đang chờ nhân viên vào phòng…'
                  : controller.connectAttempt > 1
                  ? 'Mạng chậm, đang thử kết nối lại…'
                  : controller.isConnectingRemote
                      ? 'Đang kết nối…'
                      : (controller.isMeeting ? 'meeting.joining'.tr() : 'Đang vào cuộc gọi...'),
              textAlign: TextAlign.center,
              style: const TextStyle(color: WebPalette.neutral300),
            ),
            const SizedBox(height: 30),
            _ControlButton(slot: MobileIconSlots.callControlEnd, icon: LucideIcons.phoneOff, label: controller.isMeeting ? 'meeting.leave'.tr() : 'Rời cuộc gọi', danger: true, onTap: () => unawaited(controller.hangup())),
          ],
        ),
      ),
    );
  }
}

/* ------------------------------------------------------------------ đã kết thúc */

class _EndedView extends StatelessWidget {
  const _EndedView({required this.controller});

  final CallController controller;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(LucideIcons.phoneOff, color: WebPalette.danger300Xf87171, size: 52),
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Text(
                controller.ended?.text ?? 'Cuộc gọi đã kết thúc.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w600),
              ),
            ),
            const SizedBox(height: 24),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 12,
              runSpacing: 10,
              children: [
                // Không kết nối được / mất kết nối: gọi lại ngay (như Zalo), không bắt người dùng tìm lại hội thoại.
                if (callEndOffersCallBack(controller.ended?.reason) && controller.call != null && !controller.isMeeting)
                  FilledButton.icon(
                    key: const Key('callEndedCallBack'),
                    style: FilledButton.styleFrom(backgroundColor: WebPalette.success500X10b981, foregroundColor: Colors.white),
                    onPressed: () {
                      if (!CallService.instance.callBack()) Navigator.of(context).maybePop();
                    },
                    icon: BrandSlotIcon.lucide(MobileIconSlots.callEndedCallBack, LucideIcons.phone),
                    label: const Text('Gọi lại'),
                  ),
                FilledButton(onPressed: () => Navigator.of(context).maybePop(), child: const Text('Đóng')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/* ------------------------------------------------------------------ trong cuộc gọi */

class _InCallView extends StatefulWidget {
  const _InCallView({required this.controller, required this.onBack});

  final CallController controller;
  final VoidCallback onBack;

  @override
  State<_InCallView> createState() => _InCallViewState();
}

class _InCallViewState extends State<_InCallView> {
  late final PollingController _tick;
  bool _swapped = false;
  PipCorner _corner = PipCorner.topRight;

  CallController get c => widget.controller;

  @override
  void initState() {
    super.initState();
    // Đồng hồ 1 giây: chỉ chạy khi đang nhìn thấy và app ở foreground (ở nền không đánh thức CPU).
    _tick = PollingController(
      name: 'call_screen_tick',
      interval: const Duration(seconds: 1),
      onTick: () {
        if (mounted) setState(() {});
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

  /// Theo tiếng thật: "Đang gọi…" → (bên kia bắt máy) "Đang kết nối…" → (có tiếng của họ) đồng hồ; mất mạng giữa chừng →
  /// "Đang kết nối lại…". Họp: tính giờ từ lúc phòng mở.
  String _status() => callStatusText(c);

  String _nameFor(CallParticipantView p) {
    final name = c.nameOf(p.identity);
    return name.isEmpty || name == 'Người dùng' ? p.name : name;
  }

  void _tileMenu(CallParticipantView p) {
    final pinned = c.pinned == p.identity;
    showAppModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(title: Text(_nameFor(p), style: const TextStyle(fontWeight: FontWeight.w700))),
            ListTile(
              leading: BrandSlotIcon.lucide(MobileIconSlots.callPeoplePin, pinned ? LucideIcons.pin : LucideIcons.pin),
              title: Text(pinned ? 'Bỏ ghim' : 'Ghim người này'),
              onTap: () {
                Navigator.pop(ctx);
                c.pin(pinned ? null : p.identity);
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final call = c.call;
    final views = c.participants;
    final invited = call?.participants.where((p) => p.status == 'invited').length ?? 0;
    return SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
            child: Row(
              children: [
                IconButton(
                  tooltip: 'Thu nhỏ',
                  onPressed: CallService.instance.minimize,
                  icon: BrandSlotIcon.lucide(MobileIconSlots.callControlMinimize, LucideIcons.chevronDown, color: Colors.white, size: 30),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(CallService.instance.titleFor(c),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700)),
                      Row(
                        children: [
                          if (c.networkWeak) ...[
                            const Icon(LucideIcons.wifiOff, size: 13, color: WebPalette.primary500Xfbbf24),
                            const SizedBox(width: 3),
                          ],
                          Flexible(
                            child: Text(
                              c.isMeeting
                                  ? '${'meeting.label'.tr()} · ${_status()} · ${'meeting.people_count'.tr(args: {'n': c.participants.length})}'
                                  : '${call?.media == CallMedia.video ? 'Video' : 'Thoại'} · ${_status()}${invited > 0 ? ' · đang gọi $invited người' : ''}${c.networkWeak ? ' · Mạng yếu' : ''}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: callStatusIsWarning(c) || c.networkWeak
                                    ? WebPalette.primary500Xfbbf24
                                    : WebPalette.neutral300,
                                fontSize: 12.5,
                              ),
                            ),
                          ),
                        ],
                      ),
                      // Bên kia vào phòng đã lâu mà chưa có micro: báo rõ (đồng hồ vẫn chạy ở dòng trên).
                      if (callNoAudioNotice(c) case final notice?)
                        Text(
                          notice,
                          key: const Key('callNoAudioNotice'),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: WebPalette.primary500Xfbbf24, fontSize: 12.5),
                        ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: c.layout == CallLayout.grid ? 'Diễn giả' : 'Lưới',
                  onPressed: () => c.setLayout(c.layout == CallLayout.grid ? CallLayout.speaker : CallLayout.grid),
                  icon: BrandSlotIcon.lucide(MobileIconSlots.callControlLayout, c.layout == CallLayout.grid ? LucideIcons.rows2 : LucideIcons.layoutGrid, color: Colors.white),
                ),
                IconButton(
                  tooltip: 'Xem danh sách người tham gia',
                  onPressed: () => showCallParticipantsSheet(context, c),
                  icon: BrandSlotIcon.lucide(MobileIconSlots.callControlPeople, LucideIcons.users, color: Colors.white),
                ),
              ],
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: views.isEmpty
                  ? const Center(child: CircularProgressIndicator(color: Colors.white))
                  : (_pair(views) ?? (c.layout == CallLayout.speaker ? _speaker(views) : _grid(views))),
            ),
          ),
          _controls(),
        ],
      ),
    );
  }

  /// Video 1-1 kiểu Zalo: người kia toàn màn hình, mình là khung nhỏ nổi (chạm để hoán đổi, kéo tới 4 góc).
  Widget? _pair(List<CallParticipantView> views) {
    final pair = pickPairLayout(
      views,
      isVideo: c.call?.media == CallMedia.video,
      isMeeting: c.isMeeting,
      swapped: _swapped,
    );
    if (pair == null) return null;
    return CallPairView(
      main: CallTile(participant: pair.main, name: _nameFor(pair.main), mirrorLocal: c.prefs.frontCamera),
      pip: CallTile(participant: pair.pip, name: _nameFor(pair.pip), compact: true, preferScreen: false, mirrorLocal: c.prefs.frontCamera),
      corner: _corner,
      onCornerChanged: (v) => setState(() => _corner = v),
      onSwap: () => setState(() => _swapped = !_swapped),
    );
  }

  Widget _grid(List<CallParticipantView> views) {
    return LayoutBuilder(builder: (context, box) {
      final n = views.length;
      final columns = n <= 1 ? 1 : (n <= 4 ? 2 : 3);
      final rows = (n / columns).ceil();
      final width = (box.maxWidth - (columns - 1) * 8) / columns;
      final height = ((box.maxHeight - (rows - 1) * 8) / rows).clamp(110.0, double.infinity);
      return GridView.builder(
        itemCount: n,
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: columns,
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          childAspectRatio: width / height,
        ),
        itemBuilder: (context, i) => CallTile(
          participant: views[i],
          name: _nameFor(views[i]),
          mirrorLocal: c.prefs.frontCamera,
          pinned: c.pinned == views[i].identity,
          onTap: () => c.pin(views[i].identity),
          onLongPress: () => _tileMenu(views[i]),
        ),
      );
    });
  }

  Widget _speaker(List<CallParticipantView> views) {
    CallParticipantView? main;
    if (c.pinned != null) main = views.where((v) => v.identity == c.pinned).firstOrNull;
    main ??= views.where((v) => v.screenOn).firstOrNull;
    final speaker = c.activeSpeakers.where((id) => views.any((v) => v.identity == id && !v.isLocal)).firstOrNull;
    if (speaker != null) main ??= views.firstWhere((v) => v.identity == speaker);
    main ??= views.where((v) => !v.isLocal).firstOrNull ?? views.first;
    final mainView = main;
    final others = views.where((v) => v.identity != mainView.identity).toList();
    return Column(
      children: [
        Expanded(
          child: CallTile(
            participant: mainView,
            name: _nameFor(mainView),
            mirrorLocal: c.prefs.frontCamera,
            pinned: c.pinned == mainView.identity,
            onTap: () => c.pin(c.pinned == mainView.identity ? null : mainView.identity),
            onLongPress: () => _tileMenu(mainView),
          ),
        ),
        if (others.isNotEmpty) ...[
          const SizedBox(height: 8),
          SizedBox(
            height: 110,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: others.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, i) => SizedBox(
                width: 92,
                child: CallTile(
                  participant: others[i],
                  name: _nameFor(others[i]),
                  compact: true,
                  mirrorLocal: c.prefs.frontCamera,
                  onTap: () => c.pin(others[i].identity),
                  onLongPress: () => _tileMenu(others[i]),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _controls() {
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 10, 8, 12),
      child: Wrap(
        alignment: WrapAlignment.center,
        spacing: 10,
        runSpacing: 10,
        children: [
          _ControlButton(
            slot: MobileIconSlots.callControlMic,
            icon: c.micOn ? LucideIcons.mic : LucideIcons.micOff,
            label: c.micOn ? 'Tắt micro (mọi người sẽ không nghe thấy bạn)' : 'Bật micro',
            active: c.micOn,
            onTap: () => unawaited(c.toggleMic()),
          ),
          _ControlButton(
            slot: MobileIconSlots.callControlCamera,
            icon: c.cameraOn ? LucideIcons.video : LucideIcons.videoOff,
            label: c.cameraOn ? 'Tắt camera' : 'Bật camera',
            active: c.cameraOn,
            onTap: () => unawaited(c.toggleCamera()),
          ),
          _ControlButton(
            slot: MobileIconSlots.callControlSwitchCamera,
            icon: LucideIcons.switchCamera,
            label: 'Đổi camera',
            active: true,
            onTap: c.cameraOn ? () => unawaited(c.switchCamera()) : null,
          ),
          _speakerButton(c.prefs, (route) => unawaited(c.selectAudioRoute(route))),
          _ControlButton(
            slot: MobileIconSlots.callControlChat,
            icon: LucideIcons.messageCircle,
            label: 'Chat',
            active: true,
            badge: c.unreadChat,
            onTap: () => showCallChatSheet(context, c),
          ),
          CallRecordButton(controller: c),
          // Cuộc gọi với khách ERP Connect: nhân viên đang trong cuộc mời thêm đồng nghiệp / khách của hội thoại (mẫu màn 13 "👥 Thêm người").
          if (c.call?.isConnect == true && !c.isMeeting && !c.isHost)
            _ControlButton(
              slot: MobileIconSlots.callControlAddPeople,
              icon: LucideIcons.userPlus,
              label: 'Thêm người',
              active: true,
              onTap: () => unawaited(showConnectAddPeopleSheet(context, c, customerSide: false)),
            ),
          if (c.isMeeting && c.meetingCode != null)
            _ControlButton(
              slot: MobileIconSlots.callControlShareLink,
              icon: LucideIcons.link2,
              label: 'meeting.share_link'.tr(),
              active: true,
              onTap: () => unawaited(shareMeeting(
                context,
                MeetingInfo(
                  id: c.call?.meetingId ?? c.meetingCode!,
                  code: c.meetingCode!,
                  title: c.meetingTitle,
                  createdBy: '',
                ),
              )),
            ),
          if (c.isHost) _hostMenu(),
          _ControlButton(
            slot: MobileIconSlots.callControlEnd,
            icon: LucideIcons.phoneOff,
            label: c.isMeeting ? 'meeting.leave'.tr() : 'Rời cuộc gọi',
            danger: true,
            onTap: () => unawaited(c.hangup()),
          ),
        ],
      ),
    );
  }

  Widget _hostMenu() {
    return PopupMenuButton<String>(
      tooltip: 'Quyền chủ phòng',
      onSelected: (value) async {
        if (value == 'add') {
          if (c.call?.isConnect == true && !c.isMeeting) {
            await showConnectAddPeopleSheet(context, c, customerSide: false);
          } else {
            await showCallAddPeopleSheet(context, c);
          }
        } else if (value == 'people') {
          await showCallParticipantsSheet(context, c);
        } else if (value == 'end-all') {
          final ok = await showDialog<bool>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: const Text('Kết thúc cho tất cả?'),
              content: Text(c.isMeeting ? 'meeting.end_all_confirm'.tr() : 'Cuộc gọi sẽ kết thúc với mọi người.'),
              actions: [
                TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Huỷ')),
                FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: WebPalette.danger500, foregroundColor: Colors.white),
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('Kết thúc'),
                ),
              ],
            ),
          );
          if (ok == true) await c.endForAll();
        }
      },
      itemBuilder: (_) => [
        PopupMenuItem(value: 'add', child: Text(c.isMeeting ? 'meeting.host.add'.tr() : (c.call?.isConnect == true ? 'Thêm người' : 'Mời thêm người'))),
        const PopupMenuItem(value: 'people', child: Text('Người tham gia')),
        PopupMenuItem(
            value: 'end-all', child: Text(c.isMeeting ? 'meeting.host.end_all'.tr() : 'Kết thúc cho tất cả')),
      ],
      child: const _ControlButton(slot: MobileIconSlots.callHostMenu, icon: LucideIcons.shieldCheck, label: 'Quyền chủ phòng', active: true),
    );
  }
}

/// Nút Loa: CHẠM mở ngay menu Loa trong / Loa ngoài / (tai nghe) / Tắt loa. Biểu tượng và màu theo đường âm thanh đang dùng
/// (tai nghe có dây/Bluetooth được ưu tiên khi đang cắm và chưa chọn tay).
Widget _speakerButton(CallPrefs prefs, ValueChanged<CallAudioRoute> onSelect) {
  CallHeadsetWatcher.ensureStarted();
  return ValueListenableBuilder<CallHeadsetKind>(
    valueListenable: CallHeadsetWatcher.headset,
    builder: (context, headset, _) {
      final route = resolveCallAudioRoute(
        speakerOn: prefs.speakerOn,
        headset: headset,
        pick: prefs.audioPick,
        muted: prefs.outputMuted,
      );
      return _ControlButton(
        // Mặc định (loa trong) vẫn hiện biểu tượng loa, nền tối; chỉ khi bật loa ngoài mới nền trắng.
        slot: MobileIconSlots.callControlSpeaker,
        icon: route == CallAudioRoute.earpiece ? LucideIcons.volume2 : callAudioRouteIcon(route),
        label: callSpeakerButtonLabelKey(route).tr(),
        active: route != CallAudioRoute.speaker,
        onTap: () => unawaited(showCallAudioRouteSheet(context, headset: headset, current: route, onSelect: onSelect)),
      );
    },
  );
}

class _ControlButton extends StatelessWidget {
  const _ControlButton({
    required this.icon,
    required this.label,
    this.onTap,
    this.active = false,
    this.danger = false,
    this.badge = 0,
    this.slot,
  });

  final IconData icon;

  /// Vị trí icon (MobileIconSlots) của nút; web gán icon thì vẽ icon web thay [icon].
  final String? slot;
  final String label;
  final VoidCallback? onTap;
  final bool active;
  final bool danger;
  final int badge;

  @override
  Widget build(BuildContext context) {
    final bg = danger
        ? WebPalette.danger400Xef4444
        : active
            ? WebPalette.neutral700
            : WebPalette.neutral100;
    final fg = danger || active ? Colors.white : WebPalette.neutral900;
    final button = Opacity(
      opacity: onTap == null && !danger && label != 'Quyền chủ phòng' ? 0.45 : 1,
      child: Material(
        color: bg,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(width: 54, height: 54, child: BrandSlotIcon.lucide(slot, icon, color: fg, size: 25)),
        ),
      ),
    );
    return Tooltip(
      message: label,
      child: Semantics(
        button: true,
        label: label,
        child: badge > 0
            ? Badge(label: Text(badge > 99 ? '99+' : '$badge'), child: button)
            : button,
      ),
    );
  }
}
