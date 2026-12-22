import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../../chat/presentation/widgets/components/chat_info_kit.dart';
import '../../domain/connect_models.dart';
import '../../domain/connect_repositories.dart';
import '../chat/connect_group_info_screen.dart';
import '../chat/connect_shared_media.dart';
import '../connect_style.dart';
import 'connect_inbox_view.dart' show connectStatusLabel;
import 'connect_staff_widgets.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Mở màn "Thông tin khách" (CHỈ nhân viên) toàn màn hình như "Thông tin hội thoại" của chat nội bộ. [chat] (kênh khách phía nhân viên)
/// có thì thêm mục Ảnh/Video, Tệp, Liên kết và (nhóm) Thành viên nhóm.
Future<void> showConnectInboxDetailSheet(
  BuildContext context, {
  required ConnectInboxItem item,
  required ConnectInboxRepository inbox,
  required bool canManage,
  VoidCallback? onChanged,
  ConnectCustomerDirectoryRepository? directory,
  Future<void> Function(String conversationId)? onOpenConversation,
  ConnectChatRepository? chat,
  String? selfId,
}) {
  return Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => ConnectInboxDetail(
        item: item,
        inbox: inbox,
        canManage: canManage,
        onChanged: onChanged,
        directory: directory,
        onOpenConversation: onOpenConversation,
        chat: chat,
        selfId: selfId,
      ),
    ),
  );
}

/// Che số điện thoại như web (`0901 ••• 567`); số quá ngắn thì giữ nguyên.
String maskConnectPhone(String phone) {
  final local = phone.replaceFirst(RegExp(r'^\+?84'), '0').replaceAll(RegExp(r'\D'), '');
  if (local.length < 7) return phone;
  return '${local.substring(0, 4)} ••• ${local.substring(local.length - 3)}';
}

/// Màn thông tin hội thoại khách cho NHÂN VIÊN, dựng bằng khối giao diện của "Thông tin hội thoại" chat nội bộ (`chat_info_kit.dart`):
/// phần đầu (ảnh, tên, kênh liên lạc) + nút nhanh (Giao trao đổi, Mời đồng nghiệp, Chuyển phụ trách, Gửi lại link), mục "Thông tin khách"
/// (điện thoại che/hiện/sao chép, liên lạc, trạng thái, phụ trách, chia sẻ, nhãn), "Ghi chú nội bộ", nhóm (thành viên, khách trong nhóm),
/// Ảnh/Video, Tệp, Liên kết và "Chặn khách" ở cuối. Ghi chú nội bộ CHỈ có ở màn này (không bao giờ nằm trong DTO tin nhắn của khách).
class ConnectInboxDetail extends StatefulWidget {
  const ConnectInboxDetail({
    super.key,
    required this.item,
    required this.inbox,
    required this.canManage,
    this.onChanged,
    this.directory,
    this.onOpenConversation,
    this.chat,
    this.selfId,
  });
  final ConnectCustomerDirectoryRepository? directory;
  final Future<void> Function(String conversationId)? onOpenConversation;
  final ConnectInboxItem item;
  final ConnectInboxRepository inbox;
  final bool canManage;
  final VoidCallback? onChanged;

  /// Kênh khách phía nhân viên: mục chia sẻ và màn thành viên nhóm. Bỏ trống thì ẩn hai mục đó.
  final ConnectChatRepository? chat;
  final String? selfId;

  @override
  State<ConnectInboxDetail> createState() => _ConnectInboxDetailState();
}

class _ConnectInboxDetailState extends State<ConnectInboxDetail> {
  late ConnectInboxItem _item = widget.item;
  List<ConnectStaffMember> _staff = const [];
  List<String> _labels = const [];
  List<ConnectInternalNote> _notes = const [];
  final _noteCtl = TextEditingController();
  bool _busy = false;
  String? _error;
  bool _showPhone = false;
  late ConnectShareLevel? _shareLevel = widget.item.customer?.shareLevel;
  late bool _blocked = widget.item.customer?.blocked ?? false;

  String get _id => _item.conversation.id;

  @override
  void initState() {
    super.initState();
    _load();
    widget.directory?.refreshCaps().then((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _noteCtl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = await Future.wait([widget.inbox.listAssignableStaff(), widget.inbox.listLabels(), widget.inbox.listNotes(_id)]);
      if (!mounted) return;
      setState(() {
        _staff = r[0] as List<ConnectStaffMember>;
        _labels = r[1] as List<String>;
        _notes = r[2] as List<ConnectInternalNote>;
      });
    } catch (_) {
      if (mounted) setState(() => _error = 'connect.inbox.error'.tr());
    }
  }

  Future<void> _run(Future<void> Function() action, ConnectInboxItem Function() next) async {
    if (_busy) return;
    setState(() { _busy = true; _error = null; });
    try {
      await action();
      if (!mounted) return;
      setState(() => _item = next());
      widget.onChanged?.call();
    } catch (_) {
      if (mounted) setState(() => _error = 'connect.inbox.error'.tr());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _snack(String text) => ScaffoldMessenger.maybeOf(context)
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text), behavior: SnackBarBehavior.floating));

  /// Nút nhanh CHỈ nhân viên: giao trao đổi, mời đồng nghiệp, chuyển phụ trách, gửi lại link. Ẩn khi thiếu quyền / backend chưa hỗ trợ.
  List<Widget> _quickActions(ConnectCustomerInfo? customer) {
    final dir = widget.directory;
    if (dir == null) return const [];
    final caps = dir.caps;
    final canShare = caps.share && (customer?.canShare ?? false);
    final canResend = caps.create && customer != null && (customer.pending || !customer.reach.canNotify);
    return [
      if (canShare)
        ChatInfoQuickAction(key: const Key('actShare'), icon: LucideIcons.share2, label: 'connect.customers.share'.tr(), onTap: () => _pickAndRun(multi: true, title: 'connect.customers.share'.tr(), run: (ids) => dir.share(customer!.id, userIds: ids))),
      if (caps.share && widget.canManage)
        ChatInfoQuickAction(key: const Key('actInvite'), icon: LucideIcons.userPlus, label: 'connect.customers.invite'.tr(), onTap: () => _pickAndRun(multi: true, title: 'connect.customers.invite'.tr(), run: (ids) => dir.inviteColleagues(_id, userIds: ids))),
      if (caps.transfer && (customer?.canShare ?? false))
        ChatInfoQuickAction(key: const Key('actTransfer'), icon: LucideIcons.arrowLeftRight, label: 'connect.customers.transfer'.tr(), onTap: () => _pickAndRun(multi: false, title: 'connect.customers.transfer'.tr(), run: (ids) => dir.transferOwner(customer!.id, ids.first))),
      if (canResend) ChatInfoQuickAction(key: const Key('resendLink'), icon: LucideIcons.link2, label: 'connect.reach.resend'.tr(), onTap: _resend),
    ];
  }

  Future<void> _pickAndRun({required bool multi, required String title, required Future<void> Function(List<String> ids) run}) async {
    final ids = await pickColleagues(context, widget.inbox, multiple: multi, title: title);
    if (ids == null || ids.isEmpty) return;
    try {
      await run(ids);
      widget.onChanged?.call();
      if (mounted) setState(() => _error = null);
    } catch (_) {
      if (mounted) setState(() => _error = 'connect.inbox.error'.tr());
    }
  }

  /// Gửi lại link: máy chủ cấp link mới, sao chép để dán vào Zalo/SMS.
  Future<void> _resend() async {
    final customer = _item.customer;
    if (customer == null) return;
    try {
      final link = await widget.directory!.resendLink(customer.id);
      if (link.isNotEmpty) await Clipboard.setData(ClipboardData(text: link));
      if (mounted) _snack('connect.inbox.info.link_copied'.tr());
    } catch (_) {
      if (mounted) setState(() => _error = 'connect.inbox.error'.tr());
    }
  }

  Future<void> _privateMessage(ConnectParticipant p) async {
    try {
      final id = await widget.directory!.messagePrivately(p.id);
      if (!mounted) return;
      Navigator.of(context).pop();
      await widget.onOpenConversation?.call(id);
    } catch (_) {
      if (mounted) setState(() => _error = 'connect.inbox.error'.tr());
    }
  }

  Future<void> _addNote() async {
    final text = _noteCtl.text.trim();
    if (text.isEmpty || _busy) return;
    setState(() { _busy = true; _error = null; });
    try {
      final n = await widget.inbox.addNote(_id, text);
      if (!mounted) return;
      _noteCtl.clear();
      setState(() => _notes = [..._notes, n]);
    } catch (_) {
      if (mounted) setState(() => _error = 'connect.inbox.error'.tr());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _setShareLevel(ConnectCustomerInfo customer, ConnectShareLevel level) async {
    final before = _shareLevel;
    setState(() { _shareLevel = level; _error = null; });
    try {
      await widget.directory!.setShareLevel(customer.id, level);
      widget.onChanged?.call();
    } catch (_) {
      if (mounted) setState(() { _shareLevel = before; _error = 'connect.inbox.error'.tr(); });
    }
  }

  /// Chặn cần xác nhận (khách không nhắn được nữa); bỏ chặn thì làm ngay.
  Future<void> _toggleBlock(ConnectCustomerInfo customer) async {
    final block = !_blocked;
    if (block) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('connect.inbox.info.block_title'.tr()),
          content: Text('connect.inbox.info.block_body'.tr()),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('connect.common.cancel'.tr())),
            ElevatedButton(
              key: const Key('confirmBlock'),
              style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent, foregroundColor: Colors.white),
              onPressed: () => Navigator.pop(ctx, true),
              child: Text('connect.inbox.info.block'.tr()),
            ),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }
    try {
      await widget.directory!.setCustomerBlocked(customer.id, block);
      if (!mounted) return;
      setState(() { _blocked = block; _error = null; });
      widget.onChanged?.call();
    } catch (_) {
      if (mounted) setState(() => _error = 'connect.inbox.error'.tr());
    }
  }

  Future<void> _openGroupMembers() async {
    final chat = widget.chat;
    if (chat == null) return;
    final left = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => ConnectGroupInfoScreen(repository: chat, conversationId: _id, selfId: widget.selfId ?? '')),
    );
    widget.onChanged?.call();
    if (left == true && mounted) Navigator.of(context).pop();
  }

  /// Dòng phụ dưới tên: kênh khách đang dùng (như web), hoặc số thành viên của nhóm.
  String _subtitle(ConnectCustomerInfo? customer) {
    final c = _item.conversation;
    if (customer == null) return 'connect.inbox.info.group_sub'.tr(args: {'n': c.participants.length});
    if (_blocked) return 'connect.inbox.info.via_blocked'.tr();
    if (customer.pending) return 'connect.inbox.info.via_pending'.tr();
    if (customer.reach.app) return 'connect.inbox.info.via_app'.tr();
    if (customer.reach.browser) return 'connect.inbox.info.via_browser'.tr();
    return 'connect.inbox.info.via_none'.tr();
  }

  @override
  Widget build(BuildContext context) {
    final customer = _item.customer;
    final c = _item.conversation;
    final enabled = widget.canManage && !_busy;
    final dir = widget.directory;
    final actions = _quickActions(customer);
    final groupCustomers = c.isGroup && (dir?.caps.message ?? false) ? c.participants.where((p) => !p.isStaff).toList() : const <ConnectParticipant>[];
    return ChatInfoScaffold(
      title: 'connect.inbox.info.title'.tr(),
      children: [
        ChatInfoHero(
          avatar: ConnectAvatar(name: c.title, group: c.isGroup, size: 84),
          title: c.title,
          subtitle: _subtitle(customer),
        ),
        if (actions.isNotEmpty) ...[const SizedBox(height: 18), ChatInfoQuickActions(children: actions)],
        const SizedBox(height: 22),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(_error!, key: const Key('detailError'), style: const TextStyle(color: ConnectStyle.danger, fontSize: 13)),
          ),

        // Thông tin khách (1-1) / hội thoại (nhóm): liên lạc, trạng thái, phụ trách, chia sẻ, nhãn.
        ChatInfoCollapsible(
          toggleKey: const Key('infoCustomer-toggle'),
          title: customer != null ? 'connect.inbox.info.title'.tr() : 'connect.inbox.detail'.tr(),
          children: [
            if (customer != null) ...[
              ChatInfoField(label: 'connect.inbox.customer.phone'.tr(), child: _phone(customer)),
              ChatInfoField(label: 'connect.inbox.info.reach'.tr(), child: ConnectReachRow(reach: customer.reach, pending: customer.pending)),
              if (customer.groupTitles.isNotEmpty) ChatInfoField(label: 'connect.inbox.customer.groups'.tr(), child: Text(customer.groupTitles.join(', '))),
            ] else
              ChatInfoField(label: 'connect.inbox.members'.tr(), child: Text(c.participants.map((p) => p.displayName).join(', '))),
            ChatInfoField(
              label: 'connect.inbox.status.title'.tr(),
              child: Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  for (final s in ConnectInboxStatus.values)
                    ChoiceChip(
                      key: Key('status_${s.name}'),
                      label: Text(connectStatusLabel(s)),
                      selected: _item.status == s,
                      selectedColor: WebPalette.info100Xdbeafe,
                      materialTapTargetSize: MaterialTapTargetSize.padded,
                      onSelected: enabled && _item.status != s ? (_) => _run(() => widget.inbox.setStatus(_id, s), () => _item.copyWith(status: s)) : null,
                    ),
                ],
              ),
            ),
            ChatInfoField(label: 'connect.inbox.assignee'.tr(), child: _assignee(enabled)),
            if (customer != null) ChatInfoField(label: 'connect.inbox.info.share'.tr(), child: _share(customer)),
            if (_labels.isNotEmpty)
              ChatInfoField(
                label: 'connect.inbox.labels'.tr(),
                child: Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    for (final l in _labels)
                      FilterChip(
                        label: Text(l),
                        selected: _item.labels.contains(l),
                        selectedColor: WebPalette.info100Xdbeafe,
                        materialTapTargetSize: MaterialTapTargetSize.padded,
                        onSelected: enabled
                            ? (on) {
                                final next = [..._item.labels.where((x) => x != l), if (on) l];
                                _run(() => widget.inbox.setLabels(_id, next), () => _item.copyWith(labels: next));
                              }
                            : null,
                      ),
                  ],
                ),
              ),
          ],
        ),
        const SizedBox(height: 14),

        // Ghi chú nội bộ: chỉ nhân viên thấy.
        ChatInfoCollapsible(
          toggleKey: const Key('infoNotes-toggle'),
          title: 'connect.inbox.notes'.tr(),
          children: [
            ChatInfoNotice('connect.inbox.notes_hint'.tr()),
            for (final n in _notes)
              ChatInfoTile(icon: LucideIcons.stickyNote, title: n.body, subtitle: n.authorName, showChevron: false),
            if (widget.canManage)
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: TextField(
                        key: const Key('noteField'),
                        controller: _noteCtl,
                        minLines: 1,
                        maxLines: 4,
                        decoration: InputDecoration(
                          hintText: 'connect.inbox.note_hint'.tr(),
                          hintStyle: const TextStyle(fontSize: 13.5, color: WebPalette.neutral400),
                          filled: true,
                          fillColor: WebPalette.neutral100,
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      key: const Key('noteAdd'),
                      tooltip: 'connect.inbox.note_add'.tr(),
                      constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                      onPressed: _busy ? null : _addNote,
                      icon: const Icon(LucideIcons.send, size: 20, color: WebPalette.info500),
                    ),
                  ],
                ),
              ),
          ],
        ),

        // Nhóm: thành viên (màn thông tin nhóm) và khách trong nhóm (nhắn riêng).
        if (c.isGroup && widget.chat != null) ...[
          const SizedBox(height: 14),
          ChatInfoCard(
            children: [
              ChatInfoTile(
                key: const Key('infoGroupMembers'),
                icon: LucideIcons.users,
                title: 'connect.inbox.info.group_members'.tr(),
                trailingText: '${c.participants.length}',
                onTap: _openGroupMembers,
              ),
            ],
          ),
        ],
        if (groupCustomers.isNotEmpty) ...[
          const SizedBox(height: 14),
          ChatInfoCollapsible(
            toggleKey: const Key('infoGroupCustomers-toggle'),
            title: 'connect.inbox.info.group_customers'.tr(),
            children: [
              for (final p in groupCustomers)
                ChatInfoTile(
                  key: Key('dm_${p.id}'),
                  leading: ConnectAvatar(name: p.displayName, size: 36),
                  title: p.displayName,
                  subtitle: 'connect.inbox.info.dm_hint'.tr(),
                  showChevron: false,
                  trailing: Tooltip(
                    message: 'connect.customers.dm'.tr(args: {'name': p.displayName}),
                    child: const Icon(LucideIcons.messageCirclePlus, size: 20, color: WebPalette.neutral500),
                  ),
                  onTap: () => _privateMessage(p),
                ),
            ],
          ),
        ],

        // Ảnh/Video, Tệp, Liên kết
        if (widget.chat != null) ...[
          const SizedBox(height: 14),
          ConnectSharedMediaCard(repository: widget.chat!, conversationId: _id, isGroup: c.isGroup, people: c.participants),
        ],

        // Vùng nguy hiểm: chặn / bỏ chặn khách (1-1, người quản lý hộp thư).
        if (customer != null && widget.canManage && dir != null) ...[
          const SizedBox(height: 18),
          ChatInfoCard(
            children: [
              ChatInfoTile(
                key: const Key('blockCustomer'),
                icon: LucideIcons.ban,
                title: _blocked ? 'connect.inbox.info.unblock'.tr() : 'connect.inbox.info.block'.tr(),
                isDanger: true,
                showChevron: false,
                onTap: () => _toggleBlock(customer),
              ),
            ],
          ),
        ],
      ],
    );
  }

  /// Điện thoại che sẵn; bấm mắt để hiện, hiện rồi thì sao chép được.
  Widget _phone(ConnectCustomerInfo customer) {
    final phone = customer.phone;
    if (phone == null || phone.isEmpty) return Text('connect.inbox.info.none'.tr(), style: const TextStyle(color: WebPalette.neutral500));
    const compact = BoxConstraints(minWidth: 36, minHeight: 36);
    return Row(
      children: [
        Flexible(child: Text(_showPhone ? phone : maskConnectPhone(phone), key: const Key('customerPhone'))),
        if (!_showPhone)
          IconButton(
            key: const Key('phoneReveal'),
            tooltip: 'connect.inbox.info.phone_show'.tr(),
            constraints: compact,
            visualDensity: VisualDensity.compact,
            icon: const Icon(LucideIcons.eye, size: 17, color: WebPalette.neutral500),
            onPressed: () => setState(() => _showPhone = true),
          )
        else
          IconButton(
            key: const Key('phoneCopy'),
            tooltip: 'connect.inbox.info.phone_copy'.tr(),
            constraints: compact,
            visualDensity: VisualDensity.compact,
            icon: const Icon(LucideIcons.copy, size: 17, color: WebPalette.neutral500),
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: phone));
              if (mounted) _snack('connect.inbox.info.copied'.tr());
            },
          ),
      ],
    );
  }

  Widget _assignee(bool enabled) {
    return DropdownButtonHideUnderline(
      child: DropdownButton<String?>(
        key: const Key('assigneeDropdown'),
        value: _staff.any((s) => s.id == _item.assigneeId) ? _item.assigneeId : null,
        isExpanded: true,
        isDense: true,
        style: const TextStyle(fontSize: 14, color: WebPalette.neutral900),
        icon: const Icon(LucideIcons.chevronDown, size: 18, color: WebPalette.neutral400),
        items: [
          DropdownMenuItem<String?>(value: null, child: Text('connect.inbox.unassigned'.tr())),
          for (final s in _staff) DropdownMenuItem<String?>(value: s.id, child: Text(s.name, overflow: TextOverflow.ellipsis)),
        ],
        onChanged: enabled
            ? (v) => _run(
                () => widget.inbox.assign(_id, v),
                () => v == null ? _item.copyWith(clearAssignee: true) : _item.copyWith(assigneeId: v, assigneeName: _staff.firstWhere((s) => s.id == v).name),
              )
            : null,
      ),
    );
  }

  /// Mức chia sẻ nội bộ: đổi được khi có quyền chia sẻ khách, không thì chỉ hiện.
  Widget _share(ConnectCustomerInfo customer) {
    final level = _shareLevel ?? customer.shareLevel;
    final dir = widget.directory;
    Widget label(ConnectShareLevel l) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(shareLevelIcon(l), key: Key('shareIcon_${l.name}'), size: 15, color: WebPalette.neutral500),
        const SizedBox(width: 6),
        Flexible(child: Text(shareLevelLabel(l), overflow: TextOverflow.ellipsis)),
      ],
    );
    if (dir == null || !dir.caps.share || !customer.canShare) return label(level);
    return DropdownButtonHideUnderline(
      child: DropdownButton<ConnectShareLevel>(
        key: const Key('shareLevelDropdown'),
        value: level,
        isExpanded: true,
        isDense: true,
        style: const TextStyle(fontSize: 14, color: WebPalette.neutral900),
        icon: const Icon(LucideIcons.chevronDown, size: 18, color: WebPalette.neutral400),
        items: [for (final l in ConnectShareLevel.values) DropdownMenuItem(value: l, child: label(l))],
        onChanged: (v) {
          if (v != null && v != level) _setShareLevel(customer, v);
        },
      ),
    );
  }
}
