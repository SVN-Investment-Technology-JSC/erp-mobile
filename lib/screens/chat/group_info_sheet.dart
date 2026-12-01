import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/chat_models.dart';
import '../../providers/chat_provider.dart';
import '../../services/chat_service.dart';
import '../../theme/colors.dart';
import '../../utils/user_resolver.dart';
import '../../widgets/user_avatar.dart';

/// Sheet quản lý thông tin nhóm chat (đồng bộ với modal "Thông tin nhóm" trên Web + ảnh đại diện).
class GroupInfoSheet extends StatefulWidget {
  final String conversationId;
  final String initialTitle;
  final List<ChatMember> members;
  final List<String> fallbackMemberIds;
  final String myUserId;
  final ValueChanged<String> onRenamed;
  final VoidCallback onMembersChanged;
  final VoidCallback onLeftGroup;

  const GroupInfoSheet({
    super.key,
    required this.conversationId,
    required this.initialTitle,
    required this.members,
    required this.fallbackMemberIds,
    required this.myUserId,
    required this.onRenamed,
    required this.onMembersChanged,
    required this.onLeftGroup,
  });

  @override
  State<GroupInfoSheet> createState() => _GroupInfoSheetState();
}

class _GroupInfoSheetState extends State<GroupInfoSheet> {
  final ChatService _chatService = ChatService();
  late final TextEditingController _titleController;
  late List<String> _memberIds;
  bool _isRenaming = false;
  bool _isMutating = false;

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController(text: widget.initialTitle);
    final ids = widget.members.isNotEmpty
        ? widget.members.map((m) => m.userId).where((id) => id.isNotEmpty).toList()
        : List<String>.from(widget.fallbackMemberIds);
    // Đưa chính mình lên đầu danh sách giống Web
    ids.sort((a, b) {
      final aMe = a.toLowerCase() == widget.myUserId.toLowerCase();
      final bMe = b.toLowerCase() == widget.myUserId.toLowerCase();
      if (aMe && !bMe) return -1;
      if (!aMe && bMe) return 1;
      return 0;
    });
    _memberIds = ids;
  }

  @override
  void dispose() {
    _titleController.dispose();
    super.dispose();
  }

  String _resolveName(String userId, ChatProvider chatProvider) {
    final p = chatProvider.personById(userId);
    if (p != null && p.fullName.isNotEmpty && p.fullName != 'Người dùng') {
      return p.fullName;
    }
    final resolved = UserResolver.resolveName(userId, fallback: '');
    if (resolved.isNotEmpty && resolved != '—' && !UserResolver.isUuid(resolved)) {
      return resolved;
    }
    return 'Người dùng';
  }

  Future<void> _renameGroup() async {
    final newTitle = _titleController.text.trim();
    if (newTitle.isEmpty || newTitle == widget.initialTitle) return;
    setState(() => _isRenaming = true);
    final ok = await _chatService.renameGroup(widget.conversationId, newTitle);
    if (!mounted) return;
    setState(() => _isRenaming = false);
    if (ok) {
      widget.onRenamed(newTitle);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Đã đổi tên nhóm thành "$newTitle"'),
          backgroundColor: AppColors.emerald,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Không thể đổi tên nhóm. Vui lòng thử lại.'),
          backgroundColor: Colors.redAccent,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _openAddMembersDialog(ChatProvider chatProvider) async {
    final existingLower = _memberIds.map((e) => e.toLowerCase()).toSet();
    final available = chatProvider.people
        .where((p) => !existingLower.contains(p.id.toLowerCase()))
        .toList(growable: false);

    if (available.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Tất cả nhân sự đã có trong nhóm này.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final addedIds = await showDialog<List<String>>(
      context: context,
      builder: (_) => _AddMembersDialog(people: available),
    );
    if (addedIds == null || addedIds.isEmpty || !mounted) return;

    setState(() => _isMutating = true);
    final ok = await _chatService.addGroupMembers(widget.conversationId, addedIds);
    if (!mounted) return;
    setState(() => _isMutating = false);

    if (ok) {
      setState(() {
        for (final id in addedIds) {
          if (!_memberIds.any((m) => m.toLowerCase() == id.toLowerCase())) {
            _memberIds.add(id);
          }
        }
      });
      widget.onMembersChanged();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Đã thêm ${addedIds.length} thành viên vào nhóm'),
          backgroundColor: AppColors.emerald,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Không thể thêm thành viên. Vui lòng thử lại.'),
          backgroundColor: Colors.redAccent,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _removeMember(String userId, String name) async {
    setState(() => _isMutating = true);
    final ok = await _chatService.removeGroupMember(widget.conversationId, userId);
    if (!mounted) return;
    setState(() => _isMutating = false);

    if (ok) {
      setState(() {
        _memberIds.removeWhere((id) => id.toLowerCase() == userId.toLowerCase());
      });
      widget.onMembersChanged();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Không thể xóa $name khỏi nhóm.'),
          backgroundColor: Colors.redAccent,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _leaveGroup() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Rời khỏi nhóm?', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        content: Text('Bạn có chắc muốn rời khỏi nhóm "${_titleController.text.trim()}" không?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Hủy')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent, foregroundColor: Colors.white),
            child: const Text('Rời nhóm'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;

    setState(() => _isMutating = true);
    final ok = await _chatService.leaveGroup(widget.conversationId);
    if (!mounted) return;
    setState(() => _isMutating = false);

    if (ok) {
      Navigator.of(context).pop();
      widget.onLeftGroup();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Không thể rời nhóm. Vui lòng thử lại.'),
          backgroundColor: Colors.redAccent,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final chatProvider = context.read<ChatProvider>();
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: SafeArea(
        top: false,
        child: Container(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.85),
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Drag handle
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFCBD5E1),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),

              // Header with Group Avatar & Title
              Row(
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(colors: [Color(0xFF6366F1), Color(0xFF4F46E5)]),
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: const Icon(Icons.group_rounded, color: Colors.white, size: 24),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Thông tin nhóm',
                          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: Color(0xFF0F172A)),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${_memberIds.length} thành viên',
                          style: const TextStyle(fontSize: 12.5, color: Color(0xFF64748B)),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, color: Color(0xFF64748B)),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),

              const SizedBox(height: 16),

              // Tên nhóm + Đổi tên
              const Text(
                'Tên nhóm',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _titleController,
                      decoration: InputDecoration(
                        hintText: 'Nhập tên nhóm...',
                        isDense: true,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton(
                    onPressed: _isRenaming ? null : _renameGroup,
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      side: const BorderSide(color: Color(0xFFCBD5E1)),
                    ),
                    child: _isRenaming
                        ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Text('Đổi tên', style: TextStyle(fontWeight: FontWeight.w600, color: Color(0xFF0F172A))),
                  ),
                ],
              ),

              const SizedBox(height: 18),

              // Thành viên + Thêm người
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Thành viên',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                  ),
                  TextButton.icon(
                    onPressed: _isMutating ? null : () => _openAddMembersDialog(chatProvider),
                    icon: const Icon(Icons.person_add_alt_1_rounded, size: 16),
                    label: const Text('Thêm người', style: TextStyle(fontWeight: FontWeight.w600)),
                    style: TextButton.styleFrom(
                      foregroundColor: const Color(0xFF2563EB),
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),

              // Danh sách thành viên với ảnh đại diện tròn
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: _memberIds.length,
                  separatorBuilder: (_, _) => const Divider(height: 1, color: Color(0xFFF1F5F9)),
                  itemBuilder: (context, index) {
                    final uid = _memberIds[index];
                    final isMe = uid.toLowerCase() == widget.myUserId.toLowerCase();
                    final name = _resolveName(uid, chatProvider);
                    final person = chatProvider.personById(uid);

                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Row(
                        children: [
                          UserAvatar(
                            userId: uid,
                            name: name,
                            size: 38,
                            fontSize: 13,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  isMe ? '$name (bạn)' : name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: Color(0xFF0F172A),
                                  ),
                                ),
                                if (person != null && person.email.isNotEmpty)
                                  Text(
                                    person.email,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
                                  ),
                              ],
                            ),
                          ),
                          if (!isMe)
                            IconButton(
                              icon: const Icon(Icons.person_remove_outlined, size: 19, color: Colors.redAccent),
                              tooltip: 'Xóa khỏi nhóm',
                              onPressed: _isMutating ? null : () => _removeMember(uid, name),
                            ),
                        ],
                      ),
                    );
                  },
                ),
              ),

              const SizedBox(height: 14),

              // Footer actions: Rời nhóm + Xong
              Row(
                children: [
                  OutlinedButton(
                    onPressed: _isMutating ? null : _leaveGroup,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.redAccent,
                      side: const BorderSide(color: Color(0xFFFECACA)),
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    child: const Text('Rời nhóm', style: TextStyle(fontWeight: FontWeight.w600)),
                  ),
                  const Spacer(),
                  ElevatedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF2563EB),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 11),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    child: const Text('Xong', style: TextStyle(fontWeight: FontWeight.w600)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AddMembersDialog extends StatefulWidget {
  final List<ChatPerson> people;

  const _AddMembersDialog({required this.people});

  @override
  State<_AddMembersDialog> createState() => _AddMembersDialogState();
}

class _AddMembersDialogState extends State<_AddMembersDialog> {
  final TextEditingController _searchController = TextEditingController();
  final Set<String> _selectedIds = {};
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final q = _query.toLowerCase();
    final filtered = q.isEmpty
        ? widget.people
        : widget.people
            .where((p) => p.fullName.toLowerCase().contains(q) || p.email.toLowerCase().contains(q))
            .toList(growable: false);
    final allSelected = filtered.isNotEmpty && filtered.every((p) => _selectedIds.contains(p.id));

    return AlertDialog(
      title: const Text('Thêm thành viên', style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.bold)),
      content: SizedBox(
        width: double.maxFinite,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Đã chọn ${_selectedIds.length}/${widget.people.length}',
                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Color(0xFF475569)),
                ),
                if (filtered.isNotEmpty)
                  TextButton(
                    onPressed: () {
                      setState(() {
                        if (allSelected) {
                          for (final p in filtered) {
                            _selectedIds.remove(p.id);
                          }
                        } else {
                          for (final p in filtered) {
                            _selectedIds.add(p.id);
                          }
                        }
                      });
                    },
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      foregroundColor: AppColors.emerald,
                    ),
                    child: Text(allSelected ? 'Bỏ chọn tất cả' : 'Chọn tất cả',
                        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Container(
              height: 38,
              decoration: BoxDecoration(color: const Color(0xFFF1F5F9), borderRadius: BorderRadius.circular(10)),
              child: TextField(
                controller: _searchController,
                onChanged: (v) => setState(() => _query = v.trim()),
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search, size: 18, color: Color(0xFF94A3B8)),
                  suffixIcon: _query.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear, size: 16, color: Color(0xFF94A3B8)),
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _query = '');
                          },
                        )
                      : null,
                  hintText: 'Tìm theo tên hoặc email...',
                  hintStyle: const TextStyle(fontSize: 12.5, color: Color(0xFF94A3B8)),
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(vertical: 9),
                ),
              ),
            ),
            const SizedBox(height: 8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 240),
              child: filtered.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.symmetric(vertical: 20),
                      child: Text('Không tìm thấy nhân sự phù hợp', style: TextStyle(color: Color(0xFF94A3B8))),
                    )
                  : Scrollbar(
                      child: ListView.builder(
                        shrinkWrap: true,
                        itemCount: filtered.length,
                        itemBuilder: (ctx, i) {
                          final p = filtered[i];
                          return CheckboxListTile(
                            value: _selectedIds.contains(p.id),
                            activeColor: AppColors.emerald,
                            onChanged: (val) {
                              setState(() {
                                if (val == true) {
                                  _selectedIds.add(p.id);
                                } else {
                                  _selectedIds.remove(p.id);
                                }
                              });
                            },
                            title: Text(p.fullName, style: const TextStyle(fontSize: 13.5)),
                            subtitle: Text(p.email, style: const TextStyle(fontSize: 11.5)),
                            secondary: UserAvatar(userId: p.id, name: p.fullName, size: 28, fontSize: 11),
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                          );
                        },
                      ),
                    ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Hủy')),
        ElevatedButton(
          onPressed: _selectedIds.isEmpty ? null : () => Navigator.pop(context, _selectedIds.toList()),
          style: ElevatedButton.styleFrom(backgroundColor: AppColors.emerald, foregroundColor: Colors.white),
          child: const Text('Thêm'),
        ),
      ],
    );
  }
}
