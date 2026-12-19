import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../core/utils/app_toast.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../data/models/social_extra_models.dart';
import '../../data/models/social_models.dart';
import '../../data/services/social_service.dart';
import '../widgets/components/social_common_widgets.dart';
import '../widgets/components/social_post_card.dart';
import '../widgets/components/social_report_queue.dart';
import '../widgets/components/social_user_avatar.dart';
import '../widgets/sheets/social_comments_sheet.dart';
import '../widgets/sheets/social_create_post_sheet.dart';
import '../widgets/sheets/social_report_dialog.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

const _kPrimary = WebPalette.info500;
const _kMuted = WebPalette.neutral500;
const _kText = WebPalette.neutral900;
const _kBg = WebPalette.neutral100;

/// Mục của trang nhóm (web `GROUP_SECTIONS`): đường dẫn `/groups/<id>/<mục>`.
const socialGroupSections = ['feed', 'announcements', 'members', 'requests', 'topics', 'reports'];

/// Đoạn thứ hai của đường dẫn nhóm thành mục; thiếu hoặc lạ thì về bảng tin của nhóm (web `parseGroupSection`).
String socialParseGroupSection(String? section) => socialGroupSections.contains(section) ? section! : 'feed';

/// Các mục có trong trang nhóm theo quyền (web: Yêu cầu, Báo cáo chỉ cho quản trị nhóm; nhóm riêng tư chưa vào thì
/// chỉ có phần giới thiệu để gửi yêu cầu tham gia).
List<String> socialGroupTabsFor(SocialGroupDetail group) {
  if (!group.isFull) return const [];
  return [
    'feed',
    'announcements',
    'members',
    if (group.capabilities.canManage) ...['requests', 'reports'],
  ];
}

/// Trang một nhóm của Mạng nội bộ (web `GroupDetailView`): bảng tin, thông báo, thành viên, yêu cầu tham gia và hàng
/// đợi báo cáo vi phạm của nhóm (chủ nhóm/quản trị nhóm).
///
/// Mở từ thông báo: [SocialGroupScreen.fromLink] đọc `/modules/social/groups/<id>[/<mục>]?report=<id>`
/// (ví dụ báo cáo của nhóm `/groups/<id>/reports?report=<id>` mở thẳng mục Báo cáo và tô báo cáo đó).
class SocialGroupScreen extends StatefulWidget {
  final String groupId;

  /// Mục mở sẵn: `feed` | `announcements` | `members` | `requests` | `reports` (`topics` về bảng tin).
  final String? initialSection;

  /// Báo cáo được chỉ tới (`?report=`).
  final String? reportId;

  const SocialGroupScreen({super.key, required this.groupId, this.initialSection, this.reportId});

  /// Dựng màn từ liên kết web (tương đối hoặc tuyệt đối). Trả null khi liên kết không có mã nhóm.
  static SocialGroupScreen? fromLink(String link, {Key? key}) {
    final uri = Uri.tryParse(link.trim());
    if (uri == null) return null;
    final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
    final at = segments.indexOf('groups');
    if (at < 0 || segments.length <= at + 1) return null;
    final id = Uri.decodeComponent(segments[at + 1]);
    if (id.isEmpty) return null;
    final section = segments.length > at + 2 ? segments[at + 2] : null;
    final report = uri.queryParameters['report']?.trim();
    return SocialGroupScreen(
      key: key,
      groupId: id,
      initialSection: socialParseGroupSection(section),
      reportId: (report == null || report.isEmpty) ? null : report,
    );
  }

  @override
  State<SocialGroupScreen> createState() => _SocialGroupScreenState();
}

class _SocialGroupScreenState extends State<SocialGroupScreen> with TickerProviderStateMixin {
  SocialGroupDetail? _group;
  bool _loading = true;
  bool _busy = false;
  String? _error;
  List<String> _tabs = const [];
  TabController? _controller;
  int _membersKey = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  void _apply(SocialGroupDetail group, {bool first = false}) {
    final tabs = socialGroupTabsFor(group);
    final sameTabs = tabs.length == _tabs.length && List.generate(tabs.length, (i) => tabs[i] == _tabs[i]).every((e) => e);
    if (!sameTabs || _controller == null && tabs.isNotEmpty) {
      final current = _controller == null || _tabs.isEmpty ? null : _tabs[_controller!.index];
      _controller?.dispose();
      final requested = first ? socialParseGroupSection(widget.initialSection) : (current ?? 'feed');
      final initial = tabs.contains(requested) ? tabs.indexOf(requested) : 0;
      _controller = tabs.isEmpty ? null : TabController(length: tabs.length, vsync: this, initialIndex: initial);
      _tabs = tabs;
    }
    _group = group;
  }

  Future<void> _load({bool quiet = false}) async {
    if (!quiet) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final group = await SocialService().getGroupDetail(widget.groupId);
      if (!mounted) return;
      setState(() {
        _apply(group, first: _group == null);
        _loading = false;
        _membersKey++;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = SocialService.errorText(e, 'Không mở được nhóm này. Có thể nhóm đã bị xoá.');
        _loading = false;
      });
    }
  }

  Future<void> _join() async {
    final group = _group;
    if (group == null) return;
    String? message;
    if (group.isPrivate) {
      message = await socialAskText(
        context,
        title: 'Gửi yêu cầu tham gia',
        label: 'Lời nhắn cho quản trị viên',
        hint: 'Giới thiệu ngắn để quản trị viên duyệt (không bắt buộc)',
        confirm: 'Gửi yêu cầu',
        required: false,
        maxLength: 300,
      );
      if (message == null || !mounted) return;
    }
    setState(() => _busy = true);
    try {
      final result = await SocialService().requestJoinGroup(group.id, message: message);
      if (!mounted) return;
      setState(() => _apply(result.group));
      AppToast.success(
        context,
        result.joined ? 'Bạn đã tham gia nhóm.' : 'Đã gửi yêu cầu tham gia. Quản trị viên sẽ xem và duyệt.',
      );
      if (result.joined) _load(quiet: true);
    } catch (e) {
      if (mounted) AppToast.error(context, SocialService.errorText(e, 'Không gửi được yêu cầu tham gia.'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _cancelRequest() async {
    final group = _group;
    if (group == null) return;
    setState(() => _busy = true);
    try {
      await SocialService().cancelJoinRequest(group.id);
      if (!mounted) return;
      AppToast.success(context, 'Đã huỷ yêu cầu tham gia.');
      await _load(quiet: true);
    } catch (e) {
      if (mounted) AppToast.error(context, SocialService.errorText(e, 'Không huỷ được yêu cầu.'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _leave() async {
    final group = _group;
    if (group == null) return;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Rời khỏi nhóm'),
        content: Text('Bạn có chắc muốn rời khỏi nhóm "${group.name}" không?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Huỷ')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Rời nhóm', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await SocialService().leaveGroupOrThrow(group.id);
      if (!mounted) return;
      AppToast.success(context, 'Bạn đã rời nhóm.');
      await _load(quiet: true);
    } catch (e) {
      if (mounted) AppToast.error(context, SocialService.errorText(e, 'Không rời được nhóm.'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _createPost() async {
    final group = _group;
    if (group == null) return;
    final announcement = _controller != null && _tabs[_controller!.index] == 'announcements';
    await showAppModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => SocialCreatePostSheet(
        topics: const [],
        groupId: group.id,
        initialKind: announcement ? 'announcement' : null,
        onPostCreated: () => setState(() => _membersKey++),
      ),
    );
  }

  Widget _header(SocialGroupDetail group) {
    final caps = group.capabilities;
    final privacy = group.isPrivate ? 'Riêng tư' : 'Công khai';
    final myRole = group.myRole == null ? null : (group.myRole == 'admin' ? 'Quản trị viên' : 'Thành viên');
    return Container(
      width: double.infinity,
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(group.name, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: _kText)),
          const SizedBox(height: 4),
          Text(
            [
              privacy,
              if (group.isFull) '${group.memberCount} thành viên',
              ?myRole,
            ].join(' · '),
            style: const TextStyle(fontSize: 12.5, color: _kMuted),
          ),
          if ((group.description ?? '').isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(group.description!, style: const TextStyle(fontSize: 13, color: WebPalette.neutral600, height: 1.35)),
          ],
          if (caps.canJoin || caps.canRequestJoin || group.myJoinRequestId != null) ...[
            const SizedBox(height: 10),
            if (group.myJoinRequestId != null)
              Row(
                children: [
                  const Expanded(
                    child: Text('Yêu cầu tham gia của bạn đang chờ duyệt.',
                        style: TextStyle(fontSize: 12.5, color: WebPalette.warning700Xb45309)),
                  ),
                  OutlinedButton(onPressed: _busy ? null : _cancelRequest, child: const Text('Huỷ yêu cầu')),
                ],
              )
            else
              FilledButton.icon(
                onPressed: _busy ? null : _join,
                icon: Icon(caps.canJoin ? LucideIcons.userPlus : LucideIcons.userCheck, size: 18),
                label: Text(caps.canJoin ? 'Tham gia nhóm' : 'Gửi yêu cầu tham gia'),
              ),
          ],
          if (!group.isFull && group.isPrivate)
            const Padding(
              padding: EdgeInsets.only(top: 10),
              child: Text(
                'Đây là nhóm riêng tư. Gửi yêu cầu tham gia để quản trị viên xem và duyệt.',
                style: TextStyle(fontSize: 12.5, color: _kMuted),
              ),
            ),
        ],
      ),
    );
  }

  String _tabLabel(String tab, SocialGroupDetail group) => switch (tab) {
        'feed' => 'Bảng tin',
        'announcements' => 'Thông báo',
        'members' => 'Thành viên',
        'requests' => group.pendingJoinRequestCount > 0 ? 'Yêu cầu (${group.pendingJoinRequestCount})' : 'Yêu cầu',
        _ => 'Báo cáo',
      };

  Widget _tabBody(String tab, SocialGroupDetail group) {
    switch (tab) {
      case 'feed':
        return _GroupFeedTab(key: ValueKey('feed-$_membersKey'), groupId: group.id);
      case 'announcements':
        return _GroupFeedTab(key: ValueKey('ann-$_membersKey'), groupId: group.id, kind: 'announcement');
      case 'members':
        return _GroupMembersTab(
          key: ValueKey('members-$_membersKey'),
          group: group,
          onChanged: () => _load(quiet: true),
        );
      case 'requests':
        return _GroupRequestsTab(group: group, onChanged: () => _load(quiet: true));
      default:
        return SocialReportQueue(
          focusReportId: widget.reportId,
          load: (status, cursor) => SocialService().getGroupReports(group.id, status: status, cursor: cursor),
          resolve: (id, decision, note) => SocialService().resolveGroupReport(group.id, id, decision, note: note),
          onChanged: () => _load(quiet: true),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final group = _group;
    final controller = _controller;
    final caps = group?.capabilities;
    // Bài thường: thành viên đăng; thông báo của nhóm: chỉ quản trị nhóm (`canManage`).
    final canPostHere = group != null && caps!.canPost && controller != null;
    return Scaffold(
      backgroundColor: _kBg,
      appBar: AppBar(
        title: Text(group?.name ?? 'Nhóm'),
        actions: [
          if (group != null && (caps!.canLeave || caps.canReport))
            PopupMenuButton<String>(
              onSelected: (value) async {
                if (value == 'leave') await _leave();
                if (value == 'report' && mounted) {
                  await showSocialReportDialog(this.context, targetType: 'group', targetId: group.id);
                }
              },
              itemBuilder: (_) => [
                if (caps.canLeave) const PopupMenuItem(value: 'leave', child: Text('Rời khỏi nhóm')),
                if (caps.canReport) const PopupMenuItem(value: 'report', child: Text('Báo cáo vi phạm nhóm')),
              ],
            ),
        ],
        bottom: controller == null || group == null
            ? null
            : TabBar(
                controller: controller,
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                labelColor: _kPrimary,
                unselectedLabelColor: _kMuted,
                indicatorColor: _kPrimary,
                tabs: [for (final tab in _tabs) Tab(text: _tabLabel(tab, group))],
              ),
      ),
      floatingActionButton: canPostHere
          ? AnimatedBuilder(
              animation: controller,
              builder: (context, _) {
                final tab = _tabs[controller.index];
                if (tab == 'announcements' ? !caps.canManage : tab != 'feed') return const SizedBox.shrink();
                return FloatingActionButton.extended(
                  onPressed: _createPost,
                  icon: const Icon(LucideIcons.pencil),
                  label: Text(tab == 'announcements' ? 'Đăng thông báo' : 'Viết bài'),
                );
              },
            )
          : null,
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : group == null
              ? SocialErrorView(message: _error ?? 'Không tìm thấy nhóm.', onRetry: _load)
              : controller == null
                  ? ListView(children: [_header(group)])
                  : Column(
                      children: [
                        _header(group),
                        const Divider(height: 1),
                        Expanded(
                          child: TabBarView(
                            controller: controller,
                            children: [for (final tab in _tabs) _tabBody(tab, group)],
                          ),
                        ),
                      ],
                    ),
    );
  }
}

// ------------------------------------------------------------------------------------------- Bảng tin của nhóm

class _GroupFeedTab extends StatefulWidget {
  final String groupId;

  /// `announcement` chỉ bài thông báo của nhóm.
  final String? kind;

  const _GroupFeedTab({super.key, required this.groupId, this.kind});

  @override
  State<_GroupFeedTab> createState() => _GroupFeedTabState();
}

class _GroupFeedTabState extends State<_GroupFeedTab> with AutomaticKeepAliveClientMixin {
  final List<SocialPost> _items = [];
  String? _cursor;
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await SocialService().getFeed(groupId: widget.groupId, kind: widget.kind, limit: 15);
      if (!mounted) return;
      setState(() {
        _items
          ..clear()
          ..addAll(page.items);
        _cursor = page.nextCursor;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = SocialService.errorText(e, 'Không tải được bài viết của nhóm.');
        _loading = false;
      });
    }
  }

  Future<void> _more() async {
    final cursor = _cursor;
    if (cursor == null || _loadingMore) return;
    setState(() => _loadingMore = true);
    final page = await SocialService().getFeed(cursor: cursor, groupId: widget.groupId, kind: widget.kind, limit: 15);
    if (!mounted) return;
    setState(() {
      final known = _items.map((p) => p.id).toSet();
      _items.addAll(page.items.where((p) => !known.contains(p.id)));
      _cursor = page.nextCursor;
      _loadingMore = false;
    });
  }

  void _openComments(SocialPost post) {
    showAppModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => SocialCommentsSheet(post: post, onCommentCountChanged: () => _load()),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (_loading) return const Center(child: CircularProgressIndicator());
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 88),
        children: [
          if (_error != null) SocialErrorView(message: _error!, onRetry: _load, compact: true),
          if (_error == null && _items.isEmpty)
            SocialEmptyLine(widget.kind == 'announcement' ? 'Nhóm này chưa có thông báo nào.' : 'Nhóm này chưa có bài viết nào.'),
          for (final post in _items)
            SocialPostCard(
              key: ValueKey(post.id),
              post: post,
              onPostDeleted: () => setState(() => _items.removeWhere((p) => p.id == post.id)),
              onPostUpdated: _load,
              onCommentTap: () => _openComments(post),
            ),
          if (_cursor != null)
            Center(
              child: OutlinedButton(
                onPressed: _loadingMore ? null : _more,
                child: Text(_loadingMore ? 'Đang tải…' : 'Xem thêm'),
              ),
            ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------------------------------------- Thành viên

class _GroupMembersTab extends StatefulWidget {
  final SocialGroupDetail group;
  final VoidCallback onChanged;

  const _GroupMembersTab({super.key, required this.group, required this.onChanged});

  @override
  State<_GroupMembersTab> createState() => _GroupMembersTabState();
}

class _GroupMembersTabState extends State<_GroupMembersTab> with AutomaticKeepAliveClientMixin {
  final List<SocialGroupMember> _items = [];
  final TextEditingController _search = TextEditingController();
  String? _cursor;
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;
  int _generation = 0;

  @override
  bool get wantKeepAlive => true;

  bool get _canManage => widget.group.capabilities.canManage;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final mine = ++_generation;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await SocialService().getGroupMembers(widget.group.id, query: _search.text);
      if (!mounted || mine != _generation) return;
      setState(() {
        _items
          ..clear()
          ..addAll(page.items);
        _cursor = page.nextCursor;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || mine != _generation) return;
      setState(() {
        _error = SocialService.errorText(e, 'Không tải được danh sách thành viên.');
        _loading = false;
      });
    }
  }

  Future<void> _more() async {
    final cursor = _cursor;
    if (cursor == null || _loadingMore) return;
    setState(() => _loadingMore = true);
    try {
      final page = await SocialService().getGroupMembers(widget.group.id, query: _search.text, cursor: cursor);
      if (!mounted) return;
      setState(() {
        final known = _items.map((m) => m.user.id).toSet();
        _items.addAll(page.items.where((m) => !known.contains(m.user.id)));
        _cursor = page.nextCursor;
      });
    } catch (e) {
      if (mounted) AppToast.error(context, SocialService.errorText(e, 'Không tải thêm được thành viên.'));
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  Future<void> _act(SocialGroupMember member, String action) async {
    final service = SocialService();
    try {
      if (action == 'remove') {
        final confirm = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Mời ra khỏi nhóm'),
            content: Text('Mời ${member.user.name} ra khỏi nhóm "${widget.group.name}"?'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Huỷ')),
              TextButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Mời ra', style: TextStyle(color: Colors.red)),
              ),
            ],
          ),
        );
        if (confirm != true) return;
        await service.removeGroupMember(widget.group.id, member.user.id);
      } else {
        await service.setGroupMemberRole(widget.group.id, member.user.id, action == 'promote' ? 'admin' : 'member');
      }
      if (!mounted) return;
      AppToast.success(
        context,
        action == 'remove'
            ? 'Đã mời ${member.user.name} ra khỏi nhóm.'
            : action == 'promote'
                ? 'Đã đặt ${member.user.name} làm quản trị viên.'
                : 'Đã chuyển ${member.user.name} thành thành viên.',
      );
      widget.onChanged();
    } catch (e) {
      if (mounted) AppToast.error(context, SocialService.errorText(e, 'Không cập nhật được thành viên.'));
    }
  }

  Future<void> _add() async {
    final added = await showDialog<int>(
      context: context,
      builder: (_) => _AddMembersDialog(groupId: widget.group.id),
    );
    if (added == null || !mounted) return;
    AppToast.success(context, added > 0 ? 'Đã thêm $added thành viên.' : 'Những người này đã ở trong nhóm.');
    if (added > 0) widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final me = AuthProvider.instance?.userId;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _search,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => _load(),
                  decoration: InputDecoration(
                    hintText: 'Tìm thành viên',
                    prefixIcon: const Icon(LucideIcons.search, size: 18),
                    isDense: true,
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                  ),
                ),
              ),
              if (_canManage) ...[
                const SizedBox(width: 8),
                FilledButton.icon(
                  onPressed: _add,
                  icon: const Icon(LucideIcons.userPlus, size: 18),
                  label: const Text('Thêm'),
                ),
              ],
            ],
          ),
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
                    children: [
                      if (_error != null) SocialErrorView(message: _error!, onRetry: _load, compact: true),
                      if (_error == null && _items.isEmpty) const SocialEmptyLine('Không có thành viên nào.'),
                      for (final member in _items)
                        Container(
                          margin: const EdgeInsets.only(bottom: 6),
                          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
                          child: ListTile(
                            dense: true,
                            leading: SocialUserAvatar(user: member.user, radius: 18),
                            title: Text(member.user.name, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                            subtitle: Text(
                              [
                                member.isAdmin ? 'Quản trị viên' : 'Thành viên',
                                if ((member.user.position ?? '').isNotEmpty) member.user.position!,
                                if ((member.user.unitName ?? '').isNotEmpty) member.user.unitName!,
                              ].join(' · '),
                              style: const TextStyle(fontSize: 12, color: _kMuted),
                            ),
                            trailing: _canManage && member.user.id != me
                                ? PopupMenuButton<String>(
                                    onSelected: (action) => _act(member, action),
                                    itemBuilder: (_) => [
                                      PopupMenuItem(
                                        value: member.isAdmin ? 'demote' : 'promote',
                                        child: Text(member.isAdmin ? 'Chuyển thành thành viên' : 'Đặt làm quản trị viên'),
                                      ),
                                      const PopupMenuItem(value: 'remove', child: Text('Mời ra khỏi nhóm')),
                                    ],
                                  )
                                : null,
                          ),
                        ),
                      if (_cursor != null)
                        Center(
                          child: OutlinedButton(
                            onPressed: _loadingMore ? null : _more,
                            child: Text(_loadingMore ? 'Đang tải…' : 'Xem thêm'),
                          ),
                        ),
                    ],
                  ),
                ),
        ),
      ],
    );
  }
}

/// Hộp thêm thành viên: tìm nhân sự (web `AddMembersDialog`), chọn nhiều người rồi thêm. Trả số người mới vào.
class _AddMembersDialog extends StatefulWidget {
  final String groupId;

  const _AddMembersDialog({required this.groupId});

  @override
  State<_AddMembersDialog> createState() => _AddMembersDialogState();
}

class _AddMembersDialogState extends State<_AddMembersDialog> {
  final TextEditingController _query = TextEditingController();
  final Map<String, SocialUserRef> _picked = {};
  List<SocialUserRef> _results = const [];
  bool _searching = false;
  bool _busy = false;
  String? _error;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _search('');
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  Future<void> _search(String text) async {
    final mine = ++_generation;
    setState(() => _searching = true);
    final list = await SocialService().searchPeople(query: text, limit: 20);
    if (!mounted || mine != _generation) return;
    setState(() {
      _results = list;
      _searching = false;
    });
  }

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final count = await SocialService().addGroupMembers(widget.groupId, _picked.keys.toList());
      if (mounted) Navigator.of(context).pop(count);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = SocialService.errorText(e, 'Không thêm được thành viên.');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Thêm thành viên'),
      content: SizedBox(
        width: double.maxFinite,
        height: 360,
        child: Column(
          children: [
            TextField(
              controller: _query,
              onChanged: _search,
              decoration: const InputDecoration(
                hintText: 'Tìm theo tên',
                prefixIcon: Icon(LucideIcons.search, size: 18),
                isDense: true,
                border: OutlineInputBorder(),
              ),
            ),
            if (_picked.isNotEmpty)
              Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Text('Đã chọn ${_picked.length} người', style: const TextStyle(fontSize: 12.5, color: _kMuted)),
                ),
              ),
            Expanded(
              child: _searching && _results.isEmpty
                  ? const Center(child: CircularProgressIndicator())
                  : ListView(
                      children: [
                        for (final user in _results)
                          CheckboxListTile(
                            dense: true,
                            value: _picked.containsKey(user.id),
                            onChanged: _busy
                                ? null
                                : (value) => setState(() {
                                      if (value == true) {
                                        _picked[user.id] = user;
                                      } else {
                                        _picked.remove(user.id);
                                      }
                                    }),
                            title: Text(user.name, style: const TextStyle(fontSize: 13.5)),
                            subtitle: (user.unitName ?? '').isEmpty ? null : Text(user.unitName!, style: const TextStyle(fontSize: 12)),
                          ),
                      ],
                    ),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(_error!, style: const TextStyle(color: WebPalette.danger500, fontSize: 12.5)),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.of(context).pop(), child: const Text('Huỷ')),
        FilledButton(
          onPressed: _busy || _picked.isEmpty ? null : _submit,
          child: Text(_busy ? 'Đang thêm…' : 'Thêm vào nhóm'),
        ),
      ],
    );
  }
}

// ------------------------------------------------------------------------------------- Yêu cầu tham gia (quản trị)

class _GroupRequestsTab extends StatefulWidget {
  final SocialGroupDetail group;
  final VoidCallback onChanged;

  const _GroupRequestsTab({required this.group, required this.onChanged});

  @override
  State<_GroupRequestsTab> createState() => _GroupRequestsTabState();
}

class _GroupRequestsTabState extends State<_GroupRequestsTab> with AutomaticKeepAliveClientMixin {
  final List<SocialJoinRequest> _items = [];
  final Set<String> _busy = {};
  String? _cursor;
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await SocialService().getJoinRequests(widget.group.id);
      if (!mounted) return;
      setState(() {
        _items
          ..clear()
          ..addAll(page.items);
        _cursor = page.nextCursor;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = SocialService.errorText(e, 'Không tải được yêu cầu tham gia.');
        _loading = false;
      });
    }
  }

  Future<void> _more() async {
    final cursor = _cursor;
    if (cursor == null || _loadingMore) return;
    setState(() => _loadingMore = true);
    try {
      final page = await SocialService().getJoinRequests(widget.group.id, cursor: cursor);
      if (!mounted) return;
      setState(() {
        final known = _items.map((r) => r.id).toSet();
        _items.addAll(page.items.where((r) => !known.contains(r.id)));
        _cursor = page.nextCursor;
      });
    } catch (e) {
      if (mounted) AppToast.error(context, SocialService.errorText(e, 'Không tải thêm được yêu cầu.'));
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  Future<void> _decide(SocialJoinRequest request, bool approve) async {
    setState(() => _busy.add(request.id));
    try {
      if (approve) {
        await SocialService().approveJoinRequest(widget.group.id, request.id);
      } else {
        await SocialService().rejectJoinRequest(widget.group.id, request.id);
      }
      if (!mounted) return;
      setState(() => _items.removeWhere((r) => r.id == request.id));
      AppToast.success(context, approve ? 'Đã duyệt ${request.user.name} vào nhóm.' : 'Đã từ chối yêu cầu.');
      widget.onChanged();
    } catch (e) {
      if (mounted) AppToast.error(context, SocialService.errorText(e, 'Không xử lý được yêu cầu.'));
    } finally {
      if (mounted) setState(() => _busy.remove(request.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (_loading) return const Center(child: CircularProgressIndicator());
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
        children: [
          if (_error != null) SocialErrorView(message: _error!, onRetry: _load, compact: true),
          if (_error == null && _items.isEmpty) const SocialEmptyLine('Không có yêu cầu tham gia nào đang chờ.'),
          for (final request in _items)
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      SocialUserAvatar(user: request.user, radius: 18),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(request.user.name, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                            Text(
                              [
                                if ((request.user.unitName ?? '').isNotEmpty) request.user.unitName!,
                                if (request.createdAt != null) DateFormat('dd/MM/yyyy HH:mm').format(request.createdAt!),
                              ].join(' · '),
                              style: const TextStyle(fontSize: 12, color: _kMuted),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (request.message != null) ...[
                    const SizedBox(height: 8),
                    Text(request.message!, style: const TextStyle(fontSize: 13, color: WebPalette.neutral600)),
                  ],
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      OutlinedButton(
                        onPressed: _busy.contains(request.id) ? null : () => _decide(request, false),
                        child: const Text('Từ chối'),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        onPressed: _busy.contains(request.id) ? null : () => _decide(request, true),
                        child: const Text('Duyệt'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          if (_cursor != null)
            Center(
              child: OutlinedButton(
                onPressed: _loadingMore ? null : _more,
                child: Text(_loadingMore ? 'Đang tải…' : 'Xem thêm'),
              ),
            ),
        ],
      ),
    );
  }
}
