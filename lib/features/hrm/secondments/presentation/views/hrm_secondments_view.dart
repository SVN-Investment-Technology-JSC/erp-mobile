import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';
import 'package:flutter/material.dart';
import '../../../../../core/utils/app_toast.dart';
import '../../data/hrm_secondment_api.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Màn hình Điều động nhân viên & QLTT cho HCNS (`hrm.secondment.manage`).
class HrmSecondmentsView extends StatefulWidget {
  const HrmSecondmentsView({super.key, this.initialOrderId});

  /// Mở sẵn chi tiết lệnh (link thông báo `/modules/hrm/secondments?order=<id>`).
  final String? initialOrderId;

  @override
  State<HrmSecondmentsView> createState() => _HrmSecondmentsViewState();
}

class _HrmSecondmentsViewState extends State<HrmSecondmentsView> {
  final HrmSecondmentApi _api = HrmSecondmentApi();
  final TextEditingController _searchCtrl = TextEditingController();

  List<HrmSecondmentOrder> _orders = [];
  List<HrmSecondmentPersonOption> _people = [];
  bool _loading = true;
  String _statusFilter = 'ALL';
  String _query = '';

  @override
  void initState() {
    super.initState();
    _load();
    _openInitialOrder();
    _api.getPeopleContext().then((list) {
      if (mounted) setState(() => _people = list);
    });
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _openInitialOrder() async {
    final id = widget.initialOrderId?.trim();
    if (id == null || id.isEmpty) return;
    final res = await _api.getDetail(id);
    if (!mounted) return;
    final order = res.data;
    if (order != null) {
      await _openDetailSheet(order);
    } else if (res.error != null) {
      AppToast.error(context, res.error!);
    }
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final res = await _api.list(
      status: _statusFilter == 'ALL' ? null : _statusFilter,
      q: _query,
    );
    if (!mounted) return;
    setState(() {
      _orders = res.data ?? [];
      _loading = false;
    });
    if (!res.ok && res.error != null) {
      AppToast.error(context, res.error!);
    }
  }

  Color _statusBg(String st) {
    switch (st) {
      case 'EFFECTIVE':
        return WebPalette.success50Xdcfce7;
      case 'PENDING':
        return WebPalette.primary100Xfef3c7;
      case 'REJECTED':
      case 'CANCELLED':
        return WebPalette.danger50Xfee2e2;
      default:
        return WebPalette.neutral100;
    }
  }

  Color _statusFg(String st) {
    switch (st) {
      case 'EFFECTIVE':
        return WebPalette.success600X15803d;
      case 'PENDING':
        return WebPalette.warning700Xb45309;
      case 'REJECTED':
      case 'CANCELLED':
        return WebPalette.danger600Xb91c1c;
      default:
        return WebPalette.neutral600;
    }
  }

  Future<void> _openCreateSheet() async {
    final created = await showAppModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
      builder: (_) => _CreateSecondmentSheet(api: _api, people: _people),
    );
    if (created == true && mounted) {
      await _load();
    }
  }

  Future<void> _openDetailSheet(HrmSecondmentOrder order) async {
    final changed = await showAppModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
      builder: (_) => _SecondmentDetailSheet(api: _api, order: order),
    );
    if (changed == true && mounted) {
      await _load();
    }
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
                child: TextField(
                  controller: _searchCtrl,
                  onSubmitted: (v) {
                    setState(() => _query = v.trim());
                    _load();
                  },
                  decoration: InputDecoration(
                    hintText: 'Tìm nhân viên, QLTT, nơi đến...',
                    hintStyle: const TextStyle(fontSize: 13, color: WebPalette.neutral400),
                    prefixIcon: const Icon(LucideIcons.search, size: 18),
                    suffixIcon: _query.isNotEmpty
                        ? IconButton(
                            icon: const Icon(LucideIcons.x, size: 16),
                            onPressed: () {
                              _searchCtrl.clear();
                              setState(() => _query = '');
                              _load();
                            },
                          )
                        : null,
                    isDense: true,
                    filled: true,
                    fillColor: WebPalette.neutral100,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.icon(
                onPressed: _openCreateSheet,
                icon: const Icon(LucideIcons.plus, size: 18),
                label: const Text('Tạo lệnh', style: TextStyle(fontSize: 12.5)),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final st in const [
                  ('ALL', 'Tất cả'),
                  ('DRAFT', 'Nháp'),
                  ('PENDING', 'Chờ duyệt'),
                  ('EFFECTIVE', 'Có hiệu lực'),
                  ('CANCELLED', 'Đã huỷ'),
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(st.$2, style: const TextStyle(fontSize: 11.5)),
                      selected: _statusFilter == st.$1,
                      visualDensity: VisualDensity.compact,
                      onSelected: (_) {
                        if (_statusFilter != st.$1) {
                          setState(() => _statusFilter = st.$1);
                          _load();
                        }
                      },
                    ),
                  ),
              ],
            ),
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            child: _loading
                ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
                : _orders.isEmpty
                    ? ListView(
                        children: const [
                          SizedBox(height: 80),
                          Center(
                            child: Text(
                              'Chưa có lệnh điều động nào.',
                              style: TextStyle(fontSize: 13, color: WebPalette.neutral400),
                            ),
                          ),
                        ],
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                        itemCount: _orders.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (_, i) {
                          final o = _orders[i];
                          final st = o.displayStatus;
                          return InkWell(
                            onTap: () => _openDetailSheet(o),
                            borderRadius: BorderRadius.circular(14),
                            child: Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: WebPalette.neutral200),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          o.employeeName.isNotEmpty ? o.employeeName : o.employeeUserId,
                                          style: const TextStyle(
                                            fontSize: 14.5,
                                            fontWeight: FontWeight.w700,
                                            color: WebPalette.neutral900,
                                          ),
                                        ),
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                        decoration: BoxDecoration(
                                          color: _statusBg(st),
                                          borderRadius: BorderRadius.circular(20),
                                        ),
                                        child: Text(
                                          o.statusLabel,
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700,
                                            color: _statusFg(st),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    'QLTT: ${o.actingManagerName.isNotEmpty ? o.actingManagerName : o.actingManagerUserId} · ${o.fromDate} → ${o.toDate}',
                                    style: const TextStyle(fontSize: 12.5, color: WebPalette.neutral700),
                                  ),
                                  if (o.destination.isNotEmpty) ...[
                                    const SizedBox(height: 3),
                                    Text(
                                      'Nơi đến: ${o.destination}',
                                      style: const TextStyle(fontSize: 12, color: WebPalette.neutral500),
                                    ),
                                  ],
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

class _CreateSecondmentSheet extends StatefulWidget {
  final HrmSecondmentApi api;
  final List<HrmSecondmentPersonOption> people;
  const _CreateSecondmentSheet({required this.api, required this.people});

  @override
  State<_CreateSecondmentSheet> createState() => _CreateSecondmentSheetState();
}

class _CreateSecondmentSheetState extends State<_CreateSecondmentSheet> {
  final TextEditingController _destCtrl = TextEditingController();
  final TextEditingController _reasonCtrl = TextEditingController();
  HrmSecondmentPersonOption? _employee;
  HrmSecondmentPersonOption? _actingManager;
  DateTime _fromDate = DateTime.now();
  DateTime _toDate = DateTime.now().add(const Duration(days: 14));
  bool _saving = false;

  @override
  void dispose() {
    _destCtrl.dispose();
    _reasonCtrl.dispose();
    super.dispose();
  }

  String _isoDate(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<void> _pickPerson({required bool isActingManager}) async {
    final picked = await showAppModalBottomSheet<HrmSecondmentPersonOption>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
      builder: (_) => _PersonSearchPickerSheet(
        title: isActingManager ? 'Chọn QLTT (Quản lý trực tiếp tạm thời)' : 'Chọn nhân viên điều động',
        people: widget.people,
      ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (isActingManager) {
        _actingManager = picked;
      } else {
        _employee = picked;
      }
    });
  }

  Future<void> _submit() async {
    if (_employee == null || _actingManager == null || _destCtrl.text.trim().isEmpty) {
      AppToast.error(context, 'Vui lòng chọn nhân viên, QLTT và nhập nơi đến.');
      return;
    }
    setState(() => _saving = true);
    final res = await widget.api.create(
      employeeUserId: _employee!.userId,
      destination: _destCtrl.text.trim(),
      fromDate: _isoDate(_fromDate),
      toDate: _isoDate(_toDate),
      actingManagerUserId: _actingManager!.userId,
      reason: _reasonCtrl.text.trim(),
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (res.ok) {
      AppToast.success(context, 'Đã tạo lệnh điều động.');
      Navigator.pop(context, true);
    } else {
      AppToast.error(context, res.error ?? 'Không thể tạo lệnh điều động.');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 14, 16, MediaQuery.viewInsetsOf(context).bottom + 18),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Tạo lệnh điều động nhân viên', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            const SizedBox(height: 12),
            ListTile(
              dense: true,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
                side: const BorderSide(color: WebPalette.neutral200),
              ),
              title: Text(_employee?.fullName ?? 'Chọn nhân viên điều động *'),
              trailing: const Icon(LucideIcons.search, size: 18),
              onTap: () => _pickPerson(isActingManager: false),
            ),
            const SizedBox(height: 8),
            ListTile(
              dense: true,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
                side: const BorderSide(color: WebPalette.neutral200),
              ),
              title: Text(_actingManager?.fullName ?? 'Chọn QLTT (Quản lý trực tiếp tạm thời) *'),
              trailing: const Icon(LucideIcons.search, size: 18),
              onTap: () => _pickPerson(isActingManager: true),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _destCtrl,
              decoration: InputDecoration(
                labelText: 'Nơi đến *',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                isDense: true,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () async {
                      final d = await showDatePicker(
                        context: context,
                        initialDate: _fromDate,
                        firstDate: DateTime(2020),
                        lastDate: DateTime(2035),
                      );
                      if (d != null && mounted) setState(() => _fromDate = d);
                    },
                    child: Text('Từ: ${_isoDate(_fromDate)}', style: const TextStyle(fontSize: 12.5)),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton(
                    onPressed: () async {
                      final d = await showDatePicker(
                        context: context,
                        initialDate: _toDate.isBefore(_fromDate) ? _fromDate : _toDate,
                        firstDate: _fromDate,
                        lastDate: DateTime(2035),
                      );
                      if (d != null && mounted) setState(() => _toDate = d);
                    },
                    child: Text('Đến: ${_isoDate(_toDate)}', style: const TextStyle(fontSize: 12.5)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _reasonCtrl,
              minLines: 2,
              maxLines: 4,
              decoration: InputDecoration(
                labelText: 'Lý do điều động',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
              ),
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _saving ? null : _submit,
                child: _saving
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Text('Lưu lệnh điều động (Nháp)'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PersonSearchPickerSheet extends StatefulWidget {
  final String title;
  final List<HrmSecondmentPersonOption> people;
  const _PersonSearchPickerSheet({required this.title, required this.people});

  @override
  State<_PersonSearchPickerSheet> createState() => _PersonSearchPickerSheetState();
}

class _PersonSearchPickerSheetState extends State<_PersonSearchPickerSheet> {
  final TextEditingController _ctrl = TextEditingController();
  String _q = '';

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final q = _q.trim().toLowerCase();
    final filtered = q.isEmpty
        ? widget.people
        : widget.people
            .where((p) => p.fullName.toLowerCase().contains(q) || p.department.toLowerCase().contains(q))
            .toList();
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.6,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Text(widget.title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
            const SizedBox(height: 10),
            TextField(
              controller: _ctrl,
              autofocus: true,
              onChanged: (v) => setState(() => _q = v),
              decoration: InputDecoration(
                hintText: 'Tìm theo tên hoặc phòng ban...',
                prefixIcon: const Icon(LucideIcons.search, size: 18),
                isDense: true,
                filled: true,
                fillColor: WebPalette.neutral100,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: ListView.builder(
                itemCount: filtered.length,
                itemBuilder: (_, i) {
                  final p = filtered[i];
                  return ListTile(
                    dense: true,
                    title: Text(p.fullName),
                    subtitle: p.department.isNotEmpty ? Text(p.department) : null,
                    onTap: () => Navigator.pop(context, p),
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

class _SecondmentDetailSheet extends StatefulWidget {
  final HrmSecondmentApi api;
  final HrmSecondmentOrder order;
  const _SecondmentDetailSheet({required this.api, required this.order});

  @override
  State<_SecondmentDetailSheet> createState() => _SecondmentDetailSheetState();
}

class _SecondmentDetailSheetState extends State<_SecondmentDetailSheet> {
  bool _busy = false;

  Future<void> _run(Future<HrmSecondmentApiResult<bool>> Function() action, String okMsg) async {
    setState(() => _busy = true);
    final res = await action();
    if (!mounted) return;
    setState(() => _busy = false);
    if (res.ok) {
      AppToast.success(context, okMsg);
      Navigator.pop(context, true);
    } else {
      AppToast.error(context, res.error ?? 'Thao tác thất bại.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final o = widget.order;
    final st = o.displayStatus;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            o.orderCode.isNotEmpty ? 'Lệnh ${o.orderCode}' : 'Chi tiết lệnh điều động',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          Text('Nhân viên: ${o.employeeName.isNotEmpty ? o.employeeName : o.employeeUserId}'),
          Text('QLTT: ${o.actingManagerName.isNotEmpty ? o.actingManagerName : o.actingManagerUserId}'),
          Text('Thời gian: ${o.fromDate} → ${o.toDate}'),
          if (o.destination.isNotEmpty) Text('Nơi đến: ${o.destination}'),
          if (o.reason.isNotEmpty) Text('Lý do: ${o.reason}'),
          Text('Trạng thái: ${o.statusLabel}'),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (st == 'DRAFT')
                FilledButton(
                  onPressed: _busy ? null : () => _run(() => widget.api.submit(o.id), 'Đã gửi duyệt lệnh điều động.'),
                  child: const Text('Gửi duyệt'),
                ),
              if (st == 'EFFECTIVE')
                OutlinedButton(
                  onPressed: _busy
                      ? null
                      : () => _run(
                            () => widget.api.endEarly(o.id, reason: 'Kết thúc sớm theo quyết định HCNS'),
                            'Đã kết thúc sớm lệnh điều động.',
                          ),
                  child: const Text('Kết thúc sớm'),
                ),
              if (st == 'DRAFT' || st == 'PENDING')
                OutlinedButton(
                  style: OutlinedButton.styleFrom(foregroundColor: WebPalette.danger500),
                  onPressed: _busy ? null : () => _run(() => widget.api.cancel(o.id), 'Đã huỷ lệnh điều động.'),
                  child: const Text('Huỷ lệnh'),
                ),
              TextButton.icon(
                onPressed: _busy ? null : () => _run(() => widget.api.sync(o.id), 'Đã đối soát trạng thái với Quy trình.'),
                icon: const Icon(LucideIcons.refreshCw, size: 16),
                label: const Text('Đối soát'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
