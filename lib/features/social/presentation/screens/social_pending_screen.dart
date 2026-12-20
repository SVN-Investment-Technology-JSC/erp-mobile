import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';
import 'package:flutter/material.dart';

import '../../../../core/utils/app_toast.dart';
import '../../data/models/social_models.dart';
import '../../data/services/social_service.dart';
import '../widgets/components/social_common_widgets.dart';
import '../widgets/components/social_post_card.dart';
import '../widgets/components/social_report_queue.dart';
import '../widgets/sheets/social_comments_sheet.dart';
import '../widgets/sheets/social_create_post_sheet.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

const _kPrimary = WebPalette.info500;
const _kMuted = WebPalette.neutral500;
const _kBg = WebPalette.neutral100;

/// Trang "Chờ duyệt" của Mạng nội bộ (web `/modules/social/pending`, `pending-view.tsx`).
///
/// Kiểm duyệt viên (`social.post.moderate`) thấy thẻ Cần duyệt (duyệt/từ chối bài) và Báo cáo vi phạm (hàng đợi báo
/// cáo bài, bình luận: đánh dấu đã xử lý hoặc bỏ qua); mọi người thấy Bài của tôi đang chờ và Bài bị từ chối.
///
/// Mở từ thông báo: [initialTab] là `?tab=` của đường dẫn (`moderation` | `reports` | `mine` | `rejected`),
/// [reportId] là `?report=` (báo cáo vi phạm được chỉ tới: tô và cuộn tới). Dùng [SocialPendingScreen.fromLink] để
/// đọc thẳng từ liên kết web `/modules/social/pending?tab=reports&report=<id>`.
class SocialPendingScreen extends StatefulWidget {
  final String? initialTab;
  final String? reportId;

  const SocialPendingScreen({super.key, this.initialTab, this.reportId});

  /// Dựng màn từ liên kết web (`/modules/social/pending?tab=...&report=...`, tương đối hoặc tuyệt đối).
  factory SocialPendingScreen.fromLink(String link, {Key? key}) {
    final query = Uri.tryParse(link.trim())?.queryParameters ?? const <String, String>{};
    String? value(String name) {
      final v = query[name]?.trim();
      return v == null || v.isEmpty ? null : v;
    }

    return SocialPendingScreen(key: key, initialTab: value('tab'), reportId: value('report'));
  }

  @override
  State<SocialPendingScreen> createState() => _SocialPendingScreenState();
}

class _SocialPendingScreenState extends State<SocialPendingScreen> with TickerProviderStateMixin {
  bool _loading = true;
  String? _error;
  bool _canModerate = false;
  bool _canManage = false;
  SocialInboxCounts? _counts;
  List<String> _tabs = const [];
  TabController? _controller;

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait<Object?>([
        SocialService().getMyPermissions(),
        SocialService().getInboxCounts(),
      ]);
      if (!mounted) return;
      final permissions = results[0] as List<String>;
      final canModerate = permissions.contains('social.post.moderate');
      final tabs = [if (canModerate) ...['review', 'reports'], 'pending', 'rejected'];
      final initial = socialPendingInitialTab(widget.initialTab, canModerate);
      _controller?.dispose();
      setState(() {
        _canModerate = canModerate;
        _canManage = permissions.contains('social.manage');
        _counts = results[1] as SocialInboxCounts?;
        _tabs = tabs;
        _controller = TabController(length: tabs.length, vsync: this, initialIndex: tabs.indexOf(initial));
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = SocialService.errorText(e, 'Không tải được dữ liệu.');
        _loading = false;
      });
    }
  }

  Future<void> _refreshCounts() async {
    final counts = await SocialService().getInboxCounts();
    if (mounted && counts != null) setState(() => _counts = counts);
  }

  String _tabLabel(String tab) {
    final counts = _counts;
    String withCount(String label, int? count) => (count ?? 0) > 0 ? '$label ($count)' : label;
    return switch (tab) {
      'review' => withCount('Cần duyệt', counts?.toModerate),
      'reports' => 'Báo cáo vi phạm',
      'pending' => withCount('Bài của tôi đang chờ', counts?.myPending),
      _ => withCount('Bài bị từ chối', counts?.myRejected),
    };
  }

  Widget _tabBody(String tab) {
    switch (tab) {
      case 'review':
        final queue = _PostQueue(
          key: const ValueKey('review'),
          load: (cursor) => SocialService().getModerationPosts(cursor: cursor),
          keep: (post) => post.status == null || post.status == 'pending',
          emptyText: 'Không có bài nào chờ duyệt',
          review: true,
          onChanged: _refreshCounts,
        );
        // Công tắc cấu hình chỉ cho quyền `social.manage` (web `ApprovalSetting`).
        return _canManage
            ? Column(children: [const _ApprovalSetting(), Expanded(child: queue)])
            : queue;
      case 'reports':
        return SocialReportQueue(
          key: const ValueKey('reports'),
          focusReportId: widget.reportId,
          load: (status, cursor) => SocialService().getModerationReports(status: status, cursor: cursor),
          resolve: (id, decision, note) => SocialService().resolveModerationReport(id, decision, note: note),
        );
      case 'pending':
        return _PostQueue(
          key: const ValueKey('pending'),
          load: (cursor) => SocialService().getMyPostsByStatus('pending', cursor: cursor),
          keep: (post) => post.status == null || post.status == 'pending',
          emptyText: 'Bạn không có bài nào đang chờ duyệt',
          onChanged: _refreshCounts,
        );
      default:
        return _PostQueue(
          key: const ValueKey('rejected'),
          load: (cursor) => SocialService().getMyPostsByStatus('rejected', cursor: cursor),
          keep: (post) => post.status == null || post.status == 'rejected',
          emptyText: 'Bạn không có bài nào bị từ chối',
          resubmit: true,
          onChanged: _refreshCounts,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    return Scaffold(
      backgroundColor: _kBg,
      appBar: AppBar(
        title: const Text('Chờ duyệt'),
        bottom: controller == null
            ? null
            : TabBar(
                controller: controller,
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                labelColor: _kPrimary,
                unselectedLabelColor: _kMuted,
                indicatorColor: _kPrimary,
                tabs: [for (final tab in _tabs) Tab(text: _tabLabel(tab))],
              ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null || controller == null
              ? SocialErrorView(message: _error ?? 'Không tải được dữ liệu.', onRetry: _init)
              : Column(
                  children: [
                    if (!_canModerate && widget.initialTab != null &&
                        (widget.initialTab == 'reports' || widget.initialTab == 'moderation'))
                      const SocialNotice('Bạn không có quyền kiểm duyệt nên không xem được mục này.'),
                    Expanded(
                      child: TabBarView(
                        controller: controller,
                        children: [for (final tab in _tabs) _tabBody(tab)],
                      ),
                    ),
                  ],
                ),
    );
  }
}

// ------------------------------------------------------------------------------------------------- Danh sách bài

class _PostQueue extends StatefulWidget {
  final Future<SocialFeedPage> Function(String? cursor) load;
  final bool Function(SocialPost post) keep;
  final String emptyText;
  final bool review;

  /// Thẻ Bài bị từ chối: mỗi bài có nút "Sửa và gửi lại".
  final bool resubmit;
  final VoidCallback onChanged;

  const _PostQueue({
    super.key,
    required this.load,
    required this.keep,
    required this.emptyText,
    required this.onChanged,
    this.review = false,
    this.resubmit = false,
  });

  @override
  State<_PostQueue> createState() => _PostQueueState();
}

class _PostQueueState extends State<_PostQueue> with AutomaticKeepAliveClientMixin {
  final List<SocialPost> _items = [];
  String? _cursor;
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;
  final Set<String> _busy = {};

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
      final page = await widget.load(null);
      if (!mounted) return;
      setState(() {
        _items
          ..clear()
          ..addAll(page.items.where(widget.keep));
        _cursor = page.nextCursor;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = SocialService.errorText(e, 'Không tải được danh sách bài.');
        _loading = false;
      });
    }
  }

  Future<void> _loadMore() async {
    final cursor = _cursor;
    if (cursor == null || _loadingMore) return;
    setState(() => _loadingMore = true);
    try {
      final page = await widget.load(cursor);
      if (!mounted) return;
      setState(() {
        final known = _items.map((p) => p.id).toSet();
        _items.addAll(page.items.where((p) => widget.keep(p) && !known.contains(p.id)));
        _cursor = page.nextCursor;
      });
    } catch (e) {
      if (mounted) AppToast.error(context, SocialService.errorText(e, 'Không tải thêm được bài.'));
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  void _removed(SocialPost post) {
    setState(() => _items.removeWhere((p) => p.id == post.id));
    widget.onChanged();
  }

  Future<void> _approve(SocialPost post) async {
    setState(() => _busy.add(post.id));
    try {
      await SocialService().approvePost(post.id);
      if (!mounted) return;
      AppToast.success(context, 'Đã duyệt bài.');
      _removed(post);
    } catch (e) {
      if (mounted) AppToast.error(context, SocialService.errorText(e, 'Không duyệt được bài.'));
    } finally {
      if (mounted) setState(() => _busy.remove(post.id));
    }
  }

  Future<void> _reject(SocialPost post) async {
    final reason = await socialAskText(
      context,
      title: 'Từ chối bài viết',
      label: 'Lý do từ chối',
      hint: 'Giải thích cho ${post.author.name} vì sao bài chưa được đăng',
      helper: 'Tác giả sẽ thấy lý do này.',
      confirm: 'Từ chối bài',
      required: true,
      danger: true,
    );
    if (reason == null || !mounted) return;
    setState(() => _busy.add(post.id));
    try {
      await SocialService().rejectPost(post.id, reason);
      if (!mounted) return;
      AppToast.success(context, 'Đã từ chối bài.');
      _removed(post);
    } catch (e) {
      if (mounted) AppToast.error(context, SocialService.errorText(e, 'Không từ chối được bài.'));
    } finally {
      if (mounted) setState(() => _busy.remove(post.id));
    }
  }

  void _openComments(SocialPost post) {
    showAppModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => SocialCommentsSheet(post: post),
    );
  }

  /// "Sửa và gửi lại" (web `PendingView` + `ComposerDialog editing`): mở hộp soạn với nội dung cũ; gửi lại là PATCH
  /// bài, máy chủ đưa bài về chờ duyệt (hoặc đăng luôn). Bài rời khỏi danh sách "bị từ chối".
  Future<void> _resubmit(SocialPost post) async {
    final topics = await SocialService().getTopics();
    if (!mounted) return;
    await showAppModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => SocialCreatePostSheet(
        topics: topics,
        editing: post,
        onSaved: (saved) {
          if (!mounted) return;
          if (saved.status != 'rejected') {
            _removed(post);
          } else {
            _load();
          }
        },
      ),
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
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
        children: [
          if (_error != null) SocialErrorView(message: _error!, onRetry: _load, compact: true),
          if (_error == null && _items.isEmpty) SocialEmptyLine(widget.emptyText),
          for (final post in _items) ...[
            SocialPostCard(
              key: ValueKey(post.id),
              post: post,
              onPostDeleted: () => _removed(post),
              onPostUpdated: _load,
              onCommentTap: () => _openComments(post),
            ),
            if (post.status == 'rejected' && (post.rejectReason ?? '').isNotEmpty)
              SocialNotice('Lý do từ chối: ${post.rejectReason}', danger: true),
            if (widget.resubmit && post.canEdit)
              Container(
                margin: const EdgeInsets.only(top: 6),
                padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
                child: Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Sửa theo lý do rồi gửi lại để được duyệt.',
                        style: TextStyle(fontSize: 12.5, color: _kMuted),
                      ),
                    ),
                    FilledButton.icon(
                      onPressed: () => _resubmit(post),
                      icon: const Icon(LucideIcons.pencil, size: 16),
                      label: const Text('Sửa và gửi lại'),
                    ),
                  ],
                ),
              ),
            if (widget.review && post.canModerate)
              _ReviewActions(
                authorName: post.author.name,
                busy: _busy.contains(post.id),
                onApprove: () => _approve(post),
                onReject: () => _reject(post),
              ),
            const SizedBox(height: 12),
          ],
          if (_cursor != null)
            Center(
              child: OutlinedButton(
                onPressed: _loadingMore ? null : _loadMore,
                child: Text(_loadingMore ? 'Đang tải…' : 'Xem thêm'),
              ),
            ),
        ],
      ),
    );
  }
}

class _ReviewActions extends StatelessWidget {
  final String authorName;
  final bool busy;
  final VoidCallback onApprove;
  final VoidCallback onReject;

  const _ReviewActions({
    required this.authorName,
    required this.busy,
    required this.onApprove,
    required this.onReject,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: 6),
      padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'Bài của $authorName đang chờ quyết định.',
              style: const TextStyle(fontSize: 12.5, color: _kMuted),
            ),
          ),
          OutlinedButton.icon(
            onPressed: busy ? null : onReject,
            icon: const Icon(LucideIcons.x, size: 16),
            label: const Text('Từ chối'),
            style: OutlinedButton.styleFrom(foregroundColor: WebPalette.danger500),
          ),
          const SizedBox(width: 6),
          FilledButton.icon(
            onPressed: busy ? null : onApprove,
            icon: const Icon(LucideIcons.check, size: 16),
            label: Text(busy ? 'Đang duyệt…' : 'Duyệt bài'),
          ),
        ],
      ),
    );
  }
}

/// Công tắc "Bài trên Tường công ty cần duyệt" (web `ApprovalSetting`, chỉ quyền `social.manage`).
class _ApprovalSetting extends StatefulWidget {
  const _ApprovalSetting();

  @override
  State<_ApprovalSetting> createState() => _ApprovalSettingState();
}

class _ApprovalSettingState extends State<_ApprovalSetting> {
  bool? _value;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final settings = await SocialService().getSettings();
      if (mounted) setState(() => _value = settings.wallRequireApproval);
    } catch (e) {
      if (mounted) setState(() => _error = SocialService.errorText(e, 'Không tải được cài đặt.'));
    }
  }

  Future<void> _toggle(bool next) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final saved = await SocialService().setWallRequireApproval(next);
      if (mounted) setState(() => _value = saved.wallRequireApproval);
    } catch (e) {
      if (mounted) setState(() => _error = SocialService.errorText(e, 'Không lưu được cài đặt.'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 12, 12, 0),
      padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: WebPalette.neutral200),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Bài trên Tường công ty cần duyệt',
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: WebPalette.neutral900),
                ),
                const SizedBox(height: 2),
                const Text(
                  'Không áp dụng cho bài trong nhóm và bài của kiểm duyệt viên.',
                  style: TextStyle(fontSize: 12, color: _kMuted),
                ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(_error!, style: const TextStyle(fontSize: 12, color: WebPalette.danger500)),
                  ),
              ],
            ),
          ),
          Switch(
            value: _value ?? false,
            onChanged: (_busy || _value == null) ? null : _toggle,
          ),
        ],
      ),
    );
  }
}
