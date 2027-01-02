import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/lifecycle/polling_controller.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';

import '../../../../core/theme/web_theme/connect_customer_palette.dart';
import '../../../chat/presentation/widgets/components/chat_info_kit.dart';

import '../../data/api/connect_w3_api.dart';
import '../../domain/connect_w3_models.dart';
import '../connect_icon_names.dart';
import 'connect_w3_look.dart';

/// Nội dung thẻ sự kiện (màn 22): tên (icon loại), ngày · giờ, địa điểm, "Tạo bởi Hùng · Nhắc trước 1 ngày", số trả lời (Tham gia · Có thể · Không) +
/// nút gọn Tham gia / Có thể / Không (đang chọn thì tô); sinh nhật nền hồng "Lặp hàng năm · nhắc trước 3 ngày", "Gom quà: 12/32 đã góp" + "Tôi đã góp".
/// Icon Lucide, không emoji, không dấu ngoặc. Dùng trong chat, lịch nhóm, chi tiết sự kiện.
class ConnectGroupEventCardView extends StatelessWidget {
  const ConnectGroupEventCardView({super.key, required this.side, required this.event, this.onRsvp, this.onContribute, this.busy = false});

  final ConnectW3Side side;
  final ConnectGroupEventView event;
  final ValueChanged<String?>? onRsvp;
  final ValueChanged<bool>? onContribute;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final l = W3Look.of(context, side);
    final e = event;
    final pink = e.isBirthday;
    final day = ConnectGroupEventView.dayOf(e.nextDay);
    final sub = pink
        ? [if (e.repeatYearly) 'Lặp hàng năm', if (e.reminderLabel != null) 'nhắc ${e.reminderLabel}'].join(' · ')
        : ['Tạo bởi ${connectShortName(e.createdBy.name)}', if (e.reminderLabel != null) 'Nhắc ${e.reminderLabel}', if (e.repeatYearly) 'Lặp hàng năm'].join(' · ');
    Widget line(String slot, IconData icon, Widget text) => Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [BrandSlotIcon.lucide(l.customer ? slot : null, icon, size: 14, color: l.muted), const SizedBox(width: 6), Expanded(child: text)],
      ),
    );
    return W3Card(
      key: Key('eventCard_${e.id}'),
      side: side,
      pink: pink,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text.rich(TextSpan(children: [
            TextSpan(
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
              children: [
                ...connectIconPrefixSpans(e.icon, size: 15),
                TextSpan(text: e.title),
              ],
            ),
            if (pink) TextSpan(text: ' · $day'),
            if (e.isCancelled) TextSpan(text: ' (đã huỷ)', style: l.mutedStyle),
          ])),
          if (!pink)
            line(
              MobileIconSlots.connectPortalCalendarDate,
              LucideIcons.calendar,
              Text.rich(TextSpan(children: [
                TextSpan(text: day, style: const TextStyle(fontWeight: FontWeight.w700)),
                if ((e.timeLabel ?? '').isNotEmpty) TextSpan(text: ' · ${e.timeLabel}'),
              ])),
            ),
          if ((e.place ?? '').isNotEmpty) line(MobileIconSlots.connectPortalCalendarPlace, LucideIcons.mapPin, Text(e.place!)),
          if (sub.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text(sub, style: l.mutedStyle)),
          if (e.rsvpEnabled && !e.isCancelled) ...[
            const SizedBox(height: 8),
            Text.rich(
              key: const Key('eventRsvpCounts'),
              TextSpan(children: [
                TextSpan(
                  style: const TextStyle(fontWeight: FontWeight.w700),
                  children: [
                    ...connectIconPrefixSpans(connectRsvpLabels['yes']!.icon, size: 15),
                    TextSpan(text: '${connectRsvpLabels['yes']!.label} ${e.rsvpYes}'),
                  ],
                ),
                const TextSpan(text: ' · '),
                ...connectIconPrefixSpans(connectRsvpLabels['maybe']!.icon, size: 15),
                TextSpan(text: '${connectRsvpLabels['maybe']!.label} ${e.rsvpMaybe}'),
                const TextSpan(text: ' · '),
                ...connectIconPrefixSpans(connectRsvpLabels['no']!.icon, size: 15),
                TextSpan(text: '${connectRsvpLabels['no']!.label} ${e.rsvpNo}'),
              ]),
            ),
            if (onRsvp != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final r in connectRsvps)
                      W3Chip(
                        key: Key('eventRsvp_${e.id}_$r'),
                        side: side,
                        selected: e.myRsvp == r,
                        label: connectRsvpLabels[r]!.label,
                        onPressed: busy ? null : () => onRsvp!(e.myRsvp == r ? null : r),
                      ),
                  ],
                ),
              ),
          ],
          if (e.contributionEnabled && !e.isCancelled)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      BrandSlotIcon.lucide(MobileIconSlots.connectGroupEventGift, LucideIcons.gift, size: 14, color: l.muted),
                      const SizedBox(width: 6),
                      Text('Gom quà: ${e.contributionCount}/${e.contributionTotal} đã góp', key: const Key('eventContribution')),
                    ],
                  ),
                  if (onContribute != null)
                    W3Chip(
                      key: Key('eventContribute_${e.id}'),
                      side: side,
                      selected: e.myContribution,
                      label: e.myContribution ? 'Bỏ đánh dấu' : 'Tôi đã góp',
                      onPressed: busy ? null : () => onContribute!(!e.myContribution),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Thẻ sự kiện trong khung chat (tin hệ thống `{type: 'group.event', eventId}`): tự tải, RSVP, góp quà; làm mới mỗi phút (người khác trả lời).
/// Chưa tải được thì hiện chữ dự phòng của tin ([fallback]).
/// MỘT nhịp làm mới chung cho mọi thẻ sự kiện đang hiện (thay cho mỗi thẻ một hẹn giờ): chạy khi có ít nhất một thẻ, dừng khi hết thẻ; app ở nền
/// thì tạm dừng ([PollingController]).
class ConnectEventCardTicker {
  ConnectEventCardTicker._();

  static Duration interval = const Duration(minutes: 1);
  static final Set<VoidCallback> _cards = {};
  static PollingController? _poll;

  /// Số thẻ đang nghe (test).
  @visibleForTesting
  static int get listeners => _cards.length;

  /// Có hẹn giờ đang chạy không (test).
  @visibleForTesting
  static bool get running => _poll != null;

  static void add(VoidCallback onTick) {
    _cards.add(onTick);
    _poll ??= PollingController(
      name: 'connect_w3_event_card',
      interval: interval,
      onTick: () {
        for (final f in List.of(_cards)) {
          f();
        }
      },
    )..start();
  }

  static void remove(VoidCallback onTick) {
    _cards.remove(onTick);
    if (_cards.isEmpty) {
      _poll?.dispose();
      _poll = null;
    }
  }
}

class ConnectGroupEventCard extends StatefulWidget {
  const ConnectGroupEventCard({super.key, required this.api, required this.conversationId, required this.eventId, required this.fallback});

  final ConnectGroupW3Api api;
  final String conversationId;
  final String eventId;
  final String fallback;

  @override
  State<ConnectGroupEventCard> createState() => _ConnectGroupEventCardState();
}

class _ConnectGroupEventCardState extends State<ConnectGroupEventCard> {
  ConnectGroupEventView? _event;
  String? _error;
  bool _busy = false;
  @override
  void initState() {
    super.initState();
    _load();
    ConnectEventCardTicker.add(_tick);
  }

  void _tick() => unawaited(_load());

  @override
  void dispose() {
    ConnectEventCardTicker.remove(_tick);
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final e = await widget.api.event(widget.conversationId, widget.eventId);
      if (mounted) {
        setState(() {
          _event = e;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = connectW3ErrorText(e, 'Không tải được sự kiện.'));
    }
  }

  Future<void> _act(Future<ConnectGroupEventView> Function() work) async {
    setState(() => _busy = true);
    try {
      final e = await work();
      if (mounted) setState(() => _event = e);
    } catch (e) {
      if (mounted) setState(() => _error = connectW3ErrorText(e, 'Không lưu được.'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final side = widget.api.side;
    final e = _event;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (e != null)
            ConnectGroupEventCardView(
              side: side,
              event: e,
              busy: _busy,
              onRsvp: (r) => _act(() => widget.api.rsvp(widget.conversationId, widget.eventId, r)),
              onContribute: (v) => _act(() => widget.api.contribute(widget.conversationId, widget.eventId, v)),
            )
          else
            W3Card(side: side, child: Text(widget.fallback.isEmpty ? 'Sự kiện' : widget.fallback, key: const Key('eventFallback'))),
          if (_error != null && e != null) W3Message(side: side, text: _error!, error: true),
        ],
      ),
    );
  }
}

/// Mở màn 23 "Sự kiện mới" (hoặc "Sửa sự kiện" khi có [initial]). Trả sự kiện đã lưu.
Future<ConnectGroupEventView?> showConnectGroupEventForm(BuildContext context, {required ConnectGroupW3Api api, required String conversationId, ConnectGroupEventView? initial}) =>
    pushW3Screen<ConnectGroupEventView>(context, ConnectGroupEventFormScreen(api: api, conversationId: conversationId, initial: initial));

/// Màn 23 "Sự kiện mới" / "Sửa sự kiện": Loại (🎂 Sinh nhật / 🤝 Gặp mặt / 🍽 Tiệc / ✈ Du lịch / ＋ Khác), Tên sự kiện, Ngày, Thời gian ("Buổi sáng – 08:30"), Địa điểm,
/// Lặp hàng năm, Cho phép RSVP, "Nhắc: trước 1 ngày & 1 giờ", Gom quỹ / chia tiền (chỉ đánh dấu ai đã góp, ứng dụng không giữ hay chuyển tiền). Nút "Đăng" / "Lưu".
class ConnectGroupEventFormScreen extends StatefulWidget {
  const ConnectGroupEventFormScreen({super.key, required this.api, required this.conversationId, this.initial, this.pickDate});

  final ConnectGroupW3Api api;
  final String conversationId;
  final ConnectGroupEventView? initial;

  /// Chọn ngày (thay được khi test); mặc định lịch của hệ thống.
  final Future<DateTime?> Function(BuildContext context, DateTime initial)? pickDate;

  @override
  State<ConnectGroupEventFormScreen> createState() => _ConnectGroupEventFormScreenState();
}

class _ConnectGroupEventFormScreenState extends State<ConnectGroupEventFormScreen> {
  late String _type = widget.initial?.type ?? 'birthday';
  late final _title = TextEditingController(text: widget.initial?.title ?? '');
  late String _date = widget.initial?.date ?? '';
  late final _time = TextEditingController(text: widget.initial?.timeLabel ?? '');
  late final _place = TextEditingController(text: widget.initial?.place ?? '');
  late bool _repeatYearly = widget.initial?.repeatYearly ?? true;
  late bool _rsvp = widget.initial?.rsvpEnabled ?? true;
  late bool _remind = widget.initial == null || widget.initial!.reminderMinutes.isNotEmpty;
  late String _preset = widget.initial == null ? connectEventReminderPresets.first.key : connectReminderPresetOf(widget.initial!.reminderMinutes);
  late bool _contribution = widget.initial?.contributionEnabled ?? false;
  bool _busy = false;
  String? _error;

  ConnectW3Side get _side => widget.api.side;
  bool get _editing => widget.initial != null;
  bool get _canSave => !_busy && _title.text.trim().isNotEmpty && _date.isNotEmpty;

  @override
  void initState() {
    super.initState();
    _title.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _title.dispose();
    _time.dispose();
    _place.dispose();
    super.dispose();
  }

  static String _ymd(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  static String _dmy(String ymd) => ymd.length >= 10 ? '${ymd.substring(8, 10)}/${ymd.substring(5, 7)}/${ymd.substring(0, 4)}' : ymd;

  Future<void> _chooseDate() async {
    final now = DateTime.now();
    final initial = DateTime.tryParse(_date) ?? now;
    final picked = await (widget.pickDate ?? (ctx, init) => showDatePicker(context: ctx, initialDate: init, firstDate: DateTime(now.year - 100), lastDate: DateTime(now.year + 10)))(context, initial);
    if (picked != null && mounted) setState(() => _date = _ymd(picked));
  }

  Future<void> _save() async {
    if (!_canSave) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    final body = SaveGroupEventBody(
      type: _type,
      title: _title.text.trim(),
      date: _date,
      timeLabel: _time.text.trim().isEmpty ? null : _time.text.trim(),
      place: _place.text.trim().isEmpty ? null : _place.text.trim(),
      repeatYearly: _repeatYearly,
      rsvpEnabled: _rsvp,
      reminderMinutes: _remind ? connectEventReminderPresets.firstWhere((p) => p.key == _preset, orElse: () => connectEventReminderPresets.first).minutes : const [],
      contributionEnabled: _contribution,
    );
    try {
      final saved = _editing ? await widget.api.updateEvent(widget.conversationId, widget.initial!.id, body) : await widget.api.createEvent(widget.conversationId, body);
      if (mounted) Navigator.of(context).pop(saved);
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = connectW3ErrorText(e, 'Không lưu được sự kiện.');
          _busy = false;
        });
      }
    }
  }

  Widget _label(String text) => Padding(padding: const EdgeInsets.only(top: 10, bottom: 4), child: Text(text, style: W3Look.of(context, _side).bodyStyle.copyWith(fontSize: 13)));

  @override
  Widget build(BuildContext context) {
    final l = W3Look.of(context, _side);
    return W3Scaffold(
      side: _side,
      title: _editing ? 'Sửa sự kiện' : 'Sự kiện mới',
      action: _busy ? 'Đang đăng…' : (_editing ? 'Lưu' : 'Đăng'),
      actionKey: const Key('eventSave'),
      onAction: _canSave ? _save : null,
      children: [
        _label('Loại'),
        Wrap(
          spacing: 5,
          runSpacing: 5,
          children: [
            for (final t in connectGroupEventTypes)
              ChoiceChip(
                key: Key('eventType_$t'),
                label: Text.rich(
                  TextSpan(children: [
                    ...connectIconPrefixSpans(connectGroupEventTypeLabels[t]!.icon, size: 13, color: _type == t ? W3Look.tagBlueText : W3Look.tagGreenText),
                    TextSpan(text: connectGroupEventTypeLabels[t]!.label),
                  ]),
                  style: TextStyle(fontSize: 12.5, color: _type == t ? W3Look.tagBlueText : W3Look.tagGreenText),
                ),
                selected: _type == t,
                showCheckmark: false,
                selectedColor: W3Look.tagBlueBg,
                backgroundColor: W3Look.tagGreenBg,
                side: BorderSide.none,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                materialTapTargetSize: MaterialTapTargetSize.padded,
                onSelected: (_) => setState(() {
                  _type = t;
                  if (!_editing) _repeatYearly = t == 'birthday';
                }),
              ),
          ],
        ),
        _label('Tên sự kiện'),
        TextField(key: const Key('eventTitle'), controller: _title, maxLength: 160, style: l.bodyStyle, decoration: l.input('Gặp mặt lớp 12A').copyWith(counterText: '')),
        _label('Ngày'),
        InkWell(
          key: const Key('eventDate'),
          onTap: _chooseDate,
          child: InputDecorator(
            decoration: l.input('dd/mm/yyyy').copyWith(suffixIcon: Icon(LucideIcons.calendar, size: 18, color: l.muted)),
            isEmpty: _date.isEmpty,
            child: Text(_date.isEmpty ? '' : _dmy(_date), style: l.bodyStyle),
          ),
        ),
        _label('Thời gian'),
        TextField(key: const Key('eventTime'), controller: _time, maxLength: 60, style: l.bodyStyle, decoration: l.input('Buổi sáng – 08:30').copyWith(counterText: '')),
        _label('Địa điểm'),
        TextField(key: const Key('eventPlace'), controller: _place, maxLength: 200, style: l.bodyStyle, decoration: l.input('Nhà hàng Hương Sen, Q.1').copyWith(counterText: '')),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(child: W3Check(key: const Key('eventRepeat'), side: _side, checked: _repeatYearly, label: 'Lặp hàng năm', onChanged: (v) => setState(() => _repeatYearly = v))),
            Expanded(child: W3Check(key: const Key('eventRsvpEnabled'), side: _side, checked: _rsvp, label: 'Cho phép RSVP', onChanged: (v) => setState(() => _rsvp = v))),
          ],
        ),
        Row(
          children: [
            W3Check(key: const Key('eventRemind'), side: _side, checked: _remind, onChanged: (v) => setState(() => _remind = v)),
            Text('Nhắc: ', style: l.bodyStyle),
            W3Select<String>(
              key: const Key('eventRemindPreset'),
              side: _side,
              value: _preset,
              options: [for (final p in connectEventReminderPresets) p.key],
              labelOf: (k) => connectEventReminderPresets.firstWhere((p) => p.key == k).label,
              onChanged: _remind ? (k) => setState(() => _preset = k) : null,
            ),
          ],
        ),
        W3Check(key: const Key('eventContributionEnabled'), side: _side, checked: _contribution, label: 'Gom quỹ / chia tiền', onChanged: (v) => setState(() => _contribution = v)),
        if (_contribution) Text('Mỗi người tự đánh dấu “đã góp”; ứng dụng không giữ hay chuyển tiền.', style: l.mutedStyle),
        const SizedBox(height: 8),
        Text('Sự kiện hiện ở lịch nhóm của từng thành viên; nhắc được gửi tới mọi thành viên (trừ người trả lời “Không”).', style: l.mutedStyle),
        if (_error != null) W3Message(side: _side, text: _error!, error: true),
      ],
    );
  }
}

/// Mở lịch nhóm.
Future<void> showConnectGroupCalendar(BuildContext context, {required ConnectGroupW3Api api, required String conversationId, required String groupTitle, required bool canCreate}) =>
    pushW3Screen<void>(context, ConnectGroupCalendarScreen(api: api, conversationId: conversationId, groupTitle: groupTitle, canCreate: canCreate));

/// Lịch nhóm: sự kiện sắp tới (gần nhất trước), RSVP ngay trên thẻ, "＋ Tạo sự kiện mới", sửa/huỷ (người tạo, trưởng/phó).
/// Nhân viên quản lý nhóm (`group-meta.canManage`) cũng tạo được dù không phải thành viên quản trị.
class ConnectGroupCalendarScreen extends StatefulWidget {
  const ConnectGroupCalendarScreen({super.key, required this.api, required this.conversationId, required this.groupTitle, required this.canCreate});

  final ConnectGroupW3Api api;
  final String conversationId;
  final String groupTitle;
  final bool canCreate;

  @override
  State<ConnectGroupCalendarScreen> createState() => _ConnectGroupCalendarScreenState();
}

class _ConnectGroupCalendarScreenState extends State<ConnectGroupCalendarScreen> {
  List<ConnectGroupEventView>? _events;
  String? _error;
  bool _manage = false;
  bool _archived = false;

  ConnectW3Side get _side => widget.api.side;

  @override
  void initState() {
    super.initState();
    _load();
    widget.api.meta(widget.conversationId).then((m) {
      if (mounted) {
        setState(() {
          _manage = m.canManage;
          _archived = m.archivedAt != null;
        });
      }
    }).catchError((_) {});
  }

  Future<void> _load() async {
    try {
      final list = await widget.api.events(widget.conversationId, upcoming: true);
      if (mounted) {
        setState(() {
          _events = list;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = connectW3ErrorText(e, 'Không tải được lịch nhóm.'));
    }
  }

  void _replace(ConnectGroupEventView next) => setState(() => _events = [for (final e in _events ?? const <ConnectGroupEventView>[]) e.id == next.id ? next : e]);

  Future<void> _act(Future<ConnectGroupEventView> Function() work) async {
    try {
      _replace(await work());
    } catch (e) {
      if (mounted) setState(() => _error = connectW3ErrorText(e, 'Không lưu được.'));
    }
  }

  Future<void> _edit([ConnectGroupEventView? e]) async {
    final saved = await showConnectGroupEventForm(context, api: widget.api, conversationId: widget.conversationId, initial: e);
    if (saved != null) await _load();
  }

  Future<void> _cancel(ConnectGroupEventView e) async {
    try {
      await widget.api.cancelEvent(widget.conversationId, e.id);
      await _load();
    } catch (err) {
      if (mounted) setState(() => _error = connectW3ErrorText(err, 'Không huỷ được.'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = W3Look.of(context, _side);
    final events = _events;
    final canCreate = !_archived && (widget.canCreate || _manage);
    return W3Scaffold(
      side: _side,
      title: widget.groupTitle,
      children: [
        if (events == null && _error == null) Center(child: Padding(padding: const EdgeInsets.all(24), child: Text('Đang tải…', style: l.mutedStyle))),
        if (events != null && events.isEmpty) Padding(padding: const EdgeInsets.symmetric(vertical: 12), child: Text('Chưa có sự kiện sắp tới.', key: const Key('calendarEmpty'), style: l.mutedStyle)),
        for (final e in events ?? const <ConnectGroupEventView>[]) ...[
          ConnectGroupEventCardView(
            side: _side,
            event: e,
            onRsvp: (r) => _act(() => widget.api.rsvp(widget.conversationId, e.id, r)),
            onContribute: (v) => _act(() => widget.api.contribute(widget.conversationId, e.id, v)),
          ),
          if (e.canEdit)
            Wrap(children: [
              W3TextButton(key: Key('eventEdit_${e.id}'), side: _side, label: 'Sửa', onPressed: () => _edit(e)),
              W3TextButton(key: Key('eventCancel_${e.id}'), side: _side, danger: true, label: 'Huỷ sự kiện', onPressed: () => _cancel(e)),
            ]),
        ],
        if (_error != null) W3Message(side: _side, text: _error!, error: true),
        if (canCreate) W3Button(key: const Key('calendarCreate'), side: _side, label: '＋ Tạo sự kiện mới', onPressed: () => _edit()),
      ],
    );
  }
}

/// Khối "Lịch" trong màn thông tin nhóm (02/01/2027: lịch, sự kiện đưa vào màn thông tin, không để giữa khung chat): tối đa [max] sự kiện sắp tới,
/// mỗi sự kiện MỘT dòng gọn (ô ngày, tên, giờ, mình đã trả lời gì), bấm mở chi tiết (RSVP, sửa / huỷ); "Tạo sự kiện", "Xem lịch nhóm".
/// Nguồn chưa có sự kiện nhóm: ẩn cả khối.
class ConnectGroupEventsInfoCard extends StatefulWidget {
  const ConnectGroupEventsInfoCard({super.key, required this.api, required this.conversationId, required this.groupTitle, this.canCreate = true, this.max = 3});

  final ConnectGroupW3Api api;
  final String conversationId;
  final String groupTitle;
  final bool canCreate;
  final int max;

  @override
  State<ConnectGroupEventsInfoCard> createState() => _ConnectGroupEventsInfoCardState();
}

class _ConnectGroupEventsInfoCardState extends State<ConnectGroupEventsInfoCard> {
  List<ConnectGroupEventView>? _events;
  bool _hidden = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final list = await widget.api.events(widget.conversationId, upcoming: true);
      if (mounted) setState(() => _events = [for (final e in list) if (!e.isCancelled) e]);
    } catch (_) {
      if (mounted) setState(() => _hidden = true);
    }
  }

  Future<void> _create() async {
    final saved = await showConnectGroupEventForm(context, api: widget.api, conversationId: widget.conversationId);
    if (saved != null) await _load();
  }

  Future<void> _all() async {
    await showConnectGroupCalendar(context, api: widget.api, conversationId: widget.conversationId, groupTitle: widget.groupTitle, canCreate: widget.canCreate);
    await _load();
  }

  Future<void> _open(ConnectGroupEventView e) async {
    await pushW3Screen<void>(context, ConnectGroupEventDetailScreen(api: widget.api, conversationId: widget.conversationId, event: e));
    await _load();
  }

  static const _months = ['Th1', 'Th2', 'Th3', 'Th4', 'Th5', 'Th6', 'Th7', 'Th8', 'Th9', 'Th10', 'Th11', 'Th12'];

  Widget _row(ConnectGroupEventView e) {
    final l = W3Look.of(context, widget.api.side);
    final ymd = e.nextDay;
    final dd = ymd.length >= 10 ? ymd.substring(8, 10) : '';
    final mm = ymd.length >= 7 ? int.tryParse(ymd.substring(5, 7)) : null;
    final tileBg = l.customer ? ConnectCustomerPalette.tileBg : l.primary.withValues(alpha: 0.12);
    final tileFg = l.customer ? ConnectCustomerPalette.tileInk : l.primary;
    // Dòng gọn: giờ + mình đã trả lời gì (địa điểm xem ở chi tiết).
    final when = (e.timeLabel ?? '').trim();
    final mine = e.myRsvp;
    final status = !e.rsvpEnabled ? null : (mine == null ? 'Chưa trả lời' : connectRsvpLabels[mine]?.label);
    return InkWell(
      key: Key('groupEvent_${e.id}'),
      onTap: () => unawaited(_open(e)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 46,
              decoration: BoxDecoration(color: tileBg, borderRadius: BorderRadius.circular(10)),
              alignment: Alignment.center,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(dd, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: tileFg, height: 1.1)),
                  Text(mm == null || mm < 1 || mm > 12 ? '' : _months[mm - 1], style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: tileFg)),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(e.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: WebPalette.neutral900)),
                  // Dòng phụ: giờ · nơi · mình đã trả lời gì (một dòng, cắt "…" khi hẹp / chữ to).
                  if (when.isNotEmpty || status != null)
                    Text.rich(
                      TextSpan(children: [
                        if (when.isNotEmpty) TextSpan(text: when),
                        if (when.isNotEmpty && status != null) const TextSpan(text: ' · '),
                        if (status != null)
                          TextSpan(
                            text: status,
                            style: TextStyle(fontWeight: FontWeight.w600, color: mine == null ? WebPalette.neutral500 : (mine == 'no' ? l.danger : tileFg)),
                          ),
                      ]),
                      key: Key('groupEventMine_${e.id}'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12.5, color: WebPalette.neutral500),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 4),
            BrandSlotIcon.lucide(l.customer ? MobileIconSlots.connectPortalCommonChevron : null, LucideIcons.chevronRight, size: 18, color: WebPalette.neutral400),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_hidden) return const SizedBox.shrink();
    final events = _events ?? const <ConnectGroupEventView>[];
    final shown = events.take(widget.max).toList();
    final customer = W3Look.of(context, widget.api.side).customer;
    return Padding(
      key: const Key('groupEventsInfo'),
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ChatInfoSectionLabel(events.isEmpty ? 'Lịch' : 'Lịch (${events.length})'),
          ChatInfoCard(
            dividerIndent: 70,
            children: [
              for (final e in shown) _row(e),
              if (widget.canCreate)
                ChatInfoTile(
                  key: const Key('groupEventCreate'),
                  slot: customer ? MobileIconSlots.connectPortalAdd : MobileIconSlots.connectGroupCalendar,
                  icon: LucideIcons.calendarPlus,
                  title: 'Tạo sự kiện',
                  onTap: () => unawaited(_create()),
                ),
              ChatInfoTile(
                key: const Key('groupEventsAll'),
                slot: customer ? MobileIconSlots.connectPortalInfoCalendar : null,
                icon: LucideIcons.calendarDays,
                title: 'Xem lịch nhóm',
                trailingText: events.length > shown.length ? '+${events.length - shown.length}' : null,
                onTap: () => unawaited(_all()),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Chi tiết một sự kiện nhóm (bấm dòng ở khối "Lịch" của màn thông tin): thẻ sự kiện đầy đủ, trả lời Tham gia / Có thể / Không, góp quà, sửa / huỷ
/// (người tạo, trưởng / phó).
class ConnectGroupEventDetailScreen extends StatefulWidget {
  const ConnectGroupEventDetailScreen({super.key, required this.api, required this.conversationId, required this.event});

  final ConnectGroupW3Api api;
  final String conversationId;
  final ConnectGroupEventView event;

  @override
  State<ConnectGroupEventDetailScreen> createState() => _ConnectGroupEventDetailScreenState();
}

class _ConnectGroupEventDetailScreenState extends State<ConnectGroupEventDetailScreen> {
  late ConnectGroupEventView _e = widget.event;
  bool _busy = false;
  String? _error;

  Future<void> _act(Future<ConnectGroupEventView> Function() work) async {
    setState(() => _busy = true);
    try {
      final next = await work();
      if (mounted) setState(() => _e = next);
    } catch (e) {
      if (mounted) setState(() => _error = connectW3ErrorText(e, 'Không lưu được.'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _edit() async {
    final saved = await showConnectGroupEventForm(context, api: widget.api, conversationId: widget.conversationId, initial: _e);
    if (saved != null && mounted) setState(() => _e = saved);
  }

  Future<void> _cancel() async {
    try {
      await widget.api.cancelEvent(widget.conversationId, _e.id);
      if (mounted) Navigator.of(context).pop();
    } catch (err) {
      if (mounted) setState(() => _error = connectW3ErrorText(err, 'Không huỷ được.'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final side = widget.api.side;
    final e = _e;
    return W3Scaffold(
      side: side,
      title: 'Sự kiện',
      children: [
        ConnectGroupEventCardView(
          side: side,
          event: e,
          busy: _busy,
          onRsvp: (r) => _act(() => widget.api.rsvp(widget.conversationId, e.id, r)),
          onContribute: (v) => _act(() => widget.api.contribute(widget.conversationId, e.id, v)),
        ),
        if (e.canEdit && !e.isCancelled)
          Wrap(children: [
            W3TextButton(key: Key('eventEdit_${e.id}'), side: side, label: 'Sửa', onPressed: _busy ? null : _edit),
            W3TextButton(key: Key('eventCancel_${e.id}'), side: side, danger: true, label: 'Huỷ sự kiện', onPressed: _busy ? null : _cancel),
          ]),
        if (_error != null) W3Message(side: side, text: _error!, error: true),
      ],
    );
  }
}
