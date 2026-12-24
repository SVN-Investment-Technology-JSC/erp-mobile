import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../../../core/theme/text_scale.dart';
import '../../../../../core/utils/user_resolver.dart';
import '../../../../../shared/widgets/user_avatar.dart';
import '../../../data/models/chat_group_models.dart';
import '../../../data/services/chat_group_service.dart';
import '../../../data/services/chat_service.dart';
import '../../../domain/chat_group_logic.dart';
import '../../providers/chat_provider.dart';
import '../../thread/chat_names.dart';
import '../../thread/chat_search_rank.dart';
import '../components/chat_search_clear_button.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

/// Màn "Thành viên nhóm" (như Zalo): tìm thành viên, nhãn Trưởng nhóm/Phó nhóm, thêm, mời ra theo cấp bậc,
/// bổ nhiệm/gỡ phó nhóm và nhường trưởng nhóm (trưởng nhóm), mở chat 1-1.
class GroupMembersScreen extends StatefulWidget {
  final String conversationId;
  final String myUserId;
  final ChatGroupInfo info;
  final List<String> fallbackMemberIds;

  /// Thêm thành viên (mở hộp chọn người ở màn thông tin); sau khi xong màn này tải lại danh sách.
  final Future<void> Function() onAdd;
  final void Function(ChatGroupInfo info) onInfoChanged;
  final Future<void> Function(String userId, String name) onOpenDirect;

  /// Nhóm chung toàn công ty: vai trò hiệu lực của mình do máy chủ báo ở `myRole` của cuộc (người có quyền quản lý cuộc chung = phó nhóm).
  final bool companyWide;
  final String? conversationRole;

  const GroupMembersScreen({
    super.key,
    required this.conversationId,
    required this.myUserId,
    required this.info,
    required this.fallbackMemberIds,
    required this.onAdd,
    required this.onInfoChanged,
    required this.onOpenDirect,
    this.companyWide = false,
    this.conversationRole,
  });

  @override
  State<GroupMembersScreen> createState() => _GroupMembersScreenState();
}

class _GroupMembersScreenState extends State<GroupMembersScreen> {
  final _service = ChatGroupService.instance;
  final _search = TextEditingController();
  final _searchFocus = FocusNode();
  late ChatGroupInfo _info = widget.info;
  String _query = '';
  bool _busy = false;

  String get _myRole =>
      chatEffectiveRole(listedRole: _info.roleOf(widget.myUserId), conversationRole: widget.conversationRole, companyWide: widget.companyWide) ??
      'member';

  @override
  void dispose() {
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  String _name(String userId, ChatProvider chat) {
    final p = chat.personById(userId);
    if (p != null && p.fullName.isNotEmpty && p.fullName != 'Người dùng') return ChatNames.name(userId, personName: p.fullName);
    final resolved = UserResolver.resolveName(userId, fallback: '');
    return resolved.isNotEmpty && resolved != '—' && !UserResolver.isUuid(resolved) ? resolved : 'Người dùng';
  }

  List<ChatGroupMember> get _members {
    if (_info.members.isNotEmpty) return _info.members;
    return [for (final id in widget.fallbackMemberIds) ChatGroupMember(userId: id)];
  }

  Future<void> _run(Future<GroupResult<ChatGroupInfo>> Function() action, String done) async {
    if (_busy) return;
    setState(() => _busy = true);
    final res = await action();
    if (!mounted) return;
    setState(() => _busy = false);
    if (res.ok && res.data != null) {
      setState(() => _info = res.data!);
      widget.onInfoChanged(res.data!);
      _snack(done);
    } else {
      _snack(res.error ?? 'Không thực hiện được.', error: true);
    }
  }

  void _snack(String text, {bool error = false}) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(text), backgroundColor: error ? Colors.redAccent : null, behavior: SnackBarBehavior.floating));
  }

  Future<bool> _confirm(String title, String action, {bool danger = false}) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Hủy')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: danger ? Colors.redAccent : null,
              foregroundColor: danger ? Colors.white : null,
            ),
            child: Text(action),
          ),
        ],
      ),
    );
    return ok == true;
  }

  Future<void> _removeMember(String userId, String name) async {
    if (!await _confirm('Mời $name ra khỏi nhóm?', 'Mời ra', danger: true)) return;
    if (!mounted) return;
    setState(() => _busy = true);
    final ok = await ChatService().removeGroupMember(widget.conversationId, userId);
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok) return _snack('Không thể mời thành viên ra khỏi nhóm.', error: true);
    final fresh = await _service.info(widget.conversationId);
    if (!mounted) return;
    if (fresh.ok && fresh.data != null) {
      setState(() => _info = fresh.data!);
      widget.onInfoChanged(fresh.data!);
    }
    _snack('Đã mời $name ra khỏi nhóm');
  }

  Future<void> _onMenu(String action, ChatGroupMember member, String name) async {
    switch (action) {
      case 'chat':
        await widget.onOpenDirect(member.userId, name);
      case 'deputy':
        await _run(() => _service.setRole(widget.conversationId, member.userId, 'deputy'), 'Đã bổ nhiệm $name làm phó nhóm');
      case 'member':
        await _run(() => _service.setRole(widget.conversationId, member.userId, 'member'), 'Đã gỡ vai trò phó nhóm của $name');
      case 'owner':
        if (!await _confirm('Nhường quyền trưởng nhóm cho $name?', 'Nhường quyền')) return;
        await _run(() => _service.transferOwner(widget.conversationId, member.userId), 'Đã nhường quyền trưởng nhóm cho $name');
      case 'remove':
        await _removeMember(member.userId, name);
    }
  }

  @override
  Widget build(BuildContext context) {
    final chat = context.watch<ChatProvider>();
    final all = _members;
    final me = widget.myUserId.toLowerCase();
    final sorted = [...all]
      ..sort((a, b) {
        final byRole = chatRoleRank(a.role).compareTo(chatRoleRank(b.role));
        if (byRole != 0) return byRole;
        if (a.userId.toLowerCase() == me) return -1;
        if (b.userId.toLowerCase() == me) return 1;
        return _name(a.userId, chat).toLowerCase().compareTo(_name(b.userId, chat).toLowerCase());
      });
    final shown = rankedSearch<ChatGroupMember>(sorted, _query, names: (m) => [ChatNames.searchText(m.userId, _name(m.userId, chat))]);

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: WebPalette.neutral900,
        elevation: 0,
        centerTitle: true,
        title: Text('Thành viên (${all.length})', style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700)),
        actions: [
          TextButton(
            onPressed: _busy
                ? null
                : () async {
                    await widget.onAdd();
                    final fresh = await _service.info(widget.conversationId);
                    if (mounted && fresh.ok && fresh.data != null) setState(() => _info = fresh.data!);
                  },
            child: const Text(
              'Thêm',
              style: TextStyle(fontWeight: FontWeight.w600, color: WebPalette.info500),
            ),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: WebPalette.neutral100),
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
            child: Container(
              height: scaledExtent(context, 40),
              decoration: BoxDecoration(color: WebPalette.neutral100, borderRadius: BorderRadius.circular(10)),
              child: TextField(
                key: const Key('groupMembersSearch'),
                controller: _search,
                focusNode: _searchFocus,
                onChanged: (v) => setState(() => _query = v.trim()),
                decoration: InputDecoration(
                  prefixIcon: const Icon(LucideIcons.search, size: 18, color: WebPalette.neutral400),
                  suffixIcon: _query.isNotEmpty
                      ? ChatSearchClearButton(controller: _search, focusNode: _searchFocus, onCleared: () => setState(() => _query = ''))
                      : null,
                  hintText: 'Tìm thành viên',
                  hintStyle: const TextStyle(fontSize: 13, color: WebPalette.neutral400),
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(vertical: 10),
                ),
              ),
            ),
          ),
          if (_busy) const LinearProgressIndicator(minHeight: 2),
          Expanded(
            child: shown.isEmpty
                ? const Center(
                    child: Text('Không tìm thấy thành viên', style: TextStyle(color: WebPalette.neutral400)),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    itemCount: shown.length,
                    separatorBuilder: (_, _) => const Divider(height: 1, indent: 68, color: WebPalette.neutral100),
                    itemBuilder: (_, index) {
                      final member = shown[index];
                      final isMe = member.userId.toLowerCase() == me;
                      final name = _name(member.userId, chat);
                      final label = chatRoleLabel(member.role);
                      final actions = <(String, String, bool)>[
                        if (!isMe) ('chat', 'Nhắn tin', false),
                        if (_myRole == 'owner' && !isMe && member.role == 'member') ('deputy', 'Bổ nhiệm làm phó nhóm', false),
                        if (_myRole == 'owner' && !isMe && member.role == 'deputy') ('member', 'Gỡ vai trò phó nhóm', false),
                        if (_myRole == 'owner' && !isMe) ('owner', 'Nhường quyền trưởng nhóm', false),
                        if (!isMe && chatMayRemove(_myRole, member.role)) ('remove', 'Mời ra khỏi nhóm', true),
                      ];
                      return ListTile(
                        key: Key('groupMember-${member.userId}'),
                        leading: UserAvatar(userId: member.userId, name: name, size: 42, fontSize: 14),
                        title: Text(
                          isMe ? '$name (bạn)' : name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: WebPalette.neutral900),
                        ),
                        subtitle: label == null
                            ? null
                            : Text(
                                label,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: member.role == 'owner' ? WebPalette.warning600Xd97706 : WebPalette.info500,
                                ),
                              ),
                        trailing: actions.isEmpty
                            ? null
                            : PopupMenuButton<String>(
                                key: Key('groupMemberMenu-${member.userId}'),
                                icon: BrandSlotIcon.lucide(MobileIconSlots.chatGroupMemberMenu, LucideIcons.ellipsis, color: WebPalette.neutral500),
                                onSelected: (value) => _onMenu(value, member, name),
                                itemBuilder: (_) => [
                                  for (final (id, text, danger) in actions)
                                    PopupMenuItem(
                                      value: id,
                                      child: Text(text, style: TextStyle(color: danger ? Colors.redAccent : null)),
                                    ),
                                ],
                              ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
