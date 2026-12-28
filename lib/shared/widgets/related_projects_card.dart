import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_colors.dart';
import '../../features/notifications/data/services/notification_router.dart';
import '../../features/workspace/data/datasources/workspace_related_objects_api.dart';
import '../../features/workspace/domain/models/related_object_models.dart';
import 'app_card.dart';

/// Khung "Dự án liên quan" chỉ đọc cho màn chi tiết của mọi phân hệ (web `RelatedProjectsList`): dự án, công việc đã gắn
/// hồ sơ này ở Không gian làm việc. Không ghi gì, không đổi dữ liệu. Chưa có liên kết, không dùng được Dự án hoặc lỗi tải
/// thì không vẽ gì, để màn của phân hệ giữ nguyên.
class RelatedProjectsCard extends StatefulWidget {
  /// Khoá loại theo hợp đồng `linkable` (vd `crm.customer`, `finance.payment`, `inventory.issue`).
  final String kind;
  final String objectId;
  final EdgeInsetsGeometry? margin;
  final WorkspaceRelatedObjectsApi? api;

  const RelatedProjectsCard({super.key, required this.kind, required this.objectId, this.margin, this.api});

  @override
  State<RelatedProjectsCard> createState() => _RelatedProjectsCardState();
}

class _RelatedProjectsCardState extends State<RelatedProjectsCard> {
  List<RelatedPlacement> _items = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant RelatedProjectsCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.kind != widget.kind || oldWidget.objectId != widget.objectId) _load();
  }

  Future<void> _load() async {
    if (widget.objectId.isEmpty) return;
    final res = await (widget.api ?? WorkspaceRelatedObjectsApi()).listByObject(widget.kind, widget.objectId);
    if (!mounted) return;
    setState(() => _items = res.ok ? (res.data ?? const []) : const []);
  }

  @override
  Widget build(BuildContext context) {
    if (_items.isEmpty) return const SizedBox.shrink();
    return AppCard(
      margin: widget.margin,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Dự án liên quan', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
          const SizedBox(height: 4),
          for (final item in _items)
            InkWell(
              onTap: () => NotificationRouter.navigateFromPayload(context, {'webLink': item.webLink}),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  children: [
                    const Icon(LucideIcons.folderKanban, size: 18, color: AppColors.primary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${item.projectCode} · ${item.projectName}',
                            style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: AppColors.primary),
                          ),
                          if (item.isWorkItem)
                            Text(item.entityLabel ?? 'Công việc', style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                        ],
                      ),
                    ),
                    const Icon(LucideIcons.chevronRight, size: 18, color: AppColors.textSecondary),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
