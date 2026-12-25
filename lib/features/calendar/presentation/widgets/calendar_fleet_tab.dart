import 'dart:async';

import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../data/calendar_service.dart';
import '../../domain/calendar_fleet_day.dart';
import '../../domain/calendar_fleet_history.dart';
import '../../domain/calendar_models.dart';
import 'calendar_fleet_history_view.dart';
import 'calendar_fleet_requests_view.dart';
import '../../../../core/theme/text_scale.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

/// Tab "Điều xe" trong Lịch biểu (`/api/platform/v1/calendar/fleet...` — Mục 2).
class CalendarFleetTab extends StatefulWidget {
  final CalendarService service;
  final DateTime focusedMonth;
  final bool canDispatch;

  /// Đăng ký xe được và luồng đang bật: hiện nút "Đăng ký xe".
  final bool canRequest;

  /// Duyệt đăng ký xe được (và có bảng đăng ký): hiện "Chờ duyệt (n)".
  final bool canApprove;

  /// Người chỉ đăng ký (không duyệt) xem "Đăng ký của tôi": cần máy chủ có tính năng.
  final bool requestsAvailable;

  /// Luồng đăng ký xe đang bật.
  final bool requestsEnabled;
  final String dayStart;
  final String dayEnd;

  /// Mở ngay đăng ký xe này (liên kết thông báo `?fleetRequest=<id>`).
  final String? focusFleetRequestId;
  final VoidCallback? onChanged;

  /// Người dùng đổi tháng ngay trong tab (chuyển tháng cho cả màn Lịch).
  final ValueChanged<DateTime>? onMonthChanged;

  /// Lịch điều xe cần mở ngay sau lần tải đầu (liên kết thông báo `?dispatch=<id>`).
  final String? focusDispatchId;

  const CalendarFleetTab({
    super.key,
    required this.service,
    required this.focusedMonth,
    required this.canDispatch,
    this.canRequest = false,
    this.canApprove = false,
    this.requestsAvailable = false,
    this.requestsEnabled = false,
    this.dayStart = '07:30',
    this.dayEnd = '17:00',
    this.focusFleetRequestId,
    this.onChanged,
    this.onMonthChanged,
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

  /// Ngày đang xem danh sách (bấm ô trên lưới tháng); null là xem cả tháng.
  DateTime? _selectedDay;
  bool _loading = true;
  String? _error;
  int _queueCount = 0;
  bool _requestFocusHandled = false;

  /// Đã xử lý liên kết mở lịch điều xe chưa (chỉ một lần cho mỗi lần mở màn).
  bool _focusHandled = false;

  /// Lịch đang được tô sáng (mở từ thông báo).
  String? _highlightId;

  @override
  void initState() {
    super.initState();
    _load().then((_) {
      _openFocusedDispatch();
      _openFocusedRequest();
    });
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
    setState(() {
      _highlightId = found!.id;
      _selectedDay = DateTime(found.startAt.year, found.startAt.month, found.startAt.day);
    });
    _showDispatchDetail(found);
  }

  /// Liên kết thông báo `?fleetRequest=<id>`: mở màn Đăng ký xe và đăng ký đó (một lần).
  void _openFocusedRequest() {
    final id = widget.focusFleetRequestId;
    if (_requestFocusHandled || id == null || id.isEmpty || !mounted) return;
    _requestFocusHandled = true;
    _openRequests(focusId: id);
  }

  bool get _hasRequestUi => widget.requestsAvailable && (widget.canApprove || widget.canRequest);

  Future<void> _loadQueueCount() async {
    if (!widget.canApprove || !widget.requestsAvailable) return;
    try {
      final rows = await widget.service.getFleetRequests('queue');
      if (mounted) setState(() => _queueCount = rows.length);
    } catch (_) {
      if (mounted) setState(() => _queueCount = 0);
    }
  }

  Future<void> _openRequests({String? focusId}) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => FleetRequestsScreen(
          service: widget.service,
          vehicles: _vehicles,
          drivers: _drivers,
          canRequest: widget.canRequest,
          canApprove: widget.canApprove && widget.requestsAvailable,
          enabled: widget.requestsEnabled,
          dayStart: widget.dayStart,
          dayEnd: widget.dayEnd,
          initialTab: widget.canApprove ? 'queue' : 'mine',
          focusRequestId: focusId,
        ),
      ),
    );
    if (!mounted) return;
    if (changed == true) {
      await _load();
      widget.onChanged?.call();
    }
    unawaited(_loadQueueCount());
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
                  child: Text(label, style: const TextStyle(fontSize: 12.5, color: WebPalette.neutral500)),
                ),
                Expanded(
                  child: Text(value, style: const TextStyle(fontSize: 13, color: WebPalette.neutral900)),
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
          child: SingleChildScrollView(
            child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  BrandSlotIcon.lucide(MobileIconSlots.calendarFleetVehicle, LucideIcons.car, color: WebPalette.info700X0284c7),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      d.vehiclePlateNo.isNotEmpty ? '${d.vehicleName} · ${d.vehiclePlateNo}' : d.vehicleName,
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: WebPalette.neutral900),
                    ),
                  ),
                  if (d.isCancelled)
                    const Text(
                      'Đã huỷ',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: WebPalette.danger600Xb91c1c),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              line('Thời gian', '${dFmt.format(d.startAt)} → ${dFmt.format(d.endAt)}'),
              line('Tài xế', d.driverName ?? ''),
              line('Nơi đến', d.destination),
              line('Dự án', d.projects.join('\n')),
              line('Mục đích', d.purpose),
              line('Người đi cùng', d.passengers),
              line('Người dùng xe', d.requesterName ?? ''),
              line('Ghi chú', d.note),
              const SizedBox(height: 2),
              const Text('Lịch sử điều chỉnh', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: WebPalette.neutral900)),
              const SizedBox(height: 6),
              FleetHistoryView(service: widget.service, dispatchId: d.id),
              const SizedBox(height: 6),
              if (widget.canDispatch && !d.isCancelled) ...[
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => Navigator.pop(ctx, 'cancel'),
                        icon: BrandSlotIcon.lucide(MobileIconSlots.calendarFleetDispatchCancel, LucideIcons.circleX, size: 18, color: WebPalette.danger500),
                        label: const Text('Huỷ lịch', style: TextStyle(color: WebPalette.danger500)),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () => Navigator.pop(ctx, 'edit'),
                        icon: BrandSlotIcon.lucide(MobileIconSlots.calendarFleetDispatchEdit, LucideIcons.pencil, size: 18),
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
      _selectedDay = null;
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
      unawaited(_loadQueueCount());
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
    // Chuyến đã duyệt từ đăng ký xe phải nêu lý do huỷ (ghi vào lịch sử); hỏi trước máy chủ xem chuyến này có phải không.
    final history = await widget.service.getFleetDispatchHistory(item.id).then<CalendarDispatchHistory?>((h) => h, onError: (_) => null);
    if (!mounted) return;
    final reasonRequired = history?.reasonRequired ?? false;
    final showReason = history?.available ?? false;
    final reasonCtrl = TextEditingController();
    String? problem;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialog) => AlertDialog(
          title: const Text('Huỷ lịch điều xe?'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Huỷ lịch xe ${item.vehicleName} (${item.vehiclePlateNo})? Lịch vẫn lưu để tra cứu nhưng không còn chiếm xe.'),
              if (showReason) ...[
                const SizedBox(height: 10),
                TextField(
                  controller: reasonCtrl,
                  minLines: 2,
                  maxLines: 4,
                  maxLength: 500,
                  decoration: InputDecoration(
                    labelText: reasonRequired ? 'Lý do huỷ *' : 'Lý do huỷ (không bắt buộc)',
                    errorText: problem,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Đóng')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: WebPalette.danger500, foregroundColor: Colors.white),
              onPressed: () {
                final error = showReason ? fleetAdjustReasonError(reasonCtrl.text, required: reasonRequired) : null;
                if (error != null) {
                  setDialog(() => problem = error);
                  return;
                }
                Navigator.pop(ctx, true);
              },
              child: const Text('Huỷ lịch'),
            ),
          ],
        ),
      ),
    );
    final reason = reasonCtrl.text.trim();
    reasonCtrl.dispose();
    if (ok != true || !mounted) return;
    try {
      await widget.service.cancelFleetDispatch(item.id, reason: reason);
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
          backgroundColor: WebPalette.danger500,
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

  void _changeMonth(int delta) {
    final next = DateTime(widget.focusedMonth.year, widget.focusedMonth.month + delta, 1);
    widget.onMonthChanged?.call(next);
  }

  Color _vehicleColor(CalendarFleetDispatch d) => parseCalendarColor(d.vehicleColor, source: 'DISPATCH');

  /// Thanh tháng: mũi tên trước/sau và số chuyến của tháng (mặc định mở tab này là xem nguyên tháng).
  Widget _monthHeader() {
    final active = _dispatches.where((d) => !d.isCancelled).length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 6, 12, 0),
      child: Row(
        children: [
          IconButton(
            visualDensity: VisualDensity.compact,
            tooltip: 'Tháng trước',
            icon: const Icon(LucideIcons.chevronLeft),
            onPressed: widget.onMonthChanged == null ? null : () => _changeMonth(-1),
          ),
          Expanded(
            child: Text(
              'Tháng ${widget.focusedMonth.month}/${widget.focusedMonth.year} · $active chuyến',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: WebPalette.neutral900),
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            tooltip: 'Tháng sau',
            icon: const Icon(LucideIcons.chevronRight),
            onPressed: widget.onMonthChanged == null ? null : () => _changeMonth(1),
          ),
          if (widget.canDispatch)
            FilledButton.icon(
              onPressed: _vehicles.isEmpty ? null : () => _openDispatchForm(),
              icon: BrandSlotIcon.lucide(MobileIconSlots.calendarFleetDispatchCreate, LucideIcons.car, size: 16),
              label: const Text('Xếp lịch xe', style: TextStyle(fontSize: 12.5)),
            ),
        ],
      ),
    );
  }

  /// Hàng nút đăng ký xe: "Đăng ký xe" (khi luồng bật và có quyền) và "Chờ duyệt (n)" / "Đăng ký của tôi" (mở màn danh sách).
  Widget _requestBar() {
    final listLabel = widget.canApprove ? (_queueCount > 0 ? 'Chờ duyệt ($_queueCount)' : 'Chờ duyệt') : 'Đăng ký của tôi';
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
      child: Row(
        children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: () => _openRequests(),
              icon: BrandSlotIcon.lucide(MobileIconSlots.calendarFleetRequests, LucideIcons.clipboardList, size: 16),
              label: Text(listLabel, style: const TextStyle(fontSize: 12.5)),
            ),
          ),
          if (widget.canRequest && widget.requestsEnabled) ...[
            const SizedBox(width: 8),
            Expanded(
              child: FilledButton.icon(
                onPressed: _openRequestForm,
                icon: BrandSlotIcon.lucide(MobileIconSlots.calendarFleetRequestCreate, LucideIcons.plus, size: 16),
                label: const Text('Đăng ký xe', style: TextStyle(fontSize: 12.5)),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _openRequestForm() async {
    final sent = await showAppModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
      builder: (_) => FleetRequestFormSheet(
        service: widget.service,
        vehicles: _vehicles.where((v) => v.active).toList(),
        dayStart: widget.dayStart,
        dayEnd: widget.dayEnd,
        initialDate: _selectedDay ?? DateTime.now(),
      ),
    );
    if (sent == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Đã gửi đăng ký xe. Chờ người phụ trách duyệt.'), behavior: SnackBarBehavior.floating),
      );
      widget.onChanged?.call();
      unawaited(_loadQueueCount());
    }
  }

  /// Lưới tháng gọn: số ngày, tối đa ba chấm màu xe và số chuyến; bấm ngày để xem danh sách chuyến của ngày đó.
  Widget _monthGrid() {
    final month = widget.focusedMonth;
    final first = DateTime(month.year, month.month, 1);
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    final leading = first.weekday - 1;
    final rows = ((leading + daysInMonth) / 7).ceil();
    final today = DateTime.now();
    final todayDay = DateTime(today.year, today.month, today.day);
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(10, 4, 10, 8),
      child: Column(
        children: [
          Row(
            children: const ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN']
                .map((l) => Expanded(
                      child: Center(
                        child: Text(l, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: WebPalette.neutral500)),
                      ),
                    ))
                .toList(),
          ),
          const SizedBox(height: 2),
          for (var r = 0; r < rows; r++)
            Row(
              children: [
                for (var c = 0; c < 7; c++)
                  Expanded(
                    child: () {
                      final n = r * 7 + c - leading + 1;
                      if (n < 1 || n > daysInMonth) return SizedBox(height: scaledExtent(context, 46));
                      final day = DateTime(month.year, month.month, n);
                      final dots = fleetDayDots(_dispatches, day);
                      final selected = _selectedDay == day;
                      final isToday = day == todayDay;
                      return Semantics(
                        button: true,
                        label: 'Ngày $n/${month.month}, ${dots.count} chuyến',
                        child: InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: () => setState(() => _selectedDay = selected ? null : day),
                          child: Container(
                            height: scaledExtent(context, 46),
                            margin: const EdgeInsets.all(1.5),
                            decoration: BoxDecoration(
                              color: selected ? WebPalette.info100Xe0f2fe : null,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: selected ? WebPalette.info700X0284c7 : Colors.transparent, width: 1.5),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Container(
                                  width: scaledExtent(context, 24),
                                  height: scaledExtent(context, 24),
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: isToday ? WebPalette.info500 : null,
                                    shape: BoxShape.circle,
                                  ),
                                  child: Text(
                                    '$n',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                      color: isToday ? Colors.white : WebPalette.neutral900,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 2),
                                SizedBox(
                                  height: 8,
                                  child: dots.count == 0
                                      ? null
                                      : Row(
                                          mainAxisAlignment: MainAxisAlignment.center,
                                          children: [
                                            for (final color in dots.colors)
                                              Container(
                                                width: 6,
                                                height: 6,
                                                margin: const EdgeInsets.symmetric(horizontal: 1),
                                                decoration: BoxDecoration(
                                                  color: parseCalendarColor(color, source: 'DISPATCH'),
                                                  shape: BoxShape.circle,
                                                ),
                                              ),
                                            if (dots.count > dots.colors.length)
                                              Text('+', style: TextStyle(fontSize: 8, color: Colors.grey.shade600)),
                                          ],
                                        ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    }(),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  /// Tiêu đề danh sách: "Thứ 4, 02/12 · 3 chuyến" khi chọn ngày, hoặc "Cả tháng" khi chưa chọn.
  Widget _listHeader(int count) {
    final day = _selectedDay;
    final title = day == null ? 'Cả tháng · $count chuyến' : '${_weekdayName(day)}, ${DateFormat('dd/MM').format(day)} · $count chuyến';
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 8, 2),
      child: Row(
        children: [
          Expanded(
            child: Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: WebPalette.neutral700)),
          ),
          if (day != null)
            TextButton(
              onPressed: () => setState(() => _selectedDay = null),
              child: const Text('Xem cả tháng', style: TextStyle(fontSize: 12)),
            ),
        ],
      ),
    );
  }

  static String _weekdayName(DateTime d) => const ['Thứ 2', 'Thứ 3', 'Thứ 4', 'Thứ 5', 'Thứ 6', 'Thứ 7', 'Chủ nhật'][d.weekday - 1];

  Widget _labelled(String label, String value) => value.isEmpty
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(top: 3),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: scaledExtent(context, 62), child: Text(label, style: const TextStyle(fontSize: 12, color: WebPalette.neutral500))),
              Expanded(child: Text(value, style: const TextStyle(fontSize: 12.5, color: WebPalette.neutral700))),
            ],
          ),
        );

  /// Thẻ một chuyến: xe, trạng thái, giờ đi - về, tài xế, nơi đến, dự án, mục đích, người dùng xe.
  Widget _dispatchCard(CalendarFleetDispatch d, DateTime viewDay) {
    final cancelled = d.isCancelled;
    final highlighted = d.id == _highlightId;
    final color = _vehicleColor(d);
    final phase = fleetTripPhaseLabel(d, DateTime.now());
    // Xem một ngày: giờ nhìn từ ngày đó. Xem cả tháng: ghi ngày đủ để phân biệt các chuyến.
    final timeLabel = _selectedDay != null ? fleetTripTimeLabel(d, _selectedDay!) : _fmtRange(d.startAt, d.endAt);
    return GestureDetector(
      onTap: () => _showDispatchDetail(d),
      child: Container(
        decoration: BoxDecoration(
          color: cancelled ? WebPalette.neutral50 : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: highlighted ? WebPalette.info500 : (cancelled ? WebPalette.neutral200 : WebPalette.info200Xbae6fd),
            width: highlighted ? 2 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(width: 5, color: color),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 8, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              d.vehiclePlateNo.isNotEmpty ? '${d.vehiclePlateNo} · ${d.vehicleName}' : d.vehicleName,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: cancelled ? WebPalette.neutral400 : WebPalette.neutral900,
                                decoration: cancelled ? TextDecoration.lineThrough : null,
                              ),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(
                              color: cancelled ? WebPalette.danger50Xfee2e2 : WebPalette.neutral100,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              cancelled ? 'Đã huỷ' : phase,
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: cancelled ? WebPalette.danger600Xb91c1c : WebPalette.neutral600,
                              ),
                            ),
                          ),
                          if (!cancelled && widget.canDispatch) ...[
                            IconButton(
                              icon: BrandSlotIcon.lucide(MobileIconSlots.calendarFleetDispatchEdit, LucideIcons.pencil, size: 18, color: WebPalette.neutral600),
                              visualDensity: VisualDensity.compact,
                              onPressed: () => _openDispatchForm(editing: d),
                            ),
                            IconButton(
                              icon: BrandSlotIcon.lucide(MobileIconSlots.calendarFleetDispatchCancel, LucideIcons.circleX, size: 18, color: WebPalette.danger500),
                              visualDensity: VisualDensity.compact,
                              onPressed: () => _confirmCancel(d),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(timeLabel, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: WebPalette.info800X0369a1)),
                      _labelled('Tài xế', d.driverName ?? ''),
                      _labelled('Đến', d.destination),
                      _labelled('Dự án', d.projects.join('; ')),
                      _labelled('Mục đích', d.purpose),
                      _labelled('Người đặt', d.requesterName ?? ''),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final day = _selectedDay;
    final shown = (day == null ? _dispatches.where((d) => !d.isCancelled).toList() : fleetDispatchesOnDay(_dispatches, day))
      ..sort((a, b) => a.startAt.compareTo(b.startAt));
    return Column(
      children: [
        Container(color: Colors.white, child: _monthHeader()),
        if (_hasRequestUi) Container(color: Colors.white, child: _requestBar()),
        if (_vehicles.isNotEmpty)
          Container(
            color: Colors.white,
            height: scaledExtent(context, 44),
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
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
        _monthGrid(),
        const Divider(height: 1),
        _listHeader(shown.length),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            child: _loading
                ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
                : _error != null
                    ? ListView(
                        children: [
                          Padding(
                            padding: const EdgeInsets.all(20),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: WebPalette.danger500)),
                                const SizedBox(height: 10),
                                OutlinedButton(onPressed: _load, child: const Text('Thử lại')),
                              ],
                            ),
                          ),
                        ],
                      )
                    : shown.isEmpty
                        ? ListView(
                            children: [
                              const SizedBox(height: 40),
                              Center(
                                child: Text(
                                  day == null ? 'Chưa có lịch điều xe nào trong tháng này.' : 'Không có xe nào đi trong ngày này.',
                                  style: const TextStyle(color: WebPalette.neutral400, fontSize: 13),
                                ),
                              ),
                            ],
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                            itemCount: shown.length,
                            separatorBuilder: (_, _) => const SizedBox(height: 8),
                            itemBuilder: (_, i) => _dispatchCard(shown[i], day ?? shown[i].startAt),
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
  final TextEditingController _reasonCtrl = TextEditingController();
  CalendarDispatchHistory? _history;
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
    // Sửa chuyến có ghi lịch sử: lấy lịch sử để biết có bắt buộc lý do không (chuyến đã duyệt từ đăng ký xe).
    if (e != null) {
      widget.service.getFleetDispatchHistory(e.id).then((h) {
        if (mounted) setState(() => _history = h);
      }).catchError((Object _) {});
    }
  }

  @override
  void dispose() {
    _destCtrl.dispose();
    _purposeCtrl.dispose();
    _noteCtrl.dispose();
    _reasonCtrl.dispose();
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
    final reasonOn = widget.editing != null && (_history?.available ?? false);
    if (reasonOn) {
      final problem = fleetAdjustReasonError(_reasonCtrl.text, required: _history?.reasonRequired ?? false);
      if (problem != null) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(problem), backgroundColor: WebPalette.danger500, behavior: SnackBarBehavior.floating));
        return;
      }
    }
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
        final e = widget.editing!;
        await widget.service.updateFleetDispatch(e.id, {
          ...base,
          // Máy chủ thay toàn bộ chuyến khi sửa: gửi lại người dùng xe, số người, dự án để không bị gỡ mất (và không ghi vào lịch sử như vừa đổi).
          if ((e.requesterUserId ?? '').isNotEmpty) 'requesterUserId': e.requesterUserId,
          if (e.passengersCount != null) 'passengers': e.passengersCount,
          'projects': e.projectItems,
          if (reasonOn && _reasonCtrl.text.trim().isNotEmpty) 'reason': _reasonCtrl.text.trim(),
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
          backgroundColor: WebPalette.danger500,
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
          style: const TextStyle(color: WebPalette.danger600Xb91c1c, fontWeight: FontWeight.w700),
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
                        icon: const Icon(LucideIcons.x, size: 18, color: WebPalette.danger500),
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
                icon: BrandSlotIcon.lucide(MobileIconSlots.calendarFleetDispatchAddPeriod, LucideIcons.plus, size: 16),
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
            if (widget.editing != null && (_history?.available ?? false)) ...[
              const SizedBox(height: 8),
              TextField(
                controller: _reasonCtrl,
                minLines: 1,
                maxLines: 3,
                maxLength: 500,
                decoration: InputDecoration(
                  labelText: (_history?.reasonRequired ?? false) ? 'Lý do điều chỉnh *' : 'Lý do điều chỉnh (không bắt buộc)',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  isDense: true,
                ),
              ),
            ],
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
