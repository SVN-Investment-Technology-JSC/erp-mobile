import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../data/connect_work_api.dart';
import '../../domain/connect_work.dart';
import 'connect_work_flow.dart' show connectWorkError;
import 'connect_work_style.dart';

/// Hub "Liên kết từ chat" của NHÂN VIÊN (mẫu màn 18, web `WorkHub`): chip Tất cả / Task n / Project n / Contract n / Invoice n / Maint. n / Support n,
/// mỗi dòng biểu tượng, mã + tên, "trạng thái · người phụ trách", "!" khi khẩn cấp/quá hạn. Bấm dòng → [onOpen] (mở đúng tin gốc trong khung chat).
/// Máy chủ lọc theo phạm vi hội thoại và quyền đọc phân hệ gốc.
class ConnectWorkHubScreen extends StatefulWidget {
  const ConnectWorkHubScreen({super.key, required this.onOpen, this.repository});

  final Future<void> Function(ConnectWorkLinkView link) onOpen;
  final ConnectWorkRepository? repository;

  @override
  State<ConnectWorkHubScreen> createState() => _ConnectWorkHubScreenState();
}

class _ConnectWorkHubScreenState extends State<ConnectWorkHubScreen> {
  ConnectWorkRepository get _repo => widget.repository ?? ConnectWork.repository;
  ConnectWorkCapabilities? _caps;
  bool _capsLoaded = false;
  ConnectWorkKind? _kind;
  final _q = TextEditingController();
  ConnectWorkLinkPage? _page;
  List<ConnectWorkLinkView> _more = const [];
  String? _error;
  bool _loadingMore = false;
  Timer? _debounce;
  int _seq = 0;

  @override
  void initState() {
    super.initState();
    ConnectWork.linksVersion.addListener(_load);
    ConnectWork.capabilities().then((caps) {
      if (!mounted) return;
      setState(() {
        _caps = caps;
        _capsLoaded = true;
      });
      if (caps != null) _load();
    });
  }

  @override
  void dispose() {
    ConnectWork.linksVersion.removeListener(_load);
    _debounce?.cancel();
    _q.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final seq = ++_seq;
    try {
      final page = await _repo.links(kind: _kind, q: _q.text);
      if (!mounted || seq != _seq) return;
      setState(() {
        _page = page;
        _more = const [];
        _error = null;
      });
    } catch (e) {
      if (mounted && seq == _seq) setState(() => _error = connectWorkError(e, 'connect.work.hub_load_failed'));
    }
  }

  Future<void> _loadMore() async {
    final page = _page;
    if (page?.nextBefore == null || _loadingMore) return;
    setState(() => _loadingMore = true);
    try {
      final next = await _repo.links(kind: _kind, q: _q.text, before: page!.nextBefore);
      if (!mounted) return;
      setState(() {
        _more = [..._more, ...next.items];
        _page = ConnectWorkLinkPage(items: page.items, counts: page.counts, total: page.total, nextBefore: next.nextBefore);
      });
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  void _setKind(ConnectWorkKind? k) {
    setState(() => _kind = k);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: const Key('workHub'),
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0.5,
        leading: IconButton(icon: const Icon(LucideIcons.chevronLeft, color: ConnectWorkStyle.ink), onPressed: () => Navigator.maybePop(context)),
        titleSpacing: 0,
        title: Text('connect.work.hub_title'.tr(), style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700, color: ConnectWorkStyle.ink)),
      ),
      body: SafeArea(child: _body()),
    );
  }

  Widget _body() {
    if (!_capsLoaded) return const Center(child: CircularProgressIndicator());
    final caps = _caps;
    if (caps == null) {
      return Center(child: Padding(padding: const EdgeInsets.all(24), child: Text('connect.work.hub_not_allowed'.tr(), textAlign: TextAlign.center, style: const TextStyle(color: ConnectWorkStyle.muted))));
    }
    final readable = [for (final k in ConnectWorkKind.values) if (caps.readableKinds.contains(k)) k];
    final page = _page;
    final rows = sortHubRows([...?page?.items, ..._more]);
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
            child: TextField(
              key: const Key('workHubSearch'),
              controller: _q,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                isDense: true,
                hintText: 'connect.work.hub_search'.tr(),
                prefixIcon: const Icon(LucideIcons.search, size: 18),
                contentPadding: const EdgeInsets.symmetric(vertical: 10),
                filled: true,
                fillColor: WebPalette.neutral100,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(20), borderSide: BorderSide.none),
              ),
              onChanged: (_) {
                _debounce?.cancel();
                _debounce = Timer(const Duration(milliseconds: 250), _load);
              },
              onSubmitted: (_) => _load(),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
            child: Wrap(spacing: 6, runSpacing: 6, children: [
              _tag(const Key('workHubAll'), 'connect.work.hub_all'.tr(), selected: _kind == null, all: true, onTap: () => _setKind(null)),
              for (final k in readable)
                _tag(Key('workHubKind-${k.name}'), '${workKindInfo(k).chip} ${page?.counts[k] ?? 0}', selected: _kind == k, kind: k, onTap: () => _setKind(_kind == k ? null : k)),
            ]),
          ),
          if (_error != null) Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: Text(_error!, key: const Key('workHubError'), style: const TextStyle(color: WebPalette.danger500, fontSize: 13))),
          if (page == null && _error == null) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
          if (page != null && rows.isEmpty)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Text((_q.text.trim().isNotEmpty ? 'connect.work.hub_not_found' : 'connect.work.hub_empty').tr(), key: const Key('workHubEmpty'), textAlign: TextAlign.center, style: const TextStyle(color: ConnectWorkStyle.muted)),
            ),
          for (final link in rows) _row(link),
          if (page?.nextBefore != null)
            Padding(
              padding: const EdgeInsets.all(8),
              child: OutlinedButton(key: const Key('workHubMore'), onPressed: _loadingMore ? null : _loadMore, child: Text('connect.work.hub_more'.tr())),
            ),
          Padding(padding: const EdgeInsets.fromLTRB(12, 8, 12, 0), child: Text('connect.work.hub_note'.tr(), style: const TextStyle(fontSize: 12, color: ConnectWorkStyle.muted))),
        ],
      ),
    );
  }

  /// Chip lọc như mẫu: xanh lá nhạt, "Tất cả" xanh dương, Maint. vàng; đang chọn có viền xanh.
  Widget _tag(Key key, String text, {required bool selected, required VoidCallback onTap, bool all = false, ConnectWorkKind? kind}) {
    final maint = kind == ConnectWorkKind.maintenance;
    final bg = all || selected ? WebPalette.info100Xdbeafe : (maint ? WebPalette.primary100Xfef3c7 : WebPalette.success50Xdcfce7);
    final fg = all || selected ? WebPalette.info700X1e40af : (maint ? WebPalette.warning800X92400e : WebPalette.success700X166534);
    return Semantics(
      selected: selected,
      button: true,
      child: InkWell(
        key: key,
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: Container(
          constraints: const BoxConstraints(minHeight: 36),
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(6), border: Border.all(color: selected ? WebPalette.info300X93c5fd : Colors.transparent, width: 1.5)),
          child: Text(text, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: fg)),
        ),
      ),
    );
  }

  Widget _row(ConnectWorkLinkView link) {
    final sub = workLinkSubtitle(link);
    final attention = workLinkNeedsAttention(link);
    return InkWell(
      key: Key('workHubRow-${link.id}'),
      onTap: () => widget.onOpen(link),
      child: Container(
        constraints: const BoxConstraints(minHeight: 56),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: WebPalette.neutral100Xeef0f3))),
        child: Row(children: [
          SizedBox(width: 26, child: Text(link.icon, textAlign: TextAlign.center, style: const TextStyle(fontSize: 17))),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${link.code != null ? '${link.code} ' : ''}${link.title}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: ConnectWorkStyle.ink)),
              if (sub.isNotEmpty || (link.customerName ?? '').isNotEmpty)
                Text(sub.isNotEmpty ? sub : link.customerName!, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, color: ConnectWorkStyle.muted)),
            ]),
          ),
          if (attention)
            Semantics(
              label: link.overdue ? 'connect.work.overdue'.tr() : 'connect.work.urgent'.tr(),
              child: Container(
                key: Key('workHubBang-${link.id}'),
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                decoration: BoxDecoration(color: ConnectWorkStyle.danger, borderRadius: BorderRadius.circular(10)),
                child: const Text('!', style: TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w700)),
              ),
            ),
        ]),
      ),
    );
  }
}
