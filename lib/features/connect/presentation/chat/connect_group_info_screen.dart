import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../domain/connect_models.dart';
import '../../domain/connect_repositories.dart';
import '../../../chat/presentation/widgets/components/chat_info_kit.dart';
import '../connect_style.dart';
import 'connect_shared_media.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Thông tin nhóm của kênh khách, có VAI TRÒ như nhóm chat nội bộ: trưởng nhóm / phó nhóm / thành viên.
/// - Trưởng & phó: đổi tên, thêm/bớt thành viên, tạo/thu hồi link mời nhóm. Chỉ trưởng nhóm: bổ nhiệm/gỡ phó nhóm.
/// - Mọi người: xem thành viên (chỉ TÊN HIỂN THỊ, không có số điện thoại), rời nhóm (trưởng nhóm phải nhường quyền trước).
/// Dựng bằng khối giao diện của "Thông tin hội thoại" chat nội bộ (`chat_info_kit.dart`) để hai bên giống nhau; thêm mục Ảnh/Video, Tệp, Liên kết.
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
    if (info == null) {
      return ChatInfoScaffold(
        title: 'connect.group.title'.tr(),
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 48),
            child: _error == null ? const CircularProgressIndicator(color: ConnectStyle.brand) : Text(_error!),
          ),
        ],
      );
    }
    final isOwner = info.myRole == ConnectRole.owner;
    final caps = widget.repository.capabilities;
    final isOwnerCan = isOwner && caps.groupManage;
    final canManage = info.canManage && caps.groupManage;
    final canMembers = canManage && caps.groupMembers;
    final canLink = info.canManage && caps.groupInviteLink;
    return ChatInfoScaffold(
      title: 'connect.group.title'.tr(),
      children: [
        ChatInfoHero(
          avatar: ConnectAvatar(name: info.title, group: true, size: 84),
          title: info.title,
          titleTextKey: const Key('groupTitle'),
          titleKey: canManage ? const Key('renameButton') : null,
          titleEditable: canManage,
          onTitleTap: canManage ? _rename : null,
          subtitle: 'connect.group.members'.tr(args: {'n': info.members.length}),
        ),
        if (canMembers) ...[
          const SizedBox(height: 18),
          ChatInfoQuickActions(
            children: [
              ChatInfoQuickAction(key: const Key('addMembersButton'), icon: LucideIcons.userPlus, label: 'connect.group.add'.tr(), onTap: _addMembers),
            ],
          ),
        ],
        const SizedBox(height: 22),

        // Thành viên + vai trò (như "Thành viên nhóm" của chat nội bộ): chỉ TÊN HIỂN THỊ, không số điện thoại.
        ChatInfoCollapsible(
          toggleKey: const Key('groupMembers-toggle'),
          title: '${'connect.inbox.members'.tr()} (${info.members.length})',
          children: [for (final m in info.members) _memberTile(m, isOwnerCan: isOwnerCan, canMembers: canMembers)],
        ),

        if (canLink) ...[
          const SizedBox(height: 14),
          ChatInfoCollapsible(
            toggleKey: const Key('groupInvite-toggle'),
            title: 'connect.group.invite'.tr(),
            children: [
              if (info.inviteLink != null) ...[
                _linkTile(info.inviteLink!),
                ChatInfoTile(
                  key: const Key('revokeLink'),
                  icon: LucideIcons.unlink,
                  title: 'connect.group.revoke'.tr(),
                  isDanger: true,
                  showChevron: false,
                  onTap: () => _run(() => widget.repository.revokeGroupInviteLink(widget.conversationId)),
                ),
              ] else
                ChatInfoTile(
                  key: const Key('createLink'),
                  icon: LucideIcons.link2,
                  title: 'connect.group.invite_create'.tr(),
                  onTap: () => _run(() => widget.repository.createGroupInviteLink(widget.conversationId)),
                ),
            ],
          ),
        ],
        const SizedBox(height: 14),

        // Ảnh/Video, Tệp, Liên kết
        ConnectSharedMediaCard(repository: widget.repository, conversationId: widget.conversationId, isGroup: true, people: info.members),

        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(_error!, key: const Key('groupError'), style: const TextStyle(color: ConnectStyle.danger, fontSize: 13)),
          ),
        const SizedBox(height: 18),

        // Vùng nguy hiểm (như "Rời nhóm" của chat nội bộ)
        ChatInfoCard(
          children: [
            ChatInfoTile(
              key: const Key('leaveGroupButton'),
              icon: LucideIcons.logOut,
              title: 'connect.chat.leave'.tr(),
              isDanger: true,
              showChevron: false,
              onTap: _leave,
            ),
          ],
        ),
      ],
    );
  }

  Widget _memberTile(ConnectParticipant m, {required bool isOwnerCan, required bool canMembers}) {
    final other = m.id != widget.selfId && m.role != ConnectRole.owner;
    return ChatInfoTile(
      key: Key('member_${m.id}'),
      leading: ConnectAvatar(name: m.displayName, size: 36),
      title: m.id == widget.selfId ? '${m.displayName} (${'connect.group.you'.tr()})' : m.displayName,
      subtitle: _roleLabel(m.role),
      showChevron: false,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isOwnerCan && other)
            TextButton(
              key: Key('role_${m.id}'),
              style: TextButton.styleFrom(minimumSize: const Size(48, 44), padding: const EdgeInsets.symmetric(horizontal: 6)),
              onPressed: () => _run(() => widget.repository.setGroupMemberRole(widget.conversationId, m.id, m.role == ConnectRole.deputy ? ConnectRole.member : ConnectRole.deputy)),
              child: Text(m.role == ConnectRole.deputy ? 'connect.group.demote'.tr() : 'connect.group.promote'.tr()),
            ),
          if (isOwnerCan && other)
            IconButton(
              key: Key('transfer_${m.id}'),
              tooltip: 'connect.group.transfer'.tr(),
              constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
              icon: const Icon(LucideIcons.award, size: 20, color: WebPalette.neutral700),
              onPressed: () => _run(() => widget.repository.transferGroupOwner(widget.conversationId, m.id)),
            ),
          if (canMembers && other)
            IconButton(
              key: Key('remove_${m.id}'),
              tooltip: 'connect.group.remove'.tr(),
              constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
              icon: const Icon(LucideIcons.userMinus, size: 20, color: Colors.redAccent),
              onPressed: () => _run(() => widget.repository.removeGroupMember(widget.conversationId, m.id)),
            ),
        ],
      ),
    );
  }

  /// Dòng link mời như "Link tham gia nhóm" của chat nội bộ: biểu tượng, link (chọn được) và nút sao chép.
  Widget _linkTile(String link) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 8, 4, 8),
      child: Row(
        children: [
          const Icon(LucideIcons.link2, size: 22, color: WebPalette.neutral700),
          const SizedBox(width: 14),
          Expanded(child: SelectableText(link, key: const Key('groupInviteLink'), maxLines: 2, style: const TextStyle(fontSize: 12.5, color: WebPalette.info500))),
          IconButton(
            key: const Key('copyInviteLink'),
            icon: const Icon(LucideIcons.copy, size: 19),
            tooltip: 'connect.invite.sheet.copy'.tr(),
            onPressed: () => Clipboard.setData(ClipboardData(text: link)),
          ),
        ],
      ),
    );
  }
}
