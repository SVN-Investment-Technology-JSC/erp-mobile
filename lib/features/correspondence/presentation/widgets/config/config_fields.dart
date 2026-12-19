import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';
import 'package:flutter/material.dart';
import '../../../../../core/i18n/app_i18n.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Một lựa chọn của ô chọn trong màn Cấu hình.
class ConfigOption {
  final String value;
  final String label;
  final String? description;

  const ConfigOption(this.value, this.label, [this.description]);
}

String _fold(String input) {
  const from = 'àáạảãâầấậẩẫăằắặẳẵèéẹẻẽêềếệểễìíịỉĩòóọỏõôồốộổỗơờớợởỡùúụủũưừứựửữỳýỵỷỹđ';
  const to = 'aaaaaaaaaaaaaaaaaeeeeeeeeeeeiiiiiooooooooooooooooouuuuuuuuuuuyyyyyd';
  final buffer = StringBuffer();
  for (final rune in input.toLowerCase().runes) {
    final ch = String.fromCharCode(rune);
    final at = from.indexOf(ch);
    buffer.write(at >= 0 ? to[at] : ch);
  }
  return buffer.toString();
}

/// Hộp chọn nhiều mục có ô tìm kiếm (bỏ dấu), trả danh sách giá trị đã chọn hoặc null khi đóng không lưu.
Future<List<String>?> showConfigMultiPicker(
  BuildContext context, {
  required String title,
  required List<ConfigOption> options,
  required List<String> selected,
}) {
  return showAppModalBottomSheet<List<String>>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
    builder: (_) => _MultiPickerBody(title: title, options: options, selected: selected),
  );
}

class _MultiPickerBody extends StatefulWidget {
  final String title;
  final List<ConfigOption> options;
  final List<String> selected;

  const _MultiPickerBody({required this.title, required this.options, required this.selected});

  @override
  State<_MultiPickerBody> createState() => _MultiPickerBodyState();
}

class _MultiPickerBodyState extends State<_MultiPickerBody> {
  late final List<String> _picked = [...widget.selected];
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final q = _fold(_query.trim());
    final shown = q.isEmpty ? widget.options : widget.options.where((o) => _fold('${o.label} ${o.description ?? ''}').contains(q)).toList();
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.75,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 8, 6),
              child: Row(
                children: [
                  Expanded(child: Text(widget.title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800))),
                  TextButton(onPressed: () => Navigator.pop(context, _picked), child: Text('correspondence.config.done'.tr(), style: const TextStyle(fontWeight: FontWeight.w700))),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(
                onChanged: (v) => setState(() => _query = v),
                decoration: InputDecoration(
                  hintText: 'correspondence.config.search'.tr(),
                  prefixIcon: const Icon(LucideIcons.search, size: 18),
                  isDense: true,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ),
            Expanded(
              child: shown.isEmpty
                  ? Center(child: Text('correspondence.config.no_options'.tr(), style: const TextStyle(color: WebPalette.neutral400)))
                  : ListView(
                      children: [
                        for (final o in shown)
                          CheckboxListTile(
                            dense: true,
                            controlAffinity: ListTileControlAffinity.leading,
                            value: _picked.contains(o.value),
                            title: Text(o.label, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
                            subtitle: (o.description ?? '').isEmpty ? null : Text(o.description!, style: const TextStyle(fontSize: 11.5)),
                            onChanged: (on) => setState(() {
                              if (on == true) {
                                if (!_picked.contains(o.value)) _picked.add(o.value);
                              } else {
                                _picked.remove(o.value);
                              }
                            }),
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

/// Hộp chọn một mục (có thể bỏ chọn khi [clearLabel] có giá trị); trả `ConfigPick` hoặc null khi đóng.
class ConfigPick {
  final String? value;

  const ConfigPick(this.value);
}

Future<ConfigPick?> showConfigSinglePicker(
  BuildContext context, {
  required String title,
  required List<ConfigOption> options,
  String? selected,
  String? clearLabel,
}) {
  return showAppModalBottomSheet<ConfigPick>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
    builder: (_) => _SinglePickerBody(title: title, options: options, selected: selected, clearLabel: clearLabel),
  );
}

class _SinglePickerBody extends StatefulWidget {
  final String title;
  final List<ConfigOption> options;
  final String? selected;
  final String? clearLabel;

  const _SinglePickerBody({required this.title, required this.options, this.selected, this.clearLabel});

  @override
  State<_SinglePickerBody> createState() => _SinglePickerBodyState();
}

class _SinglePickerBodyState extends State<_SinglePickerBody> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final q = _fold(_query.trim());
    final shown = q.isEmpty ? widget.options : widget.options.where((o) => _fold('${o.label} ${o.description ?? ''}').contains(q)).toList();
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.7,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 8, 6),
              child: Row(
                children: [
                  Expanded(child: Text(widget.title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800))),
                  IconButton(icon: const Icon(LucideIcons.x), onPressed: () => Navigator.pop(context)),
                ],
              ),
            ),
            if (widget.options.length > 8)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: TextField(
                  onChanged: (v) => setState(() => _query = v),
                  decoration: InputDecoration(
                    hintText: 'correspondence.config.search'.tr(),
                    prefixIcon: const Icon(LucideIcons.search, size: 18),
                    isDense: true,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ),
            Expanded(
              child: ListView(
                children: [
                  if (widget.clearLabel != null)
                    ListTile(
                      dense: true,
                      leading: const Icon(LucideIcons.x, size: 18),
                      title: Text(widget.clearLabel!, style: const TextStyle(fontSize: 13, color: WebPalette.neutral500)),
                      onTap: () => Navigator.pop(context, const ConfigPick(null)),
                    ),
                  for (final o in shown)
                    ListTile(
                      dense: true,
                      selected: o.value == widget.selected,
                      selectedTileColor: WebPalette.neutral100Xeff6ff,
                      title: Text(o.label, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
                      subtitle: (o.description ?? '').isEmpty ? null : Text(o.description!, style: const TextStyle(fontSize: 11.5)),
                      onTap: () => Navigator.pop(context, ConfigPick(o.value)),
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

/// Ô chọn nhiều: nhãn, các nhãn đã chọn dạng chip có nút bỏ, nút mở hộp chọn.
class ConfigMultiField extends StatelessWidget {
  final String label;
  final List<ConfigOption> options;
  final List<String> values;
  final ValueChanged<List<String>> onChanged;
  final bool required;
  final bool enabled;

  const ConfigMultiField({
    super.key,
    required this.label,
    required this.options,
    required this.values,
    required this.onChanged,
    this.required = false,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    final byValue = {for (final o in options) o.value: o.label};
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(required ? '$label *' : label, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: WebPalette.neutral700)),
        const SizedBox(height: 4),
        Wrap(
          spacing: 6,
          runSpacing: 4,
          children: [
            for (final v in values)
              InputChip(
                label: Text(byValue[v] ?? 'correspondence.config.not_in_org'.tr(), style: const TextStyle(fontSize: 12)),
                onDeleted: enabled ? () => onChanged(values.where((e) => e != v).toList()) : null,
                visualDensity: VisualDensity.compact,
              ),
            ActionChip(
              avatar: const Icon(LucideIcons.plus, size: 16),
              label: Text('correspondence.config.pick_more'.tr(), style: const TextStyle(fontSize: 12)),
              visualDensity: VisualDensity.compact,
              onPressed: !enabled
                  ? null
                  : () async {
                      final result = await showConfigMultiPicker(context, title: label, options: options, selected: values);
                      if (result != null) onChanged(result);
                    },
            ),
          ],
        ),
      ],
    );
  }
}

/// Ô chọn một: nhãn và nút hiện giá trị đang chọn, bấm để mở hộp chọn.
class ConfigSelectField extends StatelessWidget {
  final String label;
  final List<ConfigOption> options;
  final String? value;
  final ValueChanged<String?> onChanged;
  final String? placeholder;
  final String? clearLabel;
  final bool required;
  final bool enabled;

  const ConfigSelectField({
    super.key,
    required this.label,
    required this.options,
    required this.value,
    required this.onChanged,
    this.placeholder,
    this.clearLabel,
    this.required = false,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    final current = options.where((o) => o.value == value).firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(required ? '$label *' : label, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: WebPalette.neutral700)),
        const SizedBox(height: 4),
        OutlinedButton(
          style: OutlinedButton.styleFrom(alignment: Alignment.centerLeft, padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12)),
          onPressed: !enabled
              ? null
              : () async {
                  final res = await showConfigSinglePicker(context, title: label, options: options, selected: value, clearLabel: clearLabel);
                  if (res != null) onChanged(res.value);
                },
          child: Row(
            children: [
              Expanded(
                child: Text(
                  current?.label ?? placeholder ?? 'correspondence.config.pick_one'.tr(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13, color: current == null ? WebPalette.neutral400 : WebPalette.neutral900),
                ),
              ),
              const Icon(LucideIcons.chevronDown, size: 18, color: WebPalette.neutral500),
            ],
          ),
        ),
      ],
    );
  }
}
