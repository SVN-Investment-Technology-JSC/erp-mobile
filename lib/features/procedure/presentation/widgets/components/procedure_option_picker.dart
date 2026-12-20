import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';
import 'package:flutter/material.dart';
import '../../../../../core/i18n/app_i18n.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Một lựa chọn trong hộp chọn có tìm kiếm.
class ProcedureOption<T> {
  final T value;
  final String label;
  final String? subtitle;
  final String? badge;

  const ProcedureOption({required this.value, required this.label, this.subtitle, this.badge});
}

/// Hộp chọn một mục có ô tìm kiếm (bỏ dấu tiếng Việt khi tìm), mở từ đáy màn hình.
/// Trả về `null` khi đóng không chọn; với [clearLabel] có thêm dòng "bỏ chọn" trả về [clearValue].
Future<ProcedureOptionResult<T>?> showProcedureOptionPicker<T>(
  BuildContext context, {
  required String title,
  required List<ProcedureOption<T>> options,
  T? selected,
  String? clearLabel,
  String? emptyText,
}) {
  return showAppModalBottomSheet<ProcedureOptionResult<T>>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
    builder: (ctx) => _OptionPickerBody<T>(
      title: title,
      options: options,
      selected: selected,
      clearLabel: clearLabel,
      emptyText: emptyText,
    ),
  );
}

/// Bọc giá trị chọn để phân biệt "đóng" (null) với "bỏ chọn" ([value] null).
class ProcedureOptionResult<T> {
  final T? value;

  const ProcedureOptionResult(this.value);
}

String foldVietnamese(String input) {
  const from = 'àáạảãâầấậẩẫăằắặẳẵèéẹẻẽêềếệểễìíịỉĩòóọỏõôồốộổỗơờớợởỡùúụủũưừứựửữỳýỵỷỹđ';
  const to = 'aaaaaaaaaaaaaaaaaeeeeeeeeeeeiiiiiooooooooooooooooouuuuuuuuuuuyyyyyd';
  final lower = input.toLowerCase();
  final buffer = StringBuffer();
  for (final rune in lower.runes) {
    final char = String.fromCharCode(rune);
    final at = from.indexOf(char);
    buffer.write(at >= 0 ? to[at] : char);
  }
  return buffer.toString();
}

class _OptionPickerBody<T> extends StatefulWidget {
  final String title;
  final List<ProcedureOption<T>> options;
  final T? selected;
  final String? clearLabel;
  final String? emptyText;

  const _OptionPickerBody({
    required this.title,
    required this.options,
    this.selected,
    this.clearLabel,
    this.emptyText,
  });

  @override
  State<_OptionPickerBody<T>> createState() => _OptionPickerBodyState<T>();
}

class _OptionPickerBodyState<T> extends State<_OptionPickerBody<T>> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final q = foldVietnamese(_query.trim());
    final shown = q.isEmpty
        ? widget.options
        : widget.options
            .where((o) => foldVietnamese('${o.label} ${o.subtitle ?? ''}').contains(q))
            .toList();
    final height = MediaQuery.of(context).size.height * 0.75;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SizedBox(
        height: height,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 8, 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(widget.title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: WebPalette.neutral900)),
                  ),
                  IconButton(icon: const Icon(LucideIcons.x), onPressed: () => Navigator.pop(context)),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(
                autofocus: false,
                onChanged: (v) => setState(() => _query = v),
                decoration: InputDecoration(
                  hintText: 'procedure.picker.search'.tr(),
                  prefixIcon: const Icon(LucideIcons.search, size: 18),
                  isDense: true,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Expanded(
              child: ListView(
                children: [
                  if (widget.clearLabel != null)
                    ListTile(
                      dense: true,
                      leading: const Icon(LucideIcons.x, size: 18, color: WebPalette.neutral500),
                      title: Text(widget.clearLabel!, style: const TextStyle(fontSize: 13, color: WebPalette.neutral500)),
                      onTap: () => Navigator.pop(context, ProcedureOptionResult<T>(null)),
                    ),
                  if (shown.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(24),
                      child: Center(
                        child: Text(
                          widget.emptyText ?? 'procedure.picker.empty'.tr(),
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 12.5, color: WebPalette.neutral400),
                        ),
                      ),
                    ),
                  for (final option in shown)
                    ListTile(
                      dense: true,
                      selected: option.value == widget.selected,
                      selectedTileColor: WebPalette.neutral100Xeff6ff,
                      title: Text(option.label, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
                      subtitle: (option.subtitle ?? '').isEmpty
                          ? null
                          : Text(option.subtitle!, style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral500)),
                      trailing: option.badge == null
                          ? null
                          : Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(color: WebPalette.info100Xdbeafe, borderRadius: BorderRadius.circular(6)),
                              child: Text(option.badge!, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: WebPalette.info600X1d4ed8)),
                            ),
                      onTap: () => Navigator.pop(context, ProcedureOptionResult<T>(option.value)),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
