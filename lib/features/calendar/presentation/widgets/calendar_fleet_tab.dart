import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../data/calendar_service.dart';
import '../../domain/calendar_models.dart';
import '../../../../core/theme/text_scale.dart';

/// Tab "Điều xe" trong Lịch biểu (`/api/platform/v1/calendar/fleet...` — Mục 2).
class CalendarFleetTab extends StatefulWidget {
  final CalendarService service;
  final DateTime focusedMonth;
  final bool canDispatch;
  final VoidCallback? onChanged;

  /// Lịch điều xe cần mở ngay sau lần tải đầu (liên kết thông báo `?dispatch=<id>`).
  final String? focusDispatchId;

  const CalendarFleetTab({
    super.key,
    required this.service,
    required this.focusedMonth,
    required this.canDispatch,
    this.onChanged,
    this.focusDispatchId,
  });

  @override
  State<CalendarFleetTab> createState() => _CalendarFleetTabState();
}

class _CalendarFleetTabState extends State<CalendarFleetTab> {
  List<CalendarFleetVehicle> _vehicles = const [];
  List<CalendarFleetDriver> _drivers = const [];
  List<CalendarFleetDispatch> _dispatches = const [];
  String? _selectedVehicleId;
  bool _loading = true;
  String? _error;

  /// Đã xử lý liên kết mở lịch điều xe chưa (chỉ một lần cho mỗi lần mở màn).
  bool _focusHandled = false;

  /// Lịch đang được tô sáng (mở từ thông báo).
  String? _highlightId;

  @override
  void initState() {
    super.initState();
    _load().then((_) => _openFocusedDispatch());
  }

  /// Web `calendar-screen.tsx`: tìm lịch điều xe trong tháng quanh `at`, mở hộp thoại của nó; không thấy thì báo một dòng.
  void _openFocusedDispatch() {
    final id = widget.focusDispatchId;
    if (_focusHandled || id == null || id.isEmpty || !mounted || _error != null) return;
    _focusHandled = true;
    CalendarFleetDispatch? found;
    for (final d in _dispatches) {
      if (d.id == id) found = d;
    }
    if (found == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Lịch điều xe này không còn (đã huỷ hoặc đã đổi).'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    setState(() => _highlightId = found!.id);
    _showDispatchDetail(found);
  }

  Future<void> _showDispatchDetail(CalendarFleetDispatch d) async {
    final dFmt = DateFormat('dd/MM/yyyy HH:mm');
    Widget line(String label, String value) => value.isEmpty
        ? const SizedBox.shrink()
        : Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 96,
                  child: Text(label, style: const TextStyle(fontSize: 12.5, color: Color(0xFF64748B))),
                ),
                Expanded(
                  child: Text(value, style: const TextStyle(fontSize: 13, color: Color(0xFF0F172A))),
                ),
              ],
            ),
          );
    final action = await showAppModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.white,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.directions_car_rounded, color: Color(0xFF0284C7)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      d.vehiclePlateNo.isNotEmpty ? '${d.vehicleName} · ${d.vehiclePlateNo}' : d.vehicleName,
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Color(0xFF0F172A)),
                    ),
                  ),
                  if (d.isCancelled)
                    const Text(
                      'Đã huỷ',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFFB91C1C)),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              line('Thời gian', '${dFmt.format(d.startAt)} → ${dFmt.format(d.endAt)}'),
              line('Tài xế', d.driverName ?? ''),
              line('Nơi đến', d.destination),
              line('Mục đích', d.purpose),
              line('Người đi cùng', d.passengers),
              line('Người dùng xe', d.requesterName ?? ''),
              line('Ghi chú', d.note),
              if (widget.canDispatch && !d.isCancelled) ...[
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => Navigator.pop(ctx, 'cancel'),
                        icon: const Icon(Icons.cancel_outlined, size: 18, color: Color(0xFFDC2626)),
                        label: const Text('Huỷ lịch', style: TextStyle(color: Color(0xFFDC2626))),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () => Navigator.pop(ctx, 'edit'),
                        icon: const Icon(Icons.edit_outlined, size: 18),
                        label: const Text('Sửa'),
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
    if (!mounted) return;
    if (action == 'edit') await _openDispatchForm(editing: d);
    if (action == 'cancel') await _confirmCancel(d);
  }

  @override
  void didUpdateWidget(covariant CalendarFleetTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.focusedMonth.year != widget.focusedMonth.year ||
        oldWidget.focusedMonth.month != widget.focusedMonth.month) {
      _load();
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final from = DateTime(widget.focusedMonth.year, widget.focusedMonth.month, 1);
      final to = DateTime(widget.focusedMonth.year, widget.focusedMonth.month + 1, 0, 23, 59, 59);
      final results = await Future.wait([
        widget.service.getFleet(),
        widget.service.getFleetDispatches(
          from: from,
          to: to,
          vehicleIds: _selectedVehicleId != null ? [_selectedVehicleId!] : null,
        ),
      ]);
      if (!mounted) return;
      final fleet = results[0] as ({List<CalendarFleetVehicle> vehicles, List<CalendarFleetDriver> drivers});
      final list = results[1] as List<CalendarFleetDispatch>;
      list.sort((a, b) => a.startAt.compareTo(b.startAt));
      setState(() {
        _vehicles = fleet.vehicles;
        _drivers = fleet.drivers;
        _dispatches = list;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _openDispatchForm({CalendarFleetDispatch? editing}) async {
    final saved = await showAppModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
      builder: (_) => _FleetDispatchFormSheet(
        service: widget.service,
        vehicles: _vehicles.where((v) => v.active).toList(),
        drivers: _drivers.where((d) => d.active).toList(),
        editing: editing,
      ),
    );
    if (saved == true && mounted) {
      await _load();
      widget.onChanged?.call();
    }
  }

  Future<void> _confirmCancel(CalendarFleetDispatch item) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Huỷ lịch điều xe?'),
        content: Text('Huỷ lịch xe ${item.vehicleName} (${item.vehiclePlateNo})? Lịch vẫn lưu để tra cứu nhưng không còn chiếm xe.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Đóng')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFFDC2626)),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Huỷ lịch'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await widget.service.cancelFleetDispatch(item.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Đã huỷ lịch điều xe.'), behavior: SnackBarBehavior.floating),
      );
      await _load();
      widget.onChanged?.call();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
          backgroundColor: const Color(0xFFDC2626),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  String _fmtRange(DateTime start, DateTime end) {
    final dFmt = DateFormat('dd/MM');
    final tFmt = DateFormat('HH:mm');
    if (start.year == end.year && start.month == end.month && start.day == end.day) {
      return '${dFmt.format(start)} · ${tFmt.format(start)} – ${tFmt.format(end)}';
    }
    return '${dFmt.format(start)} ${tFmt.format(start)} → ${dFmt.format(end)} ${tFmt.format(end)}';
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Tháng ${widget.focusedMonth.month}/${widget.focusedMonth.year} · ${_dispatches.length} lượt',
                  style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: Color(0xFF0F172A)),
                ),
              ),
              if (widget.canDispatch)
                FilledButton.icon(
                  onPressed: _vehicles.isEmpty ? null : () => _openDispatchForm(),
                  icon: const Icon(Icons.directions_car_filled_outlined, size: 16),
                  label: const Text('Xếp lịch xe', style: TextStyle(fontSize: 12.5)),
                ),
            ],
          ),
        ),
        if (_vehicles.isNotEmpty)
          SizedBox(
            height: scaledExtent(context, 40),
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: const Text('Tất cả xe', style: TextStyle(fontSize: 11.5)),
                    selected: _selectedVehicleId == null,
                    visualDensity: VisualDensity.compact,
                    onSelected: (_) {
                      setState(() => _selectedVehicleId = null);
                      _load();
                    },
                  ),
                ),
                ..._vehicles.map(
                  (v) => Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(v.displayLabel, style: const TextStyle(fontSize: 11.5)),
                      selected: _selectedVehicleId == v.id,
                      visualDensity: VisualDensity.compact,
                      onSelected: (_) {
                        setState(() => _selectedVehicleId = v.id);
                        _load();
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            child: _loading
                ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
                : _error != null
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFFDC2626))),
                              const SizedBox(height: 10),
                              OutlinedButton(onPressed: _load, child: const Text('Thử lại')),
                            ],
                          ),
                        ),
                      )
                    : _dispatches.isEmpty
                        ? ListView(
                            children: const [
                              SizedBox(height: 80),
                              Center(
                                child: Text(
                                  'Chưa có lịch điều xe nào trong tháng này.',
                                  style: TextStyle(color: Color(0xFF94A3B8), fontSize: 13),
                                ),
                              ),
                            ],
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                            itemCount: _dispatches.length,
                            separatorBuilder: (_, _) => const SizedBox(height: 8),
                            itemBuilder: (_, i) {
                              final d = _dispatches[i];
                              final cancelled = d.isCancelled;
                              final highlighted = d.id == _highlightId;
                              return GestureDetector(
                                onTap: () => _showDispatchDetail(d),
                                child: Container(
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: cancelled ? const Color(0xFFF8FAFC) : Colors.white,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: highlighted
                                        ? const Color(0xFF2563EB)
                                        : (cancelled ? const Color(0xFFE2E8F0) : const Color(0xFFBAE6FD)),
                                    width: highlighted ? 2 : 1,
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        const Icon(Icons.directions_car_rounded, size: 18, color: Color(0xFF0284C7)),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            d.vehiclePlateNo.isNotEmpty
                                                ? '${d.vehicleName} · ${d.vehiclePlateNo}'
                                                : d.vehicleName,
                                            style: TextStyle(
                                              fontSize: 14,
                                              fontWeight: FontWeight.w700,
                                              color: cancelled ? const Color(0xFF94A3B8) : const Color(0xFF0F172A),
                                              decoration: cancelled ? TextDecoration.lineThrough : null,
                                            ),
                                          ),
                                        ),
                                        if (cancelled)
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFFFEE2E2),
                                              borderRadius: BorderRadius.circular(10),
                                            ),
                                            child: const Text(
                                              'Đã huỷ',
                                              style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: Color(0xFFB91C1C)),
                                            ),
                                          )
                                        else if (widget.canDispatch) ...[
                                          IconButton(
                                            icon: const Icon(Icons.edit_outlined, size: 18, color: Color(0xFF475569)),
                                            visualDensity: VisualDensity.compact,
                                            onPressed: () => _openDispatchForm(editing: d),
                                          ),
                                          IconButton(
                                            icon: const Icon(Icons.cancel_outlined, size: 18, color: Color(0xFFDC2626)),
                                            visualDensity: VisualDensity.compact,
                                            onPressed: () => _confirmCancel(d),
                                          ),
                                        ],
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      _fmtRange(d.startAt, d.endAt),
                                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Color(0xFF0369A1)),
                                    ),
                                    if ((d.driverName ?? '').isNotEmpty)
                                      Padding(
                                        padding: const EdgeInsets.only(top: 3),
                                        child: Text('Tài xế: ${d.driverName}', style: const TextStyle(fontSize: 12.5, color: Color(0xFF334155))),
                                      ),
                                    if (d.destination.isNotEmpty)
                                      Padding(
                                        padding: const EdgeInsets.only(top: 3),
                                        child: Text('Nơi đến: ${d.destination}', style: const TextStyle(fontSize: 12.5, color: Color(0xFF334155))),
                                      ),
                                    if (d.purpose.isNotEmpty)
                                      Padding(
                                        padding: const EdgeInsets.only(top: 3),
                                        child: Text('Mục đích: ${d.purpose}', style: const TextStyle(fontSize: 12, color: Color(0xFF64748B))),
                                      ),
                                  ],
                                ),
                                ),
                              );
                            },
                          ),
          ),
        ),
      ],
    );
  }
}

class _FleetDispatchFormSheet extends StatefulWidget {
  final CalendarService service;
  final List<CalendarFleetVehicle> vehicles;
  final List<CalendarFleetDriver> drivers;
  final CalendarFleetDispatch? editing;

  const _FleetDispatchFormSheet({
    required this.service,
    required this.vehicles,
    required this.drivers,
    this.editing,
  });

  @override
  State<_FleetDispatchFormSheet> createState() => _FleetDispatchFormSheetState();
}

class _FleetDispatchFormSheetState extends State<_FleetDispatchFormSheet> {
  final TextEditingController _destCtrl = TextEditingController();
  final TextEditingController _purposeCtrl = TextEditingController();
  final TextEditingController _noteCtrl = TextEditingController();
  late String _vehicleId;
  String? _driverId;
  late List<({DateTime start, DateTime end})> _periods;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final e = widget.editing;
    _vehicleId = e?.vehicleId ?? (widget.vehicles.isNotEmpty ? widget.vehicles.first.id : '');
    _driverId = e?.driverId;
    _destCtrl.text = e?.destination ?? '';
    _purposeCtrl.text = e?.purpose ?? '';
    _noteCtrl.text = e?.note ?? '';
    final now = DateTime.now();
    _periods = [
      (
        start: e?.startAt ?? DateTime(now.year, now.month, now.day, 8, 0),
        end: e?.endAt ?? DateTime(now.year, now.month, now.day, 17, 0),
      ),
    ];
  }

  @override
  void dispose() {
    _destCtrl.dispose();
    _purposeCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<DateTime?> _pickDateTime(DateTime initial) async {
    final d = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2024),
      lastDate: DateTime(2035),
    );
    if (d == null || !mounted) return null;
    final t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(initial));
    if (t == null || !mounted) return null;
    return DateTime(d.year, d.month, d.day, t.hour, t.minute);
  }

  Future<void> _submit() async {
    if (_vehicleId.isEmpty) return;
    setState(() => _saving = true);
    try {
      final base = <String, dynamic>{
        'vehicleId': _vehicleId,
        if (_driverId != null && _driverId!.isNotEmpty) 'driverId': _driverId,
        if (_destCtrl.text.trim().isNotEmpty) 'destination': _destCtrl.text.trim(),
        if (_purposeCtrl.text.trim().isNotEmpty) 'purpose': _purposeCtrl.text.trim(),
        if (_noteCtrl.text.trim().isNotEmpty) 'note': _noteCtrl.text.trim(),
      };
      if (widget.editing != null) {
        await widget.service.updateFleetDispatch(widget.editing!.id, {
          ...base,
          'startAt': _periods.first.start.toUtc().toIso8601String(),
          'endAt': _periods.first.end.toUtc().toIso8601String(),
        });
      } else if (_periods.length > 1) {
        await widget.service.createFleetDispatchesBatch({
          ...base,
          'periods': _periods
              .map((p) => {
                    'startAt': p.start.toUtc().toIso8601String(),
                    'endAt': p.end.toUtc().toIso8601String(),
                  })
              .toList(),
        });
      } else {
        await widget.service.createFleetDispatch({
          ...base,
          'startAt': _periods.first.start.toUtc().toIso8601String(),
          'endAt': _periods.first.end.toUtc().toIso8601String(),
        });
      }
      if (!mounted) return;
      Navigator.pop(context, true);
    } on FleetConflictException catch (conflict) {
      if (!mounted) return;
      setState(() => _saving = false);
      await _showConflictDialog(conflict);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
          backgroundColor: const Color(0xFFDC2626),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _showConflictDialog(FleetConflictException conflict) async {
    final fmt = DateFormat('dd/MM HH:mm');
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          conflict.resource == 'driver' ? 'Trùng lịch tài xế' : 'Trùng lịch xe công ty',
          style: const TextStyle(color: Color(0xFFB91C1C), fontWeight: FontWeight.w700),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(conflict.message, style: const TextStyle(fontSize: 13)),
            if (conflict.conflicts.isNotEmpty) ...[
              const SizedBox(height: 10),
              ...conflict.conflicts.take(5).map((c) {
                final s = DateTime.tryParse(c['startAt']?.toString() ?? '')?.toLocal();
                final e = DateTime.tryParse(c['endAt']?.toString() ?? '')?.toLocal();
                final dest = c['destination']?.toString() ?? '';
                final range = (s != null && e != null) ? '${fmt.format(s)} – ${fmt.format(e)}' : '';
                return Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text('• $range${dest.isNotEmpty ? ' · $dest' : ''}', style: const TextStyle(fontSize: 12)),
                );
              }),
            ],
          ],
        ),
        actions: [
          FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Đã hiểu')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final fmt = DateFormat('dd/MM/yyyy HH:mm');
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 14, 16, MediaQuery.viewInsetsOf(context).bottom + 18),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.editing != null ? 'Sửa lịch điều xe' : 'Xếp lịch điều xe mới',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _vehicleId.isNotEmpty ? _vehicleId : null,
              decoration: InputDecoration(
                labelText: 'Chọn xe *',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                isDense: true,
              ),
              items: widget.vehicles
                  .map((v) => DropdownMenuItem(value: v.id, child: Text(v.displayLabel)))
                  .toList(),
              onChanged: (v) {
                if (v != null) setState(() => _vehicleId = v);
              },
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String?>(
              initialValue: _driverId,
              decoration: InputDecoration(
                labelText: 'Tài xế (tuỳ chọn)',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                isDense: true,
              ),
              items: [
                const DropdownMenuItem<String?>(value: null, child: Text('Chưa chọn tài xế')),
                ...widget.drivers.map((d) => DropdownMenuItem<String?>(value: d.id, child: Text(d.name))),
              ],
              onChanged: (v) => setState(() => _driverId = v),
            ),
            const SizedBox(height: 10),
            for (var i = 0; i < _periods.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () async {
                          final picked = await _pickDateTime(_periods[i].start);
                          if (picked != null) {
                            setState(() {
                              final end = _periods[i].end.isBefore(picked)
                                  ? picked.add(const Duration(hours: 2))
                                  : _periods[i].end;
                              _periods[i] = (start: picked, end: end);
                            });
                          }
                        },
                        child: Text('Đi: ${fmt.format(_periods[i].start)}', style: const TextStyle(fontSize: 11.5)),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () async {
                          final picked = await _pickDateTime(_periods[i].end);
                          if (picked != null) {
                            setState(() => _periods[i] = (start: _periods[i].start, end: picked));
                          }
                        },
                        child: Text('Về: ${fmt.format(_periods[i].end)}', style: const TextStyle(fontSize: 11.5)),
                      ),
                    ),
                    if (_periods.length > 1)
                      IconButton(
                        icon: const Icon(Icons.close, size: 18, color: Color(0xFFDC2626)),
                        onPressed: () => setState(() => _periods.removeAt(i)),
                      ),
                  ],
                ),
              ),
            if (widget.editing == null && _periods.length < 31)
              TextButton.icon(
                onPressed: () {
                  final last = _periods.last;
                  setState(() {
                    _periods.add((
                      start: last.start.add(const Duration(days: 1)),
                      end: last.end.add(const Duration(days: 1)),
                    ));
                  });
                },
                icon: const Icon(Icons.add_rounded, size: 16),
                label: const Text('Thêm khoảng thời gian (xếp nhiều lượt)'),
              ),
            const SizedBox(height: 6),
            TextField(
              controller: _destCtrl,
              decoration: InputDecoration(
                labelText: 'Nơi đến',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                isDense: true,
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _purposeCtrl,
              decoration: InputDecoration(
                labelText: 'Mục đích',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                isDense: true,
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _noteCtrl,
              minLines: 1,
              maxLines: 3,
              decoration: InputDecoration(
                labelText: 'Ghi chú',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                isDense: true,
              ),
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _saving ? null : _submit,
                child: _saving
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    : Text(widget.editing != null ? 'Lưu thay đổi' : 'Xác nhận xếp lịch'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
