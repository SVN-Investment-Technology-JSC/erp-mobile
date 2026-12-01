import 'package:flutter/material.dart';
import '../../../../../models/hrm_attendance_models.dart';
import '../../../../../services/hrm_attendance_service.dart';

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
    final events = await widget.attendanceService.getAttendanceEvents(
      employeeId: row.employeeId,
      workDate: row.workDate,
    );
    if (!mounted) return;
    showModalBottomSheet<void>(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Lượt quẹt gốc · ${row.employeeName}',
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 2),
              Text('Ngày ${row.workDate}', style: const TextStyle(fontSize: 12, color: Color(0xFF64748B))),
              const SizedBox(height: 12),
              if (events.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Center(child: Text('Không có lượt quẹt gốc nào trong ngày.', style: TextStyle(color: Color(0xFF94A3B8)))),
                )
              else
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 280),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: events.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (_, i) {
                      final ev = events[i];
                      return ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.fingerprint_rounded, color: Color(0xFF2563EB), size: 20),
                        title: Text(
                          '${ev.eventKind} · ${_fmtHm(ev.occurredAt)}',
                          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                        ),
                        subtitle: Text(
                          '${ev.source ?? 'APP'}${ev.deviceId != null && ev.deviceId!.isNotEmpty ? ' · ${ev.deviceId}' : ''}',
                          style: const TextStyle(fontSize: 11.5),
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  String _fmtHm(String? iso) {
    if (iso == null || iso.isEmpty) return '--:--';
    final dt = DateTime.tryParse(iso);
    if (dt == null) return iso.length >= 5 ? iso.substring(0, 5) : iso;
    final vn = (dt.isUtc || iso.endsWith('Z')) ? dt.add(const Duration(hours: 7)) : dt;
    return '${vn.hour.toString().padLeft(2, '0')}:${vn.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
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
                  prefixIcon: const Icon(Icons.search, size: 18),
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.arrow_forward_rounded, size: 18),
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
                  border: Border.all(color: const Color(0xFFCBD5E1)),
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
        const SizedBox(height: 8),
        Text(
          'Hiển thị ${_rows.length} / $_total bản ghi chấm công (Tháng ${widget.monthKey})',
          style: const TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
        ),
        const SizedBox(height: 8),
        if (_loading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 32),
            child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
          )
        else if (_rows.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: const Center(
              child: Text('Không có dữ liệu chấm công phù hợp.', style: TextStyle(color: Color(0xFF94A3B8), fontSize: 13)),
            ),
          )
        else
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: _rows.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (_, i) {
              final r = _rows[i];
              return InkWell(
                onTap: () => _showRawEvents(r),
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${r.employeeName} (${r.employeeCode})',
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFF0F172A)),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              '${r.workDate} · Vào ${_fmtHm(r.checkInAt)} — Ra ${_fmtHm(r.checkOutAt)}',
                              style: const TextStyle(fontSize: 11.5, color: Color(0xFF475569)),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          r.status,
                          style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: Color(0xFF334155)),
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
