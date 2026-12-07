import 'package:flutter/material.dart';
import '../../../../../core/i18n/app_i18n.dart';
import '../../../data/services/hrm_service.dart';
import '../../data/hrm_approval_progress_service.dart';
import '../../domain/approval_progress_logic.dart';

/// Danh sách người duyệt của đơn duyệt trực tiếp "tất cả phải duyệt": từng người đã duyệt (kèm giờ, ý kiến) hay đang chờ,
/// đánh dấu "bạn"; tiêu đề "1/2 đã duyệt". Kèm `procedureApprovalNotes` của đơn đi qua quy trình.
class HrmMultiApproverSection extends StatefulWidget {
  final HrmService hrmService;
  final String kind;
  final String requestId;
  final String? directApprovalMode;
  final List<String> procedureApprovalNotes;

  /// Tóm tắt đã có sẵn (từ danh sách) để hiện ngay; vẫn nạp lại từ máy chủ.
  final DirectApprovalSummary? initialSummary;

  /// Gọi mỗi khi nạp xong tóm tắt (null khi đơn không thuộc nhóm duyệt trực tiếp hoặc máy chủ cũ).
  final ValueChanged<DirectApprovalSummary?>? onSummary;

  /// Dịch vụ tiến độ; truyền khi kiểm thử.
  final HrmApprovalProgressService? progressService;

  /// Tăng giá trị để nạp lại (sau khi duyệt, rút lại duyệt).
  final int reloadToken;

  const HrmMultiApproverSection({
    super.key,
    required this.hrmService,
    required this.kind,
    required this.requestId,
    this.directApprovalMode,
    this.procedureApprovalNotes = const [],
    this.initialSummary,
    this.onSummary,
    this.progressService,
    this.reloadToken = 0,
  });

  @override
  State<HrmMultiApproverSection> createState() => _HrmMultiApproverSectionState();
}

class _HrmMultiApproverSectionState extends State<HrmMultiApproverSection> {
  DirectApprovalSummary? _summary;

  @override
  void initState() {
    super.initState();
    _summary = widget.initialSummary;
    _load();
  }

  @override
  void didUpdateWidget(covariant HrmMultiApproverSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.reloadToken != widget.reloadToken) _load();
  }

  Future<void> _load() async {
    final service = widget.progressService ?? HrmApprovalProgressService.instance;
    final all = await service.fetchDirectApprovals();
    if (!mounted) return;
    final found = all[directApprovalKey(widget.kind, widget.requestId)];
    setState(() => _summary = found);
    widget.onSummary?.call(found);
  }

  String _statusLabel(String raw) {
    switch (raw.toLowerCase()) {
      case 'approved':
        return 'hrm_approval.status_approved'.tr();
      case 'rejected':
        return 'hrm_approval.status_rejected'.tr();
      default:
        return 'hrm_approval.status_pending'.tr();
    }
  }

  Color _statusColor(String raw) {
    switch (raw.toLowerCase()) {
      case 'approved':
        return const Color(0xFF059669);
      case 'rejected':
        return const Color(0xFFDC2626);
      default:
        return const Color(0xFFD97706);
    }
  }

  String _time(DateTime t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')} ${t.day.toString().padLeft(2, '0')}/${t.month.toString().padLeft(2, '0')}';

  Widget _approverRow(DirectApprover a) {
    final color = _statusColor(a.status);
    final sub = <String>[
      if (!a.approved && a.label.trim().isNotEmpty && personNameOf(a.label) != a.label.trim()) a.label.trim(),
      if (a.approved && a.at != null) _time(a.at!),
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text.rich(
                  TextSpan(children: [
                    TextSpan(text: a.displayName, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Color(0xFF0F172A))),
                    if (a.isMe)
                      TextSpan(
                        text: '  (${'hrm_approval.you'.tr()})',
                        style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Color(0xFF2563EB)),
                      ),
                  ]),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(10)),
                child: Text(_statusLabel(a.status), style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: color)),
              ),
            ],
          ),
          if (sub.isNotEmpty) Text(sub, style: const TextStyle(fontSize: 11, color: Color(0xFF64748B))),
          if ((a.comment ?? '').isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text('"${a.comment}"', style: const TextStyle(fontSize: 11.5, fontStyle: FontStyle.italic, color: Color(0xFF334155))),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final summary = _summary;
    final hasApprovers = summary != null && summary.approvers.isNotEmpty;
    if (!hasApprovers && widget.procedureApprovalNotes.isEmpty) return const SizedBox.shrink();
    final progress = summary?.progress;

    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (hasApprovers)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text('hrm_approval.approvers_title'.tr(),
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF475569))),
                  ),
                  if (progress != null)
                    Text(
                      'hrm_approval.progress'.tr(args: {'done': progress.done, 'total': progress.total}),
                      style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Color(0xFF1D4ED8)),
                    ),
                ],
              ),
            ),
          if (hasApprovers) ...summary.approvers.map(_approverRow),
          if (widget.procedureApprovalNotes.isNotEmpty) ...[
            if (hasApprovers) const Divider(height: 14),
            ...widget.procedureApprovalNotes.map((n) => Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.info_outline_rounded, size: 14, color: Color(0xFF2563EB)),
                      const SizedBox(width: 6),
                      Expanded(child: Text(n, style: const TextStyle(fontSize: 12, color: Color(0xFF334155)))),
                    ],
                  ),
                )),
          ],
        ],
      ),
    );
  }
}
