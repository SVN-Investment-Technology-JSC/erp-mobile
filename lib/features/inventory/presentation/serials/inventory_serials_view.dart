import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';
import 'package:flutter/material.dart';
import '../../../../core/i18n/app_i18n.dart';
import '../../../../core/theme/colors.dart';
import '../../data/serials/serial_repository.dart';
import '../../domain/inventory_capabilities.dart';
import '../../domain/serials/serial_models.dart';
import '../goods/goods_store.dart';
import '../utils/inventory_scope.dart';
import 'serial_declare_sheet.dart';
import 'serial_detail_sheet.dart';
import 'serial_labels.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Tab "Serial" của trang Kho hàng (web `SerialHub`): bảng serial toàn kho, tìm theo serial/mã/tên vật tư, lọc vật tư và
/// vị trí sổ kho, bấm một serial để xem vòng đời; khai báo serial mới khi có quyền quản lý Kho.
class InventorySerialsView extends StatefulWidget {
  final GoodsStore store;
  const InventorySerialsView({super.key, required this.store});

  @override
  State<InventorySerialsView> createState() => _InventorySerialsViewState();
}

class _InventorySerialsViewState extends State<InventorySerialsView> {
  final _repo = SerialRepository.instance;
  List<SerialItem> _rows = const [];
  List<String> _statuses = const [];
  List<String> _usageStates = const [];
  bool _loading = true;
  String? _error;
  String _query = '';
  String _material = '';
  String _state = '';

  @override
  void initState() {
    super.initState();
    InventoryScope.instance.ensureCapabilities();
    widget.store.addListener(_onStore);
    _load();
    _repo.loadAssetCatalog().then((c) {
      if (!mounted) return;
      setState(() {
        _statuses = c.statuses;
        _usageStates = c.usageStates;
      });
    }).catchError((Object _) {});
  }

  @override
  void dispose() {
    widget.store.removeListener(_onStore);
    super.dispose();
  }

  void _onStore() {
    if (mounted) setState(() {});
  }

  Future<void> _load() async {
    setState(() {
      _loading = _rows.isEmpty;
      _error = null;
    });
    try {
      final rows = await _repo.loadAll();
      if (!mounted) return;
      setState(() => _rows = rows);
    } catch (e) {
      InventoryScope.instance.onError(e);
      if (mounted) setState(() => _error = inventoryErrorMessage(e, 'inventory.serial.load_failed'));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Map<String, String> get _names => {for (final m in widget.store.workspace.materials) m.code: m.name};
  Map<String, String> get _warehouseCodeById => {for (final w in widget.store.workspace.warehouses) w.id: w.code};

  List<SerialItem> get _filtered => filterSerials(
        _rows,
        query: _query,
        materialCode: _material,
        stockState: _state,
        materialNameByCode: _names,
      );

  Future<void> _pickMaterial() async {
    final names = _names;
    final codes = {for (final r in _rows) if (r.materialCode != null) r.materialCode!}.toList()..sort();
    final picked = await showAppModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => _MaterialPicker(codes: codes, names: names, selected: _material),
    );
    if (picked != null && mounted) setState(() => _material = picked == '\u0000' ? '' : picked);
  }

  Future<void> _pickState() async {
    final options = <String>['', 'IN_STOCK', 'ISSUED', 'IN_TRANSIT', 'SCRAPPED', kSerialNotInLedger];
    final picked = await showAppModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const SizedBox(height: 8),
          for (final o in options)
            ListTile(
              title: Text(o.isEmpty ? 'inventory.serial.filter_state_all'.tr() : SerialLabels.stockState(o)),
              trailing: o == _state ? const Icon(LucideIcons.check, color: WebPalette.info500) : null,
              onTap: () => Navigator.pop(ctx, o.isEmpty ? '\u0000' : o),
            ),
          const SizedBox(height: 8),
        ]),
      ),
    );
    if (picked != null && mounted) setState(() => _state = picked == '\u0000' ? '' : picked);
  }

  Future<void> _declare() async {
    final done = await SerialDeclareSheet.show(
      context,
      materials: widget.store.workspace.materials,
      statuses: _statuses,
      usageStates: _usageStates,
      initialMaterialCode: _material,
    );
    if (done == null || !mounted) return;
    final text = done.added < done.requested
        ? 'inventory.serial.declared_partial'.tr(args: {'added': done.added, 'requested': done.requested})
        : 'inventory.serial.declared'.tr(args: {'n': done.added});
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
    await _load();
  }

  Future<void> _open(SerialItem row) async {
    final changed = await SerialDetailSheet.show(
      context,
      serial: row,
      materialName: _names[row.materialCode ?? ''],
      warehouseCodeById: _warehouseCodeById,
      statuses: _statuses,
      usageStates: _usageStates,
    );
    if (changed == true) await _load();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<InventoryCapabilities>(
      valueListenable: InventoryScope.instance.capabilities,
      builder: (context, caps, _) {
        final filtered = _filtered;
        final filtering = _query.trim().isNotEmpty || _material.isNotEmpty || _state.isNotEmpty;
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: TextField(
                decoration: InputDecoration(
                  hintText: 'inventory.serial.search_hint'.tr(),
                  prefixIcon: const Icon(LucideIcons.search, size: 20),
                  isDense: true,
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                ),
                onChanged: (v) => setState(() => _query = v),
              ),
            ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: _load,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                  children: [
                    Row(children: [
                      Expanded(
                        child: Text('inventory.serial.title'.tr(),
                            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.slate900)),
                      ),
                      if (caps.canManage)
                        FilledButton.icon(
                          onPressed: _declare,
                          icon: const Icon(LucideIcons.plus, size: 18),
                          label: Text('inventory.serial.declare'.tr()),
                        ),
                    ]),
                    const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 4, children: [
                ActionChip(
                  avatar: const Icon(LucideIcons.package, size: 16),
                  label: Text(_material.isEmpty ? 'inventory.serial.filter_material_all'.tr() : _material),
                  onPressed: _pickMaterial,
                ),
                ActionChip(
                  avatar: const Icon(LucideIcons.mapPin, size: 16),
                  label: Text(_state.isEmpty ? 'inventory.serial.filter_state_all'.tr() : SerialLabels.stockState(_state)),
                  onPressed: _pickState,
                ),
                if (filtering)
                  ActionChip(
                    avatar: const Icon(LucideIcons.x, size: 16),
                    label: Text('inventory.serial.filter_reset'.tr()),
                    onPressed: () => setState(() {
                      _query = '';
                      _material = '';
                      _state = '';
                    }),
                  ),
              ]),
              const SizedBox(height: 8),
              if (_loading)
                const Padding(padding: EdgeInsets.symmetric(vertical: 40), child: Center(child: CircularProgressIndicator()))
              else if (_error != null)
                _ErrorBox(message: _error!, onRetry: _load)
              else if (filtered.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 40),
                  child: Center(
                    child: Text(
                      _rows.isEmpty ? 'inventory.serial.empty_none'.tr() : 'inventory.serial.empty_filtered'.tr(),
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: AppColors.slate500),
                    ),
                  ),
                )
              else ...[
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text('inventory.serial.count'.tr(args: {'n': filtered.length}),
                      style: const TextStyle(fontSize: 12, color: AppColors.slate500)),
                ),
                for (final row in filtered) _SerialCard(row: row, name: _names[row.materialCode ?? ''], warehouseCode: _warehouseCodeById[row.currentWarehouseId ?? ''], onTap: () => _open(row)),
              ],
            ],
          ),
        ),
            ),
          ],
        );
      },
    );
  }
}

class _SerialCard extends StatelessWidget {
  final SerialItem row;
  final String? name;
  final String? warehouseCode;
  final VoidCallback onTap;
  const _SerialCard({required this.row, required this.name, required this.warehouseCode, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: const BorderSide(color: AppColors.slate200)),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(row.serialNumber,
                style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w800, fontSize: 14, color: AppColors.slate900)),
            const SizedBox(height: 2),
            Text('${row.materialCode ?? '—'}${(name ?? '').isEmpty ? '' : ' · $name'}',
                style: const TextStyle(fontSize: 12.5, color: AppColors.slate600)),
            const SizedBox(height: 8),
            Wrap(spacing: 6, runSpacing: 4, children: [
              SerialBadge(
                text: SerialLabels.stockState(row.stockState ?? kSerialNotInLedger) + (warehouseCode == null ? '' : ' · $warehouseCode'),
                color: SerialLabels.stockColor(row.stockState),
              ),
              SerialBadge(text: SerialLabels.quality(row.qualityStatus), color: SerialLabels.qualityColor(row.qualityStatus)),
            ]),
          ]),
        ),
      ),
    );
  }
}

class _ErrorBox extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const _ErrorBox({required this.message, required this.onRetry});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: WebPalette.danger50Xfef2f2, borderRadius: BorderRadius.circular(10), border: Border.all(color: WebPalette.danger100Xfecaca)),
        child: Row(children: [
          Expanded(child: Text(message, style: const TextStyle(color: WebPalette.danger600Xb91c1c))),
          TextButton(onPressed: onRetry, child: Text('common.retry'.tr())),
        ]),
      );
}

class _MaterialPicker extends StatefulWidget {
  final List<String> codes;
  final Map<String, String> names;
  final String selected;
  const _MaterialPicker({required this.codes, required this.names, required this.selected});
  @override
  State<_MaterialPicker> createState() => _MaterialPickerState();
}

class _MaterialPickerState extends State<_MaterialPicker> {
  String _q = '';
  @override
  Widget build(BuildContext context) {
    final needle = foldVietnamese(_q.trim());
    final codes = widget.codes.where((c) => needle.isEmpty || foldVietnamese('$c ${widget.names[c] ?? ''}').contains(needle)).toList();
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.7,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: TextField(
              autofocus: false,
              decoration: InputDecoration(
                hintText: 'inventory.serial.search_material'.tr(),
                prefixIcon: const Icon(LucideIcons.search, size: 20),
                isDense: true,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
              ),
              onChanged: (v) => setState(() => _q = v),
            ),
          ),
          ListTile(
            title: Text('inventory.serial.filter_material_all'.tr()),
            trailing: widget.selected.isEmpty ? const Icon(LucideIcons.check, color: WebPalette.info500) : null,
            onTap: () => Navigator.pop(context, '\u0000'),
          ),
          Expanded(
            child: ListView.builder(
              itemCount: codes.length,
              itemBuilder: (_, i) {
                final c = codes[i];
                return ListTile(
                  title: Text(c, style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w700)),
                  subtitle: Text(widget.names[c] ?? ''),
                  trailing: c == widget.selected ? const Icon(LucideIcons.check, color: WebPalette.info500) : null,
                  onTap: () => Navigator.pop(context, c),
                );
              },
            ),
          ),
        ]),
      ),
    );
  }
}
