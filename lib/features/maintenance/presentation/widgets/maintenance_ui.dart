import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';
import 'package:flutter/material.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../../../core/theme/colors.dart';
import '../../domain/maintenance_occurrence.dart' show MaintText;
import '../../../../core/theme/text_scale.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Màu và khung dùng chung của các màn Bảo trì (cùng bảng màu với màn chi tiết phiếu).
const Color maintBlue = WebPalette.info500;
const Color maintRed = WebPalette.danger500;
const Color maintGreen = WebPalette.success500;
const Color maintAmber = WebPalette.warning600Xd97706;
const Color maintBorder = WebPalette.neutral200;

/// Dịch một câu [MaintText] của lớp domain.
String maintTx(MaintText t) => t.key.tr(args: t.args);

/// Nhãn mức ưu tiên `Emergency` (Khẩn cấp, chỉ sự cố) | `High` | `Normal` | `Low`.
String maintPriorityLabel(String p) {
  final k = p.toLowerCase();
  return const {'emergency', 'high', 'normal', 'low'}.contains(k) ? 'maintenance.occ.priority_$k'.tr() : p;
}

/// Màu như web `PRIORITY_TONE`: Khẩn cấp đỏ, Cao cam, Thường xanh, Thấp xám.
Color maintPriorityColor(String p) => switch (p) {
      'Emergency' => maintRed,
      'High' => maintAmber,
      'Low' => AppColors.slate500,
      _ => maintBlue,
    };

/// Nhãn nhỏ có nền nhạt.
class MaintPill extends StatelessWidget {
  final String text;
  final Color color;

  const MaintPill(this.text, this.color, {super.key});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(6)),
        child: Text(text, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: color)),
      );
}

/// Khung trắng bo góc của một thẻ.
class MaintCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry margin;
  final VoidCallback? onTap;

  const MaintCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
    this.margin = const EdgeInsets.only(bottom: 10),
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final box = Container(
      width: double.infinity,
      margin: margin,
      padding: padding,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: maintBorder),
      ),
      child: child,
    );
    if (onTap == null) return box;
    return GestureDetector(behavior: HitTestBehavior.opaque, onTap: onTap, child: box);
  }
}

/// Ô tìm kiếm của các tab.
class MaintSearchField extends StatelessWidget {
  final String hint;
  final ValueChanged<String> onChanged;
  final ValueChanged<String>? onSubmitted;
  final TextEditingController? controller;

  const MaintSearchField({super.key, required this.hint, required this.onChanged, this.onSubmitted, this.controller});

  @override
  Widget build(BuildContext context) => TextField(
        controller: controller,
        onChanged: onChanged,
        onSubmitted: onSubmitted,
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: const TextStyle(fontSize: 13, color: AppColors.slate400),
          prefixIcon: const Icon(LucideIcons.search, size: 20, color: AppColors.slate400),
          filled: true,
          fillColor: Colors.white,
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: maintBorder)),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: maintBorder)),
        ),
      );
}

/// Hàng chip lọc xuống dòng khi hết chỗ (không cuộn ngang).
class MaintChoiceChips extends StatelessWidget {
  final List<({String value, String label})> options;
  final String value;
  final ValueChanged<String> onChanged;

  const MaintChoiceChips({super.key, required this.options, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) => Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final o in options)
            ChoiceChip(
              label: Text(o.label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: o.value == value ? Colors.white : AppColors.slate700)),
              selected: o.value == value,
              selectedColor: maintBlue,
              backgroundColor: Colors.white,
              showCheckmark: false,
              visualDensity: VisualDensity.compact,
              side: BorderSide(color: o.value == value ? maintBlue : maintBorder),
              onSelected: (_) => onChanged(o.value),
            ),
        ],
      );
}

/// Ô thả xuống gọn (hộp có viền) cho bộ lọc.
class MaintDropdown extends StatelessWidget {
  final String value;
  final List<({String value, String label})> options;
  final ValueChanged<String> onChanged;

  const MaintDropdown({super.key, required this.value, required this.options, required this.onChanged});

  @override
  Widget build(BuildContext context) => Container(
        height: scaledExtent(context, 40),
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: WebPalette.neutral300),
        ),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<String>(
            isExpanded: true,
            value: options.any((o) => o.value == value) ? value : options.first.value,
            icon: const Icon(LucideIcons.chevronDown, size: 20, color: AppColors.slate500),
            items: [
              for (final o in options)
                DropdownMenuItem(value: o.value, child: Text(o.label, style: const TextStyle(fontSize: 12.5), overflow: TextOverflow.ellipsis)),
            ],
            onChanged: (v) {
              if (v != null) onChanged(v);
            },
          ),
        ),
      );
}

/// Khối rỗng có biểu tượng và một dòng chữ.
class MaintEmpty extends StatelessWidget {
  final IconData icon;
  final String text;
  final Widget? action;

  const MaintEmpty({super.key, required this.icon, required this.text, this.action});

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 36),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: maintBorder),
        ),
        child: Column(children: [
          Icon(icon, size: 40, color: WebPalette.neutral300),
          const SizedBox(height: 12),
          Text(text, textAlign: TextAlign.center, style: const TextStyle(fontSize: 13.5, color: AppColors.slate500, height: 1.45)),
          if (action != null) ...[const SizedBox(height: 12), action!],
        ]),
      );
}

/// Một lựa chọn trong ô chọn có tìm kiếm.
class MaintOption {
  final String value;
  final String label;
  final String? subtitle;

  const MaintOption(this.value, this.label, {this.subtitle});
}

/// Mở ô chọn có tìm kiếm. [clearLabel] có thì dòng đầu cho bỏ chọn (trả [MaintOption] có `value` rỗng).
/// Trả `null` khi đóng mà không chọn.
Future<MaintOption?> showMaintenanceOptionPicker(
  BuildContext context, {
  required String title,
  required List<MaintOption> options,
  String? currentValue,
  String? clearLabel,
  String? searchHint,
}) {
  return showAppModalBottomSheet<MaintOption>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
    builder: (_) => _OptionSheet(title: title, options: options, currentValue: currentValue, clearLabel: clearLabel, searchHint: searchHint),
  );
}

const _accentGroups = <String, String>{
  'a': 'àáạảãâầấậẩẫăằắặẳẵ',
  'e': 'èéẹẻẽêềếệểễ',
  'i': 'ìíịỉĩ',
  'o': 'òóọỏõôồốộổỗơờớợởỡ',
  'u': 'ùúụủũưừứựửữ',
  'y': 'ỳýỵỷỹ',
  'd': 'đ',
};

final Map<String, String> _accentMap = {
  for (final e in _accentGroups.entries)
    for (final r in e.value.runes) String.fromCharCode(r): e.key,
};

/// Bỏ dấu tiếng Việt và hạ chữ thường để tìm không phân biệt dấu.
String maintNormalize(String input) {
  final b = StringBuffer();
  for (final r in input.toLowerCase().runes) {
    final ch = String.fromCharCode(r);
    b.write(_accentMap[ch] ?? ch);
  }
  return b.toString();
}

class _OptionSheet extends StatefulWidget {
  final String title;
  final List<MaintOption> options;
  final String? currentValue;
  final String? clearLabel;
  final String? searchHint;

  const _OptionSheet({required this.title, required this.options, this.currentValue, this.clearLabel, this.searchHint});

  @override
  State<_OptionSheet> createState() => _OptionSheetState();
}

class _OptionSheetState extends State<_OptionSheet> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final q = maintNormalize(_q.trim());
    final list = q.isEmpty
        ? widget.options
        : widget.options.where((o) => maintNormalize('${o.label} ${o.subtitle ?? ''}').contains(q)).toList();
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: SizedBox(
          height: MediaQuery.of(context).size.height * 0.7,
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(widget.title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              ),
            ),
            if (widget.options.length > 6)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: TextField(
                  onChanged: (v) => setState(() => _q = v),
                  decoration: InputDecoration(
                    hintText: widget.searchHint ?? 'maintenance.plan.pick_search'.tr(),
                    prefixIcon: const Icon(LucideIcons.search, size: 20),
                    isDense: true,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ),
            const SizedBox(height: 6),
            Expanded(
              child: ListView(children: [
                if (widget.clearLabel != null)
                  ListTile(
                    leading: const Icon(LucideIcons.ban, color: AppColors.slate500),
                    title: Text(widget.clearLabel!),
                    trailing: (widget.currentValue ?? '').isEmpty ? const Icon(LucideIcons.check, color: maintBlue) : null,
                    onTap: () => Navigator.pop(context, MaintOption('', widget.clearLabel!)),
                  ),
                for (final o in list)
                  ListTile(
                    title: Text(o.label, style: const TextStyle(fontSize: 14)),
                    subtitle: o.subtitle == null ? null : Text(o.subtitle!, style: const TextStyle(fontSize: 12)),
                    trailing: o.value == widget.currentValue ? const Icon(LucideIcons.check, color: maintBlue) : null,
                    onTap: () => Navigator.pop(context, o),
                  ),
                if (list.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(24),
                    child: Center(child: Text('maintenance.plan.pick_empty'.tr(), style: const TextStyle(color: AppColors.slate500))),
                  ),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Ô trông như ô nhập nhưng chạm để mở bộ chọn.
class MaintPickerField extends StatelessWidget {
  final String label;
  final String? value;
  final String placeholder;
  final String? error;
  final String? hint;
  final bool enabled;
  final VoidCallback onTap;

  const MaintPickerField({
    super.key,
    required this.label,
    required this.value,
    required this.placeholder,
    required this.onTap,
    this.error,
    this.hint,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    final hasValue = (value ?? '').isNotEmpty;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.slate700)),
      const SizedBox(height: 6),
      InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: enabled ? onTap : null,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          decoration: BoxDecoration(
            color: enabled ? Colors.white : AppColors.slate100,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: error != null ? maintRed : WebPalette.neutral300),
          ),
          child: Row(children: [
            Expanded(
              child: Text(
                hasValue ? value! : placeholder,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 13.5, color: hasValue ? WebPalette.neutral900 : AppColors.slate400),
              ),
            ),
            const Icon(LucideIcons.chevronDown, color: AppColors.slate500),
          ]),
        ),
      ),
      if (error != null)
        Padding(padding: const EdgeInsets.only(top: 4), child: Text(error!, style: const TextStyle(fontSize: 11.5, color: maintRed)))
      else if (hint != null)
        Padding(padding: const EdgeInsets.only(top: 4), child: Text(hint!, style: const TextStyle(fontSize: 11.5, color: AppColors.slate500, height: 1.35))),
    ]);
  }
}

/// Hộp xác nhận một thao tác; `true` khi người dùng đồng ý.
Future<bool> confirmMaintenance(
  BuildContext context, {
  required String title,
  String? message,
  required String confirmLabel,
  bool danger = false,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title, style: const TextStyle(fontSize: 16)),
      content: message == null ? null : Text(message, style: const TextStyle(fontSize: 13.5, height: 1.4)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('maintenance.occ.cancel'.tr())),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: danger ? maintRed : maintBlue, foregroundColor: Colors.white),
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return ok == true;
}
