import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

import '../../../core/lifecycle/polling_controller.dart';
import '../../call/domain/call_controller.dart';
import '../../call/domain/call_models.dart';
import '../../call/domain/call_room.dart';
import '../../call/presentation/call_service.dart';
import '../../call/presentation/widgets/call_chat_sheet.dart';
import 'connect_call_colors.dart';
import 'connect_customer_call_view.dart';

/// Tin "giơ tay" gửi qua kênh chat của phòng (cùng chữ với web `RAISE_HAND_TEXT`: web và app thấy tay của nhau).
const String kConnectRaiseHandText = '✋ Giơ tay phát biểu';

/// Tay giơ hết hạn sau chừng này (web `RAISE_HAND_MS`).
const Duration kConnectRaiseHandFor = Duration(minutes: 2);

/// Người đang giơ tay: người gửi [kConnectRaiseHandText] trong [kConnectRaiseHandFor] gần nhất (tin sau cùng của mỗi người quyết định).
Set<String> connectRaisedHands(List<CallChatMessage> chat, DateTime now, {Set<String> lowered = const {}}) {
  final hands = <String>{};
  for (final m in chat) {
    if (m.text != kConnectRaiseHandText) continue;
    final at = DateTime.tryParse(m.at);
    if (at != null && now.difference(at) < kConnectRaiseHandFor) hands.add(m.from);
  }
  return hands.difference(lowered);
}

/// Phòng họp online của KHÁCH (mẫu màn 14 "Trong phòng họp"): lưới người tham gia có "(đang nói)", ô "Màn hình chia sẻ" khi nhân viên chia sẻ,
/// hàng nút 🎤 micro / 📹 camera / 💬 trò chuyện / ✋ giơ tay / ⏹ rời phòng (chia sẻ màn hình chưa có trên điện thoại nên ẩn 🖥), chân
/// "Ghi hình, chia sẻ màn hình, biên bản họp tự gắn vào kênh/đơn hàng.". Phòng chưa có nhân viên: "Đang chờ nhân viên vào phòng…".
class ConnectMeetingRoomView extends StatefulWidget {
  const ConnectMeetingRoomView({super.key, required this.controller, this.onMinimize});

  final CallController controller;
  final VoidCallback? onMinimize;

  @override
  State<ConnectMeetingRoomView> createState() => _ConnectMeetingRoomViewState();
}

class _ConnectMeetingRoomViewState extends State<ConnectMeetingRoomView> {
  late final PollingController _tick;
  final Set<String> _lowered = {};
  DateTime? _myHandAt;

  CallController get c => widget.controller;

  @override
  void initState() {
    super.initState();
    _tick = PollingController(name: 'connect_meeting_tick', interval: const Duration(seconds: 1), onTick: () {
      if (mounted) setState(() {});
    })..start();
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

  String _nameFor(CallParticipantView p) {
    if (p.isLocal) return 'Bạn';
    final guest = c.call?.guests[p.identity] ?? '';
    if (guest.isNotEmpty) return guest;
    final known = c.nameOf(p.identity);
    return known.isEmpty || known == 'Người dùng' ? (p.name.isNotEmpty ? p.name : 'Người tham gia') : known;
  }

  bool get _myHandUp {
    final at = _myHandAt;
    return at != null && DateTime.now().difference(at) < kConnectRaiseHandFor;
  }

  Future<void> _toggleHand() async {
    if (_myHandUp) {
      setState(() {
        _myHandAt = null;
        _lowered.add(_localIdentity ?? c.me);
      });
      return;
    }
    setState(() {
      _myHandAt = DateTime.now();
      _lowered.remove(_localIdentity ?? c.me);
    });
    await c.sendChat(kConnectRaiseHandText);
  }

  String? get _localIdentity => c.participants.where((p) => p.isLocal).firstOrNull?.identity;

  @override
  Widget build(BuildContext context) {
    final joining = c.phase == CallPhase.joining;
    final title = c.meetingTitle.isNotEmpty ? c.meetingTitle : 'Họp online';
    final views = c.participants;
    final hands = connectRaisedHands(c.chat, DateTime.now(), lowered: _lowered);
    if (_myHandUp) hands.add(_localIdentity ?? c.me);
    return Container(
      key: const Key('connectMeetingRoom'),
      color: Colors.white,
      child: SafeArea(
        child: Column(
          children: [
            // Thanh trên trắng kiểu ERP (chữ tối, gạch dưới mảnh) như các màn khách khác.
            Container(
              decoration: const BoxDecoration(color: ConnectCallColors.barBg, border: Border(bottom: BorderSide(color: ConnectCallColors.barBorder))),
              padding: const EdgeInsets.fromLTRB(4, 4, 12, 4),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Thu nhỏ',
                    onPressed: joining ? () => unawaited(c.hangup()) : (widget.onMinimize ?? CallService.instance.minimize),
                    icon: const Icon(LucideIcons.chevronLeft, color: ConnectCallColors.barFg),
                  ),
                  Expanded(
                    child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: ConnectCallColors.barFg, fontSize: 16, fontWeight: FontWeight.w700)),
                  ),
                  if (!joining) Text('${views.length} người', style: const TextStyle(color: ConnectCallColors.muted, fontSize: 13)),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
              child: Align(alignment: Alignment.centerLeft, child: Text('Trong phòng họp', style: TextStyle(fontWeight: FontWeight.w700, color: ConnectCallColors.text))),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: joining || views.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const CircularProgressIndicator(color: ConnectCallColors.primary),
                            const SizedBox(height: 14),
                            Text(
                              c.waitingForHost ? 'Đang chờ nhân viên vào phòng…' : 'Đang vào phòng họp…',
                              key: const Key('connectMeetingWaiting'),
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: ConnectCallColors.muted),
                            ),
                          ],
                        ),
                      )
                    : ConnectPeopleGrid(people: views, nameOf: _nameFor, mirrorLocal: c.prefs.frontCamera, hands: hands),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _RoomButton(
                    key: const Key('connectMeetingMic'),
                    slot: c.micOn ? MobileIconSlots.connectPortalCallMic : MobileIconSlots.connectPortalCallMicOff,
                    icon: c.micOn ? LucideIcons.mic : LucideIcons.micOff,
                    label: c.micOn ? 'Tắt micro' : 'Bật micro',
                    off: !c.micOn,
                    onTap: joining ? null : () => unawaited(c.toggleMic()),
                  ),
                  _RoomButton(
                    key: const Key('connectMeetingCamera'),
                    slot: c.cameraOn ? MobileIconSlots.connectPortalCallCamera : MobileIconSlots.connectPortalCallCameraOff,
                    icon: c.cameraOn ? LucideIcons.video : LucideIcons.videoOff,
                    label: c.cameraOn ? 'Tắt camera' : 'Bật camera',
                    off: !c.cameraOn,
                    onTap: joining ? null : () => unawaited(c.toggleCamera()),
                  ),
                  _RoomButton(
                    key: const Key('connectMeetingChat'),
                    slot: MobileIconSlots.callControlChat,
                    icon: LucideIcons.messageSquare,
                    label: 'Trò chuyện',
                    badge: c.unreadChat,
                    onTap: joining ? null : () => unawaited(showCallChatSheet(context, c)),
                  ),
                  _RoomButton(
                    key: const Key('connectMeetingHand'),
                    slot: MobileIconSlots.callControlRaiseHand,
                    icon: LucideIcons.hand,
                    label: _myHandUp ? 'Hạ tay' : 'Giơ tay',
                    active: _myHandUp,
                    onTap: joining ? null : () => unawaited(_toggleHand()),
                  ),
                  _RoomButton(
                    key: const Key('connectMeetingLeave'),
                    slot: MobileIconSlots.callControlEnd,
                    icon: LucideIcons.square,
                    label: 'Rời phòng họp',
                    danger: true,
                    onTap: () => unawaited(c.hangup()),
                  ),
                ],
              ),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 8, 16, 10),
              child: Text('Ghi hình, chia sẻ màn hình, biên bản họp tự gắn vào kênh/đơn hàng.', textAlign: TextAlign.center, style: TextStyle(color: ConnectCallColors.muted, fontSize: 12)),
            ),
          ],
        ),
      ),
    );
  }
}

class _RoomButton extends StatelessWidget {
  const _RoomButton({super.key, required this.icon, required this.label, this.onTap, this.off = false, this.active = false, this.danger = false, this.badge = 0, this.slot});

  final String? slot;

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool off;
  final bool active;
  final bool danger;
  final int badge;

  @override
  Widget build(BuildContext context) {
    // Đang bật: viên tròn nền màu nhấn của công ty, biểu tượng màu tương phản (như tab đang chọn).
    final color = danger ? ConnectCallColors.red : (active ? ConnectCallColors.onPrimary : (off ? ConnectCallColors.muted : ConnectCallColors.text));
    final glyph = BrandSlotIcon.lucide(slot, icon, color: color, size: 24);
    final icon0 = active ? Container(width: 44, height: 44, decoration: const BoxDecoration(color: ConnectCallColors.primary, shape: BoxShape.circle), alignment: Alignment.center, child: glyph) : glyph;
    return Tooltip(
      message: label,
      child: Semantics(
        button: true,
        label: label,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Opacity(
            opacity: onTap == null ? 0.45 : 1,
            child: SizedBox(width: 52, height: 52, child: Center(child: badge > 0 ? Badge(label: Text(badge > 99 ? '99+' : '$badge'), child: icon0) : icon0)),
          ),
        ),
      ),
    );
  }
}
