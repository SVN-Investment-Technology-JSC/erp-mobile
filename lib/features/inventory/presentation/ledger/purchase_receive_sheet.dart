import 'dart:math';

import 'package:flutter/material.dart';
import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../../../core/theme/colors.dart';
import '../../../../core/utils/money_input_formatter.dart';
import '../../../workspace/presentation/widgets/searchable_dropdown_field.dart';
import '../../data/ledger/ledger_repository.dart';
import '../../domain/ledger/ledger_models.dart';
import '../../domain/ledger/purchase_receipt_models.dart';
import '../utils/inventory_scope.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

const _k = 'inventory.purchase';

String _uuid() {
  final r = Random.secure();
  final b = List<int>.generate(16, (_) => r.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
}

String _qty(double v) => v == v.roundToDouble() ? v.toInt().toString() : formatMoney(v, decimalDigits: 2);

String _today() {
  final now = DateTime.now();
  return '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
}

/// "Nhập kho theo hồ sơ mua" — web purchase-receive-modal.tsx. Trả lời báo thành công khi nhập xong, null khi đóng.
class PurchaseReceiveSheet extends StatefulWidget {
  final PurchaseReceiptOrder order;
  final LedgerWorkspace workspace;

  const PurchaseReceiveSheet({super.key, required this.order, required this.workspace});

  static Future<String?> show(BuildContext context, {required PurchaseReceiptOrder order, required LedgerWorkspace workspace}) {
    return showAppModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      isDismissible: false,
      enableDrag: false,
      backgroundColor: Colors.transparent,
      builder: (_) => PurchaseReceiveSheet(order: order, workspace: workspace),
    );
  }

  @override
  State<PurchaseReceiveSheet> createState() => _PurchaseReceiveSheetState();
}

class _PurchaseReceiveSheetState extends State<PurchaseReceiveSheet> {
  // Khoá chống lặp giữ nguyên trong một lần mở: bấm lại hay mạng lỗi gửi lại không nhập hai lần.
  final String _receiptKey = _uuid();
  late String _warehouseCode = widget.workspace.warehouses.isNotEmpty ? widget.workspace.warehouses.first.code : '';
  String _documentDate = _today();
  final _supplier = TextEditingController();
  final _invoice = TextEditingController();
  final _note = TextEditingController();
  late final List<PurchaseReceiveDraftLine> _lines = [
    for (final l in widget.order.lines.where((l) => l.remaining > 0))
      PurchaseReceiveDraftLine(
        materialCode: l.materialCode,
        materialName: l.materialName ?? widget.workspace.materialByCode(l.materialCode)?.name ?? '',
        unit: l.unit ?? widget.workspace.materialByCode(l.materialCode)?.unit ?? '',
        remaining: l.remaining,
        trackingMode: widget.workspace.materialByCode(l.materialCode)?.trackingMode ?? 'NONE',
        quantity: l.remaining,
      ),
  ];
  late final List<TextEditingController> _qtyControllers = [
    for (final l in _lines) TextEditingController(text: _qty(l.quantity)),
  ];
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _supplier.dispose();
    _invoice.dispose();
    _note.dispose();
    for (final c in _qtyControllers) {
      c.dispose();
    }
    super.dispose();
  }

  bool get _invalid =>
      !widget.order.approvalsComplete ||
      _warehouseCode.isEmpty ||
      _supplier.text.trim().isEmpty ||
      !_lines.any((l) => l.quantity > 0) ||
      _lines.any((l) => l.invalid);

  double get _total => _lines.fold(0, (sum, l) => sum + (l.quantity > 0 ? l.quantity * l.unitCost : 0));

  Future<void> _pickDate() async {
    final initial = DateTime.tryParse(_documentDate) ?? DateTime.now();
    final picked = await showDatePicker(context: context, initialDate: initial, firstDate: DateTime(2020), lastDate: DateTime(2100));
    if (picked == null) return;
    setState(() => _documentDate =
        '${picked.year}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}');
  }

  Future<void> _submit() async {
    if (_invalid || _submitting) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final result = await LedgerRepository.instance.receivePurchase(
        widget.order.orderCode,
        buildReceivePurchaseBody(
          order: widget.order,
          receiptKey: _receiptKey,
          warehouseCode: _warehouseCode,
          documentDate: _documentDate,
          supplierName: _supplier.text,
          invoiceNumber: _invoice.text,
          note: _note.text,
          lines: _lines,
        ),
      );
      if (!mounted) return;
      Navigator.of(context).pop(result.replayed
          ? '$_k.replayed'.tr(args: {'code': result.documentCode})
          : '$_k.success'.tr(args: {'order': widget.order.orderCode, 'code': result.documentCode}));
    } catch (e) {
      InventoryScope.instance.onError(e);
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = inventoryErrorMessage(e, '$_k.error');
      });
    }
  }

  InputDecoration _decoration({String? hint, bool error = false}) => InputDecoration(
        hintText: hint,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: error ? Colors.red : WebPalette.neutral300),
        ),
      );

  Widget _label(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 4, top: 10),
        child: Text(text, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppColors.slate700)),
      );

  Widget _lineCard(int index) {
    final line = _lines[index];
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: line.over ? WebPalette.danger50Xfff1f2 : Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: WebPalette.neutral200),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(line.materialCode, style: const TextStyle(fontWeight: FontWeight.w700, fontFamily: 'monospace', color: AppColors.slate900)),
        if (line.materialName.isNotEmpty) Text(line.materialName, style: const TextStyle(fontSize: 13, color: AppColors.slate700)),
        const SizedBox(height: 4),
        Text('$_k.remaining'.tr(args: {'n': _qty(line.remaining), 'unit': line.unit}),
            style: const TextStyle(fontSize: 12, color: AppColors.slate500)),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(
            child: TextField(
              key: Key('purchase_qty_${line.materialCode}'),
              controller: _qtyControllers[index],
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [MoneyInputFormatter(decimalDigits: 2)],
              decoration: _decoration(hint: '$_k.quantity'.tr(), error: line.over).copyWith(labelText: '$_k.quantity'.tr()),
              onChanged: (v) => setState(() => line.quantity = parseMoney(v)),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              key: Key('purchase_cost_${line.materialCode}'),
              keyboardType: TextInputType.number,
              inputFormatters: [MoneyInputFormatter()],
              decoration: _decoration(hint: '$_k.unit_cost'.tr()).copyWith(labelText: '$_k.unit_cost'.tr()),
              onChanged: (v) => setState(() => line.unitCost = parseMoney(v)),
            ),
          ),
        ]),
        if (line.over)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text('$_k.over'.tr(), style: const TextStyle(fontSize: 12, color: WebPalette.danger600Xb91c1c)),
          ),
        if (line.trackingMode == 'SERIAL') ...[
          const SizedBox(height: 8),
          TextField(
            key: Key('purchase_serials_${line.materialCode}'),
            decoration: _decoration(hint: '$_k.serials_hint'.tr(), error: line.serialsMissing),
            onChanged: (v) => setState(() => line.serialText = v),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text('$_k.serial_count'.tr(args: {'n': line.serials.length, 'total': _qty(line.quantity)}),
                style: TextStyle(fontSize: 11.5, color: line.serialsMissing ? WebPalette.danger600Xb91c1c : AppColors.slate500)),
          ),
        ],
        if (line.trackingMode == 'LOT') ...[
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
              child: TextField(
                decoration: _decoration(hint: '$_k.lot_no'.tr(), error: line.lotMissing),
                onChanged: (v) => setState(() => line.lotNo = v),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () async {
                  final picked = await showDatePicker(
                      context: context, initialDate: DateTime.now(), firstDate: DateTime(2020), lastDate: DateTime(2100));
                  if (picked == null) return;
                  setState(() => line.expiresOn =
                      '${picked.year}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}');
                },
                icon: const Icon(LucideIcons.calendar, size: 16),
                label: Text(line.expiresOn.isEmpty ? '$_k.expires_on'.tr() : line.expiresOn),
              ),
            ),
          ]),
        ],
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final order = widget.order;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Container(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.92),
        decoration: const BoxDecoration(
          color: WebPalette.neutral50,
          borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
        ),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 8, 6),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(color: WebPalette.success50Xecfdf5, borderRadius: BorderRadius.circular(8)),
                child: const Icon(LucideIcons.squarePlus, size: 18, color: WebPalette.success600X059669),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('$_k.sheet_title'.tr(args: {'code': order.orderCode}),
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.slate900)),
                  Text(order.title, style: const TextStyle(fontSize: 12, color: AppColors.slate500)),
                ]),
              ),
              IconButton(onPressed: _submitting ? null : () => Navigator.of(context).pop(), icon: const Icon(LucideIcons.x)),
            ]),
          ),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              children: [
                if (_error != null)
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(color: WebPalette.danger50Xfef2f2, borderRadius: BorderRadius.circular(8)),
                    child: Text(_error!, style: const TextStyle(color: WebPalette.danger600Xb91c1c, fontSize: 13)),
                  ),
                if (!order.approvalsComplete)
                  Container(
                    margin: const EdgeInsets.only(top: 8),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(color: WebPalette.primary50, borderRadius: BorderRadius.circular(8)),
                    child: Text('$_k.not_approved'.tr(args: {'code': order.orderCode}),
                        style: const TextStyle(color: WebPalette.warning800X92400e, fontSize: 13)),
                  ),
                _label('$_k.warehouse'.tr()),
                SearchableDropdownField<LedgerWarehouse>(
                  value: widget.workspace.warehouseByCode(_warehouseCode),
                  items: widget.workspace.warehouses,
                  itemLabel: (w) => '${w.code} — ${w.name}',
                  showClear: false,
                  onChanged: (w) => setState(() => _warehouseCode = w.code),
                ),
                _label('$_k.document_date'.tr()),
                OutlinedButton.icon(
                  onPressed: _pickDate,
                  icon: const Icon(LucideIcons.calendar, size: 16),
                  label: Text(_documentDate),
                ),
                _label('$_k.supplier'.tr()),
                TextField(
                  key: const Key('purchase_supplier'),
                  controller: _supplier,
                  maxLength: 255,
                  decoration: _decoration(hint: '$_k.supplier_hint'.tr()).copyWith(counterText: ''),
                  onChanged: (_) => setState(() {}),
                ),
                _label('$_k.invoice'.tr()),
                TextField(
                  controller: _invoice,
                  maxLength: 100,
                  decoration: _decoration().copyWith(counterText: ''),
                ),
                for (var i = 0; i < _lines.length; i++) _lineCard(i),
                _label('$_k.note'.tr()),
                TextField(controller: _note, minLines: 2, maxLines: 4, decoration: _decoration()),
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
              decoration: const BoxDecoration(color: Colors.white, border: Border(top: BorderSide(color: WebPalette.neutral200))),
              child: Row(children: [
                Expanded(
                  child: Text('$_k.total'.tr(args: {'amount': formatMoney(_total)}),
                      style: const TextStyle(fontSize: 13, color: AppColors.slate700)),
                ),
                FilledButton(
                  key: const Key('purchase_submit'),
                  onPressed: _invalid || _submitting ? null : _submit,
                  style: FilledButton.styleFrom(backgroundColor: WebPalette.success600X059669, foregroundColor: Colors.white),
                  child: Text(_submitting ? '$_k.submitting'.tr() : '$_k.submit'.tr()),
                ),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}
