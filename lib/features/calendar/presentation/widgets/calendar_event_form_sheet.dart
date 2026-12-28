import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';
import 'dart:io';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../data/calendar_service.dart';
import '../../domain/calendar_models.dart';
import 'package:power_quality_analysis/features/call/data/meeting_api_client.dart';
import 'package:power_quality_analysis/features/call/domain/meeting_logic.dart' show kMeetingWebHost;
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

/// Giờ mặc định khi tạo lịch mới không có giờ gợi ý (khớp `suggestStart` của web: 07:30 đến 17:00).
const TimeOfDay calendarEventDefaultStart = TimeOfDay(hour: 7, minute: 30);
const TimeOfDay calendarEventDefaultEnd = TimeOfDay(hour: 17, minute: 0);

class CalendarEventFormSheet extends StatefulWidget {
  final CalendarService service;
  final CalendarSettings? settings;
  final CalendarScope? scope;
  final CalendarEvent? existing;
  final DateTime? initialDate;
  final String? initialRoomId;
  final bool canBookRooms;
  final VoidCallback onSaved;

  const CalendarEventFormSheet({
    super.key,
    required this.service,
    this.settings,
    this.scope,
    this.existing,
    this.initialDate,
    this.initialRoomId,
    this.canBookRooms = false,
    required this.onSaved,
  });

  @override
  State<CalendarEventFormSheet> createState() => _CalendarEventFormSheetState();
}

class _CalendarEventFormSheetState extends State<CalendarEventFormSheet> {
  final _titleCtrl = TextEditingController();
  final _locationCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _onlineUrlCtrl = TextEditingController();

  /// OFFLINE | ONLINE như web. Sửa trên app phải gửi lại đủ, nếu không máy chủ coi là OFFLINE và xoá mất link họp.
  String _mode = 'OFFLINE';
  bool _creatingRoom = false;

  late DateTime _startDate;
  late TimeOfDay _startTime;
  late DateTime _endDate;
  late TimeOfDay _endTime;
  bool _allDay = false;
  bool _isPrivate = false;
  bool _isAnonymous = false;
  String? _eventTypeId;
  String? _roomId;
  String _recurrenceFreq = 'NONE';
  int _recurrenceInterval = 1;

  final Set<String> _hostIds = {};
  final Set<String> _supportIds = {};
  final Set<String> _attendeeIds = {};

  bool _saving = false;
  String? _conflictError;
  CalendarPeopleTree? _peopleTree;
  List<CalendarAttendeeGroup> _groups = const [];

  @override
  void initState() {
    super.initState();
    final ex = widget.existing;
    if (ex != null) {
      _titleCtrl.text = ex.title;
      _locationCtrl.text = ex.location ?? '';
      _descCtrl.text = ex.description ?? '';
      _mode = ex.isOnline ? 'ONLINE' : 'OFFLINE';
      _onlineUrlCtrl.text = ex.onlineUrl ?? '';
      final s = ex.startAt.toLocal();
      var e = ex.endAt.toLocal();
      if (ex.allDay && e.hour == 0 && e.minute == 0) {
        final adj = e.subtract(const Duration(minutes: 1));
        if (!adj.isBefore(s)) e = adj;
      }
      _startDate = DateTime(s.year, s.month, s.day);
      _startTime = TimeOfDay(hour: s.hour, minute: s.minute);
      _endDate = DateTime(e.year, e.month, e.day);
      _endTime = TimeOfDay(hour: e.hour, minute: e.minute);
      _allDay = ex.allDay;
      _isPrivate = ex.isPrivate;
      _isAnonymous = ex.isAnonymous;
      _eventTypeId = ex.eventTypeId;
      _roomId = ex.roomId;
      _recurrenceFreq = ex.recurrence.frequency;
      _recurrenceInterval = ex.recurrence.interval;
      _hostIds.addAll(ex.hostUserIds);
      _supportIds.addAll(ex.supportUserIds);
      _attendeeIds.addAll(ex.attendeeUserIds);
    } else {
      final base = widget.initialDate ?? DateTime.now();
      _startDate = DateTime(base.year, base.month, base.day);
      _endDate = _startDate;
      // Lịch mới luôn mặc định 07:30 đến 17:00 như web (không đổi theo giờ hiện tại hay ngày).
      _startTime = calendarEventDefaultStart;
      _endTime = calendarEventDefaultEnd;
      if (widget.settings != null && widget.settings!.eventTypes.isNotEmpty) {
        _eventTypeId = widget.settings!.eventTypes.first.id;
      }
      if (widget.scope != null && widget.scope!.selfUserId.isNotEmpty) {
        _hostIds.add(widget.scope!.selfUserId);
      }
      if (widget.initialRoomId != null && widget.initialRoomId!.isNotEmpty) {
        _roomId = widget.initialRoomId;
      }
    }
    _loadPeopleSources();
  }

  /// Tạo phòng họp bằng link của hệ thống rồi điền vào ô (không mời ai: Lịch biểu tự báo người tham dự), giống nút trên web.
  Future<void> _createMeetingRoom() async {
    final title = _titleCtrl.text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (title.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Nhập tiêu đề lịch trước khi tạo phòng họp.'), behavior: SnackBarBehavior.floating),
      );
      return;
    }
    setState(() => _creatingRoom = true);
    try {
      final start = _allDay
          ? null
          : DateTime(_startDate.year, _startDate.month, _startDate.day, _startTime.hour, _startTime.minute);
      final info = await MeetingApiClient().create(title: title.length > 120 ? title.substring(0, 120).trim() : title, scheduledAt: start);
      if (!mounted) return;
      final url = info.url.trim().isNotEmpty ? info.url.trim() : (info.code.isNotEmpty ? 'https://$kMeetingWebHost/meet/${info.code}' : '');
      setState(() => _onlineUrlCtrl.text = url);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', '')), behavior: SnackBarBehavior.floating),
      );
    } finally {
      if (mounted) setState(() => _creatingRoom = false);
    }
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _locationCtrl.dispose();
    _onlineUrlCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadPeopleSources() async {
    try {
      final results = await Future.wait([
        widget.service.getPeopleTree(),
        widget.service.getAttendeeGroups().catchError((_) => <CalendarAttendeeGroup>[]),
      ]);
      if (!mounted) return;
      setState(() {
        _peopleTree = results[0] as CalendarPeopleTree;
        _groups = results[1] as List<CalendarAttendeeGroup>;
      });
    } catch (_) {}
  }

  Future<void> _pickDate(bool isStart) async {
    final initial = isStart ? _startDate : _endDate;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (picked == null) return;
    setState(() {
      if (isStart) {
        _startDate = picked;
        if (_endDate.isBefore(_startDate)) _endDate = _startDate;
      } else {
        _endDate = picked.isBefore(_startDate) ? _startDate : picked;
      }
    });
  }

  Future<void> _pickTime(bool isStart) async {
    final initial = isStart ? _startTime : _endTime;
    if (Platform.isIOS) {
      final now = DateTime.now();
      DateTime temp = DateTime(now.year, now.month, now.day, initial.hour, initial.minute);
      final confirmed = await showCupertinoModalPopup<TimeOfDay>(
        context: context,
        builder: (ctx) => Container(
          height: 300,
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
          ),
          child: SafeArea(
            top: false,
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: WebPalette.neutral200))),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Huỷ')),
                      Text(isStart ? 'Giờ bắt đầu' : 'Giờ kết thúc', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                      TextButton(
                        onPressed: () => Navigator.pop(ctx, TimeOfDay(hour: temp.hour, minute: temp.minute)),
                        child: const Text('Xong', style: TextStyle(fontWeight: FontWeight.w700, color: WebPalette.info900X021e73)),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: CupertinoDatePicker(
                    mode: CupertinoDatePickerMode.time,
                    use24hFormat: true,
                    initialDateTime: temp,
                    onDateTimeChanged: (d) => temp = d,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      if (confirmed == null || !mounted) return;
      setState(() {
        if (isStart) {
          _startTime = confirmed;
        } else {
          _endTime = confirmed;
        }
      });
      return;
    }

    final picked = await showTimePicker(context: context, initialTime: initial);
    if (picked == null) return;
    setState(() {
      if (isStart) {
        _startTime = picked;
      } else {
        _endTime = picked;
      }
    });
  }

  Future<void> _openPeoplePicker(String role) async {
    final targetSet = role == 'HOST'
        ? _hostIds
        : (role == 'SUPPORT' ? _supportIds : _attendeeIds);
    final selected = Set<String>.from(targetSet);
    final searchCtrl = TextEditingController();

    await showAppModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => DefaultTabController(
        length: 2,
        child: StatefulBuilder(
          builder: (ctx, setModalState) {
            final q = searchCtrl.text.trim().toLowerCase();
            return Container(
              height: MediaQuery.of(ctx).size.height * 0.78,
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
              ),
              child: Column(
                children: [
                  const SizedBox(height: 10),
                  Container(width: 40, height: 4, decoration: BoxDecoration(color: WebPalette.neutral300, borderRadius: BorderRadius.circular(2))),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            role == 'HOST'
                                ? 'Chọn người chủ trì'
                                : (role == 'SUPPORT' ? 'Chọn người hỗ trợ' : 'Chọn người tham gia'),
                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                          ),
                        ),
                        TextButton(
                          onPressed: () {
                            setState(() {
                              targetSet
                                ..clear()
                                ..addAll(selected);
                              // Một người chỉ giữ 1 vai trò: ưu tiên Chủ trì > Hỗ trợ > Tham gia
                              _supportIds.removeAll(_hostIds);
                              _attendeeIds.removeAll(_hostIds);
                              _attendeeIds.removeAll(_supportIds);
                            });
                            Navigator.pop(ctx);
                          },
                          child: Text('Xong (${selected.length})', style: const TextStyle(fontWeight: FontWeight.w700)),
                        ),
                      ],
                    ),
                  ),
                  const TabBar(
                    labelColor: WebPalette.info500,
                    unselectedLabelColor: WebPalette.neutral500,
                    tabs: [
                      Tab(text: 'Cơ cấu tổ chức'),
                      Tab(text: 'Nhóm người dùng'),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
                    child: TextField(
                      controller: searchCtrl,
                      onChanged: (_) => setModalState(() {}),
                      decoration: InputDecoration(
                        hintText: 'Tìm theo tên hoặc đơn vị...',
                        prefixIcon: const Icon(LucideIcons.search, size: 18),
                        isDense: true,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                  ),
                  Expanded(
                    child: TabBarView(
                      children: [
                        _peopleTree == null
                            ? const Center(child: CircularProgressIndicator())
                            : ListView(
                                padding: const EdgeInsets.symmetric(horizontal: 12),
                                children: [
                                  ..._peopleTree!.units.map((u) => _buildUnitTile(u, selected, q, setModalState)),
                                  ..._peopleTree!.unassigned
                                      .where((p) => q.isEmpty || p.fullName.toLowerCase().contains(q))
                                      .map((p) => CheckboxListTile(
                                            dense: true,
                                            value: selected.contains(p.userId),
                                            title: Text(p.fullName, style: const TextStyle(fontSize: 13.5)),
                                            subtitle: p.jobTitle != null ? Text(p.jobTitle!, style: const TextStyle(fontSize: 11.5)) : null,
                                            onChanged: (v) => setModalState(() {
                                              if (v == true) {
                                                selected.add(p.userId);
                                              } else {
                                                selected.remove(p.userId);
                                              }
                                            }),
                                          )),
                                ],
                              ),
                        _groups.isEmpty
                            ? const Center(child: Text('Chưa có nhóm người dùng lưu sẵn', style: TextStyle(color: WebPalette.neutral500)))
                            : ListView.builder(
                                itemCount: _groups.length,
                                itemBuilder: (_, i) {
                                  final g = _groups[i];
                                  final allIn = g.userIds.isNotEmpty && g.userIds.every(selected.contains);
                                  return CheckboxListTile(
                                    value: allIn,
                                    title: Text(g.name, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                                    subtitle: Text('${g.userIds.length} thành viên', style: const TextStyle(fontSize: 12)),
                                    onChanged: (v) => setModalState(() {
                                      if (v == true) {
                                        selected.addAll(g.userIds);
                                      } else {
                                        selected.removeAll(g.userIds);
                                      }
                                    }),
                                  );
                                },
                              ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
    searchCtrl.dispose();
  }

  Widget _buildUnitTile(
    CalendarPeopleTreeUnit unit,
    Set<String> selected,
    String q,
    void Function(void Function()) setModalState,
  ) {
    final allIds = unit.collectAllUserIds();
    final matchedPeople = unit.people.where((p) => q.isEmpty || p.fullName.toLowerCase().contains(q)).toList();
    final unitMatches = q.isEmpty || unit.name.toLowerCase().contains(q);
    final allChecked = allIds.isNotEmpty && allIds.every(selected.contains);

    if (!unitMatches && matchedPeople.isEmpty && unit.children.isEmpty) {
      return const SizedBox.shrink();
    }

    return ExpansionTile(
      initiallyExpanded: q.isNotEmpty,
      tilePadding: const EdgeInsets.symmetric(horizontal: 6),
      leading: Checkbox(
        value: allChecked,
        onChanged: allIds.isEmpty
            ? null
            : (v) => setModalState(() {
                  if (v == true) {
                    selected.addAll(allIds);
                  } else {
                    selected.removeAll(allIds);
                  }
                }),
      ),
      title: Text('${unit.name} (${allIds.length})', style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
      children: [
        ...matchedPeople.map((p) => CheckboxListTile(
              dense: true,
              contentPadding: const EdgeInsets.only(left: 28, right: 12),
              value: selected.contains(p.userId),
              title: Text(p.fullName, style: const TextStyle(fontSize: 13)),
              subtitle: p.jobTitle != null ? Text(p.jobTitle!, style: const TextStyle(fontSize: 11.5)) : null,
              onChanged: (v) => setModalState(() {
                if (v == true) {
                  selected.add(p.userId);
                } else {
                  selected.remove(p.userId);
                }
              }),
            )),
        ...unit.children.map((c) => Padding(
              padding: const EdgeInsets.only(left: 12),
              child: _buildUnitTile(c, selected, q, setModalState),
            )),
      ],
    );
  }

  Future<void> _submit() async {
    final title = _titleCtrl.text.trim();
    if (title.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Vui lòng nhập tiêu đề lịch'), behavior: SnackBarBehavior.floating),
      );
      return;
    }

    final startDt = _allDay
        ? DateTime(_startDate.year, _startDate.month, _startDate.day, 0, 0)
        : DateTime(_startDate.year, _startDate.month, _startDate.day, _startTime.hour, _startTime.minute);
    final endDt = _allDay
        ? DateTime(_endDate.year, _endDate.month, _endDate.day, 23, 59)
        : DateTime(_endDate.year, _endDate.month, _endDate.day, _endTime.hour, _endTime.minute);

    if (endDt.isBefore(startDt)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Thời gian kết thúc phải sau thời gian bắt đầu'), behavior: SnackBarBehavior.floating),
      );
      return;
    }

    // Bảo đảm ưu tiên vai trò: Chủ trì > Hỗ trợ > Tham gia
    final hosts = _hostIds.toList();
    final supports = _supportIds.where((id) => !_hostIds.contains(id)).toList();
    final attendees = _attendeeIds.where((id) => !_hostIds.contains(id) && !_supportIds.contains(id)).toList();

    final onlineUrl = _onlineUrlCtrl.text.trim();
    if (_mode == 'ONLINE') {
      final uri = Uri.tryParse(onlineUrl);
      if (onlineUrl.isEmpty || uri == null || !(uri.scheme == 'http' || uri.scheme == 'https') || uri.host.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Nhập đường dẫn họp (http/https) hoặc bấm "Tạo phòng họp"'), behavior: SnackBarBehavior.floating),
        );
        return;
      }
    }

    // Giữ nguyên phần chỉ chỉnh trên web (thứ lặp, hạn lặp, nhắc, công cụ, số người) khi sửa trên app.
    final ex = widget.existing;
    final sameFreq = ex != null && ex.recurrence.frequency == _recurrenceFreq;
    final recurrence = CalendarRecurrence(
      frequency: _recurrenceFreq,
      interval: _recurrenceInterval,
      byWeekday: sameFreq ? ex.recurrence.byWeekday : const [],
      until: sameFreq ? ex.recurrence.until : null,
      count: sameFreq ? ex.recurrence.count : null,
    );

    final payload = <String, dynamic>{
      'title': title,
      'mode': _mode,
      'onlineUrl': _mode == 'ONLINE' ? onlineUrl : null,
      if (ex != null) ...{
        'toolIds': ex.toolIds,
        'expectedAttendees': ex.expectedAttendees,
        if (ex.reminderMinutesList.isNotEmpty) 'reminderMinutes': ex.reminderMinutesList,
      },
      'startAt': startDt.toUtc().toIso8601String(),
      'endAt': endDt.toUtc().toIso8601String(),
      'allDay': _allDay,
      if (_eventTypeId != null && _eventTypeId!.isNotEmpty) 'typeId': _eventTypeId,
      if (_roomId != null && _roomId!.isNotEmpty) 'roomId': _roomId,
      if (_mode == 'OFFLINE' && _locationCtrl.text.trim().isNotEmpty) 'location': _locationCtrl.text.trim(),
      if (_descCtrl.text.trim().isNotEmpty) 'description': _descCtrl.text.trim(),
      'isPrivate': _isPrivate,
      'isAnonymous': _isAnonymous,
      'hostUserIds': hosts,
      'supportUserIds': supports,
      'attendeeUserIds': attendees,
      'recurrence': recurrence.toJson(),
    };

    setState(() {
      _saving = true;
      _conflictError = null;
    });
    try {
      if (widget.existing != null) {
        await widget.service.updateEvent(widget.existing!.id, payload);
      } else {
        await widget.service.createEvent(payload);
      }
      if (!mounted) return;
      widget.onSaved();
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(widget.existing != null ? 'Đã cập nhật lịch' : 'Đã tạo lịch mới'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } on RoomConflictException catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _conflictError = e.message;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', '')), behavior: SnackBarBehavior.floating),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final dFmt = DateFormat('dd/MM/yyyy');
    final canBookRooms = widget.canBookRooms ||
        (widget.scope?.canBookRooms ?? false) ||
        (widget.settings?.everyoneCanBookRooms ?? false);
    final rooms = widget.settings?.rooms ?? const [];
    final types = widget.settings?.eventTypes ?? const [];

    return Container(
      height: MediaQuery.of(context).size.height * 0.9,
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        children: [
          const SizedBox(height: 10),
          Container(width: 40, height: 4, decoration: BoxDecoration(color: WebPalette.neutral300, borderRadius: BorderRadius.circular(2))),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 12, 10),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    widget.existing != null ? 'Chỉnh sửa lịch' : 'Tạo lịch mới',
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                  ),
                ),
                TextButton(onPressed: () => Navigator.pop(context), child: const Text('Huỷ')),
                const SizedBox(width: 4),
                ElevatedButton(
                  onPressed: _saving ? null : _submit,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: WebPalette.info500,
                    foregroundColor: Colors.white,
                    elevation: 0,
                  ),
                  child: _saving
                      ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Text('Lưu'),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (_conflictError != null)
                  Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: WebPalette.danger50Xfef2f2,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: WebPalette.danger200Xfca5a5),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(LucideIcons.triangleAlert, color: WebPalette.danger500, size: 20),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Trùng phòng họp: $_conflictError',
                            style: const TextStyle(fontSize: 12.5, color: WebPalette.danger700X991b1b, fontWeight: FontWeight.w600),
                          ),
                        ),
                      ],
                    ),
                  ),
                TextField(
                  controller: _titleCtrl,
                  decoration: InputDecoration(
                    labelText: 'Tiêu đề *',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
                const SizedBox(height: 12),
                if (types.isNotEmpty) ...[
                  const Text('Loại lịch', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: WebPalette.neutral600)),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: types.map((t) {
                      final selected = _eventTypeId == t.id;
                      return ChoiceChip(
                        label: Text(t.name, style: TextStyle(fontSize: 12, color: selected ? Colors.white : WebPalette.neutral800)),
                        selected: selected,
                        selectedColor: t.color,
                        onSelected: (_) => setState(() => _eventTypeId = t.id),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 10),
                ],
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Cả ngày', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                  value: _allDay,
                  onChanged: (v) => setState(() => _allDay = v),
                ),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _pickDate(true),
                        icon: BrandSlotIcon.lucide(MobileIconSlots.calendarFormDate, LucideIcons.calendar, size: 16),
                        label: Text('Từ: ${dFmt.format(_startDate)}', style: const TextStyle(fontSize: 12.5)),
                      ),
                    ),
                    if (!_allDay) ...[
                      const SizedBox(width: 8),
                      OutlinedButton.icon(
                        onPressed: () => _pickTime(true),
                        icon: BrandSlotIcon.lucide(MobileIconSlots.calendarFormTime, LucideIcons.clock, size: 16),
                        label: Text(_startTime.format(context), style: const TextStyle(fontSize: 12.5)),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _pickDate(false),
                        icon: BrandSlotIcon.lucide(MobileIconSlots.calendarFormDate, LucideIcons.calendar, size: 16),
                        label: Text('Đến: ${dFmt.format(_endDate)}', style: const TextStyle(fontSize: 12.5)),
                      ),
                    ),
                    if (!_allDay) ...[
                      const SizedBox(width: 8),
                      OutlinedButton.icon(
                        onPressed: () => _pickTime(false),
                        icon: BrandSlotIcon.lucide(MobileIconSlots.calendarFormTime, LucideIcons.clock, size: 16),
                        label: Text(_endTime.format(context), style: const TextStyle(fontSize: 12.5)),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 12),
                // Recurrence chips
                const Text('Lặp lại', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: WebPalette.neutral600)),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: const [
                    ('NONE', 'Không lặp'),
                    ('DAILY', 'Hằng ngày'),
                    ('WEEKLY', 'Hằng tuần'),
                    ('MONTHLY', 'Hằng tháng'),
                    ('YEARLY', 'Hằng năm'),
                  ].map((pair) {
                    final selected = _recurrenceFreq == pair.$1;
                    return ChoiceChip(
                      label: Text(pair.$2, style: const TextStyle(fontSize: 12)),
                      selected: selected,
                      onSelected: (_) => setState(() => _recurrenceFreq = pair.$1),
                    );
                  }).toList(),
                ),
                if (canBookRooms && rooms.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  const Text('Phòng họp', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: WebPalette.neutral600)),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      ChoiceChip(
                        label: const Text('Không đặt phòng', style: TextStyle(fontSize: 12)),
                        selected: _roomId == null || _roomId!.isEmpty,
                        onSelected: (_) => setState(() => _roomId = null),
                      ),
                      ...rooms.map((r) => ChoiceChip(
                            label: Text(r.name, style: const TextStyle(fontSize: 12)),
                            selected: _roomId == r.id,
                            onSelected: (_) => setState(() => _roomId = r.id),
                          )),
                    ],
                  ),
                ],
                const SizedBox(height: 12),
                // People role pickers
                _rolePickerRow('Chủ trì', _hostIds.length, () => _openPeoplePicker('HOST')),
                _rolePickerRow('Hỗ trợ', _supportIds.length, () => _openPeoplePicker('SUPPORT')),
                _rolePickerRow('Tham gia', _attendeeIds.length, () => _openPeoplePicker('ATTENDEE')),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'OFFLINE', label: Text('Trực tiếp', style: TextStyle(fontSize: 12.5))),
                      ButtonSegment(value: 'ONLINE', label: Text('Trực tuyến', style: TextStyle(fontSize: 12.5))),
                    ],
                    selected: {_mode},
                    showSelectedIcon: false,
                    onSelectionChanged: (v) => setState(() => _mode = v.first),
                  ),
                ),
                const SizedBox(height: 10),
                if (_mode == 'ONLINE')
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _onlineUrlCtrl,
                          keyboardType: TextInputType.url,
                          decoration: InputDecoration(
                            labelText: 'Đường dẫn họp',
                            hintText: 'https://...',
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        height: 56,
                        child: OutlinedButton.icon(
                          onPressed: _creatingRoom ? null : _createMeetingRoom,
                          icon: const Icon(LucideIcons.video, size: 16),
                          label: Text(_creatingRoom ? 'Đang tạo…' : 'Tạo phòng', style: const TextStyle(fontSize: 12.5)),
                        ),
                      ),
                    ],
                  )
                else
                  TextField(
                    controller: _locationCtrl,
                    decoration: InputDecoration(
                      labelText: 'Địa điểm (tuỳ chọn)',
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                const SizedBox(height: 10),
                TextField(
                  controller: _descCtrl,
                  maxLines: 3,
                  decoration: InputDecoration(
                    labelText: 'Nội dung / Ghi chú',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
                const SizedBox(height: 8),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: _switchTitle('Lịch riêng tư', 'Chỉ người tạo nhìn thấy nội dung'),
                  value: _isPrivate,
                  onChanged: (v) => setState(() => _isPrivate = v),
                ),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: _switchTitle('Lịch ẩn danh', 'Người không tham gia chỉ thấy "Bận"'),
                  value: _isAnonymous,
                  onChanged: (v) => setState(() => _isAnonymous = v),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _switchTitle(String label, String hint) {
    return Row(
      children: [
        Flexible(child: Text(label, style: const TextStyle(fontSize: 13.5))),
        const SizedBox(width: 4),
        Tooltip(
          message: hint,
          triggerMode: TooltipTriggerMode.tap,
          child: BrandSlotIcon.lucide(MobileIconSlots.calendarFormHelp, LucideIcons.circleHelp, size: 16, color: WebPalette.neutral400),
        ),
      ],
    );
  }

  Widget _rolePickerRow(String label, int count, VoidCallback onTap) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      dense: true,
      title: Text(label, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(count > 0 ? '$count người' : 'Chọn', style: const TextStyle(fontSize: 12.5, color: WebPalette.info500, fontWeight: FontWeight.w600)),
          const Icon(LucideIcons.chevronRight, size: 18, color: WebPalette.neutral500),
        ],
      ),
      onTap: onTap,
    );
  }
}
