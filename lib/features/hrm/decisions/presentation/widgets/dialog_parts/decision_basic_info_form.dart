import 'package:flutter/material.dart';
import 'decision_dialog_helpers.dart';
import '../../../../../../core/i18n/app_i18n.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

class DecisionBasicInfoForm extends StatelessWidget {
  final String decisionType;
  final ValueChanged<String> onDecisionTypeChanged;
  final DateTime effectiveDate;
  final ValueChanged<DateTime> onEffectiveDateChanged;
  final bool isPositionChanging;
  final String mode;
  final ValueChanged<String> onModeChanged;
  final TextEditingController reasonCtrl;
  final Map<String, String> typeLabels;

  /// Nhãn ô ngày (chấm dứt HĐLĐ: "Nghỉ việc từ ngày").
  final String? effectiveDateLabel;

  /// Đang sửa quyết định chuẩn 1Office: không đổi loại (như web).
  final bool typeLocked;

  /// Dòng giải thích "chỉ ghi vào lịch sử" của các loại cũ; loại mới có ô "Cách lưu" riêng.
  final bool showInfoBanner;

  const DecisionBasicInfoForm({
    super.key,
    required this.decisionType,
    required this.onDecisionTypeChanged,
    required this.effectiveDate,
    required this.onEffectiveDateChanged,
    required this.isPositionChanging,
    required this.mode,
    required this.onModeChanged,
    required this.reasonCtrl,
    required this.typeLabels,
    this.effectiveDateLabel,
    this.typeLocked = false,
    this.showInfoBanner = true,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Loại quyết định & Ngày hiệu lực
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Loại quyết định
            Expanded(
              flex: 3,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  buildDecisionFieldLabel('hrm_decisions.field_type'.tr()),
                  DropdownButtonFormField<String>(
                    initialValue: decisionType,
                    isExpanded: true,
                    menuMaxHeight: 280,
                    borderRadius: BorderRadius.circular(10),
                    decoration: InputDecoration(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: const BorderSide(color: WebPalette.neutral300),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: const BorderSide(color: WebPalette.neutral300),
                      ),
                    ),
                    items: typeLabels.entries.map((e) {
                      return DropdownMenuItem(
                        value: e.key,
                        child: Text(
                          e.value,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12.5),
                        ),
                      );
                    }).toList(),
                    onChanged: typeLocked
                        ? null
                        : (val) {
                            if (val != null) onDecisionTypeChanged(val);
                          },
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),

            // Ngày hiệu lực
            Expanded(
              flex: 3,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  buildDecisionFieldLabel(effectiveDateLabel ?? 'hrm_decisions.field_effective_date'.tr()),
                  InkWell(
                    onTap: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: effectiveDate,
                        firstDate: DateTime(2020),
                        lastDate: DateTime(2030),
                      );
                      if (picked != null) onEffectiveDateChanged(picked);
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: WebPalette.neutral300),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            '${effectiveDate.day.toString().padLeft(2, '0')}/${effectiveDate.month.toString().padLeft(2, '0')}/${effectiveDate.year}',
                            style: const TextStyle(fontSize: 12.5, color: WebPalette.neutral900),
                          ),
                          const Icon(LucideIcons.calendar, size: 16, color: WebPalette.neutral500),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),

        // Hình thức (Thay thế vs Kiêm nhiệm - 1:1 Web)
        if (isPositionChanging) ...[
          buildDecisionFieldLabel('hrm_decisions.field_mode'.tr()),
          Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: () => onModeChanged('REPLACE'),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 9),
                    decoration: BoxDecoration(
                      color: mode == 'REPLACE' ? WebPalette.primary100Xfef3c7 : Colors.white,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: mode == 'REPLACE' ? WebPalette.warning500 : WebPalette.neutral300,
                        width: mode == 'REPLACE' ? 1.5 : 1,
                      ),
                    ),
                    child: Center(
                      child: Text(
                        'hrm_decisions.mode_replace'.tr(),
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.bold,
                          color: mode == 'REPLACE' ? WebPalette.warning800X92400e : WebPalette.neutral600,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: InkWell(
                  onTap: () => onModeChanged('CONCURRENT'),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 9),
                    decoration: BoxDecoration(
                      color: mode == 'CONCURRENT' ? WebPalette.primary100Xfef3c7 : Colors.white,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: mode == 'CONCURRENT' ? WebPalette.warning500 : WebPalette.neutral300,
                        width: mode == 'CONCURRENT' ? 1.5 : 1,
                      ),
                    ),
                    child: Center(
                      child: Text(
                        'hrm_decisions.type_concurrent'.tr(),
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.bold,
                          color: mode == 'CONCURRENT' ? WebPalette.warning800X92400e : WebPalette.neutral600,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
        ],

        // Lý do / căn cứ
        buildDecisionFieldLabel('hrm_decisions.field_reason'.tr()),
        TextFormField(
          controller: reasonCtrl,
          maxLines: 2,
          decoration: InputDecoration(
            hintText: 'hrm_decisions.reason_hint'.tr(),
            hintStyle: const TextStyle(fontSize: 12, color: WebPalette.neutral400),
            contentPadding: const EdgeInsets.all(12),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: const BorderSide(color: WebPalette.neutral300),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: const BorderSide(color: WebPalette.neutral300),
            ),
          ),
          validator: (v) => (v == null || v.trim().isEmpty) ? 'hrm_decisions.reason_required'.tr() : null,
        ),
        const SizedBox(height: 14),

        // Info Banner (Matching Web 1:1)
        if (showInfoBanner) Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: WebPalette.neutral50,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: WebPalette.neutral200),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(LucideIcons.info, size: 16, color: WebPalette.neutral500),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'hrm_decisions.info_banner'.tr(),
                  style: TextStyle(fontSize: 11, color: WebPalette.neutral500, height: 1.35),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
