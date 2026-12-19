import 'dart:async';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../../../../core/theme/colors.dart';
import '../../../../../core/theme/text_scale.dart';
import '../../../../../core/utils/avatar_image.dart';
import '../../../../../core/utils/user_resolver.dart';
import '../../../../../shared/widgets/avatar_crop_screen.dart';
import '../../../../../shared/widgets/user_avatar.dart';
import '../../../../auth/presentation/providers/auth_provider.dart';
import '../../../data/models/chat_group_models.dart';
import '../../../data/models/chat_models.dart';
import '../../../data/services/chat_group_service.dart';
import '../../../data/services/chat_service.dart';
import '../../../domain/chat_group_logic.dart';
import '../../providers/chat_provider.dart';
import '../../screens/chat_shared_media_screen.dart';
import '../../thread/chat_names.dart';
import '../../thread/chat_search_rank.dart';
import '../components/chat_attachment_widgets.dart';
import '../components/chat_conversation_actions.dart';
import '../components/chat_search_clear_button.dart';
import '../dialogs/create_group_dialog.dart';
import 'chat_reminders_sheet.dart';
import 'group_board_screens.dart';
import 'group_manage_screen.dart';
import 'group_members_screen.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';

/// Màn "Thông tin hội thoại" kiểu Zalo (toàn màn hình): ảnh + tên, hàng nút nhanh (tắt thông báo, ghim, thêm thành viên, quản lý nhóm),
/// Thành viên nhóm, Bảng tin nhóm (nhắc hẹn, ghi chú, bình chọn), Tin nhắn đã ghim, Ảnh/Video, File, Link, Thiết lập bảo mật.
/// Hỗ trợ nhóm, chat 1-1 và kênh chung công ty.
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

  /// Tin nhắn đã ghim (mới ghim trước) của hội thoại; bấm một tin → [onJumpToMessage] (màn thông tin đóng trước).
  final List<ChatPinnedMessage> pins;
  final ValueChanged<String>? onJumpToMessage;
  final Future<void> Function(String messageId)? onUnpin;

  /// Mở chat 1-1 với một thành viên / mở cuộc vừa tạo (nhóm mới từ chat 1-1).
  final Future<void> Function(String userId, String name)? onOpenDirect;
  final void Function(ChatConversation conversation)? onOpenConversation;

  /// Đã ẩn trò chuyện hoặc giải tán nhóm: màn hội thoại phía sau tự đóng.
  final VoidCallback? onHidden;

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
    this.pins = const [],
    this.onJumpToMessage,
    this.onUnpin,
    this.onOpenDirect,
    this.onOpenConversation,
    this.onHidden,
  });

  @override
  State<GroupInfoSheet> createState() => _GroupInfoSheetState();
}

class _GroupInfoSheetState extends State<GroupInfoSheet> {
  final ChatService _chatService = ChatService();
  final ChatGroupService _groupService = ChatGroupService.instance;
  late List<String> _memberIds;
  late String _title;
  late List<ChatPinnedMessage> _pins = widget.pins;
  bool _isMutating = false;
  ChatConversation? _conv;
  ChatGroupInfo? _info;
  bool _boardOpen = true;
  bool _pinsOpen = true;

  bool get _isGroup => (_conv?.kind ?? 'group') == 'group';
  bool get _isCompany => _conv?.kind == 'company';
  bool get _isDirect => _conv?.kind == 'direct';

  /// Vai của mình trong nhóm: ưu tiên danh sách thành viên đã tải, rồi tới thông tin cuộc trò chuyện.
  String? get _role => _info == null ? _conv?.myRole : _info!.roleOf(widget.myUserId);
  ChatGroupSettings get _settings => _info?.settings ?? _conv?.groupSettings ?? const ChatGroupSettings();
  bool get _isAdmin => _isGroup && chatIsGroupAdmin(_role);
  bool get _isOwner => _isGroup && _role == 'owner';

  /// Đổi tên/ảnh: nhóm theo quyền trong nhóm; kênh chung theo quyền quản lý; chat 1-1 không có ảnh/tên chung.
  bool get _canEditMeta => (_isGroup && chatMayEditInfo(_role, _settings)) || (_isCompany && (_conv?.canManage ?? false));

  /// Ghim tin nhắn / ghi chú / bình chọn.
  bool get _canPin => _isGroup && chatMayPin(_role, _settings);
  bool get _muted => _conv?.muted ?? false;
  bool get _pinnedChat => _conv?.isPinned ?? false;

  @override
  void initState() {
    super.initState();
    _conv = widget.conversation;
    _title = widget.initialTitle;
    final ids = widget.members.isNotEmpty
        ? widget.members.map((m) => m.userId).where((id) => id.isNotEmpty).toList()
        : List<String>.from(widget.fallbackMemberIds);
    _memberIds = ids;
    unawaited(_refresh());
  }

  /// Tải lại cuộc trò chuyện (tắt thông báo, ghim, quyền) và thông tin nhóm (vai trò, thiết lập, link mời).
  Future<void> _refresh() async {
    final conv = await _chatService.getConversation(widget.conversationId);
    final info = _isGroup ? await _groupService.info(widget.conversationId) : null;
    if (!mounted) return;
    setState(() {
      if (conv != null) _conv = conv;
      if (info?.data != null) _applyInfo(info!.data!);
    });
  }

  void _applyInfo(ChatGroupInfo info) {
    _info = info;
    if (info.members.isNotEmpty) _memberIds = info.members.map((m) => m.userId).toList();
    final conv = _conv;
    if (conv != null && conv.kind == 'group') _conv = conv.copyWith(groupSettings: info.settings);
  }

  void _onInfoChanged(ChatGroupInfo info) {
    if (!mounted) return;
    setState(() => _applyInfo(info));
    final conv = _conv;
    if (conv != null) widget.onConversationUpdated?.call(conv);
    widget.onMembersChanged();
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

  void _snack(String text, {bool error = false}) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(text), backgroundColor: error ? Colors.redAccent : null, behavior: SnackBarBehavior.floating));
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
      _snack('Đã đổi tên nhóm thành "$newTitle"');
    } else {
      _snack('Không thể đổi tên nhóm', error: true);
    }
  }

  /// Tắt thông báo có thời hạn (1 giờ, 4 giờ, đến 8:00 sáng mai, đến khi mở lại); đang tắt thì bấm là bật lại.
  Future<void> _toggleMute(ChatProvider chatProvider) async {
    bool ok;
    if (_muted) {
      ok = await chatProvider.setMuted(widget.conversationId, false);
    } else {
      final pick = await showMuteDurationSheet(context);
      if (!pick.selected || !mounted) return;
      ok = await chatProvider.setMuted(widget.conversationId, true, mutedUntil: pick.mutedUntil);
    }
    if (!mounted) return;
    if (!ok) return _snack('Không thể cập nhật thông báo', error: true);
    await _refresh();
  }

  Future<void> _togglePinChat(ChatProvider chatProvider) async {
    final ok = await chatProvider.updateConversationPrefs(widget.conversationId, pinned: !_pinnedChat);
    if (!mounted) return;
    if (!ok) return _snack('Không thể ghim hội thoại', error: true);
    await _refresh();
  }

  Future<void> _hideChat(ChatProvider chatProvider) async {
    if (!await _confirm('Ẩn trò chuyện này?', 'Ẩn', danger: false) || !mounted) return;
    final ok = await chatProvider.updateConversationPrefs(widget.conversationId, hidden: true);
    if (!mounted) return;
    if (!ok) return _snack('Không thể ẩn hội thoại', error: true);
    Navigator.of(context).pop();
    widget.onHidden?.call();
  }

  Future<bool> _confirm(String title, String action, {bool danger = true, String? content}) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: content == null ? null : Text(content),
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
        _snack('Không thể xử lý ảnh (${e.code}). Vui lòng chọn ảnh khác.', error: true);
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
        _snack('Không thể tải ảnh lên. Vui lòng thử lại.', error: true);
        return;
      }
      await _handleSetGroupAvatar(chatProvider, uploaded.id);
    } catch (e) {
      if (mounted) {
        setState(() => _isMutating = false);
        _snack('Lỗi chọn ảnh: $e');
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
      _snack('Đã cập nhật ảnh đại diện nhóm');
    } else {
      _snack('Không thể đặt ảnh đại diện nhóm', error: true);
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
      _snack('Đã gỡ ảnh đại diện nhóm');
    }
  }

  Future<void> _openAddMembersDialog(ChatProvider chatProvider) async {
    final existingLower = _memberIds.map((e) => e.toLowerCase()).toSet();
    final available = chatProvider.people.where((p) => !existingLower.contains(p.id.toLowerCase())).toList(growable: false);

    if (available.isEmpty) {
      _snack('Tất cả nhân sự đã có trong nhóm này');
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
    if (!ok) return _snack('Không thể thêm thành viên', error: true);
    // Nhóm bật phê duyệt: thành viên thường chỉ gửi được yêu cầu chờ trưởng/phó nhóm duyệt.
    final needsApproval = !_isAdmin && _settings.joinApproval;
    await _refresh();
    if (!mounted) return;
    widget.onMembersChanged();
    _snack(needsApproval ? 'Đã gửi yêu cầu, chờ trưởng/phó nhóm duyệt' : 'Đã thêm ${selectedIds.length} thành viên vào nhóm');
  }

  Future<void> _openMembersScreen(ChatProvider chatProvider) async {
    var info = _info;
    if (info == null) {
      final res = await _groupService.info(widget.conversationId);
      if (!mounted) return;
      info = res.data ?? ChatGroupInfo(members: [for (final id in _memberIds) ChatGroupMember(userId: id)]);
    }
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => GroupMembersScreen(
          conversationId: widget.conversationId,
          myUserId: widget.myUserId,
          info: info!,
          fallbackMemberIds: _memberIds,
          onAdd: () => _openAddMembersDialog(chatProvider),
          onInfoChanged: _onInfoChanged,
          onOpenDirect: (userId, name) async => widget.onOpenDirect?.call(userId, name),
        ),
      ),
    );
    if (mounted) unawaited(_refresh());
  }

  Future<void> _openManageScreen() async {
    var info = _info;
    if (info == null) {
      final res = await _groupService.info(widget.conversationId);
      if (!mounted) return;
      if (res.data == null) return _snack(res.error ?? 'Không tải được thông tin nhóm', error: true);
      info = res.data;
    }
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => GroupManageScreen(
          conversationId: widget.conversationId,
          myUserId: widget.myUserId,
          info: info!,
          onInfoChanged: _onInfoChanged,
          onDissolved: () {
            widget.onLeftGroup();
            if (mounted) Navigator.of(context).pop();
          },
        ),
      ),
    );
    if (mounted) unawaited(_refresh());
  }

  void _openSharedMediaScreen(ChatProvider chatProvider, int tab) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ChatSharedMediaScreen(
          conversationId: widget.conversationId,
          isGroup: _isGroup,
          initialTab: tab,
          onSetGroupAvatar: _isGroup ? (attId) => _handleSetGroupAvatar(chatProvider, attId) : null,
        ),
      ),
    );
  }

  void _openNotes() => Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) =>
          GroupNotesScreen(conversationId: widget.conversationId, myUserId: widget.myUserId, canWrite: _canPin, isAdmin: _isAdmin),
    ),
  );

  void _openPolls() => Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) =>
          GroupPollsScreen(conversationId: widget.conversationId, myUserId: widget.myUserId, canCreate: _canPin, isAdmin: _isAdmin),
    ),
  );

  void _openCreateGroupFromDirect(ChatProvider chatProvider) {
    final peer = _conv?.peerUserId;
    if (peer == null || peer.isEmpty) return;
    showDialog<void>(
      context: context,
      builder: (_) => CreateGroupDialog(
        people: chatProvider.people,
        initialMemberIds: [peer],
        onCreated: (created) {
          chatProvider.loadConversations(silent: true);
          widget.onOpenConversation?.call(created);
        },
      ),
    );
  }

  Future<void> _handleClearHistory(ChatProvider chatProvider) async {
    final confirm = await _confirm(
      'Xóa lịch sử trò chuyện?',
      'Xóa lịch sử',
      content: 'Toàn bộ tin nhắn trước thời điểm này sẽ bị ẩn khỏi thiết bị của bạn. Người khác vẫn xem được bình thường.',
    );
    if (!confirm || !mounted) return;
    setState(() => _isMutating = true);
    final ok = await chatProvider.clearHistory(widget.conversationId);
    if (!mounted) return;
    setState(() => _isMutating = false);
    if (ok) {
      Navigator.of(context).pop();
      widget.onHistoryCleared?.call();
    } else {
      _snack('Không thể xóa lịch sử trò chuyện', error: true);
    }
  }

  Future<void> _leaveGroup() async {
    final confirm = await _confirm('Rời khỏi nhóm?', 'Rời nhóm', content: 'Bạn sẽ không còn nhận tin nhắn mới từ nhóm "$_title".');
    if (!confirm || !mounted) return;
    setState(() => _isMutating = true);
    final ok = await _chatService.leaveGroup(widget.conversationId);
    if (!mounted) return;
    setState(() => _isMutating = false);
    if (ok) {
      Navigator.of(context).pop();
      widget.onLeftGroup();
    } else {
      _snack('Không thể rời nhóm', error: true);
    }
  }

  Future<void> _dissolveGroup() async {
    if (!await _confirm('Giải tán nhóm?', 'Giải tán') || !mounted) return;
    setState(() => _isMutating = true);
    final res = await _groupService.dissolve(widget.conversationId);
    if (!mounted) return;
    setState(() => _isMutating = false);
    if (!res.ok) return _snack(res.error!, error: true);
    Navigator.of(context).pop();
    widget.onLeftGroup();
  }

  Future<void> _setAlias(ChatProvider chatProvider) async {
    final peer = _conv?.peerUserId;
    if (peer == null || peer.isEmpty) return;
    final res = await showChatAliasDialog(context, personName: _resolveName(peer, chatProvider), currentAlias: chatProvider.aliasOf(peer));
    if (!res.saved || !mounted) return;
    final ok = await chatProvider.setAlias(peer, res.alias);
    if (mounted && !ok) _snack('Không thể lưu tên gợi nhớ', error: true);
  }

  String get _inviteUrl => '${AuthProvider.authBaseUrl}${chatInviteLink(_info?.inviteToken ?? '')}';

  @override
  Widget build(BuildContext context) {
    final chatProvider = context.watch<ChatProvider>();
    final memberCount = _isGroup ? (_info?.members.isNotEmpty == true ? _info!.members.length : _memberIds.length) : 0;
    final subtitle = _isGroup
        ? '$memberCount thành viên'
        : (_isCompany ? 'Kênh toàn công ty' : (chatProvider.personById(_conv?.peerUserId)?.email ?? ''));
    final canRename = _canEditMeta || _isDirect;

    return Scaffold(
      backgroundColor: WebPalette.neutral100Xf4f6fa,
      appBar: AppBar(
        backgroundColor: WebPalette.neutral100Xf4f6fa,
        foregroundColor: WebPalette.neutral900,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: const Text('Thông tin hội thoại', style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700)),
        leading: IconButton(icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 19), onPressed: () => Navigator.of(context).pop()),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
        child: Column(
          children: [
            // Ảnh + tên (bấm ảnh để đổi ảnh nhóm khi có quyền)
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
                        gradient: LinearGradient(colors: [WebPalette.info400X6366f1, WebPalette.info500X4f46e5]),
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
                          border: Border.all(color: WebPalette.neutral200),
                        ),
                        child: const Icon(Icons.camera_alt_rounded, size: 15, color: WebPalette.neutral900),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            InkWell(
              key: const Key('groupInfoTitle'),
              onTap: canRename && !_isMutating ? (_isDirect ? () => _setAlias(chatProvider) : _openRenameDialog) : null,
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        _title,
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: WebPalette.neutral900),
                      ),
                    ),
                    if (canRename) ...[const SizedBox(width: 6), const Icon(Icons.edit_outlined, size: 17, color: WebPalette.neutral500)],
                  ],
                ),
              ),
            ),
            if (subtitle.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(subtitle, style: const TextStyle(fontSize: 13, color: WebPalette.neutral500)),
            ],
            const SizedBox(height: 18),

            // Hàng nút nhanh
            Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.start,
              spacing: 14,
              runSpacing: 14,
              children: [
                _quickActionCircle(
                  key: 'quickMute',
                  icon: _muted ? Icons.notifications_off_rounded : Icons.notifications_none_rounded,
                  label: _muted ? 'Bật thông báo' : 'Tắt thông báo',
                  isActive: _muted,
                  onTap: _isMutating ? null : () => _toggleMute(chatProvider),
                ),
                if (!_isCompany) ...[
                  _quickActionCircle(
                    key: 'quickPin',
                    icon: _pinnedChat ? Icons.push_pin_rounded : Icons.push_pin_outlined,
                    label: _pinnedChat ? 'Bỏ ghim' : 'Ghim hội thoại',
                    isActive: _pinnedChat,
                    onTap: _isMutating ? null : () => _togglePinChat(chatProvider),
                  ),
                ],
                if (_isGroup) ...[
                  _quickActionCircle(
                    key: 'quickAdd',
                    icon: Icons.person_add_alt_1_outlined,
                    label: 'Thêm thành viên',
                    onTap: _isMutating ? null : () => _openAddMembersDialog(chatProvider),
                  ),
                  if (_isAdmin) ...[
                    _quickActionCircle(
                      key: 'quickManage',
                      icon: Icons.settings_outlined,
                      label: 'Quản lý nhóm',
                      onTap: _isMutating ? null : _openManageScreen,
                    ),
                  ],
                ],
                if (_isDirect) ...[
                  _quickActionCircle(
                    key: 'quickCreateGroup',
                    icon: Icons.group_add_outlined,
                    label: 'Tạo nhóm trò chuyện',
                    onTap: _isMutating ? null : () => _openCreateGroupFromDirect(chatProvider),
                  ),
                ],
              ],
            ),
            if (_muted)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  'Đã tắt thông báo ${chatMuteNote(_conv?.mutedUntil)}',
                  style: const TextStyle(fontSize: 12, color: WebPalette.neutral500),
                ),
              ),
            const SizedBox(height: 22),

            // Thành viên nhóm
            if (_isGroup) ...[
              _groupedCard([
                _menuTile(
                  key: 'infoMembers',
                  icon: Icons.groups_outlined,
                  title: 'Thành viên nhóm',
                  trailingText: '$memberCount',
                  onTap: () => _openMembersScreen(chatProvider),
                ),
              ]),
              const SizedBox(height: 14),
            ],

            // Bảng tin nhóm: nhắc hẹn, ghi chú, bình chọn
            _collapsible(
              key: 'infoBoard',
              title: _isGroup ? 'Bảng tin nhóm' : 'Nhắc hẹn',
              open: _boardOpen,
              onToggle: () => setState(() => _boardOpen = !_boardOpen),
              children: [
                _menuTile(
                  key: 'infoReminders',
                  icon: Icons.alarm_rounded,
                  title: 'Danh sách nhắc hẹn',
                  onTap: () => showChatRemindersSheet(context, conversationId: widget.conversationId),
                ),
                if (_isGroup) ...[
                  _menuTile(key: 'infoNotes', icon: Icons.sticky_note_2_outlined, title: 'Ghi chú', onTap: _openNotes),
                  _menuTile(key: 'infoPolls', icon: Icons.bar_chart_rounded, title: 'Bình chọn', onTap: _openPolls),
                ],
              ],
            ),
            const SizedBox(height: 14),

            // Tin nhắn đã ghim
            if (_pins.isNotEmpty) ...[
              _collapsible(
                key: 'infoPins',
                title: 'Tin nhắn đã ghim (${_pins.length})',
                open: _pinsOpen,
                onToggle: () => setState(() => _pinsOpen = !_pinsOpen),
                children: [for (final pin in _pins) _pinTile(pin, chatProvider)],
              ),
              const SizedBox(height: 14),
            ],

            // Ảnh/Video, File, Link
            _groupedCard([
              _menuTile(
                key: 'infoMedia',
                icon: Icons.photo_library_outlined,
                title: 'Ảnh/Video',
                onTap: () => _openSharedMediaScreen(chatProvider, 0),
              ),
              _menuTile(
                key: 'infoFiles',
                icon: Icons.insert_drive_file_outlined,
                title: 'File',
                onTap: () => _openSharedMediaScreen(chatProvider, 1),
              ),
              _menuTile(key: 'infoLinks', icon: Icons.link_rounded, title: 'Link', onTap: () => _openSharedMediaScreen(chatProvider, 2)),
            ]),
            const SizedBox(height: 18),

            // Thiết lập bảo mật
            _sectionLabel('Thiết lập bảo mật'),
            _groupedCard([
              _menuTile(
                key: 'infoHide',
                icon: Icons.visibility_off_outlined,
                title: 'Ẩn trò chuyện',
                onTap: _isMutating ? null : () => _hideChat(chatProvider),
              ),
              if (_isGroup && _info?.inviteToken != null) _linkTile(),
              if (_canEditMeta && _conv?.avatarVersion != null)
                _menuTile(
                  icon: Icons.hide_image_outlined,
                  title: _isGroup ? 'Gỡ ảnh đại diện nhóm' : 'Gỡ ảnh đại diện kênh',
                  onTap: _isMutating ? null : () => _handleRemoveGroupAvatar(chatProvider),
                ),
              _menuTile(
                key: 'infoClear',
                icon: Icons.delete_outline_rounded,
                title: 'Xóa lịch sử trò chuyện',
                isDanger: true,
                showChevron: false,
                onTap: _isMutating ? null : () => _handleClearHistory(chatProvider),
              ),
              if (_isGroup)
                _menuTile(
                  key: 'infoLeave',
                  icon: Icons.exit_to_app_rounded,
                  title: 'Rời nhóm',
                  isDanger: true,
                  showChevron: false,
                  onTap: _isMutating ? null : _leaveGroup,
                ),
              if (_isOwner)
                _menuTile(
                  key: 'infoDissolve',
                  icon: Icons.group_off_rounded,
                  title: 'Giải tán nhóm',
                  isDanger: true,
                  showChevron: false,
                  onTap: _isMutating ? null : _dissolveGroup,
                ),
            ]),
          ],
        ),
      ),
    );
  }

  Widget _pinTile(ChatPinnedMessage pin, ChatProvider chatProvider) {
    final sender = _resolveName(pin.message.senderId, chatProvider);
    final text = pin.message.body.trim().isNotEmpty
        ? pin.message.body.trim()
        : (pin.message.attachments.isNotEmpty ? '[${pin.message.attachments.length} tệp đính kèm]' : '[Tin nhắn]');
    return InkWell(
      key: Key('infoPin-${pin.message.id}'),
      onTap: widget.onJumpToMessage == null
          ? null
          : () {
              Navigator.of(context).pop();
              widget.onJumpToMessage!(pin.message.id);
            },
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 4, 10),
        child: Row(
          children: [
            const Icon(Icons.push_pin_rounded, size: 18, color: WebPalette.info500),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    sender,
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: WebPalette.neutral500),
                  ),
                  Text(
                    text,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13.5, color: WebPalette.neutral900),
                  ),
                ],
              ),
            ),
            if (widget.onUnpin != null && (!_isGroup || _canPin))
              IconButton(
                key: Key('infoUnpin-${pin.message.id}'),
                icon: const Icon(Icons.close_rounded, size: 18, color: WebPalette.neutral400),
                tooltip: 'Bỏ ghim',
                onPressed: () async {
                  await widget.onUnpin!(pin.message.id);
                  if (mounted) setState(() => _pins = _pins.where((p) => p.message.id != pin.message.id).toList());
                },
              ),
          ],
        ),
      ),
    );
  }

  Widget _linkTile() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 8, 4, 8),
      child: Row(
        key: const Key('infoInviteLink'),
        children: [
          const Icon(Icons.link_rounded, size: 22, color: WebPalette.neutral700),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Link tham gia nhóm',
                  style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w500, color: WebPalette.neutral900),
                ),
                Text(
                  _inviteUrl,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, color: WebPalette.info500),
                ),
              ],
            ),
          ),
          IconButton(
            key: const Key('infoInviteCopy'),
            icon: const Icon(Icons.copy_rounded, size: 19),
            tooltip: 'Sao chép link',
            onPressed: () {
              Clipboard.setData(ClipboardData(text: _inviteUrl));
              _snack('Đã sao chép link');
            },
          ),
        ],
      ),
    );
  }

  Widget _quickActionCircle({
    required String key,
    required IconData icon,
    required String label,
    bool isActive = false,
    VoidCallback? onTap,
  }) {
    return GestureDetector(
      key: Key(key),
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: SizedBox(
        width: scaledExtent(context, 72),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: isActive ? WebPalette.info100Xdbeafe : Colors.white,
                shape: BoxShape.circle,
                boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 6, offset: const Offset(0, 2))],
              ),
              child: Icon(icon, size: 21, color: isActive ? WebPalette.info500 : WebPalette.neutral900),
            ),
            const SizedBox(height: 6),
            Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 2,
              style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w500, color: WebPalette.neutral600),
            ),
          ],
        ),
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
          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: WebPalette.neutral500),
        ),
      ),
    );
  }

  Widget _collapsible({
    required String key,
    required String title,
    required bool open,
    required VoidCallback onToggle,
    required List<Widget> children,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.025), blurRadius: 8, offset: const Offset(0, 2))],
      ),
      child: Column(
        children: [
          InkWell(
            key: Key('$key-toggle'),
            onTap: onToggle,
            borderRadius: BorderRadius.circular(14),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: WebPalette.neutral900),
                    ),
                  ),
                  Icon(open ? Icons.expand_less_rounded : Icons.expand_more_rounded, size: 22, color: WebPalette.neutral400),
                ],
              ),
            ),
          ),
          if (open)
            for (final child in children) ...[const Divider(height: 1, indent: 14, color: WebPalette.neutral100), child],
        ],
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
            if (i > 0) const Divider(height: 1, indent: 50, color: WebPalette.neutral100),
            children[i],
          ],
        ],
      ),
    );
  }

  Widget _menuTile({
    String? key,
    required IconData icon,
    required String title,
    String? trailingText,
    bool isDanger = false,
    bool showChevron = true,
    VoidCallback? onTap,
  }) {
    final color = isDanger ? Colors.redAccent : WebPalette.neutral900;
    return InkWell(
      key: key == null ? null : Key(key),
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        child: Row(
          children: [
            Icon(icon, size: 22, color: isDanger ? Colors.redAccent : WebPalette.neutral700),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                title,
                style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w500, color: color),
              ),
            ),
            if (trailingText != null) ...[
              Text(trailingText, style: const TextStyle(fontSize: 13.5, color: WebPalette.neutral500)),
              const SizedBox(width: 4),
            ],
            if (showChevron) const Icon(Icons.chevron_right_rounded, size: 20, color: WebPalette.neutral400),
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
          style: ElevatedButton.styleFrom(backgroundColor: WebPalette.info500, foregroundColor: Colors.white),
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
    final filtered = rankedSearch<ChatPerson>(widget.people, _query, names: (p) => [ChatNames.searchText(p.id, p.fullName), p.email]);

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
                  style: const TextStyle(fontSize: 12.5, color: WebPalette.neutral500, fontWeight: FontWeight.w500),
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
              decoration: BoxDecoration(color: WebPalette.neutral100, borderRadius: BorderRadius.circular(10)),
              child: TextField(
                controller: _searchController,
                focusNode: _searchFocus,
                onChanged: (v) => setState(() => _query = v.trim()),
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search, size: 18, color: WebPalette.neutral400),
                  suffixIcon: _query.isNotEmpty
                      ? ChatSearchClearButton(
                          controller: _searchController,
                          focusNode: _searchFocus,
                          onCleared: () => setState(() => _query = ''),
                        )
                      : null,
                  hintText: 'Tìm theo tên hoặc email...',
                  hintStyle: const TextStyle(fontSize: 12.5, color: WebPalette.neutral400),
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
                      child: Text('Không tìm thấy nhân sự phù hợp', style: TextStyle(color: WebPalette.neutral400)),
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
