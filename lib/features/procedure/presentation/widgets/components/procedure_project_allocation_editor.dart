import 'package:flutter/material.dart';
import 'package:power_quality_analysis/shared/widgets/ep_surface.dart';

import '../../../../../core/utils/money_input_formatter.dart';
import '../../../../workspace/presentation/widgets/searchable_dropdown_field.dart';
import '../../../data/models/procedure_models.dart';
import '../../../utils/procedure_search_fields.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Một dòng đang soạn của bảng phân bổ theo dự án (form tạo đơn, mẫu "Tách phiếu theo dự án").
class ProcedureAllocationDraft {
  ProcedureRelatedProject? project;
  final TextEditingController amount;
  final TextEditingController content;
  final TextEditingController counterpartyName;
  final TextEditingController counterpartyAccountNo;
  final TextEditingController counterpartyBank;

  ProcedureAllocationDraft({this.project, String amountText = ''})
      : amount = TextEditingController(text: amountText),
        content = TextEditingController(),
        counterpartyName = TextEditingController(),
        counterpartyAccountNo = TextEditingController(),
        counterpartyBank = TextEditingController();

  double get amountValue => parseMoney(amount.text);

  void dispose() {
    amount.dispose();
    content.dispose();
    counterpartyName.dispose();
    counterpartyAccountNo.dispose();
    counterpartyBank.dispose();
  }
}

/// Lỗi của bảng phân bổ theo đúng luật server (web `projectAllocationIssues`): ít nhất một dòng, có dự án, không trùng dự án,
/// số tiền dương, không quá số dự án cho phép.
List<String> procedureAllocationIssues(List<ProcedureAllocationDraft> rows, {int? maxProjects}) {
  final issues = <String>[];
  if (rows.isEmpty) return ['Thêm ít nhất một dự án vào bảng phân bổ.'];
  if (maxProjects != null && rows.length > maxProjects) {
    issues.add('Quy trình này cho tối đa $maxProjects dự án trong một hồ sơ (đang có ${rows.length}).');
  }
  final seen = <String, int>{};
  for (var index = 0; index < rows.length; index++) {
    final row = rows[index];
    final project = row.project;
    if (project == null) {
      issues.add('Dòng ${index + 1}: chọn dự án.');
    } else if (seen.containsKey(project.id)) {
      issues.add('Dòng ${index + 1}: dự án ${project.code} đã có ở dòng ${seen[project.id]! + 1}.');
    } else {
      seen[project.id] = index;
    }
    if (!(row.amountValue > 0)) issues.add('Dòng ${index + 1}: số tiền phải lớn hơn 0.');
  }
  return issues;
}

/// Dòng gửi lên server. "Áp dụng cho toàn bộ phiếu" bật thì không gửi giá trị riêng (mọi phiếu dùng người nhận/nội dung chung).
List<Map<String, dynamic>> procedureAllocationPayload(List<ProcedureAllocationDraft> rows, {required bool applyToAll}) {
  return [
    for (final row in rows)
      if (row.project != null)
        {
          'projectId': row.project!.id,
          'projectCode': row.project!.code,
          'projectName': row.project!.name,
          'amount': row.amountValue.round(),
          if (!applyToAll && row.content.text.trim().isNotEmpty) 'content': row.content.text.trim(),
          if (!applyToAll && row.counterpartyName.text.trim().isNotEmpty) 'counterpartyName': row.counterpartyName.text.trim(),
          if (!applyToAll && row.counterpartyAccountNo.text.trim().isNotEmpty) 'counterpartyAccountNo': row.counterpartyAccountNo.text.trim(),
          if (!applyToAll && row.counterpartyBank.text.trim().isNotEmpty) 'counterpartyBank': row.counterpartyBank.text.trim(),
        },
  ];
}

/// Bảng phân bổ theo dự án trên form tạo đơn (mobile): mỗi dự án một thẻ (dự án, số tiền định dạng khi gõ), thêm/xoá dòng,
/// tổng tự cộng. "Áp dụng cho toàn bộ phiếu" mặc định bật; bỏ tick thì mỗi dòng có thêm người nhận, số tài khoản, ngân hàng,
/// nội dung riêng. Không giới hạn số dòng (danh sách nằm trong form cuộn).
class ProcedureProjectAllocationEditor extends StatefulWidget {
  final List<ProcedureAllocationDraft> rows;
  final List<ProcedureRelatedProject> projects;
  final bool applyToAll;
  final ValueChanged<bool> onApplyToAllChanged;
  final VoidCallback onChanged;
  final int? maxProjects;
  final bool showIssues;

  const ProcedureProjectAllocationEditor({
    super.key,
    required this.rows,
    required this.projects,
    required this.applyToAll,
    required this.onApplyToAllChanged,
    required this.onChanged,
    this.maxProjects,
    this.showIssues = false,
  });

  @override
  State<ProcedureProjectAllocationEditor> createState() => _ProcedureProjectAllocationEditorState();
}

class _ProcedureProjectAllocationEditorState extends State<ProcedureProjectAllocationEditor> {
  static const _border = WebPalette.neutral300;
  static const _muted = WebPalette.neutral500;

  void _changed() {
    setState(() {});
    widget.onChanged();
  }

  InputDecoration _decoration(String hint) => InputDecoration(
        hintText: hint,
        isDense: true,
        hintStyle: const TextStyle(fontSize: 13, color: WebPalette.neutral400),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: _border)),
        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      );

  @override
  Widget build(BuildContext context) {
    final rows = widget.rows;
    final total = rows.fold<double>(0, (sum, row) => sum + row.amountValue);
    final issues = widget.showIssues ? procedureAllocationIssues(rows, maxProjects: widget.maxProjects) : const <String>[];
    return EpSurface(
      padding: const EdgeInsets.all(10),
      color: WebPalette.neutral50,
      borderRadius: BorderRadius.circular(10),
      side: const BorderSide(color: WebPalette.neutral200),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 2,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Text('Phân bổ theo dự án', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: WebPalette.neutral900)),
              Text(
                '${rows.where((row) => row.project != null).length} dự án${widget.maxProjects != null ? ' / tối đa ${widget.maxProjects}' : ''}',
                style: const TextStyle(fontSize: 12, color: _muted),
              ),
            ],
          ),
          CheckboxListTile(
            value: widget.applyToAll,
            dense: true,
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            title: const Row(
              children: [
                Flexible(child: Text('Áp dụng cho toàn bộ phiếu', style: TextStyle(fontSize: 12.5, color: WebPalette.neutral700))),
                SizedBox(width: 4),
                Tooltip(
                  message: 'Người nhận, số tài khoản, ngân hàng, nội dung dùng chung cho mọi phiếu. Bỏ tick để nhập riêng từng dự án.',
                  triggerMode: TooltipTriggerMode.tap,
                  child: Icon(LucideIcons.circleHelp, size: 16, color: _muted),
                ),
              ],
            ),
            onChanged: (value) => widget.onApplyToAllChanged(value ?? true),
          ),
          for (var index = 0; index < rows.length; index++) _rowCard(index),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              OutlinedButton.icon(
                key: const ValueKey('allocation-add'),
                onPressed: () {
                  rows.add(ProcedureAllocationDraft());
                  _changed();
                },
                icon: const Icon(LucideIcons.plus, size: 16),
                label: const Text('Thêm dự án'),
              ),
              Text('Tổng: ${formatMoney(total)} đ', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
            ],
          ),
          for (final issue in issues)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(issue, style: const TextStyle(fontSize: 12, color: WebPalette.danger500, fontWeight: FontWeight.w600)),
            ),
        ],
      ),
    );
  }

  Widget _rowCard(int index) {
    final row = widget.rows[index];
    final taken = {for (var i = 0; i < widget.rows.length; i++) if (i != index && widget.rows[i].project != null) widget.rows[i].project!.id};
    final options = widget.projects.where((project) => !taken.contains(project.id)).toList();
    return Container(
      key: ValueKey('allocation-row-$index'),
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: WebPalette.neutral200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text('${index + 1}.', style: const TextStyle(fontSize: 12, color: _muted)),
              const SizedBox(width: 6),
              if (index == 0)
                Flexible(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                    decoration: BoxDecoration(color: WebPalette.neutral100Xeff6ff, borderRadius: BorderRadius.circular(999)),
                    child: const Text('Dự án chính', style: TextStyle(fontSize: 11, color: WebPalette.info600X1d4ed8, fontWeight: FontWeight.w600)),
                  ),
                ),
              const Spacer(),
              IconButton(
                tooltip: 'Xoá dòng ${index + 1}',
                visualDensity: VisualDensity.compact,
                icon: const Icon(LucideIcons.trash2, size: 18, color: WebPalette.danger500),
                onPressed: widget.rows.length <= 1
                    ? null
                    : () {
                        widget.rows.removeAt(index).dispose();
                        _changed();
                      },
              ),
            ],
          ),
          SearchableDropdownField<ProcedureRelatedProject>(
            value: row.project,
            items: options,
            hintText: 'Chọn dự án',
            itemLabel: (project) => project.displayName,
            searchFields: procedureProjectSearchFields,
            onChanged: (project) {
              row.project = project;
              _changed();
            },
          ),
          const SizedBox(height: 6),
          TextField(
            key: ValueKey('allocation-amount-$index'),
            controller: row.amount,
            keyboardType: TextInputType.number,
            textAlign: TextAlign.right,
            inputFormatters: [MoneyInputFormatter()],
            textInputAction: TextInputAction.next,
            decoration: _decoration('Số tiền'),
            onChanged: (_) => _changed(),
            onSubmitted: (_) {
              // Nhập liên tiếp: xong dòng cuối thì thêm dòng mới.
              if (index == widget.rows.length - 1) {
                widget.rows.add(ProcedureAllocationDraft());
                _changed();
              }
            },
          ),
          if (!widget.applyToAll) ...[
            const SizedBox(height: 6),
            TextField(controller: row.counterpartyName, decoration: _decoration('Người nhận')),
            const SizedBox(height: 6),
            TextField(controller: row.counterpartyAccountNo, decoration: _decoration('Số tài khoản')),
            const SizedBox(height: 6),
            TextField(controller: row.counterpartyBank, decoration: _decoration('Ngân hàng')),
            const SizedBox(height: 6),
            TextField(controller: row.content, decoration: _decoration('Nội dung')),
          ],
        ],
      ),
    );
  }
}

/// Khối chỉ đọc trên chi tiết hồ sơ nhiều dự án: mỗi dự án một dòng (dự án, số tiền, phiếu bên Tài chính).
class ProcedureProjectAllocationList extends StatelessWidget {
  final List<ProcedureProjectAllocation> allocations;
  final List<ProcedureStepFinanceVoucherItem> vouchers;

  const ProcedureProjectAllocationList({super.key, required this.allocations, this.vouchers = const []});

  static const _states = {'requested': 'Chờ tạo phiếu', 'linked': 'Chờ ghi sổ', 'posted': 'Đã ghi sổ', 'cancelled': 'Đã huỷ'};

  @override
  Widget build(BuildContext context) {
    if (allocations.isEmpty) return const SizedBox.shrink();
    final total = allocations.fold<double>(0, (sum, row) => sum + (row.amount ?? 0));
    final byKey = {for (final item in vouchers) item.allocationKey: item};
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: WebPalette.neutral50,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: WebPalette.neutral200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Phân bổ theo dự án · ${formatMoney(total)} đ',
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: WebPalette.neutral900),
          ),
          const SizedBox(height: 6),
          for (var index = 0; index < allocations.length; index++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(width: 22, child: Text('${index + 1}.', style: const TextStyle(fontSize: 12, color: WebPalette.neutral500))),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${allocations[index].projectCode}${allocations[index].projectName != null ? ' · ${allocations[index].projectName}' : ''}',
                          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                        ),
                        if (byKey[allocations[index].key] != null)
                          Text(
                            [byKey[allocations[index].key]!.code, _states[byKey[allocations[index].key]!.state]].whereType<String>().join(' · '),
                            style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral500),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    allocations[index].amount == null ? '—' : '${formatMoney(allocations[index].amount!)} đ',
                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
