import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';
import 'package:flutter/material.dart';
import '../../../../../core/i18n/app_i18n.dart';
import '../../utils/finance_format.dart';
import '../common/finance_ui.dart';
import '../../../../../core/theme/text_scale.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Một lựa chọn trong [showFinanceSelectSheet] (web `SearchableSelect` option).
class FinanceSelectOption {
  final String value;
  final String label;
  final String? description;
  const FinanceSelectOption({required this.value, required this.label, this.description});
}

/// Kết quả chọn: `null` = đóng không chọn; `value == null` = đã bỏ chọn (clearable).
typedef FinanceSelectResult = ({String? value});

/// Bảng chọn có ô tìm kiếm (thay `SearchableSelect` của web).
Future<FinanceSelectResult?> showFinanceSelectSheet(
  BuildContext context, {
  required String title,
  required List<FinanceSelectOption> options,
  String? selected,
  String? clearLabel,
}) {
  return showAppModalBottomSheet<FinanceSelectResult>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
    builder: (_) => _FinanceSelectSheet(title: title, options: options, selected: selected, clearLabel: clearLabel),
  );
}

class _FinanceSelectSheet extends StatefulWidget {
  final String title;
  final List<FinanceSelectOption> options;
  final String? selected;
  final String? clearLabel;
  const _FinanceSelectSheet({required this.title, required this.options, this.selected, this.clearLabel});

  @override
  State<_FinanceSelectSheet> createState() => _FinanceSelectSheetState();
}

class _FinanceSelectSheetState extends State<_FinanceSelectSheet> {
  final TextEditingController _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final q = financeFold(_query);
    final items = q.isEmpty
        ? widget.options
        : widget.options
            .where((o) => financeFold('${o.label} ${o.description ?? ''}').contains(q))
            .toList();
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.7,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 8, 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(widget.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: FinanceColors.text)),
                  ),
                  IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(LucideIcons.x)),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(
                controller: _search,
                onChanged: (v) => setState(() => _query = v),
                decoration: InputDecoration(
                  isDense: true,
                  prefixIcon: const Icon(LucideIcons.search, size: 20),
                  hintText: 'common.search'.tr(),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                ),
              ),
            ),
            const SizedBox(height: 6),
            if (widget.clearLabel != null && widget.selected != null && widget.selected!.isNotEmpty)
              ListTile(
                dense: true,
                leading: const Icon(LucideIcons.x, size: 20, color: FinanceColors.muted),
                title: Text(widget.clearLabel!, style: const TextStyle(color: FinanceColors.muted)),
                onTap: () => Navigator.pop(context, (value: null)),
              ),
            Expanded(
              child: items.isEmpty
                  ? FinanceStateView(emptyText: 'common.no_data'.tr())
                  : ListView.builder(
                      itemCount: items.length,
                      itemBuilder: (context, i) {
                        final o = items[i];
                        final sel = o.value == widget.selected;
                        return ListTile(
                          dense: true,
                          title: Text(o.label,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  fontWeight: sel ? FontWeight.w700 : FontWeight.w500,
                                  color: sel ? FinanceColors.primary : FinanceColors.text)),
                          subtitle: o.description == null || o.description!.isEmpty
                              ? null
                              : Text(o.description!, maxLines: 1, overflow: TextOverflow.ellipsis),
                          trailing: sel ? const Icon(LucideIcons.check, color: FinanceColors.primary) : null,
                          onTap: () => Navigator.pop(context, (value: o.value)),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Bảng chọn NHIỀU mục (báo cáo thu chi chọn theo danh sách tài khoản). Trả `null` khi đóng không áp dụng; danh sách rỗng = mọi mục.
/// Chọn đủ mọi mục cũng trả rỗng (gọn, mục mới thêm sau này cũng được tính).
Future<List<String>?> showFinanceMultiSelectSheet(
  BuildContext context, {
  required String title,
  required List<FinanceSelectOption> options,
  required List<String> selected,
  required String allLabel,
}) {
  return showAppModalBottomSheet<List<String>>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
    builder: (_) => FinanceMultiSelectSheet(title: title, options: options, selected: selected, allLabel: allLabel),
  );
}

class FinanceMultiSelectSheet extends StatefulWidget {
  final String title;
  final List<FinanceSelectOption> options;
  final List<String> selected;
  final String allLabel;
  const FinanceMultiSelectSheet({super.key, required this.title, required this.options, required this.selected, required this.allLabel});

  @override
  State<FinanceMultiSelectSheet> createState() => _FinanceMultiSelectSheetState();
}

class _FinanceMultiSelectSheetState extends State<FinanceMultiSelectSheet> {
  final TextEditingController _search = TextEditingController();
  String _query = '';
  late final Set<String> _chosen = {...widget.selected};

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<String> _result() {
    final ordered = [for (final o in widget.options) if (_chosen.contains(o.value)) o.value];
    return ordered.length == widget.options.length ? const [] : ordered;
  }

  @override
  Widget build(BuildContext context) {
    final q = financeFold(_query);
    final items = q.isEmpty ? widget.options : widget.options.where((o) => financeFold(o.label).contains(q)).toList();
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.7,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 8, 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(widget.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: FinanceColors.text)),
                  ),
                  IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close_rounded)),
                ],
              ),
            ),
            if (widget.options.length > 6)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: TextField(
                  controller: _search,
                  onChanged: (v) => setState(() => _query = v),
                  decoration: InputDecoration(
                    isDense: true,
                    prefixIcon: const Icon(Icons.search_rounded, size: 20),
                    hintText: 'common.search'.tr(),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                ),
              ),
            CheckboxListTile(
              dense: true,
              controlAffinity: ListTileControlAffinity.leading,
              value: _chosen.isEmpty,
              title: Text(widget.allLabel, style: const TextStyle(fontWeight: FontWeight.w600)),
              onChanged: (_) => setState(_chosen.clear),
            ),
            const Divider(height: 1),
            Expanded(
              child: items.isEmpty
                  ? FinanceStateView(emptyText: 'common.no_data'.tr())
                  : ListView.builder(
                      itemCount: items.length,
                      itemBuilder: (context, i) {
                        final o = items[i];
                        return CheckboxListTile(
                          dense: true,
                          controlAffinity: ListTileControlAffinity.leading,
                          value: _chosen.contains(o.value),
                          title: Text(o.label, maxLines: 2, overflow: TextOverflow.ellipsis),
                          onChanged: (on) => setState(() => on == true ? _chosen.add(o.value) : _chosen.remove(o.value)),
                        );
                      },
                    ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () => Navigator.pop(context, _result()),
                    child: Text('common.apply'.tr()),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Ô bấm mở bảng chọn / chọn ngày: nhãn hiện giá trị hoặc chữ mờ khi trống.
class FinancePickerField extends StatelessWidget {
  final String? value;
  final String placeholder;
  final IconData icon;
  final VoidCallback? onTap;
  final VoidCallback? onClear;

  const FinancePickerField({
    super.key,
    required this.value,
    required this.placeholder,
    required this.onTap,
    this.icon = LucideIcons.chevronDown,
    this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    final empty = value == null || value!.isEmpty;
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Container(
        height: scaledExtent(context, 40),
        padding: const EdgeInsets.only(left: 10, right: 4),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: FinanceColors.border),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(empty ? placeholder : value!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13, color: empty ? FinanceColors.faint : FinanceColors.text)),
            ),
            if (!empty && onClear != null)
              InkWell(
                onTap: onClear,
                child: const Padding(
                  padding: EdgeInsets.all(4),
                  child: Icon(LucideIcons.x, size: 18, color: FinanceColors.muted),
                ),
              )
            else
              Padding(
                padding: const EdgeInsets.all(4),
                child: Icon(icon, size: 18, color: FinanceColors.muted),
              ),
          ],
        ),
      ),
    );
  }
}

/// Mở `showDatePicker` với ngày `YYYY-MM-DD`; trả ngày đã chọn dạng `YYYY-MM-DD` (null khi bỏ).
Future<String?> pickFinanceApiDate(BuildContext context, String? current) async {
  final initial = parseFinanceDate(current) ?? DateTime.now();
  final picked = await showDatePicker(
    context: context,
    initialDate: initial,
    firstDate: DateTime(2000),
    lastDate: DateTime(2100),
  );
  return picked == null ? null : financeApiDate(picked);
}
