import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/lifecycle/polling_controller.dart';
import '../../../../core/i18n/app_i18n.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../chat/presentation/screens/chat_thread_screen.dart';
import '../../data/connect_chat_mapper.dart';
import '../../data/connect_inbox_access.dart';
import '../../data/connect_services.dart';
import '../../domain/connect_models.dart';
import '../../domain/connect_repositories.dart';
import '../chat/connect_chat_thread_backend.dart';
import '../connect_style.dart';
import '../shell/customer_conversations_tab.dart';
import 'connect_customers_screen.dart';
import 'connect_inbox_detail_sheet.dart';
import 'connect_staff_widgets.dart';
import 'connect_invite_sheet.dart';
import 'connect_settings_screen.dart';

String connectStatusLabel(ConnectInboxStatus s) => switch (s) {
  ConnectInboxStatus.open => 'connect.inbox.status.open'.tr(),
  ConnectInboxStatus.pending => 'connect.inbox.status.pending'.tr(),
  ConnectInboxStatus.resolved => 'connect.inbox.status.resolved'.tr(),
};

Color connectStatusColor(ConnectInboxStatus s) => switch (s) {
  ConnectInboxStatus.open => const Color(0xFF2563EB),
  ConnectInboxStatus.pending => const Color(0xFFD97706),
  ConnectInboxStatus.resolved => const Color(0xFF16A34A),
};

/// Điểm vào của khu Khách hàng (đồng bộ web `/customers?view=`): hộp thư (mặc định), danh bạ khách, mời khách, cài đặt.
enum ConnectStaffView { inbox, customers, invite, settings }

/// Nội dung tab "Khách hàng" (Customer Inbox) trong màn Tin nhắn của NHÂN VIÊN: danh sách hội thoại khách, lọc theo trạng thái /
/// của tôi / nhãn / tìm tên, mở chat qua cùng `ConnectChatThreadBackend`, thông tin khách + phân công + trạng thái + nhãn + ghi chú nội bộ.
class ConnectInboxView extends StatefulWidget {
  const ConnectInboxView({super.key, this.initialConversationId, this.initialView = ConnectStaffView.inbox, this.inbox, this.chat, this.pollInterval = const Duration(seconds: 45)});

  final String? initialConversationId;

  /// Mở sẵn danh bạ / mời khách / cài đặt (mục Khách hàng ở màn hình chính, tìm nhanh).
  final ConnectStaffView initialView;

  /// Thay được khi test; mặc định lấy từ [ConnectServices].
  final ConnectInboxRepository? inbox;
  final ConnectChatRepository? chat;
  final Duration pollInterval;

  @override
  State<ConnectInboxView> createState() => _ConnectInboxViewState();
}

class _ConnectInboxViewState extends State<ConnectInboxView> {
  late final ConnectInboxRepository _inbox;
  late final ConnectChatRepository _chat;
  List<ConnectInboxItem> _items = const [];
  List<String> _labels = const [];
  ConnectInboxFilter _filter = const ConnectInboxFilter();
  bool _loading = true;
  bool _failed = false;
  StreamSubscription<ConnectEvent>? _sub;
  PollingController? _poll;
  Timer? _debounce;
  final _searchCtl = TextEditingController();
  bool _openedInitial = false;

  @override
  void initState() {
    super.initState();
    final services = ConnectServices.instance..ensureReady();
    _inbox = widget.inbox ?? services.inbox;
    _chat = widget.chat ?? services.staffChat;
    _sub = _chat.events().listen((_) {
      _debounce?.cancel();
      _debounce = Timer(const Duration(milliseconds: 250), () => _load(silent: true));
    });
    _poll = PollingController(name: 'connect_inbox', interval: widget.pollInterval, onTick: () => _load(silent: true))..start();
    unawaited(_load());
    unawaited(_loadLabels());
    _loadConfigure();
    if (widget.initialView != ConnectStaffView.inbox) WidgetsBinding.instance.addPostFrameCallback((_) => _openInitialView());
  }

  bool _canConfigure = false;

  Future<void> _loadConfigure() async {
    final auth = context.read<AuthProvider>();
    final ok = await ConnectInboxAccess.resolveConfigure(auth, directory: ConnectServices.instance.directory);
    if (mounted && ok != _canConfigure) setState(() => _canConfigure = ok);
  }

  /// Điểm vào `?view=`: chỉ mở khi đủ quyền tương ứng (không thì ở lại hộp thư).
  void _openInitialView() {
    if (!mounted) return;
    final auth = context.read<AuthProvider>();
    final tenant = auth.tenantSlug ?? '';
    switch (widget.initialView) {
      case ConnectStaffView.customers:
        showConnectCustomers(context, onOpenConversation: _openById, tenantName: tenant);
      case ConnectStaffView.invite:
        if (ConnectInboxAccess.canInvite(auth)) showConnectInviteSheet(context, tenantName: tenant);
      case ConnectStaffView.settings:
        _openSettings();
      case ConnectStaffView.inbox:
        break;
    }
  }

  Future<void> _openSettings() async {
    final ok = _canConfigure || await ConnectInboxAccess.resolveConfigure(context.read<AuthProvider>(), directory: ConnectServices.instance.directory);
    if (!mounted || !ok) return;
    await Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => ConnectSettingsScreen(inbox: _inbox)));
  }

  @override
  void dispose() {
    _sub?.cancel();
    _poll?.dispose();
    _debounce?.cancel();
    _searchCtl.dispose();
    super.dispose();
  }

  Future<void> _loadLabels() async {
    try {
      final l = await _inbox.listLabels();
      if (mounted) setState(() => _labels = l);
    } catch (_) {}
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) setState(() { _loading = _items.isEmpty; _failed = false; });
    try {
      final list = await _inbox.listConversations(filter: _filter);
      if (!mounted) return;
      setState(() { _items = list; _failed = false; _loading = false; });
      unawaited(ConnectInboxAccess.refreshUnread(context.read<AuthProvider>(), repository: _inbox));
      _maybeOpenInitial();
    } catch (_) {
      if (mounted) setState(() { _loading = false; if (!silent || _items.isEmpty) _failed = true; });
    }
  }

  void _maybeOpenInitial() {
    final id = widget.initialConversationId;
    if (_openedInitial || id == null) return;
    for (final i in _items) {
      if (i.conversation.id == id) {
        _openedInitial = true;
        WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) _open(i); });
        return;
      }
    }
  }

  void _setFilter(ConnectInboxFilter f) {
    setState(() => _filter = f);
    _load();
  }

  /// Mở hội thoại theo mã (từ danh bạ khách): tải lại danh sách rồi mở.
  Future<void> _openById(String id) async {
    await _load(silent: true);
    for (final i in _items) {
      if (i.conversation.id == id) return _open(i);
    }
  }

  Future<void> _open(ConnectInboxItem item) async {
    final auth = context.read<AuthProvider>();
    final selfId = auth.userId ?? '';
    final c = item.conversation;
    final backend = ConnectChatThreadBackend(
      repository: _chat,
      conversationId: c.id,
      title: c.title,
      selfId: selfId,
      participants: c.participants,
      isGroup: c.isGroup,
    );
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => ChatThreadScreen(
          conversation: connectConversationToChat(c),
          title: c.title,
          subtitle: c.isGroup ? 'connect.chat.members'.tr(args: {'n': c.participants.length}) : null,
          backend: backend,
          trailingActions: [
            Builder(
              builder: (ctx) => IconButton(
                key: const Key('inboxDetailButton'),
                tooltip: 'connect.inbox.detail'.tr(),
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                icon: const Icon(Icons.info_outline_rounded, size: 22, color: Color(0xFF475569)),
                onPressed: () => showConnectInboxDetailSheet(ctx, item: item, inbox: _inbox, canManage: ConnectInboxAccess.canManage(auth), onChanged: () => _load(silent: true), directory: ConnectServices.instance.directory, onOpenConversation: _openById),
              ),
            ),
          ],
        ),
      ),
    );
    if (mounted) unawaited(_load(silent: true));
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        if (_canConfigure)
          Container(
            color: Colors.white,
            alignment: Alignment.centerRight,
            padding: const EdgeInsets.only(right: 4),
            child: IconButton(key: const Key('inboxSettings'), tooltip: 'connect.settings.title'.tr(), constraints: const BoxConstraints(minWidth: 48, minHeight: 40), icon: const Icon(Icons.settings_outlined, size: 20, color: ConnectStyle.muted), onPressed: _openSettings),
          ),
        if (ConnectInboxAccess.canInvite(context.read<AuthProvider>()))
          Container(
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            alignment: Alignment.centerRight,
            child: Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                OutlinedButton.icon(
                  key: const Key('inboxCustomers'),
                  style: OutlinedButton.styleFrom(minimumSize: const Size(48, 44), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                  icon: const Icon(Icons.contacts_outlined, size: 20),
                  label: Text('connect.customers.title'.tr()),
                  onPressed: () => showConnectCustomers(context, onOpenConversation: _openById, tenantName: context.read<AuthProvider>().tenantSlug ?? ''),
                ),
                FilledButton.icon(
              key: const Key('inboxInvite'),
              style: FilledButton.styleFrom(backgroundColor: ConnectStyle.brand, minimumSize: const Size(48, 44), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
              icon: const Icon(Icons.qr_code_2_rounded, size: 20),
              label: Text('connect.inbox.invite'.tr()),
              onPressed: () => showConnectInviteSheet(context, tenantName: context.read<AuthProvider>().tenantSlug ?? ''),
            ),
              ],
            ),
          ),
        _FilterBar(
          filter: _filter,
          labels: _labels,
          searchCtl: _searchCtl,
          onChanged: _setFilter,
        ),
        const Divider(height: 1, color: ConnectStyle.line),
        Expanded(child: _body()),
      ],
    );
  }

  Widget _body() {
    if (_loading) return const Center(child: CircularProgressIndicator(color: ConnectStyle.brand));
    if (_failed && _items.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('connect.chat.load_failed'.tr(), style: const TextStyle(color: ConnectStyle.muted)),
            TextButton(style: TextButton.styleFrom(minimumSize: const Size(48, 48)), onPressed: () => _load(), child: Text('connect.common.retry'.tr())),
          ],
        ),
      );
    }
    if (_items.isEmpty) {
      return Center(child: Padding(padding: const EdgeInsets.all(32), child: Text('connect.inbox.empty'.tr(), textAlign: TextAlign.center, style: const TextStyle(color: ConnectStyle.muted))));
    }
    return RefreshIndicator(
      color: ConnectStyle.brand,
      onRefresh: () => _load(silent: true),
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        itemCount: _items.length,
        separatorBuilder: (_, _) => const Divider(height: 1, indent: 72, color: ConnectStyle.line),
        itemBuilder: (context, i) {
          final item = _items[i];
          return ConnectConversationTile(
            conversation: item.conversation,
            onTap: () => _open(item),
            extra: Wrap(
              spacing: 6,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _Pill(text: connectStatusLabel(item.status), color: connectStatusColor(item.status)),
                ConnectOwnerLabel(ownerName: item.assigneeName, level: item.customer?.shareLevel ?? ConnectShareLevel.private),
                for (final l in item.labels) _Pill(text: l, color: ConnectStyle.brandDark, outlined: true),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _FilterBar extends StatelessWidget {
  const _FilterBar({required this.filter, required this.labels, required this.searchCtl, required this.onChanged});
  final ConnectInboxFilter filter;
  final List<String> labels;
  final TextEditingController searchCtl;
  final ValueChanged<ConnectInboxFilter> onChanged;

  ConnectInboxFilter _copy({ConnectInboxStatus? status, bool clearStatus = false, bool? onlyMine, String? label, bool clearLabel = false, String? query}) =>
      ConnectInboxFilter(
        status: clearStatus ? null : (status ?? filter.status),
        onlyMine: onlyMine ?? filter.onlyMine,
        label: clearLabel ? null : (label ?? filter.label),
        query: query ?? filter.query,
      );

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
      child: Column(
        children: [
          TextField(
            key: const Key('inboxSearch'),
            controller: searchCtl,
            textInputAction: TextInputAction.search,
            decoration: ConnectStyle.field('connect.inbox.search'.tr(), prefix: const Icon(Icons.search_rounded)).copyWith(isDense: true),
            onSubmitted: (v) => onChanged(_copy(query: v)),
          ),
          const SizedBox(height: 6),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _chip('connect.inbox.filter.all'.tr(), filter.status == null && !filter.onlyMine && filter.label == null, () => onChanged(const ConnectInboxFilter())),
                for (final s in ConnectInboxStatus.values)
                  _chip(connectStatusLabel(s), filter.status == s, () => onChanged(_copy(status: s))),
                _chip('connect.inbox.filter.mine'.tr(), filter.onlyMine, () => onChanged(_copy(onlyMine: !filter.onlyMine))),
                for (final l in labels) _chip(l, filter.label == l, () => onChanged(filter.label == l ? _copy(clearLabel: true) : _copy(label: l))),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _chip(String label, bool selected, VoidCallback onTap) => Padding(
    padding: const EdgeInsets.only(right: 6),
    child: ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onTap(),
      selectedColor: const Color(0xFFCCFBF1),
      materialTapTargetSize: MaterialTapTargetSize.padded,
      visualDensity: VisualDensity.standard,
    ),
  );
}

class _Pill extends StatelessWidget {
  const _Pill({required this.text, required this.color, this.outlined = false});
  final String text;
  final Color color;
  final bool outlined;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: outlined ? Colors.transparent : color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
        border: outlined ? Border.all(color: color.withValues(alpha: 0.5)) : null,
      ),
      child: Text(text, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: color)),
    );
  }
}
