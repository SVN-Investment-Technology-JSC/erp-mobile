import 'package:flutter/material.dart';
import '../../../../../core/i18n/app_i18n.dart';
import '../../../data/models/procedure_models.dart';

/// Dòng gom các bước ở nhánh không đi (quy trình rẽ nhánh theo điều kiện, ví dụ "Duyệt báo giá theo cấp" có nhiều tuyến
/// duyệt và chỉ một tuyến chạy). Như web: không liệt kê từng bước giữa tiến trình để không ai nhầm là việc còn phải làm;
/// thu gọn sẵn, bấm để xem tên các bước đó.
class ProcedureSkippedBranch extends StatefulWidget {
  final List<ProcedureInstanceStep> steps;

  const ProcedureSkippedBranch({super.key, required this.steps});

  @override
  State<ProcedureSkippedBranch> createState() => _ProcedureSkippedBranchState();
}

class _ProcedureSkippedBranchState extends State<ProcedureSkippedBranch> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    if (widget.steps.isEmpty) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: const Color(0xFFF9FAFB),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFE5E7EB)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => setState(() => _open = !_open),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(
                children: [
                  const Icon(Icons.remove_circle_outline, size: 16, color: Color(0xFF6B7280)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'procedure.detail.skipped_branch'.tr(args: {'count': widget.steps.length}),
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF475569)),
                    ),
                  ),
                  Icon(_open ? Icons.expand_less : Icons.expand_more, size: 18, color: const Color(0xFF6B7280)),
                ],
              ),
            ),
          ),
          if (_open)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('procedure.detail.skipped_branch_hint'.tr(), style: const TextStyle(fontSize: 11, color: Color(0xFF6B7280))),
                  const SizedBox(height: 6),
                  for (final step in widget.steps)
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Text(
                        step.name,
                        style: const TextStyle(fontSize: 12, color: Color(0xFF6B7280)),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
