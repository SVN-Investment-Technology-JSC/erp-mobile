import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/chat_models.dart';
import '../../providers/auth_provider.dart';
import '../../providers/chat_provider.dart';
import '../../services/chat_service.dart';
import '../../utils/user_resolver.dart';
import '../../theme/colors.dart';
import 'chat_attachment_widgets.dart';
import 'chat_conversation_actions.dart';
import 'chat_thread_screen.dart';
import 'create_group_dialog.dart';
import '../../widgets/user_avatar.dart';

class ChatInternalView extends StatefulWidget {
  const ChatInternalView({super.key});

  @override
  State<ChatInternalView> createState() => _ChatInternalViewState();
}

class _ChatInternalViewState extends State<ChatInternalView> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  String? _swipedConversationId;
  final Set<String> _pinnedIds = {};
  final Map<String, bool> _unreadOverrides = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        final chat = context.read<ChatProvider>();
        chat.loadPeople();
        chat.loadConversations(silent: true);
        chat.loadPresence(silent: true);
      }
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _openConversation(ChatConversation conversation, String title, {String? subtitle}) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ChatThreadScreen(
          conversation: conversation,
          title: title,
          subtitle: subtitle,
        ),
      ),
    );
  }

  Future<void> _startDirectChat(ChatPerson person) async {
    final chatService = ChatService();
    final conv = await chatService.createDirectChat(person.id);
    if (conv != null && mounted) {
      _openConversation(conv, person.fullName, subtitle: person.email);
      context.read<ChatProvider>().loadConversations(silent: true);
    }
  }

  void _openCreateGroup(List<ChatPerson> people) {
    showDialog(
      context: context,
      builder: (_) => CreateGroupDialog(
        people: people,
        onCreated: (conv) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Đã tạo nhóm "${conv.title ?? 'Nhóm mới'}" thành công'),
              backgroundColor: AppColors.emerald,
              behavior: SnackBarBehavior.floating,
            ),
          );
          _openConversation(conv, conv.title ?? 'Nhóm mới');
          context.read<ChatProvider>().loadConversations(silent: true);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = context.watch<AuthProvider>();
    final chatProvider = context.watch<ChatProvider>();
    final myUserId = authProvider.userId ?? '';
    final conversations = chatProvider.conversations;
    final people = chatProvider.people;

    // Filter conversations & people by search query
    final q = _searchQuery.toLowerCase();
    final filteredConversations = conversations.where((c) {
      if (q.isEmpty) return true;
      final title = c.title?.toLowerCase() ?? '';
      final excerpt = c.lastMessage?.excerpt.toLowerCase() ?? '';
      if (title.contains(q) || excerpt.contains(q)) return true;
      if (c.kind == 'direct') {
        final peerId = (c.peerUserId != null && c.peerUserId!.isNotEmpty)
            ? c.peerUserId!
            : c.memberIds.firstWhere(
                (id) => id.toLowerCase() != myUserId.toLowerCase(),
                orElse: () => '',
              );
        final peer = chatProvider.personById(peerId);
        if (peer != null &&
            (peer.fullName.toLowerCase().contains(q) || peer.email.toLowerCase().contains(q))) {
          return true;
        }
      }
      return false;
    }).toList();

    final filteredPeople = q.isEmpty
        ? const <ChatPerson>[]
        : people
            .where((p) => p.fullName.toLowerCase().contains(q) || p.email.toLowerCase().contains(q))
            .toList();

    // Find "Tất cả nội bộ" (company channel)
    final companyConv = conversations.firstWhere(
      (c) => c.kind == 'company',
      orElse: () => ChatConversation(
        id: 'company',
        kind: 'company',
        title: 'Tất cả nội bộ',
        createdAt: '',
      ),
    );
    final recentConversations = filteredConversations
        .where((c) =>
            c.kind != 'company' &&
            (c.kind == 'group' ||
                c.lastMessage != null ||
                (c.lastMessageAt != null && c.lastMessageAt!.isNotEmpty) ||
                c.unreadCount > 0))
        .toList();
    // Đưa các cuộc trò chuyện đã ghim lên đầu danh sách
    recentConversations.sort((a, b) {
      final aPinned = _pinnedIds.contains(a.id);
      final bPinned = _pinnedIds.contains(b.id);
      if (aPinned && !bPinned) return -1;
      if (!aPinned && bPinned) return 1;
      return 0;
    });

    return RefreshIndicator(
      onRefresh: () async {
        await Future.wait([
          chatProvider.loadConversations(),
          chatProvider.loadPeople(force: true),
          chatProvider.loadPresence(),
        ]);
      },
      color: AppColors.emerald,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 1. Search Bar & Create Group Action
                  Row(
                    children: [
                      Expanded(
                        child: Container(
                          height: 40,
                          decoration: BoxDecoration(
                            color: const Color(0xFFF1F5F9),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: TextField(
                            controller: _searchController,
                            onChanged: (val) => setState(() => _searchQuery = val.trim()),
                            decoration: InputDecoration(
                              prefixIcon: const Icon(Icons.search, size: 20, color: Color(0xFF94A3B8)),
                              suffixIcon: _searchQuery.isNotEmpty
                                  ? IconButton(
                                      icon: const Icon(Icons.clear, size: 16, color: Color(0xFF94A3B8)),
                                      onPressed: () {
                                        _searchController.clear();
                                        setState(() => _searchQuery = '');
                                      },
                                    )
                                  : null,
                              hintText: 'Tìm người hoặc nhóm...',
                              hintStyle: const TextStyle(fontSize: 13, color: Color(0xFF94A3B8)),
                              border: InputBorder.none,
                              contentPadding: const EdgeInsets.symmetric(vertical: 9),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        height: 40,
                        decoration: BoxDecoration(
                          color: AppColors.emerald.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: IconButton(
                          icon: const Icon(Icons.group_add_outlined, color: AppColors.emerald, size: 20),
                          tooltip: 'Tạo nhóm',
                          onPressed: () => _openCreateGroup(people),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 14),

                  // 2. Company Pinned Channel: "Tất cả nội bộ"
                  _buildCompanyChannelCard(companyConv),

                  const SizedBox(height: 16),
                ],
              ),
            ),
          ),

          // 3. Section: Conversations List (virtualized)
          if (recentConversations.isNotEmpty) ...[
            const SliverPadding(
              padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
              sliver: SliverToBoxAdapter(
                child: Text(
                  'Gần đây',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF64748B),
                    letterSpacing: 0.5,
                  ),
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              sliver: SliverList.builder(
                itemCount: recentConversations.length,
                itemBuilder: (context, index) => _buildConversationRow(
                  recentConversations[index],
                  myUserId,
                  chatProvider,
                ),
              ),
            ),
          ] else if (_searchQuery.isEmpty)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              sliver: SliverToBoxAdapter(
                child: Container(
                  padding: const EdgeInsets.all(20),
                  alignment: Alignment.center,
                  child: const Text(
                    'Chưa có cuộc trò chuyện nào. Nhập tên đồng nghiệp ở trên để bắt đầu nhắn tin.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Color(0xFF94A3B8), fontSize: 13),
                  ),
                ),
              ),
            ),

          // 4. Section: People Directory (chỉ hiển thị khi đang tìm kiếm để bắt đầu chat mới)
          if (_searchQuery.isNotEmpty) ...[
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              sliver: SliverToBoxAdapter(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Mọi người trong công ty',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF64748B),
                        letterSpacing: 0.5,
                      ),
                    ),
                    Text(
                      '${filteredPeople.length} nhân sự',
                      style: const TextStyle(fontSize: 11.5, color: Color(0xFF94A3B8)),
                    ),
                  ],
                ),
              ),
            ),

            if (filteredPeople.isEmpty)
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                sliver: SliverToBoxAdapter(
                  child: Container(
                    padding: const EdgeInsets.all(20),
                    alignment: Alignment.center,
                    child: const Text(
                      'Không tìm thấy nhân sự phù hợp',
                      style: TextStyle(color: Color(0xFF94A3B8), fontSize: 13),
                    ),
                  ),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                sliver: SliverList.builder(
                  itemCount: filteredPeople.length,
                  itemBuilder: (context, index) => _buildPersonRow(filteredPeople[index], chatProvider),
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildCompanyChannelCard(ChatConversation companyConv) {
    return InkWell(
      onTap: () => _openConversation(companyConv, 'Tất cả nội bộ', subtitle: 'Kênh chat toàn thể công ty'),
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.amber.shade50.withValues(alpha: 0.8),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.amber.shade300, width: 1.2),
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: Colors.amber.shade600,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.apartment_rounded, color: Colors.white, size: 24),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Text(
                        'Tất cả nội bộ',
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF0F172A),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: Colors.amber.shade100,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          'Công ty',
                          style: TextStyle(fontSize: 10, color: Colors.amber.shade900, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    companyConv.lastMessage?.excerpt ?? 'Tin nhắn gửi đến toàn bộ nhân sự trong công ty',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.amber.shade900.withValues(alpha: 0.8),
                    ),
                  ),
                ],
              ),
            ),
            if (companyConv.unreadCount > 0)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.redAccent,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '${companyConv.unreadCount}',
                  style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildConversationRow(
    ChatConversation conv,
    String myUserId,
    ChatProvider chatProvider,
  ) {
    // Determine title
    String title = conv.title ?? '';
    String? peerUserId = conv.peerUserId;
    if (conv.kind == 'direct' && (peerUserId == null || peerUserId.isEmpty)) {
      peerUserId = conv.memberIds.firstWhere(
        (id) => id.toLowerCase() != myUserId.toLowerCase(),
        orElse: () => '',
      );
    }
    if (title.isEmpty && peerUserId != null && peerUserId.isNotEmpty) {
      final peer = chatProvider.personById(peerUserId);
      if (peer != null && peer.fullName.isNotEmpty && peer.fullName != 'Người dùng') {
        title = peer.fullName;
      } else {
        final resolved = UserResolver.resolveName(peerUserId, fallback: '');
        if (resolved.isNotEmpty && resolved != '—' && !UserResolver.isUuid(resolved)) {
          title = resolved;
        } else if (conv.lastMessage != null && conv.lastMessage!.senderId.toLowerCase() != myUserId.toLowerCase()) {
          final senderPerson = chatProvider.personById(conv.lastMessage!.senderId);
          if (senderPerson != null && senderPerson.fullName.isNotEmpty && senderPerson.fullName != 'Người dùng') {
            title = senderPerson.fullName;
          } else {
            final senderResolved = UserResolver.resolveName(conv.lastMessage!.senderId, fallback: '');
            if (senderResolved.isNotEmpty && senderResolved != '—' && !UserResolver.isUuid(senderResolved)) {
              title = senderResolved;
            }
          }
        }
        if (title.isEmpty) {
          if (peerUserId.contains('@')) {
            title = peerUserId.split('@').first;
          } else {
            title = 'Người dùng';
          }
        }
      }
    }
    if (title.isEmpty) title = conv.kind == 'group' ? 'Nhóm thảo luận' : 'Người dùng';

    final bool isDirect = conv.kind == 'direct';
    final bool isOnline = isDirect && peerUserId != null && peerUserId.isNotEmpty && chatProvider.isUserOnline(peerUserId);
    final lastMsg = conv.lastMessage;
    final hasUnread = _unreadOverrides[conv.id] ?? (conv.unreadCount > 0);
    final isPinned = _pinnedIds.contains(conv.id);
    final isMuted = conv.muted;

    Future<void> handleClearHistory() async {
      setState(() => _swipedConversationId = null);
      final confirm = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Xóa lịch sử trò chuyện?'),
          content: Text('Xóa toàn bộ lịch sử "$title" phía bạn? Người khác vẫn xem được bình thường.'),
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
      final ok = await chatProvider.clearHistory(conv.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(ok ? 'Đã xóa lịch sử "$title"' : 'Không thể xóa lịch sử trò chuyện'),
          backgroundColor: ok ? null : Colors.redAccent,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }

    Future<void> handleLongPress() async {
      if (_swipedConversationId != null) {
        setState(() => _swipedConversationId = null);
      }
      final action = await showMessengerConversationMenu(
        context: context,
        title: title,
        isUnread: hasUnread,
        isPinned: isPinned,
        isMuted: isMuted,
      );
      if (!mounted || action == null) return;
      switch (action) {
        case ConversationMenuAction.toggleRead:
          setState(() => _unreadOverrides[conv.id] = !hasUnread);
          if (hasUnread && conv.lastMessage != null) {
            await ChatService().markRead(conv.id, conv.lastMessage!.id);
            if (mounted) await chatProvider.loadConversations(silent: true);
          }
          break;
        case ConversationMenuAction.togglePin:
          setState(() {
            if (isPinned) {
              _pinnedIds.remove(conv.id);
            } else {
              _pinnedIds.add(conv.id);
            }
          });
          break;
        case ConversationMenuAction.toggleMute:
          final ok = await chatProvider.setMuted(conv.id, !isMuted);
          if (mounted && !ok) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Không thể cập nhật thông báo'), behavior: SnackBarBehavior.floating),
            );
          }
          break;
        case ConversationMenuAction.delete:
          await handleClearHistory();
          break;
      }
    }

    return SwipeableConversationRow(
      conversationId: conv.id,
      isOpen: _swipedConversationId == conv.id,
      onOpenChanged: () => setState(() => _swipedConversationId = conv.id),
      onDeleteTap: handleClearHistory,
      onLongPress: handleLongPress,
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isPinned ? AppColors.emerald.withValues(alpha: 0.35) : const Color(0xFFF1F5F9),
          ),
        ),
        child: ListTile(
          onTap: () {
            if (_swipedConversationId != null) {
              setState(() => _swipedConversationId = null);
              return;
            }
            if (_unreadOverrides[conv.id] == true) {
              setState(() => _unreadOverrides.remove(conv.id));
            }
            _openConversation(conv, title);
          },
          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          leading: ChatConversationAvatar(
            conversation: conv,
            displayName: title,
            size: 40,
            isOnline: isOnline,
          ),
        title: Row(
          children: [
            Expanded(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: hasUnread ? FontWeight.w800 : FontWeight.w600,
                  color: const Color(0xFF0F172A),
                ),
              ),
            ),
            if (isPinned)
              const Padding(
                padding: EdgeInsets.only(left: 4),
                child: Icon(Icons.push_pin_rounded, size: 13.5, color: AppColors.emerald),
              ),
            if (isMuted)
              const Padding(
                padding: EdgeInsets.only(left: 4),
                child: Icon(Icons.notifications_off_outlined, size: 13.5, color: Color(0xFF94A3B8)),
              ),
          ],
        ),
        subtitle: Text(
          () {
            if (lastMsg == null) return isOnline ? 'Đang trực tuyến' : 'Bắt đầu cuộc trò chuyện';
            if (lastMsg.isDeleted) return 'Tin nhắn đã được thu hồi';
            if (lastMsg.kind == 'system' && lastMsg.systemEvent != null) {
              final actor = lastMsg.senderId.toLowerCase() == myUserId.toLowerCase()
                  ? 'Bạn'
                  : (chatProvider.personById(lastMsg.senderId)?.fullName ??
                      UserResolver.resolveName(lastMsg.senderId, fallback: 'Thành viên'));
              final formatted = formatChatSystemEvent(
                lastMsg.systemEvent,
                actor,
                (uid) => uid.toLowerCase() == myUserId.toLowerCase()
                    ? 'Bạn'
                    : (chatProvider.personById(uid)?.fullName ??
                        UserResolver.resolveName(uid, fallback: 'Thành viên')),
              );
              if (formatted != null) return formatted;
            }
            if (lastMsg.excerpt.isNotEmpty) return lastMsg.excerpt;
            if (lastMsg.attachmentCount > 0) {
              return lastMsg.hasImage
                  ? (lastMsg.attachmentCount > 1 ? '${lastMsg.attachmentCount} ảnh' : 'Ảnh')
                  : '${lastMsg.attachmentCount} tệp đính kèm';
            }
            return isOnline ? 'Đang trực tuyến' : 'Bắt đầu cuộc trò chuyện';
          }(),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 12,
            fontStyle: lastMsg?.isDeleted == true ? FontStyle.italic : FontStyle.normal,
            color: (lastMsg == null && isOnline)
                ? const Color(0xFF10B981)
                : (hasUnread ? const Color(0xFF0F172A) : const Color(0xFF64748B)),
            fontWeight: (lastMsg == null && isOnline) || hasUnread ? FontWeight.w600 : FontWeight.normal,
          ),
        ),
        trailing: hasUnread
            ? Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.redAccent,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '${conv.unreadCount > 0 ? conv.unreadCount : 1}',
                  style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                ),
              )
            : (conv.lastMessageAt != null
                ? Text(
                    _formatTime(conv.lastMessageAt!),
                    style: const TextStyle(fontSize: 11, color: Color(0xFF94A3B8)),
                  )
                : null),
        ),
      ),
    );
  }

  Widget _buildPersonRow(ChatPerson person, ChatProvider chatProvider) {
    final isOnline = chatProvider.isUserOnline(person.id);
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFF1F5F9)),
      ),
      child: ListTile(
        onTap: () => _startDirectChat(person),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
        leading: Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [Color(0xFFFFC90A), Color(0xFFE8B400)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: UserAvatar(
                userId: person.id,
                name: person.fullName,
                size: 38,
                background: Colors.transparent,
                foreground: Color(0xFF18181B),
                fontSize: 13.5,
              ),
            ),
            if (isOnline)
              Positioned(
                right: 0,
                bottom: 0,
                child: Container(
                  width: 11,
                  height: 11,
                  decoration: BoxDecoration(
                    color: const Color(0xFF10B981),
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 2),
                  ),
                ),
              ),
          ],
        ),
        title: Text(
          person.fullName,
          style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: Color(0xFF0F172A)),
        ),
        subtitle: Row(
          children: [
            if (isOnline) ...[
              Container(
                width: 7,
                height: 7,
                margin: const EdgeInsets.only(right: 5),
                decoration: const BoxDecoration(
                  color: Color(0xFF10B981),
                  shape: BoxShape.circle,
                ),
              ),
              const Text(
                'Đang trực tuyến • ',
                style: TextStyle(fontSize: 11.5, color: Color(0xFF10B981), fontWeight: FontWeight.w600),
              ),
            ],
            Expanded(
              child: Text(
                person.email,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
              ),
            ),
          ],
        ),
        trailing: Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: const Color(0xFFF1F5F9),
            borderRadius: BorderRadius.circular(8),
          ),
          child: const Icon(Icons.chat_bubble_outline_rounded, size: 16, color: Color(0xFF64748B)),
        ),
      ),
    );
  }

  String _formatTime(String raw) {
    try {
      final parsed = DateTime.parse(raw);
      final dt = (parsed.isUtc || raw.endsWith('Z')) ? parsed.toLocal() : parsed;
      final now = DateTime.now();
      if (dt.year == now.year && dt.month == now.month && dt.day == now.day) {
        return '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
      }
      return '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}';
    } catch (_) {
      return '';
    }
  }
}

