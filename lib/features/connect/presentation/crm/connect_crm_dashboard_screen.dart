import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../data/connect_crm_services.dart';
import '../../domain/connect_crm_models.dart';
import '../../domain/connect_crm_repository.dart';
import '../inbox/connect_staff_thread.dart';
import 'connect_cx_colors.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';

/// Mở bảng điều khiển đa đơn của khách hàng CRM [crmCustomerId] (từ "Bảng đơn hàng" ở Hồ sơ ERP, hoặc thẻ đơn phía nhân viên
/// `/customers?crm=<id>&order=<id>`).
Future<void> openCrmDashboard(
  BuildContext context, {
  required String crmCustomerId,
  String? initialOrderId,
  ConnectStaffCrmRepository? repository,
  Future<void> Function(String conversationId)? onOpenConversation,
}) {
  return Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => CrmCustomerDashboardScreen(crmCustomerId: crmCustomerId, initialOrderId: initialOrderId, repository: repository, onOpenConversation: onOpenConversation),
    ),
  );
}

/// "Thời điểm" ở ô Hoạt động gần đây: giờ hôm nay, "Hôm qua:", hoặc dd/mm.
String crmActivityTime(String? at, {DateTime? now}) {
  if (at == null) return '';
  final t = DateTime.tryParse(at)?.toLocal();
  if (t == null) return '';
  final today = now ?? DateTime.now();
  bool same(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;
  if (same(t, today)) return '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
  if (same(t, today.subtract(const Duration(days: 1)))) return 'Hôm qua:';
  return formatDayMonth(at);
}

/// NHÂN VIÊN (mobile): BẢNG ĐIỀU KHIỂN ĐA ĐƠN của một khách (mẫu màn 28, cùng dữ liệu web `CrmCustomerDashboard`): đầu "Cty Minh Phát (KH0123) ·
/// 5 đơn · Tổng giá trị 412 triệu · Công nợ: 84tr · Chat 💬"; bộ lọc giai đoạn · trễ hạn · công nợ · người phụ trách; xem Danh sách (máy hẹp) /
/// Bảng (máy rộng, bấm tiêu đề cột để sắp xếp) / Kanban theo giai đoạn; ba ô Cảnh báo · Việc cần làm hôm nay · Hoạt động gần đây. Bấm đơn → chi tiết
/// + chat riêng của đơn, gửi thẻ đơn cho khách, báo khách trễ hạn / gắn dự án. Dữ liệu theo quyền và phạm vi Bán hàng của chính nhân viên.
class CrmCustomerDashboardScreen extends StatefulWidget {
  const CrmCustomerDashboardScreen({super.key, required this.crmCustomerId, this.initialOrderId, this.repository, this.onOpenConversation});
  final String crmCustomerId;
  final String? initialOrderId;
  final ConnectStaffCrmRepository? repository;
  final Future<void> Function(String conversationId)? onOpenConversation;

  @override
  State<CrmCustomerDashboardScreen> createState() => _CrmCustomerDashboardScreenState();
}

class _CrmCustomerDashboardScreenState extends State<CrmCustomerDashboardScreen> {
  ConnectCrmDashboard? _board;
  String? _error;
  String _stage = '';
  bool _lateOnly = false;
  String _debt = 'all';
  String _owner = '';
  String _view = 'list';
  int _sortColumn = 0;
  bool _sortAsc = true;
  bool _openedInitial = false;

  ConnectStaffCrmRepository get _repo => widget.repository ?? ConnectCrmServices.instance.staff;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final b = await _repo.dashboard(widget.crmCustomerId);
      if (!mounted) return;
      setState(() {
        _board = b;
        _error = null;
      });
      final id = widget.initialOrderId;
      if (!_openedInitial && id != null) {
        _openedInitial = true;
        final o = b.orders.where((x) => x.id == id).firstOrNull;
        if (o != null) WidgetsBinding.instance.addPostFrameCallback((_) => _openOrder(o));
      }
    } catch (e) {
      if (mounted) setState(() => _error = connectCrmError(e, 'Không tải được bảng đơn hàng.'));
    }
  }

  Future<void> _openConversation(String id) async {
    if (id.isEmpty) return;
    final open = widget.onOpenConversation;
    if (open != null) return open(id);
    await openConnectStaffThreadById(context, id);
  }

  List<ConnectOrderSummary> _filtered(ConnectCrmDashboard b) {
    final list = b.orders.where((o) {
      if (_stage.isNotEmpty && o.stage != _stage) return false;
      if (_lateOnly && !(o.late && !o.closed)) return false;
      final debt = (o.outstanding ?? 0) > 0;
      if (_debt == 'open' && !debt) return false;
      if (_debt == 'clear' && debt) return false;
      if (_owner.isNotEmpty && o.ownerUserId != _owner) return false;
      return true;
    }).toList();
    int cmp(ConnectOrderSummary a, ConnectOrderSummary b) => switch (_sortColumn) {
      1 => a.title.compareTo(b.title),
      2 => (a.contract?.code ?? '').compareTo(b.contract?.code ?? ''),
      3 => a.totalAmount.compareTo(b.totalAmount),
      4 => crmPortalOrderStages.indexOf(a.stage).compareTo(crmPortalOrderStages.indexOf(b.stage)),
      5 => a.progressPercent.compareTo(b.progressPercent),
      6 => a.dueSortKey.compareTo(b.dueSortKey),
      7 => (a.outstanding ?? 0).compareTo(b.outstanding ?? 0),
      8 => (a.ownerName ?? '').compareTo(b.ownerName ?? ''),
      _ => a.code.compareTo(b.code),
    };
    list.sort((a, b) => _sortAsc ? cmp(a, b) : cmp(b, a));
    return list;
  }

  void _openOrder(ConnectOrderSummary o) {
    final b = _board;
    if (b == null) return;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) => _OrderPanel(
        order: o,
        board: b,
        crmCustomerId: widget.crmCustomerId,
        repository: _repo,
        onOpenConversation: (id) async {
          Navigator.of(ctx).pop();
          await _openConversation(id);
        },
        onNotice: () async {
          Navigator.of(ctx).pop();
          final saved = await showModalBottomSheet<bool>(
            context: context,
            isScrollControlled: true,
            useSafeArea: true,
            showDragHandle: true,
            builder: (c2) => Padding(padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(c2).bottom), child: _NoticeSheet(order: o, crmCustomerId: widget.crmCustomerId, repository: _repo)),
          );
          if (saved == true) unawaited(_load());
        },
      ),
    );
  }

  Widget _filters(ConnectCrmDashboard b) {
    DropdownMenuItem<String> item(String v, String t) => DropdownMenuItem(value: v, child: Text(t, style: const TextStyle(fontSize: 13)));
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        DropdownButton<String>(
          key: const Key('dashStage'),
          value: _stage,
          items: [item('', 'Mọi giai đoạn'), for (final s in crmPortalOrderStages) item(s, crmPortalStageShortLabels[s]!)],
          onChanged: (v) => setState(() => _stage = v ?? ''),
        ),
        FilterChip(key: const Key('dashLate'), label: const Text('Trễ hạn'), selected: _lateOnly, onSelected: (v) => setState(() => _lateOnly = v)),
        DropdownButton<String>(
          key: const Key('dashDebt'),
          value: _debt,
          items: [item('all', 'Công nợ: tất cả'), item('open', 'Còn công nợ'), item('clear', 'Hết công nợ')],
          onChanged: (v) => setState(() => _debt = v ?? 'all'),
        ),
        DropdownButton<String>(
          key: const Key('dashOwner'),
          value: b.people.any((p) => p.userId == _owner) ? _owner : '',
          items: [item('', 'Mọi người phụ trách'), for (final p in b.people) item(p.userId, p.name)],
          onChanged: (v) => setState(() => _owner = v ?? ''),
        ),
        SegmentedButton<String>(
          key: const Key('dashView'),
          showSelectedIcon: false,
          style: const ButtonStyle(visualDensity: VisualDensity.compact),
          segments: const [ButtonSegment(value: 'list', label: Text('Bảng')), ButtonSegment(value: 'kanban', label: Text('Kanban'))],
          selected: {_view},
          onSelectionChanged: (s) => setState(() => _view = s.first),
        ),
      ],
    );
  }

  Widget _orderTile(ConnectCrmDashboard b, ConnectOrderSummary o) {
    final due = o.due;
    final unread = b.orderChats[o.id]?.unread ?? 0;
    return Card(
      key: Key('dashOrder_${o.id}'),
      margin: const EdgeInsets.only(bottom: 8),
      elevation: 0,
      shape: RoundedRectangleBorder(side: const BorderSide(color: WebPalette.neutral200), borderRadius: BorderRadius.circular(10)),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => _openOrder(o),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(o.code, style: const TextStyle(fontWeight: FontWeight.w700)),
                  if (unread > 0) ...[const SizedBox(width: 6), Badge(label: Text('$unread'))],
                  const SizedBox(width: 6),
                  Expanded(child: Text(o.title, maxLines: 2, overflow: TextOverflow.ellipsis)),
                  Text(formatVndShort(o.totalAmount), style: const TextStyle(fontWeight: FontWeight.w600)),
                ],
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  ConnectCxTag(label: o.stageShortText, tone: o.tone),
                  const SizedBox(width: 8),
                  Expanded(child: ConnectCxBar(percent: o.progressPercent, tone: o.tone)),
                  const SizedBox(width: 6),
                  Text('${o.progressPercent}%', style: const TextStyle(fontSize: 12)),
                ],
              ),
              Text(
                [
                  if (o.contract != null) '${o.contract!.code} ${o.contract!.signed ? '✔' : '⏳'}',
                  'Hạn ${due.text}',
                  'Công nợ ${(o.outstanding ?? 0) > 0 ? formatVndShort(o.outstanding!) : '0'}',
                  o.ownerName ?? '—',
                ].join(' · '),
                style: TextStyle(fontSize: 12, color: due.late ? ConnectCx.danger : WebPalette.neutral500, fontWeight: due.late ? FontWeight.w700 : FontWeight.w400),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _table(ConnectCrmDashboard b, List<ConnectOrderSummary> orders) {
    void sort(int i, bool asc) => setState(() {
      _sortColumn = i;
      _sortAsc = asc;
    });
    DataColumn col(String t, {bool numeric = false}) => DataColumn(label: Text(t), numeric: numeric, onSort: sort);
    return SingleChildScrollView(
      key: const Key('dashTable'),
      scrollDirection: Axis.horizontal,
      child: DataTable(
        sortColumnIndex: _sortColumn,
        sortAscending: _sortAsc,
        showCheckboxColumn: false,
        dataRowMinHeight: 44,
        dataRowMaxHeight: double.infinity,
        columns: [
          col('Mã đơn'),
          col('Nội dung'),
          col('Hợp đồng'),
          col('Giá trị', numeric: true),
          col('Giai đoạn'),
          col('Tiến độ'),
          col('Hạn giao'),
          col('Công nợ', numeric: true),
          col('Phụ trách'),
        ],
        rows: [
          for (final o in orders)
            DataRow(
              onSelectChanged: (_) => _openOrder(o),
              cells: [
                DataCell(Row(mainAxisSize: MainAxisSize.min, children: [Text(o.code, style: const TextStyle(fontWeight: FontWeight.w700)), if ((b.orderChats[o.id]?.unread ?? 0) > 0) ...[const SizedBox(width: 6), Badge(label: Text('${b.orderChats[o.id]!.unread}'))]])),
                DataCell(ConstrainedBox(constraints: const BoxConstraints(maxWidth: 200), child: Text(o.title, softWrap: true))),
                DataCell(Text(o.contract == null ? '—' : '${o.contract!.code} ${o.contract!.signed ? '✔' : '⏳'}')),
                DataCell(Text(formatVndShort(o.totalAmount))),
                DataCell(ConnectCxTag(label: o.stageShortText, tone: o.tone)),
                DataCell(SizedBox(width: 110, child: Row(children: [Expanded(child: ConnectCxBar(percent: o.progressPercent, tone: o.tone)), const SizedBox(width: 4), Text('${o.progressPercent}%')]))),
                DataCell(Text(o.due.text, style: TextStyle(color: o.due.late ? ConnectCx.danger : null, fontWeight: o.due.late ? FontWeight.w700 : null))),
                DataCell(Text((o.outstanding ?? 0) > 0 ? formatVndShort(o.outstanding!) : '0')),
                DataCell(Text(o.ownerName ?? '—')),
              ],
            ),
        ],
      ),
    );
  }

  Widget _kanban(ConnectCrmDashboard b, List<ConnectOrderSummary> orders) {
    final stages = crmPortalOrderStages.where((s) => b.orders.any((o) => o.stage == s)).toList();
    return SizedBox(
      height: 320,
      child: ListView(
        key: const Key('dashKanban'),
        scrollDirection: Axis.horizontal,
        children: [
          for (final s in stages.isEmpty ? const ['in_progress'] : stages)
            Container(
              width: 220,
              margin: const EdgeInsets.only(right: 8),
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(color: WebPalette.neutral100, borderRadius: BorderRadius.circular(10)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(children: [Expanded(child: Text(crmPortalStageShortLabels[s]!, style: const TextStyle(fontWeight: FontWeight.w700))), Text('${orders.where((o) => o.stage == s).length}')]),
                  const SizedBox(height: 6),
                  Expanded(
                    child: ListView(
                      children: [
                        for (final o in orders.where((o) => o.stage == s))
                          Card(
                            margin: const EdgeInsets.only(bottom: 6),
                            child: InkWell(
                              onTap: () => _openOrder(o),
                              child: Padding(
                                padding: const EdgeInsets.all(8),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text.rich(TextSpan(children: [TextSpan(text: o.code, style: const TextStyle(fontWeight: FontWeight.w700)), TextSpan(text: ' · ${o.title}')]), style: const TextStyle(fontSize: 12.5)),
                                    ConnectCxBar(percent: o.progressPercent, tone: o.tone),
                                    Text('${o.progressPercent}% · ${o.due.text} · ${o.ownerName ?? '—'}', style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral500)),
                                  ],
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _box(String title, List<Widget> items, {Color? bg, Key? key}) => Container(
    key: key,
    width: double.infinity,
    margin: const EdgeInsets.only(top: 8),
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(color: bg ?? WebPalette.neutral50, borderRadius: BorderRadius.circular(10), border: Border.all(color: WebPalette.neutral200)),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: const TextStyle(fontWeight: FontWeight.w700)), ...items]),
  );

  Widget _bullet(String text, {String? orderId, ConnectCrmDashboard? b}) {
    final o = orderId == null ? null : b?.orders.where((x) => x.id == orderId).firstOrNull;
    return InkWell(
      onTap: o == null ? null : () => _openOrder(o),
      child: Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Text('• $text', style: const TextStyle(fontSize: 13))),
    );
  }

  @override
  Widget build(BuildContext context) {
    final b = _board;
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0.5,
        title: const Text('Bảng điều khiển đơn hàng của khách', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: WebPalette.neutral900)),
      ),
      body: b == null
          ? Center(child: Text(_error ?? 'Đang tải…', key: const Key('dashState'), style: TextStyle(color: _error == null ? WebPalette.neutral500 : ConnectCx.danger)))
          : LayoutBuilder(
              builder: (context, box) {
                final wide = box.maxWidth >= 720;
                final orders = _filtered(b);
                return RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    key: const Key('dashBody'),
                    padding: const EdgeInsets.all(12),
                    children: [
                      Container(
                        key: const Key('dashHead'),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(color: WebPalette.neutral900, borderRadius: BorderRadius.circular(10)),
                        child: Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          runSpacing: 4,
                          spacing: 8,
                          children: [
                            Text('${b.customerName} (${b.customerCode}) · ${b.orderCount} đơn · Tổng giá trị ${formatMillions(b.totalValue)}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (b.receivableBalance != null) Text('Công nợ: ${formatVndShort(b.receivableBalance!)} · ', style: const TextStyle(color: Colors.white)),
                                InkWell(
                                  key: const Key('dashChat'),
                                  onTap: b.mainConversationId == null ? null : () => _openConversation(b.mainConversationId!),
                                  child: const Padding(padding: EdgeInsets.symmetric(vertical: 6), child: Text('Chat 💬', style: TextStyle(color: Colors.white, decoration: TextDecoration.underline, decorationColor: Colors.white))),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                      _filters(b),
                      const SizedBox(height: 6),
                      if (orders.isEmpty)
                        const Padding(padding: EdgeInsets.all(20), child: Center(child: Text('Không có đơn nào khớp bộ lọc.', style: TextStyle(color: WebPalette.neutral500))))
                      else if (_view == 'kanban')
                        _kanban(b, orders)
                      else if (wide)
                        _table(b, orders)
                      else
                        for (final o in orders) _orderTile(b, o),
                      _box('🚨 Cảnh báo (${b.alerts.length})', [for (final a in b.alerts) _bullet(a.text, orderId: a.orderId, b: b)], bg: ConnectCx.tagRedBg, key: const Key('dashAlerts')),
                      _box('📌 Việc cần làm hôm nay', [for (final t in b.todos) _bullet(t.text, orderId: t.orderId, b: b)], bg: ConnectCx.warningBg),
                      _box('🕘 Hoạt động gần đây', [for (final a in b.activity) Padding(padding: const EdgeInsets.symmetric(vertical: 3), child: Text('${crmActivityTime(a.at)} ${a.text}', style: const TextStyle(fontSize: 13)))]),
                      const Padding(
                        padding: EdgeInsets.only(top: 8),
                        child: Text('Bấm vào đơn → mở chi tiết + chat riêng của đơn. Bộ lọc: giai đoạn · trễ hạn · công nợ · người phụ trách. Có thể xem dạng Kanban theo giai đoạn.', style: TextStyle(fontSize: 12, color: WebPalette.neutral500)),
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }
}

/// Chi tiết một đơn ở bảng điều khiển: tóm tắt + 💬 Chat riêng của đơn, 📦 Gửi thẻ đơn cho khách, Báo khách trễ hạn / gắn dự án.
class _OrderPanel extends StatefulWidget {
  const _OrderPanel({required this.order, required this.board, required this.crmCustomerId, required this.repository, required this.onOpenConversation, required this.onNotice});
  final ConnectOrderSummary order;
  final ConnectCrmDashboard board;
  final String crmCustomerId;
  final ConnectStaffCrmRepository repository;
  final Future<void> Function(String conversationId) onOpenConversation;
  final VoidCallback onNotice;

  @override
  State<_OrderPanel> createState() => _OrderPanelState();
}

class _OrderPanelState extends State<_OrderPanel> {
  String? _error;
  bool _sent = false;

  Widget _kv(String k, String v, {bool danger = false}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(width: 96, child: Text(k, style: const TextStyle(color: WebPalette.neutral500))),
        Expanded(child: Text(v, style: TextStyle(color: danger ? ConnectCx.danger : null, fontWeight: danger ? FontWeight.w700 : null))),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final o = widget.order;
    final chat = widget.board.orderChats[o.id];
    final due = o.due;
    final main = widget.board.mainConversationId;
    return SingleChildScrollView(
      key: const Key('dashOrderPanel'),
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('${o.code} · ${o.title}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          Row(children: [ConnectCxTag(label: o.stageShortText, tone: o.tone), const SizedBox(width: 8), Expanded(child: Text(o.statusLabel))]),
          ConnectCxBar(percent: o.progressPercent, tone: o.tone),
          Text(o.summaryLine, style: const TextStyle(fontSize: 12.5, color: WebPalette.neutral500)),
          const SizedBox(height: 6),
          _kv('Hợp đồng', o.contract == null ? '—' : '${o.contract!.code} ${o.contract!.signed ? '✔' : '⏳'}'),
          _kv('Giá trị', formatVndShort(o.totalAmount)),
          _kv('Hạn giao', due.text, danger: due.late),
          _kv('Công nợ', (o.outstanding ?? 0) > 0 ? formatVndShort(o.outstanding!) : '0'),
          _kv('Phụ trách', o.ownerName ?? '—'),
          if ((o.delay?.reason ?? '').isNotEmpty) _kv('Lý do trễ', o.delay!.reason!),
          if (_error != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(_error!, style: const TextStyle(color: ConnectCx.danger))),
          if (_sent) const Padding(padding: EdgeInsets.only(top: 6), child: Text('Đã gửi thẻ đơn cho khách.', key: Key('dashCardSent'), style: TextStyle(color: WebPalette.success500X10b981))),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              FilledButton(
                key: const Key('dashOrderChat'),
                onPressed: () async {
                  final id = chat?.conversationId;
                  if (id != null) return widget.onOpenConversation(id);
                  try {
                    final created = await widget.repository.orderChat(o.id, widget.crmCustomerId);
                    await widget.onOpenConversation(created);
                  } catch (e) {
                    if (mounted) setState(() => _error = connectCrmError(e, 'Không mở được chat của đơn.'));
                  }
                },
                child: Text('💬 Chat riêng của đơn${(chat?.unread ?? 0) > 0 ? ' (${chat!.unread})' : ''}'),
              ),
              if (main != null)
                OutlinedButton(
                  key: const Key('dashSendCard'),
                  onPressed: () async {
                    try {
                      await ConnectCrmServices.instance.staffCards.send(main, source: 'crm.order', recordId: o.id);
                      if (mounted) setState(() => _sent = true);
                    } catch (e) {
                      if (mounted) setState(() => _error = connectCrmError(e, 'Không gửi được.'));
                    }
                  },
                  child: const Text('📦 Gửi thẻ đơn cho khách'),
                ),
              OutlinedButton(key: const Key('dashNotice'), onPressed: widget.onNotice, child: const Text('Báo khách trễ hạn / gắn dự án')),
            ],
          ),
        ],
      ),
    );
  }
}

/// "Thông báo cho khách · SO-1045": lý do trễ (khách thấy), ngày giao mới dự kiến, dự án liên quan (tiến độ dự án tính vào % tiến độ đơn).
class _NoticeSheet extends StatefulWidget {
  const _NoticeSheet({required this.order, required this.crmCustomerId, required this.repository});
  final ConnectOrderSummary order;
  final String crmCustomerId;
  final ConnectStaffCrmRepository repository;

  @override
  State<_NoticeSheet> createState() => _NoticeSheetState();
}

class _NoticeSheetState extends State<_NoticeSheet> {
  late final _reason = TextEditingController(text: widget.order.delay?.reason ?? '');
  late String? _date = widget.order.delay?.revisedDate;
  late String? _project = widget.order.projectId;
  List<ConnectWorkspaceProjectOption> _projects = const [];
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    widget.repository.projects(widget.crmCustomerId).then((p) {
      if (mounted) setState(() => _projects = p);
    }).catchError((Object _) {});
  }

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.repository.saveNotice(widget.order.id, reason: _reason.text.trim().isEmpty ? null : _reason.text.trim(), revisedDate: _date, projectId: _project);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = connectCrmError(e, 'Không lưu được.');
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Thông báo cho khách · ${widget.order.code}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          const SizedBox(height: 10),
          TextField(
            key: const Key('noticeReason'),
            controller: _reason,
            maxLength: 500,
            minLines: 2,
            maxLines: 4,
            decoration: const InputDecoration(labelText: 'Lý do trễ (khách thấy)', hintText: 'VD: chờ phôi thép nhập về', border: OutlineInputBorder()),
          ),
          ListTile(
            key: const Key('noticeDate'),
            contentPadding: EdgeInsets.zero,
            title: const Text('Ngày giao mới dự kiến'),
            subtitle: Text(_date == null ? 'Chưa chọn' : formatDate(_date)),
            trailing: const Icon(LucideIcons.calendar, size: 20),
            onTap: () async {
              final now = DateTime.now();
              final picked = await showDatePicker(context: context, initialDate: DateTime.tryParse(_date ?? '') ?? now, firstDate: DateTime(now.year - 1), lastDate: DateTime(now.year + 3));
              if (picked != null) setState(() => _date = isoDay(picked));
            },
          ),
          DropdownButtonFormField<String?>(
            key: const Key('noticeProject'),
            initialValue: _projects.any((p) => p.id == _project) ? _project : null,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Dự án liên quan (tiến độ dự án tính vào % tiến độ đơn)'),
            items: [
              const DropdownMenuItem<String?>(value: null, child: Text('Không gắn dự án')),
              for (final p in _projects) DropdownMenuItem<String?>(value: p.id, child: Text('${p.name}${p.progressPercent == null ? '' : ' · ${p.progressPercent}%'}')),
            ],
            onChanged: (v) => setState(() => _project = v),
          ),
          if (_error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_error!, style: const TextStyle(color: ConnectCx.danger))),
          const SizedBox(height: 14),
          FilledButton(key: const Key('noticeSave'), style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)), onPressed: _busy ? null : _save, child: Text(_busy ? 'Đang lưu…' : 'Lưu và báo khách')),
        ],
      ),
    );
  }
}
