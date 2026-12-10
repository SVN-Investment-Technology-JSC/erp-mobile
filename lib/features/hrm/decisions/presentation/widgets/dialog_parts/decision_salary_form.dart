import 'package:flutter/material.dart';
import 'decision_dialog_helpers.dart';
import '../../../../../../core/i18n/app_i18n.dart';
import '../../../../../../core/utils/money_input_formatter.dart';

/// Khung điều chỉnh lương trong quyết định nhân sự: mức hiện tại, tăng (%) / tăng thêm (đ) liên động với lương mới.
/// Lương hoàn toàn theo số nhập, không còn ngạch bậc.
class DecisionSalaryForm extends StatelessWidget {
  final bool salaryChanged;
  final ValueChanged<bool> onSalaryChangedToggle;

  /// Mức lương đang áp dụng (null hoặc 0: ẩn các ô tăng).
  final double? currentSalary;
  final TextEditingController pctCtrl;
  final TextEditingController deltaCtrl;
  final VoidCallback onPctChanged;
  final VoidCallback onDeltaChanged;
  final String salaryType;
  final ValueChanged<String> onSalaryTypeChanged;
  final TextEditingController baseSalaryCtrl;
  final VoidCallback onBaseSalaryChanged;

  const DecisionSalaryForm({
    super.key,
    required this.salaryChanged,
    required this.onSalaryChangedToggle,
    required this.currentSalary,
    required this.pctCtrl,
    required this.deltaCtrl,
    required this.onPctChanged,
    required this.onDeltaChanged,
    required this.salaryType,
    required this.onSalaryTypeChanged,
    required this.baseSalaryCtrl,
    required this.onBaseSalaryChanged,
  });

  InputDecoration _decoration(String hint) => InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
        ),
      );

  static const _valueStyle = TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Color(0xFF0F172A));

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            onTap: () => onSalaryChangedToggle(!salaryChanged),
            child: Row(
              children: [
                SizedBox(
                  width: 20,
                  height: 20,
                  child: Checkbox(
                    value: salaryChanged,
                    activeColor: const Color(0xFF2563EB),
                    onChanged: (v) => onSalaryChangedToggle(v ?? false),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  'hrm_decisions.salary_change'.tr(),
                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: Color(0xFF1E293B)),
                ),
              ],
            ),
          ),
          if (salaryChanged) ...[
            const SizedBox(height: 12),
            if (currentSalary != null) ...[
              Row(
                children: [
                  Text(
                    '${'hrm_decisions.salary_current'.tr()}: ',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                  ),
                  Expanded(
                    child: Text(
                      formatDecisionMoney(currentSalary),
                      key: const Key('decision_salary_current'),
                      overflow: TextOverflow.ellipsis,
                      style: _valueStyle,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        buildDecisionFieldLabel('hrm_decisions.salary_raise_pct'.tr()),
                        TextFormField(
                          key: const Key('decision_salary_pct'),
                          controller: pctCtrl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                          inputFormatters: [MoneyInputFormatter(allowNegative: true, decimalDigits: 2)],
                          onChanged: (_) => onPctChanged(),
                          style: _valueStyle,
                          decoration: _decoration('hrm_decisions.salary_raise_pct_hint'.tr()),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        buildDecisionFieldLabel('hrm_decisions.salary_raise_delta'.tr()),
                        TextFormField(
                          key: const Key('decision_salary_delta'),
                          controller: deltaCtrl,
                          keyboardType: const TextInputType.numberWithOptions(signed: true),
                          inputFormatters: [MoneyInputFormatter(allowNegative: true)],
                          onChanged: (_) => onDeltaChanged(),
                          style: _valueStyle,
                          decoration: _decoration('hrm_decisions.salary_raise_delta_hint'.tr()),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
            ],
            // Row 2: Loại lương & Lương cơ bản (đ)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Loại lương
                Expanded(
                  flex: 2,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      buildDecisionFieldLabel('hrm_decisions.salary_type'.tr()),
                      DropdownButtonFormField<String>(
                        initialValue: salaryType,
                        menuMaxHeight: 200,
                        borderRadius: BorderRadius.circular(8),
                        decoration: InputDecoration(
                          contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                            borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                            borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                          ),
                        ),
                        items: const [
                          DropdownMenuItem(
                            value: 'GROSS',
                            child: Text('Gross', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                          ),
                          DropdownMenuItem(
                            value: 'NET',
                            child: Text('Net', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                          ),
                        ],
                        onChanged: (v) {
                          if (v != null) onSalaryTypeChanged(v);
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                // Lương cơ bản (đ)
                Expanded(
                  flex: 3,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      buildDecisionFieldLabel('hrm_decisions.base_salary_vnd'.tr()),
                      TextFormField(
                        controller: baseSalaryCtrl,
                        keyboardType: TextInputType.number,
                        inputFormatters: [MoneyInputFormatter()],
                        onChanged: (_) => onBaseSalaryChanged(),
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF0F172A),
                        ),
                        decoration: InputDecoration(
                          hintText: 'hrm_decisions.base_salary_hint'.tr(),
                          hintStyle: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                            borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                            borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
