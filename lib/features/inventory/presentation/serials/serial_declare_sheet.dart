import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';
import 'package:flutter/material.dart';
import '../../../../core/i18n/app_i18n.dart';
import '../../data/goods/goods_models.dart';
import '../../data/serials/serial_repository.dart';
import '../../domain/serials/serial_models.dart';
import '../utils/inventory_scope.dart';
import 'serial_labels.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Khai báo trước các số serial của một mã vật tư (web `SerialDeclareDialog`): chỉ ghi danh mục cá thể, chưa tính vào tồn.
class SerialDeclareSheet extends StatefulWidget {
  final List<GoodsMaterial> materials;
  final List<String> statuses;
  final List<String> usageStates;
  final String initialMaterialCode;

  const SerialDeclareSheet({
    super.key,
    required this.materials,
    required this.statuses,
    required this.usageStates,
    this.initialMaterialCode = '',
  });

  static Future<({int added, int requested})?> show(
    BuildContext context, {
    required List<GoodsMaterial> materials,
    required List<String> statuses,
    required List<String> usageStates,
    String initialMaterialCode = '',
  }) =>
      showAppModalBottomSheet<({int added, int requested})>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.white,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
        builder: (_) => SerialDeclareSheet(
          materials: materials,
          statuses: statuses,
          usageStates: usageStates,
          initialMaterialCode: initialMaterialCode,
        ),
      );

  @override
  State<SerialDeclareSheet> createState() => _SerialDeclareSheetState();
}

class _SerialDeclareSheetState extends State<SerialDeclareSheet> {
  late String _material = widget.initialMaterialCode;
  final _text = TextEditingController();
  String _status = '';
  String _usage = '';
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _status = widget.statuses.isNotEmpty ? widget.statuses.first : 'OPERATING';
    _usage = widget.usageStates.isNotEmpty ? widget.usageStates.first : '';
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  /// Dịch vụ không có tồn; hàng theo lô loại trừ serial (web `options`).
  List<GoodsMaterial> get _options =>
      widget.materials.where((m) => m.kind != 'SERVICE' && m.isActive).toList();

  Future<void> _pickMaterial() async {
    final picked = await showAppModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        var q = '';
        return StatefulBuilder(builder: (ctx, setS) {
          final needle = foldVietnamese(q.trim());
          final list = _options.where((m) => needle.isEmpty || foldVietnamese('${m.code} ${m.name}').contains(needle)).toList();
          return Padding(
            padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
            child: SizedBox(
              height: MediaQuery.of(ctx).size.height * 0.7,
              child: Column(children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                  child: TextField(
                    decoration: InputDecoration(
                      hintText: 'inventory.serial.search_material'.tr(),
                      prefixIcon: const Icon(LucideIcons.search, size: 20),
                      isDense: true,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    onChanged: (v) => setS(() => q = v),
                  ),
                ),
                Expanded(
                  child: ListView.builder(
                    itemCount: list.length,
                    itemBuilder: (_, i) => ListTile(
                      title: Text(list[i].code, style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w700)),
                      subtitle: Text(list[i].name),
                      onTap: () => Navigator.pop(ctx, list[i].code),
                    ),
                  ),
                ),
              ]),
            ),
          );
        });
      },
    );
    if (picked != null && mounted) setState(() => _material = picked);
  }

  Future<void> _submit() async {
    final serials = parseSerialInput(_text.text);
    if (_material.isEmpty || serials.isEmpty || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final res = await SerialRepository.instance.register(
        materialCode: _material,
        serialNumbers: serials,
        currentStatus: _status,
        locationType: _usage,
      );
      if (mounted) Navigator.pop(context, (added: res.added, requested: serials.length));
    } catch (e) {
      InventoryScope.instance.onError(e);
      if (mounted) setState(() => _error = inventoryErrorMessage(e, 'inventory.serial.declare_failed'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final serials = parseSerialInput(_text.text);
    final ready = _material.isNotEmpty && serials.isNotEmpty;
    final statuses = widget.statuses.isEmpty ? const ['OPERATING'] : widget.statuses;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Text('inventory.serial.declare'.tr(), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text('inventory.serial.declare_hint'.tr(), style: const TextStyle(fontSize: 12.5, color: WebPalette.neutral500)),
          const SizedBox(height: 14),
          Text('inventory.serial.field_material'.tr(), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
          const SizedBox(height: 4),
          OutlinedButton(
            onPressed: _busy ? null : _pickMaterial,
            style: OutlinedButton.styleFrom(alignment: Alignment.centerLeft, minimumSize: const Size.fromHeight(46)),
            child: Text(_material.isEmpty ? 'inventory.serial.pick_material'.tr() : _material, overflow: TextOverflow.ellipsis),
          ),
          const SizedBox(height: 12),
          Text('inventory.serial.field_serials'.tr(), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
          const SizedBox(height: 4),
          TextField(
            controller: _text,
            enabled: !_busy,
            minLines: 4,
            maxLines: 8,
            decoration: InputDecoration(
              hintText: 'inventory.serial.serials_hint'.tr(),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
            ),
            onChanged: (_) => setState(() {}),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text('inventory.serial.count_inline'.tr(args: {'n': serials.length}), style: const TextStyle(fontSize: 12, color: WebPalette.neutral500)),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: statuses.contains(_status) ? _status : statuses.first,
            decoration: InputDecoration(labelText: 'inventory.serial.field_status'.tr(), border: const OutlineInputBorder(), isDense: true),
            items: [for (final s in statuses) DropdownMenuItem(value: s, child: Text(SerialLabels.assetStatus(s)))],
            onChanged: _busy ? null : (v) => setState(() => _status = v ?? _status),
          ),
          if (widget.usageStates.isNotEmpty) ...[
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: widget.usageStates.contains(_usage) ? _usage : null,
              decoration: InputDecoration(labelText: 'inventory.serial.field_usage'.tr(), border: const OutlineInputBorder(), isDense: true),
              items: [for (final s in widget.usageStates) DropdownMenuItem(value: s, child: Text(s))],
              onChanged: _busy ? null : (v) => setState(() => _usage = v ?? ''),
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(_error!, style: const TextStyle(color: WebPalette.danger600Xb91c1c)),
          ],
          const SizedBox(height: 16),
          Row(children: [
            Expanded(child: OutlinedButton(onPressed: _busy ? null : () => Navigator.pop(context), child: Text('common.cancel'.tr()))),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton(
                onPressed: ready && !_busy ? _submit : null,
                child: _busy ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : Text('inventory.serial.declare'.tr()),
              ),
            ),
          ]),
        ]),
      ),
    );
  }
}
