import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../../core/utils/app_toast.dart';
import '../../../data/models/social_models.dart';
import '../../../data/services/social_service.dart';
import '../../screens/social_post_screen.dart';
import 'social_common_widgets.dart';
import 'social_user_avatar.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

const _kPrimary = WebPalette.info500;
const _kMuted = WebPalette.neutral500;
const _kText = WebPalette.neutral900;

/// Hàng đợi báo cáo vi phạm theo trạng thái (web `ReportQueue`, dùng chung cho kiểm duyệt viên và quản trị nhóm): xem,
/// đánh dấu đã xử lý hoặc bỏ qua, mở bài/bình luận bị báo cáo.
///
/// [load] và [resolve] chọn hàng đợi: kiểm duyệt viên (`/moderation/reports`) hoặc của một nhóm
/// (`/groups/<id>/reports`). [focusReportId] (`?report=` của liên kết thông báo) tô và cuộn tới báo cáo đó.
class SocialReportQueue extends StatefulWidget {
  final Future<SocialReportPage> Function(String status, String? cursor) load;
  final Future<void> Function(String reportId, String decision, String? note) resolve;
  final String? focusReportId;

  /// Gọi sau khi xử lý xong một báo cáo (cập nhật chấm số nơi cha).
  final VoidCallback? onChanged;

  const SocialReportQueue({
    super.key,
    required this.load,
    required this.resolve,
    this.focusReportId,
    this.onChanged,
  });

  @override
  State<SocialReportQueue> createState() => _SocialReportQueueState();
}

class _SocialReportQueueState extends State<SocialReportQueue> with AutomaticKeepAliveClientMixin {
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
      final page = await widget.load(_status, null);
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
      final page = await widget.load(_status, cursor);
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
    final note = await socialAskText(
      context,
      title: resolved ? 'Đánh dấu đã xử lý' : 'Bỏ qua báo cáo',
      label: 'Ghi chú',
      hint: 'Ghi chú cách xử lý (không bắt buộc)',
      confirm: resolved ? 'Đã xử lý' : 'Bỏ qua',
      required: false,
      onSubmit: (text) => widget.resolve(report.id, decision, text.isEmpty ? null : text),
      failText: 'Không xử lý được báo cáo.',
    );
    if (note == null || !mounted) return;
    setState(() {
      _items.removeWhere((r) => r.id == report.id);
      _openCount = _openCount > 0 ? _openCount - 1 : 0;
    });
    AppToast.success(context, resolved ? 'Đã đánh dấu đã xử lý.' : 'Đã bỏ qua báo cáo.');
    widget.onChanged?.call();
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
          if (_error != null) SocialErrorView(message: _error!, onRetry: _load, compact: true),
          if (focusId != null && !_loading && _error == null && !focusFound)
            const SocialNotice('Báo cáo trong thông báo không có ở danh sách này; có thể đã được xử lý.'),
          if (_loading)
            const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
          else if (_items.isEmpty && _error == null)
            SocialEmptyLine(_status == 'open'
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
          color: highlighted ? _kPrimary : WebPalette.neutral200,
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
                    icon: const Icon(LucideIcons.x, size: 16),
                    label: const Text('Bỏ qua'),
                  ),
                const SizedBox(width: 8),
                if (onResolve != null)
                  FilledButton.icon(
                    onPressed: onResolve,
                    icon: const Icon(LucideIcons.check, size: 16),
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
