import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';
import 'chat_search_clear_button.dart';
import '../../../../../core/utils/app_toast.dart';
import '../../../../workspace/data/models/workspace_models.dart';
import '../../../../workspace/presentation/widgets/sheets/workspace_sheets.dart';
import '../../../../workspace/presentation/widgets/sheets/workspace_standalone_task_detail_sheet.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import '../../../../../core/realtime/realtime_service.dart';
import '../../../../workspace/data/datasources/workspace_chat_inbox_api.dart';
import '../../../../workspace/data/datasources/workspace_remote_datasource.dart';
import '../../../../workspace/data/datasources/workspace_task_detail_api.dart';
import '../../thread/work_chat_channel_resolver.dart';
import '../../thread/work_chat_grouping.dart';
import 'work_chat_thread_launcher.dart';
import '../../../../workspace/data/services/workspace_service.dart';
import '../../../../../core/utils/user_resolver.dart';
import 'chat_conversation_actions.dart';

/// Tab "Công việc" trong khung chat nội bộ: Hộp thư trao đổi công việc (`/api/workspace/v1/chat-inbox`).
class WorkspaceChatInboxView extends StatefulWidget {
  final ValueChanged<int>? onUnreadChanged;
  final String? initialWorkChatId;

  /// Chỉ để test: thay API thật và hành vi mở kênh.
  final WorkspaceChatInboxApi? api;
  final Future<void> Function(WorkspaceChatInboxItem item)? openChannelOverride;

  const WorkspaceChatInboxView({
    super.key,
    this.onUnreadChanged,
    this.initialWorkChatId,
    this.api,
    this.openChannelOverride,
  });

  @override
  State<WorkspaceChatInboxView> createState() => _WorkspaceChatInboxViewState();
}

class _WorkspaceChatInboxViewState extends State<WorkspaceChatInboxView> {
  late final WorkspaceChatInboxApi _api = widget.api ?? WorkspaceChatInboxApi();
  final WorkspaceService _workspaceService = WorkspaceService();
  final TextEditingController _searchCtrl = TextEditingController();
  final FocusNode _searchFocus = FocusNode();

  List<WorkspaceChatInboxItem> _items = [];
  List<WorkspaceChatInboxProject> _projects = [];
  bool _loading = true;
  bool _loadingMore = false;
  int _generation = 0;
  final Set<String> _expanded = <String>{};
  List<WorkChatProjectGroup> _groups = const [];
  String _query = '';
  String _filter = 'all'; // 'all' | 'unread' | 'mentions'
  String? _selectedProjectId;
  bool _openedInitialDeepLink = false;
  VoidCallback? _offRealtime;
  Timer? _realtimeDebounce;
  Timer? _searchDebounce;

  /// Máy chủ trả tối đa 50 kênh mỗi trang. Danh sách gom theo dự án nên cần đủ kênh để tổng chưa đọc của dự án đúng:
  /// trang đầu hiện ngay, các trang sau nạp nối tiếp (tối đa `_maxPages` trang).
  static const int _pageSize = 50;
  static const int _groupPageSize = 20;
  static const int _maxPages = 40;

  @override
  void initState() {
    super.initState();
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
    _searchCtrl.dispose();
    _searchFocus.dispose();
    super.dispose();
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
    final generation = ++_generation;
    if (!silent && mounted) setState(() => _loading = true);
    final unreadFuture = _api.loadUnread();
    var collected = <WorkspaceChatInboxItem>[];
    var failed = false;

    // Ưu tiên API gom theo dự án của máy chủ (phân trang theo dự án, tổng chưa đọc đúng luật web).
    final serverGroups = <WorkChatProjectGroup>[];
    final seenProjects = <String>{};
    var groupPage = 1;
    var groupsHasMore = true;
    var groupsOk = false;
    while (groupsHasMore && groupPage <= _maxPages) {
      final res = await _api.loadInboxGroups(page: groupPage, limit: _groupPageSize, q: _query, filter: _filter, projectId: _selectedProjectId);
      if (!mounted || generation != _generation) return;
      final page = res.data;
      if (page == null) break; // máy chủ cũ (404) hoặc lỗi mạng: dùng đường cũ bên dưới nếu chưa có gì
      groupsOk = true;
      for (final g in page.groups) {
        final converted = WorkChatProjectGroup.fromServer(g);
        if (converted != null && seenProjects.add(converted.projectId)) serverGroups.add(converted);
      }
      groupsHasMore = page.hasMore;
      groupPage++;
      _applyGroups(serverGroups, loadingMore: groupsHasMore);
    }

    if (!groupsOk) {
      // Dự phòng: máy chủ chưa có `chat-inbox/groups` → tải phẳng từng trang rồi gom ở máy.
      collected = <WorkspaceChatInboxItem>[];
      final seen = <String>{};
      var pageNo = 1;
      var hasMore = true;
      while (hasMore && pageNo <= _maxPages) {
        final res = await _api.loadInbox(
          page: pageNo,
          limit: _pageSize,
          q: _query,
          filter: _filter,
          projectId: _selectedProjectId,
        );
        if (!mounted || generation != _generation) return;
        final page = res.data;
        if (page == null) {
          failed = true;
          break;
        }
        for (final item in page.items) {
          if (seen.add('${item.kind}:${item.workItemId}')) collected.add(item);
        }
        hasMore = page.hasMore;
        pageNo++;
        // Trang đầu hiện ngay; các trang sau gộp dần vào danh sách.
        _applyItems(collected, loadingMore: hasMore);
      }
    }
    final unreadRes = await unreadFuture;
    if (!mounted || generation != _generation) return;
    final unread = unreadRes.data;
    if (unread != null) widget.onUnreadChanged?.call(unread.total);
    if (failed && collected.isEmpty) setState(() => _loading = false);
    if (groupsOk) {
      _applyGroups(serverGroups, loadingMore: false);
    } else if (!failed || collected.isNotEmpty) {
      _applyItems(collected, loadingMore: false);
    }

    // Tự động mở luồng chat công việc/dự án từ deep-link `#chat/work/<id>` nếu có.
    final deepId = widget.initialWorkChatId;
    if (!_openedInitialDeepLink && deepId != null && deepId.isNotEmpty) {
      _openedInitialDeepLink = true;
      final found = _items.where((it) => it.workItemId.toLowerCase() == deepId.toLowerCase()).firstOrNull;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (found != null) {
          setState(() => _expanded.add(found.projectId));
          _openChannel(found);
        } else {
          unawaited(_openUnlistedChannel(deepId));
        }
      });
    }
  }

  void _applyGroups(List<WorkChatProjectGroup> groups, {required bool loadingMore}) {
    setState(() {
      _groups = List.of(groups);
      _items = [for (final g in groups) ...g.channels];
      _loadingMore = loadingMore;
      _loading = false;
    });
  }

  void _applyItems(List<WorkspaceChatInboxItem> items, {required bool loadingMore}) {
    setState(() {
      _items = List.of(items);
      _groups = groupWorkChatByProject(_items);
      _loadingMore = loadingMore;
      _loading = false;
    });
  }

  void _toggleGroup(WorkChatProjectGroup group) {
    setState(() {
      if (!_expanded.remove(group.projectId)) _expanded.add(group.projectId);
    });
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
    if (widget.openChannelOverride != null) return widget.openChannelOverride!(item);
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
      detailLabel: item.isProject ? 'Xem chi tiết dự án' : 'Xem chi tiết công việc',
    );
    if (!mounted || action == null) return;
    switch (action) {
      case ConversationMenuAction.viewDetail:
        if (item.isProject) {
          await _openProjectDetail(item.projectId);
        } else {
          await _openWorkItemDetail(item);
        }
        break;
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
                    focusNode: _searchFocus,
                    onChanged: _onSearchChanged,
                    decoration: InputDecoration(
                      hintText: 'Tìm trao đổi công việc, mã dự án...',
                      hintStyle: const TextStyle(fontSize: 13, color: Color(0xFF94A3B8)),
                      prefixIcon: const Icon(Icons.search_rounded, size: 18, color: Color(0xFF94A3B8)),
                      suffixIcon: _query.isNotEmpty
                          ? ChatSearchClearButton(
                              controller: _searchCtrl,
                              focusNode: _searchFocus,
                              onCleared: () => _onSearchChanged(''),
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
          Expanded(child: _buildList()),
        ],
      ),
    );
  }

  /// Dòng dự án + (khi bung) các kênh con, dựng bằng builder để danh sách dài vẫn mượt.
  Widget _buildList() {
    if (_loading && _items.isEmpty) return const Center(child: CircularProgressIndicator(strokeWidth: 2));
    if (_groups.isEmpty) {
      return ListView(
        children: const [
          SizedBox(height: 80),
          Center(
            child: Text(
              'Chưa có trao đổi công việc nào liên quan tới bạn.',
              style: TextStyle(fontSize: 13, color: Color(0xFF94A3B8)),
            ),
          ),
        ],
      );
    }
    // Đang tìm kiếm: bung sẵn mọi dự án có kết quả để thấy ngay kênh khớp.
    final searching = _query.trim().isNotEmpty;
    final expanded = searching ? _groups.map((g) => g.projectId).toSet() : _expanded;
    final rows = flattenWorkChatRows(_groups, expanded);
    return ListView.builder(
      key: const Key('workChatProjectList'),
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 24),
      itemCount: rows.length + (_loadingMore ? 1 : 0),
      itemBuilder: (_, i) {
        if (i == rows.length) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 14),
            child: Center(child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))),
          );
        }
        final row = rows[i];
        return switch (row) {
          WorkChatGroupRow() => _projectRow(row),
          WorkChatChannelRow() => _channelRow(row),
        };
      },
    );
  }

  Widget _badge(int count, {required bool muted}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: muted ? const Color(0xFF94A3B8) : const Color(0xFFEF4444),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        count > 99 ? '99+' : '$count',
        style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.white),
      ),
    );
  }

  Widget _projectRow(WorkChatGroupRow row) {
    final group = row.group;
    final bold = group.hasUnread;
    final preview = workChatGroupPreview(group, (id) => UserResolver.resolveName(id));
    final meta = [
      if (group.projectCode.isNotEmpty) group.projectCode,
      '${group.workItemCount} công việc',
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: InkWell(
        key: Key('workChatProject-${group.projectId}'),
        borderRadius: BorderRadius.circular(14),
        onTap: () => _toggleGroup(group),
        onLongPress: () => _projectMenu(group),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: group.hasPinned ? const Color(0xFF93C5FD) : const Color(0xFFE2E8F0)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: const Color(0xFFFFF4E6), borderRadius: BorderRadius.circular(12)),
                alignment: Alignment.center,
                child: const Icon(Icons.folder_rounded, size: 21, color: Color(0xFFEA7A1A)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (group.hasPinned) ...[
                          const Padding(
                            padding: EdgeInsets.only(top: 3),
                            child: Icon(Icons.push_pin_rounded, size: 12, color: Color(0xFF2563EB)),
                          ),
                          const SizedBox(width: 4),
                        ],
                        // Tên dự án hiện ĐỦ (tối đa 3 dòng); giờ và mũi tên nằm ở hàng dưới nên không làm cắt tên.
                        Expanded(
                          child: Text(
                            group.title,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
                              color: const Color(0xFF0F172A),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Expanded(
                          child: Text(meta, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, color: Color(0xFF64748B))),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          _fmtTime(group.latest.lastMessageAt),
                          style: const TextStyle(fontSize: 11, color: Color(0xFF94A3B8)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            preview,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: bold ? FontWeight.w600 : FontWeight.w400,
                              color: bold ? const Color(0xFF0F172A) : const Color(0xFF64748B),
                            ),
                          ),
                        ),
                        if (group.hasUnread) ...[
                          const SizedBox(width: 8),
                          _badge(group.unread, muted: group.allUnreadMuted),
                        ],
                        const SizedBox(width: 4),
                        AnimatedRotation(
                          turns: row.expanded ? 0.5 : 0,
                          duration: const Duration(milliseconds: 160),
                          child: const Icon(Icons.expand_more_rounded, size: 20, color: Color(0xFF94A3B8)),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _channelRow(WorkChatChannelRow row) {
    final item = row.item;
    final unread = workChatUnreadOf(item);
    final preview = workChatMessagePreview(item, (id) => UserResolver.resolveName(id));
    return Padding(
      padding: EdgeInsets.only(left: 18, top: 4, bottom: row.last ? 2 : 0),
      child: InkWell(
        key: Key('workChatChannel-${item.workItemId}'),
        borderRadius: BorderRadius.circular(12),
        onTap: () => _openChannel(item),
        onLongPress: () => _handleLongPress(item),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: unread > 0 ? const Color(0xFFFFF9F2) : const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: item.isPinned ? const Color(0xFF93C5FD) : const Color(0xFFE8EDF3)),
          ),
          child: Row(
            children: [
              Icon(
                item.isProject ? Icons.forum_outlined : Icons.work_outline_rounded,
                size: 17,
                color: item.isProject ? const Color(0xFF7C3AED) : const Color(0xFF2563EB),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        if (item.isPinned) ...[
                          const Icon(Icons.push_pin_rounded, size: 11, color: Color(0xFF2563EB)),
                          const SizedBox(width: 3),
                        ],
                        Expanded(
                          child: Text(
                            workChatChannelTitle(item),
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: unread > 0 ? FontWeight.w700 : FontWeight.w600,
                              color: const Color(0xFF0F172A),
                            ),
                          ),
                        ),
                        if (item.muted)
                          const Padding(
                            padding: EdgeInsets.only(left: 4),
                            child: Icon(Icons.notifications_off_outlined, size: 12, color: Color(0xFF94A3B8)),
                          ),
                        const SizedBox(width: 6),
                        Text(_fmtTime(item.lastMessageAt), style: const TextStyle(fontSize: 10.5, color: Color(0xFF94A3B8))),
                      ],
                    ),
                    if (preview.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        preview,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: unread > 0 ? FontWeight.w600 : FontWeight.w400,
                          color: unread > 0 ? const Color(0xFF0F172A) : const Color(0xFF64748B),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (unread > 0) ...[const SizedBox(width: 8), _badge(unread, muted: item.muted)],
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _markChannelRead(WorkspaceChatInboxItem c) async {
    await _api.markInboxRead(c.workItemId);
    if (c.markedUnread) await _api.updatePrefs(c.workItemId, markedUnread: false);
  }

  Future<void> _openProjectDetail(String projectId) async {
    final project = await _workspaceService.getProjectDetail(projectId);
    if (!mounted) return;
    if (project == null) {
      AppToast.error(context, 'Không mở được dự án (không có quyền hoặc đã bị xoá).');
      return;
    }
    showWorkspaceProjectDetailSheet(context, project: project, service: _workspaceService);
  }

  Future<void> _openWorkItemDetail(WorkspaceChatInboxItem item) async {
    final res = await WorkspaceTaskDetailApi().getWorkItem(item.workItemId);
    if (!mounted) return;
    if (!res.ok || res.data == null || res.data!.isEmpty) {
      AppToast.error(context, res.error ?? 'Không mở được công việc.');
      return;
    }
    var task = StandaloneTaskItem.fromJson(res.data!);
    if (task.projectId == null && item.projectId.isNotEmpty) task = task.copyWith(projectId: item.projectId);
    showWorkspaceStandaloneTaskDetailSheet(context, task: task, service: _workspaceService, onRefresh: () => _loadInitial(silent: true));
  }

  /// Giữ lâu DÒNG DỰ ÁN: menu của dự án (xem chi tiết dự án, đọc hết, tắt/bật thông báo cả dự án).
  /// Menu của từng công việc con nằm ở `_handleLongPress` (không lẫn cấp).
  Future<void> _projectMenu(WorkChatProjectGroup group) async {
    final allMuted = group.channels.every((c) => c.muted);
    final pick = await showAppModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(group.title, maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.open_in_new_rounded),
              title: const Text('Xem chi tiết dự án'),
              onTap: () => Navigator.pop(ctx, 'detail'),
            ),
            ListTile(
              leading: const Icon(Icons.done_all_rounded),
              title: const Text('Đánh dấu đọc cả dự án'),
              enabled: group.hasUnread,
              onTap: () => Navigator.pop(ctx, 'read'),
            ),
            ListTile(
              leading: Icon(allMuted ? Icons.notifications_active_outlined : Icons.notifications_off_outlined),
              title: Text(allMuted ? 'Bật thông báo cả dự án' : 'Tắt thông báo cả dự án'),
              onTap: () => Navigator.pop(ctx, 'mute'),
            ),
          ],
        ),
      ),
    );
    if (pick == null || !mounted) return;
    switch (pick) {
      case 'detail':
        await _openProjectDetail(group.projectId);
        return;
      case 'read':
        await Future.wait([
          for (final c in group.channels)
            if (workChatUnreadOf(c) > 0) _markChannelRead(c),
        ]);
      case 'mute':
        if (allMuted) {
          await Future.wait([for (final c in group.channels) _api.updatePrefs(c.workItemId, muted: false, clearMutedUntil: true)]);
        } else {
          final choice = await showMuteDurationSheet(context);
          if (!mounted || !choice.selected) return;
          await Future.wait([
            for (final c in group.channels) _api.updatePrefs(c.workItemId, muted: true, mutedUntil: choice.mutedUntil),
          ]);
        }
    }
    if (mounted) await _loadInitial(silent: true);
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
