import 'package:flutter/material.dart';
import '../../../../../core/i18n/app_i18n.dart';
import '../../../data/repositories/correspondence_repository_impl.dart';
import '../../../domain/models/correspondence_models.dart';
import '../../../domain/repositories/i_correspondence_repository.dart';
import '../../../utils/correspondence_flow_logic.dart';
import '../../utils/correspondence_error.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Ô chọn một mục danh mục (loại văn bản, độ khẩn, độ mật) kèm nút "+" thêm nhanh mục mới ngay lúc nhập,
/// như `CatalogField` của web. Nút "+" chỉ hiện với người được thêm (người cấu hình, văn thư); API kiểm lại quyền.
class CatalogPickerField extends StatefulWidget {
  final String label;
  /// `letter_type` | `urgency` | `confidentiality`.
  final String kind;
  final List<CatalogItem> catalog;
  final String value;
  /// Mã đang dùng của công văn, vẫn hiện dù mục đã ngừng dùng.
  final String? keep;
  final bool required;
  final bool canAdd;
  final bool enabled;
  final ValueChanged<String> onChanged;
  final ValueChanged<CatalogItem>? onAdded;
  final ICorrespondenceRepository? repository;

  const CatalogPickerField({
    super.key,
    required this.label,
    required this.kind,
    required this.catalog,
    required this.value,
    required this.onChanged,
    this.keep,
    this.required = false,
    this.canAdd = false,
    this.enabled = true,
    this.onAdded,
    this.repository,
  });

  @override
  State<CatalogPickerField> createState() => _CatalogPickerFieldState();
}

class _CatalogPickerFieldState extends State<CatalogPickerField> {
  bool _adding = false;
  bool _busy = false;
  String? _error;
  final TextEditingController _name = TextEditingController();

  String get _noun {
    switch (widget.kind) {
      case 'urgency':
        return 'correspondence.catalog.noun_urgency'.tr();
      case 'confidentiality':
        return 'correspondence.catalog.noun_confidentiality'.tr();
      default:
        return 'correspondence.catalog.noun_letter_type'.tr();
    }
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'correspondence.catalog.name_required'.tr(args: {'noun': _noun}));
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final repo = widget.repository ?? CorrespondenceRepositoryImpl();
      final item = await repo.quickAddCatalogItem(widget.kind, name);
      if (!mounted) return;
      widget.onAdded?.call(item);
      widget.onChanged(item.code);
      setState(() {
        _busy = false;
        _adding = false;
        _name.clear();
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = correspondenceErrorMessage(e, 'correspondence.catalog.add_failed'.tr(args: {'noun': _noun}));
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final options = CorrespondenceFlowLogic.catalogOptions(widget.catalog, widget.kind, keep: widget.keep);
    final hasValue = options.any((o) => o.code == widget.value);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        RichText(
          text: TextSpan(
            text: widget.label,
            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: WebPalette.neutral700),
            children: [
              if (widget.required) const TextSpan(text: ' *', style: TextStyle(color: WebPalette.danger400Xef4444, fontWeight: FontWeight.bold)),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: DropdownButtonFormField<String>(
                initialValue: hasValue ? widget.value : null,
                isExpanded: true,
                hint: Text(
                  options.isEmpty
                      ? (widget.canAdd ? 'correspondence.catalog.empty_can_add'.tr(args: {'noun': _noun}) : 'correspondence.catalog.empty'.tr(args: {'noun': _noun}))
                      : 'correspondence.catalog.pick'.tr(),
                  style: const TextStyle(fontSize: 12.5),
                  overflow: TextOverflow.ellipsis,
                ),
                decoration: InputDecoration(
                  isDense: true,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                ),
                items: [
                  for (final o in options)
                    DropdownMenuItem(
                      value: o.code,
                      child: Text(
                        o.isActive ? o.name : 'correspondence.catalog.inactive_item'.tr(args: {'name': o.name}),
                        style: const TextStyle(fontSize: 13),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: widget.enabled ? (v) => v == null ? null : widget.onChanged(v) : null,
              ),
            ),
            if (widget.canAdd) ...[
              const SizedBox(width: 6),
              IconButton.outlined(
                tooltip: 'correspondence.catalog.add_tooltip'.tr(args: {'noun': _noun}),
                icon: Icon(_adding ? LucideIcons.x : LucideIcons.plus, size: 18),
                onPressed: widget.enabled && !_busy ? () => setState(() => _adding = !_adding) : null,
              ),
            ],
          ],
        ),
        if (_adding)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _name,
                    autofocus: true,
                    maxLength: 120,
                    onSubmitted: (_) => _add(),
                    style: const TextStyle(fontSize: 13),
                    decoration: InputDecoration(
                      hintText: 'correspondence.catalog.new_name'.tr(args: {'noun': _noun}),
                      isDense: true,
                      counterText: '',
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                ElevatedButton(
                  onPressed: _busy ? null : _add,
                  child: _busy ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)) : Text('common.add'.tr()),
                ),
              ],
            ),
          ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(_error!, style: const TextStyle(fontSize: 11.5, color: WebPalette.danger500)),
          ),
      ],
    );
  }
}
