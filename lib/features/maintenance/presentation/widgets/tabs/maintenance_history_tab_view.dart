import 'dart:async';

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';

import '../../../../../core/i18n/app_i18n.dart';
import '../../../../../core/theme/colors.dart';
import '../../../data/services/maintenance_occurrence_api.dart';
import '../../../domain/maintenance_occurrence.dart';
import '../../../domain/maintenance_plan.dart';
import '../maintenance_ui.dart';
import '../../../../../core/theme/text_scale.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Ngừng gõ chừng này thì gửi ô tìm lên máy chủ (Enter gửi ngay), như web `SEARCH_DEBOUNCE_MS`.
const Duration maintenanceSearchDebounce = Duration(milliseconds: 400);

const _statusOrder = ['planned', 'dispatch_pending', 'generated', 'in_progress', 'blocked', 'failed', 'completed'];

/// Lịch sử bảo trì (web `MaintenanceHistory`): máy chủ lọc và phân trang theo con trỏ, nên ô tìm và bộ lọc chạy trên
/// toàn bộ lịch sử, "Tải thêm" nối tiếp danh sách. Chạm một dòng mở chi tiết phiếu.
class MaintenanceHistoryTabView extends StatefulWidget {
  /// Chạm một dòng: mở chi tiết phiếu (web `onSelect` → `OccurrenceDetail`).
  final ValueChanged<Map<String, dynamic>>? onOpen;

  /// Lọc sẵn theo thiết bị (mở từ ma trận hoặc thẻ thiết bị).
  final String? initialAssetCode;

  /// Tăng lên để nạp lại từ đầu (nút làm mới, phiếu vừa đổi).
  final ValueListenable<int>? reload;

  const MaintenanceHistoryTabView({super.key, this.onOpen, this.initialAssetCode, this.reload});

  @override
  State<MaintenanceHistoryTabView> createState() => _MaintenanceHistoryTabViewState();
}

class _MaintenanceHistoryTabViewState extends State<MaintenanceHistoryTabView> {
  final _api = MaintenanceOccurrenceApi.instance;
  final _searchCtrl = TextEditingController();
  Timer? _debounce;

  late MaintHistoryFilter _filter = MaintHistoryFilter(assetCode: widget.initialAssetCode);
  MaintHistoryPage? _page;
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;
  int _seq = 0;
  String _sentSearch = '';

  @override
  void initState() {
    super.initState();
    widget.reload?.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    widget.reload?.removeListener(_load);
    _debounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final seq = ++_seq;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await _api.history(_filter);
      if (!mounted || seq != _seq) return;
      setState(() {
        _page = page;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || seq != _seq) return;
      setState(() {
        _loading = false;
        _error = e is MaintApiException && (e.message ?? '').isNotEmpty ? e.message : 'maintenance.plan.hist_err'.tr();
      });
    }
  }

  Future<void> _loadMore() async {
    final cursor = _page?.nextCursor;
    if (cursor == null || _loadingMore) return;
    final seq = _seq;
    setState(() => _loadingMore = true);
    try {
      final next = await _api.history(_filter, cursor: cursor);
      if (!mounted || seq != _seq) return;
      setState(() {
        _page = _page!.append(next);
        _loadingMore = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  void _apply(MaintHistoryFilter next) {
    _filter = next;
    _load();
  }

  void _commitSearch(String value) {
    final text = value.trim();
    // Chỉ nạp lại khi giá trị thật sự đổi: Enter lặp hoặc ngừng gõ không đổi gì thì không gọi máy chủ.
    if (text == _sentSearch) return;
    _sentSearch = text;
    _apply(_filter.copyWith(q: () => text.isEmpty ? null : text));
  }

  void _onSearchChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(maintenanceSearchDebounce, () => _commitSearch(value));
  }

  String _dmy(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<void> _pickDate({required bool from}) async {
    final current = DateTime.tryParse((from ? _filter.from : _filter.to) ?? '') ?? DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
      helpText: from ? 'maintenance.plan.hist_from'.tr() : 'maintenance.plan.hist_to'.tr(),
    );
    if (picked == null) return;
    final iso = _dmy(picked);
    _apply(from ? _filter.copyWith(from: () => iso) : _filter.copyWith(to: () => iso));
  }

  void _clear() {
    _debounce?.cancel();
    _searchCtrl.clear();
    _sentSearch = '';
    _apply(const MaintHistoryFilter());
  }

  String _statusLabel(String s) => const {'planned', 'in_progress', 'dispatch_pending', 'generated', 'completed', 'failed', 'blocked'}.contains(s)
      ? 'maintenance.occ.status_$s'.tr()
      : s;

  static Color _statusColor(String status) => switch (status) {
        'completed' => maintGreen,
        'in_progress' => maintBlue,
        'planned' => WebPalette.info400X6366f1,
        'dispatch_pending' || 'generated' => maintAmber,
        'failed' || 'blocked' => maintRed,
        _ => AppColors.slate500,
      };

  @override
  Widget build(BuildContext context) {
    final page = _page;
    final items = page?.items ?? const <Map<String, dynamic>>[];
    final total = page?.stats.total ?? items.length;
    final f = _filter;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: MaintSearchField(
            controller: _searchCtrl,
            hint: 'maintenance.plan.hist_search'.tr(),
            onChanged: _onSearchChanged,
            onSubmitted: (v) {
              _debounce?.cancel();
              _commitSearch(v);
            },
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
              children: [
                Text('maintenance.plan.hist_title'.tr(), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: WebPalette.neutral900)),
                const SizedBox(height: 4),
                Text(
                  page == null
                      ? 'maintenance.plan.hist_sub'.tr()
                      : '${'maintenance.plan.hist_sub'.tr()} ${'maintenance.plan.hist_stats'.tr(args: {'total': page.stats.total, 'done': page.stats.completed})}'
                          '${page.stats.completed > 0 ? ' ${'maintenance.plan.hist_ontime'.tr(args: {'rate': page.stats.onTimeRate})}' : ''}',
                  style: const TextStyle(fontSize: 12.5, color: AppColors.slate500, height: 1.4),
                ),
          if ((f.assetCode ?? '').isNotEmpty) ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: InputChip(
                label: Text('maintenance.plan.hist_asset'.tr(args: {'code': f.assetCode}), style: const TextStyle(fontSize: 12)),
                onDeleted: () => _apply(_filter.copyWith(assetCode: () => null)),
              ),
            ),
          ],
          const SizedBox(height: 10),
          Row(children: [
            Expanded(
              child: MaintDropdown(
                value: f.kind ?? '',
                options: [
                  (value: '', label: 'maintenance.plan.hist_kind_all'.tr()),
                  (value: 'preventive', label: 'maintenance.occ.kind_preventive'.tr()),
                  (value: 'incident', label: 'maintenance.occ.kind_incident'.tr()),
                ],
                onChanged: (v) => _apply(_filter.copyWith(kind: () => v.isEmpty ? null : v)),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: MaintDropdown(
                value: f.status ?? '',
                options: [
                  (value: '', label: 'maintenance.plan.hist_status_all'.tr()),
                  for (final s in _statusOrder) (value: s, label: _statusLabel(s)),
                ],
                onChanged: (v) => _apply(_filter.copyWith(status: () => v.isEmpty ? null : v)),
              ),
            ),
          ]),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: _dateButton('maintenance.plan.hist_from'.tr(), f.from, () => _pickDate(from: true), () => _apply(_filter.copyWith(from: () => null)))),
            const Padding(padding: EdgeInsets.symmetric(horizontal: 4), child: Text('→', style: TextStyle(color: AppColors.slate500, fontWeight: FontWeight.bold))),
            Expanded(child: _dateButton('maintenance.plan.hist_to'.tr(), f.to, () => _pickDate(from: false), () => _apply(_filter.copyWith(to: () => null)))),
            if (f.isFiltering) ...[
              const SizedBox(width: 6),
              InkWell(
                onTap: _clear,
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  height: scaledExtent(context, 40),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  decoration: BoxDecoration(color: WebPalette.danger50Xfef2f2, borderRadius: BorderRadius.circular(8), border: Border.all(color: WebPalette.danger100Xfecaca)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(LucideIcons.funnelX, size: 14, color: maintRed),
                    const SizedBox(width: 4),
                    Text('maintenance.plan.hist_clear'.tr(), style: const TextStyle(fontSize: 12, color: maintRed, fontWeight: FontWeight.w600)),
                  ]),
                ),
              ),
            ],
          ]),
          const SizedBox(height: 14),
          if (_loading && page == null)
            const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()))
          else if (_error != null && page == null)
            MaintEmpty(
              icon: LucideIcons.circleAlert,
              text: _error!,
              action: OutlinedButton(onPressed: _load, child: Text('maintenance.occ.retry'.tr())),
            )
          else ...[
            if (_loading) const Padding(padding: EdgeInsets.only(bottom: 10), child: LinearProgressIndicator(minHeight: 2)),
            if (items.isEmpty)
              MaintEmpty(
                icon: LucideIcons.history,
                text: f.isFiltering ? 'maintenance.plan.hist_no_match'.tr() : 'maintenance.plan.hist_empty'.tr(),
              )
            else
              for (final item in items) _card(item),
            const SizedBox(height: 4),
            Text('maintenance.plan.hist_loaded'.tr(args: {'n': items.length, 'total': total}),
                textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, color: AppColors.slate500)),
            if (page?.nextCursor != null)
              Center(
                child: TextButton(
                  onPressed: _loadingMore ? null : _loadMore,
                  child: Text(_loadingMore
                      ? 'maintenance.plan.hist_loading'.tr()
                      : 'maintenance.plan.hist_more'.tr(args: {'n': (total - items.length).clamp(0, 1 << 30)})),
                ),
              ),
          ],
        ],
      ),
    ),
        ),
      ],
    );
  }

  Widget _dateButton(String label, String? value, VoidCallback onTap, VoidCallback onClear) {
    final iso = value?.length == 10 || (value?.length ?? 0) > 10 ? value!.substring(0, 10) : value;
    final text = iso == null ? label : '${iso.substring(8, 10)}/${iso.substring(5, 7)}/${iso.substring(0, 4)}';
    final has = iso != null;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        height: scaledExtent(context, 40),
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: has ? maintBlue : WebPalette.neutral300),
        ),
        child: Row(children: [
          Icon(LucideIcons.calendar, size: 13, color: has ? maintBlue : AppColors.slate500),
          const SizedBox(width: 5),
          Expanded(
            child: Text(text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11.5, fontWeight: has ? FontWeight.w600 : FontWeight.normal, color: has ? WebPalette.neutral800 : AppColors.slate500)),
          ),
          if (has)
            InkWell(onTap: onClear, child: const Padding(padding: EdgeInsets.only(left: 2), child: Icon(LucideIcons.x, size: 14, color: AppColors.slate400))),
        ]),
      ),
    );
  }

  Widget _card(Map<String, dynamic> item) {
    final o = MaintOccurrence.fromJson(item);
    final statusColor = _statusColor(o.status);
    final chips = MaintRules.procedureChips(o);
    final people = [if (o.assigneeName != null) o.assigneeName!];
    final due = MaintRules.describeDue(o, DateTime.now());
    final done = MaintRules.describeCompletion(o);
    final card = MaintCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          MaintPill(o.isIncident ? 'maintenance.occ.kind_incident'.tr() : 'maintenance.occ.kind_preventive'.tr(), o.isIncident ? maintRed : maintBlue),
          if (o.assetCode.isNotEmpty) ...[
            const SizedBox(width: 8),
            Flexible(child: Text(o.assetCode, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: AppColors.slate500))),
          ],
          const Spacer(),
          MaintPill(_statusLabel(o.status), statusColor),
        ]),
        const SizedBox(height: 8),
        Text(o.title.isEmpty ? 'maintenance.plan.hist_untitled'.tr() : o.title,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: WebPalette.neutral900)),
        const SizedBox(height: 6),
        Wrap(spacing: 14, runSpacing: 4, children: [
          _meta(LucideIcons.calendar, 'maintenance.plan.mx_due_on'.tr(args: {'date': formatMaintenanceDate(o.dueAt, withTime: false)})),
          if (o.completedAt != null)
            _meta(LucideIcons.circleCheck, 'maintenance.plan.mx_done_on'.tr(args: {'date': formatMaintenanceDate(o.completedAt, withTime: false)}), color: maintGreen),
          if (people.isNotEmpty) _meta(LucideIcons.user, people.join(', ')),
        ]),
        if (due != null && due.late || done != null && done.late)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(maintTx((due != null && due.late) ? due.text : done!.text),
                style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: maintRed)),
          ),
        if (chips.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Wrap(spacing: 6, runSpacing: 4, children: [
              for (final c in chips)
                MaintPill(
                  c.parts.map(maintTx).join(' · '),
                  switch (c.tone) { 'red' => maintRed, 'green' => maintGreen, 'amber' => maintAmber, 'slate' => AppColors.slate500, _ => maintBlue },
                ),
            ]),
          ),
      ]),
    );
    final onOpen = widget.onOpen;
    if (onOpen == null || (item['id']?.toString() ?? '').isEmpty) return card;
    return GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => onOpen(item), child: card);
  }

  Widget _meta(IconData icon, String text, {Color color = AppColors.slate600}) => Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 13, color: AppColors.slate400),
        const SizedBox(width: 4),
        Flexible(child: Text(text, style: TextStyle(fontSize: 11.5, color: color))),
      ]);
}
