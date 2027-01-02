import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../data/api/connect_http.dart';
import '../../presentation/connect_style.dart';
import '../../presentation/customer/cx_theme.dart' show CxTopBar;
import '../data/personal_space_controller.dart';
import '../domain/personal_models.dart';
import 'personal_thread.dart';

/// Lịch cá nhân: gộp sự kiện sắp tới của MỌI nhóm cá nhân (`GET personal/events?upcoming=1`). RSVP làm trong khung chat / màn thông tin nhóm (W3).
/// Thanh trên như các màn khách (CxTopBar); icon Lucide, không emoji.
class PersonalCalendar extends StatefulWidget {
  const PersonalCalendar({super.key, required this.controller, this.embedded = false});
  final PersonalSpaceController controller;
  final bool embedded;

  @override
  State<PersonalCalendar> createState() => _PersonalCalendarState();
}

class _PersonalCalendarState extends State<PersonalCalendar> {
  PersonalSpaceController get _c => widget.controller;
  List<PersonalEventItem>? _events;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    try {
      if (!await _c.ensureSession()) {
        if (mounted) setState(() => _error = 'Chưa mở được vùng Cá nhân.');
        return;
      }
      final list = await _c.api.events(upcoming: true);
      if (mounted) setState(() => _events = list);
    } on ConnectApiException catch (e) {
      if (mounted) setState(() => _error = e.message ?? 'Không tải được lịch.');
    }
  }

  String _dateLabel(PersonalEventItem e) {
    final d = e.startAt?.toLocal();
    if (d == null) return e.timeLabel ?? '';
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(d.day)}/${two(d.month)}';
  }

  @override
  Widget build(BuildContext context) {
    final p = ConnectPalette.of(context);
    Widget body;
    if (_error != null) {
      body = Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(_error!, style: TextStyle(color: p.danger))));
    } else if (_events == null) {
      body = const Center(child: CircularProgressIndicator());
    } else if (_events!.isEmpty) {
      body = Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            BrandSlotIcon.lucide(MobileIconSlots.connectPortalCalendarEmpty, LucideIcons.calendarX, size: 38, color: p.muted),
            const SizedBox(height: 10),
            Text('Chưa có sự kiện sắp tới', style: TextStyle(color: p.muted)),
          ]),
        ),
      );
    } else {
      body = RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          key: const Key('personalCalendarList'),
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 24),
          children: [for (final e in _events!) _eventCard(p, e)],
        ),
      );
    }
    if (widget.embedded) return body;
    return Scaffold(
      backgroundColor: p.bg,
      appBar: const CxTopBar(key: Key('personalCalendarBar'), title: 'Lịch'),
      body: body,
    );
  }

  Widget _eventCard(ConnectPalette p, PersonalEventItem e) {
    Widget line(String slot, IconData icon, String text, {Color? color, FontWeight? weight}) => Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        children: [
          BrandSlotIcon.lucide(slot, icon, size: 15, color: p.muted),
          const SizedBox(width: 6),
          Expanded(child: Text(text, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: color ?? p.ink, fontSize: 13.5, fontWeight: weight))),
        ],
      ),
    );
    return Container(
      key: Key('event_${e.id}'),
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 6),
      decoration: BoxDecoration(color: p.card, borderRadius: BorderRadius.circular(14), border: Border.all(color: p.line)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(e.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w800, color: p.ink, fontSize: 15)),
          line(MobileIconSlots.connectPortalCalendarDate, LucideIcons.calendar, _dateLabel(e), weight: FontWeight.w600),
          // Giờ một dòng riêng (icon giờ); sự kiện chưa có ngày thì giờ đã nằm ở dòng ngày.
          if (e.startAt != null && (e.timeLabel ?? '').isNotEmpty) line(MobileIconSlots.connectPortalCalendarTime, LucideIcons.clock, e.timeLabel!),
          if ((e.location ?? '').isNotEmpty) line(MobileIconSlots.connectPortalCalendarPlace, LucideIcons.mapPin, e.location!, color: p.muted),
          Row(
            children: [
              BrandSlotIcon.lucide(MobileIconSlots.connectPortalCalendarGroup, LucideIcons.usersRound, size: 15, color: p.muted),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  e.goingCount > 0 ? '${e.groupTitle} · ${e.goingCount} tham gia' : e.groupTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: p.muted, fontSize: 12.5),
                ),
              ),
              TextButton(
                key: Key('eventOpen_${e.id}'),
                style: TextButton.styleFrom(minimumSize: const Size(48, 40), textStyle: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, fontFamily: p.family)),
                onPressed: () => openPersonalConversation(context, _c, e.conversationId, fallbackTitle: e.groupTitle),
                child: const Text('Mở nhóm'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
