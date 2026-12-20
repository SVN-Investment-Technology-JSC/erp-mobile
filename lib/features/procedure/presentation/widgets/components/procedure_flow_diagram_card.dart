import 'package:flutter/material.dart';
import '../../../data/models/procedure_models.dart';
import '../../../../../core/theme/colors.dart';
import '../../../../../core/i18n/app_i18n.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

class ProcedureFlowDiagramCard extends StatelessWidget {
  final List<ProcedureDefinition> definitions;
  final String? selectedDefinitionId;
  final VoidCallback onSelectProcedure;

  const ProcedureFlowDiagramCard({
    super.key,
    required this.definitions,
    required this.selectedDefinitionId,
    required this.onSelectProcedure,
  });

  @override
  Widget build(BuildContext context) {
    ProcedureDefinition? currentDef;
    if (definitions.isNotEmpty) {
      currentDef = definitions.firstWhere(
        (d) => d.id == selectedDefinitionId,
        orElse: () => definitions.first,
      );
    }
    final sortedSteps = currentDef != null
        ? ([...currentDef.steps]..sort((a, b) => a.order.compareTo(b.order)))
        : <ProcedureStepDefinition>[];

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: WebPalette.neutral200),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'procedure.flow.title'.tr(),
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.5,
              color: AppColors.slate600,
            ),
          ),
          const SizedBox(height: 14),

          // Dropdown selector
          Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: onSelectProcedure,
              borderRadius: BorderRadius.circular(8),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: WebPalette.neutral300),
                ),
                child: Row(
                  children: [
                    const Icon(LucideIcons.workflow, size: 16, color: WebPalette.info500),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        currentDef?.displayName ?? 'procedure.flow.no_procedure'.tr(),
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: WebPalette.neutral900,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const Icon(LucideIcons.chevronDown, size: 18, color: AppColors.slate500),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Flow step cards
          if (sortedSteps.isEmpty)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 20),
              alignment: Alignment.center,
              child: Text(
                'procedure.flow.no_steps'.tr(),
                style: const TextStyle(fontSize: 13, color: AppColors.slate400),
              ),
            )
          else
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (int i = 0; i < sortedSteps.length; i++) ...[
                    _buildDynamicFlowStepCard(
                      stepNum: '${i + 1}',
                      stepName: sortedSteps[i].name,
                      roles: sortedSteps[i].roles,
                    ),
                    if (i < sortedSteps.length - 1)
                      const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 6),
                        child: Icon(LucideIcons.chevronRight, size: 18, color: AppColors.slate400),
                      ),
                  ],
                ],
              ),
            ),

          const Padding(
            padding: EdgeInsets.symmetric(vertical: 14),
            child: Divider(height: 1, color: WebPalette.neutral100),
          ),

          // RACI Legend: QUY TRÌNH · BƯỚC
          _buildRaciLegend(),
        ],
      ),
    );
  }

  Widget _buildRaciLegend() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'procedure.flow.legend_title'.tr(),
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.5,
            color: WebPalette.neutral500,
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(child: _buildRaciLegendItem('S', 'procedure.raci.s_label'.tr(), WebPalette.primary200Xfef9c3, WebPalette.warning800X854d0e, WebPalette.primary300Xfef08a)),
            Expanded(child: _buildRaciLegendItem('R', 'procedure.raci.r_label'.tr(), WebPalette.info100Xdbeafe, WebPalette.info700X1e40af, WebPalette.info200Xbfdbfe)),
            Expanded(child: _buildRaciLegendItem('E', 'procedure.raci.e_label'.tr(), WebPalette.warning100Xffedd5, WebPalette.warning700X9a3412, WebPalette.warning200Xfed7aa)),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(child: _buildRaciLegendItem('C', 'procedure.raci.c_label'.tr(), const Color(0xFFF3E8FF), const Color(0xFF6B21A8), const Color(0xFFE9D5FF))),
            Expanded(child: _buildRaciLegendItem('A', 'procedure.raci.a_label'.tr(), WebPalette.success50Xdcfce7, WebPalette.success700X166534, WebPalette.success100Xbbf7d0)),
            Expanded(child: _buildRaciLegendItem('I', 'procedure.raci.i_label'.tr(), WebPalette.neutral100, WebPalette.neutral600, WebPalette.neutral200)),
          ],
        ),
      ],
    );
  }

  Widget _buildRaciLegendItem(String code, String label, Color bg, Color text, Color border) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 18,
          height: 18,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: border),
          ),
          child: Text(
            code,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w900,
              color: text,
              height: 1.0,
            ),
          ),
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 11,
              color: WebPalette.neutral700,
              fontWeight: FontWeight.w500,
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }

  Widget _buildDynamicFlowStepCard({
    required String stepNum,
    required String stepName,
    required List<String> roles,
  }) {
    return Container(
      width: 140,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: WebPalette.neutral50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: WebPalette.neutral200),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 24,
            height: 24,
            decoration: BoxDecoration(
              color: WebPalette.info100Xe0f2fe,
              borderRadius: BorderRadius.circular(12),
            ),
            alignment: Alignment.center,
            child: Text(
              stepNum,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: WebPalette.info700X0284c7),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            stepName,
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: WebPalette.neutral900),
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 8),
          if (roles.isNotEmpty)
            Wrap(
              spacing: 4,
              runSpacing: 4,
              alignment: WrapAlignment.center,
              children: roles.map((r) => _buildRoleBadge(r)).toList(),
            )
          else
            const Text('-', style: TextStyle(fontSize: 11, color: WebPalette.neutral400)),
        ],
      ),
    );
  }

  Widget _buildRoleBadge(String role) {
    Color bg;
    Color text;
    Color border;

    switch (role.toUpperCase()) {
      case 'S':
        bg = WebPalette.primary200Xfef9c3;
        text = WebPalette.warning800X854d0e;
        border = WebPalette.primary300Xfef08a;
        break;
      case 'R':
        bg = WebPalette.info100Xdbeafe;
        text = WebPalette.info700X1e40af;
        border = WebPalette.info200Xbfdbfe;
        break;
      case 'E':
        bg = WebPalette.warning100Xffedd5;
        text = WebPalette.warning700X9a3412;
        border = WebPalette.warning200Xfed7aa;
        break;
      case 'C':
        bg = const Color(0xFFF3E8FF);
        text = const Color(0xFF6B21A8);
        border = const Color(0xFFE9D5FF);
        break;
      case 'A':
        bg = WebPalette.success50Xdcfce7;
        text = WebPalette.success700X166534;
        border = WebPalette.success100Xbbf7d0;
        break;
      case 'I':
        bg = WebPalette.neutral100;
        text = WebPalette.neutral600;
        border = WebPalette.neutral200;
        break;
      default:
        bg = WebPalette.neutral100;
        text = WebPalette.neutral600;
        border = WebPalette.neutral300;
    }

    return Container(
      constraints: const BoxConstraints(minWidth: 18),
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: border),
      ),
      child: Text(
        role,
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: text),
      ),
    );
  }
}
