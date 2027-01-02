import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:livekit_client/livekit_client.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

import '../../../core/lifecycle/polling_controller.dart';
import '../../call/domain/call_connect_logic.dart';
import '../../call/domain/call_controller.dart';
import '../../call/domain/call_models.dart';
import '../../call/domain/call_room.dart';
import '../../auth/presentation/providers/auth_provider.dart';
import '../../call/domain/call_audio_logic.dart';
import '../../call/presentation/call_headset_watcher.dart';
import '../../call/presentation/call_service.dart';
import '../../call/presentation/widgets/call_audio_route_sheet.dart';
import '../../call/presentation/widgets/call_chat_sheet.dart';
import '../../call/presentation/call_status_text.dart' show kCallWaitingAudioText, callNoAudioNotice;
import '../presentation/customer/cx_brand.dart';
import 'connect_add_people_sheet.dart';
import 'connect_call_colors.dart';
import 'connect_goi_hop.dart';
import 'connect_goi_hop_api.dart';

/// Loại mạng của máy ("wifi", "mobile", "ethernet"…) cho dòng "Cuộc gọi mã hoá · Wi-Fi tốt". Theo dõi khi đổi mạng; plugin lỗi thì null.
class ConnectNetworkType {
  ConnectNetworkType._();

  /// Thay khi test.
  static Stream<String?> Function()? override;

  static String? _name(List<ConnectivityResult> results) {
    if (results.contains(ConnectivityResult.wifi)) return 'wifi';
    if (results.contains(ConnectivityResult.mobile)) return 'mobile';
    if (results.contains(ConnectivityResult.ethernet)) return 'ethernet';
    return null;
  }

  static Stream<String?> watch() async* {
    final o = override;
    if (o != null) {
      yield* o();
      return;
    }
    try {
      final c = Connectivity();
      yield _name(await c.checkConnectivity().timeout(const Duration(seconds: 2)));
      yield* c.onConnectivityChanged.map(_name);
    } catch (_) {
      yield null;
    }
  }
}

/// Dòng trạng thái màn cuộc gọi của khách (mẫu màn 13): "Đang gọi…" (chưa ai nghe), "Đang kết nối…", "Đang gọi… 00:24" (có tiếng),
/// "Đang kết nối lại…".
String connectCustomerCallStatus(CallController c, {DateTime? now}) {
  if (c.phase == CallPhase.joining) return c.connectAttempt > 1 ? 'Mạng chậm, đang thử kết nối lại…' : 'Đang kết nối…';
  if (c.connection == CallConnection.reconnecting) return 'Đang kết nối lại…';
  if (c.connection == CallConnection.connecting) return 'Đang kết nối…';
  // Như gọi nội bộ: bên kia đã vào phòng mà chưa có tiếng thật thì chưa tính giờ.
  if (c.audioWait == CallAudioWait.waiting) return kCallWaitingAudioText;
  switch (c.mediaStage) {
    case CallMediaStage.ringing:
      return 'Đang gọi…';
    case CallMediaStage.connecting:
      return 'Đang kết nối…';
    case CallMediaStage.live:
    case CallMediaStage.none:
      final started = c.talkStartedAt;
      return started == null ? 'Đang gọi…' : 'Đang gọi… ${formatCallDuration((now ?? DateTime.now()).difference(started))}';
  }
}

/// Doanh nghiệp của cuộc gọi / cuộc họp của KHÁCH (để tô màu ERP của doanh nghiệp đó): khối `connect` của cuộc gọi, không có thì doanh
/// nghiệp đang mở (vào họp đã chuyển sang doanh nghiệp của cuộc họp).
String? connectCustomerCallTenant(CallState? call) {
  final code = call?.connect?.tenantCode ?? '';
  if (code.isNotEmpty) return code;
  return AuthProvider.instance?.customerSession?.tenantCode;
}

/// Bọc màn gọi / họp / cuộc gọi đến của KHÁCH bằng màu ERP của doanh nghiệp của cuộc gọi ([CxBrand]).
Widget connectCustomerCallBrand(CallState? call, Widget child) => CxBrand(tenantCode: connectCustomerCallTenant(call), child: child);

/// Màn cuộc gọi của KHÁCH với doanh nghiệp (mẫu màn 13, kiểu ERP): nền tối, nút đang bật nền màu nhấn của doanh nghiệp, ảnh đại diện tròn lớn, `<nhân viên> – <doanh nghiệp>`,
/// "Đang gọi… 00:24", "Cuộc gọi mã hoá · Wi-Fi tốt" (chất lượng thật của LiveKit + loại mạng của máy), hàng nút 🎤 Tắt tiếng / 🔊 Loa ngoài
/// (đổi loa thật của điện thoại) / 📹 Video / 👥 Thêm người, nút kết thúc đỏ, chân "Lịch sử gọi được lưu vào hồ sơ khách hàng ERP".
/// Cuộc nhóm (từ 3 người) hiện lưới người tham gia thay cho ảnh đại diện.
class ConnectCustomerCallView extends StatefulWidget {
  const ConnectCustomerCallView({super.key, required this.controller, this.onMinimize, this.canAddPeople});

  final CallController controller;
  final VoidCallback? onMinimize;

  /// Thay khi test: có hiện "👥 Thêm người" không (mặc định hỏi `call-candidates` của hội thoại một lần mỗi cuộc).
  final Future<bool> Function(CallController c)? canAddPeople;

  @override
  State<ConnectCustomerCallView> createState() => _ConnectCustomerCallViewState();
}

class _ConnectCustomerCallViewState extends State<ConnectCustomerCallView> {
  late final PollingController _tick;
  StreamSubscription<String?>? _net;
  String? _network;
  bool _canAdd = false;
  String? _checkedCall;

  CallController get c => widget.controller;

  @override
  void initState() {
    super.initState();
    _tick = PollingController(name: 'connect_call_tick', interval: const Duration(seconds: 1), onTick: () {
      if (mounted) setState(() {});
    })..start();
    _net = ConnectNetworkType.watch().listen((t) {
      if (mounted) setState(() => _network = t);
    });
    c.addListener(_checkAdd);
    _checkAdd();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    syncPollingVisibility(_tick, context);
  }

  @override
  void dispose() {
    c.removeListener(_checkAdd);
    _tick.dispose();
    unawaited(_net?.cancel());
    super.dispose();
  }

  /// Hỏi một lần mỗi cuộc gọi: công ty có cho khách "Thêm người" và còn ai để mời không.
  void _checkAdd() {
    final id = c.call?.callId;
    if (id == null || id == _checkedCall) return;
    _checkedCall = id;
    final probe = widget.canAddPeople;
    Future<bool> ask() async {
      final info = c.call?.connect;
      final api = ConnectGoiHop.customer(info?.tenantCode.isNotEmpty == true ? info!.tenantCode : null);
      if (info == null || api == null) return false;
      return (await api.candidates(info.conversationId)).enabled;
    }

    unawaited((probe != null ? probe(c) : ask()).then((ok) {
      if (mounted && c.call?.callId == id) setState(() => _canAdd = ok);
    }, onError: (Object _) {}));
  }

  String _nameFor(CallParticipantView p) {
    if (p.isLocal) return 'Bạn';
    final fromServer = c.call?.connect?.nameOf(p.identity) ?? '';
    if (fromServer.isNotEmpty) return fromServer;
    final known = c.nameOf(p.identity);
    return known.isEmpty || known == 'Người dùng' ? (p.name.isNotEmpty ? p.name : 'Người tham gia') : known;
  }

  @override
  Widget build(BuildContext context) {
    final call = c.call;
    final info = call?.connect;
    final title = call == null
        ? (c.remoteCaller.isNotEmpty ? c.remoteCaller : CallService.instance.titleFor(c))
        : connectCallPeerTitle(call, c.me);
    final views = c.participants;
    final remotes = views.where((v) => !v.isLocal).toList();
    final local = views.where((v) => v.isLocal).firstOrNull;
    final inCall = c.phase == CallPhase.inCall;
    final group = inCall && views.length >= 3;
    final remoteVideo = remotes.length == 1 && remotes.first.cameraOn ? remotes.first.cameraTrack : null;
    final localVideo = c.cameraOn && local?.cameraOn == true ? local?.cameraTrack : null;
    final quality = connectCallQualityText([for (final v in views) v.quality], _network);
    final weak = c.networkWeak;
    CallHeadsetWatcher.ensureStarted();
    // Màn thấp / chữ to: thu khoảng trống quanh hàng nút để không tràn (hàng nút có thể xuống 2 dòng).
    final compact = MediaQuery.sizeOf(context).height < 720 || MediaQuery.textScalerOf(context).scale(10) > 12;
    final avatarName = title.split(' – ').first;
    return Container(
      key: const Key('connectCustomerCallView'),
      color: ConnectCallColors.navy,
      child: SafeArea(
        child: Column(
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: IconButton(
                tooltip: 'Thu nhỏ',
                onPressed: widget.onMinimize ?? CallService.instance.minimize,
                icon: const Icon(LucideIcons.chevronDown, color: Colors.white, size: 30),
              ),
            ),
            Expanded(
              child: group
                  ? Padding(padding: const EdgeInsets.symmetric(horizontal: 10), child: ConnectPeopleGrid(people: views, nameOf: _nameFor, mirrorLocal: c.prefs.frontCamera))
                  : Stack(
                      children: [
                        if (inCall && remoteVideo is VideoTrack)
                          Positioned.fill(child: VideoTrackRenderer(remoteVideo, fit: VideoViewFit.cover))
                        else
                          // Ảnh tròn co lại khi khung thấp (màn 320 px, chữ to, hàng nút xuống 2 dòng) thay vì tràn.
                          Positioned.fill(
                            child: Padding(
                              padding: const EdgeInsets.only(top: 12),
                              child: FittedBox(
                              alignment: Alignment.topCenter,
                              fit: BoxFit.scaleDown,
                              child: Container(
                                  key: const Key('connectCallAvatar'),
                                  width: 100,
                                  height: 100,
                                  alignment: Alignment.center,
                                  decoration: const BoxDecoration(color: ConnectCallColors.avatarBg, shape: BoxShape.circle),
                                  child: info?.group == true
                                      ? BrandSlotIcon.lucide(MobileIconSlots.connectPortalCallGroup, LucideIcons.users, size: 40, color: ConnectCallColors.avatarText)
                                      : Text(connectCallInitials(avatarName), style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w700, color: ConnectCallColors.avatarText)),
                                ),
                              ),
                            ),
                          ),
                        if (localVideo is VideoTrack)
                          Positioned(
                            right: 12,
                            top: 8,
                            width: 96,
                            height: 136,
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: VideoTrackRenderer(localVideo, fit: VideoViewFit.cover, mirrorMode: c.prefs.frontCamera ? VideoViewMirrorMode.mirror : VideoViewMirrorMode.off),
                            ),
                          ),
                      ],
                    ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Column(
                children: [
                  Text(title, key: const Key('connectCallTitle'), textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  Text(connectCustomerCallStatus(c), key: const Key('connectCallStatus'), style: const TextStyle(color: Colors.white, fontSize: 15)),
                  if (callNoAudioNotice(c) case final notice?)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(notice, key: const Key('callNoAudioNotice'), textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: ConnectCallColors.softBlue, fontSize: 13)),
                    ),
                  const SizedBox(height: 6),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (weak) ...[BrandSlotIcon.lucide(MobileIconSlots.connectPortalCallWeak, LucideIcons.wifiOff, size: 13, color: ConnectCallColors.softBlue), const SizedBox(width: 4)],
                      Flexible(child: Text(quality, key: const Key('connectCallQuality'), style: const TextStyle(color: ConnectCallColors.softBlue, fontSize: 12.5))),
                    ],
                  ),
                ],
              ),
            ),
            SizedBox(height: compact ? 14 : 34),
            // Màn rộng: các nút chia đều (xuống hàng nếu cần); màn thấp / chữ to: một hàng cuộn ngang (không đẩy cao làm tràn).
            _controlsRow(
              compact: compact,
              children: [
                _Control(
                  key: const Key('connectCallMute'),
                  slot: c.micOn ? MobileIconSlots.connectPortalCallMic : MobileIconSlots.connectPortalCallMicOff,
                  icon: c.micOn ? LucideIcons.mic : LucideIcons.micOff,
                  label: c.micOn ? 'Tắt tiếng' : 'Bật tiếng',
                  on: !c.micOn,
                  onTap: inCall ? () => unawaited(c.toggleMic()) : null,
                ),
                // Loa như gọi nội bộ: có tai nghe / Bluetooth thì chọn đường tiếng (cùng bảng chọn của màn gọi nội bộ), không thì bật/tắt loa ngoài.
                ValueListenableBuilder<CallHeadsetKind>(
                  valueListenable: CallHeadsetWatcher.headset,
                  builder: (context, headset, _) {
                    final route = resolveCallAudioRoute(speakerOn: c.prefs.speakerOn, headset: headset, pick: c.prefs.audioPick, muted: c.prefs.outputMuted);
                    final viaHeadset = headset != CallHeadsetKind.none;
                    return _Control(
                      key: const Key('connectCallSpeaker'),
                      // Có tai nghe / Bluetooth: nút chọn thiết bị âm thanh; không thì loa ngoài bật / tắt.
                      slot: viaHeadset
                          ? MobileIconSlots.connectPortalCallDevices
                          : (c.prefs.speakerOn ? MobileIconSlots.connectPortalCallSpeaker : MobileIconSlots.connectPortalCallSpeakerOff),
                      icon: viaHeadset ? callAudioRouteIcon(route) : (c.prefs.speakerOn ? LucideIcons.volume2 : LucideIcons.volume1),
                      label: viaHeadset ? _routeShortLabel(route) : 'Loa ngoài',
                      on: viaHeadset ? route != CallAudioRoute.earpiece : c.prefs.speakerOn,
                      onTap: viaHeadset
                          ? () => unawaited(showCallAudioRouteSheet(context, headset: headset, current: route, onSelect: (r) => unawaited(c.selectAudioRoute(r))))
                          : () => unawaited(c.toggleSpeaker()),
                    );
                  },
                ),
                _Control(
                  key: const Key('connectCallVideo'),
                  slot: c.cameraOn ? MobileIconSlots.connectPortalCallCamera : MobileIconSlots.connectPortalCallCameraOff,
                  icon: c.cameraOn ? LucideIcons.video : LucideIcons.videoOff,
                  label: 'Video',
                  on: c.cameraOn,
                  onTap: inCall ? () => unawaited(c.toggleCamera()) : null,
                ),
                // Đổi camera trước / sau như gọi nội bộ (khi đang bật camera).
                if (c.cameraOn)
                  _Control(
                    key: const Key('connectCallSwitchCamera'),
                    slot: MobileIconSlots.callControlSwitchCamera,
                    icon: LucideIcons.switchCamera,
                    label: 'Đổi camera',
                    onTap: inCall ? () => unawaited(c.switchCamera()) : null,
                  ),
                // Chat trong cuộc gọi (cùng khung với gọi nội bộ, cùng kênh dữ liệu của phòng: nhân viên nhắn thì khách thấy).
                if (inCall)
                  _Control(
                    key: const Key('connectCallChat'),
                    slot: MobileIconSlots.callControlChat,
                    icon: LucideIcons.messageCircle,
                    label: c.unreadChat > 0 ? 'Chat (${c.unreadChat})' : 'Chat',
                    on: c.unreadChat > 0,
                    onTap: () => unawaited(showCallChatSheet(context, c)),
                  ),
                if (_canAdd && inCall && call != null)
                  _Control(
                    key: const Key('connectCallAddPeople'),
                    slot: MobileIconSlots.connectPortalCallAdd,
                    icon: LucideIcons.userPlus,
                    label: 'Thêm người',
                    onTap: () => unawaited(showConnectAddPeopleSheet(context, c, customerSide: true)),
                  ),
              ],
            ),
            SizedBox(height: compact ? 14 : 34),
            Semantics(
              button: true,
              label: 'Kết thúc cuộc gọi',
              child: Material(
                color: ConnectCallColors.red,
                shape: const CircleBorder(),
                child: InkWell(
                  key: const Key('connectCallEnd'),
                  customBorder: const CircleBorder(),
                  onTap: () => unawaited(c.hangup()),
                  child: SizedBox(width: 64, height: 64, child: BrandSlotIcon.lucide(MobileIconSlots.connectPortalCallEnd, LucideIcons.phoneOff, color: Colors.white, size: 28)),
                ),
              ),
            ),
            SizedBox(height: compact ? 10 : 24),
            Text('Lịch sử gọi được lưu vào hồ sơ khách hàng ERP', textAlign: TextAlign.center, maxLines: compact ? 1 : 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: ConnectCallColors.softBlue, fontSize: 12)),
            SizedBox(height: compact ? 6 : 14),
          ],
        ),
      ),
    );
  }
}

/// Nhãn ngắn của nút Loa khi có tai nghe (nút tròn: nhãn một từ).
String _routeShortLabel(CallAudioRoute route) => switch (route) {
  CallAudioRoute.bluetooth => 'Bluetooth',
  CallAudioRoute.wiredHeadset => 'Tai nghe',
  CallAudioRoute.speaker => 'Loa ngoài',
  _ => 'Loa trong',
};

Widget _controlsRow({required bool compact, required List<Widget> children}) => compact
    ? SingleChildScrollView(
        key: const Key('connectCallControls'),
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(mainAxisSize: MainAxisSize.min, children: children),
      )
    : Wrap(key: const Key('connectCallControls'), alignment: WrapAlignment.spaceAround, spacing: 4, runSpacing: 8, children: children);

class _Control extends StatelessWidget {
  const _Control({super.key, required this.icon, required this.label, this.onTap, this.on = false, this.slot});

  final String? slot;

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  /// Đang bật (nền màu nhấn của công ty, biểu tượng màu tương phản) — tắt tiếng / loa ngoài / camera.
  final bool on;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: Opacity(
        opacity: onTap == null ? 0.5 : 1,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: on ? ConnectCallColors.primary : Colors.white.withValues(alpha: 0.14)),
                  child: BrandSlotIcon.lucide(slot, icon, color: on ? ConnectCallColors.onPrimary : Colors.white, size: 24),
                ),
                const SizedBox(height: 6),
                Text(label, style: const TextStyle(color: Colors.white, fontSize: 12)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Lưới người tham gia (cuộc gọi nhóm từ 3 người, phòng họp): ô nền tối, tên "(đang nói)" + viền khi đang nói, hình camera nếu bật,
/// "Màn hình chia sẻ" khi có người chia sẻ màn hình. [hands]: người đang giơ tay (✋).
class ConnectPeopleGrid extends StatelessWidget {
  const ConnectPeopleGrid({super.key, required this.people, required this.nameOf, this.mirrorLocal = true, this.hands = const {}});

  final List<CallParticipantView> people;
  final String Function(CallParticipantView p) nameOf;
  final bool mirrorLocal;
  final Set<String> hands;

  @override
  Widget build(BuildContext context) {
    final sharing = people.where((p) => p.screenOn && p.screenTrack is VideoTrack).firstOrNull;
    final tiles = <Widget>[
      if (sharing != null)
        _Tile(
          key: const Key('connectScreenTile'),
          color: ConnectCallColors.tileScreen,
          label: 'Màn hình chia sẻ · ${nameOf(sharing)}',
          video: sharing.screenTrack as VideoTrack,
        ),
      for (final p in people)
        _Tile(
          key: Key('connectTile_${p.identity}'),
          color: ConnectCallColors.tile,
          label: '${nameOf(p)}${p.speaking ? ' (đang nói)' : ''}',
          speaking: p.speaking,
          micOff: !p.micOn,
          hand: hands.contains(p.identity),
          initials: connectCallInitials(nameOf(p)),
          video: p.cameraOn && p.cameraTrack is VideoTrack ? p.cameraTrack as VideoTrack : null,
          mirror: p.isLocal && mirrorLocal,
        ),
    ];
    return LayoutBuilder(builder: (context, box) {
      final n = tiles.length;
      final columns = n <= 1 ? 1 : (n <= 6 ? 2 : 3);
      final rows = (n / columns).ceil();
      final width = (box.maxWidth - (columns - 1) * 6) / columns;
      final height = ((box.maxHeight - (rows - 1) * 6) / rows).clamp(70.0, 260.0);
      return GridView.count(
        crossAxisCount: columns,
        mainAxisSpacing: 6,
        crossAxisSpacing: 6,
        childAspectRatio: width / height,
        children: tiles,
      );
    });
  }
}

class _Tile extends StatelessWidget {
  const _Tile({super.key, required this.color, required this.label, this.video, this.speaking = false, this.micOff = false, this.hand = false, this.initials, this.mirror = false});

  final Color color;
  final String label;
  final VideoTrack? video;
  final bool speaking;
  final bool micOff;
  final bool hand;
  final String? initials;
  final bool mirror;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '$label${micOff ? ', đã tắt micro' : ''}${hand ? ', đang giơ tay' : ''}',
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: speaking ? ConnectCallColors.success : Colors.transparent, width: 2),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (video != null)
              VideoTrackRenderer(video!, fit: VideoViewFit.cover, mirrorMode: mirror ? VideoViewMirrorMode.mirror : VideoViewMirrorMode.off)
            else if (initials != null)
              Center(
                child: CircleAvatar(
                  radius: 22,
                  backgroundColor: ConnectCallColors.avatarBg,
                  child: Text(initials!, style: const TextStyle(color: ConnectCallColors.avatarText, fontWeight: FontWeight.w700)),
                ),
              ),
            Positioned(
              left: 6,
              top: 6,
              right: 6,
              child: Row(
                children: [
                  Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 11))),
                  if (micOff) ...[const SizedBox(width: 3), BrandSlotIcon.lucide(MobileIconSlots.callPeopleMicStatus, LucideIcons.micOff, size: 11, color: Colors.white)],
                ],
              ),
            ),
            if (hand) const Positioned(right: 6, bottom: 4, child: Text('✋', style: TextStyle(fontSize: 18))),
          ],
        ),
      ),
    );
  }
}
