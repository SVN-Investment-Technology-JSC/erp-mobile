import 'package:flutter/material.dart';
import '../../../../../core/i18n/app_i18n.dart';
import '../../../../../core/services/module_business_service.dart';
import '../../../data/models/procedure_models.dart';
import '../../../utils/procedure_wbs_logic.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Khối "Hồ sơ liên quan" như `LinkedPanel` của web: hồ sơ mẹ đã mở ra hồ sơ này, nhánh rẽ (đơn vật tư mượn/xuất,
/// mua sắm chạy song song) và hồ sơ nối tiếp (quy trình gắn vào bước). Không có hồ sơ liên quan thì không chiếm chỗ.
/// Hồ sơ con tìm trong danh sách hồ sơ của workspace (dùng bản nhớ tạm, chưa có thì tải một lần).
class ProcedureLinkedPanel extends StatefulWidget {
  final ProcedureInstance instance;
  final ModuleBusinessService service;
  final ValueChanged<String> onOpen;

  const ProcedureLinkedPanel({super.key, required this.instance, required this.service, required this.onOpen});

  @override
  State<ProcedureLinkedPanel> createState() => _ProcedureLinkedPanelState();
}

class _ProcedureLinkedPanelState extends State<ProcedureLinkedPanel> {
  List<ProcedureInstance> _all = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant ProcedureLinkedPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.instance.id != widget.instance.id) _load();
  }

  Future<void> _load() async {
    final cached = ModuleBusinessService.cachedProcedureWorkspace;
    if (cached != null && mounted) setState(() => _all = cached.instances);
    try {
      final ws = await widget.service.getProcedureWorkspace();
      if (mounted) setState(() => _all = ws.instances);
    } catch (_) {}
  }

  static String _statusLabel(String status) {
    switch (status) {
      case 'running':
        return 'procedure.status.running'.tr();
      case 'completed':
        return 'procedure.status.completed'.tr();
      case 'rejected':
        return 'procedure.status.rejected'.tr();
      case 'cancelled':
        return 'procedure.status.cancelled'.tr();
      case 'reversed':
        return 'procedure.status.reversed'.tr();
      default:
        return status;
    }
  }

  static Color _statusColor(String status) {
    switch (status) {
      case 'completed':
        return WebPalette.success500;
      case 'rejected':
      case 'cancelled':
        return WebPalette.danger500;
      case 'reversed':
        return const Color(0xFF7C3AED);
      default:
        return WebPalette.info500;
    }
  }

  @override
  Widget build(BuildContext context) {
    final groups = ProcedureWbsLogic.linkedGroups(widget.instance, _all);
    if (groups.isEmpty) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10), border: Border.all(color: WebPalette.neutral300)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('procedure.linked.title'.tr(), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: WebPalette.neutral900)),
          if (groups.parent != null) _group('procedure.linked.parent'.tr(), [groups.parent!], ordered: false),
          if (groups.branches.isNotEmpty) _group('procedure.linked.branches'.tr(), groups.branches, ordered: false),
          if (groups.sequential.isNotEmpty) _group('procedure.linked.sequential'.tr(), groups.sequential, ordered: true),
        ],
      ),
    );
  }

  Widget _group(String title, List<ProcedureInstance> items, {required bool ordered}) {
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(title, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: WebPalette.neutral600)),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(color: WebPalette.neutral100, borderRadius: BorderRadius.circular(8)),
                child: Text('${items.length}', style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700)),
              ),
            ],
          ),
          const SizedBox(height: 4),
          for (var i = 0; i < items.length; i++)
            InkWell(
              onTap: () => widget.onOpen(items[i].id),
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    if (ordered)
                      Container(
                        width: 20,
                        height: 20,
                        alignment: Alignment.center,
                        margin: const EdgeInsets.only(right: 8),
                        decoration: const BoxDecoration(color: WebPalette.info100Xdbeafe, shape: BoxShape.circle),
                        child: Text('${i + 1}', style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: WebPalette.info600X1d4ed8)),
                      ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(items[i].code, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: WebPalette.neutral500)),
                          Text(items[i].title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(_statusLabel(items[i].status), style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: _statusColor(items[i].status))),
                    const Icon(LucideIcons.chevronRight, size: 18, color: WebPalette.neutral400),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
