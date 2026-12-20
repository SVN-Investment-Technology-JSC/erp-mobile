import 'package:flutter/material.dart';

import '../../../../../core/i18n/app_i18n.dart';
import '../../../../../shared/widgets/app_bottom_sheet.dart';
import '../../../data/models/hrm_models.dart';
import '../../../data/services/hrm_service.dart';
import '../../data/hrm_post_approval_service.dart';
import '../../domain/post_approval_edit_logic.dart';
import '../../domain/post_approval_edit_models.dart';
import 'hrm_post_approval_edit_sheet.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Nút "Chỉnh sửa đơn đã duyệt" trong chi tiết đơn của người duyệt. Hỏi máy chủ (`capability`) người dùng có sửa được
/// đơn này không (phạm vi duyệt, công tắc loại đơn, kỳ khoá, không tự sửa đơn của mình); chỉ hiện nút khi `canEdit`.
/// Chủ đơn không có nút (xem lịch sử ở mục "Đã chỉnh sửa sau duyệt"). Không gọi gì khi đơn chưa duyệt.
class HrmPostApprovalEditAction extends StatefulWidget {
  final HrmRequestItem request;
  final HrmPostApprovalService? service;
  final HrmService? hrmService;

  /// Sau khi đã sửa được hoặc bản đơn đã cũ: màn gọi nạp lại danh sách và đóng chi tiết (dữ liệu đang mở không còn đúng).
  final void Function(PostApprovalEditOutcome outcome) onChanged;

  const HrmPostApprovalEditAction({
    super.key,
    required this.request,
    required this.onChanged,
    this.service,
    this.hrmService,
  });

  @override
  State<HrmPostApprovalEditAction> createState() => _HrmPostApprovalEditActionState();
}

class _HrmPostApprovalEditActionState extends State<HrmPostApprovalEditAction> {
  HrmPostApprovalCapability? _cap;

  bool get _isApproved => widget.request.status == HrmRequestStatus.approved;

  HrmPostApprovalService get _service => widget.service ?? HrmPostApprovalService.instance;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final kind = postApprovalKindOf(widget.request.apiKind);
    if (!_isApproved || kind == null) return;
    try {
      final cap = await _service.capability(kind, widget.request.id);
      if (mounted) setState(() => _cap = cap);
    } catch (_) {
      // Máy chủ chưa cập nhật hoặc không đủ quyền đọc: giữ nguyên màn, chỉ không hiện nút.
    }
  }

  Future<void> _open(HrmPostApprovalCapability cap) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    var edited = false;
    final outcome = await showAppModalBottomSheet<PostApprovalEditOutcome>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => HrmPostApprovalEditSheet(
        request: widget.request,
        capability: cap,
        service: widget.service,
        hrmService: widget.hrmService,
        onEdited: () => edited = true,
      ),
    );
    if (outcome == PostApprovalEditOutcome.stale) {
      messenger?.hideCurrentSnackBar();
      messenger?.showSnackBar(SnackBar(
        content: Text(kPostApprovalStaleMessage),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 5),
      ));
      widget.onChanged(PostApprovalEditOutcome.stale);
    } else if (edited || outcome == PostApprovalEditOutcome.edited) {
      messenger?.hideCurrentSnackBar();
      messenger?.showSnackBar(SnackBar(
        content: Text('hrm_post_edit.saved_toast'.tr()),
        backgroundColor: WebPalette.success600X059669,
        behavior: SnackBarBehavior.floating,
      ));
      widget.onChanged(PostApprovalEditOutcome.edited);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cap = _cap;
    if (cap == null) return const SizedBox.shrink();
    if (showEditApprovedButton(isApproved: _isApproved, kind: widget.request.apiKind, capability: cap)) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            key: const ValueKey('post-approval-edit-button'),
            onPressed: () => _open(cap),
            icon: const Icon(LucideIcons.pencil, size: 16, color: WebPalette.info500),
            label: Text(
              'hrm_post_edit.action'.tr(),
              style: const TextStyle(color: WebPalette.info500, fontWeight: FontWeight.bold, fontSize: 13),
            ),
            style: OutlinedButton.styleFrom(
              side: const BorderSide(color: WebPalette.info200Xbfdbfe),
              padding: const EdgeInsets.symmetric(vertical: 11),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
          ),
        ),
      );
    }
    // Kỳ công/lương đã chốt: báo rõ lý do thay vì ẩn lặng lẽ (các lý do khác như "không có thẩm quyền" thì không hiện).
    if (cap.reasonCode == 'PERIOD_LOCKED') {
      return Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Text(
          key: const ValueKey('post-approval-edit-locked'),
          postApprovalBlockedMessage(cap),
          style: const TextStyle(fontSize: 12, color: WebPalette.warning800X92400e),
        ),
      );
    }
    return const SizedBox.shrink();
  }
}
