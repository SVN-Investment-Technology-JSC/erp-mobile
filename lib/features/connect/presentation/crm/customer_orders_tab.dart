import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../auth/presentation/providers/auth_provider.dart';
import '../../data/connect_crm_services.dart';
import '../../domain/connect_crm_models.dart';
import '../../domain/connect_crm_repository.dart';
import '../../domain/connect_links.dart';
import '../../domain/connect_models.dart';
import 'connect_cx_colors.dart';
import 'connect_erp_card.dart';

/// Mở hội thoại của khách ([tenantCode], [conversationId]) sau "Hỏi nhà máy" / 💬. Mặc định: đưa link hội thoại vào [ConnectLinkInbox]
/// (vỏ khách chuyển sang tab Chat và mở hội thoại, như khi bấm thông báo đẩy).
typedef ConnectOpenCustomerConversation = Future<void> Function(BuildContext context, String tenantCode, String conversationId);

Future<void> _defaultOpenConversation(BuildContext context, String tenantCode, String conversationId) async {
  if (conversationId.isEmpty) return;
  Navigator.of(context).popUntil((r) => r.isFirst);
  ConnectLinkInbox.pending.value = ConnectLink(tenantCode: tenantCode, conversationId: conversationId);
}

/// Mở URL ký của chứng từ (xem / tải) bằng trình duyệt của máy. Thay được khi test.
typedef ConnectOpenUrl = Future<bool> Function(String url);

ConnectOpenUrl connectCrmOpenUrl = (url) => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);

const Map<String, String> _stateText = {
  'not_linked': 'Doanh nghiệp chưa gắn tài khoản của bạn với hồ sơ khách hàng. Nhắn doanh nghiệp để được xem đơn hàng.',
  'no_permission': 'Bạn chưa được cấp quyền xem đơn hàng / hóa đơn. Liên hệ doanh nghiệp để được cấp quyền.',
  'unavailable': 'Doanh nghiệp chưa bật quản lý đơn hàng trên kênh này.',
};

List<CustomerSession> _walletOf(BuildContext context) {
  try {
    return context.read<AuthProvider?>()?.customerWallet ?? const [];
  } catch (_) {
    return const [];
  }
}

/// Thanh trên trắng kiểu ERP (chữ tối, gạch dưới mảnh), như các màn khách khác.
class _CxTopBar extends StatelessWidget implements PreferredSizeWidget {
  const _CxTopBar({required this.title, this.onBack, this.actions = const []});
  final String title;
  final VoidCallback? onBack;
  final List<Widget> actions;

  @override
  Size get preferredSize => const Size.fromHeight(52);

  @override
  Widget build(BuildContext context) {
    return AppBar(
      backgroundColor: ConnectCx.surface,
      foregroundColor: ConnectCx.text,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      shape: const Border(bottom: BorderSide(color: ConnectCx.cardBorder)),
      systemOverlayStyle: SystemUiOverlayStyle.dark,
      toolbarHeight: 52,
      automaticallyImplyLeading: false,
      iconTheme: const IconThemeData(color: ConnectCx.text),
      actionsIconTheme: const IconThemeData(color: ConnectCx.text),
      leading: onBack == null
          ? null
          : IconButton(key: const Key('ordersBack'), tooltip: 'Quay lại danh sách đơn', icon: const Icon(LucideIcons.chevronLeft, color: ConnectCx.text), onPressed: onBack),
      titleSpacing: onBack == null ? 14 : 0,
      title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: ConnectCx.text)),
      actions: actions,
    );
  }
}

/// Tab "Đơn hàng" của KHÁCH (thanh tab dưới: Chat · Đơn hàng · Danh bạ · Cài đặt; mẫu màn 25): "Đơn hàng của tôi" 🔍, bốn ô Tổng đơn /
/// Đang thực hiện / Trễ hạn / Cần bạn xử lý (bấm để lọc), mỗi đơn một thẻ (mã · nội dung, nhãn giai đoạn, thanh tiến độ, dòng phụ, hợp đồng,
/// "N tin"). Bấm đơn mở chi tiết (màn 26–27). Khách ở nhiều doanh nghiệp: hàng chọn doanh nghiệp ở trên. Phần vỏ (M1) gắn widget này vào
/// chỗ "Đơn hàng". Dữ liệu chỉ của ĐÚNG khách hàng CRM gắn với tài khoản (máy chủ lọc).
class CustomerOrdersTab extends StatefulWidget {
  const CustomerOrdersTab({super.key, this.tenantCode, this.sessions, this.repositoryFor, this.onOpenConversation, this.initialOrderId, this.showTopBar = true});

  /// Doanh nghiệp mở sẵn; null = doanh nghiệp đang mở trong ví (hoặc đầu tiên).
  final String? tenantCode;

  /// Các doanh nghiệp của khách; null = ví phiên trong `AuthProvider`.
  final List<CustomerSession>? sessions;

  /// Nguồn dữ liệu theo doanh nghiệp; null = `ConnectCrmServices.customer`.
  final ConnectCustomerCrmRepository Function(String tenantCode)? repositoryFor;

  final ConnectOpenCustomerConversation? onOpenConversation;

  /// Mở thẳng một đơn (từ thẻ chat "Xem chi tiết · Theo dõi").
  final String? initialOrderId;

  /// Vẽ thanh trắng "Đơn hàng của tôi" (tắt khi nơi gắn đã có thanh riêng).
  final bool showTopBar;

  @override
  State<CustomerOrdersTab> createState() => _CustomerOrdersTabState();
}

class _CustomerOrdersTabState extends State<CustomerOrdersTab> {
  String? _tenant;
  ConnectOrderList? _data;
  String? _error;
  bool _loading = false;
  String _filter = 'all';
  bool _searching = false;
  final _q = TextEditingController();
  int _seq = 0;

  List<CustomerSession> get _sessions => widget.sessions ?? _walletOf(context);

  ConnectCustomerCrmRepository _repo(String tenant) => (widget.repositoryFor ?? ConnectCrmServices.instance.customer)(tenant);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final sessions = _sessions;
      String? active;
      try {
        active = context.read<AuthProvider?>()?.customerSession?.tenantCode;
      } catch (_) {}
      _tenant = widget.tenantCode ?? active ?? (sessions.isEmpty ? null : sessions.first.tenantCode);
      unawaited(_load());
      final id = widget.initialOrderId;
      if (id != null && _tenant != null) unawaited(_openOrder(id));
    });
  }

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final t = _tenant;
    if (t == null) {
      setState(() => _data = const ConnectOrderList(state: 'unavailable'));
      return;
    }
    final seq = ++_seq;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final d = await _repo(t).orders();
      if (mounted && seq == _seq) setState(() => _data = d);
    } catch (e) {
      if (mounted && seq == _seq) setState(() => _error = connectCrmError(e, 'Không tải được đơn hàng.'));
    } finally {
      if (mounted && seq == _seq) setState(() => _loading = false);
    }
  }

  Future<void> _openOrder(String orderId) async {
    final t = _tenant;
    if (t == null) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => CustomerOrderDetailScreen(tenantCode: t, orderId: orderId, repository: _repo(t), onOpenConversation: widget.onOpenConversation)),
    );
    if (mounted) unawaited(_load());
  }

  List<ConnectOrderSummary> _visible(ConnectOrderList d) {
    final q = _q.text.trim().toLowerCase();
    return d.orders.where((o) {
      if (_filter == 'active' && o.closed) return false;
      if (_filter == 'late' && !(o.late && !o.closed)) return false;
      if (_filter == 'action' && !(o.customerActions.isNotEmpty && !o.closed)) return false;
      return q.isEmpty || '${o.code} ${o.title} ${o.contract?.code ?? ''}'.toLowerCase().contains(q);
    }).toList();
  }

  Widget _kpi(String key, Color bg, int value, String label) {
    final on = _filter == key;
    return Expanded(
      child: Semantics(
        button: true,
        selected: on,
        child: InkWell(
          key: Key('ordersKpi_$key'),
          borderRadius: BorderRadius.circular(8),
          onTap: () => setState(() => _filter = on ? 'all' : key),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
            decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8), border: on ? Border.all(color: ConnectCx.accentStrong, width: 2) : null),
            child: Column(
              children: [
                Text('$value', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: ConnectCx.text)),
                Text(label, textAlign: TextAlign.center, style: const TextStyle(fontSize: 11, color: ConnectCx.text)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _orderCard(ConnectOrderSummary o) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Material(
        color: ConnectCx.surface,
        shape: RoundedRectangleBorder(side: const BorderSide(color: ConnectCx.orderBorder), borderRadius: BorderRadius.circular(10)),
        child: InkWell(
          key: Key('order_${o.id}'),
          borderRadius: BorderRadius.circular(10),
          onTap: () => _openOrder(o.id),
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text.rich(
                  TextSpan(children: [TextSpan(text: o.code, style: const TextStyle(fontWeight: FontWeight.w700)), TextSpan(text: ' · ${o.title}')]),
                  style: const TextStyle(fontSize: 12.5, color: ConnectCx.text),
                ),
                const SizedBox(height: 3),
                ConnectCxTag(label: o.tagLabel, tone: o.tone),
                if (o.stage != 'cancelled') ConnectCxBar(percent: o.progressPercent, tone: o.tone),
                Text(o.summaryLine, style: const TextStyle(fontSize: 12, color: ConnectCx.muted)),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(child: Text(o.contractLine ?? '', style: const TextStyle(fontSize: 12, color: ConnectCx.muted))),
                    if (o.chat.unread > 0)
                      Container(
                        key: Key('orderUnread_${o.id}'),
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                        decoration: BoxDecoration(color: ConnectCx.badge, borderRadius: BorderRadius.circular(10)),
                        child: Text('${o.chat.unread} tin', style: const TextStyle(fontSize: 11, color: Colors.white)),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final d = _data;
    final sessions = _sessions;
    final children = <Widget>[];
    if (sessions.length > 1) {
      children.add(
        SizedBox(
          height: 44,
          child: ListView(
            key: const Key('ordersCompanies'),
            scrollDirection: Axis.horizontal,
            children: [
              for (final s in sessions)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    key: Key('ordersCompany_${s.tenantCode}'),
                    label: Text(s.tenantName),
                    selected: s.tenantCode == _tenant,
                    selectedColor: ConnectCx.tagBlueBg,
                    onSelected: (_) {
                      setState(() {
                        _tenant = s.tenantCode;
                        _data = null;
                        _filter = 'all';
                      });
                      unawaited(_load());
                    },
                  ),
                ),
            ],
          ),
        ),
      );
    }
    if (_searching) {
      children.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: TextField(
            key: const Key('ordersSearch'),
            controller: _q,
            autofocus: true,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: '🔍 Tìm mã đơn, nội dung, hợp đồng…',
              isDense: true,
              contentPadding: const EdgeInsets.all(10),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: ConnectCx.inputBorder)),
            ),
          ),
        ),
      );
    }
    if (_error != null) children.add(Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Text(_error!, key: const Key('ordersError'), style: const TextStyle(color: ConnectCx.danger))));
    if (d == null && _error == null) {
      children.add(const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('Đang tải…', style: TextStyle(color: ConnectCx.muted)))));
    } else if (d != null && !d.ok) {
      children.add(Padding(padding: const EdgeInsets.all(24), child: Text(_stateText[d.state] ?? '', key: const Key('ordersState'), textAlign: TextAlign.center, style: const TextStyle(color: ConnectCx.muted))));
    } else if (d != null) {
      final list = _visible(d);
      children.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(
            children: [
              _kpi('all', ConnectCx.kpiTotal, d.kpis.total, 'Tổng đơn'),
              const SizedBox(width: 5),
              _kpi('active', ConnectCx.kpiActive, d.kpis.inProgress, 'Đang thực hiện'),
              const SizedBox(width: 5),
              _kpi('late', ConnectCx.kpiLate, d.kpis.late, 'Trễ hạn'),
              const SizedBox(width: 5),
              _kpi('action', ConnectCx.kpiAction, d.kpis.needsAction, 'Cần bạn xử lý'),
            ],
          ),
        ),
      );
      children.addAll(list.map(_orderCard));
      if (list.isEmpty) {
        children.add(Padding(padding: const EdgeInsets.all(24), child: Center(child: Text(d.orders.isEmpty ? 'Chưa có đơn hàng nào.' : 'Không có đơn nào khớp.', style: const TextStyle(color: ConnectCx.muted)))));
      }
    }
    final body = RefreshIndicator(
      color: ConnectCx.accentStrong,
      onRefresh: _load,
      child: ListView(key: const Key('ordersList'), physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.fromLTRB(12, 8, 12, 12), children: children),
    );
    return Scaffold(
      backgroundColor: ConnectCx.surface,
      appBar: widget.showTopBar
          ? _CxTopBar(
              title: 'Đơn hàng của tôi',
              actions: [
                if (d?.ok ?? false)
                  IconButton(
                    key: const Key('ordersSearchToggle'),
                    tooltip: 'Tìm đơn',
                    icon: const Text('🔍', style: TextStyle(fontSize: 16)),
                    onPressed: () => setState(() {
                      _searching = !_searching;
                      if (!_searching) _q.clear();
                    }),
                  ),
              ],
            )
          : null,
      body: _loading && d == null ? const Center(child: CircularProgressIndicator(color: ConnectCx.accentStrong)) : body,
    );
  }
}

/// Mở chi tiết một đơn của khách (từ thẻ chat "Xem chi tiết · Theo dõi" `/<mã-dn>/don-hang/<id>`).
Future<void> openCustomerOrderDetail(BuildContext context, {required String tenantCode, required String orderId, ConnectCustomerCrmRepository? repository, ConnectOpenCustomerConversation? onOpenConversation}) {
  return Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => CustomerOrderDetailScreen(tenantCode: tenantCode, orderId: orderId, repository: repository ?? ConnectCrmServices.instance.customer(tenantCode), onOpenConversation: onOpenConversation),
    ),
  );
}

/// Chi tiết một đơn (mẫu màn 26–27): "‹ SO-1045 · Khuôn mẫu M-77 💬", hộp trễ hạn đỏ nhạt (lý do, phụ trách), 4 tab Tiến độ · Hợp đồng · Chứng từ ·
/// Thanh toán; thẻ "💬 Có thắc mắc về tiến độ đơn này? [Hỏi nhà máy]"; hợp đồng [Xem PDF] [Tải về] [Phụ lục (n)]; đợt thanh toán [Xác nhận]
/// [Yêu cầu chỉnh sửa] (cần quyền "Phê duyệt chứng từ").
class CustomerOrderDetailScreen extends StatefulWidget {
  const CustomerOrderDetailScreen({super.key, required this.tenantCode, required this.orderId, required this.repository, this.onOpenConversation});
  final String tenantCode;
  final String orderId;
  final ConnectCustomerCrmRepository repository;
  final ConnectOpenCustomerConversation? onOpenConversation;

  @override
  State<CustomerOrderDetailScreen> createState() => _CustomerOrderDetailScreenState();
}

class _CustomerOrderDetailScreenState extends State<CustomerOrderDetailScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 4, vsync: this)..addListener(() => setState(() {}));
  ConnectOrderDetail? _order;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final o = await widget.repository.order(widget.orderId);
      if (mounted) {
        setState(() {
          _order = o;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = connectCrmError(e, 'Không tải được đơn hàng.'));
    }
  }

  Future<void> _ask() async {
    try {
      final id = await widget.repository.orderChat(widget.orderId);
      if (!mounted) return;
      await (widget.onOpenConversation ?? _defaultOpenConversation)(context, widget.tenantCode, id);
    } catch (e) {
      if (mounted) setState(() => _error = connectCrmError(e, 'Không mở được chat của đơn.'));
    }
  }

  Future<void> _openDocument(String documentId) async {
    try {
      final r = await widget.repository.documentUrl(widget.orderId, documentId);
      if (r.url.isNotEmpty) await connectCrmOpenUrl(r.url);
    } catch (e) {
      if (mounted) setState(() => _error = connectCrmError(e, 'Không mở được chứng từ.'));
    }
  }

  Future<void> _ack(CrmPaymentTerm term, String actionId, String? note) async {
    await widget.repository.ackTerm(widget.orderId, term.id, actionId, note: note);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final o = _order;
    final title = o == null ? 'Đơn hàng' : '${o.summary.code} · ${_tabs.index == 1 ? 'Hợp đồng' : o.summary.title}';
    return Scaffold(
      backgroundColor: ConnectCx.surface,
      appBar: _CxTopBar(
        title: title,
        onBack: () => Navigator.of(context).maybePop(),
        actions: [IconButton(key: const Key('orderAskChat'), tooltip: 'Chat về đơn này', icon: const Text('💬', style: TextStyle(fontSize: 18)), onPressed: _ask)],
      ),
      body: o == null
          ? Center(child: Text(_error ?? 'Đang tải…', key: _error == null ? null : const Key('orderError'), style: TextStyle(color: _error == null ? ConnectCx.muted : ConnectCx.danger)))
          : DefaultTextStyle.merge(
              style: const TextStyle(fontSize: 13, color: ConnectCx.text, height: 1.4),
              child: ListView(
                key: const Key('orderDetail'),
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
                children: [
                  if (_error != null) Padding(padding: const EdgeInsets.only(bottom: 6), child: Text(_error!, key: const Key('orderError'), style: const TextStyle(color: ConnectCx.danger))),
                  ..._head(o),
                  TabBar(
                    key: const Key('orderTabs'),
                    controller: _tabs,
                    labelColor: ConnectCx.text,
                    unselectedLabelColor: ConnectCx.text,
                    indicatorColor: ConnectCx.accentStrong,
                    indicatorWeight: 3,
                    labelPadding: EdgeInsets.zero,
                    labelStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                    unselectedLabelStyle: const TextStyle(fontSize: 12.5),
                    dividerColor: ConnectCx.border,
                    tabs: const [Tab(text: 'Tiến độ'), Tab(text: 'Hợp đồng'), Tab(text: 'Chứng từ'), Tab(text: 'Thanh toán')],
                  ),
                  const SizedBox(height: 6),
                  ...switch (_tabs.index) {
                    0 => _timeline(o),
                    1 => _contract(o),
                    2 => _documents(o, o.documents),
                    _ => _payment(o),
                  },
                ],
              ),
            ),
    );
  }

  List<Widget> _head(ConnectOrderDetail o) {
    final s = o.summary;
    final delay = s.delay;
    if (delay != null && delay.lateDays > 0) {
      final sub = [if ((delay.reason ?? '').isNotEmpty) 'Lý do: ${delay.reason}.', if ((s.ownerName ?? '').isNotEmpty) 'Phụ trách: ${s.ownerName}'].join(' ');
      return [
        Container(
          key: const Key('orderDelay'),
          margin: const EdgeInsets.only(bottom: 6),
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(color: ConnectCx.tagRedBg, borderRadius: BorderRadius.circular(8)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(text: '⚠ Trễ ${delay.lateDays} ngày so với kế hoạch'),
                    if ((delay.revisedDate ?? '').isNotEmpty) ...[
                      const TextSpan(text: ' · giao mới dự kiến '),
                      TextSpan(text: formatDayMonth(delay.revisedDate), style: const TextStyle(fontWeight: FontWeight.w700)),
                    ],
                  ],
                ),
              ),
              if (sub.isNotEmpty) Text(sub, style: const TextStyle(fontSize: 12, color: ConnectCx.muted)),
            ],
          ),
        ),
      ];
    }
    if ((s.ownerName ?? '').isNotEmpty) return [Padding(padding: const EdgeInsets.only(bottom: 6), child: Text('Phụ trách: ${s.ownerName}', style: const TextStyle(fontSize: 12, color: ConnectCx.muted)))];
    return const [];
  }

  static String _stepIcon(String state) => switch (state) {
    'done' => '✅',
    'current' => '🔵',
    'cancelled' => '✖',
    _ => '○',
  };

  List<Widget> _timeline(ConnectOrderDetail o) {
    final s = o.summary;
    return [
      for (final step in o.timeline)
        Padding(
          key: Key('orderStep_${step.key}'),
          padding: const EdgeInsets.only(top: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(text: '${_stepIcon(step.state)} '),
                    TextSpan(text: step.label, style: const TextStyle(fontWeight: FontWeight.w700)),
                    if ((step.date ?? '').isNotEmpty) ...[
                      TextSpan(text: ' · ${step.planned ? 'dự kiến ' : ''}'),
                      TextSpan(text: formatDayMonth(step.date), style: TextStyle(fontWeight: step.planned && step.key.startsWith('delivery') ? FontWeight.w700 : FontWeight.w400)),
                    ],
                    if (step.key == 'contract' && (step.note ?? '').isNotEmpty && step.state == 'done') TextSpan(text: ' (${step.note})'),
                    if (step.progressPercent != null) TextSpan(text: ' · ${step.progressPercent}%'),
                  ],
                ),
                style: TextStyle(color: step.state == 'cancelled' ? ConnectCx.muted : ConnectCx.text, decoration: step.state == 'cancelled' ? TextDecoration.lineThrough : null),
              ),
              if (step.progressPercent != null) ConnectCxBar(percent: step.progressPercent!, tone: s.tone),
              if (step.substeps.isNotEmpty && step.state == 'current')
                Padding(
                  padding: const EdgeInsets.only(left: 20),
                  child: Text([...step.substeps.map((x) => '✔ ${x.label}'), '◉ ${s.stageLabel}'].join(' · '), style: const TextStyle(fontSize: 12, color: ConnectCx.muted)),
                ),
              if ((step.note ?? '').isNotEmpty && !(step.key == 'contract' && step.state == 'done'))
                Padding(padding: const EdgeInsets.only(left: 20), child: Text(step.note!, style: const TextStyle(fontSize: 12, color: ConnectCx.muted))),
            ],
          ),
        ),
      _blueCard(
        children: [
          const Text('💬 Có thắc mắc về tiến độ đơn này?'),
          _textAction('[Hỏi nhà máy]', key: const Key('orderAskFactory'), onTap: _ask),
        ],
      ),
    ];
  }

  Widget _blueCard({required List<Widget> children, bool signed = false}) => Container(
    margin: const EdgeInsets.fromLTRB(0, 8, 0, 6),
    padding: const EdgeInsets.all(8),
    decoration: BoxDecoration(
      color: signed ? ConnectCx.successCardBg : ConnectCx.cardBg,
      border: Border.all(color: signed ? ConnectCx.successCardBorder : ConnectCx.cardBorder),
      borderRadius: BorderRadius.circular(10),
    ),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children),
  );

  Widget _textAction(String label, {Key? key, VoidCallback? onTap}) => InkWell(
    key: key,
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
      child: Text(label, style: TextStyle(fontWeight: FontWeight.w700, color: onTap == null ? ConnectCx.muted : ConnectCx.link)),
    ),
  );

  List<Widget> _documents(ConnectOrderDetail o, List<CrmDocument> docs) {
    if (docs.isEmpty) return [Text('Chưa có chứng từ nào doanh nghiệp chia sẻ cho đơn ${o.summary.code}.', style: const TextStyle(fontSize: 12, color: ConnectCx.muted))];
    return [
      for (final d in docs)
        InkWell(
          key: Key('orderDoc_${d.id}'),
          onTap: () => _openDocument(d.id),
          child: Container(
            constraints: const BoxConstraints(minHeight: 44),
            padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
            decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: ConnectCx.border))),
            child: Row(
              children: [
                Text(d.icon),
                const SizedBox(width: 10),
                Expanded(
                  child: Text.rich(TextSpan(children: [TextSpan(text: d.name), if ((d.typeName ?? '').isNotEmpty) TextSpan(text: ' · ${d.typeName}', style: const TextStyle(color: ConnectCx.muted))]), style: const TextStyle(fontSize: 12.5)),
                ),
                Text(formatDayMonth(d.updatedAt), style: const TextStyle(fontSize: 12, color: ConnectCx.muted)),
              ],
            ),
          ),
        ),
    ];
  }

  List<Widget> _payment(ConnectOrderDetail o) {
    final acks = {for (final a in o.acks) a.termId: a};
    return [
      const Padding(padding: EdgeInsets.only(top: 12), child: Text('Thanh toán', style: TextStyle(fontWeight: FontWeight.w700))),
      for (final t in o.payment.terms) _TermRow(key: Key('orderTerm_${t.id}'), term: t, ack: acks[t.id], canApprove: o.canApprove, onAck: (action, note) => _ack(t, action, note)),
      ConnectCxBar(percent: o.payment.paidPercent, tone: 'success'),
      Text('Đã thanh toán ${o.payment.paidPercent}% · Còn phải trả ${formatVnd(o.payment.outstanding)}', style: const TextStyle(fontSize: 12, color: ConnectCx.muted)),
      if (o.payment.terms.isNotEmpty && !o.canApprove)
        const Text('Xác nhận đợt thanh toán cần quyền "Phê duyệt chứng từ".', key: Key('orderNeedApprove'), style: TextStyle(fontSize: 12, color: ConnectCx.muted)),
    ];
  }

  List<Widget> _contract(ConnectOrderDetail o) {
    final c = o.contract;
    if (c == null) return [Text('Đơn ${o.summary.code} chưa có hợp đồng.', style: const TextStyle(fontSize: 12, color: ConnectCx.muted))];
    final doc = c.documentId;
    return [
      _blueCard(
        signed: c.signed,
        children: [
          Text.rich(
            TextSpan(
              children: [
                TextSpan(text: '📄 ${c.code}', style: const TextStyle(fontWeight: FontWeight.w700)),
                TextSpan(text: c.signed ? ' ✔ Đã ký${(c.signedDate ?? '').isEmpty ? '' : ' ${formatDayMonth(c.signedDate)}'}' : ' ⏳ Chờ ký'),
              ],
            ),
          ),
          Text.rich(TextSpan(children: [const TextSpan(text: 'Giá trị: '), TextSpan(text: formatVnd(c.value), style: const TextStyle(fontWeight: FontWeight.w700)), const TextSpan(text: ' (đã gồm VAT)')])),
          Text('Hiệu lực: ${formatDate(c.validFrom)}${(c.validTo ?? '').isEmpty ? '' : ' → ${formatDate(c.validTo)}'}'),
          Wrap(
            spacing: 6,
            children: [
              _textAction('[Xem PDF]', key: const Key('contractView'), onTap: doc == null ? null : () => _openDocument(doc)),
              _textAction('[Tải về]', key: const Key('contractDownload'), onTap: doc == null ? null : () => _openDocument(doc)),
              _textAction('[Phụ lục (${c.appendixCount})]'),
            ],
          ),
        ],
      ),
      const Text('Điều khoản chính', style: TextStyle(fontWeight: FontWeight.w700)),
      Text(c.mainTerms.isNotEmpty ? c.mainTerms.join(' · ') : c.title, style: const TextStyle(fontSize: 12, color: ConnectCx.muted)),
      ..._payment(o),
      const Padding(padding: EdgeInsets.only(top: 12), child: Text('Chứng từ liên quan', style: TextStyle(fontWeight: FontWeight.w700))),
      ..._documents(o, o.documents.where((d) => d.id != c.documentId).toList()),
    ];
  }
}

/// Một đợt thanh toán ("hoá đơn"): ✅/○ tên · số tiền · hạn; đã chốt thì "✔ Đã xác nhận · người · ngày"; đang chờ và có quyền thì
/// [Xác nhận] [Yêu cầu chỉnh sửa] (hỏi ghi chú). Chỉ ghi ở Connect, KHÔNG đổi sổ kế toán ở CRM.
class _TermRow extends StatefulWidget {
  const _TermRow({super.key, required this.term, required this.ack, required this.canApprove, required this.onAck});
  final CrmPaymentTerm term;
  final ConnectPaymentTermAck? ack;
  final bool canApprove;
  final Future<void> Function(String actionId, String? note) onAck;

  @override
  State<_TermRow> createState() => _TermRowState();
}

class _TermRowState extends State<_TermRow> {
  bool _busy = false;
  String? _error;

  Future<void> _run(String actionId) async {
    String? note;
    if (actionId == 'request_change') {
      note = await showConnectNoteDialog(context, title: 'Yêu cầu chỉnh sửa');
      if (note == null || !mounted) return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.onAck(actionId, note);
    } catch (e) {
      if (mounted) setState(() => _error = connectCrmError(e, 'Không gửi được.'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.term;
    final ack = widget.ack;
    final showButtons = t.open && ack == null && widget.canApprove;
    Widget action(String id, String label) => InkWell(
      key: Key('termAction_$id'),
      onTap: _busy ? null : () => _run(id),
      child: Padding(padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2), child: Text('[$label]', style: TextStyle(fontWeight: FontWeight.w700, color: _busy ? ConnectCx.muted : ConnectCx.link))),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
          decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: ConnectCx.border))),
          child: Row(
            children: [
              Expanded(child: Text('${t.paid ? '✅' : '○'} ${t.displayName} · ${formatVnd(t.amount)}')),
              Text((t.dueDate ?? '').isNotEmpty ? formatDayMonth(t.dueDate) : t.conditionLabel.toLowerCase(), style: const TextStyle(fontSize: 12, color: ConnectCx.muted)),
            ],
          ),
        ),
        if (ack != null)
          Text(
            '${ack.state == 'confirmed' ? '✔ Đã xác nhận' : '✎ Đã yêu cầu chỉnh sửa'} · ${ack.byName} · ${formatDayMonth(ack.at)}${(ack.note ?? '').isEmpty ? '' : ' · “${ack.note}”'}',
            key: const Key('termAck'),
            style: const TextStyle(fontSize: 12, color: ConnectCx.muted),
          ),
        if (showButtons) Wrap(spacing: 6, children: [action('confirm', 'Xác nhận'), action('request_change', 'Yêu cầu chỉnh sửa')]),
        if (_error != null) Text(_error!, style: const TextStyle(color: ConnectCx.danger, fontSize: 12)),
      ],
    );
  }
}
