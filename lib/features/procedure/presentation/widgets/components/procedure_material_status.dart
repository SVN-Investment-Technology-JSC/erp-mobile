import 'package:flutter/material.dart';
import '../../../../../core/i18n/app_i18n.dart';
import '../../../data/models/procedure_models.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// "Vật tư cần cho bước này" của bước đang làm, như `MaterialStatus` trên web: danh sách vật tư,
/// thiếu/còn theo lần kiểm tồn gần nhất, cảnh báo bị chặn hoàn tất khi thiếu, mã phiếu giữ hàng
/// và nút "Kiểm lại tồn kho". Bước không cần vật tư thì không hiện gì.
class ProcedureMaterialStatusCard extends StatelessWidget {
  final ProcedureInstanceStep step;
  final bool busy;
  final VoidCallback? onRecheck;

  const ProcedureMaterialStatusCard({super.key, required this.step, this.busy = false, this.onRecheck});

  /// Chữ trạng thái của một dòng vật tư: thiếu N, còn N, hay chưa kiểm.
  static String lineStatus(ProcedureStepMaterial item, ProcedureStepMaterialCheck? check) {
    final line = check?.lineFor(item.materialCode);
    if (line == null) return 'procedure.material.not_checked'.tr();
    if (line.short > 0) return 'procedure.material.short'.tr(args: {'qty': formatProcedureQuantity(line.short)});
    return 'procedure.material.available'.tr(args: {'qty': formatProcedureQuantity(line.available)});
  }

  @override
  Widget build(BuildContext context) {
    if (step.materials.isEmpty) return const SizedBox.shrink();
    final check = step.materialCheck;
    final short = check?.isShort == true;
    final border = short ? WebPalette.danger200Xfca5a5 : WebPalette.neutral200;

    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: short ? WebPalette.danger50Xfef2f2 : Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'procedure.material.title'.tr(),
                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: WebPalette.neutral900),
                ),
              ),
              if (onRecheck != null)
                TextButton.icon(
                  onPressed: busy ? null : onRecheck,
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  icon: const Icon(LucideIcons.package, size: 15),
                  label: Text(
                    busy ? 'procedure.material.rechecking'.tr() : 'procedure.material.recheck'.tr(),
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                ),
            ],
          ),
          if (short)
            Padding(
              padding: const EdgeInsets.only(top: 4, bottom: 4),
              child: Text(
                'procedure.material.blocked'.tr(),
                style: const TextStyle(fontSize: 12, color: WebPalette.danger600Xb91c1c, fontWeight: FontWeight.w600),
              ),
            )
          else if (step.materialReservations.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4, bottom: 4),
              child: Text(
                'procedure.material.reserved'.tr(args: {'codes': step.materialReservations.join(', ')}),
                style: const TextStyle(fontSize: 12, color: WebPalette.success700X047857),
              ),
            ),
          const SizedBox(height: 4),
          for (final item in step.materials) _line(item, check),
          if (check?.checkedAt != null && check!.checkedAt!.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                'procedure.material.checked_at'.tr(args: {'time': _formatTime(check.checkedAt!)}),
                style: const TextStyle(fontSize: 11, color: WebPalette.neutral500),
              ),
            ),
        ],
      ),
    );
  }

  Widget _line(ProcedureStepMaterial item, ProcedureStepMaterialCheck? check) {
    final line = check?.lineFor(item.materialCode);
    final isShort = line != null && line.short > 0;
    final need = 'procedure.material.need'.tr(args: {
      'qty': formatProcedureQuantity(item.quantity),
      'unit': (item.unit ?? '').trim(),
    }).trim();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(item.displayName, style: const TextStyle(fontSize: 12.5, color: WebPalette.neutral800)),
          ),
          const SizedBox(width: 8),
          Text(need, style: const TextStyle(fontSize: 12, color: WebPalette.neutral500)),
          const SizedBox(width: 8),
          Text(
            lineStatus(item, check),
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: isShort ? WebPalette.danger600Xb91c1c : WebPalette.neutral900,
            ),
          ),
        ],
      ),
    );
  }

  static String _formatTime(String iso) {
    final parsed = DateTime.tryParse(iso)?.toLocal();
    if (parsed == null) return iso;
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(parsed.hour)}:${two(parsed.minute)} ${two(parsed.day)}/${two(parsed.month)}/${parsed.year}';
  }
}
