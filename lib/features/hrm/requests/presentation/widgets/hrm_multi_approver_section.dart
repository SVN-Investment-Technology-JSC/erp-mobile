import 'package:flutter/material.dart';
import '../../../../../services/hrm_service.dart';

/// Mục 3.3: Hiển thị danh sách nhiều người duyệt (ANY/ALL), trạng thái từng người và `procedureApprovalNotes`.
class HrmMultiApproverSection extends StatefulWidget {
  final HrmService hrmService;
  final String kind;
  final String requestId;
  final String? directApprovalMode;
  final List<String> procedureApprovalNotes;

  const HrmMultiApproverSection({
    super.key,
    required this.hrmService,
    required this.kind,
    required this.requestId,
    this.directApprovalMode,
    this.procedureApprovalNotes = const [],
  });

  @override
  State<HrmMultiApproverSection> createState() => _HrmMultiApproverSectionState();
}

class _HrmMultiApproverSectionState extends State<HrmMultiApproverSection> {
  List<Map<String, dynamic>> _approvers = const [];
  String? _mode;

  @override
  void initState() {
    super.initState();
    _mode = widget.directApprovalMode;
    _loadApprovers();
  }

  Future<void> _loadApprovers() async {
    final res = await widget.hrmService.getRequestDirectApprovals(kind: widget.kind, requestId: widget.requestId);
    if (!mounted) return;
    if (res.approvers.isNotEmpty || res.mode != null) {
      setState(() {
        _approvers = res.approvers;
        _mode = res.mode ?? _mode;
      });
    }
  }

  String _statusLabel(String raw) {
    switch (raw.toUpperCase()) {
      case 'APPROVED':
        return 'Đã duyệt';
      case 'REJECTED':
        return 'Từ chối';
      case 'NOT_REQUIRED':
      case 'SKIPPED':
        return 'Không cần nữa';
      default:
        return 'Chờ duyệt';
    }
  }

  Color _statusColor(String raw) {
    switch (raw.toUpperCase()) {
      case 'APPROVED':
        return const Color(0xFF059669);
      case 'REJECTED':
        return const Color(0xFFDC2626);
      case 'NOT_REQUIRED':
      case 'SKIPPED':
        return const Color(0xFF64748B);
      default:
        return const Color(0xFFD97706);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_approvers.isEmpty && widget.procedureApprovalNotes.isEmpty) {
      return const SizedBox.shrink();
    }
    final modeUpper = (_mode ?? 'ANY').toUpperCase();
    final modeText = modeUpper == 'ALL'
        ? 'Chế độ duyệt: Tất cả người duyệt đều phải duyệt (ALL)'
        : 'Chế độ duyệt: Một trong các người duyệt là đủ (ANY)';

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
          if (_approvers.length >= 2 || _mode != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(modeText, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: Color(0xFF475569))),
            ),
          ..._approvers.map((a) {
            final name = (a['approverName'] ?? a['assigneeName'] ?? a['fullName'] ?? a['name'] ?? 'Người duyệt').toString();
            final status = (a['status'] ?? a['decision'] ?? 'PENDING').toString();
            final color = _statusColor(status);
            return Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  Expanded(child: Text(name, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Color(0xFF0F172A)))),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(10)),
                    child: Text(_statusLabel(status), style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: color)),
                  ),
                ],
              ),
            );
          }),
          if (widget.procedureApprovalNotes.isNotEmpty) ...[
            if (_approvers.isNotEmpty) const Divider(height: 14),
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
