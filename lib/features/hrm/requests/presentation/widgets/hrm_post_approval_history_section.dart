import 'package:flutter/material.dart';
import 'package:power_quality_analysis/shared/widgets/ep_surface.dart';

import '../../../../../core/i18n/app_i18n.dart';
import '../../data/hrm_post_approval_service.dart';
import '../../domain/post_approval_edit_logic.dart';
import '../../domain/post_approval_edit_models.dart';
import 'hrm_post_approval_changes_view.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Mục "Đã chỉnh sửa sau duyệt (n)" trong chi tiết đơn (duyệt và đơn của tôi): danh sách các lần chỉnh sửa mới nhất
/// trước; bấm một lần để xem từng trường cũ -> mới, hậu quả, lý do, người sửa và căn cứ thẩm quyền.
/// Không có lần nào, chưa có quyền xem hoặc máy chủ chưa cập nhật thì không hiện gì (không chặn màn chi tiết).
class HrmPostApprovalHistorySection extends StatefulWidget {
  /// Khoá API của loại đơn (`leave`, `ot`, `business_trip`, `correction`, `shift_change`, `advance`) hoặc khoá màn duyệt.
  final String kind;
  final String requestId;
  final HrmPostApprovalService? service;

  /// Đổi giá trị để nạp lại (sau khi vừa chỉnh sửa).
  final int refreshKey;

  const HrmPostApprovalHistorySection({
    super.key,
    required this.kind,
    required this.requestId,
    this.service,
    this.refreshKey = 0,
  });

  @override
  State<HrmPostApprovalHistorySection> createState() => _HrmPostApprovalHistorySectionState();
}

class _HrmPostApprovalHistorySectionState extends State<HrmPostApprovalHistorySection> {
  List<HrmPostApprovalEditRecord> _edits = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant HrmPostApprovalHistorySection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshKey != widget.refreshKey ||
        oldWidget.requestId != widget.requestId ||
        oldWidget.kind != widget.kind) {
      _load();
    }
  }

  Future<void> _load() async {
    final kind = postApprovalKindOf(widget.kind);
    if (kind == null || widget.requestId.isEmpty) {
      if (_edits.isNotEmpty && mounted) setState(() => _edits = const []);
      return;
    }
    try {
      final res = await (widget.service ?? HrmPostApprovalService.instance).history(kind, widget.requestId);
      if (mounted) setState(() => _edits = res.edits);
    } catch (_) {
      // Chưa có quyền xem hoặc máy chủ chưa cập nhật: bỏ phần lịch sử.
      if (mounted) setState(() => _edits = const []);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_edits.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 12),
      child: Column(
        key: const ValueKey('post-approval-history'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(LucideIcons.history, size: 16, color: WebPalette.info500X4338ca),
              const SizedBox(width: 6),
              Text(
                'hrm_post_edit.history_title'.tr(args: {'count': _edits.length}),
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
              ),
            ],
          ),
          const SizedBox(height: 8),
          for (final edit in _edits) _EditTile(edit: edit),
        ],
      ),
    );
  }
}

class _EditTile extends StatelessWidget {
  final HrmPostApprovalEditRecord edit;
  const _EditTile({required this.edit});

  @override
  Widget build(BuildContext context) {
    final basis = actorBasisText(edit);
    final when = dateTimeVn(edit.createdAt);
    return EpSurface(
      margin: const EdgeInsets.only(bottom: 8),
      color: WebPalette.neutral100Xeef2ff,
      borderRadius: BorderRadius.circular(12),
      side: const BorderSide(color: WebPalette.info100Xe0e7ff),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          key: ValueKey('post-approval-edit-${edit.id}'),
          tilePadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
          childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          title: Text(
            editHeadline(edit),
            style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: WebPalette.neutral900),
          ),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (when.isNotEmpty || basis.isNotEmpty)
                Text(
                  [if (when.isNotEmpty) when, if (basis.isNotEmpty) basis].join(' · '),
                  style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral500),
                ),
              const SizedBox(height: 3),
              Text.rich(
                TextSpan(children: [
                  TextSpan(
                    text: '${'hrm_post_edit.reason_label'.tr()}: ',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  TextSpan(text: edit.reason),
                ]),
                style: const TextStyle(fontSize: 12.5, color: WebPalette.neutral800),
              ),
            ],
          ),
          children: [
            HrmPostApprovalChangesView(
              changes: edit.changes,
              consequences: edit.consequences,
              consequencesTitle: 'hrm_post_edit.consequences_done'.tr(),
            ),
          ],
        ),
      ),
    );
  }
}
