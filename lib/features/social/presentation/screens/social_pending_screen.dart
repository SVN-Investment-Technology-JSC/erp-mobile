import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../core/utils/app_toast.dart';
import '../../data/models/social_models.dart';
import '../../data/services/social_service.dart';
import '../widgets/components/social_post_card.dart';
import '../widgets/components/social_user_avatar.dart';
import '../widgets/sheets/social_comments_sheet.dart';
import 'social_post_screen.dart';

const _kPrimary = Color(0xFF2563EB);
const _kMuted = Color(0xFF64748B);
const _kText = Color(0xFF0F172A);
const _kBg = Color(0xFFF1F5F9);

/// Lý do từ chối / ghi chú xử lý tối đa (contracts `SOCIAL_REJECT_REASON_MAX`, `SOCIAL_REPORT_NOTE_MAX`).
const _kReasonMax = 500;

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
        return _PostQueue(
          key: const ValueKey('review'),
          load: (cursor) => SocialService().getModerationPosts(cursor: cursor),
          keep: (post) => post.status == null || post.status == 'pending',
          emptyText: 'Không có bài nào chờ duyệt',
          review: true,
          onChanged: _refreshCounts,
        );
      case 'reports':
        return _ReportQueue(key: const ValueKey('reports'), focusReportId: widget.reportId);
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
              ? _ErrorView(message: _error ?? 'Không tải được dữ liệu.', onRetry: _init)
              : Column(
                  children: [
                    if (!_canModerate && widget.initialTab != null &&
                        (widget.initialTab == 'reports' || widget.initialTab == 'moderation'))
                      const _Notice('Bạn không có quyền kiểm duyệt nên không xem được mục này.'),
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
  final VoidCallback onChanged;

  const _PostQueue({
    super.key,
    required this.load,
    required this.keep,
    required this.emptyText,
    required this.onChanged,
    this.review = false,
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
    final reason = await _askText(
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
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => SocialCommentsSheet(post: post),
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
          if (_error != null) _ErrorView(message: _error!, onRetry: _load, compact: true),
          if (_error == null && _items.isEmpty) _EmptyLine(widget.emptyText),
          for (final post in _items) ...[
            SocialPostCard(
              key: ValueKey(post.id),
              post: post,
              onPostDeleted: () => _removed(post),
              onPostUpdated: _load,
              onCommentTap: () => _openComments(post),
            ),
            if (post.status == 'rejected' && (post.rejectReason ?? '').isNotEmpty)
              _Notice('Lý do từ chối: ${post.rejectReason}', danger: true),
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
            icon: const Icon(Icons.close_rounded, size: 16),
            label: const Text('Từ chối'),
            style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFFDC2626)),
          ),
          const SizedBox(width: 6),
          FilledButton.icon(
            onPressed: busy ? null : onApprove,
            icon: const Icon(Icons.check_rounded, size: 16),
            label: Text(busy ? 'Đang duyệt…' : 'Duyệt bài'),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------------------- Hàng đợi báo cáo vi phạm

class _ReportQueue extends StatefulWidget {
  final String? focusReportId;

  const _ReportQueue({super.key, this.focusReportId});

  @override
  State<_ReportQueue> createState() => _ReportQueueState();
}

class _ReportQueueState extends State<_ReportQueue> with AutomaticKeepAliveClientMixin {
  static const _statuses = ['open', 'resolved', 'dismissed'];

  String _status = 'open';
  final List<SocialReport> _items = [];
  String? _cursor;
  int _openCount = 0;
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;
  int _generation = 0;
  final GlobalKey _focusKey = GlobalKey();
  bool _scrolled = false;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final mine = ++_generation;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await SocialService().getModerationReports(status: _status);
      if (!mounted || mine != _generation) return;
      setState(() {
        _items
          ..clear()
          ..addAll(page.items);
        _cursor = page.nextCursor;
        _openCount = page.openCount;
        _loading = false;
      });
      _scrollToFocus();
    } catch (e) {
      if (!mounted || mine != _generation) return;
      setState(() {
        _error = SocialService.errorText(e, 'Không tải được báo cáo.');
        _loading = false;
      });
    }
  }

  void _scrollToFocus() {
    final id = widget.focusReportId;
    if (_scrolled || id == null || !_items.any((r) => r.id == id)) return;
    _scrolled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _focusKey.currentContext;
      if (ctx != null && ctx.mounted) {
        Scrollable.ensureVisible(ctx, alignment: 0.4, duration: const Duration(milliseconds: 300));
      }
    });
  }

  Future<void> _loadMore() async {
    final cursor = _cursor;
    if (cursor == null || _loadingMore) return;
    setState(() => _loadingMore = true);
    try {
      final page = await SocialService().getModerationReports(status: _status, cursor: cursor);
      if (!mounted) return;
      setState(() {
        final known = _items.map((r) => r.id).toSet();
        _items.addAll(page.items.where((r) => !known.contains(r.id)));
        _cursor = page.nextCursor;
      });
      _scrollToFocus();
    } catch (e) {
      if (mounted) AppToast.error(context, SocialService.errorText(e, 'Không tải thêm được báo cáo.'));
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  Future<void> _resolve(SocialReport report, String decision) async {
    final resolved = decision == 'resolved';
    final note = await _askText(
      context,
      title: resolved ? 'Đánh dấu đã xử lý' : 'Bỏ qua báo cáo',
      label: 'Ghi chú',
      hint: 'Ghi chú cách xử lý (không bắt buộc)',
      confirm: resolved ? 'Đã xử lý' : 'Bỏ qua',
      required: false,
      onSubmit: (text) => SocialService().resolveModerationReport(report.id, decision, note: text),
      failText: 'Không xử lý được báo cáo.',
    );
    if (note == null || !mounted) return;
    setState(() {
      _items.removeWhere((r) => r.id == report.id);
      _openCount = _openCount > 0 ? _openCount - 1 : 0;
    });
    AppToast.success(context, resolved ? 'Đã đánh dấu đã xử lý.' : 'Đã bỏ qua báo cáo.');
  }

  void _openTarget(SocialReport report) {
    final postId = report.targetPostId;
    if (postId == null) return;
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => SocialPostScreen(postId: postId, openComments: report.targetCommentId != null),
    ));
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final focusId = widget.focusReportId;
    final focusFound = focusId != null && _items.any((r) => r.id == focusId);
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
        children: [
          Wrap(
            spacing: 6,
            children: [
              for (final status in _statuses)
                ChoiceChip(
                  label: Text(
                    status == 'open' && _openCount > 0
                        ? '${SocialReport.statusLabel(status)} ($_openCount)'
                        : SocialReport.statusLabel(status),
                  ),
                  selected: _status == status,
                  onSelected: (_) {
                    if (_status == status) return;
                    setState(() => _status = status);
                    _load();
                  },
                ),
            ],
          ),
          const SizedBox(height: 10),
          if (_error != null) _ErrorView(message: _error!, onRetry: _load, compact: true),
          if (focusId != null && !_loading && _error == null && !focusFound)
            const _Notice('Báo cáo trong thông báo không có ở danh sách này; có thể đã được xử lý.'),
          if (_loading)
            const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
          else if (_items.isEmpty && _error == null)
            _EmptyLine(_status == 'open'
                ? 'Không có báo cáo nào đang chờ xử lý.'
                : 'Chưa có báo cáo nào ở trạng thái này.')
          else
            for (final report in _items)
              _ReportCard(
                key: report.id == focusId ? _focusKey : ValueKey(report.id),
                report: report,
                highlighted: report.id == focusId,
                onOpenTarget: report.targetPostId == null ? null : () => _openTarget(report),
                onResolve: report.status == 'open' ? () => _resolve(report, 'resolved') : null,
                onDismiss: report.status == 'open' ? () => _resolve(report, 'dismissed') : null,
              ),
          if (_cursor != null && !_loading)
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

class _ReportCard extends StatelessWidget {
  final SocialReport report;
  final bool highlighted;
  final VoidCallback? onOpenTarget;
  final VoidCallback? onResolve;
  final VoidCallback? onDismiss;

  const _ReportCard({
    super.key,
    required this.report,
    required this.highlighted,
    this.onOpenTarget,
    this.onResolve,
    this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    final createdAt = report.createdAt;
    final meta = [
      if ((report.reporter.position ?? '').isNotEmpty) report.reporter.position!,
      if ((report.groupName ?? '').isNotEmpty) 'Nhóm ${report.groupName}',
      if (createdAt != null) DateFormat('dd/MM/yyyy HH:mm').format(createdAt),
    ].join(' · ');
    final handled = [
      SocialReport.statusLabel(report.status),
      if (report.handledBy != null) 'bởi ${report.handledBy!.name}',
    ].join(' ');
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: highlighted ? _kPrimary : const Color(0xFFE2E8F0),
          width: highlighted ? 2 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SocialUserAvatar(user: report.reporter, radius: 16),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text.rich(
                      TextSpan(
                        style: const TextStyle(fontSize: 13.5, color: _kText),
                        children: [
                          TextSpan(text: report.reporter.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                          TextSpan(text: ' báo cáo ${report.targetTypeLabel.toLowerCase()}'),
                          if (report.targetLabel != null) const TextSpan(text: ': '),
                        ],
                      ),
                    ),
                    if (report.targetLabel != null)
                      InkWell(
                        onTap: onOpenTarget,
                        child: Text(
                          report.targetLabel!,
                          style: TextStyle(
                            fontSize: 13.5,
                            color: onOpenTarget != null ? _kPrimary : _kText,
                            decoration: onOpenTarget != null ? TextDecoration.underline : null,
                          ),
                        ),
                      ),
                    if (meta.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(meta, style: const TextStyle(fontSize: 12, color: _kMuted)),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(report.reason, style: const TextStyle(fontSize: 13.5, color: _kText, height: 1.35)),
          if (report.status != 'open') ...[
            const SizedBox(height: 6),
            Text(
              report.handleNote != null ? '$handled: ${report.handleNote}' : handled,
              style: const TextStyle(fontSize: 12, color: _kMuted),
            ),
          ],
          if (onResolve != null || onDismiss != null) ...[
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (onDismiss != null)
                  OutlinedButton.icon(
                    onPressed: onDismiss,
                    icon: const Icon(Icons.close_rounded, size: 16),
                    label: const Text('Bỏ qua'),
                  ),
                const SizedBox(width: 8),
                if (onResolve != null)
                  FilledButton.icon(
                    onPressed: onResolve,
                    icon: const Icon(Icons.check_rounded, size: 16),
                    label: const Text('Đã xử lý'),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------------------------- Phần dùng chung

/// Hộp nhập lý do/ghi chú. Có [onSubmit] thì gửi ngay trong hộp (lỗi hiện tại chỗ, hộp không đóng); trả về chữ đã
/// nhập (có thể rỗng) khi xác nhận, null khi huỷ.
Future<String?> _askText(
  BuildContext context, {
  required String title,
  required String label,
  required String hint,
  required String confirm,
  required bool required,
  String? helper,
  bool danger = false,
  Future<void> Function(String text)? onSubmit,
  String failText = 'Không lưu được.',
}) {
  final controller = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (dialogContext) {
      var busy = false;
      String? error;
      return StatefulBuilder(
        builder: (context, setDialogState) {
          Future<void> submit() async {
            final text = controller.text.trim();
            if (required && text.isEmpty) {
              setDialogState(() => error = 'Hãy nhập ${label.toLowerCase()}.');
              return;
            }
            if (onSubmit == null) {
              Navigator.of(dialogContext).pop(text);
              return;
            }
            setDialogState(() {
              busy = true;
              error = null;
            });
            try {
              await onSubmit(text);
              if (dialogContext.mounted) Navigator.of(dialogContext).pop(text);
            } catch (e) {
              setDialogState(() {
                busy = false;
                error = SocialService.errorText(e, failText);
              });
            }
          }

          return AlertDialog(
            title: Text(title),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: controller,
                  minLines: 3,
                  maxLines: 5,
                  maxLength: _kReasonMax,
                  autofocus: true,
                  decoration: InputDecoration(
                    labelText: required ? '$label *' : label,
                    hintText: hint,
                    helperText: helper,
                    border: const OutlineInputBorder(),
                  ),
                ),
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(error!, style: const TextStyle(color: Color(0xFFDC2626), fontSize: 12.5)),
                  ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: busy ? null : () => Navigator.of(dialogContext).pop(),
                child: const Text('Huỷ'),
              ),
              FilledButton(
                style: danger ? FilledButton.styleFrom(backgroundColor: const Color(0xFFDC2626)) : null,
                onPressed: busy ? null : submit,
                child: Text(busy ? 'Đang lưu…' : confirm),
              ),
            ],
          );
        },
      );
    },
  ).whenComplete(controller.dispose);
}

class _Notice extends StatelessWidget {
  final String text;
  final bool danger;

  const _Notice(this.text, {this.danger = false});

  @override
  Widget build(BuildContext context) {
    final color = danger ? const Color(0xFFDC2626) : const Color(0xFFB45309);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(0, 6, 0, 6),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Text(text, style: TextStyle(fontSize: 12.5, color: color)),
    );
  }
}

class _EmptyLine extends StatelessWidget {
  final String text;

  const _EmptyLine(this.text);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 32),
        child: Center(child: Text(text, style: const TextStyle(fontSize: 13.5, color: _kMuted))),
      );
}

class _ErrorView extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  final bool compact;

  const _ErrorView({required this.message, required this.onRetry, this.compact = false});

  @override
  Widget build(BuildContext context) {
    final body = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(message, textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFFDC2626))),
        const SizedBox(height: 8),
        OutlinedButton(onPressed: onRetry, child: const Text('Thử lại')),
      ],
    );
    return compact ? Padding(padding: const EdgeInsets.all(12), child: body) : Center(child: body);
  }
}
