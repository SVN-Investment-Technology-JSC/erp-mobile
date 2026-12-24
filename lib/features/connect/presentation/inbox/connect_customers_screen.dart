import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../../core/config/app_environment.dart';
import '../../../../core/i18n/app_i18n.dart';
import '../../data/connect_services.dart';
import '../../domain/connect_models.dart';
import '../../domain/connect_repositories.dart';
import '../connect_style.dart';
import 'connect_invite_sheet.dart';
import 'connect_staff_widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

/// Danh bạ khách của NHÂN VIÊN. Ít chạm nhất: "Nhắn tin" một chạm, "Thêm khách" tạo khách trước + link/QR, tạo nhóm từ danh bạ,
/// thấy khả năng liên lạc (kênh báo tin) và người phụ trách. Nút nào backend/quyền chưa có thì ẨN (không hiện rồi báo lỗi).
class ConnectCustomersScreen extends StatefulWidget {
  const ConnectCustomersScreen({
    super.key,
    required this.directory,
    required this.inbox,
    required this.chat,
    required this.onOpenConversation,
    this.share,
    this.saveQr,
    this.tenantName = '',
  });

  final ConnectCustomerDirectoryRepository directory;
  final ConnectInboxRepository inbox;
  final ConnectChatRepository chat;

  /// Mở màn chat của hội thoại [id] (do hộp thư dựng).
  final Future<void> Function(String conversationId) onOpenConversation;
  final ConnectShareFn? share;

  /// Lưu ảnh mã QR của khách vừa tạo (thay được khi test).
  final ConnectQrSaveFn? saveQr;
  final String tenantName;

  @override
  State<ConnectCustomersScreen> createState() => _ConnectCustomersScreenState();
}

class _ConnectCustomersScreenState extends State<ConnectCustomersScreen> {
  final _searchCtl = TextEditingController();
  List<ConnectDirectoryCustomer> _items = const [];
  bool _loading = true;
  bool _failed = false;
  bool _selecting = false;
  final Set<String> _picked = {};
  String? _toast;

  ConnectDirectoryCaps get _caps => widget.directory.caps;

  @override
  void initState() {
    super.initState();
    _load();
    // Nút hiện theo quyền thật của máy chủ (bản mock có sẵn đủ).
    widget.directory.refreshCaps().then((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _searchCtl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final l = await widget.directory.listCustomers(query: _searchCtl.text);
      if (mounted) setState(() { _items = l; _loading = false; _failed = false; });
    } catch (_) {
      if (mounted) setState(() { _loading = false; _failed = true; });
    }
  }

  void _say(String text) => setState(() => _toast = text);

  Future<void> _run(Future<void> Function() action) async {
    try {
      await action();
      await _load();
    } catch (_) {
      if (mounted) _say('connect.inbox.error'.tr());
    }
  }

  Future<void> _message(ConnectDirectoryCustomer c) async {
    try {
      final id = await widget.directory.messageCustomer(c.id);
      if (mounted) await widget.onOpenConversation(id);
    } catch (_) {
      if (mounted) _say('connect.inbox.error'.tr());
    }
  }

  Future<void> _addToGroup(ConnectDirectoryCustomer c) async {
    final inbox = await widget.inbox.listConversations();
    final groups = [for (final i in inbox) if (i.conversation.isGroup) i.conversation];
    if (!mounted) return;
    final id = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      backgroundColor: Colors.white,
      builder: (ctx) => ListView(
        shrinkWrap: true,
        children: [
          Padding(padding: const EdgeInsets.all(16), child: Text('connect.customers.add_to_group'.tr(), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800))),
          if (groups.isEmpty) Padding(padding: const EdgeInsets.all(24), child: Text('connect.customers.no_groups'.tr(), textAlign: TextAlign.center, style: const TextStyle(color: ConnectStyle.muted))),
          for (final g in groups) ListTile(key: Key('group_${g.id}'), minTileHeight: 52, leading: ConnectAvatar(name: g.title, group: true, size: 40), title: Text(g.title), onTap: () => Navigator.pop(ctx, g.id)),
        ],
      ),
    );
    if (id != null) await _run(() => widget.chat.addGroupMembers(id, [c.id]));
  }

  Future<void> _createGroup() async {
    final ctl = TextEditingController();
    final title = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('connect.customers.new_group'.tr()),
        content: TextField(key: const Key('groupTitleField'), controller: ctl, autofocus: true, decoration: ConnectStyle.field('connect.group.name'.tr())),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text('connect.common.cancel'.tr())),
          TextButton(key: const Key('groupCreateOk'), onPressed: () => Navigator.pop(ctx, ctl.text.trim()), child: Text('connect.common.continue'.tr())),
        ],
      ),
    );
    if (title == null || title.isEmpty) return;
    try {
      final id = await widget.directory.createGroup(title: title, customerIds: _picked.toList());
      setState(() { _selecting = false; _picked.clear(); });
      if (mounted && id.isNotEmpty) await widget.onOpenConversation(id);
    } catch (_) {
      if (mounted) _say('connect.inbox.error'.tr());
    }
  }

  Future<void> _transfer(ConnectDirectoryCustomer c) async {
    final ids = await pickColleagues(context, widget.inbox, multiple: false, title: 'connect.customers.transfer'.tr());
    if (ids == null || ids.isEmpty) return;
    await _run(() => widget.directory.transferOwner(c.id, ids.first));
  }

  Future<void> _share(ConnectDirectoryCustomer c) async {
    final ids = await pickColleagues(context, widget.inbox, title: 'connect.customers.share'.tr());
    if (ids == null || ids.isEmpty) return;
    await _run(() => widget.directory.share(c.id, userIds: ids));
  }

  Future<void> _resend(ConnectDirectoryCustomer c) async {
    try {
      final link = await widget.directory.resendLink(c.id);
      if (!mounted) return;
      await (widget.share ?? defaultConnectShare)(_shareText(link), 'connect.invite.sheet.share_subject'.tr());
    } catch (_) {
      if (mounted) _say('connect.inbox.error'.tr());
    }
  }

  String _shareText(String link) => 'connect.invite.sheet.share_text'.tr(args: {
    'tenant': widget.tenantName.isEmpty ? 'connect.invite.sheet.us'.tr() : widget.tenantName,
    'link': link,
    'ios': AppEnvironment.appStoreUrl,
    'android': AppEnvironment.playStoreUrl,
  });

  Future<void> _create() async {
    final created = await showModalBottomSheet<ConnectCreatedCustomer>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      builder: (_) => ConnectCreateCustomerSheet(directory: widget.directory, saveQr: widget.saveQr),
    );
    await _load();
    if (created != null && mounted) await widget.onOpenConversation(created.conversationId);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ConnectStyle.surface,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0.5,
        title: Text(_selecting ? 'connect.customers.selected'.tr(args: {'n': _picked.length}) : 'connect.customers.title'.tr(), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: ConnectStyle.ink)),
        actions: [
          if (_caps.group)
            IconButton(
              key: const Key('selectGroupMode'),
              tooltip: 'connect.customers.new_group'.tr(),
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              icon: BrandSlotIcon.lucide(MobileIconSlots.connectActionCreateGroup, _selecting ? LucideIcons.x : LucideIcons.userPlus),
              onPressed: () => setState(() { _selecting = !_selecting; _picked.clear(); }),
            ),
        ],
      ),
      floatingActionButton: _caps.create && !_selecting
          ? FloatingActionButton.extended(key: const Key('addCustomer'), backgroundColor: ConnectStyle.brand, foregroundColor: Colors.white, onPressed: _create, icon: BrandSlotIcon.lucide(MobileIconSlots.connectActionInvite, LucideIcons.userPlus), label: Text('connect.customers.add'.tr()))
          : null,
      bottomNavigationBar: _selecting && _picked.isNotEmpty
          ? SafeArea(child: Padding(padding: const EdgeInsets.all(12), child: FilledButton(key: const Key('createGroupButton'), style: ConnectStyle.primaryButton(), onPressed: _createGroup, child: Text('connect.customers.create_group'.tr(args: {'n': _picked.length})))))
          : null,
      body: Column(
        children: [
          Container(
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
            child: TextField(
              key: const Key('customerSearch'),
              controller: _searchCtl,
              textInputAction: TextInputAction.search,
              decoration: ConnectStyle.field('connect.customers.search'.tr(), prefix: const Icon(LucideIcons.search)).copyWith(isDense: true),
              onSubmitted: (_) => _load(),
            ),
          ),
          if (_toast != null) Padding(padding: const EdgeInsets.all(8), child: Text(_toast!, key: const Key('customersToast'), style: const TextStyle(color: ConnectStyle.danger, fontSize: 13))),
          Expanded(child: _body()),
        ],
      ),
    );
  }

  Widget _body() {
    if (_loading) return const Center(child: CircularProgressIndicator(color: ConnectStyle.brand));
    if (_failed) return Center(child: TextButton(onPressed: _load, child: Text('connect.common.retry'.tr())));
    if (_items.isEmpty) return Center(child: Text('connect.customers.empty'.tr(), style: const TextStyle(color: ConnectStyle.muted)));
    return ListView.separated(
      padding: const EdgeInsets.only(bottom: 88),
      itemCount: _items.length,
      separatorBuilder: (_, _) => const Divider(height: 1, color: ConnectStyle.line),
      itemBuilder: (context, i) => _tile(_items[i]),
    );
  }

  Widget _tile(ConnectDirectoryCustomer c) {
    final canTransfer = _caps.transfer && c.canShare;
    final canShare = _caps.share && c.canShare;
    return Container(
      key: Key('customer_${c.id}'),
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_selecting)
            Checkbox(key: Key('pickCustomer_${c.id}'), value: _picked.contains(c.id), onChanged: (v) => setState(() => v == true ? _picked.add(c.id) : _picked.remove(c.id)))
          else
            Padding(padding: const EdgeInsets.only(top: 2, right: 4), child: ConnectAvatar(name: c.displayName, size: 44)),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(c.displayName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: ConnectStyle.ink)),
                const SizedBox(height: 2),
                ConnectOwnerLabel(ownerName: c.ownerName, level: c.shareLevel),
                const SizedBox(height: 6),
                ConnectReachRow(reach: c.reach, pending: c.pending, onResend: _caps.create ? () => _resend(c) : null),
                if (!_selecting && _caps.message) ...[
                  const SizedBox(height: 8),
                  FilledButton.tonalIcon(
                    key: Key('message_${c.id}'),
                    style: FilledButton.styleFrom(minimumSize: const Size(48, 44)),
                    onPressed: () => _message(c),
                    icon: BrandSlotIcon.lucide(MobileIconSlots.connectActionMessage, LucideIcons.messageCircle, size: 18),
                    label: Text('connect.customers.message'.tr()),
                  ),
                ],
              ],
            ),
          ),
          if (!_selecting && (_caps.group || canTransfer || canShare))
            PopupMenuButton<String>(
              key: Key('more_${c.id}'),
              tooltip: '',
              icon: BrandSlotIcon.lucide(MobileIconSlots.connectActionMenu, LucideIcons.ellipsisVertical),
              onSelected: (v) {
                switch (v) {
                  case 'group':
                    _addToGroup(c);
                  case 'transfer':
                    _transfer(c);
                  case 'share':
                    _share(c);
                }
              },
              itemBuilder: (_) => [
                if (_caps.group) PopupMenuItem(value: 'group', height: 48, child: Text('connect.customers.add_to_group'.tr())),
                if (canShare) PopupMenuItem(value: 'share', height: 48, child: Text('connect.customers.share'.tr())),
                if (canTransfer) PopupMenuItem(value: 'transfer', height: 48, child: Text('connect.customers.transfer'.tr())),
              ],
            ),
        ],
      ),
    );
  }
}

/// "Tạo khách trước": tên (+ số) (+ tin đầu tiên) -> khách "chờ tham gia" + link/QR cá nhân (sao chép link, tải mã QR). Hai chạm: nhập tên, Tạo.
class ConnectCreateCustomerSheet extends StatefulWidget {
  const ConnectCreateCustomerSheet({super.key, required this.directory, this.saveQr});
  final ConnectCustomerDirectoryRepository directory;
  final ConnectQrSaveFn? saveQr;

  @override
  State<ConnectCreateCustomerSheet> createState() => _ConnectCreateCustomerSheetState();
}

class _ConnectCreateCustomerSheetState extends State<ConnectCreateCustomerSheet> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _first = TextEditingController();
  ConnectCreatedCustomer? _created;
  String? _zaloResult;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _first.dispose();
    super.dispose();
  }

  Future<void> _downloadQr(ConnectCreatedCustomer c) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    var ok = false;
    try {
      ok = await (widget.saveQr ?? defaultConnectQrSave)(await connectQrPng(c.link), 'QR-${c.customer.displayName}'.replaceAll(RegExp(r'[\\/:*?"<>|\s]+'), '-'));
    } catch (_) {}
    messenger?.showSnackBar(SnackBar(content: Text((ok ? 'connect.invite.qr.saved' : 'connect.invite.qr.save_failed').tr()), behavior: SnackBarBehavior.floating));
  }

  Future<void> _create() async {
    if (_busy) return;
    if (_name.text.trim().isEmpty) {
      setState(() => _error = 'connect.invite.sheet.need_name'.tr());
      return;
    }
    setState(() { _busy = true; _error = null; });
    try {
      final c = await widget.directory.createCustomer(name: _name.text, phone: _phone.text, firstMessage: _first.text);
      if (mounted) setState(() => _created = c);
    } catch (_) {
      if (mounted) setState(() => _error = 'connect.inbox.error'.tr());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = _created;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          Text('connect.customers.add'.tr(), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: ConnectStyle.ink)),
          const SizedBox(height: 12),
          if (c == null) ...[
            TextField(key: const Key('newName'), controller: _name, autofocus: true, textCapitalization: TextCapitalization.words, decoration: ConnectStyle.field('connect.invite.sheet.name'.tr())),
            const SizedBox(height: 10),
            TextField(key: const Key('newPhone'), controller: _phone, keyboardType: TextInputType.phone, decoration: ConnectStyle.field('connect.invite.sheet.phone'.tr())),
            const SizedBox(height: 10),
            TextField(key: const Key('newFirst'), controller: _first, minLines: 1, maxLines: 3, decoration: ConnectStyle.field('connect.customers.first_message'.tr())),
            const SizedBox(height: 12),
            FilledButton(key: const Key('newCreate'), style: ConnectStyle.primaryButton(), onPressed: _busy ? null : _create, child: Text('connect.invite.sheet.create'.tr())),
            if (_error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_error!, key: const Key('newError'), style: const TextStyle(color: ConnectStyle.danger, fontSize: 13))),
          ] else ...[
            Center(child: Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: ConnectStyle.line)), child: QrImageView(key: const Key('newQr'), data: c.link, size: 200, backgroundColor: Colors.white))),
            const SizedBox(height: 8),
            SelectableText(c.link, key: const Key('newLink'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 12.5, color: ConnectStyle.muted)),
            if (_zaloResult != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(_zaloResult!, key: const Key('newZaloResult'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, color: ConnectStyle.brandDark))),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                OutlinedButton.icon(key: const Key('newCopy'), style: _btn, icon: BrandSlotIcon.lucide(MobileIconSlots.connectActionCopyLink, LucideIcons.copy, size: 18), label: Text('connect.invite.sheet.copy'.tr()), onPressed: () => Clipboard.setData(ClipboardData(text: c.link))),
                OutlinedButton.icon(key: const Key('newQrDownload'), style: _btn, icon: BrandSlotIcon.lucide(MobileIconSlots.connectActionQrDownload, LucideIcons.download, size: 18), label: Text('connect.invite.qr.download'.tr()), onPressed: () => _downloadQr(c)),
                if (widget.directory.caps.zalo && (c.customer.phone ?? '').isNotEmpty)
                  OutlinedButton.icon(
                    key: const Key('newZalo'),
                    style: _btn,
                    icon: BrandSlotIcon.lucide(MobileIconSlots.connectActionSendZalo, LucideIcons.send, size: 18),
                    label: Text('connect.invite.sheet.zalo'.tr()),
                    onPressed: () async {
                      final ok = await widget.directory.sendZaloInvite(c.customer.id).catchError((_) => false);
                      if (mounted) setState(() => _zaloResult = ok ? 'connect.invite.sheet.zalo_sent'.tr() : 'connect.inbox.error'.tr());
                    },
                  ),
                FilledButton(key: const Key('newOpen'), style: FilledButton.styleFrom(backgroundColor: ConnectStyle.brand, foregroundColor: Colors.white, minimumSize: const Size(48, 48)), onPressed: () => Navigator.pop(context, c), child: Text('connect.customers.open_chat'.tr())),
              ],
            ),
          ],
        ],
      ),
    );
  }

  static final ButtonStyle _btn = OutlinedButton.styleFrom(minimumSize: const Size(48, 48), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)));
}

/// Mở danh bạ khách (helper cho hộp thư).
Future<void> showConnectCustomers(
  BuildContext context, {
  required Future<void> Function(String conversationId) onOpenConversation,
  String tenantName = '',
  ConnectShareFn? share,
}) {
  final s = ConnectServices.instance..ensureReady();
  return Navigator.of(context).push<void>(MaterialPageRoute(
    builder: (_) => ConnectCustomersScreen(directory: s.directory, inbox: s.inbox, chat: s.staffChat, onOpenConversation: onOpenConversation, tenantName: tenantName, share: share),
  ));
}
