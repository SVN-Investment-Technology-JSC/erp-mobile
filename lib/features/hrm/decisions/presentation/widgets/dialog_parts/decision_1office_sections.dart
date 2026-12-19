import 'package:flutter/material.dart';
import '../../../../data/models/hrm_models.dart';
import '../../../../../../core/utils/money_input_formatter.dart';
import '../../../../../../shared/widgets/search_pick_sheet.dart';
import '../../../domain/decision_1office_rules.dart';
import 'decision_dialog_helpers.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Hàng nút chọn một (hình thức, kiểu chấm dứt, cách thanh toán): gọn, bấm một chạm.
class DecisionChoicePills extends StatelessWidget {
  final Map<String, String> options;
  final String value;
  final ValueChanged<String>? onChanged;

  /// Mục không chọn được (vd. "Chỉ ghi nhận" khi tiền vào kỳ lương).
  final Set<String> disabled;

  const DecisionChoicePills({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
    this.disabled = const {},
  });

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final e in options.entries)
          _pill(e.key, e.value, selected: e.key == value, enabled: onChanged != null && !disabled.contains(e.key)),
      ],
    );
  }

  Widget _pill(String key, String label, {required bool selected, required bool enabled}) {
    return InkWell(
      key: Key('decisionPill-$key'),
      borderRadius: BorderRadius.circular(8),
      onTap: enabled && !selected ? () => onChanged!(key) : null,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? WebPalette.neutral100Xeff6ff : Colors.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: selected ? WebPalette.info500 : WebPalette.neutral300,
            width: selected ? 1.4 : 1,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: !enabled && !selected
                ? WebPalette.neutral300
                : (selected ? WebPalette.info600X1d4ed8 : WebPalette.neutral700),
          ),
        ),
      ),
    );
  }
}

/// Cách lưu (web "Cách lưu"): chỉ ghi nhận lịch sử hoặc chờ duyệt rồi áp dụng, kèm một dòng giải thích theo loại.
class DecisionSaveModeSelector extends StatelessWidget {
  final String type;
  final String mode;
  final ValueChanged<String>? onChanged;

  /// Khen thưởng / kỷ luật có tiền cộng (trừ) vào kỳ lương: bắt buộc áp dụng.
  final bool moneyToPayroll;
  final bool isMember;

  const DecisionSaveModeSelector({
    super.key,
    required this.type,
    required this.mode,
    required this.onChanged,
    required this.moneyToPayroll,
    required this.isMember,
  });

  String get _hint {
    final applying = mode == 'APPLY';
    if (type == 'TERMINATION') {
      return 'Quyết định chờ duyệt. Đến ngày nghỉ việc, hệ thống kết thúc chức danh trên sơ đồ tổ chức, kết thúc hợp '
          'đồng đang hiệu lực và chuyển nhân viên sang nghỉ việc.';
    }
    if (isMember && applying && moneyToPayroll) {
      return 'Quyết định chờ duyệt. Khi áp dụng, tiền ${type == 'REWARD' ? 'thưởng được cộng vào' : 'phạt được trừ vào'} '
          'kỳ lương chứa ngày hiệu lực.';
    }
    if (isMember) return applying ? 'Quyết định chờ duyệt rồi mới có hiệu lực.' : 'Chỉ ghi vào hồ sơ; không đụng tới lương.';
    return applying
        ? 'Quyết định chờ duyệt. Chức danh hiện tại giữ nguyên đến ngày hiệu lực; hợp đồng lao động không bị thay đổi.'
        : 'Chỉ ghi vào lịch sử công tác; không đổi chức danh, đơn vị hay lương hiện tại.';
  }

  @override
  Widget build(BuildContext context) {
    final recordLocked = decisionRequiresApply(type) || moneyToPayroll;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        buildDecisionFieldLabel('Cách lưu'),
        DecisionChoicePills(
          options: const {'RECORD': 'Chỉ ghi nhận', 'APPLY': 'Duyệt rồi áp dụng'},
          value: mode,
          onChanged: onChanged,
          disabled: recordLocked ? const {'RECORD'} : const {},
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: WebPalette.neutral50,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: WebPalette.neutral200),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(LucideIcons.info, size: 16, color: WebPalette.neutral500),
              const SizedBox(width: 8),
              Expanded(
                child: Text(_hint, style: const TextStyle(fontSize: 11, color: WebPalette.neutral500, height: 1.35)),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Người, hình thức và tiền của quyết định khen thưởng / kỷ luật (web: MultiPicker + PillGroup + bảng số tiền).
class DecisionMemberSection extends StatefulWidget {
  final String type;
  final List<HrmEmployeeItem> employees;
  final List<DecisionMemberDraft> members;
  final ValueChanged<List<DecisionMemberDraft>> onMembersChanged;
  final String decisionForm;
  final ValueChanged<String> onFormChanged;
  final TextEditingController commonAmountCtrl;
  final VoidCallback onCommonAmountChanged;
  final String payrollMode;
  final ValueChanged<String> onPayrollModeChanged;

  /// Người lập xem được lương: mới chọn được hình thức có tiền.
  final bool seesSalary;

  /// Đã bấm lưu mà chưa chọn người: viền đỏ ô chọn.
  final bool hasError;

  const DecisionMemberSection({
    super.key,
    required this.type,
    required this.employees,
    required this.members,
    required this.onMembersChanged,
    required this.decisionForm,
    required this.onFormChanged,
    required this.commonAmountCtrl,
    required this.onCommonAmountChanged,
    required this.payrollMode,
    required this.onPayrollModeChanged,
    required this.seesSalary,
    this.hasError = false,
  });

  @override
  State<DecisionMemberSection> createState() => _DecisionMemberSectionState();
}

class _DecisionMemberSectionState extends State<DecisionMemberSection> {
  final Map<String, TextEditingController> _amountCtrls = {};

  @override
  void dispose() {
    for (final c in _amountCtrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  TextEditingController _ctrlOf(DecisionMemberDraft m) =>
      _amountCtrls.putIfAbsent(m.employeeId, () => TextEditingController(text: m.amountText));

  String _label(String id) {
    for (final e in widget.employees) {
      if (e.id == id) return e.code.isNotEmpty ? '${e.fullName} · ${e.code}' : e.fullName;
    }
    return '----';
  }

  String? _sub(String id) {
    for (final e in widget.employees) {
      if (e.id == id) return [e.position, e.department].where((s) => s.trim().isNotEmpty).join(' · ');
    }
    return null;
  }

  Future<void> _pick() async {
    final amounts = {for (final m in widget.members) m.employeeId: m.amountText};
    await showSearchMultiPickSheet(
      context,
      title: widget.type == 'REWARD' ? 'Người được khen thưởng' : 'Người bị kỷ luật',
      searchHint: 'Tìm tên, mã, đơn vị...',
      items: [
        for (final e in widget.employees)
          SearchPickItem(
            value: e.id,
            label: e.code.isNotEmpty ? '${e.fullName} · ${e.code}' : e.fullName,
            subtitle: [e.position, e.department].where((s) => s.trim().isNotEmpty).join(' · '),
          ),
      ],
      selected: widget.members.map((m) => m.employeeId).toList(),
      onChanged: (ids) =>
          widget.onMembersChanged([for (final id in ids) DecisionMemberDraft(id, amounts[id] ?? '')]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final type = widget.type;
    final forms = Map.of(decisionFormLabelsOf(type))
      ..removeWhere((k, _) => !widget.seesSalary && decisionFormHasMoney(type, k));
    final money = decisionFormHasMoney(type, widget.decisionForm);
    final draft = Decision1OfficeDraft(
      type: type,
      members: widget.members,
      commonAmountText: widget.commonAmountCtrl.text,
      decisionForm: widget.decisionForm,
    );
    final noun = type == 'REWARD' ? 'thưởng' : 'phạt';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        buildDecisionFieldLabel(type == 'REWARD' ? 'Người được khen thưởng' : 'Người bị kỷ luật'),
        InkWell(
          key: const Key('decisionMembersPicker'),
          onTap: _pick,
          borderRadius: BorderRadius.circular(8),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: widget.hasError ? WebPalette.danger500 : WebPalette.neutral300),
            ),
            child: Row(
              children: [
                const Icon(LucideIcons.userPlus, size: 17, color: WebPalette.neutral500),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    widget.members.isEmpty ? 'Chọn một hoặc nhiều người' : 'Đã chọn ${widget.members.length} người',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: widget.members.isEmpty ? WebPalette.neutral400 : WebPalette.neutral900,
                      fontWeight: widget.members.isEmpty ? FontWeight.w400 : FontWeight.w600,
                    ),
                  ),
                ),
                const Icon(LucideIcons.search, size: 17, color: WebPalette.neutral500),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        buildDecisionFieldLabel('Hình thức'),
        DecisionChoicePills(options: forms, value: widget.decisionForm, onChanged: widget.onFormChanged),
        if (money) ...[
          const SizedBox(height: 12),
          buildDecisionFieldLabel('Mức $noun chung (đ)'),
          TextField(
            key: const Key('decisionCommonAmount'),
            controller: widget.commonAmountCtrl,
            keyboardType: TextInputType.number,
            inputFormatters: [MoneyInputFormatter()],
            onChanged: (_) => widget.onCommonAmountChanged(),
            style: const TextStyle(fontSize: 13),
            decoration: _inputDecoration('Ví dụ 1.000.000 — áp cho mọi người'),
          ),
          const SizedBox(height: 12),
          buildDecisionFieldLabel('Thanh toán'),
          DecisionChoicePills(
            options: {
              'PAYROLL': decisionPayrollModeLabel(type, 'PAYROLL'),
              'PAID': decisionPayrollModeLabel(type, 'PAID'),
            },
            value: widget.payrollMode,
            onChanged: widget.onPayrollModeChanged,
          ),
        ],
        if (widget.members.isNotEmpty) ...[
          const SizedBox(height: 12),
          Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: WebPalette.neutral200),
            ),
            child: Column(
              children: [
                for (var i = 0; i < widget.members.length; i++) ...[
                  if (i > 0) const Divider(height: 1, color: WebPalette.neutral100),
                  _memberRow(widget.members[i], i, money),
                ],
                if (money)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    decoration: const BoxDecoration(
                      color: WebPalette.neutral50,
                      border: Border(top: BorderSide(color: WebPalette.neutral200)),
                      borderRadius: BorderRadius.vertical(bottom: Radius.circular(8)),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Tổng (${widget.members.length} người)',
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                          ),
                        ),
                        Text(
                          formatDecisionMoney(decisionMembersTotal(draft)),
                          key: const Key('decisionMembersTotal'),
                          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: WebPalette.neutral900),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _memberRow(DecisionMemberDraft m, int index, bool money) {
    final sub = _sub(m.employeeId);
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 6, 2, 6),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _label(m.employeeId),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: WebPalette.neutral900),
                ),
                if (sub != null && sub.isNotEmpty)
                  Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 10.5, color: WebPalette.neutral500)),
              ],
            ),
          ),
          if (money) ...[
            const SizedBox(width: 8),
            SizedBox(
              width: 120,
              child: TextField(
                key: Key('decisionMemberAmount-${m.employeeId}'),
                controller: _ctrlOf(m),
                keyboardType: TextInputType.number,
                inputFormatters: [MoneyInputFormatter()],
                textAlign: TextAlign.right,
                style: const TextStyle(fontSize: 12.5),
                decoration: _inputDecoration(widget.commonAmountCtrl.text.trim().isEmpty ? 'Số tiền' : 'Theo mức chung'),
                onChanged: (v) => widget.onMembersChanged([
                  for (var i = 0; i < widget.members.length; i++)
                    i == index ? widget.members[i].withAmount(v) : widget.members[i],
                ]),
              ),
            ),
          ],
          IconButton(
            tooltip: 'Bỏ người này',
            visualDensity: VisualDensity.compact,
            icon: const Icon(LucideIcons.x, size: 18, color: WebPalette.neutral400),
            onPressed: () {
              _amountCtrls.remove(m.employeeId)?.dispose();
              widget.onMembersChanged([...widget.members]..removeAt(index));
            },
          ),
        ],
      ),
    );
  }

  InputDecoration _inputDecoration(String hint) => InputDecoration(
        isDense: true,
        hintText: hint,
        hintStyle: const TextStyle(fontSize: 11.5, color: WebPalette.neutral400),
        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: WebPalette.neutral300),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: WebPalette.neutral300),
        ),
      );
}
