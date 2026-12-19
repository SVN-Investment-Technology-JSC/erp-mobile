import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../domain/connect_models.dart';
import '../../domain/connect_repositories.dart';
import '../connect_style.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Thông tin nhóm của kênh khách, có VAI TRÒ như nhóm chat nội bộ: trưởng nhóm / phó nhóm / thành viên.
/// - Trưởng & phó: đổi tên, thêm/bớt thành viên, tạo/thu hồi link mời nhóm. Chỉ trưởng nhóm: bổ nhiệm/gỡ phó nhóm.
/// - Mọi người: xem thành viên (chỉ TÊN HIỂN THỊ, không có số điện thoại), rời nhóm (trưởng nhóm phải nhường quyền trước).
/// Trả `true` khi người dùng đã rời nhóm (màn chat tự đóng).
class ConnectGroupInfoScreen extends StatefulWidget {
  const ConnectGroupInfoScreen({super.key, required this.repository, required this.conversationId, required this.selfId});
  final ConnectChatRepository repository;
  final String conversationId;
  final String selfId;

  @override
  State<ConnectGroupInfoScreen> createState() => _ConnectGroupInfoScreenState();
}

class _ConnectGroupInfoScreenState extends State<ConnectGroupInfoScreen> {
  ConnectGroupInfo? _info;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final i = await widget.repository.getGroup(widget.conversationId);
      if (mounted) setState(() { _info = i; _error = null; });
    } catch (_) {
      if (mounted) setState(() => _error = 'connect.inbox.error'.tr());
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    try {
      await action();
      await _load();
    } catch (_) {
      if (mounted) setState(() => _error = 'connect.group.not_allowed'.tr());
    }
  }

  Future<void> _rename() async {
    final ctl = TextEditingController(text: _info?.title ?? '');
    final v = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('connect.group.rename'.tr()),
        content: TextField(key: const Key('renameField'), controller: ctl, autofocus: true, decoration: ConnectStyle.field('connect.group.name'.tr())),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text('connect.common.cancel'.tr())),
          TextButton(key: const Key('renameOk'), onPressed: () => Navigator.pop(ctx, ctl.text.trim()), child: Text('connect.common.continue'.tr())),
        ],
      ),
    );
    if (v != null && v.isNotEmpty) await _run(() => widget.repository.renameGroup(widget.conversationId, v));
  }

  Future<void> _addMembers() async {
    List<ConnectParticipant> contacts;
    try {
      contacts = await widget.repository.listAddableContacts(widget.conversationId);
    } catch (_) {
      return;
    }
    if (!mounted) return;
    final picked = <String>{};
    final ids = await showDialog<Set<String>>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: Text('connect.group.add'.tr()),
          content: SizedBox(
            width: double.maxFinite,
            child: contacts.isEmpty
                ? Text('connect.group.no_contacts'.tr())
                : ListView(shrinkWrap: true, children: [
                    for (final c in contacts)
                      CheckboxListTile(
                        key: Key('addable_${c.id}'),
                        value: picked.contains(c.id),
                        title: Text(c.displayName),
                        onChanged: (v) => setS(() => v == true ? picked.add(c.id) : picked.remove(c.id)),
                      ),
                  ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: Text('connect.common.cancel'.tr())),
            TextButton(key: const Key('addOk'), onPressed: () => Navigator.pop(ctx, picked), child: Text('connect.common.continue'.tr())),
          ],
        ),
      ),
    );
    if (ids != null && ids.isNotEmpty) await _run(() => widget.repository.addGroupMembers(widget.conversationId, ids.toList()));
  }

  Future<void> _leave() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('connect.chat.leave_title'.tr()),
        content: Text('connect.chat.leave_body'.tr()),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('connect.common.cancel'.tr())),
          TextButton(key: const Key('confirmLeave'), onPressed: () => Navigator.pop(ctx, true), child: Text('connect.chat.leave'.tr())),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await widget.repository.leaveGroup(widget.conversationId);
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (mounted) setState(() => _error = 'connect.group.owner_leave'.tr());
    }
  }

  String _roleLabel(ConnectRole r) => switch (r) {
    ConnectRole.owner => 'connect.group.role.owner'.tr(),
    ConnectRole.deputy => 'connect.group.role.deputy'.tr(),
    ConnectRole.member => 'connect.group.role.member'.tr(),
  };

  @override
  Widget build(BuildContext context) {
    final info = _info;
    final isOwner = info?.myRole == ConnectRole.owner;
    final caps = widget.repository.capabilities;
    final isOwnerCan = isOwner && caps.groupManage;
    final canManage = (info?.canManage ?? false) && caps.groupManage;
    final canMembers = canManage && caps.groupMembers;
    final canLink = (info?.canManage ?? false) && caps.groupInviteLink;
    return Scaffold(
      backgroundColor: ConnectStyle.surface,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0.5,
        title: Text('connect.group.title'.tr(), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: ConnectStyle.ink)),
      ),
      body: info == null
          ? Center(child: _error == null ? const CircularProgressIndicator(color: ConnectStyle.brand) : Text(_error!))
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Row(
                  children: [
                    ConnectAvatar(name: info.title, group: true, size: 56),
                    const SizedBox(width: 12),
                    Expanded(child: Text(info.title, key: const Key('groupTitle'), maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: ConnectStyle.ink))),
                    if (canManage)
                      IconButton(key: const Key('renameButton'), tooltip: 'connect.group.rename'.tr(), constraints: const BoxConstraints(minWidth: 48, minHeight: 48), icon: const Icon(LucideIcons.pencil), onPressed: _rename),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(child: Text('connect.group.members'.tr(args: {'n': info.members.length}), style: const TextStyle(fontWeight: FontWeight.w800, color: ConnectStyle.ink))),
                    if (canMembers) TextButton.icon(key: const Key('addMembersButton'), style: TextButton.styleFrom(minimumSize: const Size(48, 48)), onPressed: _addMembers, icon: const Icon(LucideIcons.userPlus, size: 18), label: Text('connect.group.add'.tr())),
                  ],
                ),
                for (final m in info.members)
                  Container(
                    key: Key('member_${m.id}'),
                    constraints: const BoxConstraints(minHeight: 56),
                    child: Row(
                      children: [
                        ConnectAvatar(name: m.displayName, size: 40),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(m.id == widget.selfId ? '${m.displayName} (${'connect.group.you'.tr()})' : m.displayName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
                              Text(_roleLabel(m.role), style: const TextStyle(fontSize: 12, color: ConnectStyle.muted)),
                            ],
                          ),
                        ),
                        if (isOwnerCan && m.id != widget.selfId && m.role != ConnectRole.owner)
                          TextButton(
                            key: Key('role_${m.id}'),
                            style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                            onPressed: () => _run(() => widget.repository.setGroupMemberRole(widget.conversationId, m.id, m.role == ConnectRole.deputy ? ConnectRole.member : ConnectRole.deputy)),
                            child: Text(m.role == ConnectRole.deputy ? 'connect.group.demote'.tr() : 'connect.group.promote'.tr()),
                          ),
                        if (isOwnerCan && m.id != widget.selfId && m.role != ConnectRole.owner)
                          IconButton(
                            key: Key('transfer_${m.id}'),
                            tooltip: 'connect.group.transfer'.tr(),
                            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                            icon: const Icon(LucideIcons.award),
                            onPressed: () => _run(() => widget.repository.transferGroupOwner(widget.conversationId, m.id)),
                          ),
                        if (canMembers && m.id != widget.selfId && m.role != ConnectRole.owner)
                          IconButton(
                            key: Key('remove_${m.id}'),
                            tooltip: 'connect.group.remove'.tr(),
                            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                            icon: const Icon(LucideIcons.userMinus, color: ConnectStyle.danger),
                            onPressed: () => _run(() => widget.repository.removeGroupMember(widget.conversationId, m.id)),
                          ),
                      ],
                    ),
                  ),
                if (canLink) ...[
                  const Divider(height: 28),
                  Text('connect.group.invite'.tr(), style: const TextStyle(fontWeight: FontWeight.w800, color: ConnectStyle.ink)),
                  const SizedBox(height: 8),
                  if (info.inviteLink != null) ...[
                    SelectableText(info.inviteLink!, key: const Key('groupInviteLink'), style: const TextStyle(fontSize: 12.5, color: ConnectStyle.muted)),
                    Wrap(
                      spacing: 8,
                      children: [
                        TextButton(style: TextButton.styleFrom(minimumSize: const Size(48, 48)), onPressed: () => Clipboard.setData(ClipboardData(text: info.inviteLink!)), child: Text('connect.invite.sheet.copy'.tr())),
                        TextButton(key: const Key('revokeLink'), style: TextButton.styleFrom(minimumSize: const Size(48, 48), foregroundColor: ConnectStyle.danger), onPressed: () => _run(() => widget.repository.revokeGroupInviteLink(widget.conversationId)), child: Text('connect.group.revoke'.tr())),
                      ],
                    ),
                  ] else
                    OutlinedButton(key: const Key('createLink'), style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)), onPressed: () => _run(() => widget.repository.createGroupInviteLink(widget.conversationId)), child: Text('connect.group.invite_create'.tr())),
                ],
                if (_error != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(_error!, key: const Key('groupError'), style: const TextStyle(color: ConnectStyle.danger, fontSize: 13))),
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  key: const Key('leaveGroupButton'),
                  style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(ConnectStyle.touch), foregroundColor: ConnectStyle.danger, side: const BorderSide(color: WebPalette.danger100Xfecaca), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                  icon: const Icon(LucideIcons.logOut, size: 20),
                  label: Text('connect.chat.leave'.tr()),
                  onPressed: _leave,
                ),
              ],
            ),
    );
  }
}
