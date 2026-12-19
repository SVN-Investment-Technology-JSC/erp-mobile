import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';
import 'package:flutter/material.dart';
import '../../../../../core/permissions/hrm_permissions.dart';
import '../../../../attendance/data/models/hrm_attendance_models.dart';
import '../../../../attendance/data/services/hrm_attendance_service.dart';
import '../../../widgets/hrm_unit_filter.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Sub-tab "Dữ liệu chấm công" đồng bộ Web (`/timekeeping?tab=data`):
/// lọc theo tháng/từ khóa/trạng thái, xem lượt quẹt gốc (`getAttendanceEvents`).
class HrmAttendanceDataTab extends StatefulWidget {
  final HrmAttendanceService attendanceService;
  final String monthKey; // YYYY-MM

  const HrmAttendanceDataTab({
    super.key,
    required this.attendanceService,
    required this.monthKey,
  });

  @override
  State<HrmAttendanceDataTab> createState() => _HrmAttendanceDataTabState();
}

class _HrmAttendanceDataTabState extends State<HrmAttendanceDataTab> {
  final TextEditingController _searchCtrl = TextEditingController();
  bool _loading = true;
  List<HrmAttendanceDataRow> _rows = [];
  int _total = 0;
  String _statusFilter = 'ALL';

  /// Đơn vị đang lọc phía máy (null: tất cả), theo `departmentName` của dòng chấm công.
  String? _unitFilter;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void didUpdateWidget(covariant HrmAttendanceDataTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.monthKey != widget.monthKey) {
      _loadData();
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  (String, String) _monthBounds() {
    final parts = widget.monthKey.split('-');
    final y = int.tryParse(parts.first) ?? DateTime.now().year;
    final m = parts.length > 1 ? (int.tryParse(parts[1]) ?? DateTime.now().month) : DateTime.now().month;
    final lastDay = DateTime(y, m + 1, 0).day;
    final mm = m.toString().padLeft(2, '0');
    return ('$y-$mm-01', '$y-$mm-${lastDay.toString().padLeft(2, '0')}');
  }

  Future<void> _loadData() async {
    if (mounted) setState(() => _loading = true);
    final bounds = _monthBounds();
    final res = await widget.attendanceService.getAttendanceData(
      from: bounds.$1,
      to: bounds.$2,
      q: _searchCtrl.text.trim().isEmpty ? null : _searchCtrl.text.trim(),
      status: _statusFilter == 'ALL' ? null : _statusFilter,
      page: 1,
      pageSize: 100,
    );
    if (!mounted) return;
    setState(() {
      _rows = (res['data'] as List<HrmAttendanceDataRow>?) ?? [];
      _total = (res['total'] as int?) ?? _rows.length;
      _loading = false;
    });
  }

  Future<void> _showRawEvents(HrmAttendanceDataRow row) async {
    final canAdjust = HrmCapabilities.instance.can('hrm.attendance.adjust');
    await showAppModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
      builder: (_) => _AttendanceRawEventsSheet(
        attendanceService: widget.attendanceService,
        row: row,
        canAdjust: canAdjust,
        onAdjusted: _loadData,
      ),
    );
  }

  String _fmtHm(String? iso) {
    if (iso == null || iso.isEmpty) return '--:--';
    final dt = DateTime.tryParse(iso);
    if (dt == null) return iso.length >= 5 ? iso.substring(0, 5) : iso;
    final local = (dt.isUtc || iso.endsWith('Z')) ? dt.toLocal() : dt;
    return '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final units = hrmUnitOptions(_rows.map((r) => r.departmentName));
    final showUnit = hrmShowsUnitFilter(units, const ['hrm.attendance.read', 'hrm.timesheet.read']);
    final unit = showUnit && units.contains(_unitFilter) ? _unitFilter : null;
    final rows = unit == null ? _rows : _rows.where((r) => hrmMatchesUnit(r.departmentName, unit)).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _searchCtrl,
                onSubmitted: (_) => _loadData(),
                decoration: InputDecoration(
                  hintText: 'Tìm theo tên, mã NV...',
                  prefixIcon: const Icon(LucideIcons.search, size: 18),
                  suffixIcon: IconButton(
                    icon: const Icon(LucideIcons.arrowRight, size: 18),
                    onPressed: _loadData,
                  ),
                  isDense: true,
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ),
            const SizedBox(width: 8),
            DropdownButtonHideUnderline(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: WebPalette.neutral300),
                ),
                child: DropdownButton<String>(
                  value: _statusFilter,
                  isDense: true,
                  items: const [
                    DropdownMenuItem(value: 'ALL', child: Text('Tất cả', style: TextStyle(fontSize: 12))),
                    DropdownMenuItem(value: 'PRESENT', child: Text('Đủ công', style: TextStyle(fontSize: 12))),
                    DropdownMenuItem(value: 'LATE', child: Text('Đi muộn', style: TextStyle(fontSize: 12))),
                    DropdownMenuItem(value: 'ABSENT', child: Text('Vắng', style: TextStyle(fontSize: 12))),
                    DropdownMenuItem(value: 'MISSING_PUNCH', child: Text('Thiếu quẹt', style: TextStyle(fontSize: 12))),
                  ],
                  onChanged: (v) {
                    if (v == null) return;
                    setState(() => _statusFilter = v);
                    _loadData();
                  },
                ),
              ),
            ),
          ],
        ),
        if (showUnit) ...[
          const SizedBox(height: 8),
          HrmUnitFilterButton(
            units: units,
            selected: unit,
            onChanged: (v) => setState(() => _unitFilter = v),
          ),
        ],
        const SizedBox(height: 8),
        Text(
          'Hiển thị ${rows.length} / $_total bản ghi chấm công (Tháng ${widget.monthKey})',
          style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral500),
        ),
        const SizedBox(height: 8),
        if (_loading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 32),
            child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
          )
        else if (rows.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: WebPalette.neutral200),
            ),
            child: const Center(
              child: Text('Không có dữ liệu chấm công phù hợp.', style: TextStyle(color: WebPalette.neutral400, fontSize: 13)),
            ),
          )
        else
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: rows.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (_, i) {
              final r = rows[i];
              return InkWell(
                onTap: () => _showRawEvents(r),
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: WebPalette.neutral200),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${r.employeeName} (${r.employeeCode})',
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: WebPalette.neutral900),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              '${r.workDate} · Vào ${_fmtHm(r.checkInAt)} — Ra ${_fmtHm(r.checkOutAt)}',
                              style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral600),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: WebPalette.neutral100,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          r.status,
                          style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: WebPalette.neutral700),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
      ],
    );
  }
}

class _AttendanceRawEventsSheet extends StatefulWidget {
  final HrmAttendanceService attendanceService;
  final HrmAttendanceDataRow row;
  final bool canAdjust;
  final VoidCallback onAdjusted;

  const _AttendanceRawEventsSheet({
    required this.attendanceService,
    required this.row,
    required this.canAdjust,
    required this.onAdjusted,
  });

  @override
  State<_AttendanceRawEventsSheet> createState() => _AttendanceRawEventsSheetState();
}

class _AttendanceRawEventsSheetState extends State<_AttendanceRawEventsSheet> {
  bool _loading = true;
  bool _submitting = false;
  List<HrmAttendanceRawEvent> _events = [];

  @override
  void initState() {
    super.initState();
    _fetchEvents();
  }

  Future<void> _fetchEvents() async {
    if (mounted) setState(() => _loading = true);
    final list = await widget.attendanceService.getAttendanceEvents(
      employeeId: widget.row.employeeId,
      workDate: widget.row.workDate,
    );
    if (!mounted) return;
    setState(() {
      _events = list;
      _loading = false;
    });
  }

  String _fmtHm(String? iso) {
    if (iso == null || iso.isEmpty) return '--:--';
    final dt = DateTime.tryParse(iso);
    if (dt == null) return iso.length >= 5 ? iso.substring(0, 5) : iso;
    final local = (dt.isUtc || iso.endsWith('Z')) ? dt.toLocal() : dt;
    return '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
  }

  Future<void> _promptVoidEvent(HrmAttendanceRawEvent ev) async {
    final reasonCtrl = TextEditingController();
    String? err;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text('Huỷ lượt chấm ${_fmtHm(ev.occurredAt)}?'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Lượt chấm sẽ được đánh dấu đã huỷ và lưu vào lịch sử điều chỉnh của HR; công trong ngày được tính lại.',
                style: TextStyle(fontSize: 12.5, color: WebPalette.neutral600),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: reasonCtrl,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: 'Lý do điều chỉnh *',
                  hintText: 'Ví dụ: quẹt nhầm 2 lần',
                  errorText: err,
                  border: const OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Quay lại')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: WebPalette.danger500, foregroundColor: Colors.white),
              onPressed: () {
                if (reasonCtrl.text.trim().length < 3) {
                  setLocal(() => err = 'Nhập lý do điều chỉnh (ít nhất 3 ký tự).');
                  return;
                }
                Navigator.pop(ctx, true);
              },
              child: const Text('Huỷ lượt chấm'),
            ),
          ],
        ),
      ),
    );
    final reason = reasonCtrl.text.trim();
    reasonCtrl.dispose();
    if (confirmed != true || !mounted) return;

    setState(() => _submitting = true);
    final res = await widget.attendanceService.adjustAttendanceEvents(
      employeeId: widget.row.employeeId,
      workDate: widget.row.workDate,
      reason: reason,
      voidEventIds: [ev.id],
    );
    if (!mounted) return;
    setState(() => _submitting = false);
    if (res['ok'] == true) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Đã huỷ lượt chấm và lưu lịch sử điều chỉnh.'), backgroundColor: WebPalette.success600X059669),
      );
      widget.onAdjusted();
      await _fetchEvents();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(res['message']?.toString() ?? 'Không huỷ được lượt chấm.'), backgroundColor: WebPalette.danger500),
      );
    }
  }

  Future<void> _promptAddPunch() async {
    String kind = 'OUT';
    TimeOfDay picked = const TimeOfDay(hour: 17, minute: 0);
    final reasonCtrl = TextEditingController();
    String? err;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text('Thêm giờ chấm · ${widget.row.workDate}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Giờ chấm thêm được lưu kèm lý do và người điều chỉnh; chấm công của ngày được tính lại.',
                style: TextStyle(fontSize: 12, color: WebPalette.neutral600),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: ChoiceChip(
                      label: const Center(child: Text('Giờ vào (IN)')),
                      selected: kind == 'IN',
                      onSelected: (_) => setLocal(() => kind = 'IN'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ChoiceChip(
                      label: const Center(child: Text('Giờ ra (OUT)')),
                      selected: kind == 'OUT',
                      onSelected: (_) => setLocal(() => kind = 'OUT'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                icon: const Icon(LucideIcons.clock, size: 18),
                label: Text(
                  'Giờ chấm: ${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')} (giờ VN)',
                ),
                onPressed: () async {
                  final next = await showTimePicker(context: ctx, initialTime: picked);
                  if (next != null) setLocal(() => picked = next);
                },
              ),
              const SizedBox(height: 10),
              TextField(
                controller: reasonCtrl,
                decoration: InputDecoration(
                  labelText: 'Lý do điều chỉnh *',
                  hintText: 'Ví dụ: quên chấm ra, có xác nhận của quản lý',
                  errorText: err,
                  border: const OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Quay lại')),
            FilledButton(
              onPressed: () {
                if (reasonCtrl.text.trim().length < 3) {
                  setLocal(() => err = 'Nhập lý do điều chỉnh (ít nhất 3 ký tự).');
                  return;
                }
                Navigator.pop(ctx, true);
              },
              child: const Text('Lưu điều chỉnh'),
            ),
          ],
        ),
      ),
    );
    final reason = reasonCtrl.text.trim();
    reasonCtrl.dispose();
    if (confirmed != true || !mounted) return;

    final day = widget.row.workDate.length >= 10 ? widget.row.workDate.substring(0, 10) : widget.row.workDate;
    final hh = picked.hour.toString().padLeft(2, '0');
    final mm = picked.minute.toString().padLeft(2, '0');
    final isoAt = '${day}T$hh:$mm:00+07:00';

    setState(() => _submitting = true);
    final res = await widget.attendanceService.adjustAttendanceEvents(
      employeeId: widget.row.employeeId,
      workDate: day,
      reason: reason,
      addPunches: [
        {'kind': kind, 'at': isoAt},
      ],
    );
    if (!mounted) return;
    setState(() => _submitting = false);
    if (res['ok'] == true) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Đã thêm giờ chấm và lưu lịch sử điều chỉnh.'), backgroundColor: WebPalette.success600X059669),
      );
      widget.onAdjusted();
      await _fetchEvents();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(res['message']?.toString() ?? 'Không thêm được giờ chấm.'), backgroundColor: WebPalette.danger500),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Lượt quẹt gốc · ${widget.row.employeeName}',
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 2),
                      Text('Ngày ${widget.row.workDate}', style: const TextStyle(fontSize: 12, color: WebPalette.neutral500)),
                    ],
                  ),
                ),
                if (widget.canAdjust)
                  OutlinedButton.icon(
                    onPressed: _submitting ? null : _promptAddPunch,
                    icon: const Icon(LucideIcons.plus, size: 16),
                    label: const Text('Thêm giờ chấm', style: TextStyle(fontSize: 12)),
                  ),
              ],
            ),
            if (_submitting) ...[
              const SizedBox(height: 8),
              const LinearProgressIndicator(minHeight: 2),
            ],
            const SizedBox(height: 12),
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
              )
            else if (_events.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 20),
                child: Center(child: Text('Không có lượt quẹt gốc nào trong ngày.', style: TextStyle(color: WebPalette.neutral400))),
              )
            else
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 340),
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: _events.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (_, i) {
                    final ev = _events[i];
                    final voided = (ev.voidedByCorrectionId ?? '').isNotEmpty;
                    final voidLabel = ev.voidedReasonName == 'Điều chỉnh của HR'
                        ? 'Đã huỷ bởi điều chỉnh của HR'
                        : 'Đã huỷ bởi giải trình';
                    return ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        LucideIcons.fingerprint,
                        color: voided ? WebPalette.neutral400 : WebPalette.info500,
                        size: 20,
                      ),
                      title: Text(
                        '${ev.eventKind == 'OUT' ? 'Giờ ra' : 'Giờ vào'} · ${_fmtHm(ev.occurredAt)}',
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                          color: voided ? WebPalette.neutral400 : WebPalette.neutral900,
                          decoration: voided ? TextDecoration.lineThrough : null,
                        ),
                      ),
                      subtitle: Text(
                        voided
                            ? voidLabel
                            : '${ev.source ?? 'APP'}${ev.deviceId != null && ev.deviceId!.isNotEmpty ? ' · ${ev.deviceId}' : ''}',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: voided ? WebPalette.danger500 : WebPalette.neutral500,
                        ),
                      ),
                      trailing: (!voided && widget.canAdjust)
                          ? TextButton(
                              onPressed: _submitting ? null : () => _promptVoidEvent(ev),
                              style: TextButton.styleFrom(foregroundColor: WebPalette.danger500),
                              child: const Text('Huỷ', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                            )
                          : null,
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}
