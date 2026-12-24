import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../shared/widgets/app_bottom_sheet.dart';
import '../../call/domain/call_models.dart';
import '../../call/presentation/call_service.dart';
import 'connect_add_people_sheet.dart';
import 'connect_goi_hop.dart';
import 'connect_goi_hop_api.dart';
import 'connect_meeting_form.dart';
import 'connect_meetings_screen.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

/* ------------------------------------------------------------------ mời họp (nhân viên) */

/// Nút 📹 "Họp online" ở đầu khung chat khách của NHÂN VIÊN: mời khách họp (Họp ngay / Lên lịch họp). Ẩn khi không có máy chủ thật.
class ConnectStaffMeetingButton extends StatelessWidget {
  const ConnectStaffMeetingButton({super.key, required this.conversationId, required this.customerName, this.api});

  final String conversationId;
  final String customerName;
  final ConnectStaffGoiHopApi? api;

  @override
  Widget build(BuildContext context) {
    final a = api ?? ConnectGoiHop.staff();
    if (a == null) return const SizedBox.shrink();
    return IconButton(
      key: const Key('connectStaffMeeting'),
      tooltip: 'Họp online với khách',
      constraints: const BoxConstraints(minWidth: 44, minHeight: 48),
      icon: const Icon(LucideIcons.monitorPlay, size: 22, color: WebPalette.neutral600),
      onPressed: () => unawaited(showConnectStaffMeetingSheet(context, conversationId: conversationId, customerName: customerName, api: a)),
    );
  }
}

/// NHÂN VIÊN mời khách họp online từ một hội thoại (mẫu màn 14, giống `StaffMeetingDialog` của web): "Họp ngay" (mở phòng họp nội bộ, khách nhận
/// thẻ mời trong chat và thông báo) hoặc "Lên lịch họp" (thẻ mời + nhắc trước giờ), mời thêm đồng nghiệp, danh sách sắp diễn ra.
Future<void> showConnectStaffMeetingSheet(BuildContext context, {required String conversationId, required String customerName, ConnectStaffGoiHopApi? api}) {
  final a = api ?? ConnectGoiHop.staff();
  if (a == null) return Future.value();
  return showAppModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
    builder: (_) => FractionallySizedBox(heightFactor: 0.92, child: ConnectStaffMeetingPanel(conversationId: conversationId, customerName: customerName, api: a)),
  );
}

class ConnectStaffMeetingPanel extends StatefulWidget {
  const ConnectStaffMeetingPanel({super.key, required this.conversationId, required this.customerName, required this.api, this.now, this.onOpenRoom});

  final String conversationId;
  final String customerName;
  final ConnectStaffGoiHopApi api;
  final DateTime Function()? now;

  /// Thay khi test: mở phòng họp nội bộ theo mã.
  final Future<void> Function(String code, String title)? onOpenRoom;

  @override
  State<ConnectStaffMeetingPanel> createState() => _ConnectStaffMeetingPanelState();
}

class _ConnectStaffMeetingPanelState extends State<ConnectStaffMeetingPanel> {
  ConnectCallSettings _settings = const ConnectCallSettings();
  List<ConnectMeetingView> _items = const [];
  final Map<String, String> _colleagues = {};
  String? _notice;
  String? _error;

  DateTime _now() => (widget.now ?? DateTime.now)();

  @override
  void initState() {
    super.initState();
    unawaited(widget.api.trySettings().then((s) {
      if (s != null && mounted) setState(() => _settings = s);
    }));
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final items = await widget.api.meetings(widget.conversationId);
      if (mounted) setState(() => _items = items);
    } catch (e) {
      if (mounted) setState(() => _error = connectGoiHopError(e, 'Không tải được cuộc họp của hội thoại.'));
    }
  }

  Future<void> _open(ConnectMeetingView m) async {
    final code = m.staffMeetingCode;
    if (code == null) {
      setState(() => _error = 'Không mở được cuộc họp.');
      return;
    }
    final open = widget.onOpenRoom;
    if (open != null) return open(code, m.title);
    final navigator = Navigator.of(context);
    if (navigator.canPop()) navigator.pop();
    await CallService.instance.openMeeting(code, knownTitle: m.title);
  }

  Future<void> _submit(ConnectMeetingDraft d) async {
    final m = await widget.api.createMeeting(
      widget.conversationId,
      title: d.title,
      description: d.description,
      scheduledAt: d.scheduledAt,
      durationMinutes: d.durationMinutes,
      staffUserIds: _colleagues.keys.toList(),
    );
    if (!mounted) return;
    if (d.scheduledAt == null) {
      await _open(m);
      return;
    }
    setState(() {
      _notice = 'Đã lên lịch họp và gửi lời mời vào cuộc trò chuyện.';
      _colleagues.clear();
    });
    await _load();
  }

  Future<void> _pickColleagues() async {
    final picked = await showAppModalBottomSheet<List<ConnectCallCandidate>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      builder: (ctx) => FractionallySizedBox(
        heightFactor: 0.8,
        child: ConnectAddPeoplePanel(
          searchable: true,
          busyIds: {for (final id in _colleagues.keys) id.toLowerCase()},
          load: (q) async {
            final all = await widget.api.candidates(widget.conversationId, query: q);
            // Mời thêm đồng nghiệp: chỉ nhân viên (khách của hội thoại đã được mời sẵn).
            return ConnectCallCandidates(enabled: true, maxParticipants: 50, staff: all.staff);
          },
          onInvite: (list) async {
            Navigator.of(ctx).pop(list);
            return false;
          },
        ),
      ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      for (final p in picked) {
        _colleagues[p.id] = p.name;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final now = _now();
    final upcoming = connectUpcomingMeetings(_items, now);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        Row(
          children: [
            const Expanded(child: Text('Họp online với khách', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800))),
            IconButton(tooltip: 'Đóng', onPressed: () => Navigator.of(context).maybePop(), icon: const Icon(LucideIcons.x)),
          ],
        ),
        const Text(
          'Khách nhận thẻ mời trong cuộc trò chuyện và vào phòng họp ngay trên cổng khách; biên bản họp tự gắn vào cuộc trò chuyện (và đơn hàng nếu có).',
          style: TextStyle(color: WebPalette.neutral500, fontSize: 12.5),
        ),
        const SizedBox(height: 10),
        ConnectMeetingForm(
          // Cài đặt của công ty về sau (thời lượng mặc định): dựng lại biểu mẫu.
          key: ValueKey('form_${_settings.meetingDefaultMinutes}_${_settings.meetingMaxScheduleDays}'),
          initialSchedule: false,
          maxScheduleDays: _settings.meetingMaxScheduleDays,
          defaultMinutes: _settings.meetingDefaultMinutes,
          defaultTitle: 'Họp với ${widget.customerName}'.length > 120 ? 'Họp với ${widget.customerName}'.substring(0, 120) : 'Họp với ${widget.customerName}',
          conversationId: widget.conversationId,
          now: widget.now,
          onSubmit: _submit,
          onCancel: () => Navigator.of(context).maybePop(),
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            key: const Key('connectStaffMeetingColleagues'),
            onPressed: _pickColleagues,
            icon: const Icon(LucideIcons.userPlus, size: 18),
            label: Text('Mời thêm đồng nghiệp${_colleagues.isEmpty ? '' : ' (${_colleagues.length})'}'),
          ),
        ),
        if (_colleagues.isNotEmpty) Text(_colleagues.values.join(', '), style: const TextStyle(color: WebPalette.neutral500, fontSize: 12.5)),
        if (_notice != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(_notice!, key: const Key('connectStaffMeetingNotice'))),
        if (_error != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(_error!, style: const TextStyle(color: WebPalette.danger500))),
        if (upcoming.isNotEmpty) ...[
          const SizedBox(height: 10),
          const Text('Sắp diễn ra', style: TextStyle(fontWeight: FontWeight.w700)),
          for (final m in upcoming)
            ConnectMeetingListCard(
              meeting: m,
              now: now,
              onJoin: () => unawaited(_open(m)),
              onCopy: () => unawaited(copyConnectMeetingLink(context, m.copyLink)),
              onCancel: () => unawaited(widget.api.cancelMeeting(m.id).then((_) => _load(), onError: (Object e) {
                if (mounted) setState(() => _error = connectGoiHopError(e, 'Chưa huỷ được cuộc họp.'));
              })),
            ),
        ],
      ],
    );
  }
}

/* ------------------------------------------------------------------ lịch sử gọi (nhân viên) */

/// LỊCH SỬ GỌI của một khách (mọi hội thoại) hoặc của một hội thoại, cho NHÂN VIÊN (mẫu màn 13: "Lịch sử gọi được lưu vào hồ sơ khách hàng
/// ERP"): dòng tổng + danh sách (chiều gọi, nhỡ tô đỏ, thời lượng, nhân viên, giờ) + "Xem thêm". Giống `ConnectCallHistory` của web.
class ConnectCallHistorySection extends StatefulWidget {
  const ConnectCallHistorySection({super.key, this.customerId, this.conversationId, this.api, this.pageSize = 10});

  final String? customerId;
  final String? conversationId;
  final ConnectStaffGoiHopApi? api;
  final int pageSize;

  @override
  State<ConnectCallHistorySection> createState() => _ConnectCallHistorySectionState();
}

class _ConnectCallHistorySectionState extends State<ConnectCallHistorySection> {
  late final ConnectStaffGoiHopApi? _api = widget.api ?? ConnectGoiHop.staff();
  List<ConnectCallLogItem>? _items;
  ConnectCallLogSummary? _summary;
  String? _next;
  String? _error;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    unawaited(_fetch());
  }

  Future<void> _fetch({String? before}) async {
    final api = _api;
    if (api == null) return;
    setState(() => _loading = true);
    try {
      final page = widget.customerId != null
          ? await api.callsOfCustomer(widget.customerId!, before: before, limit: widget.pageSize)
          : await api.callsOfConversation(widget.conversationId ?? '', before: before, limit: widget.pageSize);
      if (!mounted) return;
      setState(() {
        _items = [...?(before == null ? null : _items), ...page.items];
        _summary = before == null ? page.summary : _summary;
        _next = page.nextBefore;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = connectGoiHopError(e, 'Không tải được lịch sử gọi.'));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _time(DateTime? t) {
    if (t == null) return '';
    final l = t.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(l.day)}/${two(l.month)} ${two(l.hour)}:${two(l.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    if (_api == null) return const SizedBox.shrink();
    final items = _items;
    return Column(
      key: const Key('connectCallHistory'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
          child: Row(
            children: [
              BrandSlotIcon.lucide(MobileIconSlots.connectProfileCallHistory, LucideIcons.phone, size: 15, color: WebPalette.neutral500),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  _summary == null ? (_error ?? 'Đang tải…') : connectCallLogSummaryText(_summary!),
                  key: const Key('connectCallHistorySummary'),
                  style: TextStyle(color: _error != null && _summary == null ? WebPalette.danger500 : WebPalette.neutral500, fontSize: 12.5),
                ),
              ),
            ],
          ),
        ),
        for (final item in items ?? const <ConnectCallLogItem>[])
          Builder(builder: (context) {
            final t = connectCallLogText(item);
            final icon = t.missed
                ? LucideIcons.phoneMissed
                : item.group
                ? LucideIcons.users
                : item.media == CallMedia.video
                ? LucideIcons.video
                : item.direction == 'inbound'
                ? LucideIcons.phoneIncoming
                : LucideIcons.phoneOutgoing;
            return ListTile(
              key: Key('connectCallLog_${item.id}'),
              dense: true,
              leading: Icon(icon, size: 20, color: t.missed ? WebPalette.danger500 : WebPalette.neutral600),
              title: Text(t.title, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: t.missed ? WebPalette.danger500 : WebPalette.neutral900)),
              subtitle: Text(t.detail, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12)),
              trailing: Text(_time(item.startedAt), style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral400)),
            );
          }),
        if (_next != null)
          TextButton(key: const Key('connectCallHistoryMore'), onPressed: _loading ? null : () => unawaited(_fetch(before: _next)), child: Text(_loading ? 'Đang tải…' : 'Xem thêm')),
      ],
    );
  }
}

/* ------------------------------------------------------------------ cài đặt cuộc gọi & họp (nhân viên) */

/// "Cuộc gọi & họp online" ở Cài đặt Khách hàng của công ty (`GET|PUT call-settings`; ghi cần `connect.inbox.manage`), giống `StaffCallSettings` của web.
/// Mỗi lần đổi lưu ngay; lỗi giữ giá trị cũ và báo. Không đọc được (máy chủ cũ / không quyền) thì ẩn.
class ConnectStaffCallSettingsSection extends StatefulWidget {
  const ConnectStaffCallSettingsSection({super.key, this.api});

  final ConnectStaffGoiHopApi? api;

  @override
  State<ConnectStaffCallSettingsSection> createState() => _ConnectStaffCallSettingsSectionState();
}

class _ConnectStaffCallSettingsSectionState extends State<ConnectStaffCallSettingsSection> {
  late final ConnectStaffGoiHopApi? _api = widget.api ?? ConnectGoiHop.staff();
  ConnectCallSettings? _value;
  String? _error;
  bool _saving = false;

  static const List<int> _reminders = [0, 5, 10, 15, 30, 60, 120, 1440];

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final api = _api;
    if (api == null) return;
    try {
      final v = await api.settings();
      if (mounted) setState(() => _value = v);
    } catch (_) {
      if (mounted) setState(() => _error = 'Không tải được cài đặt cuộc gọi.');
    }
  }

  Future<void> _save(Map<String, Object> patch) async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final v = await _api!.saveSettings(patch);
      ConnectGoiHop.rememberStaffSettings(v);
      if (mounted) setState(() => _value = v);
    } catch (e) {
      if (mounted) setState(() => _error = connectGoiHopError(e, 'Không lưu được.'));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _switch(String key, String label, bool value, String field, {bool enabled = true, String? hint}) => SwitchListTile(
    key: Key(key),
    contentPadding: EdgeInsets.zero,
    title: Text(label, style: const TextStyle(fontSize: 14.5)),
    subtitle: hint == null ? null : Text(hint, style: const TextStyle(fontSize: 12)),
    value: value,
    onChanged: _saving || !enabled ? null : (on) => unawaited(_save({field: on})),
  );

  Widget _number(String key, String label, int value, ({int min, int max}) range, String field) => ListTile(
    key: Key(key),
    contentPadding: EdgeInsets.zero,
    title: Text(label, style: const TextStyle(fontSize: 14.5)),
    trailing: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(tooltip: 'Giảm', onPressed: _saving || value <= range.min ? null : () => unawaited(_save({field: value - 1})), icon: const Icon(LucideIcons.minus, size: 18)),
        Text('$value', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
        IconButton(tooltip: 'Tăng', onPressed: _saving || value >= range.max ? null : () => unawaited(_save({field: value + 1})), icon: const Icon(LucideIcons.plus, size: 18)),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final v = _value;
    if (_api == null || (v == null && _error == null)) return const SizedBox.shrink();
    if (v == null) return Text(_error!, style: const TextStyle(color: WebPalette.danger500, fontSize: 13));
    final reminders = {..._reminders, v.meetingReminderMinutes}.toList()..sort();
    final durations = {...kConnectMeetingDurations, v.meetingDefaultMinutes}.toList()..sort();
    return Column(
      key: const Key('connectCallSettings'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 14),
        const Text('Cuộc gọi & họp online', style: TextStyle(fontWeight: FontWeight.w700)),
        _switch('callSettingsGroup', 'Gọi nhóm và thêm người vào cuộc gọi', v.groupCallsEnabled, 'groupCallsEnabled',
            hint: 'Gọi trong nhóm khách; nhân viên đang gọi mời thêm đồng nghiệp hoặc khách của cuộc trò chuyện.'),
        _switch('callSettingsCustomerAdd', 'Khách được "Thêm người"', v.customerAddPeople, 'customerAddPeople',
            enabled: v.groupCallsEnabled, hint: 'Khách chỉ mời được người của chính cuộc trò chuyện.'),
        _number('callSettingsMax', 'Số người tối đa một cuộc gọi nhóm', v.groupCallMax, ConnectCallSettings.groupCallMaxRange, 'groupCallMax'),
        _switch('callSettingsCustomerMeetings', 'Khách tự tạo cuộc họp (Họp ngay, Lên lịch họp)', v.customerMeetingsEnabled, 'customerMeetingsEnabled'),
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Nhắc trước giờ họp', style: TextStyle(fontSize: 14.5)),
          trailing: DropdownButton<int>(
            key: const Key('callSettingsReminder'),
            value: v.meetingReminderMinutes,
            items: [for (final m in reminders) DropdownMenuItem(value: m, child: Text(connectReminderLabel(m)))],
            onChanged: _saving ? null : (m) => m == null ? null : unawaited(_save({'meetingReminderMinutes': m})),
          ),
        ),
        _number('callSettingsDays', 'Lên lịch xa nhất (ngày)', v.meetingMaxScheduleDays, ConnectCallSettings.scheduleDaysRange, 'meetingMaxScheduleDays'),
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Thời lượng họp mặc định', style: TextStyle(fontSize: 14.5)),
          trailing: DropdownButton<int>(
            key: const Key('callSettingsDuration'),
            value: v.meetingDefaultMinutes,
            items: [for (final m in durations) DropdownMenuItem(value: m, child: Text('$m phút'))],
            onChanged: _saving ? null : (m) => m == null ? null : unawaited(_save({'meetingDefaultMinutes': m})),
          ),
        ),
        _switch('callSettingsSummary', 'Gửi thẻ "Biên bản họp" vào cuộc trò chuyện sau mỗi phiên họp', v.meetingSummaryCard, 'meetingSummaryCard'),
        _switch('callSettingsCrm', 'Ghi cuộc gọi và cuộc họp vào hồ sơ khách hàng CRM', v.crmActivityEnabled, 'crmActivityEnabled'),
        if (_error != null) Text(_error!, key: const Key('callSettingsError'), style: const TextStyle(color: WebPalette.danger500, fontSize: 13)),
      ],
    );
  }
}
