import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import '../../../../../core/realtime/realtime_service.dart';
import '../../../../workspace/data/datasources/workspace_chat_inbox_api.dart';
import '../../../../workspace/data/datasources/workspace_remote_datasource.dart';
import '../../../../workspace/data/datasources/workspace_task_detail_api.dart';
import '../../thread/work_chat_channel_resolver.dart';
import 'work_chat_thread_launcher.dart';
import '../../../../workspace/data/services/workspace_service.dart';
import '../../../../../core/utils/user_resolver.dart';
import 'chat_conversation_actions.dart';

/// Tab "Công việc" trong khung chat nội bộ: Hộp thư trao đổi công việc (`/api/workspace/v1/chat-inbox`).
class WorkspaceChatInboxView extends StatefulWidget {
  final ValueChanged<int>? onUnreadChanged;
  final String? initialWorkChatId;

  const WorkspaceChatInboxView({super.key, this.onUnreadChanged, this.initialWorkChatId});

  @override
  State<WorkspaceChatInboxView> createState() => _WorkspaceChatInboxViewState();
}

class _WorkspaceChatInboxViewState extends State<WorkspaceChatInboxView> {
  final WorkspaceChatInboxApi _api = WorkspaceChatInboxApi();
  final WorkspaceService _workspaceService = WorkspaceService();
  final TextEditingController _searchCtrl = TextEditingController();

  List<WorkspaceChatInboxItem> _items = [];
  List<WorkspaceChatInboxProject> _projects = [];
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = false;
  int _page = 1;
  String _query = '';
  String _filter = 'all'; // 'all' | 'unread' | 'mentions'
  String? _selectedProjectId;
  bool _openedInitialDeepLink = false;
  VoidCallback? _offRealtime;
  Timer? _realtimeDebounce;
  Timer? _searchDebounce;
  final ScrollController _scrollCtrl = ScrollController();

  /// Mỗi lần tải 10 kênh; kéo xuống gần cuối thì tải tiếp 10 kênh nữa.
  static const int _pageSize = 10;

  @override
  void initState() {
    super.initState();
    _scrollCtrl.addListener(_onScroll);
    _loadInitial();
    unawaited(_loadProjects());
    // Mục 5 & 6: nhận `workspace.chat.changed` (kể cả `change == 'prefs'`) -> làm mới hộp thư + tổng chưa đọc.
    _offRealtime = RealtimeService.instance.listen(
      'workspace.chat.changed',
      (_) => _scheduleSilentRefresh(),
      onReconnected: _scheduleSilentRefresh,
    );
  }

  @override
  void dispose() {
    _offRealtime?.call();
    _realtimeDebounce?.cancel();
    _searchDebounce?.cancel();
    _scrollCtrl.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollCtrl.hasClients) return;
    final pos = _scrollCtrl.position;
    if (pos.pixels >= pos.maxScrollExtent - 240) unawaited(_loadMore());
  }

  Future<void> _loadProjects() async {
    final res = await _api.loadInboxProjects();
    if (mounted && res.data != null) {
      setState(() => _projects = res.data!);
    }
  }

  void _scheduleSilentRefresh() {
    _realtimeDebounce?.cancel();
    _realtimeDebounce = Timer(const Duration(milliseconds: 300), () {
      if (mounted) _loadInitial(silent: true);
    });
  }

  void _onSearchChanged(String v) {
    setState(() => _query = v);
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 300), () {
      if (mounted) _loadInitial(silent: true);
    });
  }

  Future<void> _loadInitial({bool silent = false}) async {
    if (!silent && mounted) setState(() => _loading = true);
    final pageFuture = _api.loadInbox(
      page: 1,
      // Làm mới ngầm giữ nguyên số kênh đã cuộn tới, để danh sách không bị co về 10 mục.
      limit: silent && _items.length > _pageSize ? _items.length : _pageSize,
      q: _query,
      filter: _filter,
      projectId: _selectedProjectId,
    );
    final unreadFuture = _api.loadUnread();
    final pageRes = await pageFuture;
    final unreadRes = await unreadFuture;
    if (!mounted) return;
    final page = pageRes.data;
    final unread = unreadRes.data;
    if (unread != null) {
      widget.onUnreadChanged?.call(unread.total);
    }
    setState(() {
      if (page != null) {
        _items = page.items;
        _page = (page.items.length / _pageSize).ceil().clamp(1, 1 << 30);
        _hasMore = page.hasMore;
      }
      _loading = false;
    });

    // Tự động mở luồng chat công việc/dự án từ deep-link `#chat/work/<id>` nếu có.
    final deepId = widget.initialWorkChatId;
    if (!_openedInitialDeepLink && deepId != null && deepId.isNotEmpty) {
      _openedInitialDeepLink = true;
      final found = _items.where((it) => it.workItemId.toLowerCase() == deepId.toLowerCase()).firstOrNull;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (found != null) {
          _openChannel(found);
        } else {
          unawaited(_openUnlistedChannel(deepId));
        }
      });
    }
  }

  /// Kênh không nằm trong các trang hộp thư đã tải (web `find` + thử công việc rồi dự án): hỏi máy chủ id đó là công việc
  /// hay dự án để gọi đúng đường dẫn (`work_item` / `project`), không coi kênh chung của dự án là công việc.
  Future<void> _openUnlistedChannel(String id) async {
    final resolved = await resolveWorkChatChannel(
      id,
      known: _items,
      loadWorkItem: (workItemId) async {
        final res = await WorkspaceTaskDetailApi().getWorkItem(workItemId);
        return res.ok && res.data != null && res.data!.isNotEmpty ? unwrapWorkspaceRecord(res.data) : null;
      },
      loadProject: (projectId) async {
        try {
          final raw = await WorkspaceRemoteDataSource().getProjectDetailRaw(projectId);
          final map = unwrapWorkspaceRecord(raw);
          return map['id'] == null ? null : map;
        } catch (_) {
          return null;
        }
      },
    );
    if (!mounted) return;
    if (resolved == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Không mở được trao đổi này: công việc/dự án không còn hoặc bạn không có quyền xem.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    await openWorkChatThread(
      context,
      channel: resolved.channel,
      workspace: _workspaceService,
      title: resolved.title,
      subtitle: resolved.subtitle,
    );
    if (mounted) unawaited(_loadInitial(silent: true));
  }

  Future<void> _loadMore() async {
    if (_loadingMore || !_hasMore) return;
    setState(() => _loadingMore = true);
    final nextPage = _page + 1;
    final res = await _api.loadInbox(
      page: nextPage,
      limit: _pageSize,
      q: _query,
      filter: _filter,
      projectId: _selectedProjectId,
    );
    if (!mounted) return;
    final page = res.data;
    setState(() {
      if (page != null) {
        final seen = _items.map((e) => '${e.kind}:${e.workItemId}').toSet();
        _items = [..._items, ...page.items.where((e) => !seen.contains('${e.kind}:${e.workItemId}'))];
        _page = page.page;
        _hasMore = page.hasMore;
      }
      _loadingMore = false;
    });
  }

  Future<void> _markAllRead() async {
    final res = await _api.markAllInboxRead();
    if (!mounted) return;
    if (res.ok) {
      final count = res.data ?? 0;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(count > 0 ? 'Đã đánh dấu đọc $count kênh công việc' : 'Tất cả kênh đã được đọc'),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
        ),
      );
      await _loadInitial(silent: true);
    }
  }

  Future<void> _openProjectPicker() async {
    final picked = await showAppModalBottomSheet<String?>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
      builder: (ctx) => SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(ctx).height * 0.55,
          child: Column(
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 14, 16, 8),
                child: Row(
                  children: [Text('Lọc theo dự án', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700))],
                ),
              ),
              Expanded(
                child: ListView(
                  children: [
                    ListTile(
                      dense: true,
                      leading: const Icon(Icons.apps_rounded, size: 18),
                      title: const Text('Tất cả dự án'),
                      trailing: _selectedProjectId == null
                          ? const Icon(Icons.check_rounded, color: Color(0xFF2563EB), size: 18)
                          : null,
                      onTap: () => Navigator.pop(ctx, ''),
                    ),
                    for (final p in _projects)
                      ListTile(
                        dense: true,
                        leading: const Icon(Icons.folder_outlined, size: 18),
                        title: Text(p.label, maxLines: 1, overflow: TextOverflow.ellipsis),
                        trailing: _selectedProjectId == p.id
                            ? const Icon(Icons.check_rounded, color: Color(0xFF2563EB), size: 18)
                            : null,
                        onTap: () => Navigator.pop(ctx, p.id),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted || picked == null) return;
    setState(() => _selectedProjectId = picked.isEmpty ? null : picked);
    await _loadInitial();
  }

  Future<void> _openChannel(WorkspaceChatInboxItem item) async {
    if (item.hasUnread) {
      unawaited(_api.markInboxRead(item.workItemId).then((_) => _loadInitial(silent: true)));
    }
    // Web `WorkThreadView`: tên gợi nhớ (nếu có) là tiêu đề, tên công việc thật xuống dòng phụ.
    final opened = workChatOfInboxItem(item);
    await openWorkChatThread(
      context,
      channel: opened.channel,
      workspace: _workspaceService,
      title: opened.title,
      subtitle: opened.subtitle,
    );
    // Quay lại: làm mới số chưa đọc và dòng cuối của hộp thư.
    if (mounted) unawaited(_loadInitial(silent: true));
  }

  Future<void> _handleLongPress(WorkspaceChatInboxItem item) async {
    final action = await showMessengerConversationMenu(
      context: context,
      title: item.displayTitle,
      isUnread: item.hasUnread,
      isPinned: item.isPinned,
      isMuted: item.muted,
      canSetAlias: true,
      hasAlias: (item.alias ?? '').isNotEmpty,
      muteNote: item.muted ? chatMuteNote(item.mutedUntil) : null,
    );
    if (!mounted || action == null) return;
    switch (action) {
      case ConversationMenuAction.toggleRead:
        if (item.hasUnread) {
          await _api.markInboxRead(item.workItemId);
          await _api.updatePrefs(item.workItemId, markedUnread: false);
        } else {
          await _api.updatePrefs(item.workItemId, markedUnread: true);
        }
        await _loadInitial(silent: true);
        break;
      case ConversationMenuAction.togglePin:
        await _api.updatePrefs(item.workItemId, pinned: !item.isPinned);
        await _loadInitial(silent: true);
        break;
      case ConversationMenuAction.toggleMute:
        if (item.muted) {
          await _api.updatePrefs(item.workItemId, muted: false, clearMutedUntil: true);
        } else {
          final pick = await showMuteDurationSheet(context);
          if (!mounted || !pick.selected) return;
          await _api.updatePrefs(item.workItemId, muted: true, mutedUntil: pick.mutedUntil);
        }
        await _loadInitial(silent: true);
        break;
      case ConversationMenuAction.setAlias:
        final res = await showDialog<({bool saved, String? alias})>(
          context: context,
          builder: (_) => _WorkspaceAliasDialog(title: item.workItemTitle, currentAlias: item.alias),
        );
        if (!mounted || res == null || !res.saved) return;
        await _api.updatePrefs(item.workItemId, alias: res.alias, clearAlias: res.alias == null);
        await _loadInitial(silent: true);
        break;
      case ConversationMenuAction.renameGroup:
      case ConversationMenuAction.addToGroup:
        // Chỉ có ở chat nội bộ (web `canAddToGroup: false`, không có "Đổi tên nhóm" cho kênh công việc).
        break;
      case ConversationMenuAction.hide:
        await _api.updatePrefs(item.workItemId, hidden: true);
        await _loadInitial(silent: true);
        break;
      case ConversationMenuAction.delete:
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Xoá trao đổi công việc phía mình?'),
            content: Text('Ẩn và xoá lịch sử cũ của "${item.displayTitle}" phía bạn? Người khác vẫn xem bình thường.'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Huỷ')),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: const Color(0xFFDC2626)),
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Xoá'),
              ),
            ],
          ),
        );
        if (confirmed != true || !mounted) return;
        await _api.deleteInboxItem(item.workItemId);
        await _loadInitial(silent: true);
        break;
    }
  }

  String _fmtTime(String iso) {
    final dt = DateTime.tryParse(iso)?.toLocal();
    if (dt == null) return '';
    final now = DateTime.now();
    if (dt.year == now.year && dt.month == now.month && dt.day == now.day) {
      return '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
    }
    return '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _items;
    final selectedProject = _selectedProjectId == null
        ? null
        : _projects.where((p) => p.id == _selectedProjectId).firstOrNull;

    return RefreshIndicator(
      onRefresh: () => _loadInitial(),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _searchCtrl,
                    onChanged: _onSearchChanged,
                    decoration: InputDecoration(
                      hintText: 'Tìm trao đổi công việc, mã dự án...',
                      hintStyle: const TextStyle(fontSize: 13, color: Color(0xFF94A3B8)),
                      prefixIcon: const Icon(Icons.search_rounded, size: 18, color: Color(0xFF94A3B8)),
                      suffixIcon: _query.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear_rounded, size: 16),
                              onPressed: () {
                                _searchCtrl.clear();
                                _onSearchChanged('');
                              },
                            )
                          : null,
                      isDense: true,
                      filled: true,
                      fillColor: const Color(0xFFF1F5F9),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  height: 40,
                  decoration: BoxDecoration(color: const Color(0xFFF1F5F9), borderRadius: BorderRadius.circular(10)),
                  child: IconButton(
                    icon: const Icon(Icons.done_all_rounded, size: 20, color: Color(0xFF0F172A)),
                    tooltip: 'Đánh dấu đã đọc tất cả',
                    onPressed: _markAllRead,
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final opt in const [('all', 'Tất cả'), ('unread', 'Chưa đọc'), ('mentions', 'Nhắc tôi')])
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        label: Text(opt.$2, style: const TextStyle(fontSize: 11.5)),
                        selected: _filter == opt.$1,
                        visualDensity: VisualDensity.compact,
                        onSelected: (_) {
                          if (_filter != opt.$1) {
                            setState(() => _filter = opt.$1);
                            _loadInitial();
                          }
                        },
                      ),
                    ),
                  if (_projects.isNotEmpty)
                    ActionChip(
                      avatar: Icon(
                        Icons.folder_outlined,
                        size: 14,
                        color: selectedProject != null ? const Color(0xFF2563EB) : const Color(0xFF475569),
                      ),
                      label: Text(
                        selectedProject?.label ?? 'Dự án',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: selectedProject != null ? const Color(0xFF1D4ED8) : const Color(0xFF334155),
                        ),
                      ),
                      visualDensity: VisualDensity.compact,
                      onPressed: _openProjectPicker,
                    ),
                ],
              ),
            ),
          ),
          Expanded(
            child: _loading && _items.isEmpty
                ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
                : filtered.isEmpty
                ? ListView(
                    children: const [
                      SizedBox(height: 80),
                      Center(
                        child: Text(
                          'Chưa có trao đổi công việc nào liên quan tới bạn.',
                          style: TextStyle(fontSize: 13, color: Color(0xFF94A3B8)),
                        ),
                      ),
                    ],
                  )
                : ListView.separated(
                    controller: _scrollCtrl,
                    padding: const EdgeInsets.fromLTRB(14, 4, 14, 24),
                    itemCount: filtered.length + (_hasMore ? 1 : 0),
                    separatorBuilder: (_, _) => const SizedBox(height: 6),
                    itemBuilder: (_, i) {
                      if (i == filtered.length) {
                        return const Padding(
                          padding: EdgeInsets.symmetric(vertical: 14),
                          child: Center(
                            child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                          ),
                        );
                      }
                      final item = filtered[i];
                      final sender = (item.lastMessageSenderId ?? '').isNotEmpty
                          ? UserResolver.resolveName(item.lastMessageSenderId!)
                          : '';
                      final preview = item.lastMessageBody.isNotEmpty
                          ? (sender.isNotEmpty ? '$sender: ${item.lastMessageBody}' : item.lastMessageBody)
                          : (item.lastMessageHasAttachment ? '$sender đã gửi tệp đính kèm' : 'Mở trao đổi công việc');
                      return InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => _openChannel(item),
                        onLongPress: () => _handleLongPress(item),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: item.isPinned ? const Color(0xFF93C5FD) : const Color(0xFFE2E8F0),
                            ),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                width: 40,
                                height: 40,
                                decoration: BoxDecoration(
                                  color: const Color(0xFFEFF6FF),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                alignment: Alignment.center,
                                child: const Icon(Icons.work_outline_rounded, size: 20, color: Color(0xFF2563EB)),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        if (item.isPinned) ...[
                                          const Icon(Icons.push_pin_rounded, size: 12, color: Color(0xFF2563EB)),
                                          const SizedBox(width: 4),
                                        ],
                                        Expanded(
                                          child: Text(
                                            item.displayTitle,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 13.5,
                                              fontWeight: item.hasUnread ? FontWeight.w700 : FontWeight.w600,
                                              color: const Color(0xFF0F172A),
                                            ),
                                          ),
                                        ),
                                        if (item.muted)
                                          const Padding(
                                            padding: EdgeInsets.only(left: 4),
                                            child: Icon(
                                              Icons.notifications_off_outlined,
                                              size: 13,
                                              color: Color(0xFF94A3B8),
                                            ),
                                          ),
                                        const SizedBox(width: 6),
                                        Text(
                                          _fmtTime(item.lastMessageAt),
                                          style: const TextStyle(fontSize: 11, color: Color(0xFF94A3B8)),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '${item.projectCode} · ${item.projectName}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                                    ),
                                    const SizedBox(height: 3),
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            preview,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: item.hasUnread ? FontWeight.w600 : FontWeight.w400,
                                              color: item.hasUnread ? const Color(0xFF0F172A) : const Color(0xFF64748B),
                                            ),
                                          ),
                                        ),
                                        if (item.hasUnread) ...[
                                          const SizedBox(width: 8),
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                            decoration: BoxDecoration(
                                              color: item.muted ? const Color(0xFF94A3B8) : const Color(0xFFEF4444),
                                              borderRadius: BorderRadius.circular(10),
                                            ),
                                            child: Text(
                                              item.unread > 0 ? (item.unread > 99 ? '99+' : '${item.unread}') : '1',
                                              style: const TextStyle(
                                                fontSize: 10,
                                                fontWeight: FontWeight.bold,
                                                color: Colors.white,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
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

class _WorkspaceAliasDialog extends StatefulWidget {
  final String title;
  final String? currentAlias;
  const _WorkspaceAliasDialog({required this.title, this.currentAlias});

  @override
  State<_WorkspaceAliasDialog> createState() => _WorkspaceAliasDialogState();
}

class _WorkspaceAliasDialogState extends State<_WorkspaceAliasDialog> {
  late final TextEditingController _ctrl = TextEditingController(text: widget.currentAlias ?? '');

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Tên gợi nhớ kênh công việc', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Chỉ riêng bạn thấy tên gợi nhớ này cho "${widget.title}". Để trống để xoá.',
            style: const TextStyle(fontSize: 12.5, color: Color(0xFF475569)),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _ctrl,
            autofocus: true,
            maxLength: 100,
            decoration: const InputDecoration(
              labelText: 'Tên gợi nhớ (tối đa 100 ký tự)',
              border: OutlineInputBorder(),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Huỷ')),
        FilledButton(
          onPressed: () {
            final v = _ctrl.text.trim();
            Navigator.pop(context, (saved: true, alias: v.isEmpty ? null : v));
          },
          child: const Text('Lưu'),
        ),
      ],
    );
  }
}
