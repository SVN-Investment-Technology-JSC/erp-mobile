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

/// Bố cục cột mặc định của người đăng nhập (`GET/PUT /quote-saved-layout/me`); [items] null khi chưa tải xong hoặc lỗi, rỗng
/// là chưa lưu.
class CrmQuoteSavedLayout extends ChangeNotifier {
  CrmQuoteSavedLayout({
    Future<List<CrmQuoteSavedLayoutItem>> Function()? fetch,
    Future<List<CrmQuoteSavedLayoutItem>> Function(List<CrmQuoteSavedLayoutItem> items)? save,
  }) : _fetch = fetch ?? CrmQuotesRepository.instance.getMySavedLayout,
       _save = save ?? CrmQuotesRepository.instance.saveMySavedLayout;

  final Future<List<CrmQuoteSavedLayoutItem>> Function() _fetch;
  final Future<List<CrmQuoteSavedLayoutItem>> Function(List<CrmQuoteSavedLayoutItem> items) _save;
  List<CrmQuoteSavedLayoutItem>? _items;
  Future<void>? _load;
  bool _saving = false;

  List<CrmQuoteSavedLayoutItem>? get items => _items;
  bool get saving => _saving;

  Future<void> load() => _load ??= () async {
    try {
      _items = await _fetch();
      notifyListeners();
    } catch (_) {
      _load = null;
    }
  }();

  /// Lưu (hoặc bỏ, khi rỗng) bố cục; trả câu lỗi (null là xong).
  Future<String?> save(List<CrmQuoteSavedLayoutItem> next) async {
    if (_saving) return null;
    _saving = true;
    notifyListeners();
    String? error;
    try {
      _items = await _save(next);
    } catch (e) {
      error = crmQuoteFormError(e, 'crm.quotes.columns.layout_error', crmErrorMessage);
    }
    _saving = false;
    notifyListeners();
    return error;
  }
}

/// Mục "Cột" của bảng dòng hàng (web `QuoteLineColumnsPanel`): MỘT danh sách mọi cột (cột chuẩn và cột thêm nhanh) theo đúng
/// thứ tự hiển thị ở thẻ dòng, xem trước, in; ↑ ↓ đổi vị trí, ô bật/tắt, thêm cột chèn sau cột chọn (mặc định cuối), đổi tên,
/// xoá, "Lưu dùng lại", "Lưu làm mặc định của tôi", "Khôi phục mặc định". Mỗi thao tác lưu ngay qua [apply] (trả báo giá
/// mới, null khi lỗi đã báo). Đóng khi bấm ra ngoài.
Future<void> showCrmQuoteColumnsSheet(
  BuildContext context, {
  required CrmQuoteDetail detail,
  required bool costHidden,
  required CrmQuoteSavedLayout saved,
  required CrmQuoteSavedColumns legacy,
  required Future<CrmQuoteDetail?> Function(Map<String, dynamic> patch) apply,
}) => showCrmSheet<void>(
  context,
  builder: (_) => _ColumnsSheet(detail: detail, costHidden: costHidden, saved: saved, legacy: legacy, apply: apply),
);

class _ColumnsSheet extends StatefulWidget {
  final CrmQuoteDetail detail;
  final bool costHidden;
  final CrmQuoteSavedLayout saved;
  final CrmQuoteSavedColumns legacy;
  final Future<CrmQuoteDetail?> Function(Map<String, dynamic> patch) apply;
  const _ColumnsSheet({
    required this.detail,
    required this.costHidden,
    required this.saved,
    required this.legacy,
    required this.apply,
  });

  @override
  State<_ColumnsSheet> createState() => _ColumnsSheetState();
}

class _ColumnsSheetState extends State<_ColumnsSheet> {
  late List<CrmQuoteLineColumn> _columns = widget.detail.version.form.lineColumns;
  late List<String> _hidden = widget.detail.version.form.hiddenLineColumns;
  late List<String> _order = widget.detail.version.form.lineColumnOrder;
  final TextEditingController _newName = TextEditingController();
  String? _addError;
  String? _after;
  bool _adding = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    widget.saved.addListener(_refresh);
    widget.legacy.addListener(_refresh);
    widget.saved.load();
    widget.legacy.load();
  }

  @override
  void dispose() {
    widget.saved.removeListener(_refresh);
    widget.legacy.removeListener(_refresh);
    _newName.dispose();
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  bool get _layoutLoaded => widget.saved.items != null && widget.legacy.columns != null;

  /// Tên (đã gấp) các cột thêm nhanh đang tick: theo bố cục đã lưu, chưa có thì theo cột "Lưu dùng lại" kiểu cũ.
  Set<String> get _ticked {
    final layout = widget.saved.items ?? const <CrmQuoteSavedLayoutItem>[];
    if (layout.isNotEmpty)
      return {
        for (final i in layout)
          if (!i.isStd) crmFoldExtraLabel(i.label),
      };
    return {for (final c in widget.legacy.columns ?? const <CrmQuoteSavedColumn>[]) crmFoldExtraLabel(c.label)};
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
        _order = next.version.form.lineColumnOrder;
      }
    });
    return next != null;
  }

  Future<void> _saveLayout(Set<String> names, {List<CrmQuoteLineColumn>? columns, String? done}) async {
    final problem = await widget.saved.save(crmBuildSavedLayout(_order, columns ?? _columns, _hidden, names));
    if (!mounted) return;
    if (problem != null || done != null) showCrmSnack(context, problem ?? done!, error: problem != null);
  }

  Future<void> _add() async {
    final label = _newName.text.replaceAll(RegExp(r'\s+'), ' ').trim();
    final problem = _columns.length >= kCrmLineColumnsMax
        ? 'crm.quotes.columns.full'.tr(args: {'max': kCrmLineColumnsMax})
        : crmCheckColumnLabel(label, _columns);
    if (problem != null) return setState(() => _addError = problem);
    setState(() => _addError = null);
    final id = crmNewColumnId();
    // Cột mới chèn ngay sau cột chọn (mặc định cuối bảng); dời đi chỗ khác bằng ↑ ↓.
    final order = _after != null && _order.contains(_after) ? crmMoveBefore(_order, id, null, _after) : [..._order, id];
    final ok = await _run({
      'lineColumns': [
        ...crmColumnsSave(_columns),
        {'id': id, 'label': label, 'type': 'TEXT', 'visible': true},
      ],
      'lineColumnOrder': order,
    });
    if (ok) {
      _newName.clear();
      if (mounted) setState(() => _adding = false);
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
    final wasTicked = _ticked.contains(crmFoldExtraLabel(column.label));
    final renamed = [for (final c in _columns) c.id == column.id ? c.copyWith(label: label) : c];
    if (await _run({'lineColumns': crmColumnsSave(renamed)}) && wasTicked) {
      // Cột đã tick thì bố cục đã lưu đổi tên theo.
      final names = {..._ticked}
        ..remove(crmFoldExtraLabel(column.label))
        ..add(crmFoldExtraLabel(label));
      await _saveLayout(names, columns: renamed);
    }
  }

  Future<void> _remove(CrmQuoteLineColumn column) async {
    final ok = await showCrmConfirm(
      context,
      title: 'crm.quotes.columns.remove_title'.tr(args: {'name': column.label}),
      message: 'crm.quotes.columns.remove_message'.tr(),
      confirmLabel: 'crm.quotes.remove'.tr(),
      danger: true,
    );
    if (ok) await _run({'lineColumns': crmColumnsSave(_columns.where((c) => c.id != column.id).toList())});
  }

  Future<void> _setVisible(CrmColumnRow row, bool on) {
    if (row.fixed) return Future.value();
    final column = row.column;
    if (column != null) {
      return _run({
        'lineColumns': crmColumnsSave([for (final c in _columns) c.id == column.id ? c.copyWith(visible: on) : c]),
      });
    }
    return _run({
      'hiddenLineColumns': on
          ? _hidden.where((k) => k != row.id).toList()
          : crmNormalizeHiddenLineColumns([..._hidden, row.id]),
    });
  }

  Future<void> _toggleTick(CrmQuoteLineColumn column, bool on) {
    final names = {..._ticked};
    on ? names.add(crmFoldExtraLabel(column.label)) : names.remove(crmFoldExtraLabel(column.label));
    return _saveLayout(names);
  }

  Future<void> _reset() async {
    final ok = await _run({
      'hiddenLineColumns': <String>[],
      'lineColumnOrder': null,
      'lineColumns': crmColumnsSave([for (final c in _columns) c.copyWith(visible: true)]),
    });
    if (ok && mounted) showCrmSnack(context, 'crm.quotes.columns.reset_done'.tr());
  }

  Widget _row(CrmColumnRow row, List<String> shown, int index) {
    final column = row.column;
    final ticked = column != null && _ticked.contains(crmFoldExtraLabel(column.label));
    final canTick = _layoutLoaded && !widget.saved.saving && !_busy;
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.fromLTRB(4, 2, 0, 2),
      decoration: BoxDecoration(
        border: Border.all(color: _after == row.token && _adding ? CrmColors.link : CrmColors.border),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Checkbox(
                value: row.visible,
                visualDensity: VisualDensity.compact,
                onChanged: row.fixed || _busy ? null : (v) => _setVisible(row, v ?? false),
              ),
              Expanded(
                child: InkWell(
                  onTap: column == null || _busy ? null : () => _rename(column),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      row.label,
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: row.visible ? CrmColors.text : CrmColors.faint,
                        decoration: row.visible ? null : TextDecoration.lineThrough,
                      ),
                    ),
                  ),
                ),
              ),
              IconButton(
                tooltip: 'crm.quotes.extra.move_up'.tr(),
                visualDensity: VisualDensity.compact,
                onPressed: _busy || index == 0
                    ? null
                    : () => _run({'lineColumnOrder': crmMoveToken(_order, shown, row.token, -1)}),
                icon: const Icon(Icons.arrow_upward_rounded, size: 20, color: CrmColors.muted),
              ),
              IconButton(
                tooltip: 'crm.quotes.extra.move_down'.tr(),
                visualDensity: VisualDensity.compact,
                onPressed: _busy || index == shown.length - 1
                    ? null
                    : () => _run({'lineColumnOrder': crmMoveToken(_order, shown, row.token, 1)}),
                icon: const Icon(Icons.arrow_downward_rounded, size: 20, color: CrmColors.muted),
              ),
              if (column != null)
                PopupMenuButton<String>(
                  enabled: !_busy,
                  icon: const Icon(Icons.more_vert_rounded, color: CrmColors.muted),
                  onSelected: (a) => a == 'rename' ? _rename(column) : _remove(column),
                  itemBuilder: (_) => [
                    PopupMenuItem(value: 'rename', child: Text('crm.quotes.columns.rename'.tr())),
                    PopupMenuItem(
                      value: 'remove',
                      child: Text('crm.quotes.remove'.tr(), style: const TextStyle(color: CrmColors.danger)),
                    ),
                  ],
                )
              else
                const SizedBox(width: 12),
            ],
          ),
          if (column != null)
            InkWell(
              onTap: canTick ? () => _toggleTick(column, !ticked) : null,
              child: Padding(
                padding: const EdgeInsets.only(left: 4, bottom: 2),
                child: Row(
                  children: [
                    SizedBox(
                      width: 28,
                      height: 28,
                      child: Checkbox(
                        value: ticked,
                        visualDensity: VisualDensity.compact,
                        onChanged: canTick ? (v) => _toggleTick(column, v ?? false) : null,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'crm.quotes.extra.saved.label'.tr(),
                      style: TextStyle(fontSize: 13, color: canTick ? CrmColors.body : CrmColors.faint),
                    ),
                    if (!_layoutLoaded) ...[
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
            ),
          Align(
            alignment: Alignment.centerRight,
            child: _adding
                ? const SizedBox.shrink()
                : TextButton(
                    onPressed: _busy || _columns.length >= kCrmLineColumnsMax
                        ? null
                        : () => setState(() {
                            _after = row.token;
                            _adding = true;
                          }),
                    child: Text('crm.quotes.columns.insert_after'.tr(), style: const TextStyle(fontSize: 12)),
                  ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final rows = crmColumnRows(_order, _columns, _hidden, costHidden: widget.costHidden);
    final shown = [for (final r in rows) r.token];
    final full = _columns.length >= kCrmLineColumnsMax;
    final hasSaved = (widget.saved.items ?? const []).isNotEmpty;
    CrmColumnRow? after;
    for (final r in rows) {
      if (r.token == _after) after = r;
    }
    return CrmFormSheet(
      title: 'crm.quotes.columns.title'.tr(),
      subtitle: 'crm.quotes.columns.subtitle'.tr(),
      submitLabel: 'crm.common.close'.tr(),
      hideCancel: true,
      submitting: _busy,
      onSubmit: () => Navigator.pop(context),
      children: [
        for (var i = 0; i < rows.length; i++) _row(rows[i], shown, i),
        if (_adding)
          CrmField(
            label: 'crm.quotes.columns.add_after'.tr(args: {'name': after?.label ?? 'crm.quotes.columns.end'.tr()}),
            error: _addError,
            hint: full ? 'crm.quotes.columns.full'.tr(args: {'max': kCrmLineColumnsMax}) : null,
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _newName,
                    autofocus: true,
                    enabled: !full && !_busy,
                    maxLength: kCrmLineColumnLabelMax,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _add(),
                    decoration: crmInputDecoration(hint: 'crm.quotes.columns.add_hint'.tr()).copyWith(counterText: ''),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(onPressed: full || _busy ? null : _add, child: Text('crm.quotes.columns.add'.tr())),
                IconButton(
                  onPressed: () => setState(() {
                    _adding = false;
                    _addError = null;
                    _newName.clear();
                  }),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
          )
        else
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: full || _busy
                  ? null
                  : () => setState(() {
                      _after = null;
                      _adding = true;
                    }),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: Text('crm.quotes.columns.add_label'.tr()),
            ),
          ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            OutlinedButton(onPressed: _busy ? null : _reset, child: Text('crm.quotes.columns.reset'.tr())),
            OutlinedButton(
              onPressed: !_layoutLoaded || _busy || widget.saved.saving
                  ? null
                  : () => _saveLayout(_ticked, done: 'crm.quotes.columns.layout_saved'.tr()),
              child: Text('crm.quotes.columns.save_layout'.tr()),
            ),
            if (hasSaved)
              TextButton(
                onPressed: _busy || widget.saved.saving
                    ? null
                    : () async {
                        final problem = await widget.saved.save(const []);
                        if (!context.mounted) return;
                        showCrmSnack(
                          context,
                          problem ?? 'crm.quotes.columns.layout_cleared'.tr(),
                          error: problem != null,
                        );
                      },
                child: Text('crm.quotes.columns.clear_layout'.tr()),
              ),
          ],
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
