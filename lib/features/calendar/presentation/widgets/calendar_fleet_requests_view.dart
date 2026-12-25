import 'package:flutter/material.dart';
import '../../../../core/theme/text_scale.dart';
import 'package:intl/intl.dart';
import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';

import '../../data/calendar_service.dart';
import 'calendar_fleet_history_view.dart';
import '../../domain/calendar_fleet_request.dart';
import '../../domain/calendar_models.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

/// Đăng ký xe và duyệt trên mobile (cùng luồng với web, tab Điều xe): biểu mẫu đăng ký gọn, "Đăng ký của tôi" kèm trạng thái, và với người
/// có quyền duyệt: danh sách chờ duyệt (ưu tiên cao trước), đăng ký trùng giờ xếp dọc để so sánh, duyệt (chọn xe, tài xế) một hoặc nhiều
/// đăng ký, từ chối hoặc trả lại kèm lý do. Quyền thật do máy chủ kiểm; nút ẩn theo quyền chỉ để gọn.

const _ink = WebPalette.neutral900;
const _muted = WebPalette.neutral500;
const _line = WebPalette.neutral200;

class _Tone {
  final Color bg;
  final Color fg;
  const _Tone(this.bg, this.fg);
}

_Tone _statusTone(CalendarFleetRequest r) {
  if (r.status == 'APPROVED') return r.tripCancelled ? const _Tone(WebPalette.neutral100, WebPalette.neutral600) : const _Tone(WebPalette.success50Xdcfce7, WebPalette.success700X166534);
  if (r.status == 'PENDING') return const _Tone(WebPalette.info100Xdbeafe, WebPalette.info600X1d4ed8);
  if (r.status == 'RETURNED') return const _Tone(WebPalette.primary100Xfef3c7, WebPalette.warning800X92400e);
  if (r.status == 'REJECTED') return const _Tone(WebPalette.danger50Xfee2e2, WebPalette.danger600Xb91c1c);
  return const _Tone(WebPalette.neutral100, WebPalette.neutral600);
}

_Tone _priorityTone(String priority) {
  if (priority == 'URGENT') return const _Tone(WebPalette.danger50Xfee2e2, WebPalette.danger600Xb91c1c);
  if (priority == 'HIGH') return const _Tone(WebPalette.primary100Xfef3c7, WebPalette.warning800X92400e);
  return const _Tone(WebPalette.neutral100, WebPalette.neutral600);
}

Widget _chip(String text, _Tone tone) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: tone.bg, borderRadius: BorderRadius.circular(10)),
      child: Text(text, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: tone.fg)),
    );

Widget _kv(String label, String value) => value.trim().isEmpty
    ? const SizedBox.shrink()
    : Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(width: 96, child: Text(label, style: const TextStyle(fontSize: 12.5, color: _muted))),
            Expanded(child: Text(value, style: const TextStyle(fontSize: 13, color: _ink))),
          ],
        ),
      );

void _snack(BuildContext context, String message, {bool error = false}) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(message), backgroundColor: error ? WebPalette.danger500 : null, behavior: SnackBarBehavior.floating),
  );
}

String _err(Object e) => e.toString().replaceFirst('Exception: ', '');

/// Chọn nhiều mục có ô tìm; trả tập mã đã chọn, hoặc null khi đóng không chọn.
Future<Set<String>?> _pickMany(
  BuildContext context, {
  required String title,
  required List<({String id, String label})> options,
  required Set<String> selected,
}) {
  return showAppModalBottomSheet<Set<String>>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
    builder: (ctx) {
      final chosen = {...selected};
      var query = '';
      return StatefulBuilder(
        builder: (ctx, setSheet) {
          final shown = options.where((o) => query.isEmpty || o.label.toLowerCase().contains(query.toLowerCase())).toList();
          return SafeArea(
            child: SizedBox(
              height: MediaQuery.sizeOf(ctx).height * 0.75,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
                    child: Row(
                      children: [
                        Expanded(child: Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700))),
                        FilledButton(onPressed: () => Navigator.pop(ctx, chosen), child: Text('Xong (${chosen.length})')),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                    child: TextField(
                      decoration: InputDecoration(
                        hintText: 'Tìm',
                        prefixIcon: const Icon(LucideIcons.search, size: 20),
                        isDense: true,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      onChanged: (v) => setSheet(() => query = v.trim()),
                    ),
                  ),
                  Expanded(
                    child: shown.isEmpty
                        ? const Center(child: Text('Không có mục nào.', style: TextStyle(color: _muted)))
                        : ListView(
                            children: [
                              for (final o in shown)
                                CheckboxListTile(
                                  dense: true,
                                  value: chosen.contains(o.id),
                                  title: Text(o.label, style: const TextStyle(fontSize: 13.5)),
                                  onChanged: (v) => setSheet(() => v == true ? chosen.add(o.id) : chosen.remove(o.id)),
                                ),
                            ],
                          ),
                  ),
                ],
              ),
            ),
          );
        },
      );
    },
  );
}

// ============================================================================
// Biểu mẫu đăng ký xe
// ============================================================================

/// Biểu mẫu đăng ký (hoặc sửa khi còn chờ, được trả lại). Đóng trả `true` khi đã gửi.
class FleetRequestFormSheet extends StatefulWidget {
  final CalendarService service;
  final List<CalendarFleetVehicle> vehicles;
  final CalendarFleetRequest? editing;
  final String dayStart;
  final String dayEnd;
  final DateTime initialDate;

  const FleetRequestFormSheet({
    super.key,
    required this.service,
    required this.vehicles,
    this.editing,
    this.dayStart = '07:30',
    this.dayEnd = '17:00',
    required this.initialDate,
  });

  @override
  State<FleetRequestFormSheet> createState() => _FleetRequestFormSheetState();
}

class _FleetRequestFormSheetState extends State<FleetRequestFormSheet> {
  late FleetRequestDraft _draft;
  late FleetDayPart _part;
  final _origin = TextEditingController();
  final _destination = TextEditingController();
  final _purpose = TextEditingController();
  final _passengers = TextEditingController();
  final _note = TextEditingController();
  List<CalendarPeopleTreePerson> _people = const [];
  List<Map<String, String>> _allProjects = const [];
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final e = widget.editing;
    if (e != null) {
      _draft = FleetRequestDraft.fromRequest(e);
      final sameDay = e.startAt.year == e.endAt.year && e.startAt.month == e.endAt.month && e.startAt.day == e.endAt.day;
      final hm = DateFormat('HH:mm');
      _part = FleetDayPart.custom;
      if (sameDay) {
        for (final p in [FleetDayPart.day, FleetDayPart.morning, FleetDayPart.afternoon]) {
          final t = fleetDayPartTimes(p, widget.dayStart, widget.dayEnd)!;
          if (t.start == hm.format(e.startAt) && t.end == hm.format(e.endAt)) _part = p;
        }
      }
    } else {
      final day = DateTime(widget.initialDate.year, widget.initialDate.month, widget.initialDate.day);
      final t = fleetDayPartTimes(FleetDayPart.day, widget.dayStart, widget.dayEnd)!;
      _draft = FleetRequestDraft(start: fleetAtTime(day, t.start), end: fleetAtTime(day, t.end));
      _part = FleetDayPart.day;
    }
    _origin.text = _draft.origin;
    _destination.text = _draft.destination;
    _purpose.text = _draft.purpose;
    _passengers.text = _draft.passengers;
    _note.text = _draft.note;
    _loadLookups();
  }

  Future<void> _loadLookups() async {
    final tree = await widget.service.getPeopleTree().then<CalendarPeopleTree?>((v) => v, onError: (_) => null);
    final projects = await widget.service.getActiveProjects();
    if (!mounted) return;
    setState(() {
      if (tree != null) _people = fleetFlattenPeople(tree);
      _allProjects = projects;
    });
  }

  @override
  void dispose() {
    _origin.dispose();
    _destination.dispose();
    _purpose.dispose();
    _passengers.dispose();
    _note.dispose();
    super.dispose();
  }

  void _applyPart(FleetDayPart part) {
    setState(() {
      _error = null;
      _part = part;
      final times = fleetDayPartTimes(part, widget.dayStart, widget.dayEnd);
      if (times != null) {
        final day = DateTime(_draft.start.year, _draft.start.month, _draft.start.day);
        _draft.start = fleetAtTime(day, times.start);
        _draft.end = fleetAtTime(day, times.end);
      }
    });
  }

  Future<DateTime?> _pickDate(DateTime initial) => showDatePicker(context: context, initialDate: initial, firstDate: DateTime(2024), lastDate: DateTime(2035));

  Future<DateTime?> _pickDateTime(DateTime initial) async {
    final d = await _pickDate(initial);
    if (d == null || !mounted) return null;
    final t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(initial));
    if (t == null || !mounted) return null;
    return DateTime(d.year, d.month, d.day, t.hour, t.minute);
  }

  Future<void> _pickStartDay() async {
    final d = await _pickDate(_draft.start);
    if (d == null) return;
    setState(() {
      _error = null;
      final dur = _draft.end.difference(_draft.start);
      _draft.start = DateTime(d.year, d.month, d.day, _draft.start.hour, _draft.start.minute);
      _draft.end = _part == FleetDayPart.custom ? _draft.start.add(dur) : DateTime(d.year, d.month, d.day, _draft.end.hour, _draft.end.minute);
    });
  }

  String _personName(String id) => _people.where((p) => p.userId == id).map((p) => p.fullName).firstOrNull ?? 'Người dùng';

  Future<void> _pickPeople({required bool passengers}) async {
    final current = passengers ? _draft.passengerUserIds : _draft.notifyUserIds;
    final picked = await _pickMany(
      context,
      title: passengers ? 'Người đi cùng' : 'Báo thêm cho',
      options: [for (final p in _people) (id: p.userId, label: [p.fullName, p.jobTitle ?? ''].where((s) => s.isNotEmpty).join(' · '))],
      selected: current.toSet(),
    );
    if (picked == null) return;
    setState(() => passengers ? _draft.passengerUserIds = picked.toList() : _draft.notifyUserIds = picked.toList());
  }

  Future<void> _pickProjects() async {
    final picked = await _pickMany(
      context,
      title: 'Dự án liên quan',
      options: [for (final p in _allProjects) (id: p['id'] ?? '', label: fleetProjectLabel(p))],
      selected: _draft.projects.map((p) => p['id'] ?? '').toSet(),
    );
    if (picked == null) return;
    setState(() {
      final byId = {for (final p in [..._allProjects, ..._draft.projects]) p['id'] ?? '': p};
      _draft.projects = [for (final id in picked) if (byId[id] != null) byId[id]!];
    });
  }

  Future<void> _submit() async {
    _draft
      ..origin = _origin.text
      ..destination = _destination.text
      ..purpose = _purpose.text
      ..passengers = _passengers.text
      ..note = _note.text;
    final problem = _draft.validate();
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final payload = _draft.toPayload();
      if (widget.editing != null) {
        await widget.service.updateFleetRequest(widget.editing!.id, payload);
      } else {
        await widget.service.createFleetRequest(payload);
      }
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = _err(e);
      });
    }
  }

  InputDecoration _dec(String label) => InputDecoration(labelText: label, border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)), isDense: true);

  Widget _chips<T>(List<T> items, String Function(T) label, void Function(T) onRemove) => items.isEmpty
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [for (final i in items) InputChip(label: Text(label(i), style: const TextStyle(fontSize: 12)), visualDensity: VisualDensity.compact, onDeleted: () => setState(() => onRemove(i)))],
          ),
        );

  @override
  Widget build(BuildContext context) {
    final fmtDay = DateFormat('dd/MM/yyyy');
    final fmtDt = DateFormat('dd/MM/yyyy HH:mm');
    final e = widget.editing;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(e != null ? 'Sửa đăng ký xe' : 'Đăng ký xe', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            if (e != null && e.status == 'RETURNED' && e.decisionNote.isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: WebPalette.primary100Xfef3c7, borderRadius: BorderRadius.circular(10)),
                child: Text('${e.decisionByName ?? 'Người duyệt'} trả lại để chỉnh sửa: ${e.decisionNote}', style: const TextStyle(fontSize: 12.5, color: WebPalette.warning800X92400e)),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: const TextStyle(color: WebPalette.danger500, fontSize: 12.5)),
            ],
            const SizedBox(height: 12),
            Wrap(
              spacing: 6,
              children: [
                for (final p in FleetDayPart.values)
                  ChoiceChip(label: Text(fleetDayPartLabel(p), style: const TextStyle(fontSize: 12)), selected: _part == p, onSelected: (_) => _applyPart(p)),
              ],
            ),
            const SizedBox(height: 8),
            if (_part == FleetDayPart.custom) ...[
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () async {
                        final picked = await _pickDateTime(_draft.start);
                        if (picked != null) {
                          setState(() {
                            _error = null;
                            _draft.start = picked;
                            if (!_draft.end.isAfter(picked)) _draft.end = picked.add(const Duration(hours: 2));
                          });
                        }
                      },
                      child: Text('Đi: ${fmtDt.format(_draft.start)}', style: const TextStyle(fontSize: 11.5)),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () async {
                        final picked = await _pickDateTime(_draft.end);
                        if (picked != null) {
                          setState(() {
                            _error = null;
                            _draft.end = picked;
                          });
                        }
                      },
                      child: Text('Về: ${fmtDt.format(_draft.end)}', style: const TextStyle(fontSize: 11.5)),
                    ),
                  ),
                ],
              ),
            ] else
              OutlinedButton.icon(
                onPressed: _pickStartDay,
                icon: BrandSlotIcon.lucide(MobileIconSlots.calendarFormDate, LucideIcons.calendar, size: 18),
                label: Text('Ngày đi: ${fmtDay.format(_draft.start)} (${DateFormat('HH:mm').format(_draft.start)} - ${DateFormat('HH:mm').format(_draft.end)})', style: const TextStyle(fontSize: 12.5)),
              ),
            const SizedBox(height: 10),
            TextField(controller: _origin, decoration: _dec('Điểm đi')),
            const SizedBox(height: 8),
            TextField(controller: _destination, decoration: _dec('Điểm đến *')),
            const SizedBox(height: 8),
            TextField(controller: _purpose, minLines: 2, maxLines: 4, decoration: _dec('Mục đích, nội dung chuyến đi *')),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _pickProjects,
              icon: BrandSlotIcon.lucide(MobileIconSlots.calendarFleetRequestProjects, LucideIcons.folderOpen, size: 18),
              label: Text(_draft.projects.isEmpty ? 'Dự án liên quan' : 'Dự án liên quan (${_draft.projects.length})'),
            ),
            _chips<Map<String, String>>(_draft.projects, fleetProjectLabel, (p) => _draft.projects.remove(p)),
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: TextField(controller: _passengers, keyboardType: TextInputType.number, decoration: _dec('Số người đi'))),
                const SizedBox(width: 8),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: _draft.priority,
                    decoration: _dec('Mức ưu tiên'),
                    items: [for (final p in kFleetRequestPriorities) DropdownMenuItem(value: p, child: Text(fleetRequestPriorityLabel(p)))],
                    onChanged: (v) => setState(() => _draft.priority = v ?? 'NORMAL'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _people.isEmpty ? null : () => _pickPeople(passengers: true),
              icon: BrandSlotIcon.lucide(MobileIconSlots.calendarFleetRequestPassengers, LucideIcons.users, size: 18),
              label: Text(_draft.passengerUserIds.isEmpty ? 'Người đi cùng (không bắt buộc)' : 'Người đi cùng (${_draft.passengerUserIds.length})'),
            ),
            _chips<String>(_draft.passengerUserIds, _personName, (id) => _draft.passengerUserIds.remove(id)),
            const SizedBox(height: 8),
            DropdownButtonFormField<String?>(
              initialValue: widget.vehicles.any((v) => v.id == _draft.preferredVehicleId) ? _draft.preferredVehicleId : null,
              decoration: _dec('Xe mong muốn (không bắt buộc)'),
              items: [
                const DropdownMenuItem<String?>(value: null, child: Text('Không chọn')),
                ...widget.vehicles.map((v) => DropdownMenuItem<String?>(value: v.id, child: Text(v.displayLabel, overflow: TextOverflow.ellipsis))),
              ],
              onChanged: (v) => setState(() => _draft.preferredVehicleId = v),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _people.isEmpty ? null : () => _pickPeople(passengers: false),
              icon: BrandSlotIcon.lucide(MobileIconSlots.calendarFleetRequestNotify, LucideIcons.bell, size: 18),
              label: Text(_draft.notifyUserIds.isEmpty ? 'Báo thêm cho người khác (không bắt buộc)' : 'Báo thêm cho người khác (${_draft.notifyUserIds.length})'),
            ),
            _chips<String>(_draft.notifyUserIds, _personName, (id) => _draft.notifyUserIds.remove(id)),
            const SizedBox(height: 8),
            TextField(controller: _note, minLines: 1, maxLines: 3, decoration: _dec('Ghi chú')),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _saving ? null : _submit,
                child: _saving ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : Text(e != null ? 'Gửi lại' : 'Gửi đăng ký'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// Chi tiết đăng ký của tôi
// ============================================================================

/// Chi tiết một đăng ký (người đăng ký xem): trạng thái, lý do, xe đã xếp; còn chờ hoặc được trả lại thì Sửa, Huỷ đăng ký.
/// Đóng trả `'edit'`, `'cancel'` hoặc null.
class FleetRequestDetailSheet extends StatelessWidget {
  final CalendarService service;
  final CalendarFleetRequest request;
  final bool mine;

  const FleetRequestDetailSheet({super.key, required this.service, required this.request, required this.mine});

  @override
  Widget build(BuildContext context) {
    final r = request;
    final tone = _statusTone(r);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 12),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  BrandSlotIcon.lucide(MobileIconSlots.calendarFleetRequests, LucideIcons.clipboardList, color: WebPalette.info700X0284c7),
                  const SizedBox(width: 8),
                  const Expanded(child: Text('Đăng ký xe', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: _ink))),
                  _chip(r.statusLabel, tone),
                ],
              ),
              const SizedBox(height: 12),
              if (r.status == 'RETURNED' || r.status == 'REJECTED')
                Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(color: tone.bg, borderRadius: BorderRadius.circular(10)),
                  child: Text(
                    '${r.status == 'REJECTED' ? 'Bị từ chối' : 'Trả lại để chỉnh sửa'} bởi ${r.decisionByName ?? 'người duyệt'}: ${r.decisionNote}',
                    style: TextStyle(fontSize: 12.5, color: tone.fg),
                  ),
                ),
              if (r.status == 'APPROVED' && r.dispatchPlateNo != null)
                _kv('Xe đã xếp', [r.dispatchPlateNo, r.dispatchVehicleName].where((s) => (s ?? '').isNotEmpty).join(' · ')),
              if (r.status == 'APPROVED') _kv('Tài xế', r.dispatchDriverName ?? 'Không có tài xế'),
              if (!mine) _kv('Người đăng ký', r.requesterName),
              _kv('Thời gian', fleetRequestWhen(r.startAt, r.endAt)),
              _kv('Điểm đi', r.origin),
              _kv('Điểm đến', r.destination),
              _kv('Mục đích', r.purpose),
              _kv('Dự án', r.projects.map(fleetProjectLabel).join('\n')),
              _kv('Ưu tiên', fleetRequestPriorityLabel(r.priority)),
              _kv('Số người đi', r.passengers?.toString() ?? ''),
              _kv('Đi cùng', r.passengerUsers.map((p) => p.name).join(', ')),
              _kv('Xe mong muốn', r.preferredVehicleName ?? ''),
              _kv('Báo thêm cho', r.notifyUsers.map((p) => p.name).join(', ')),
              _kv('Ghi chú', r.note),
              if (r.status == 'APPROVED' && r.dispatchId != null) ...[
                const SizedBox(height: 4),
                const Text('Lịch sử điều chỉnh chuyến', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: _ink)),
                const SizedBox(height: 6),
                FleetHistoryView(service: service, dispatchId: r.dispatchId!),
              ],
              if (mine && r.isEditable) ...[
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => Navigator.pop(context, 'cancel'),
                        icon: BrandSlotIcon.lucide(MobileIconSlots.calendarFleetRequestCancel, LucideIcons.circleX, size: 18, color: WebPalette.danger500),
                        label: const Text('Huỷ đăng ký', style: TextStyle(color: WebPalette.danger500)),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () => Navigator.pop(context, 'edit'),
                        icon: BrandSlotIcon.lucide(MobileIconSlots.calendarFleetRequestEdit, LucideIcons.pencil, size: 18),
                        label: Text(r.status == 'RETURNED' ? 'Sửa, gửi lại' : 'Sửa'),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// Duyệt một đăng ký
// ============================================================================

/// Hộp duyệt: nội dung, các đăng ký và chuyến trùng giờ xếp dọc (đăng ký này đầu tiên, tô nổi), chọn xe và tài xế rồi Duyệt,
/// hoặc Từ chối, Trả lại kèm lý do. Đóng trả thông báo tiếng Việt khi đã xử lý (null khi đóng không làm gì).
class FleetRequestReviewSheet extends StatefulWidget {
  final CalendarService service;
  final CalendarFleetRequest request;
  final List<CalendarFleetVehicle> vehicles;
  final List<CalendarFleetDriver> drivers;

  const FleetRequestReviewSheet({super.key, required this.service, required this.request, required this.vehicles, required this.drivers});

  @override
  State<FleetRequestReviewSheet> createState() => _FleetRequestReviewSheetState();
}

class _FleetRequestReviewSheetState extends State<FleetRequestReviewSheet> {
  late String _vehicleId;
  String _driverId = '';
  String _mode = 'idle'; // idle | reject | return
  final _reason = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final r = widget.request;
    _vehicleId = (r.preferredVehicleId != null && !r.busyVehicleIds.contains(r.preferredVehicleId)) ? r.preferredVehicleId! : '';
  }

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() work, String message) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await work();
      if (!mounted) return;
      Navigator.pop(context, message);
    } on FleetConflictException catch (c) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = c.message;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = _err(e);
      });
    }
  }

  void _approve() {
    if (_vehicleId.isEmpty) {
      setState(() => _error = 'Chọn xe để duyệt.');
      return;
    }
    _run(() => widget.service.approveFleetRequest(widget.request.id, vehicleId: _vehicleId, driverId: _driverId), 'Đã duyệt đăng ký, chuyến đã lên lịch.');
  }

  void _decide() {
    final reason = _reason.text.trim();
    if (reason.isEmpty) {
      setState(() => _error = 'Nhập lý do.');
      return;
    }
    final reject = _mode == 'reject';
    _run(
      () => reject ? widget.service.rejectFleetRequest(widget.request.id, reason) : widget.service.returnFleetRequest(widget.request.id, reason),
      reject ? 'Đã từ chối đăng ký.' : 'Đã trả lại để chỉnh sửa.',
    );
  }

  Widget _versus({required String title, required String line1, required String line2, required String note, Color? border, Color? fill, Color? noteColor, Widget? trailing}) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(color: fill ?? Colors.white, borderRadius: BorderRadius.circular(10), border: Border.all(color: border ?? _line)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [Expanded(child: Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700))), ?trailing]),
          const SizedBox(height: 2),
          Text(line1, style: const TextStyle(fontSize: 12.5, color: WebPalette.neutral700)),
          if (line2.isNotEmpty) Text(line2, style: const TextStyle(fontSize: 12.5, color: WebPalette.neutral700)),
          const SizedBox(height: 2),
          Text(note, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: noteColor ?? _muted)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.request;
    final vehicles = widget.vehicles.where((v) => v.active).toList();
    final drivers = widget.drivers.where((d) => d.active).toList();
    final busyVehicles = r.busyVehicleIds;
    final busyDrivers = r.busyDriverIds;
    final seatsShort = (() {
      final v = vehicles.where((x) => x.id == _vehicleId).firstOrNull;
      final seats = v?.seats;
      return v != null && seats != null && r.passengers != null && r.passengers! > seats ? 'Xe ${v.plateNo} chỉ có $seats chỗ, đăng ký ${r.passengers} người.' : null;
    })();
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(child: Text('Duyệt đăng ký xe', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700))),
                  _chip(fleetRequestPriorityLabel(r.priority), _priorityTone(r.priority)),
                ],
              ),
              const SizedBox(height: 10),
              _kv('Người đăng ký', r.requesterName),
              _kv('Thời gian', fleetRequestWhen(r.startAt, r.endAt)),
              _kv('Điểm đi', r.origin),
              _kv('Điểm đến', r.destination),
              _kv('Mục đích', r.purpose),
              _kv('Dự án', r.projectCodes),
              _kv('Số người đi', r.passengers?.toString() ?? ''),
              _kv('Đi cùng', r.passengerUsers.map((p) => p.name).join(', ')),
              _kv('Xe mong muốn', r.preferredVehicleName ?? ''),
              _kv('Báo thêm cho', r.notifyUsers.map((p) => p.name).join(', ')),
              _kv('Ghi chú', r.note),
              if (r.conflictCount > 0) ...[
                const SizedBox(height: 4),
                Text('Trùng giờ: so sánh để chọn (${r.conflictCount})', style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                _versus(
                  title: r.requesterName,
                  trailing: _chip(fleetRequestPriorityLabel(r.priority), _priorityTone(r.priority)),
                  line1: fleetRequestWhen(r.startAt, r.endAt),
                  line2: [r.destination, r.projectCodes].where((s) => s.isNotEmpty).join(' · '),
                  note: 'Đăng ký đang xem',
                  border: WebPalette.info500,
                  fill: WebPalette.neutral100Xeff6ff,
                ),
                for (final x in r.rivals)
                  _versus(
                    title: x.requesterName,
                    trailing: _chip(fleetRequestPriorityLabel(x.priority), _priorityTone(x.priority)),
                    line1: fleetRequestWhen(x.startAt, x.endAt),
                    line2: [x.destination, x.projects.join(', ')].where((s) => s.isNotEmpty).join(' · '),
                    note: x.sameVehicle ? 'Cùng chọn một xe mong muốn' : 'Đăng ký khác đang chờ duyệt',
                    noteColor: x.sameVehicle ? WebPalette.warning700Xb45309 : _muted,
                  ),
                for (final b in r.busy)
                  _versus(
                    title: 'Xe ${b.plateNo}${(b.driverName ?? '').isNotEmpty ? ', tài xế ${b.driverName}' : ''}',
                    line1: fleetRequestWhen(b.startAt, b.endAt),
                    line2: [b.destination, b.requesterName].where((s) => s.isNotEmpty).join(' · '),
                    note: 'Chuyến đã xếp, xe này đang bận',
                    border: WebPalette.primary400Xfcd34d,
                    fill: WebPalette.primary50,
                    noteColor: WebPalette.warning700Xb45309,
                  ),
              ],
              const Divider(height: 20),
              if (_error != null) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(_error!, style: const TextStyle(color: WebPalette.danger500, fontSize: 12.5))),
              if (_mode == 'idle') ...[
                DropdownButtonFormField<String>(
                  initialValue: _vehicleId.isEmpty ? null : _vehicleId,
                  isExpanded: true,
                  decoration: InputDecoration(labelText: 'Xe *', border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)), isDense: true),
                  items: [for (final v in vehicles) DropdownMenuItem(value: v.id, child: Text('${v.displayLabel}${busyVehicles.contains(v.id) ? ' - đang bận' : ''}', overflow: TextOverflow.ellipsis))],
                  onChanged: (v) => setState(() {
                    _error = null;
                    _vehicleId = v ?? '';
                  }),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: _driverId.isEmpty ? null : _driverId,
                  isExpanded: true,
                  decoration: InputDecoration(labelText: 'Tài xế (để trống nếu tự lái)', border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)), isDense: true),
                  items: [for (final d in drivers) DropdownMenuItem(value: d.id, child: Text('${d.name}${busyDrivers.contains(d.id) ? ' - đang bận' : ''}', overflow: TextOverflow.ellipsis))],
                  onChanged: (v) => setState(() => _driverId = v ?? ''),
                ),
                if (seatsShort != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(seatsShort, style: const TextStyle(fontSize: 12, color: WebPalette.warning700Xb45309))),
                if (_vehicleId.isNotEmpty && busyVehicles.contains(_vehicleId))
                  const Padding(padding: EdgeInsets.only(top: 6), child: Text('Xe này trùng giờ, chọn xe khác.', style: TextStyle(fontSize: 12, color: WebPalette.warning700Xb45309))),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _busy ? null : _approve,
                    icon: _busy ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : BrandSlotIcon.lucide(MobileIconSlots.calendarFleetRequestApprove, LucideIcons.check, size: 18),
                    label: const Text('Duyệt và xếp xe'),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _busy ? null : () => setState(() => _mode = 'return'),
                        child: const Text('Trả lại'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _busy ? null : () => setState(() => _mode = 'reject'),
                        child: const Text('Từ chối', style: TextStyle(color: WebPalette.danger500)),
                      ),
                    ),
                  ],
                ),
              ] else ...[
                TextField(
                  controller: _reason,
                  autofocus: true,
                  minLines: 2,
                  maxLines: 4,
                  maxLength: 1000,
                  decoration: InputDecoration(
                    labelText: _mode == 'reject' ? 'Lý do từ chối *' : 'Cần chỉnh sửa gì *',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
                Row(
                  children: [
                    Expanded(child: OutlinedButton(onPressed: _busy ? null : () => setState(() => _mode = 'idle'), child: const Text('Quay lại'))),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton(
                        style: FilledButton.styleFrom(backgroundColor: _mode == 'reject' ? WebPalette.danger500 : null, foregroundColor: _mode == 'reject' ? Colors.white : null),
                        onPressed: _busy ? null : _decide,
                        child: Text(_mode == 'reject' ? 'Xác nhận từ chối' : 'Xác nhận trả lại'),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// Màn "Đăng ký xe"
// ============================================================================

/// Màn Đăng ký xe: tab "Chờ duyệt" (người duyệt), "Đăng ký của tôi", "Lịch sử" (người duyệt). Mở từ nút ở tab Điều xe hoặc từ thông báo.
class FleetRequestsScreen extends StatefulWidget {
  final CalendarService service;
  final List<CalendarFleetVehicle> vehicles;
  final List<CalendarFleetDriver> drivers;
  final bool canRequest;
  final bool canApprove;

  /// Luồng đang bật: tắt thì không đăng ký mới được (đăng ký đang chờ vẫn duyệt được).
  final bool enabled;
  final String dayStart;
  final String dayEnd;
  final String initialTab; // queue | mine | all

  /// Mở thẳng đăng ký này (thông báo `?fleetRequest=<id>`).
  final String? focusRequestId;

  const FleetRequestsScreen({
    super.key,
    required this.service,
    required this.vehicles,
    required this.drivers,
    required this.canRequest,
    required this.canApprove,
    required this.enabled,
    this.dayStart = '07:30',
    this.dayEnd = '17:00',
    this.initialTab = 'queue',
    this.focusRequestId,
  });

  @override
  State<FleetRequestsScreen> createState() => _FleetRequestsScreenState();
}

class _FleetRequestsScreenState extends State<FleetRequestsScreen> with SingleTickerProviderStateMixin {
  late final List<String> _tabs;
  late final TabController _controller;
  final Map<String, List<CalendarFleetRequest>> _data = {};
  final Map<String, String?> _errors = {};
  final Set<String> _loading = {};
  final Map<String, FleetBatchPick> _picks = {};
  final Set<String> _selected = {};
  String _historyStatus = '';
  bool _batchBusy = false;
  bool _changed = false;

  static const _titles = {'queue': 'Chờ duyệt', 'mine': 'Của tôi', 'all': 'Lịch sử'};

  @override
  void initState() {
    super.initState();
    _tabs = [if (widget.canApprove) 'queue', if (widget.canRequest) 'mine', if (widget.canApprove) 'all'];
    final start = _tabs.indexOf(widget.initialTab);
    _controller = TabController(length: _tabs.isEmpty ? 1 : _tabs.length, vsync: this, initialIndex: start < 0 ? 0 : start);
    _controller.addListener(() {
      if (!_controller.indexIsChanging) _ensureLoaded(_tabs[_controller.index]);
    });
    if (_tabs.isNotEmpty) _ensureLoaded(_tabs[_controller.index]);
    final focus = widget.focusRequestId;
    if (focus != null && focus.isNotEmpty) WidgetsBinding.instance.addPostFrameCallback((_) => _openFocused(focus));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _ensureLoaded(String tab, {bool force = false}) async {
    if (!force && (_data.containsKey(tab) || _loading.contains(tab))) return;
    setState(() {
      _loading.add(tab);
      _errors[tab] = null;
    });
    try {
      final rows = await widget.service.getFleetRequests(tab, status: tab == 'all' ? _historyStatus : null);
      if (!mounted) return;
      setState(() {
        _data[tab] = rows;
        _loading.remove(tab);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading.remove(tab);
        _errors[tab] = _err(e);
      });
    }
  }

  Future<void> _reloadAll() async {
    final loaded = _data.keys.toList();
    _data.clear();
    _selected.clear();
    for (final tab in loaded) {
      await _ensureLoaded(tab, force: true);
    }
  }

  Future<void> _openFocused(String id) async {
    try {
      final request = await widget.service.getFleetRequest(id);
      if (!mounted) return;
      await _open(request, fromTab: widget.canApprove && request.isPending ? 'queue' : 'mine');
    } catch (e) {
      if (mounted) _snack(context, _err(e), error: true);
    }
  }

  Future<void> _openForm({CalendarFleetRequest? editing}) async {
    final sent = await showAppModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
      builder: (_) => FleetRequestFormSheet(
        service: widget.service,
        vehicles: widget.vehicles.where((v) => v.active).toList(),
        editing: editing,
        dayStart: widget.dayStart,
        dayEnd: widget.dayEnd,
        initialDate: DateTime.now(),
      ),
    );
    if (sent == true && mounted) {
      _changed = true;
      _snack(context, editing != null ? 'Đã gửi lại đăng ký xe.' : 'Đã gửi đăng ký xe. Chờ người phụ trách duyệt.');
      await _reloadAll();
    }
  }

  Future<void> _open(CalendarFleetRequest r, {required String fromTab}) async {
    if (widget.canApprove && r.isPending && fromTab != 'mine') {
      final message = await showAppModalBottomSheet<String>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.white,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
        builder: (_) => FleetRequestReviewSheet(service: widget.service, request: r, vehicles: widget.vehicles, drivers: widget.drivers),
      );
      if (message != null && mounted) {
        _changed = true;
        _snack(context, message);
        await _reloadAll();
      }
      return;
    }
    final action = await showAppModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
      builder: (_) => FleetRequestDetailSheet(service: widget.service, request: r, mine: fromTab == 'mine' && widget.canRequest),
    );
    if (!mounted) return;
    if (action == 'edit') await _openForm(editing: r);
    if (action == 'cancel') await _confirmCancel(r);
  }

  Future<void> _confirmCancel(CalendarFleetRequest r) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Huỷ đăng ký xe?'),
        content: const Text('Người duyệt sẽ không còn thấy đăng ký này.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Giữ lại')),
          FilledButton(style: FilledButton.styleFrom(backgroundColor: WebPalette.danger500, foregroundColor: Colors.white), onPressed: () => Navigator.pop(ctx, true), child: const Text('Huỷ đăng ký')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await widget.service.cancelFleetRequest(r.id);
      if (!mounted) return;
      _changed = true;
      _snack(context, 'Đã huỷ đăng ký xe.');
      await _reloadAll();
    } catch (e) {
      if (mounted) _snack(context, _err(e), error: true);
    }
  }

  FleetBatchPick _pickOf(CalendarFleetRequest r) {
    final own = _picks[r.id];
    if (own != null) return own;
    final preferred = r.preferredVehicleId;
    return FleetBatchPick(vehicleId: preferred != null && !r.busyVehicleIds.contains(preferred) ? preferred : '');
  }

  Future<void> _approveSelected() async {
    final rows = (_data['queue'] ?? const []).where((r) => _selected.contains(r.id)).toList();
    final built = buildFleetBatch(rows, {for (final r in rows) r.id: _pickOf(r)});
    if (built.error != null) {
      _snack(context, built.error!, error: true);
      return;
    }
    setState(() => _batchBusy = true);
    try {
      await widget.service.approveFleetRequestsBatch(built.payload!);
      if (!mounted) return;
      _changed = true;
      _picks.clear();
      _snack(context, 'Đã duyệt ${rows.length} đăng ký, chuyến đã lên lịch.');
      await _reloadAll();
    } catch (e) {
      if (mounted) _snack(context, _err(e), error: true);
    } finally {
      if (mounted) setState(() => _batchBusy = false);
    }
  }

  Widget _card(CalendarFleetRequest r, String tab) {
    final queue = tab == 'queue';
    final pick = _pickOf(r);
    final vehicles = widget.vehicles.where((v) => v.active).toList();
    final drivers = widget.drivers.where((d) => d.active).toList();
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: _line)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => _open(r, fromTab: tab),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (queue)
                    Padding(
                      padding: const EdgeInsets.only(right: 8, top: 2),
                      child: SizedBox(
                        width: 24,
                        height: 24,
                        child: Checkbox(
                          value: _selected.contains(r.id),
                          onChanged: (v) => setState(() => v == true ? _selected.add(r.id) : _selected.remove(r.id)),
                        ),
                      ),
                    ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(tab == 'mine' ? r.destination : r.requesterName, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: _ink)),
                            ),
                            const SizedBox(width: 6),
                            _chip(queue ? fleetRequestPriorityLabel(r.priority) : r.statusLabel, queue ? _priorityTone(r.priority) : _statusTone(r)),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(fleetRequestWhen(r.startAt, r.endAt), style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: WebPalette.info800X0369a1)),
                        Text([if (tab != 'mine') r.destination, r.purpose, r.projectCodes].where((s) => s.isNotEmpty).join(' · '), style: const TextStyle(fontSize: 12.5, color: WebPalette.neutral600)),
                        if (r.dispatchPlateNo != null) Text('Xe ${r.dispatchPlateNo}${(r.dispatchDriverName ?? '').isNotEmpty ? ' · ${r.dispatchDriverName}' : ''}', style: const TextStyle(fontSize: 12.5, color: WebPalette.success700X166534)),
                        if (!queue && r.decisionNote.isNotEmpty) Text('Lý do: ${r.decisionNote}', style: const TextStyle(fontSize: 12, color: _muted)),
                        if (tab == 'all') Padding(padding: const EdgeInsets.only(top: 3), child: _chip(r.statusLabel, _statusTone(r))),
                        if (queue && r.conflictCount > 0)
                          Padding(
                            padding: const EdgeInsets.only(top: 3),
                            child: Text('${r.conflictCount} trùng giờ', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: WebPalette.warning700Xb45309)),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (queue)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
              child: Column(
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: pick.vehicleId.isEmpty ? null : pick.vehicleId,
                    isExpanded: true,
                    decoration: InputDecoration(labelText: 'Xe', border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)), isDense: true),
                    items: [for (final v in vehicles) DropdownMenuItem(value: v.id, child: Text('${v.displayLabel}${r.busyVehicleIds.contains(v.id) ? ' - đang bận' : ''}', overflow: TextOverflow.ellipsis))],
                    onChanged: (v) => setState(() => _picks[r.id] = FleetBatchPick(vehicleId: v ?? '', driverId: pick.driverId)),
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    initialValue: pick.driverId.isEmpty ? null : pick.driverId,
                    isExpanded: true,
                    decoration: InputDecoration(labelText: 'Tài xế (không bắt buộc)', border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)), isDense: true),
                    items: [for (final d in drivers) DropdownMenuItem(value: d.id, child: Text('${d.name}${r.busyDriverIds.contains(d.id) ? ' - đang bận' : ''}', overflow: TextOverflow.ellipsis))],
                    onChanged: (v) => setState(() => _picks[r.id] = FleetBatchPick(vehicleId: pick.vehicleId, driverId: v ?? '')),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _tabBody(String tab) {
    final rows = _data[tab];
    final error = _errors[tab];
    if (rows == null && error == null) return const Center(child: CircularProgressIndicator(strokeWidth: 2));
    final empty = tab == 'queue' ? 'Không có đăng ký nào đang chờ duyệt.' : tab == 'mine' ? 'Bạn chưa có đăng ký xe nào.' : 'Chưa có đăng ký xe nào.';
    return Column(
      children: [
        if (tab == 'all')
          SizedBox(
            height: scaledExtent(context, 46),
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              children: [
                for (final s in const ['', ...kFleetRequestStatuses])
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(s.isEmpty ? 'Tất cả' : fleetRequestStatusLabel(s), style: const TextStyle(fontSize: 11.5)),
                      selected: _historyStatus == s,
                      visualDensity: VisualDensity.compact,
                      onSelected: (_) {
                        setState(() => _historyStatus = s);
                        _ensureLoaded('all', force: true);
                      },
                    ),
                  ),
              ],
            ),
          ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () => _ensureLoaded(tab, force: true),
            child: error != null
                ? ListView(padding: const EdgeInsets.all(20), children: [
                    Text(error, textAlign: TextAlign.center, style: const TextStyle(color: WebPalette.danger500)),
                    const SizedBox(height: 10),
                    OutlinedButton(onPressed: () => _ensureLoaded(tab, force: true), child: const Text('Thử lại')),
                  ])
                : (rows ?? const []).isEmpty
                    ? ListView(children: [const SizedBox(height: 40), Center(child: Text(empty, style: const TextStyle(color: WebPalette.neutral400, fontSize: 13)))])
                    : ListView(
                        padding: const EdgeInsets.fromLTRB(14, 10, 14, 90),
                        children: [for (final r in rows!) _card(r, tab)],
                      ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final queueCount = (_data['queue'] ?? const []).length;
    final showBatch = _tabs.isNotEmpty && _tabs[_controller.index] == 'queue' && _selected.isNotEmpty;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.pop(context, _changed);
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Đăng ký xe'),
          bottom: _tabs.length > 1
              ? TabBar(
                  controller: _controller,
                  onTap: (i) => setState(() {}),
                  tabs: [for (final t in _tabs) Tab(text: t == 'queue' && queueCount > 0 ? '${_titles[t]} ($queueCount)' : _titles[t])],
                )
              : null,
        ),
        floatingActionButton: widget.canRequest && widget.enabled && !showBatch
            ? FloatingActionButton.extended(
                onPressed: () => _openForm(),
                icon: BrandSlotIcon.lucide(MobileIconSlots.calendarFleetRequestCreate, LucideIcons.plus),
                label: const Text('Đăng ký xe', style: TextStyle(fontWeight: FontWeight.w700)),
              )
            : null,
        bottomNavigationBar: showBatch
            ? SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
                  child: FilledButton.icon(
                    onPressed: _batchBusy ? null : _approveSelected,
                    icon: _batchBusy ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : BrandSlotIcon.lucide(MobileIconSlots.calendarFleetApproveSelected, LucideIcons.checkCheck, size: 18),
                    label: Text('Duyệt đã chọn (${_selected.length})'),
                  ),
                ),
              )
            : null,
        body: _tabs.isEmpty
            ? const Center(child: Text('Bạn chưa có quyền đăng ký xe.', style: TextStyle(color: _muted)))
            : Column(
                children: [
                  if (!widget.enabled)
                    Container(
                      width: double.infinity,
                      color: WebPalette.primary100Xfef3c7,
                      padding: const EdgeInsets.all(10),
                      child: const Text('Đang tắt nhận đăng ký xe mới.', style: TextStyle(fontSize: 12.5, color: WebPalette.warning800X92400e)),
                    ),
                  Expanded(
                    child: _tabs.length > 1
                        ? TabBarView(controller: _controller, children: [for (final t in _tabs) _tabBody(t)])
                        : _tabBody(_tabs.first),
                  ),
                ],
              ),
      ),
    );
  }
}
