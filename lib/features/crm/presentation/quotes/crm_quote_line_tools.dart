import 'package:flutter/material.dart';
import '../../../../core/i18n/app_i18n.dart';
import '../../../../core/utils/money_input_formatter.dart';
import '../../data/quotes/crm_quotes_repository.dart';
import '../../domain/quotes/crm_quote_models.dart';
import '../common/crm_dialogs.dart';
import '../common/crm_ui.dart';
import '../utils/crm_scope.dart';
import 'crm_quote_extra_logic.dart';
import 'crm_quote_form_parts.dart';
import 'crm_quote_line_extras_logic.dart';
import 'crm_quote_logic.dart';

/// Cột "Lưu dùng lại" của người đăng nhập (`GET/PUT /quote-saved-columns/me`); [columns] null khi chưa tải xong hoặc lỗi.
class CrmQuoteSavedColumns extends ChangeNotifier {
  CrmQuoteSavedColumns({
    Future<List<CrmQuoteSavedColumn>> Function()? fetch,
    Future<List<CrmQuoteSavedColumn>> Function(List<CrmQuoteSavedColumn> columns)? save,
  }) : _fetch = fetch ?? CrmQuotesRepository.instance.getMySavedColumns,
       _save = save ?? CrmQuotesRepository.instance.saveMySavedColumns;

  final Future<List<CrmQuoteSavedColumn>> Function() _fetch;
  final Future<List<CrmQuoteSavedColumn>> Function(List<CrmQuoteSavedColumn> columns) _save;
  List<CrmQuoteSavedColumn>? _columns;
  Future<void>? _load;
  bool _saving = false;

  List<CrmQuoteSavedColumn>? get columns => _columns;
  bool get saving => _saving;

  Future<void> load() => _load ??= () async {
    try {
      _columns = await _fetch();
      notifyListeners();
    } catch (_) {
      _load = null;
    }
  }();

  /// Tick / bỏ tick một cột; trả câu lỗi (null là xong).
  Future<String?> toggle(CrmQuoteLineColumn column, bool on) async {
    final current = _columns;
    if (current == null || _saving) return null;
    final next = crmSavedColumnsAfterToggle(current, column, on);
    if (next.error != null) return next.error;
    _saving = true;
    notifyListeners();
    String? error;
    try {
      _columns = await _save(next.next);
    } catch (e) {
      error = crmQuoteFormError(e, 'crm.quotes.columns.saved_error', crmErrorMessage);
    }
    _saving = false;
    notifyListeners();
    return error;
  }
}

/// Dòng tự do đã nhớ (`GET/PUT /quote-saved-items/me`); [items] null khi chưa tải xong hoặc lỗi.
class CrmQuoteSavedItems extends ChangeNotifier {
  CrmQuoteSavedItems({
    Future<List<CrmQuoteSavedItem>> Function()? fetch,
    Future<List<CrmQuoteSavedItem>> Function(List<CrmQuoteSavedItem> items)? save,
  }) : _fetch = fetch ?? CrmQuotesRepository.instance.getMySavedItems,
       _save = save ?? CrmQuotesRepository.instance.saveMySavedItems;

  final Future<List<CrmQuoteSavedItem>> Function() _fetch;
  final Future<List<CrmQuoteSavedItem>> Function(List<CrmQuoteSavedItem> items) _save;
  List<CrmQuoteSavedItem>? _items;
  Future<void>? _load;

  List<CrmQuoteSavedItem>? get items => _items;

  Future<void> load() => _load ??= () async {
    try {
      _items = await _fetch();
      notifyListeners();
    } catch (_) {
      _load = null;
    }
  }();

  Future<String?> _put(List<CrmQuoteSavedItem> next) async {
    try {
      _items = await _save(next);
      notifyListeners();
      return null;
    } catch (e) {
      return crmQuoteFormError(e, 'crm.quotes.free.saved_error', crmErrorMessage);
    }
  }

  /// Nhớ (thêm hoặc cập nhật theo tên + ĐVT) một dòng; trả câu lỗi.
  Future<String?> remember(CrmQuoteSavedItem item) async {
    await load();
    final current = _items;
    if (current == null) return 'crm.quotes.free.saved_load_error'.tr();
    return _put(crmRememberItem(current, item));
  }

  /// Bỏ một dòng khỏi gợi ý; trả câu lỗi.
  Future<String?> forget(CrmQuoteSavedItem item) async {
    final current = _items;
    if (current == null) return null;
    return _put(crmForgetItem(current, item));
  }
}

// --- Mục "Cột" ------------------------------------------------------------------------------------------------------

/// Mục "Cột" của bảng dòng hàng (web `QuoteLineColumnsPanel`): bật/tắt cột có sẵn theo báo giá; thêm, đổi tên, ẩn/hiện,
/// đổi thứ tự, xoá cột thêm nhanh và "Lưu dùng lại" theo tài khoản. Mỗi thao tác lưu ngay qua [apply] (trả báo giá mới,
/// null khi lỗi đã báo). Đóng khi bấm ra ngoài.
Future<void> showCrmQuoteColumnsSheet(
  BuildContext context, {
  required CrmQuoteDetail detail,
  required bool costHidden,
  required CrmQuoteSavedColumns saved,
  required Future<CrmQuoteDetail?> Function(Map<String, dynamic> patch) apply,
}) => showCrmSheet<void>(
  context,
  builder: (_) => _ColumnsSheet(detail: detail, costHidden: costHidden, saved: saved, apply: apply),
);

class _ColumnsSheet extends StatefulWidget {
  final CrmQuoteDetail detail;
  final bool costHidden;
  final CrmQuoteSavedColumns saved;
  final Future<CrmQuoteDetail?> Function(Map<String, dynamic> patch) apply;
  const _ColumnsSheet({required this.detail, required this.costHidden, required this.saved, required this.apply});

  @override
  State<_ColumnsSheet> createState() => _ColumnsSheetState();
}

class _ColumnsSheetState extends State<_ColumnsSheet> {
  late List<CrmQuoteLineColumn> _columns = widget.detail.version.form.lineColumns;
  late List<String> _hidden = widget.detail.version.form.hiddenLineColumns;
  final TextEditingController _newName = TextEditingController();
  String? _addError;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    widget.saved.addListener(_refresh);
    widget.saved.load();
  }

  @override
  void dispose() {
    widget.saved.removeListener(_refresh);
    _newName.dispose();
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  Future<bool> _run(Map<String, dynamic> patch) async {
    setState(() => _busy = true);
    final next = await widget.apply(patch);
    if (!mounted) return next != null;
    setState(() {
      _busy = false;
      if (next != null) {
        _columns = next.version.form.lineColumns;
        _hidden = next.version.form.hiddenLineColumns;
      }
    });
    return next != null;
  }

  Future<void> _setColumns(List<CrmQuoteLineColumn> next) => _run({'lineColumns': crmColumnsSave(next)});

  Future<void> _add() async {
    final label = _newName.text.replaceAll(RegExp(r'\s+'), ' ').trim();
    final problem = _columns.length >= kCrmLineColumnsMax
        ? 'crm.quotes.columns.full'.tr(args: {'max': kCrmLineColumnsMax})
        : crmCheckColumnLabel(label, _columns);
    if (problem != null) return setState(() => _addError = problem);
    setState(() => _addError = null);
    if (await _run({
      'lineColumns': [...crmColumnsSave(_columns), {'label': label, 'type': 'TEXT', 'visible': true}],
    })) {
      _newName.clear();
    }
  }

  Future<void> _rename(CrmQuoteLineColumn column) async {
    final ctrl = TextEditingController(text: column.label);
    String? error;
    final label = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialog) => AlertDialog(
          backgroundColor: Colors.white,
          title: Text('crm.quotes.columns.rename'.tr()),
          content: TextField(
            controller: ctrl,
            autofocus: true,
            maxLength: kCrmLineColumnLabelMax,
            decoration: crmInputDecoration(errorText: error).copyWith(counterText: ''),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: Text('crm.common.cancel'.tr())),
            FilledButton(
              onPressed: () {
                final problem = crmCheckColumnLabel(ctrl.text, _columns, column.id);
                if (problem != null) return setDialog(() => error = problem);
                Navigator.pop(ctx, ctrl.text.replaceAll(RegExp(r'\s+'), ' ').trim());
              },
              child: Text('crm.common.save'.tr()),
            ),
          ],
        ),
      ),
    );
    ctrl.dispose();
    if (label == null || label == column.label) return;
    await _setColumns([for (final c in _columns) c.id == column.id ? c.copyWith(label: label) : c]);
  }

  Future<void> _remove(CrmQuoteLineColumn column) async {
    final ok = await showCrmConfirm(
      context,
      title: 'crm.quotes.columns.remove_title'.tr(args: {'name': column.label}),
      message: 'crm.quotes.columns.remove_message'.tr(),
      confirmLabel: 'crm.quotes.remove'.tr(),
      danger: true,
    );
    if (ok) await _setColumns(_columns.where((c) => c.id != column.id).toList());
  }

  Future<void> _move(int index, int delta) async {
    final target = index + delta;
    if (target < 0 || target >= _columns.length) return;
    final next = [..._columns];
    final item = next.removeAt(index);
    next.insert(target, item);
    await _setColumns(next);
  }

  Future<void> _toggleSaved(CrmQuoteLineColumn column, bool on) async {
    final problem = await widget.saved.toggle(column, on);
    if (!mounted) return;
    showCrmSnack(
      context,
      problem ?? (on ? 'crm.quotes.extra.saved.done' : 'crm.quotes.extra.saved.removed').tr(),
      error: problem != null,
    );
  }

  Widget _columnTile(int index) {
    final c = _columns[index];
    final savedList = widget.saved.columns;
    final savedOn = crmIsSavedColumn(savedList, c.label);
    final canSave = savedList != null && !widget.saved.saving && !_busy;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(10, 4, 0, 4),
      decoration: BoxDecoration(border: Border.all(color: CrmColors.border), borderRadius: BorderRadius.circular(10)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: _busy ? null : () => _rename(c),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      c.label,
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: c.visible ? CrmColors.text : CrmColors.faint,
                        decoration: c.visible ? null : TextDecoration.lineThrough,
                      ),
                    ),
                  ),
                ),
              ),
              IconButton(
                tooltip: (c.visible ? 'crm.quotes.columns.hide' : 'crm.quotes.columns.show').tr(),
                onPressed: _busy
                    ? null
                    : () => _setColumns([for (final x in _columns) x.id == c.id ? x.copyWith(visible: !x.visible) : x]),
                icon: Icon(
                  c.visible ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                  color: CrmColors.muted,
                ),
              ),
              PopupMenuButton<String>(
                enabled: !_busy,
                icon: const Icon(Icons.more_vert_rounded, color: CrmColors.muted),
                onSelected: (a) => switch (a) {
                  'rename' => _rename(c),
                  'up' => _move(index, -1),
                  'down' => _move(index, 1),
                  _ => _remove(c),
                },
                itemBuilder: (_) => [
                  PopupMenuItem(value: 'rename', child: Text('crm.quotes.columns.rename'.tr())),
                  PopupMenuItem(value: 'up', enabled: index > 0, child: Text('crm.quotes.extra.move_up'.tr())),
                  PopupMenuItem(
                    value: 'down',
                    enabled: index < _columns.length - 1,
                    child: Text('crm.quotes.extra.move_down'.tr()),
                  ),
                  PopupMenuItem(
                    value: 'remove',
                    child: Text('crm.quotes.remove'.tr(), style: const TextStyle(color: CrmColors.danger)),
                  ),
                ],
              ),
            ],
          ),
          InkWell(
            onTap: canSave ? () => _toggleSaved(c, !savedOn) : null,
            child: Row(
              children: [
                SizedBox(
                  width: 28,
                  height: 28,
                  child: Checkbox(
                    value: savedOn,
                    visualDensity: VisualDensity.compact,
                    onChanged: canSave ? (v) => _toggleSaved(c, v ?? false) : null,
                  ),
                ),
                const SizedBox(width: 4),
                Text(
                  'crm.quotes.extra.saved.label'.tr(),
                  style: TextStyle(fontSize: 13, color: canSave ? CrmColors.body : CrmColors.faint),
                ),
                if (savedList == null) ...[
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      'crm.quotes.extra.saved.loading'.tr(),
                      style: const TextStyle(fontSize: 11.5, color: CrmColors.faint),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final keys = crmStandardColumnKeys(costHidden: widget.costHidden);
    final full = _columns.length >= kCrmLineColumnsMax;
    return CrmFormSheet(
      title: 'crm.quotes.columns.title'.tr(),
      subtitle: 'crm.quotes.columns.subtitle'.tr(),
      submitLabel: 'crm.common.close'.tr(),
      hideCancel: true,
      submitting: _busy,
      onSubmit: () => Navigator.pop(context),
      children: [
        CrmSectionTitle('crm.quotes.columns.standard_title'.tr()),
        Text('crm.quotes.columns.standard_hint'.tr(), style: const TextStyle(fontSize: 12, color: CrmColors.muted)),
        for (final key in keys)
          SwitchListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: Text(crmStandardColumnLabel(key), style: const TextStyle(fontSize: 14)),
            value: !_hidden.contains(key),
            onChanged: _busy
                ? null
                : (on) => _run({
                    'hiddenLineColumns': on
                        ? _hidden.where((k) => k != key).toList()
                        : crmNormalizeHiddenLineColumns([..._hidden, key]),
                  }),
          ),
        const SizedBox(height: 8),
        CrmSectionTitle('crm.quotes.columns.extra_title'.tr()),
        if (_columns.isEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text('crm.quotes.columns.empty'.tr(), style: const TextStyle(fontSize: 12.5, color: CrmColors.muted)),
          ),
        for (var i = 0; i < _columns.length; i++) _columnTile(i),
        CrmField(
          label: 'crm.quotes.columns.add_label'.tr(),
          error: _addError,
          hint: full ? 'crm.quotes.columns.full'.tr(args: {'max': kCrmLineColumnsMax}) : null,
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _newName,
                  enabled: !full && !_busy,
                  maxLength: kCrmLineColumnLabelMax,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _add(),
                  decoration: crmInputDecoration(hint: 'crm.quotes.columns.add_hint'.tr()).copyWith(counterText: ''),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.icon(
                onPressed: full || _busy ? null : _add,
                icon: const Icon(Icons.add_rounded, size: 18),
                label: Text('crm.quotes.columns.add'.tr()),
              ),
            ],
          ),
        ),
        Text('crm.quotes.extra.saved.only_mine'.tr(), style: const TextStyle(fontSize: 12, color: CrmColors.muted)),
      ],
    );
  }
}

// --- Sửa ô cột thêm nhanh của một dòng ------------------------------------------------------------------------------

/// Sửa giá trị các cột thêm nhanh của một dòng (web `QuoteLineCell`, trên mobile gộp vào một sheet). [save] nhận phần
/// `lineCells` của dòng (chỉ ô đã đổi) và trả true khi lưu xong.
Future<void> showCrmQuoteCellsSheet(
  BuildContext context, {
  required CrmQuoteLine line,
  required List<CrmQuoteLineColumn> columns,
  required Future<bool> Function(Map<String, Object?> cells) save,
}) => showCrmSheet<void>(context, builder: (_) => _CellsSheet(line: line, columns: columns, save: save));

class _CellsSheet extends StatefulWidget {
  final CrmQuoteLine line;
  final List<CrmQuoteLineColumn> columns;
  final Future<bool> Function(Map<String, Object?> cells) save;
  const _CellsSheet({required this.line, required this.columns, required this.save});

  @override
  State<_CellsSheet> createState() => _CellsSheetState();
}

class _CellsSheetState extends State<_CellsSheet> {
  late final Map<String, String> _texts = {
    for (final c in widget.columns) c.id: crmCellEditText(c, widget.line.extraValues[c.id]),
  };
  String? _error;
  bool _saving = false;

  Future<void> _submit() async {
    final built = crmChangedCells(widget.line, widget.columns, _texts);
    if (built.error != null) return setState(() => _error = built.error);
    if (built.cells.isEmpty) return Navigator.pop(context);
    setState(() {
      _error = null;
      _saving = true;
    });
    final done = await widget.save(built.cells);
    if (!mounted) return;
    setState(() => _saving = false);
    if (done) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final l = widget.line;
    return CrmFormSheet(
      title: 'crm.quotes.columns.cells_title'.tr(args: {'no': l.lineNo}),
      subtitle: l.materialName,
      submitting: _saving,
      error: _error,
      onSubmit: _submit,
      children: [
        for (final c in widget.columns)
          CrmField(
            label: c.visible ? c.label : '${c.label} (${'crm.quotes.columns.hidden'.tr()})',
            child: switch (c.type) {
              'DATE' => CrmQuoteDateField(value: _texts[c.id]!, onChanged: (d) => setState(() => _texts[c.id] = d)),
              'NUMBER' || 'MONEY' => CrmQuoteInput(
                value: _texts[c.id]!,
                money: true,
                moneyDecimals: 4,
                allowNegative: true,
                maxLength: 30,
                onChanged: (t) => _texts[c.id] = t,
              ),
              _ => CrmQuoteInput(
                value: _texts[c.id]!,
                maxLength: kCrmLineColumnValueMax,
                maxLines: 4,
                onChanged: (t) => _texts[c.id] = t,
              ),
            },
          ),
      ],
    );
  }
}

// --- Dòng tự do -----------------------------------------------------------------------------------------------------

/// Thêm dòng tự do (web `QuoteFreeLineRow`): tên, ĐVT, số lượng, đơn giá, VAT, không cần có trong danh mục Kho. Gõ đúng tên
/// đã nhớ thì tự điền ĐVT, đơn giá, VAT; tick "Nhớ" để gợi ý lại (chỉ của người dùng). [add] trả câu lỗi (null là đã thêm).
Future<void> showCrmFreeLineSheet(
  BuildContext context, {
  required bool taxByOrder,
  required CrmQuoteSavedItems saved,
  required Future<String?> Function(Map<String, dynamic> line) add,
}) => showCrmSheet<void>(context, builder: (_) => _FreeLineSheet(taxByOrder: taxByOrder, saved: saved, add: add));

class _FreeLineSheet extends StatefulWidget {
  final bool taxByOrder;
  final CrmQuoteSavedItems saved;
  final Future<String?> Function(Map<String, dynamic> line) add;
  const _FreeLineSheet({required this.taxByOrder, required this.saved, required this.add});

  @override
  State<_FreeLineSheet> createState() => _FreeLineSheetState();
}

class _FreeLineSheetState extends State<_FreeLineSheet> {
  CrmFreeLineText _text = const CrmFreeLineText();
  final TextEditingController _name = TextEditingController();
  final FocusNode _nameFocus = FocusNode();
  bool _remember = false;
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    widget.saved.addListener(_refresh);
    widget.saved.load();
  }

  @override
  void dispose() {
    widget.saved.removeListener(_refresh);
    _name.dispose();
    _nameFocus.dispose();
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  void _changeName(String name) {
    final found = crmMatchSavedItem(widget.saved.items, name);
    setState(() {
      _text = _text.copyWith(name: name);
      if (found != null) {
        _text = crmFillFromSaved(_text, found, taxByOrder: widget.taxByOrder);
        _remember = true;
      }
    });
  }

  Future<void> _submit() async {
    final built = crmBuildFreeLine(_text, taxByOrder: widget.taxByOrder);
    if (built.error != null) return setState(() => _error = built.error);
    setState(() {
      _error = null;
      _saving = true;
    });
    final line = built.line!;
    final failure = await widget.add(line);
    if (!mounted) return;
    if (failure != null) {
      return setState(() {
        _saving = false;
        _error = failure;
      });
    }
    if (_remember) {
      final problem = await widget.saved.remember(
        CrmQuoteSavedItem(
          name: line['freeName'] as String,
          unit: line['unit'] as String,
          unitPrice: (line['overrideUnitPrice'] as num).toDouble(),
          vatRate: (line['overrideVatRate'] as num?)?.toDouble(),
        ),
      );
      if (problem != null && mounted) showCrmSnack(context, problem, error: true);
    }
    if (mounted) Navigator.pop(context);
  }

  Widget _nameField() => RawAutocomplete<CrmQuoteSavedItem>(
    textEditingController: _name,
    focusNode: _nameFocus,
    displayStringForOption: (i) => i.name,
    optionsBuilder: (value) {
      final typed = crmFoldExtraLabel(value.text);
      final items = widget.saved.items ?? const <CrmQuoteSavedItem>[];
      return items.where((i) => typed.isEmpty || crmFoldExtraLabel(i.name).contains(typed)).take(8);
    },
    onSelected: (i) => _changeName(i.name),
    fieldViewBuilder: (context, controller, focusNode, onSubmitted) => TextField(
      controller: controller,
      focusNode: focusNode,
      autofocus: true,
      maxLength: kCrmFreeLineNameMax,
      onChanged: _changeName,
      onTapOutside: (_) => focusNode.unfocus(),
      style: const TextStyle(fontSize: 14),
      decoration: crmInputDecoration(hint: 'crm.quotes.free.name_hint'.tr()).copyWith(counterText: ''),
    ),
    optionsViewBuilder: (context, onSelected, options) => Align(
      alignment: Alignment.topLeft,
      child: Material(
        elevation: 4,
        borderRadius: BorderRadius.circular(8),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 240, maxWidth: 340),
          child: ListView(
            padding: const EdgeInsets.symmetric(vertical: 4),
            shrinkWrap: true,
            children: [
              for (final i in options)
                ListTile(
                  dense: true,
                  title: Text(i.name),
                  subtitle: Text('${i.unit} · ${formatMoney(i.unitPrice, decimalDigits: 2)}'),
                  onTap: () => onSelected(i),
                ),
            ],
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final known = crmMatchSavedItem(widget.saved.items, _text.name);
    return CrmFormSheet(
      title: 'crm.quotes.free.title'.tr(),
      subtitle: 'crm.quotes.free.subtitle'.tr(),
      submitLabel: 'crm.quotes.free.add'.tr(),
      submitting: _saving,
      error: _error,
      onSubmit: _submit,
      children: [
        CrmField(label: 'crm.quotes.free.name'.tr(), required: true, child: _nameField()),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: CrmField(
                label: 'crm.quotes.lines.unit'.tr(),
                required: true,
                child: CrmQuoteInput(
                  value: _text.unit,
                  maxLength: 50,
                  hint: 'crm.quotes.free.unit_hint'.tr(),
                  onChanged: (t) => _text = _text.copyWith(unit: t),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: CrmField(
                label: 'crm.quotes.lines.qty_label'.tr(),
                required: true,
                child: CrmQuoteInput(
                  value: _text.quantity,
                  number: true,
                  onChanged: (t) => _text = _text.copyWith(quantity: t),
                ),
              ),
            ),
          ],
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 3,
              child: CrmField(
                label: 'crm.quotes.free.price'.tr(),
                required: true,
                child: CrmQuoteInput(
                  value: _text.price,
                  money: true,
                  hint: '0',
                  onChanged: (t) => _text = _text.copyWith(price: t),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 2,
              child: CrmField(
                label: 'crm.quotes.lines.vat_rate'.tr(),
                child: CrmQuoteInput(
                  value: widget.taxByOrder ? '' : _text.vat,
                  number: true,
                  enabled: !widget.taxByOrder,
                  hint: (widget.taxByOrder ? 'crm.quotes.free.vat_by_order' : 'crm.quotes.free.vat_default').tr(),
                  onChanged: (t) => _text = _text.copyWith(vat: t),
                ),
              ),
            ),
          ],
        ),
        Row(
          children: [
            Checkbox(value: _remember, onChanged: (v) => setState(() => _remember = v ?? false)),
            Expanded(
              child: GestureDetector(
                onTap: () => setState(() => _remember = !_remember),
                child: Text('crm.quotes.free.remember'.tr(), style: const TextStyle(fontSize: 13)),
              ),
            ),
            if (known != null)
              TextButton(
                onPressed: () async {
                  final problem = await widget.saved.forget(known);
                  if (!mounted) return;
                  if (problem != null) {
                    showCrmSnack(this.context, problem, error: true);
                  } else {
                    setState(() => _remember = false);
                  }
                },
                child: Text('crm.quotes.free.forget'.tr()),
              ),
          ],
        ),
      ],
    );
  }
}
