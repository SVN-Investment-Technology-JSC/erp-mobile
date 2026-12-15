import 'package:flutter/material.dart';
import '../../../../core/i18n/app_i18n.dart';
import '../../../../core/utils/money_input_formatter.dart';
import '../../data/quotes/crm_quotes_repository.dart';
import '../../domain/quotes/crm_quote_models.dart';
import '../../domain/quotes/crm_quote_support_models.dart';
import '../common/crm_dialogs.dart';
import '../common/crm_format.dart';
import '../common/crm_ui.dart';
import '../utils/crm_scope.dart';
import 'crm_quote_extra_logic.dart';
import 'crm_quote_form_parts.dart';
import 'crm_quote_logic.dart';

/// Trường thêm nhanh "Lưu dùng lại" của người đăng nhập (web `useMySavedFields`). [fields] null khi chưa tải xong hoặc
/// tải lỗi (không quyền, mạng...): khi đó khoá ô tick.
class CrmQuoteSavedFields extends ChangeNotifier {
  /// Đổi nguồn đọc, ghi (test); mặc định gọi `GET/PUT /quote-saved-fields/me`.
  CrmQuoteSavedFields({
    Future<List<CrmQuoteExtraField>> Function()? fetch,
    Future<List<CrmQuoteExtraField>> Function(List<Map<String, dynamic>> fields)? save,
  }) : _fetchFields = fetch ?? CrmQuotesRepository.instance.getMySavedFields,
       _saveFields = save ?? CrmQuotesRepository.instance.saveMySavedFields;

  final Future<List<CrmQuoteExtraField>> Function() _fetchFields;
  final Future<List<CrmQuoteExtraField>> Function(List<Map<String, dynamic>> fields) _saveFields;
  List<CrmQuoteExtraField>? _fields;
  Future<List<CrmQuoteExtraField>?>? _load;
  bool _saving = false;

  List<CrmQuoteExtraField>? get fields => _fields;
  bool get saving => _saving;

  /// Tải một lần (gọi lại trả cùng kết quả); null khi lỗi (không quyền, mạng...): khi đó khoá ô tick.
  Future<List<CrmQuoteExtraField>?> load() => _load ??= _fetch();

  Future<List<CrmQuoteExtraField>?> _fetch() async {
    try {
      _fields = await _fetchFields();
      notifyListeners();
    } catch (_) {
      _load = null; // lần mở sau thử lại
    }
    return _fields;
  }

  /// Tick ([on]) hoặc bỏ tick một hàng; báo kết quả bằng snack.
  Future<void> toggle(BuildContext context, CrmExtraRow row, bool on) async {
    final current = _fields;
    if (current == null || _saving) return;
    final next = crmSavedFieldsAfterToggle(current, row, on);
    if (next.error != null) {
      showCrmSnack(context, next.error!, error: true);
      return;
    }
    _saving = true;
    notifyListeners();
    try {
      _fields = await _saveFields(next.fields);
      if (context.mounted) {
        showCrmSnack(context, (on ? 'crm.quotes.extra.saved.done' : 'crm.quotes.extra.saved.removed').tr());
      }
    } catch (e) {
      if (context.mounted) {
        showCrmSnack(context, crmQuoteFormError(e, 'crm.quotes.extra.saved.error', crmErrorMessage), error: true);
      }
    }
    _saving = false;
    notifyListeners();
  }
}

/// Trường thêm nhanh ngay trong báo giá (web `ExtraFieldsEditor`, kiểu thêm hàng Excel): bấm "Thêm trường" là có thêm
/// một dòng Tên + Giá trị + Kiểu, sửa tại chỗ, đổi thứ tự, xoá. Gõ tên thì gợi ý tên đã dùng ở báo giá khác và tên trường
/// cấu hình sẵn; gõ đúng tên trường cấu hình sẵn thì giá trị chuyển vào trường đó.
class CrmQuoteExtraFieldsEditor extends StatefulWidget {
  final List<CrmExtraRow> rows;

  /// Trường cấu hình sẵn: gợi ý tên, và nhận giá trị khi tên trùng.
  final List<CrmCustomFieldDefinition> definitions;
  final Map<String, String> custom;

  /// Trường "Lưu dùng lại" của người dùng: có thì mỗi hàng có nút ghim; null thì không hiện.
  final CrmQuoteSavedFields? saved;

  /// [custom] khác null khi giá trị được chuyển sang trường cấu hình sẵn.
  final void Function(List<CrmExtraRow> rows, Map<String, String>? custom) onChanged;

  const CrmQuoteExtraFieldsEditor({
    super.key,
    required this.rows,
    required this.definitions,
    required this.custom,
    required this.onChanged,
    this.saved,
  });

  @override
  State<CrmQuoteExtraFieldsEditor> createState() => _CrmQuoteExtraFieldsEditorState();
}

class _CrmQuoteExtraFieldsEditorState extends State<CrmQuoteExtraFieldsEditor> {
  List<String> _used = const [];
  bool _loading = false;
  String? _focusKey;

  /// Gợi ý tên đã dùng: chỉ tải khi bắt đầu gõ tên (lần đầu); lỗi thì thôi, vẫn nhập tay được.
  void _loadSuggestions() {
    if (_loading) return;
    _loading = true;
    CrmQuotesRepository.instance
        .listExtraFieldLabels()
        .then((labels) {
          if (mounted) setState(() => _used = labels);
        })
        .catchError((Object _) {});
  }

  List<CrmExtraRow> get _rows => widget.rows;

  void _emit(List<CrmExtraRow> rows, [Map<String, String>? custom]) => widget.onChanged(rows, custom);

  void _patch(String key, CrmExtraRow Function(CrmExtraRow) change) =>
      _emit(_rows.map((r) => r.key == key ? change(r) : r).toList());

  void _add() {
    if (_rows.length >= kCrmExtraFieldsMax) return;
    final row = CrmExtraRow();
    setState(() => _focusKey = row.key);
    _emit([..._rows, row]);
  }

  void _move(int index, int delta) {
    final target = index + delta;
    if (target < 0 || target >= _rows.length) return;
    final next = [..._rows];
    final item = next.removeAt(index);
    next.insert(target, item);
    _emit(next);
  }

  /// Tên trùng trường cấu hình sẵn (dòng mới): chuyển giá trị sang trường đó, bỏ dòng này.
  void _settle(String key) {
    CrmExtraRow? row;
    for (final r in _rows) {
      if (r.key == key) row = r;
    }
    if (row == null || row.id.isNotEmpty) return;
    final definition = crmDefinitionNamed(widget.definitions, row.label);
    if (definition == null) return;
    final value = row.value.trim();
    final filled = (widget.custom[definition.id] ?? '').trim();
    _emit(
      _rows.where((r) => r.key != key).toList(),
      value.isNotEmpty && filled.isEmpty ? {...widget.custom, definition.id: value} : null,
    );
    showCrmSnack(context, 'crm.quotes.extra.moved'.tr(args: {'name': definition.name}));
  }

  List<String> _options(String key) {
    final taken = {
      for (final r in _rows)
        if (r.key != key) crmFoldExtraLabel(r.label),
    };
    final seen = <String>{};
    return [
      ..._used,
      ...crmActiveFields(widget.definitions).map((f) => f.name),
    ].where((n) => n.trim().isNotEmpty && !taken.contains(crmFoldExtraLabel(n)) && seen.add(crmFoldExtraLabel(n))).toList();
  }

  @override
  void initState() {
    super.initState();
    widget.saved?.addListener(_onSaved);
    widget.saved?.load();
  }

  @override
  void didUpdateWidget(covariant CrmQuoteExtraFieldsEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.saved != widget.saved) {
      oldWidget.saved?.removeListener(_onSaved);
      widget.saved?.addListener(_onSaved);
      widget.saved?.load();
    }
  }

  @override
  void dispose() {
    widget.saved?.removeListener(_onSaved);
    super.dispose();
  }

  void _onSaved() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    final full = rows.length >= kCrmExtraFieldsMax;
    final saved = widget.saved;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (rows.isNotEmpty) CrmSectionTitle('crm.quotes.extra.title'.tr()),
        for (var i = 0; i < rows.length; i++)
          _ExtraRowTile(
            key: ValueKey(rows[i].key),
            row: rows[i],
            index: i,
            count: rows.length,
            autofocus: rows[i].key == _focusKey,
            options: () => _options(rows[i].key),
            onFocus: _loadSuggestions,
            onBlur: () => _settle(rows[i].key),
            onChanged: (change) => _patch(rows[i].key, change),
            onMove: (delta) => _move(i, delta),
            onRemove: () => _emit(rows.where((r) => r.key != rows[i].key).toList()),
            pin: saved == null
                ? null
                : (
                    on: crmIsSavedRow(saved.fields, rows[i]),
                    enabled: saved.fields != null && !saved.saving && rows[i].label.trim().isNotEmpty,
                    toggle: (on) => saved.toggle(context, rows[i], on),
                  ),
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: full ? null : _add,
            icon: const Icon(Icons.add_rounded, size: 18),
            label: Text(
              full ? 'crm.quotes.extra.full'.tr(args: {'max': kCrmExtraFieldsMax}) : 'crm.quotes.extra.add'.tr(),
            ),
          ),
        ),
      ],
    );
  }
}

class _ExtraRowTile extends StatefulWidget {
  final CrmExtraRow row;
  final int index;
  final int count;
  final bool autofocus;
  final List<String> Function() options;
  final VoidCallback onFocus;
  final VoidCallback onBlur;
  final ValueChanged<CrmExtraRow Function(CrmExtraRow)> onChanged;
  final ValueChanged<int> onMove;
  final VoidCallback onRemove;

  /// Nút ghim "Lưu dùng lại"; null thì không hiện.
  final ({bool on, bool enabled, ValueChanged<bool> toggle})? pin;

  const _ExtraRowTile({
    super.key,
    required this.row,
    required this.index,
    required this.count,
    required this.autofocus,
    required this.options,
    required this.onFocus,
    required this.onBlur,
    required this.onChanged,
    required this.onMove,
    required this.onRemove,
    this.pin,
  });

  @override
  State<_ExtraRowTile> createState() => _ExtraRowTileState();
}

class _ExtraRowTileState extends State<_ExtraRowTile> {
  late final TextEditingController _label = TextEditingController(text: widget.row.label);
  final FocusNode _focus = FocusNode();
  bool _hadFocus = false;

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocus);
  }

  void _onFocus() {
    if (_focus.hasFocus) {
      _hadFocus = true;
      widget.onFocus();
    } else if (_hadFocus) {
      _hadFocus = false;
      widget.onBlur();
    }
  }

  @override
  void didUpdateWidget(covariant _ExtraRowTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.row.label != _label.text) _label.text = widget.row.label;
  }

  @override
  void dispose() {
    _focus.removeListener(_onFocus);
    _focus.dispose();
    _label.dispose();
    super.dispose();
  }

  Widget _labelField() => RawAutocomplete<String>(
    textEditingController: _label,
    focusNode: _focus,
    optionsBuilder: (value) {
      final typed = crmFoldExtraLabel(value.text);
      final all = widget.options();
      final matches = typed.isEmpty ? all : all.where((o) => crmFoldExtraLabel(o).contains(typed)).toList();
      return matches.where((o) => crmFoldExtraLabel(o) != typed).take(8);
    },
    onSelected: (picked) => widget.onChanged((r) => r.copyWith(label: picked)),
    fieldViewBuilder: (context, controller, focusNode, onSubmitted) => TextField(
      controller: controller,
      focusNode: focusNode,
      autofocus: widget.autofocus,
      maxLength: kCrmExtraLabelMax,
      textInputAction: TextInputAction.next,
      onChanged: (t) => widget.onChanged((r) => r.copyWith(label: t)),
      onTapOutside: (_) => focusNode.unfocus(),
      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
      decoration: crmInputDecoration(
        hint: 'crm.quotes.extra.label_hint'.tr(args: {'n': widget.index + 1}),
      ).copyWith(counterText: ''),
    ),
    optionsViewBuilder: (context, onSelected, options) => Align(
      alignment: Alignment.topLeft,
      child: Material(
        elevation: 4,
        borderRadius: BorderRadius.circular(8),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 220, maxWidth: 320),
          child: ListView(
            padding: const EdgeInsets.symmetric(vertical: 4),
            shrinkWrap: true,
            children: [
              for (final o in options)
                InkWell(
                  onTap: () => onSelected(o),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    child: Text(o, style: const TextStyle(fontSize: 14)),
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _typeButton() => PopupMenuButton<String>(
    tooltip: 'crm.quotes.extra.type_title'.tr(),
    initialValue: widget.row.type,
    onSelected: (type) {
      if (type != widget.row.type) widget.onChanged((r) => r.copyWith(type: type, value: ''));
    },
    itemBuilder: (_) => [
      for (final t in kCrmExtraFieldTypes) PopupMenuItem(value: t, child: Text(crmExtraTypeLabel(t))),
    ],
    child: Container(
      height: 40,
      padding: const EdgeInsets.only(left: 10, right: 4),
      decoration: BoxDecoration(
        border: Border.all(color: CrmColors.border),
        borderRadius: BorderRadius.circular(8),
        color: CrmColors.bg,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 84),
            child: Text(
              crmExtraTypeLabel(widget.row.type),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13, color: CrmColors.body),
            ),
          ),
          const Icon(Icons.arrow_drop_down_rounded, color: CrmColors.muted),
        ],
      ),
    ),
  );

  Widget _menu() => PopupMenuButton<String>(
    tooltip: 'crm.quotes.extra.more'.tr(),
    icon: const Icon(Icons.more_vert_rounded, color: CrmColors.muted),
    padding: EdgeInsets.zero,
    onSelected: (action) => switch (action) {
      'up' => widget.onMove(-1),
      'down' => widget.onMove(1),
      _ => widget.onRemove(),
    },
    itemBuilder: (_) => [
      PopupMenuItem(
        value: 'up',
        enabled: widget.index > 0,
        child: _menuItem(Icons.arrow_upward_rounded, 'crm.quotes.extra.move_up'.tr()),
      ),
      PopupMenuItem(
        value: 'down',
        enabled: widget.index < widget.count - 1,
        child: _menuItem(Icons.arrow_downward_rounded, 'crm.quotes.extra.move_down'.tr()),
      ),
      PopupMenuItem(
        value: 'remove',
        child: _menuItem(Icons.delete_outline_rounded, 'crm.quotes.remove'.tr(), color: CrmColors.danger),
      ),
    ],
  );

  Widget _menuItem(IconData icon, String text, {Color? color}) => Row(
    children: [
      Icon(icon, size: 18, color: color ?? CrmColors.body),
      const SizedBox(width: 10),
      Text(text, style: TextStyle(color: color)),
    ],
  );

  Widget _pinButton(({bool on, bool enabled, ValueChanged<bool> toggle}) pin) => IconButton(
    tooltip: (pin.on ? 'crm.quotes.extra.saved.untick' : 'crm.quotes.extra.saved.tick').tr(),
    isSelected: pin.on,
    onPressed: pin.enabled ? () => pin.toggle(!pin.on) : null,
    icon: const Icon(Icons.push_pin_outlined, color: CrmColors.muted),
    selectedIcon: const Icon(Icons.push_pin, color: CrmColors.primary),
  );

  Widget _valueField() {
    final row = widget.row;
    void set(String v) => widget.onChanged((r) => r.copyWith(value: v));
    final hint = 'crm.quotes.extra.value_hint'.tr();
    return switch (row.type) {
      'DATE' => CrmQuoteDateField(value: row.value, onChanged: set),
      'NUMBER' => CrmQuoteInput(
        value: row.value,
        money: true,
        moneyDecimals: kCrmExtraNumberDecimals,
        allowNegative: true,
        maxLength: 30,
        hint: hint,
        onChanged: set,
      ),
      _ => CrmQuoteInput(value: row.value, maxLength: kCrmExtraValueMax, maxLines: 5, hint: hint, onChanged: set),
    };
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(8, 8, 0, 8),
      decoration: BoxDecoration(
        border: Border.all(color: CrmColors.border),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: _labelField()),
              const SizedBox(width: 6),
              _typeButton(),
              _menu(),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: _valueField()),
              if (widget.pin == null) const SizedBox(width: 8) else _pinButton(widget.pin!),
            ],
          ),
        ],
      ),
    );
  }
}

/// Chữ hiển thị của một trường thêm nhanh (web `extraFieldText`); rỗng là chưa nhập.
String crmExtraFieldText(CrmQuoteExtraField field) {
  final value = field.value;
  if (value == '') return '';
  if (field.type == 'NUMBER' && value is num) return formatMoney(value, decimalDigits: kCrmExtraNumberDecimals);
  if (field.type == 'DATE' && value is String) {
    final day = formatCrmDay(value);
    return day.isEmpty ? value : day;
  }
  return value.toString();
}
