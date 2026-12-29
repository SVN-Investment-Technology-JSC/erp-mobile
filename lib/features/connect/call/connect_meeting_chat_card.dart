import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

import '../../auth/presentation/providers/auth_provider.dart';
import '../../call/presentation/call_service.dart';
import '../../call/presentation/call_source_scope.dart';
import '../../chat/data/models/chat_models.dart';
import 'connect_call_colors.dart';
import 'connect_goi_hop.dart';
import 'connect_goi_hop_api.dart';
import 'connect_meetings_screen.dart';

/// Thẻ cuộc họp cho một tin hệ thống của khung chat Connect; null nếu tin không mang thẻ cuộc họp (khung chat vẽ dòng hệ thống như cũ).
Widget? connectMeetingChatCardFor(ChatMessage message) {
  final meta = connectMeetingCardOf(message.systemEvent);
  if (meta == null) return null;
  return ConnectMeetingChatCard(key: ValueKey('meetingCard_${message.id}'), meta: meta);
}

/// Thẻ CUỘC HỌP trong khung chat Connect (tin `systemEvent.type = 'connect.meeting'`, hai phía; giống `ConnectMeetingCard` của web): lời mời / nhắc giờ
/// ([Tham gia] [Sao chép link]), huỷ, biên bản (giờ, người tham gia, biên bản, link ghi hình). Khách bấm Tham gia vào phòng họp ngay trong app;
/// nhân viên vào phòng họp nội bộ (`/meet/<mã>`).
class ConnectMeetingChatCard extends StatefulWidget {
  const ConnectMeetingChatCard({super.key, required this.meta, this.customerSide, this.now, this.customerApi, this.staffApi, this.onJoin});

  final ConnectMeetingCardMeta meta;

  /// null = theo phiên đang đăng nhập.
  final bool? customerSide;
  final DateTime Function()? now;
  final ConnectCustomerGoiHopApi? customerApi;
  final ConnectStaffGoiHopApi? staffApi;

  /// Thay khi test.
  final Future<void> Function(ConnectMeetingCardMeta meta)? onJoin;

  @override
  State<ConnectMeetingChatCard> createState() => _ConnectMeetingChatCardState();
}

class _ConnectMeetingChatCardState extends State<ConnectMeetingChatCard> {
  bool _busy = false;
  String? _notice;

  /// Khung chat phía khách qua cầu nối tài khoản ERP: thẻ là phía KHÁCH của doanh nghiệp đó (xem, vào phòng qua cầu nối).
  String? get _partnerTenant => CallSourceScope.maybeOf(context)?.tenantCode;

  bool get _customer => widget.customerSide ?? (_partnerTenant != null || AuthProvider.instance?.isCustomerSession == true);

  Future<ConnectMeetingView> _view() async {
    if (_customer) {
      final api = widget.customerApi ?? ConnectGoiHop.customer(_partnerTenant);
      if (api == null) throw StateError('no api');
      return api.get(widget.meta.meetingId);
    }
    final api = widget.staffApi ?? ConnectGoiHop.staff();
    if (api == null) throw StateError('no api');
    return api.meeting(widget.meta.meetingId);
  }

  Future<void> _join() async {
    final custom = widget.onJoin;
    if (custom != null) return custom(widget.meta);
    if (_customer) {
      final tenant = _partnerTenant ?? AuthProvider.instance?.customerSession?.tenantCode ?? '';
      await joinConnectCustomerMeeting(context, tenantCode: tenant, meetingId: widget.meta.meetingId, title: widget.meta.title);
      return;
    }
    setState(() => _busy = true);
    try {
      final m = await _view();
      if (m.isCancelled) {
        setState(() => _notice = 'Cuộc họp đã bị huỷ.');
        return;
      }
      final code = m.staffMeetingCode;
      if (code == null) {
        setState(() => _notice = 'Không mở được cuộc họp.');
        return;
      }
      await CallService.instance.openMeeting(code, knownTitle: m.title);
    } catch (e) {
      if (mounted) setState(() => _notice = connectGoiHopError(e, 'Không mở được cuộc họp.'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _copy() async {
    setState(() => _busy = true);
    try {
      final m = await _view();
      if (mounted) await copyConnectMeetingLink(context, m.copyLink);
    } catch (e) {
      if (mounted) setState(() => _notice = connectGoiHopError(e, 'Không lấy được link cuộc họp.'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final meta = widget.meta;
    final now = (widget.now ?? DateTime.now)();
    final session = meta.card == 'summary' ? meta.session : null;
    final recording = connectSafeHttps(session?.recordingUrl);
    final icon = switch (meta.card) {
      'reminder' => LucideIcons.alarmClock,
      'cancelled' => LucideIcons.calendarX,
      'summary' => LucideIcons.fileText,
      _ => LucideIcons.video,
    };
    final slot = switch (meta.card) {
      'reminder' => MobileIconSlots.connectMeetingCardReminder,
      'cancelled' => MobileIconSlots.connectMeetingCardCancelled,
      'summary' => MobileIconSlots.connectMeetingCardSummary,
      _ => MobileIconSlots.connectMeetingCardInvite,
    };
    final cancelled = meta.card == 'cancelled';
    return Align(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 340),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: cancelled ? Colors.white : ConnectCallColors.cardBg,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: ConnectCallColors.cardBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  BrandSlotIcon.lucide(slot, icon, size: 15, color: cancelled ? ConnectCallColors.muted : ConnectCallColors.link),
                  const SizedBox(width: 6),
                  Expanded(child: Text(connectMeetingCardHeading(meta), style: TextStyle(fontSize: 12.5, color: cancelled ? ConnectCallColors.muted : ConnectCallColors.link, fontWeight: FontWeight.w600))),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                meta.title,
                style: TextStyle(fontWeight: FontWeight.w700, color: ConnectCallColors.text, fontSize: 14, decoration: cancelled ? TextDecoration.lineThrough : null),
              ),
              const SizedBox(height: 2),
              Text(
                session != null ? (connectMeetingSessionLine(meta) ?? '') : '${formatConnectMeetingTime(meta.scheduledAt, meta.endAt, now: now)} · ${meta.participantCount} người tham gia',
                style: const TextStyle(color: ConnectCallColors.muted, fontSize: 12),
              ),
              if (meta.orderCode != null) Text('Đơn hàng ${meta.orderCode}', style: const TextStyle(color: ConnectCallColors.muted, fontSize: 12)),
              if ((session?.minutes ?? '').isNotEmpty)
                Padding(padding: const EdgeInsets.only(top: 4), child: Text(session!.minutes!, style: const TextStyle(fontSize: 13, color: ConnectCallColors.text))),
              if (recording != null)
                TextButton(
                  style: TextButton.styleFrom(foregroundColor: ConnectCallColors.link, padding: EdgeInsets.zero, minimumSize: const Size(44, 36)),
                  onPressed: () => unawaited(launchUrl(Uri.parse(recording), mode: LaunchMode.externalApplication)),
                  child: const Text('Xem bản ghi'),
                ),
              if (meta.actionable(now))
                Wrap(
                  spacing: 4,
                  children: [
                    TextButton(
                      key: Key('meetingCardJoin_${meta.meetingId}'),
                      style: TextButton.styleFrom(foregroundColor: ConnectCallColors.link, padding: const EdgeInsets.symmetric(horizontal: 4), minimumSize: const Size(44, 40), textStyle: const TextStyle(fontWeight: FontWeight.w700)),
                      onPressed: _busy ? null : () => unawaited(_join()),
                      child: const Text('[Tham gia]'),
                    ),
                    TextButton(
                      key: Key('meetingCardCopy_${meta.meetingId}'),
                      style: TextButton.styleFrom(foregroundColor: ConnectCallColors.link, padding: const EdgeInsets.symmetric(horizontal: 4), minimumSize: const Size(44, 40), textStyle: const TextStyle(fontWeight: FontWeight.w700)),
                      onPressed: _busy ? null : () => unawaited(_copy()),
                      child: const Text('[Sao chép link]'),
                    ),
                  ],
                ),
              if (_notice != null) Text(_notice!, style: const TextStyle(color: ConnectCallColors.muted, fontSize: 12)),
            ],
          ),
        ),
      ),
    );
  }
}
