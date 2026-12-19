import 'package:flutter/material.dart';
import '../../../../core/i18n/app_i18n.dart';
import '../../data/crm_api_client.dart';
import '../../domain/common/crm_json.dart';
import '../common/crm_format.dart';
import '../common/crm_page_guard.dart';
import '../common/crm_state_views.dart';
import '../common/crm_ui.dart';
import '../crm_nav.dart';
import '../utils/crm_scope.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Cấu hình bán hàng (web `settings/crm-settings.tsx`) — bản xem trên điện thoại: bảng giá (kèm dòng giá), chính sách chiết
/// khấu, luồng bán hàng và giai đoạn, tổ chức bán hàng, loại tài liệu. Chỉnh sửa cấu hình làm trên web; máy chủ chỉ cho người có
/// `crm.manage` đọc các mục này.
class CrmSettingsScreen extends StatefulWidget {
  const CrmSettingsScreen({super.key});

  static const bool ready = true;

  @override
  State<CrmSettingsScreen> createState() => _CrmSettingsScreenState();
}

const _tabs = ['price_lists', 'discounts', 'pipelines', 'organizations', 'document_types'];

class _CrmSettingsScreenState extends State<CrmSettingsScreen> with SingleTickerProviderStateMixin {
  late final TabController _tab = TabController(length: _tabs.length, vsync: this);

  @override
  void dispose() {
    _tab.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: CrmColors.bg,
      appBar: crmAppBar(
        context,
        CrmView.settings.label,
        bottom: TabBar(
          controller: _tab,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          labelColor: CrmColors.primary,
          unselectedLabelColor: CrmColors.muted,
          indicatorColor: CrmColors.primary,
          labelStyle: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
          tabs: [for (final t in _tabs) Tab(text: 'crm.settings.tab.$t'.tr())],
        ),
      ),
      body: CrmPageGuard(
        view: CrmView.settings,
        builder: (context, _) => Column(children: [
          Container(
            width: double.infinity,
            color: CrmColors.primarySoft,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Text('crm.settings.read_only'.tr(), style: const TextStyle(fontSize: 12.5, color: CrmColors.link)),
          ),
          Expanded(
            child: TabBarView(controller: _tab, children: const [
              _PriceListsTab(),
              _DiscountsTab(),
              _PipelinesTab(),
              _OrganizationsTab(),
              _DocumentTypesTab(),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// Khung chung: tải một lần, kéo để làm mới, lỗi có "Thử lại".
class _ListTab extends StatefulWidget {
  final Future<List<Map<String, dynamic>>> Function() load;
  final Widget Function(BuildContext context, Map<String, dynamic> item) card;
  final String emptyKey;
  const _ListTab({required this.load, required this.card, required this.emptyKey});

  @override
  State<_ListTab> createState() => _ListTabState();
}

class _ListTabState extends State<_ListTab> with AutomaticKeepAliveClientMixin {
  List<Map<String, dynamic>>? _items;
  String? _error;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final items = await widget.load();
      if (mounted) setState(() => _items = items);
    } catch (e) {
      CrmScope.instance.onError(e);
      if (mounted) setState(() => _error = crmErrorMessage(e, 'crm.settings.load_failed'));
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final items = _items;
    if (_error != null) return CrmStateView(error: _error, onRetry: _load);
    if (items == null) return const CrmStateView(loading: true);
    if (items.isEmpty) return CrmStateView(emptyText: widget.emptyKey.tr());
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(14),
        itemCount: items.length,
        separatorBuilder: (_, _) => const SizedBox(height: 8),
        itemBuilder: (context, i) => widget.card(context, items[i]),
      ),
    );
  }
}

String _s(Object? v) => v?.toString() ?? '';

Widget _card({required String title, String? subtitle, List<String> lines = const [], List<(String, Color)> badges = const [], VoidCallback? onTap}) {
  return Material(
    color: CrmColors.card,
    borderRadius: BorderRadius.circular(12),
    child: InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: CrmColors.border)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5, color: CrmColors.text)),
              if (subtitle != null && subtitle.isNotEmpty) Text(subtitle, style: const TextStyle(fontSize: 12.5, color: CrmColors.muted)),
              for (final l in lines) Padding(padding: const EdgeInsets.only(top: 2), child: Text(l, style: const TextStyle(fontSize: 12.5, color: CrmColors.body))),
              if (badges.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Wrap(spacing: 6, runSpacing: 4, children: [
                    for (final b in badges)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(color: b.$2.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(20)),
                        child: Text(b.$1, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: b.$2)),
                      ),
                  ]),
                ),
            ]),
          ),
          if (onTap != null) const Icon(LucideIcons.chevronRight, color: CrmColors.faint),
        ]),
      ),
    ),
  );
}

String _validity(Map<String, dynamic> m) {
  final from = formatCrmDay(_s(m['validFrom']));
  final to = _s(m['validTo']);
  return to.isEmpty ? 'crm.settings.valid_from'.tr(args: {'from': from}) : 'crm.settings.valid_range'.tr(args: {'from': from, 'to': formatCrmDay(to)});
}

(String, Color) _status(Object? status) {
  final s = _s(status);
  return switch (s) {
    'ACTIVE' => ('crm.settings.status.active'.tr(), CrmColors.success),
    'INACTIVE' => ('crm.settings.status.inactive'.tr(), CrmColors.muted),
    'DRAFT' => ('crm.settings.status.draft'.tr(), CrmColors.warning),
    _ => (s, CrmColors.muted),
  };
}

// ---------------------------------------------------------------- Bảng giá

class _PriceListsTab extends StatelessWidget {
  const _PriceListsTab();

  @override
  Widget build(BuildContext context) => _ListTab(
        emptyKey: 'crm.settings.price_lists_empty',
        load: () async => CrmJson.maps(await CrmApiClient.instance.get('/price-lists')),
        card: (context, m) => _card(
          title: '${_s(m['code'])} · ${_s(m['name'])}',
          subtitle: _validity(m),
          lines: [
            'crm.settings.price_lists_meta'.tr(args: {'type': 'crm.settings.list_type.${_s(m['listType'])}'.tr(), 'items': _s(m['itemCount']), 'used': _s(m['usageCount'])}),
            if (m['ratioPercent'] is num) 'crm.settings.ratio'.tr(args: {'ratio': (m['ratioPercent'] as num).toString()}),
          ],
          badges: [_status(m['status'])],
          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => _PriceListDetailScreen(id: _s(m['id']), title: _s(m['name'])))),
        ),
      );
}

class _PriceListDetailScreen extends StatefulWidget {
  final String id;
  final String title;
  const _PriceListDetailScreen({required this.id, required this.title});

  @override
  State<_PriceListDetailScreen> createState() => _PriceListDetailScreenState();
}

class _PriceListDetailScreenState extends State<_PriceListDetailScreen> {
  List<Map<String, dynamic>>? _items;
  String? _error;
  String _q = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final j = CrmJson.map(await CrmApiClient.instance.get('/price-lists/${CrmApiClient.seg(widget.id)}'));
      if (mounted) setState(() => _items = CrmJson.maps(j['items']));
    } catch (e) {
      CrmScope.instance.onError(e);
      if (mounted) setState(() => _error = crmErrorMessage(e, 'crm.settings.load_failed'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final all = _items;
    final needle = _q.trim().toLowerCase();
    final rows = all == null ? const <Map<String, dynamic>>[] : all.where((m) => needle.isEmpty || '${_s(m['materialCode'])} ${_s(m['materialName'])}'.toLowerCase().contains(needle)).toList();
    return Scaffold(
      backgroundColor: CrmColors.bg,
      appBar: crmAppBar(context, widget.title, subtitle: 'crm.settings.price_items'.tr(args: {'n': all?.length ?? 0})),
      body: _error != null
          ? CrmStateView(error: _error, onRetry: _load)
          : all == null
              ? const CrmStateView(loading: true)
              : Column(children: [
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: TextField(
                      decoration: InputDecoration(hintText: 'crm.settings.search_items'.tr(), prefixIcon: const Icon(LucideIcons.search, size: 20), isDense: true, filled: true, fillColor: Colors.white, border: OutlineInputBorder(borderRadius: BorderRadius.circular(10))),
                      onChanged: (v) => setState(() => _q = v),
                    ),
                  ),
                  Expanded(
                    child: rows.isEmpty
                        ? CrmStateView(emptyText: 'crm.settings.no_items'.tr())
                        : ListView.separated(
                            padding: const EdgeInsets.fromLTRB(12, 0, 12, 20),
                            itemCount: rows.length,
                            separatorBuilder: (_, _) => const SizedBox(height: 6),
                            itemBuilder: (_, i) {
                              final m = rows[i];
                              final price = m['price'] is num ? formatCrmMoney(m['price'] as num) : 'crm.settings.no_price'.tr();
                              return _card(
                                title: '${_s(m['materialCode'])} · ${_s(m['materialName'])}',
                                subtitle: _s(m['unit']),
                                lines: ['$price · VAT ${formatCrmRate(m['vatRate'] as num?)}'],
                              );
                            },
                          ),
                  ),
                ]),
    );
  }
}

// ---------------------------------------------------------------- Chính sách chiết khấu

class _DiscountsTab extends StatelessWidget {
  const _DiscountsTab();

  @override
  Widget build(BuildContext context) => _ListTab(
        emptyKey: 'crm.settings.discounts_empty',
        load: () async => CrmJson.maps(await CrmApiClient.instance.get('/discount-policies')),
        card: (context, m) {
          final rules = m['rules'] is List ? (m['rules'] as List).length : 0;
          return _card(
            title: '${_s(m['code'])} · ${_s(m['name'])}',
            subtitle: _validity(m),
            lines: [
              m['percent'] is num ? 'crm.settings.discount_percent'.tr(args: {'percent': formatCrmPercent(m['percent'] as num)}) : 'crm.settings.discount_tiers'.tr(args: {'n': rules}),
              'crm.settings.discount_meta'.tr(args: {'priority': _s(m['priority']), 'stacking': 'crm.settings.stacking.${_s(m['stacking'])}'.tr(), 'scope': (m['appliesToAllCustomers'] == true ? 'crm.settings.all_customers' : 'crm.settings.some_customers').tr()}),
            ],
            badges: [_status(m['status']), if (m['exclusive'] == true) ('crm.settings.exclusive'.tr(), CrmColors.warning)],
          );
        },
      );
}

// ---------------------------------------------------------------- Luồng bán hàng

class _PipelinesTab extends StatelessWidget {
  const _PipelinesTab();

  @override
  Widget build(BuildContext context) => _ListTab(
        emptyKey: 'crm.settings.pipelines_empty',
        load: () async => CrmJson.maps(await CrmApiClient.instance.get('/pipelines')),
        card: (context, m) {
          final stages = CrmJson.maps(m['stages']);
          return _card(
            title: _s(m['name']),
            subtitle: 'crm.settings.pipeline_meta'.tr(args: {'stages': stages.length, 'opps': _s(m['opportunityCount'])}),
            lines: [for (final st in stages) '${_s(st['name'])}${st['defaultProbability'] is num ? ' · ${st['defaultProbability']}%' : ''}${st['opportunityCount'] is num && (st['opportunityCount'] as num) > 0 ? ' · ${st['opportunityCount']}' : ''}'],
            badges: [if (m['isDefault'] == true) ('crm.settings.default'.tr(), CrmColors.primary)],
          );
        },
      );
}

// ---------------------------------------------------------------- Tổ chức bán hàng

class _OrganizationsTab extends StatelessWidget {
  const _OrganizationsTab();

  @override
  Widget build(BuildContext context) => _ListTab(
        emptyKey: 'crm.settings.orgs_empty',
        load: () async => CrmJson.maps(await CrmApiClient.instance.get('/sales-organizations', query: {'includeInactive': 'true'})),
        card: (context, m) => _card(
          title: _s(m['name']),
          subtitle: _s(m['code']),
          lines: [for (final k in ['taxCode', 'address', 'phone', 'email']) if (_s(m[k]).isNotEmpty) _s(m[k])],
          badges: [
            if (m['isDefault'] == true) ('crm.settings.default'.tr(), CrmColors.primary),
            if (m['active'] == false) ('crm.settings.status.inactive'.tr(), CrmColors.muted),
          ],
        ),
      );
}

// ---------------------------------------------------------------- Loại tài liệu

class _DocumentTypesTab extends StatelessWidget {
  const _DocumentTypesTab();

  @override
  Widget build(BuildContext context) => _ListTab(
        emptyKey: 'crm.settings.doc_types_empty',
        load: () async => CrmJson.maps(await CrmApiClient.instance.get('/document-types', query: {'includeInactive': 'true'})),
        card: (context, m) => _card(
          title: _s(m['name']),
          subtitle: _s(m['code']),
          lines: [if (_s(m['description']).isNotEmpty) _s(m['description'])],
          badges: [if (m['active'] == false) ('crm.settings.status.inactive'.tr(), CrmColors.muted)],
        ),
      );
}
