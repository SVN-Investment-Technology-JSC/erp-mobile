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
import '../components/chat_info_kit.dart';
import '../components/chat_search_clear_button.dart';
import '../dialogs/create_group_dialog.dart';
import 'chat_reminders_sheet.dart';
import 'group_board_screens.dart';
import 'group_manage_screen.dart';
import 'group_members_screen.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';
import '../dialogs/leave_group_dialog.dart';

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

  bool get _isGroup => (_conv?.kind ?? 'group') == 'group';
  bool get _isCompany => _conv?.kind == 'company';
  bool get _isDirect => _conv?.kind == 'direct';

  /// Vai của mình trong nhóm: ưu tiên danh sách thành viên đã tải, rồi tới thông tin cuộc trò chuyện.
  /// Nhóm chung công ty: người có quyền quản lý cuộc chung được máy chủ coi như phó nhóm (`myRole` của cuộc), dù danh sách ghi thành viên.
  String? get _role => chatEffectiveRole(
    listedRole: _info?.roleOf(widget.myUserId),
    conversationRole: _conv?.myRole,
    companyWide: _isCompanyGroup,
  );
  bool get _isCompanyGroup => _conv?.companyWide ?? false;
  ChatGroupSettings get _settings => _info?.settings ?? _conv?.groupSettings ?? const ChatGroupSettings();
  bool get _isAdmin => _isGroup && chatIsGroupAdmin(_role);
  bool get _isOwner => _isGroup && _role == 'owner';

  /// Đổi tên/ảnh: nhóm theo quyền trong nhóm; kênh chung theo quyền quản lý; chat 1-1 không có ảnh/tên chung.
  bool get _canEditMeta =>
      (_isGroup && chatMayEditGroupMeta(role: _role, settings: _settings, companyWide: _isCompanyGroup, canManage: _conv?.canManage ?? false)) ||
      (_isCompany && (_conv?.canManage ?? false));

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
          companyWide: _isCompanyGroup,
          conversationRole: _conv?.myRole,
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
          companyWide: _isCompanyGroup,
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
    // null = huỷ; true = rời trong im lặng (chỉ trưởng/phó nhóm biết, như Zalo).
    final silent = await showLeaveGroupDialog(context, groupTitle: _title, isOwner: _isOwner);
    if (silent == null || !mounted) return;
    setState(() => _isMutating = true);
    final ok = await _chatService.leaveGroup(widget.conversationId, silent: silent);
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
        ? (_isCompanyGroup ? '${ChatConversation.companyGroupLabel} · $memberCount thành viên' : '$memberCount thành viên')
        : (_isCompany ? 'Kênh toàn công ty' : (chatProvider.personById(_conv?.peerUserId)?.email ?? ''));
    final canRename = _canEditMeta || _isDirect;

    return ChatInfoScaffold(
      title: 'Thông tin hội thoại',
      children: [
        // Ảnh + tên (bấm ảnh để đổi ảnh nhóm khi có quyền)
        ChatInfoHero(
          avatar: _conv != null
              ? ChatConversationAvatar(conversation: _conv!, displayName: _title, size: 84)
              : Container(
                  width: 84,
                  height: 84,
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(colors: [WebPalette.info400X6366f1, WebPalette.info500X4f46e5]),
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: const Icon(LucideIcons.users, color: Colors.white, size: 40),
                ),
          avatarEditable: _canEditMeta,
          onAvatarTap: (_canEditMeta && !_isMutating) ? () => _pickAndChangeGroupAvatar(chatProvider) : null,
          title: _title,
          titleKey: const Key('groupInfoTitle'),
          titleEditable: canRename,
          titleEditSlot: _isDirect ? MobileIconSlots.chatConversationAlias : MobileIconSlots.chatGroupRename,
          onTitleTap: canRename && !_isMutating ? (_isDirect ? () => _setAlias(chatProvider) : _openRenameDialog) : null,
          subtitle: subtitle,
        ),
        const SizedBox(height: 18),

        // Hàng nút nhanh
        ChatInfoQuickActions(
          children: [
            ChatInfoQuickAction(
              key: const Key('quickMute'),
              slot: MobileIconSlots.chatConversationMute,
              icon: _muted ? LucideIcons.bellOff : LucideIcons.bell,
              label: _muted ? 'Bật thông báo' : 'Tắt thông báo',
              isActive: _muted,
              onTap: _isMutating ? null : () => _toggleMute(chatProvider),
            ),
            // Cuộc chung (cũ hoặc nhóm chung công ty) luôn đứng đầu danh sách nên không có nút ghim.
            if (!_isCompany && !_isCompanyGroup)
              ChatInfoQuickAction(
                key: const Key('quickPin'),
                slot: MobileIconSlots.chatConversationPin,
                icon: LucideIcons.pin,
                label: _pinnedChat ? 'Bỏ ghim' : 'Ghim hội thoại',
                isActive: _pinnedChat,
                onTap: _isMutating ? null : () => _togglePinChat(chatProvider),
              ),
            if (_isGroup) ...[
              ChatInfoQuickAction(
                key: const Key('quickAdd'),
                slot: MobileIconSlots.chatGroupAddMember,
                icon: LucideIcons.userPlus,
                label: 'Thêm thành viên',
                onTap: _isMutating ? null : () => _openAddMembersDialog(chatProvider),
              ),
              if (_isAdmin)
                ChatInfoQuickAction(
                  key: const Key('quickManage'),
                  slot: MobileIconSlots.chatGroupManage,
                  icon: LucideIcons.settings,
                  label: 'Quản lý nhóm',
                  onTap: _isMutating ? null : _openManageScreen,
                ),
            ],
            if (_isDirect)
              ChatInfoQuickAction(
                key: const Key('quickCreateGroup'),
                slot: MobileIconSlots.chatGroupCreate,
                icon: LucideIcons.userPlus,
                label: 'Tạo nhóm trò chuyện',
                onTap: _isMutating ? null : () => _openCreateGroupFromDirect(chatProvider),
              ),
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
          ChatInfoCard(
            children: [
              ChatInfoTile(
                key: const Key('infoMembers'),
                slot: MobileIconSlots.chatGroupMembers,
                icon: LucideIcons.users,
                title: 'Thành viên nhóm',
                trailingText: '$memberCount',
                onTap: () => _openMembersScreen(chatProvider),
              ),
            ],
          ),
          const SizedBox(height: 14),
        ],

        // Bảng tin nhóm: nhắc hẹn, ghi chú, bình chọn
        ChatInfoCollapsible(
          toggleKey: const Key('infoBoard-toggle'),
          title: _isGroup ? 'Bảng tin nhóm' : 'Nhắc hẹn',
          children: [
            ChatInfoTile(
              key: const Key('infoReminders'),
              slot: MobileIconSlots.chatReminderList,
              icon: LucideIcons.alarmClock,
              title: 'Danh sách nhắc hẹn',
              onTap: () => showChatRemindersSheet(context, conversationId: widget.conversationId),
            ),
            if (_isGroup) ...[
              ChatInfoTile(key: const Key('infoNotes'), slot: MobileIconSlots.chatGroupNotes, icon: LucideIcons.stickyNote, title: 'Ghi chú', onTap: _openNotes),
              ChatInfoTile(key: const Key('infoPolls'), slot: MobileIconSlots.chatGroupPolls, icon: LucideIcons.chartColumn, title: 'Bình chọn', onTap: _openPolls),
            ],
          ],
        ),
        const SizedBox(height: 14),

        // Tin nhắn đã ghim
        if (_pins.isNotEmpty) ...[
          ChatInfoCollapsible(
            toggleKey: const Key('infoPins-toggle'),
            title: 'Tin nhắn đã ghim (${_pins.length})',
            children: [for (final pin in _pins) _pinTile(pin, chatProvider)],
          ),
          const SizedBox(height: 14),
        ],

        // Ảnh/Video, File, Link
        ChatInfoCard(
          children: [
            ChatInfoTile(
              key: const Key('infoMedia'),
              slot: MobileIconSlots.chatMediaPhotos,
              icon: LucideIcons.images,
              title: 'Ảnh/Video',
              onTap: () => _openSharedMediaScreen(chatProvider, 0),
            ),
            ChatInfoTile(
              key: const Key('infoFiles'),
              slot: MobileIconSlots.chatMediaFiles,
              icon: LucideIcons.file,
              title: 'File',
              onTap: () => _openSharedMediaScreen(chatProvider, 1),
            ),
            ChatInfoTile(key: const Key('infoLinks'), slot: MobileIconSlots.chatMediaLinks, icon: LucideIcons.link2, title: 'Link', onTap: () => _openSharedMediaScreen(chatProvider, 2)),
          ],
        ),
        const SizedBox(height: 18),

        // Thiết lập bảo mật
        const ChatInfoSectionLabel('Thiết lập bảo mật'),
        ChatInfoCard(
          children: [
            ChatInfoTile(
              key: const Key('infoHide'),
              slot: MobileIconSlots.chatConversationHide,
              icon: LucideIcons.eyeOff,
              title: 'Ẩn trò chuyện',
              onTap: _isMutating ? null : () => _hideChat(chatProvider),
            ),
            if (_isGroup && _info?.inviteToken != null) _linkTile(),
            if (_canEditMeta && _conv?.avatarVersion != null)
              ChatInfoTile(
                slot: MobileIconSlots.chatGroupRemoveAvatar,
                icon: LucideIcons.imageOff,
                title: _isGroup ? 'Gỡ ảnh đại diện nhóm' : 'Gỡ ảnh đại diện kênh',
                onTap: _isMutating ? null : () => _handleRemoveGroupAvatar(chatProvider),
              ),
            ChatInfoTile(
              key: const Key('infoClear'),
              slot: MobileIconSlots.chatConversationClearHistory,
              icon: LucideIcons.trash2,
              title: 'Xóa lịch sử trò chuyện',
              isDanger: true,
              showChevron: false,
              onTap: _isMutating ? null : () => _handleClearHistory(chatProvider),
            ),
            if (_isGroup)
              ChatInfoTile(
                key: const Key('infoLeave'),
                slot: MobileIconSlots.chatGroupLeave,
                icon: LucideIcons.logOut,
                title: 'Rời nhóm',
                isDanger: true,
                showChevron: false,
                onTap: _isMutating ? null : _leaveGroup,
              ),
            // Nhóm chung công ty không giải tán được (máy chủ cũng chặn).
            if (_isOwner && !_isCompanyGroup)
              ChatInfoTile(
                key: const Key('infoDissolve'),
                slot: MobileIconSlots.chatGroupDissolve,
                icon: LucideIcons.userX,
                title: 'Giải tán nhóm',
                isDanger: true,
                showChevron: false,
                onTap: _isMutating ? null : _dissolveGroup,
              ),
          ],
        ),
      ],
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
            BrandSlotIcon.lucide(MobileIconSlots.chatPinPinnedMessage, LucideIcons.pin, size: 18, color: WebPalette.info500),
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
                icon: BrandSlotIcon.lucide(MobileIconSlots.chatPinUnpin, LucideIcons.x, size: 18, color: WebPalette.neutral400),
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
          BrandSlotIcon.lucide(MobileIconSlots.chatGroupInviteLink, LucideIcons.link2, size: 22, color: WebPalette.neutral700),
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
            icon: BrandSlotIcon.lucide(MobileIconSlots.chatGroupInviteCopy, LucideIcons.copy, size: 19),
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
              children: [
                Expanded(
                  child: Text(
                    'Đã chọn ${_selectedIds.length}/${widget.people.length}',
                    style: const TextStyle(fontSize: 12.5, color: WebPalette.neutral500, fontWeight: FontWeight.w500),
                  ),
                ),
                if (filtered.isNotEmpty) ...[
                  const SizedBox(width: 8),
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
                  prefixIcon: const Icon(LucideIcons.search, size: 18, color: WebPalette.neutral400),
                  suffixIcon: _query.isNotEmpty
                      ? ChatSearchClearButton(
                          controller: _searchController,
                          focusNode: _searchFocus,
                          onCleared: () => setState(() => _query = ''),
                        )
                      : null,
                  hintText: 'Tìm theo tên...',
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
                            activeColor: AppColors.emerald, checkColor: Colors.white,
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
