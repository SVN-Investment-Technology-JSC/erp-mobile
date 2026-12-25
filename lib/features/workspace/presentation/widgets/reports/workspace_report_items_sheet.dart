import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';
import 'package:flutter/material.dart';
import '../../../../../core/i18n/app_i18n.dart';
import '../../../domain/models/workspace_report_models.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// BottomSheet hiển thị danh sách công việc chi tiết khi bấm vào con số trên Báo cáo
/// Hỗ trợ Tab con theo trạng thái (Đang làm, Đã huỷ, Vướng mắc, Hoàn thành, Chưa làm)
/// Đồng bộ 1:1 với Web React `report-items-dialog.tsx`
class WorkspaceReportItemsSheet extends StatefulWidget {
  final String title;
  final String? subtitle;
  final Future<ReportItemList?> Function() loader;
  final List<ReportCount>? statusBreakdown;
  final String? initialStatus;
  final Future<ReportItemList?> Function(String? status)? statusLoader;

  /// Tên người phụ trách theo userId (cột "Người phụ trách" của web).
  final Map<String, String> userNames;

  /// Bấm tên công việc: mở chi tiết công việc (web `onOpenItem(projectId, workItemId)`).
  final void Function(ReportItemRow item)? onOpenItem;

  const WorkspaceReportItemsSheet({
    super.key,
    required this.title,
    this.subtitle,
    this.userNames = const {},
    this.onOpenItem,
    required this.loader,
    this.statusBreakdown,
    this.initialStatus,
    this.statusLoader,
  });

  static Future<void> show(
    BuildContext context, {
    required String title,
    String? subtitle,
    Map<String, String> userNames = const {},
    void Function(ReportItemRow item)? onOpenItem,
    required Future<ReportItemList?> Function() loader,
    List<ReportCount>? statusBreakdown,
    String? initialStatus,
    Future<ReportItemList?> Function(String? status)? statusLoader,
  }) {
    return showAppModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => WorkspaceReportItemsSheet(
        title: title,
        subtitle: subtitle,
        userNames: userNames,
        onOpenItem: onOpenItem,
        loader: loader,
        statusBreakdown: statusBreakdown,
        initialStatus: initialStatus,
        statusLoader: statusLoader,
      ),
    );
  }

  @override
  State<WorkspaceReportItemsSheet> createState() => _WorkspaceReportItemsSheetState();
}

class _WorkspaceReportItemsSheetState extends State<WorkspaceReportItemsSheet> {
  bool _loading = true;
  String? _error;
  ReportItemList? _data;
  String? _selectedStatus;

  @override
  void initState() {
    super.initState();
    _selectedStatus = widget.initialStatus;
    _fetch();
  }

  Future<void> _fetch() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = widget.statusLoader != null
          ? await widget.statusLoader!(_selectedStatus)
          : await widget.loader();
      if (mounted) {
        setState(() {
          _data = res;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = 'Không thể tải danh sách công việc: $e';
          _loading = false;
        });
      }
    }
  }

  void _onStatusTabSelected(String? status) {
    if (_selectedStatus == status) return;
    setState(() {
      _selectedStatus = status;
    });
    _fetch();
  }

  Color _getStatusColor(String status) {
    switch (status.toLowerCase()) {
      case 'todo':
        return WebPalette.neutral500;
      case 'in_progress':
        return WebPalette.info400X3b82f6;
      case 'blocked':
        return WebPalette.danger400Xef4444;
      case 'review':
        return WebPalette.warning500;
      case 'done':
        return WebPalette.success500X10b981;
      case 'cancelled':
        return WebPalette.neutral400;
      default:
        return WebPalette.neutral500;
    }
  }

  String _getStatusLabel(String status) {
    switch (status.toLowerCase()) {
      case 'todo':
        return 'Chưa làm';
      case 'in_progress':
        return 'Đang làm';
      case 'blocked':
        return 'Vướng mắc';
      case 'review':
        return 'Chờ duyệt';
      case 'done':
        return 'Hoàn thành';
      case 'cancelled':
        return 'Đã huỷ';
      default:
        return status;
    }
  }

  Color _getPriorityColor(String priority) {
    switch (priority.toLowerCase()) {
      case 'urgent':
        return WebPalette.danger500;
      case 'high':
        return WebPalette.warning500Xea580c;
      case 'normal':
        return WebPalette.info500;
      case 'low':
        return WebPalette.neutral500;
      default:
        return WebPalette.neutral500;
    }
  }

  String _getPriorityLabel(String priority) {
    switch (priority.toLowerCase()) {
      case 'urgent':
        return 'Khẩn cấp';
      case 'high':
        return 'Cao';
      case 'normal':
        return 'Bình thường';
      case 'low':
        return 'Thấp';
      default:
        return priority;
    }
  }

  Widget _buildStatusTabs() {
    final breakdown = widget.statusBreakdown;
    if (breakdown == null || breakdown.isEmpty) return const SizedBox.shrink();

    final totalCount = breakdown.fold<int>(0, (sum, item) => sum + item.count);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      color: Colors.white,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            // Tab "Tất cả"
            _buildTabChip(
              label: 'Tất cả',
              count: totalCount,
              isSelected: _selectedStatus == null,
              onTap: () => _onStatusTabSelected(null),
            ),
            const SizedBox(width: 8),
            // Từng trạng thái con
            ...breakdown.map((s) {
              final isSelected = _selectedStatus == s.key;
              final color = _getStatusColor(s.key);

              return Padding(
                padding: const EdgeInsets.only(right: 8),
                child: _buildTabChip(
                  label: _getStatusLabel(s.key),
                  count: s.count,
                  color: color,
                  isSelected: isSelected,
                  onTap: () => _onStatusTabSelected(s.key),
                ),
              );
            }),
          ],
        ),
      ),
    );
  }

  Widget _buildTabChip({
    required String label,
    required int count,
    Color? color,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected
              ? (color != null ? color.withValues(alpha: 0.15) : WebPalette.neutral900)
              : WebPalette.neutral100,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected
                ? (color ?? WebPalette.neutral900)
                : WebPalette.neutral300,
            width: isSelected ? 1.5 : 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (color != null) ...[
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              const SizedBox(width: 6),
            ],
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                color: isSelected
                    ? (color ?? Colors.white)
                    : WebPalette.neutral700,
              ),
            ),
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: BoxDecoration(
                color: isSelected
                    ? (color != null ? color.withValues(alpha: 0.2) : Colors.white.withValues(alpha: 0.2))
                    : WebPalette.neutral200,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '$count',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.bold,
                  color: isSelected
                      ? (color ?? Colors.white)
                      : WebPalette.neutral600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Web: "khoảng ngày · n[+] công việc" khi đã tải xong, trước đó chỉ khoảng ngày.
  String get _subtitleText {
    final base = widget.subtitle ?? '';
    final data = _data;
    if (data == null) return base;
    final count = 'workspace.report.items_count'.tr(args: {'count': '${data.items.length}${data.truncated ? '+' : ''}'});
    return base.isEmpty ? count : '$base · $count';
  }

  static String _dmy(String? value) {
    if (value == null || value.length < 10) return value ?? '';
    final d = DateTime.tryParse(value);
    if (d == null) return value;
    final local = value.length > 10 ? d.toLocal() : d;
    return '${local.day.toString().padLeft(2, '0')}/${local.month.toString().padLeft(2, '0')}/${local.year}';
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final maxHeight = media.size.height * 0.88;

    return Container(
      constraints: BoxConstraints(maxHeight: maxHeight),
      decoration: const BoxDecoration(
        color: WebPalette.neutral50,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Drag indicator
          Center(
            child: Container(
              margin: const EdgeInsets.only(top: 10, bottom: 8),
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: WebPalette.neutral300,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          // Header
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _selectedStatus != null
                            ? 'Công việc · ${_getStatusLabel(_selectedStatus!)}'
                            : widget.title,
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
                      ),
                      if (_subtitleText.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          _subtitleText,
                          style: const TextStyle(fontSize: 12, color: WebPalette.neutral500),
                        ),
                      ],
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(LucideIcons.x, color: WebPalette.neutral500, size: 20),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          ),
          // Tab con trạng thái
          _buildStatusTabs(),
          const Divider(height: 1, color: WebPalette.neutral200),

          // Content body
          Expanded(
            child: _buildBody(),
          ),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator(color: WebPalette.warning500));
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(LucideIcons.circleAlert, size: 40, color: WebPalette.danger500),
              const SizedBox(height: 12),
              Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: WebPalette.danger500)),
              const SizedBox(height: 12),
              ElevatedButton(onPressed: _fetch, child: const Text('Thử lại')),
            ],
          ),
        ),
      );
    }

    final items = _data?.items ?? [];
    if (items.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(LucideIcons.inbox, size: 48, color: WebPalette.neutral400),
              SizedBox(height: 10),
              Text('Không có công việc nào thoả điều kiện', style: TextStyle(color: WebPalette.neutral500, fontSize: 13.5)),
            ],
          ),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      itemCount: items.length + (_data?.truncated == true ? 1 : 0),
      itemBuilder: (context, index) {
        if (index == items.length) {
          return Container(
            margin: const EdgeInsets.symmetric(vertical: 8),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: WebPalette.primary50,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: WebPalette.primary300Xfde68a),
            ),
            child: const Text(
              'Danh sách quá dài đã được thu gọn hiển thị 100 công việc đầu tiên.',
              style: TextStyle(fontSize: 11.5, color: WebPalette.warning700Xb45309),
              textAlign: TextAlign.center,
            ),
          );
        }

        final item = items[index];
        final statusColor = _getStatusColor(item.status);
        final priorityColor = _getPriorityColor(item.priority);

        return Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: WebPalette.neutral200),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: WebPalette.neutral100,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            item.code.isNotEmpty ? item.code : '#',
                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: WebPalette.neutral600),
                          ),
                        ),
                        if (item.projectCode.isNotEmpty)
                          Text(
                            item.projectCode,
                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: WebPalette.info500),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    flex: 0,
                    child: Wrap(
                      spacing: 4,
                      runSpacing: 4,
                      alignment: WrapAlignment.end,
                      children: [
                        // Priority
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                          decoration: BoxDecoration(
                            color: priorityColor.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            _getPriorityLabel(item.priority),
                            style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: priorityColor),
                          ),
                        ),
                        // Status
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                          decoration: BoxDecoration(
                            color: statusColor.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            _getStatusLabel(item.status),
                            style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: statusColor),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              // Web: tên công việc là nút link "Mở chi tiết công việc".
              widget.onOpenItem == null
                  ? Text(
                      item.title,
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
                    )
                  : InkWell(
                      onTap: () => widget.onOpenItem!(item),
                      child: Text(
                        item.title,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: WebPalette.info600X1d4ed8,
                          decoration: TextDecoration.underline,
                          decorationColor: WebPalette.info600X1d4ed8,
                        ),
                      ),
                    ),
              const SizedBox(height: 6),
              // Cột Người phụ trách / Hạn / Ngày xong của web.
              Wrap(
                spacing: 12,
                runSpacing: 4,
                children: [
                  _meta(LucideIcons.user,
                      item.assigneeUserId == null || item.assigneeUserId!.isEmpty
                          ? 'workspace.report.item_unassigned'.tr()
                          : (widget.userNames[item.assigneeUserId] ?? item.assigneeUserId!)),
                  if ((item.plannedEnd ?? '').isNotEmpty)
                    _meta(LucideIcons.calendar, 'workspace.report.item_due'.tr(args: {'date': _dmy(item.plannedEnd)})),
                  if ((item.actualEnd ?? '').isNotEmpty)
                    _meta(LucideIcons.circleCheck, 'workspace.report.item_done'.tr(args: {'date': _dmy(item.actualEnd)})),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _meta(IconData icon, String text) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: WebPalette.neutral500),
          const SizedBox(width: 4),
          Text(text, style: const TextStyle(fontSize: 11, color: WebPalette.neutral500)),
        ],
      );
}
