import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';
import 'package:flutter/material.dart';
import '../../../../core/i18n/app_i18n.dart';
import '../../data/serials/serial_repository.dart';
import '../../domain/inventory_capabilities.dart';
import '../../domain/serials/serial_models.dart';
import '../utils/inventory_scope.dart';
import 'serial_labels.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Chi tiết một serial (web `SerialLifecycleDrawer`): thông tin, vòng đời theo thời gian, đổi chất lượng, sửa, xoá.
/// Trả `true` khi dữ liệu đã đổi để danh sách nạp lại.
class SerialDetailSheet extends StatefulWidget {
  final SerialItem serial;
  final String? materialName;
  final Map<String, String> warehouseCodeById;
  final List<String> statuses;
  final List<String> usageStates;

  const SerialDetailSheet({
    super.key,
    required this.serial,
    required this.materialName,
    required this.warehouseCodeById,
    required this.statuses,
    required this.usageStates,
  });

  static Future<bool?> show(
    BuildContext context, {
    required SerialItem serial,
    required String? materialName,
    required Map<String, String> warehouseCodeById,
    required List<String> statuses,
    required List<String> usageStates,
  }) =>
      showAppModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.white,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
        builder: (_) => SerialDetailSheet(
          serial: serial,
          materialName: materialName,
          warehouseCodeById: warehouseCodeById,
          statuses: statuses,
          usageStates: usageStates,
        ),
      );

  @override
  State<SerialDetailSheet> createState() => _SerialDetailSheetState();
}

class _SerialDetailSheetState extends State<SerialDetailSheet> {
  final _repo = SerialRepository.instance;
  SerialHistoryData? _history;
  String? _error;
  bool _changed = false;
  bool _busy = false;

  SerialItem get _s => widget.serial;

  @override
  void initState() {
    super.initState();
    InventoryScope.instance.ensureCapabilities();
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    setState(() => _error = null);
    try {
      final h = await _repo.history(_s.serialNumber, _s.materialCode ?? '');
      if (mounted) setState(() => _history = h);
    } catch (e) {
      if (mounted) setState(() => _error = inventoryErrorMessage(e, 'inventory.serial.history_failed'));
    }
  }

  String _dt(DateTime? d) {
    if (d == null) return '—';
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(d.day)}/${two(d.month)}/${d.year} ${two(d.hour)}:${two(d.minute)}';
  }

  Future<void> _changeQuality() async {
    String quality = _history?.qualityStatus ?? _s.qualityStatus;
    final reason = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: Text('inventory.serial.change_quality'.tr()),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            DropdownButtonFormField<String>(
              initialValue: quality,
              decoration: InputDecoration(labelText: 'inventory.serial.field_quality'.tr(), border: const OutlineInputBorder(), isDense: true),
              items: [for (final q in const ['PASSED', 'QUARANTINE', 'DEFECTIVE', 'PENDING_INSPECTION']) DropdownMenuItem(value: q, child: Text(SerialLabels.quality(q)))],
              onChanged: (v) => setS(() => quality = v ?? quality),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: reason,
              minLines: 2,
              maxLines: 4,
              decoration: InputDecoration(labelText: 'inventory.serial.field_reason'.tr(), border: const OutlineInputBorder(), isDense: true),
              onChanged: (_) => setS(() {}),
            ),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('common.cancel'.tr())),
            FilledButton(
              onPressed: reason.text.trim().isEmpty ? null : () => Navigator.pop(ctx, true),
              child: Text('common.save'.tr()),
            ),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    await _run(() => _repo.changeQuality(_s.serialNumber, _s.materialCode ?? '', quality, reason.text.trim()), 'inventory.serial.quality_changed', reload: true);
  }

  Future<void> _edit() async {
    String status = widget.statuses.contains(_s.currentStatus) || widget.statuses.isEmpty ? _s.currentStatus : widget.statuses.first;
    String usage = _s.locationType;
    final number = TextEditingController(text: _s.serialNumber);
    final internal = TextEditingController(text: _s.internalCode ?? '');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: Text('inventory.serial.edit'.tr()),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(
                controller: number,
                enabled: !_s.locked,
                decoration: InputDecoration(
                  labelText: 'inventory.serial.field_number'.tr(),
                  helperText: _s.locked ? 'inventory.serial.number_locked'.tr() : null,
                  border: const OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 12),
              TextField(controller: internal, decoration: InputDecoration(labelText: 'inventory.serial.field_internal'.tr(), border: const OutlineInputBorder(), isDense: true)),
              if (widget.statuses.isNotEmpty) ...[
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: status,
                  decoration: InputDecoration(labelText: 'inventory.serial.field_status'.tr(), border: const OutlineInputBorder(), isDense: true),
                  items: [for (final x in widget.statuses) DropdownMenuItem(value: x, child: Text(SerialLabels.assetStatus(x)))],
                  onChanged: (v) => setS(() => status = v ?? status),
                ),
              ],
              if (widget.usageStates.isNotEmpty) ...[
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: widget.usageStates.contains(usage) ? usage : null,
                  decoration: InputDecoration(labelText: 'inventory.serial.field_usage'.tr(), border: const OutlineInputBorder(), isDense: true),
                  items: [for (final x in widget.usageStates) DropdownMenuItem(value: x, child: Text(x))],
                  onChanged: (v) => setS(() => usage = v ?? usage),
                ),
              ],
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('common.cancel'.tr())),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text('common.save'.tr())),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    final patch = <String, dynamic>{
      if (!_s.locked && number.text.trim().isNotEmpty && number.text.trim() != _s.serialNumber) 'serialNumber': number.text.trim(),
      if (status != _s.currentStatus) 'currentStatus': status,
      if (usage != _s.locationType && usage.isNotEmpty) 'locationType': usage,
      if (internal.text.trim() != (_s.internalCode ?? '')) 'internalCode': internal.text.trim(),
    };
    if (patch.isEmpty) return;
    await _run(() => _repo.update(_s.materialCode ?? '', _s.serialNumber, patch), 'inventory.serial.saved', closeAfter: true);
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('inventory.serial.delete_title'.tr()),
        content: Text('inventory.serial.delete_confirm'.tr(args: {'serial': _s.serialNumber})),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('common.cancel'.tr())),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: WebPalette.danger500, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('common.delete'.tr()),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await _run(() => _repo.delete(_s.materialCode ?? '', _s.serialNumber), 'inventory.serial.deleted', closeAfter: true);
  }

  Future<void> _run(Future<void> Function() action, String doneKey, {bool reload = false, bool closeAfter = false}) async {
    setState(() => _busy = true);
    try {
      await action();
      _changed = true;
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(doneKey.tr())));
      if (closeAfter) {
        Navigator.pop(context, true);
        return;
      }
      if (reload) await _loadHistory();
    } catch (e) {
      InventoryScope.instance.onError(e);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(inventoryErrorMessage(e, 'inventory.serial.action_failed'))));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final h = _history;
    final wh = h?.warehouseCode ?? widget.warehouseCodeById[_s.currentWarehouseId ?? ''];
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.pop(context, _changed);
      },
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.85,
        maxChildSize: 0.95,
        minChildSize: 0.5,
        builder: (ctx, controller) => ValueListenableBuilder<InventoryCapabilities>(
          valueListenable: InventoryScope.instance.capabilities,
          builder: (ctx, caps, _) => ListView(
            controller: controller,
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            children: [
              Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(_s.serialNumber, style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w800, fontSize: 18)),
                    const SizedBox(height: 2),
                    Text('${_s.materialCode ?? '—'}${(widget.materialName ?? h?.materialName ?? '').isEmpty ? '' : ' · ${widget.materialName ?? h?.materialName}'}',
                        style: const TextStyle(color: WebPalette.neutral500, fontSize: 13)),
                  ]),
                ),
                IconButton(onPressed: () => Navigator.pop(context, _changed), icon: const Icon(LucideIcons.x)),
              ]),
              const SizedBox(height: 10),
              Wrap(spacing: 6, runSpacing: 4, children: [
                SerialBadge(
                  text: SerialLabels.stockState(h?.stockState ?? _s.stockState) + (wh == null || wh.isEmpty ? '' : ' · $wh'),
                  color: SerialLabels.stockColor(h?.stockState ?? _s.stockState),
                ),
                SerialBadge(
                  text: SerialLabels.quality(h?.qualityStatus ?? _s.qualityStatus),
                  color: SerialLabels.qualityColor(h?.qualityStatus ?? _s.qualityStatus),
                ),
              ]),
              const SizedBox(height: 12),
              _kv('inventory.serial.field_internal'.tr(), _s.internalCode ?? '—'),
              _kv('inventory.serial.field_status'.tr(), _s.currentStatus.isEmpty ? '—' : SerialLabels.assetStatus(_s.currentStatus)),
              _kv('inventory.serial.field_usage'.tr(), _s.locationType.isEmpty ? '—' : _s.locationType),
              if (h?.lastIssueCode != null) _kv('inventory.serial.last_issue'.tr(), '${h!.lastIssueCode} · ${_dt(h.lastIssueAt)}'),
              const SizedBox(height: 10),
              Wrap(spacing: 8, children: [
                if (caps.canWriteQuality)
                  OutlinedButton.icon(onPressed: _busy ? null : _changeQuality, icon: const Icon(LucideIcons.badgeCheck, size: 18), label: Text('inventory.serial.change_quality'.tr())),
                if (caps.canManage)
                  OutlinedButton.icon(onPressed: _busy ? null : _edit, icon: const Icon(LucideIcons.pencil, size: 18), label: Text('inventory.serial.edit'.tr())),
                if (caps.canManage && !_s.locked)
                  OutlinedButton.icon(
                    onPressed: _busy ? null : _delete,
                    style: OutlinedButton.styleFrom(foregroundColor: WebPalette.danger600Xb91c1c),
                    icon: const Icon(LucideIcons.trash2, size: 18),
                    label: Text('common.delete'.tr()),
                  ),
              ]),
              const Divider(height: 28),
              Text(
                'inventory.serial.lifecycle'.tr(args: {'n': h?.movements.length ?? 0}),
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
              ),
              const SizedBox(height: 8),
              if (_error != null)
                Text(_error!, style: const TextStyle(color: WebPalette.danger600Xb91c1c))
              else if (h == null)
                const Padding(padding: EdgeInsets.all(20), child: Center(child: CircularProgressIndicator()))
              else if (h.movements.isEmpty)
                Text('inventory.serial.no_movement'.tr(), style: const TextStyle(color: WebPalette.neutral500))
              else
                for (final m in h.movements)
                  Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(border: Border.all(color: WebPalette.neutral200), borderRadius: BorderRadius.circular(10)),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Expanded(child: Text(SerialLabels.movement(m.movementType), style: const TextStyle(fontWeight: FontWeight.w700))),
                        Text(_dt(m.occurredAt), style: const TextStyle(fontSize: 12, color: WebPalette.neutral500)),
                      ]),
                      if (m.fromWarehouseCode != null || m.toWarehouseCode != null)
                        Text('${m.fromWarehouseCode ?? '—'} → ${m.toWarehouseCode ?? '—'}', style: const TextStyle(fontFamily: 'monospace', fontSize: 12.5)),
                      if (m.documentCode != null) Text(m.documentCode!, style: const TextStyle(fontSize: 12.5)),
                      if (m.movementType == 'QUALITY_CHANGE' && m.previousQualityStatus != null)
                        Text('${SerialLabels.quality(m.previousQualityStatus!)} → ${SerialLabels.quality(m.qualityStatus)}', style: const TextStyle(fontSize: 12, color: WebPalette.neutral500)),
                      if (m.reason != null) Text(m.reason!, style: const TextStyle(fontSize: 12, color: WebPalette.neutral500)),
                    ]),
                  ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _kv(String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 130, child: Text(k, style: const TextStyle(color: WebPalette.neutral500, fontSize: 13))),
          Expanded(child: Text(v, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13))),
        ]),
      );
}
