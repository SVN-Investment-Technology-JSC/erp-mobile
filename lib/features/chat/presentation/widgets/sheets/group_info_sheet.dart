import 'dart:typed_data';
import '../components/chat_search_clear_button.dart';
import '../../thread/chat_names.dart';
import '../../thread/chat_search_rank.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../data/models/chat_models.dart';
import '../../providers/chat_provider.dart';
import '../../../data/services/chat_service.dart';
import '../../../../../core/theme/colors.dart';
import '../../../../../core/utils/avatar_image.dart';
import '../../../../../core/utils/user_resolver.dart';
import '../../../../../shared/widgets/avatar_crop_screen.dart';
import '../../../../../shared/widgets/user_avatar.dart';
import '../components/chat_attachment_widgets.dart';
import 'chat_reminders_sheet.dart';
import '../../screens/chat_shared_media_screen.dart';
import '../../../../../core/theme/text_scale.dart';

/// Màn hình Thông tin hội thoại phong cách Messenger (toàn màn hình, card nhóm gọn gàng).
/// Hỗ trợ cả Nhóm chat, Chat 1-1 và Kênh công ty.
class GroupInfoSheet extends StatefulWidget {
  final String conversationId;
  final String initialTitle;
  final List<ChatMember> members;
  final List<String> fallbackMemberIds;
  final String myUserId;
  final ChatConversation? conversation;
  final ValueChanged<String> onRenamed;
  final VoidCallback onMembersChanged;
  final VoidCallback onLeftGroup;
  final VoidCallback? onHistoryCleared;
  final ValueChanged<ChatConversation>? onConversationUpdated;

  const GroupInfoSheet({
    super.key,
    required this.conversationId,
    required this.initialTitle,
    required this.members,
    required this.fallbackMemberIds,
    required this.myUserId,
    this.conversation,
    required this.onRenamed,
    required this.onMembersChanged,
    required this.onLeftGroup,
    this.onHistoryCleared,
    this.onConversationUpdated,
  });

  @override
  State<GroupInfoSheet> createState() => _GroupInfoSheetState();
}

class _GroupInfoSheetState extends State<GroupInfoSheet> {
  final ChatService _chatService = ChatService();
  late List<String> _memberIds;
  late String _title;
  bool _isMutating = false;
  late bool _muted;
  ChatConversation? _conv;

  bool get _isGroup => (_conv?.kind ?? 'group') == 'group';
  /// Trưởng nhóm (`myRole == 'owner'`); chưa biết vai (màn cũ không truyền cuộc trò chuyện) thì để máy chủ quyết.
  bool get _canRemoveMembers => _isGroup && (_conv == null || _conv!.myRole == null || _conv!.myRole == 'owner');
  bool get _canEditMeta => _isGroup || (_conv?.kind == 'company' && (_conv?.canManage ?? false));

  @override
  void initState() {
    super.initState();
    _conv = widget.conversation;
    _muted = _conv?.muted ?? false;
    _title = widget.initialTitle;
    final ids = widget.members.isNotEmpty
        ? widget.members.map((m) => m.userId).where((id) => id.isNotEmpty).toList()
        : List<String>.from(widget.fallbackMemberIds);
    ids.sort((a, b) {
      final aMe = a.toLowerCase() == widget.myUserId.toLowerCase();
      final bMe = b.toLowerCase() == widget.myUserId.toLowerCase();
      if (aMe && !bMe) return -1;
      if (!aMe && bMe) return 1;
      return 0;
    });
    _memberIds = ids;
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

  Future<void> _openRenameDialog() async {
    final newTitle = await showDialog<String>(
      context: context,
      builder: (_) => _RenameGroupDialog(initialTitle: _title),
    );
    if (newTitle == null || newTitle.isEmpty || newTitle == _title || !mounted) return;
    setState(() => _isMutating = true);
    final ok = await _chatService.renameGroup(widget.conversationId, newTitle);
    if (!mounted) return;
    setState(() => _isMutating = false);
    if (ok) {
      setState(() => _title = newTitle);
      widget.onRenamed(newTitle);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Đã đổi tên nhóm thành "$newTitle"'), behavior: SnackBarBehavior.floating));
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Không thể đổi tên nhóm'),
          backgroundColor: Colors.redAccent,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _toggleMute(ChatProvider chatProvider) async {
    final next = !_muted;
    setState(() => _muted = next);
    final ok = await chatProvider.setMuted(widget.conversationId, next);
    if (!mounted) return;
    if (!ok) {
      setState(() => _muted = !next);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Không thể cập nhật thông báo'), behavior: SnackBarBehavior.floating),
      );
    }
  }

  Future<void> _pickAndChangeGroupAvatar(ChatProvider chatProvider) async {
    if (_isMutating) return;
    try {
      final files = await FilePicker.pickFiles(type: FileType.image);
      if (files.isEmpty || !mounted) return;
      final source = await files.first.readAsBytes();
      if (source.isEmpty || !mounted) return;

      // Mở màn hình cắt ảnh tròn giống đổi ảnh đại diện tài khoản (kéo, chụm phóng to/thu nhỏ)
      final crop = await showAvatarCropScreen(context, source);
      if (crop == null || !mounted) return;

      setState(() => _isMutating = true);

      // Cắt vuông 512px & nén JPEG chuẩn ≤ 1 MB (tránh 400 từ HEIC hoặc ảnh quá lớn)
      final Uint8List bytes;
      try {
        bytes = await prepareAvatarImage(source, crop: crop);
      } on AvatarImageException catch (e) {
        if (!mounted) return;
        setState(() => _isMutating = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Không thể xử lý ảnh (${e.code}). Vui lòng chọn ảnh khác.'),
            backgroundColor: Colors.redAccent,
            behavior: SnackBarBehavior.floating,
          ),
        );
        return;
      }

      final uploaded = await _chatService.uploadAttachment(
        conversationId: widget.conversationId,
        bytes: bytes,
        fileName: 'group-avatar.jpg',
        contentType: 'image/jpeg',
      );
      if (!mounted) return;
      if (uploaded == null) {
        setState(() => _isMutating = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Không thể tải ảnh lên. Vui lòng thử lại.'),
            backgroundColor: Colors.redAccent,
            behavior: SnackBarBehavior.floating,
          ),
        );
        return;
      }
      await _handleSetGroupAvatar(chatProvider, uploaded.id);
    } catch (e) {
      if (mounted) {
        setState(() => _isMutating = false);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Lỗi chọn ảnh: $e'), behavior: SnackBarBehavior.floating));
      }
    }
  }

  Future<void> _handleSetGroupAvatar(ChatProvider chatProvider, String attachmentId) async {
    setState(() => _isMutating = true);
    final updated = await chatProvider.setGroupAvatar(widget.conversationId, attachmentId);
    if (!mounted) return;
    setState(() {
      _isMutating = false;
      if (updated != null) _conv = updated;
    });
    if (updated != null) {
      widget.onConversationUpdated?.call(updated);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Đã cập nhật ảnh đại diện nhóm'), behavior: SnackBarBehavior.floating),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Không thể đặt ảnh đại diện nhóm'),
          backgroundColor: Colors.redAccent,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _handleRemoveGroupAvatar(ChatProvider chatProvider) async {
    setState(() => _isMutating = true);
    final updated = await chatProvider.removeGroupAvatar(widget.conversationId);
    if (!mounted) return;
    setState(() {
      _isMutating = false;
      if (updated != null) _conv = updated;
    });
    if (updated != null) {
      widget.onConversationUpdated?.call(updated);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Đã gỡ ảnh đại diện nhóm'), behavior: SnackBarBehavior.floating));
    }
  }

  Future<void> _openAddMembersDialog(ChatProvider chatProvider) async {
    final existingLower = _memberIds.map((e) => e.toLowerCase()).toSet();
    final available = chatProvider.people
        .where((p) => !existingLower.contains(p.id.toLowerCase()))
        .toList(growable: false);

    if (available.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Tất cả nhân sự đã có trong nhóm này'), behavior: SnackBarBehavior.floating),
      );
      return;
    }

    final selectedIds = await showDialog<List<String>>(
      context: context,
      builder: (_) => _AddMembersDialog(people: available),
    );
    if (selectedIds == null || selectedIds.isEmpty || !mounted) return;

    setState(() => _isMutating = true);
    final ok = await _chatService.addGroupMembers(widget.conversationId, selectedIds);
    if (!mounted) return;
    setState(() => _isMutating = false);
    if (ok) {
      setState(() {
        for (final id in selectedIds) {
          if (!_memberIds.any((m) => m.toLowerCase() == id.toLowerCase())) {
            _memberIds.add(id);
          }
        }
      });
      widget.onMembersChanged();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Đã thêm ${selectedIds.length} thành viên vào nhóm'),
          backgroundColor: AppColors.emerald,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Không thể thêm thành viên'),
          backgroundColor: Colors.redAccent,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _removeMember(String userId, String displayName) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xóa thành viên?'),
        content: Text('Bạn có chắc muốn xóa $displayName khỏi nhóm?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Hủy')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent, foregroundColor: Colors.white),
            child: const Text('Xóa'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    setState(() => _isMutating = true);
    final ok = await _chatService.removeGroupMember(widget.conversationId, userId);
    if (!mounted) return;
    setState(() => _isMutating = false);
    if (ok) {
      setState(() => _memberIds.removeWhere((id) => id.toLowerCase() == userId.toLowerCase()));
      widget.onMembersChanged();
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Đã xóa $displayName khỏi nhóm'), behavior: SnackBarBehavior.floating));
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Không thể xóa thành viên'),
          backgroundColor: Colors.redAccent,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  void _openMembersScreen(ChatProvider chatProvider) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => Scaffold(
          backgroundColor: Colors.white,
          appBar: AppBar(
            backgroundColor: Colors.white,
            foregroundColor: const Color(0xFF0F172A),
            elevation: 0,
            centerTitle: true,
            leading: IconButton(
              icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 19),
              onPressed: () => Navigator.of(context).pop(),
            ),
            title: Text(
              'Thành viên (${_memberIds.length})',
              style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700),
            ),
            actions: [
              TextButton(
                onPressed: () async {
                  await _openAddMembersDialog(chatProvider);
                  if (mounted) setState(() {});
                },
                child: const Text(
                  'Thêm',
                  style: TextStyle(fontWeight: FontWeight.w600, color: Color(0xFF2563EB)),
                ),
              ),
            ],
            bottom: PreferredSize(
              preferredSize: const Size.fromHeight(1),
              child: Container(height: 1, color: const Color(0xFFF1F5F9)),
            ),
          ),
          body: StatefulBuilder(
            builder: (ctx, setListState) => ListView.separated(
              padding: const EdgeInsets.symmetric(vertical: 8),
              itemCount: _memberIds.length,
              separatorBuilder: (_, _) => const Divider(height: 1, indent: 68, color: Color(0xFFF1F5F9)),
              itemBuilder: (_, index) {
                final uid = _memberIds[index];
                final isMe = uid.toLowerCase() == widget.myUserId.toLowerCase();
                final name = _resolveName(uid, chatProvider);
                final person = chatProvider.personById(uid);
                return ListTile(
                  leading: UserAvatar(userId: uid, name: name, size: 42, fontSize: 14),
                  title: Text(
                    isMe ? '$name (bạn)' : name,
                    style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: Color(0xFF0F172A)),
                  ),
                  subtitle: (person != null && person.email.isNotEmpty)
                      ? Text(person.email, style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)))
                      : null,
                  // Web `group-dialog`: chỉ trưởng nhóm mới mời người khác ra khỏi nhóm (máy chủ cũng chặn).
                  trailing: !isMe && _canRemoveMembers
                      ? IconButton(
                          icon: const Icon(Icons.person_remove_outlined, size: 20, color: Colors.redAccent),
                          tooltip: 'Xóa khỏi nhóm',
                          onPressed: () async {
                            await _removeMember(uid, name);
                            if (ctx.mounted) setListState(() {});
                          },
                        )
                      : null,
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  void _openSharedMediaScreen(ChatProvider chatProvider) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ChatSharedMediaScreen(
          conversationId: widget.conversationId,
          isGroup: _isGroup,
          onSetGroupAvatar: _isGroup ? (attId) => _handleSetGroupAvatar(chatProvider, attId) : null,
        ),
      ),
    );
  }

  Future<void> _handleClearHistory(ChatProvider chatProvider) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xóa lịch sử trò chuyện?'),
        content: const Text(
          'Toàn bộ tin nhắn trước thời điểm này sẽ bị ẩn khỏi thiết bị của bạn. Người khác vẫn xem được bình thường.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Hủy')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent, foregroundColor: Colors.white),
            child: const Text('Xóa lịch sử'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    setState(() => _isMutating = true);
    final ok = await chatProvider.clearHistory(widget.conversationId);
    if (!mounted) return;
    setState(() => _isMutating = false);
    if (ok) {
      Navigator.of(context).pop();
      widget.onHistoryCleared?.call();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Không thể xóa lịch sử trò chuyện'),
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
        title: const Text('Rời khỏi nhóm?'),
        content: Text('Bạn sẽ không còn nhận tin nhắn mới từ nhóm "$_title".'),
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
          content: Text('Không thể rời nhóm'),
          backgroundColor: Colors.redAccent,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final chatProvider = context.watch<ChatProvider>();
    final subtitle = _isGroup
        ? '${_memberIds.length} thành viên'
        : (_conv?.kind == 'company' ? 'Kênh toàn công ty' : (chatProvider.personById(_conv?.peerUserId)?.email ?? ''));

    return Scaffold(
      backgroundColor: const Color(0xFFF4F6FA),
      appBar: AppBar(
        backgroundColor: const Color(0xFFF4F6FA),
        foregroundColor: const Color(0xFF0F172A),
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 19),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
        child: Column(
          children: [
            // Hero Avatar + Title (Messenger style, tap avatar để đổi ảnh nhóm)
            GestureDetector(
              onTap: (_canEditMeta && !_isMutating) ? () => _pickAndChangeGroupAvatar(chatProvider) : null,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  if (_conv != null)
                    ChatConversationAvatar(conversation: _conv!, displayName: _title, size: 84)
                  else
                    Container(
                      width: 84,
                      height: 84,
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(colors: [Color(0xFF6366F1), Color(0xFF4F46E5)]),
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: const Icon(Icons.groups_rounded, color: Colors.white, size: 40),
                    ),
                  if (_canEditMeta)
                    Positioned(
                      right: -2,
                      bottom: -2,
                      child: Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.08),
                              blurRadius: 4,
                              offset: const Offset(0, 1),
                            ),
                          ],
                        ),
                        child: const Icon(Icons.camera_alt_rounded, size: 15, color: Color(0xFF0F172A)),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Text(
              _title,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Color(0xFF0F172A)),
            ),
            if (subtitle.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(subtitle, style: const TextStyle(fontSize: 13, color: Color(0xFF64748B))),
            ],
            const SizedBox(height: 18),

            // Quick Action Circular Buttons Row
            if (_canEditMeta) ...[
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _quickActionCircle(
                    icon: Icons.edit_outlined,
                    label: 'Đổi tên',
                    onTap: _isMutating ? null : _openRenameDialog,
                  ),
                  if (_isGroup) ...[
                    const SizedBox(width: 24),
                    _quickActionCircle(
                      icon: Icons.person_add_alt_1_outlined,
                      label: 'Thêm người',
                      onTap: _isMutating ? null : () => _openAddMembersDialog(chatProvider),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 24),
            ] else
              const SizedBox(height: 12),

            // Group 1: Thông tin về đoạn chat
            _sectionLabel('Thông tin về đoạn chat'),
            _groupedCard([
              _menuTile(
                icon: Icons.perm_media_outlined,
                title: 'File phương tiện, file và liên kết',
                onTap: () => _openSharedMediaScreen(chatProvider),
              ),
              if (_isGroup)
                _menuTile(
                  icon: Icons.groups_outlined,
                  title: 'Xem thành viên trong đoạn chat',
                  trailingText: '${_memberIds.length}',
                  onTap: () => _openMembersScreen(chatProvider),
                ),
              _menuTile(
                icon: Icons.alarm_rounded,
                title: 'Nhắc hẹn',
                onTap: () => showChatRemindersSheet(context, conversationId: widget.conversationId),
              ),
            ]),

            const SizedBox(height: 18),

            // Group 2: Hành động
            _sectionLabel('Hành động'),
            _groupedCard([
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                child: Row(
                  children: [
                    Icon(
                      _muted ? Icons.notifications_off_outlined : Icons.notifications_none_rounded,
                      size: 22,
                      color: const Color(0xFF334155),
                    ),
                    const SizedBox(width: 14),
                    const Expanded(
                      child: Text(
                        'Tắt thông báo',
                        style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w500, color: Color(0xFF0F172A)),
                      ),
                    ),
                    Switch.adaptive(
                      value: _muted,
                      activeTrackColor: const Color(0xFF2563EB),
                      onChanged: (_) => _toggleMute(chatProvider),
                    ),
                  ],
                ),
              ),
              if (_canEditMeta)
                _menuTile(
                  icon: Icons.photo_camera_outlined,
                  title: _isGroup ? 'Đổi ảnh đại diện nhóm' : 'Đổi ảnh đại diện kênh',
                  onTap: _isMutating ? null : () => _pickAndChangeGroupAvatar(chatProvider),
                ),
              if (_canEditMeta)
                _menuTile(
                  icon: Icons.drive_file_rename_outline_rounded,
                  title: _isGroup ? 'Đổi tên nhóm' : 'Đổi tên kênh chung',
                  onTap: _isMutating ? null : _openRenameDialog,
                ),
              if (_isGroup)
                _menuTile(
                  icon: Icons.person_add_alt_1_outlined,
                  title: 'Thêm thành viên',
                  onTap: _isMutating ? null : () => _openAddMembersDialog(chatProvider),
                ),
              if (_canEditMeta && _conv?.avatarVersion != null)
                _menuTile(
                  icon: Icons.hide_image_outlined,
                  title: _isGroup ? 'Gỡ ảnh đại diện nhóm' : 'Gỡ ảnh đại diện kênh',
                  onTap: _isMutating ? null : () => _handleRemoveGroupAvatar(chatProvider),
                ),
            ]),

            const SizedBox(height: 18),

            // Group 3: Quyền riêng tư và quản lý
            _sectionLabel('Quyền riêng tư và quản lý'),
            _groupedCard([
              _menuTile(
                icon: Icons.delete_outline_rounded,
                title: 'Xóa lịch sử trò chuyện',
                isDanger: true,
                showChevron: false,
                onTap: _isMutating ? null : () => _handleClearHistory(chatProvider),
              ),
              if (_isGroup)
                _menuTile(
                  icon: Icons.exit_to_app_rounded,
                  title: 'Rời khỏi nhóm',
                  isDanger: true,
                  showChevron: false,
                  onTap: _isMutating ? null : _leaveGroup,
                ),
            ]),
          ],
        ),
      ),
    );
  }

  Widget _quickActionCircle({
    required IconData icon,
    required String label,
    bool isActive = false,
    VoidCallback? onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: isActive ? const Color(0xFFDBEAFE) : Colors.white,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 6, offset: const Offset(0, 2)),
              ],
            ),
            child: Icon(icon, size: 21, color: isActive ? const Color(0xFF2563EB) : const Color(0xFF0F172A)),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w500, color: Color(0xFF475569)),
          ),
        ],
      ),
    );
  }

  Widget _sectionLabel(String text) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Text(
          text,
          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Color(0xFF64748B)),
        ),
      ),
    );
  }

  Widget _groupedCard(List<Widget> children) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.025), blurRadius: 8, offset: const Offset(0, 2))],
      ),
      child: Column(
        children: [
          for (int i = 0; i < children.length; i++) ...[
            if (i > 0) const Divider(height: 1, indent: 50, color: Color(0xFFF1F5F9)),
            children[i],
          ],
        ],
      ),
    );
  }

  Widget _menuTile({
    required IconData icon,
    required String title,
    String? trailingText,
    bool isDanger = false,
    bool showChevron = true,
    VoidCallback? onTap,
  }) {
    final color = isDanger ? Colors.redAccent : const Color(0xFF0F172A);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        child: Row(
          children: [
            Icon(icon, size: 22, color: isDanger ? Colors.redAccent : const Color(0xFF334155)),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                title,
                style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w500, color: color),
              ),
            ),
            if (trailingText != null) ...[
              Text(trailingText, style: const TextStyle(fontSize: 13.5, color: Color(0xFF64748B))),
              const SizedBox(width: 4),
            ],
            if (showChevron) const Icon(Icons.chevron_right_rounded, size: 20, color: Color(0xFF94A3B8)),
          ],
        ),
      ),
    );
  }
}

class _RenameGroupDialog extends StatefulWidget {
  final String initialTitle;

  const _RenameGroupDialog({required this.initialTitle});

  @override
  State<_RenameGroupDialog> createState() => _RenameGroupDialogState();
}

class _RenameGroupDialogState extends State<_RenameGroupDialog> {
  late final TextEditingController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: widget.initialTitle);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Đổi tên nhóm', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
      content: TextField(
        controller: _ctrl,
        autofocus: true,
        textInputAction: TextInputAction.done,
        onSubmitted: (v) => Navigator.pop(context, v.trim()),
        decoration: InputDecoration(
          hintText: 'Nhập tên nhóm mới...',
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          isDense: true,
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Hủy')),
        ElevatedButton(
          onPressed: () => Navigator.pop(context, _ctrl.text.trim()),
          style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF2563EB), foregroundColor: Colors.white),
          child: const Text('Lưu'),
        ),
      ],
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
  final FocusNode _searchFocus = FocusNode();
  final Set<String> _selectedIds = {};
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final filtered = rankedSearch<ChatPerson>(
      widget.people,
      _query,
      names: (p) => [ChatNames.searchText(p.id, p.fullName), p.email],
    );

    final allSelected = filtered.isNotEmpty && filtered.every((p) => _selectedIds.contains(p.id));

    return AlertDialog(
      title: const Text('Thêm thành viên', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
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
                  style: const TextStyle(fontSize: 12.5, color: Color(0xFF64748B), fontWeight: FontWeight.w500),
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
                    child: Text(
                      allSelected ? 'Bỏ chọn tất cả' : 'Chọn tất cả',
                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Container(
              height: scaledExtent(context, 38),
              decoration: BoxDecoration(color: const Color(0xFFF1F5F9), borderRadius: BorderRadius.circular(10)),
              child: TextField(
                controller: _searchController,
                focusNode: _searchFocus,
                onChanged: (v) => setState(() => _query = v.trim()),
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search, size: 18, color: Color(0xFF94A3B8)),
                  suffixIcon: _query.isNotEmpty
                      ? ChatSearchClearButton(
                          controller: _searchController,
                          focusNode: _searchFocus,
                          onCleared: () => setState(() => _query = ''),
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
