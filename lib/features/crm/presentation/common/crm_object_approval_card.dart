import 'package:flutter/material.dart';
import '../../../../core/i18n/app_i18n.dart';
import '../../domain/common/crm_object_approval.dart';
import '../../domain/quotes/crm_quote_models.dart';
import '../quotes/crm_quote_panels.dart';
import 'crm_state_views.dart';
import 'crm_ui.dart';

/// Khối duyệt ở chi tiết hợp đồng, đơn bán (Quy trình duyệt của Kinh doanh): trạng thái Chờ duyệt / Đã duyệt / Bị từ chối kèm lý
/// do, nút Trình duyệt (cờ `canSubmit` do máy chủ tính) và Thu hồi, kèm thanh tiến trình các bước. Rỗng khi đối tượng không có
/// luồng duyệt và chưa từng trình.
class CrmObjectApprovalCard extends StatefulWidget {
  final CrmObjectApproval? approval;

  /// Hợp đồng hay đơn: chỉ để chọn từ ngữ.
  final bool isContract;
  final bool canWrite;
  final bool busy;
  final VoidCallback onSubmit;
  final VoidCallback onWithdraw;
  final Future<CrmApprovalProgress?> Function() loadProgress;

  const CrmObjectApprovalCard({
    super.key,
    required this.approval,
    required this.isContract,
    required this.canWrite,
    required this.busy,
    required this.onSubmit,
    required this.onWithdraw,
    required this.loadProgress,
  });

  @override
  State<CrmObjectApprovalCard> createState() => _CrmObjectApprovalCardState();
}

class _CrmObjectApprovalCardState extends State<CrmObjectApprovalCard> {
  CrmApprovalProgress? _progress;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant CrmObjectApprovalCard old) {
    super.didUpdateWidget(old);
    if (old.approval?.status != widget.approval?.status || old.approval?.instanceId != widget.approval?.instanceId) _load();
  }

  Future<void> _load() async {
    final approval = widget.approval;
    if (approval == null || (approval.instanceId ?? '').isEmpty) {
      if (_progress != null) setState(() => _progress = null);
      return;
    }
    final id = ++_request;
    final result = await widget.loadProgress();
    if (!mounted || id != _request) return;
    setState(() => _progress = result);
  }

  @override
  Widget build(BuildContext context) {
    final approval = widget.approval;
    if (approval == null) return const SizedBox.shrink();
    final noun = (widget.isContract ? 'crm.approval.noun_contract' : 'crm.approval.noun_order').tr();
    final flow = (approval.flowName ?? '').isEmpty ? '' : ' “${approval.flowName}”';
    final message = switch (approval.status) {
      'PENDING' => 'crm.approval.pending'.tr(args: {'noun': noun, 'flow': flow}),
      'APPROVED' => 'crm.approval.approved'.tr(args: {'flow': flow}),
      'REJECTED' => [
          'crm.approval.rejected'.tr(),
          if ((approval.reason ?? '').isNotEmpty) approval.reason!,
          'crm.approval.rejected_hint'.tr(args: {'noun': noun}),
        ].join('\n'),
      _ => 'crm.approval.required'.tr(args: {'noun': noun, 'flow': flow}),
    };
    final kind = switch (approval.status) {
      'PENDING' => CrmBannerKind.warning,
      'APPROVED' => CrmBannerKind.success,
      'REJECTED' => CrmBannerKind.error,
      _ => CrmBannerKind.info,
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CrmBanner(kind: kind, message: message),
          if (approval.canSubmit || (approval.pending && widget.canWrite))
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (approval.canSubmit)
                    CrmButton(label: 'crm.approval.submit'.tr(), onPressed: widget.busy ? null : widget.onSubmit),
                  if (approval.pending && widget.canWrite)
                    CrmButton(label: 'crm.approval.withdraw'.tr(), outlined: true, onPressed: widget.busy ? null : widget.onWithdraw),
                ],
              ),
            ),
          if (_progress != null && _progress!.steps.isNotEmpty) CrmApprovalProgressView(progress: _progress!),
        ],
      ),
    );
  }
}
