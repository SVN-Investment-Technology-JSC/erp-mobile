import 'package:flutter/material.dart';
import '../../../../core/i18n/app_i18n.dart';
import '../../../../core/utils/money_input_formatter.dart';
import '../../data/quotes/crm_quotes_repository.dart';
import '../../domain/quotes/crm_quote_models.dart';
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
/// một dòng Tên + Giá trị (văn bản tự do, nhiều dòng), sửa tại chỗ, đổi thứ tự, xoá. Gõ tên thì gợi ý tên đã dùng ở báo giá
/// khác. Có [saved] thì mỗi hàng có ô "Lưu dùng lại" (chỉ cho tài khoản của người dùng).
class CrmQuoteExtraFieldsEditor extends StatefulWidget {
  final List<CrmExtraRow> rows;
  final ValueChanged<List<CrmExtraRow>> onChanged;

  /// Trường "Lưu dùng lại" của người dùng: có thì mỗi hàng có ô tick; null thì không hiện.
  final CrmQuoteSavedFields? saved;

  const CrmQuoteExtraFieldsEditor({super.key, required this.rows, required this.onChanged, this.saved});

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

  List<CrmExtraRow> get _rows => widget.rows;

  void _patch(String key, CrmExtraRow Function(CrmExtraRow) change) =>
      widget.onChanged(_rows.map((r) => r.key == key ? change(r) : r).toList());

  void _add() {
    if (_rows.length >= kCrmExtraFieldsMax) return;
    final row = CrmExtraRow();
    setState(() => _focusKey = row.key);
    widget.onChanged([..._rows, row]);
  }

  void _move(int index, int delta) {
    final target = index + delta;
    if (target < 0 || target >= _rows.length) return;
    final next = [..._rows];
    final item = next.removeAt(index);
    next.insert(target, item);
    widget.onChanged(next);
  }

  List<String> _options(String key) {
    final taken = {
      for (final r in _rows)
        if (r.key != key) crmFoldExtraLabel(r.label),
    };
    final seen = <String>{};
    return _used
        .where((n) => n.trim().isNotEmpty && !taken.contains(crmFoldExtraLabel(n)) && seen.add(crmFoldExtraLabel(n)))
        .toList();
  }

  /// Lý do ô "Lưu dùng lại" bị khoá; null là dùng được.
  String? _blocked(CrmExtraRow row) {
    if (row.label.trim().isEmpty) return 'crm.quotes.extra.saved.need_label_short'.tr();
    final saved = widget.saved;
    if (saved != null && saved.fields == null) return 'crm.quotes.extra.saved.loading'.tr();
    return null;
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
            onChanged: (change) => _patch(rows[i].key, change),
            onMove: (delta) => _move(i, delta),
            onRemove: () => widget.onChanged(rows.where((r) => r.key != rows[i].key).toList()),
            pin: saved == null
                ? null
                : (
                    on: crmIsSavedRow(saved.fields, rows[i]),
                    blocked: _blocked(rows[i]),
                    busy: saved.saving,
                    toggle: (on) => saved.toggle(context, rows[i], on),
                  ),
          ),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          children: [
            TextButton.icon(
              onPressed: full ? null : _add,
              icon: const Icon(Icons.add_rounded, size: 18),
              label: Text(
                full ? 'crm.quotes.extra.full'.tr(args: {'max': kCrmExtraFieldsMax}) : 'crm.quotes.extra.add'.tr(),
              ),
            ),
            if (saved != null && rows.isNotEmpty)
              Text('crm.quotes.extra.saved.only_mine'.tr(), style: const TextStyle(fontSize: 12, color: CrmColors.muted)),
          ],
        ),
      ],
    );
  }
}

typedef _Pin = ({bool on, String? blocked, bool busy, ValueChanged<bool> toggle});

class _ExtraRowTile extends StatefulWidget {
  final CrmExtraRow row;
  final int index;
  final int count;
  final bool autofocus;
  final List<String> Function() options;
  final VoidCallback onFocus;
  final ValueChanged<CrmExtraRow Function(CrmExtraRow)> onChanged;
  final ValueChanged<int> onMove;
  final VoidCallback onRemove;

  /// Ô "Lưu dùng lại"; null thì không hiện.
  final _Pin? pin;

  const _ExtraRowTile({
    super.key,
    required this.row,
    required this.index,
    required this.count,
    required this.autofocus,
    required this.options,
    required this.onFocus,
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

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocus);
  }

  void _onFocus() {
    if (_focus.hasFocus) widget.onFocus();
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

  Widget _pinRow(_Pin pin) {
    final enabled = pin.blocked == null && !pin.busy;
    return Padding(
      padding: const EdgeInsets.only(top: 2, right: 8),
      child: Row(
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(6),
            onTap: enabled ? () => pin.toggle(!pin.on) : null,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 32,
                    height: 24,
                    child: Checkbox(
                      value: pin.on,
                      visualDensity: VisualDensity.compact,
                      onChanged: enabled ? (v) => pin.toggle(v ?? false) : null,
                    ),
                  ),
                  Text(
                    'crm.quotes.extra.saved.label'.tr(),
                    style: TextStyle(fontSize: 13, color: enabled ? CrmColors.body : CrmColors.faint),
                  ),
                ],
              ),
            ),
          ),
          if (pin.blocked != null) ...[
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                pin.blocked!,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 11.5, color: CrmColors.faint),
              ),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pin = widget.pin;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(8, 8, 0, 4),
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
              _menu(),
            ],
          ),
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: CrmQuoteInput(
              value: widget.row.value,
              maxLength: kCrmExtraValueMax,
              maxLines: 6,
              hint: 'crm.quotes.extra.value_hint'.tr(),
              onChanged: (v) => widget.onChanged((r) => r.copyWith(value: v)),
            ),
          ),
          if (pin != null) _pinRow(pin) else const SizedBox(height: 4),
        ],
      ),
    );
  }
}

/// Chữ hiển thị của một trường thêm nhanh (web `extraFieldText`): dữ liệu cũ kiểu số, ngày hiện đúng kiểu; rỗng là chưa nhập.
String crmExtraFieldText(CrmQuoteExtraField field) {
  final value = field.value;
  if (value == '') return '';
  if (field.type == 'NUMBER' && value is num) return formatMoney(value, decimalDigits: 4);
  if (field.type == 'DATE' && value is String) {
    final day = formatCrmDay(value);
    return day.isEmpty ? value : day;
  }
  return value.toString();
}
