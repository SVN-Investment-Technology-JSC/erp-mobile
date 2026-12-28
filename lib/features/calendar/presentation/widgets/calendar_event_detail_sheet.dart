import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:power_quality_analysis/features/call/domain/meeting_logic.dart';
import 'package:power_quality_analysis/features/call/presentation/call_service.dart';
import '../../data/calendar_service.dart';
import '../../domain/calendar_models.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

class CalendarEventDetailSheet extends StatefulWidget {
  final CalendarEvent event;
  final String? occurrenceStart;
  /// Người đang xem: tô nút phản hồi theo phản hồi của họ trong danh sách tham dự (API không trả `myResponse`).
  final String? selfUserId;
  final bool canEdit;
  final bool canDelete;
  final CalendarService service;
  final VoidCallback onEdit;
  final VoidCallback onChanged;

  const CalendarEventDetailSheet({
    super.key,
    required this.event,
    this.occurrenceStart,
    this.selfUserId,
    required this.canEdit,
    required this.canDelete,
    required this.service,
    required this.onEdit,
    required this.onChanged,
  });

  @override
  State<CalendarEventDetailSheet> createState() => _CalendarEventDetailSheetState();
}

class _CalendarEventDetailSheetState extends State<CalendarEventDetailSheet> {
  late CalendarEvent _event;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _event = widget.event;
  }

  Future<void> _respond(String response) async {
    setState(() => _submitting = true);
    try {
      await widget.service.respondEvent(_event.id, response);
      final refreshed = await widget.service.getEvent(_event.id);
      if (!mounted) return;
      setState(() {
        _event = refreshed;
        _submitting = false;
      });
      widget.onChanged();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Đã phản hồi: ${_responseLabel(response)}'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', '')), behavior: SnackBarBehavior.floating),
      );
    }
  }

  Future<void> _confirmDelete() async {
    String? occurrenceToDelete;
    if (_event.recurrence.isRecurring && widget.occurrenceStart != null && widget.occurrenceStart!.isNotEmpty) {
      final choice = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Xoá lịch lặp', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          content: const Text('Bạn muốn xoá chỉ lần lặp này hay toàn bộ chuỗi lịch?'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Huỷ')),
            OutlinedButton(onPressed: () => Navigator.pop(ctx, 'single'), child: const Text('Chỉ lần này')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: WebPalette.danger500, foregroundColor: Colors.white),
              onPressed: () => Navigator.pop(ctx, 'all'),
              child: const Text('Cả chuỗi'),
            ),
          ],
        ),
      );
      if (choice == null) return;
      if (choice == 'single') occurrenceToDelete = widget.occurrenceStart;
    } else {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Xoá sự kiện', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          content: Text('Bạn có chắc muốn xoá "${_event.title}"?'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Huỷ')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: WebPalette.danger500, foregroundColor: Colors.white),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Xoá'),
            ),
          ],
        ),
      );
      if (ok != true) return;
    }

    setState(() => _submitting = true);
    try {
      await widget.service.deleteEvent(_event.id, occurrenceStart: occurrenceToDelete);
      if (!mounted) return;
      widget.onChanged();
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Đã xoá lịch'), behavior: SnackBarBehavior.floating),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', '')), behavior: SnackBarBehavior.floating),
      );
    }
  }

  /// Lịch lặp: hiện ngày của lần đang mở (không phải lần đầu tiên của chuỗi), giữ nguyên thời lượng.
  ({DateTime start, DateTime end}) _shownRange() {
    final s = _event.startAt.toLocal();
    final e = _event.endAt.toLocal();
    final occ = DateTime.tryParse(widget.occurrenceStart ?? '');
    if (occ == null) return (start: s, end: e);
    final occStart = occ.toLocal();
    return (start: occStart, end: occStart.add(e.difference(s)));
  }

  Future<void> _openOnlineLink(String url) async {
    // Link phòng họp của hệ thống (/meet/<mã>): mở màn họp ngay trong app như khi bấm từ thông báo/chat.
    final code = parseMeetingCode(url);
    if (code != null) {
      unawaited(CallService.instance.openMeeting(code, knownTitle: _event.title));
      return;
    }
    final uri = Uri.tryParse(url);
    final ok = uri != null && (uri.scheme == 'http' || uri.scheme == 'https') && await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Không mở được đường dẫn họp'), behavior: SnackBarBehavior.floating),
      );
    }
  }

  String _reminderLabel(List<int> minutes) {
    String one(int m) {
      if (m <= 0) return 'Khi bắt đầu';
      if (m % 1440 == 0) return 'Trước ${m ~/ 1440} ngày';
      if (m % 60 == 0) return 'Trước ${m ~/ 60} giờ';
      return 'Trước $m phút';
    }
    final sorted = minutes.toSet().toList()..sort();
    return sorted.map(one).join(', ');
  }

  String _formatDateRange() {
    final range = _shownRange();
    final s = range.start;
    var e = range.end;
    if (_event.allDay && e.hour == 0 && e.minute == 0 && e.second == 0) {
      final adj = e.subtract(const Duration(minutes: 1));
      if (!adj.isBefore(s)) e = adj;
    }
    final dFmt = DateFormat('dd/MM/yyyy');
    final dtFmt = DateFormat('dd/MM/yyyy HH:mm');
    final tFmt = DateFormat('HH:mm');
    if (_event.allDay) {
      if (dFmt.format(s) == dFmt.format(e)) return '${dFmt.format(s)} (Cả ngày)';
      return '${dFmt.format(s)} → ${dFmt.format(e)} (Cả ngày)';
    }
    if (dFmt.format(s) == dFmt.format(e)) {
      return '${dFmt.format(s)} • ${tFmt.format(s)} - ${tFmt.format(e)}';
    }
    return '${dtFmt.format(s)} → ${dtFmt.format(e)}';
  }

  String _responseLabel(String resp) {
    switch (resp.toUpperCase()) {
      case 'ACCEPTED':
        return 'Tham gia';
      case 'DECLINED':
        return 'Từ chối';
      case 'TENTATIVE':
        return 'Có thể';
      default:
        return 'Chờ phản hồi';
    }
  }

  Color _responseColor(String resp) {
    switch (resp.toUpperCase()) {
      case 'ACCEPTED':
        return WebPalette.success600X059669;
      case 'DECLINED':
        return WebPalette.danger500;
      case 'TENTATIVE':
        return WebPalette.warning600Xd97706;
      default:
        return WebPalette.neutral500;
    }
  }

  @override
  Widget build(BuildContext context) {
    final hosts = _event.participants.where((p) => p.role == 'HOST').toList();
    final supports = _event.participants.where((p) => p.role == 'SUPPORT').toList();
    final attendees = _event.participants.where((p) => p.role == 'ATTENDEE').toList();

    return DraggableScrollableSheet(
      initialChildSize: 0.72,
      minChildSize: 0.45,
      maxChildSize: 0.94,
      expand: false,
      builder: (context, scrollCtrl) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: Column(
          children: [
            const SizedBox(height: 10),
            Container(width: 40, height: 4, decoration: BoxDecoration(color: WebPalette.neutral300, borderRadius: BorderRadius.circular(2))),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
              child: Row(
                children: [
                  Container(width: 12, height: 12, decoration: BoxDecoration(color: _event.color, shape: BoxShape.circle)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _event.title,
                      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: WebPalette.neutral900),
                    ),
                  ),
                  if (widget.canEdit || _event.canEdit)
                    IconButton(
                      icon: BrandSlotIcon.lucide(MobileIconSlots.calendarEventEdit, LucideIcons.pencil, size: 20, color: WebPalette.info500),
                      tooltip: 'Chỉnh sửa',
                      onPressed: _submitting ? null : widget.onEdit,
                    ),
                  if (widget.canDelete || _event.canDelete)
                    IconButton(
                      icon: BrandSlotIcon.lucide(MobileIconSlots.calendarEventDelete, LucideIcons.trash2, size: 20, color: WebPalette.danger500),
                      tooltip: 'Xoá',
                      onPressed: _submitting ? null : _confirmDelete,
                    ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: ListView(
                controller: scrollCtrl,
                padding: const EdgeInsets.all(16),
                children: [
                  _infoRow(LucideIcons.clock, 'Thời gian', _formatDateRange(), slot: MobileIconSlots.calendarEventTime),
                  if (_event.eventTypeName != null && _event.eventTypeName!.isNotEmpty)
                    _infoRow(LucideIcons.tag, 'Loại lịch', _event.eventTypeName!, slot: MobileIconSlots.calendarEventType),
                  if (_event.isOnline && (_event.onlineUrl ?? '').isNotEmpty) _onlineRow(_event.onlineUrl!),
                  if (_event.roomName != null && _event.roomName!.isNotEmpty)
                    _infoRow(LucideIcons.doorOpen, 'Phòng họp', _event.roomName!, slot: MobileIconSlots.calendarEventRoom),
                  if (_event.location != null && _event.location!.isNotEmpty)
                    _infoRow(LucideIcons.mapPin, 'Địa điểm', _event.location!, slot: MobileIconSlots.calendarEventLocation),
                  if (_event.recurrence.isRecurring)
                    _infoRow(LucideIcons.repeat, 'Lặp lại', _event.recurrence.detailVietnamese, slot: MobileIconSlots.calendarEventRecurrence),
                  if (_event.reminderMinutesList.isNotEmpty)
                    _infoRow(LucideIcons.bell, 'Nhắc', _reminderLabel(_event.reminderMinutesList)),
                  if (_event.isPrivate || _event.isAnonymous)
                    _infoRow(
                      LucideIcons.lock,
                      'Hiển thị',
                      [if (_event.isPrivate) 'Riêng tư', if (_event.isAnonymous) 'Ẩn danh'].join(' • '),
                      slot: MobileIconSlots.calendarEventVisibility,
                    ),
                  if (_event.description != null && _event.description!.trim().isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: WebPalette.neutral50,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: WebPalette.neutral200),
                      ),
                      child: Text(_event.description!, style: const TextStyle(fontSize: 13.5, color: WebPalette.neutral700, height: 1.4)),
                    ),
                  ],
                  const SizedBox(height: 14),
                  if (hosts.isNotEmpty) _roleSection('Chủ trì', hosts),
                  if (supports.isNotEmpty) _roleSection('Hỗ trợ', supports),
                  if (attendees.isNotEmpty) _roleSection('Tham gia', attendees),
                ],
              ),
            ),
            // RSVP Action Bar
            Container(
              padding: EdgeInsets.fromLTRB(16, 10, 16, MediaQuery.of(context).padding.bottom + 12),
              decoration: const BoxDecoration(
                color: WebPalette.neutral50,
                border: Border(top: BorderSide(color: WebPalette.neutral200)),
              ),
              child: Row(
                children: [
                  Expanded(child: _rsvpButton('ACCEPTED', 'Tham gia', WebPalette.success600X059669)),
                  const SizedBox(width: 8),
                  Expanded(child: _rsvpButton('TENTATIVE', 'Có thể', WebPalette.warning600Xd97706)),
                  const SizedBox(width: 8),
                  Expanded(child: _rsvpButton('DECLINED', 'Từ chối', WebPalette.danger500)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _infoRow(IconData icon, String label, String value, {String? slot}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          BrandSlotIcon.lucide(slot, icon, size: 18, color: WebPalette.neutral500),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral500)),
                const SizedBox(height: 2),
                Text(value, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: WebPalette.neutral900)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _onlineRow(String url) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(LucideIcons.video, size: 18, color: WebPalette.neutral500),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Họp trực tuyến', style: TextStyle(fontSize: 11.5, color: WebPalette.neutral500)),
                const SizedBox(height: 2),
                InkWell(
                  onTap: () => _openOnlineLink(url),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('Mở đường dẫn họp', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: WebPalette.info600X0ea5e9)),
                      const SizedBox(width: 4),
                      Icon(LucideIcons.externalLink, size: 14, color: WebPalette.info600X0ea5e9),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _roleSection(String title, List<CalendarParticipant> list) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('$title (${list.length})', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: WebPalette.neutral700)),
          const SizedBox(height: 6),
          ...list.map((p) => Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 13,
                      backgroundColor: WebPalette.neutral200,
                      child: Text(
                        p.fullName.isNotEmpty ? p.fullName[0].toUpperCase() : '?',
                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: WebPalette.neutral700),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(child: Text(p.fullName, style: const TextStyle(fontSize: 13, color: WebPalette.neutral900))),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: _responseColor(p.response).withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        _responseLabel(p.response),
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: _responseColor(p.response)),
                      ),
                    ),
                  ],
                ),
              )),
        ],
      ),
    );
  }

  Widget _rsvpButton(String value, String label, Color color) {
    final active = _event.responseOf(widget.selfUserId) == value;
    return ElevatedButton(
      onPressed: _submitting ? null : () => _respond(value),
      style: ElevatedButton.styleFrom(
        elevation: 0,
        backgroundColor: active ? color : Colors.white,
        foregroundColor: active ? Colors.white : color,
        side: BorderSide(color: color),
        padding: const EdgeInsets.symmetric(vertical: 10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      child: Text(label, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
    );
  }
}
