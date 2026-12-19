import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';
import 'package:flutter/material.dart';
import '../../../../../core/i18n/app_i18n.dart';
import '../../../../../core/utils/app_toast.dart';
import '../../../domain/models/finance_models.dart';
import '../../utils/finance_format.dart';
import '../../utils/finance_labels.dart';
import '../../utils/finance_scope.dart';
import '../common/finance_ui.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

const _k = 'finance.settings';

/// Một dòng danh mục (lý do thu/chi hoặc đối tượng thu chi) để hiện và sửa chung một giao diện (web `CatalogRow`).
class FinanceCatalogRow {
  final String id;
  final String code;
  final String name;
  final bool isActive;

  /// Chỉ lý do thu/chi: bắt buộc chọn dự án khi dùng lý do này.
  final bool requireProject;
  const FinanceCatalogRow({
    required this.id,
    required this.code,
    required this.name,
    required this.isActive,
    this.requireProject = false,
  });
}

/// Thân lưu danh mục như web `CatalogPanel.save`: {code, name, isActive} + `requireProject` (lý do) + trường cố định
/// ([extra], ví dụ `kind` của lý do).
Map<String, dynamic> financeCatalogBody({
  required String code,
  required String name,
  required bool isActive,
  bool? requireProject,
  Map<String, dynamic> extra = const {},
}) =>
    {
      'code': code.trim(),
      'name': name.trim(),
      'isActive': isActive,
      'requireProject': ?requireProject,
      ...extra,
    };

/// Danh mục (web `CatalogPanel`): danh sách mã, tên, trạng thái; Thêm / Sửa trong hộp thoại; ngừng dùng thay cho xoá.
class FinanceCatalogPanel extends StatelessWidget {
  final String title;
  final List<FinanceCatalogRow> rows;

  /// Danh mục lý do: có ô "Bắt buộc chọn dự án".
  final bool supportsProject;

  /// Lưu: [id] null = thêm mới. Ném lỗi khi server từ chối (hộp thoại hiện lời nhắn).
  final Future<void> Function(String? id, Map<String, dynamic> body) onSave;
  final Map<String, dynamic> extra;
  final VoidCallback onChanged;

  const FinanceCatalogPanel({
    super.key,
    required this.title,
    required this.rows,
    required this.onSave,
    required this.onChanged,
    this.supportsProject = false,
    this.extra = const {},
  });

  Future<void> _open(BuildContext context, FinanceCatalogRow? row) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _CatalogDialog(
        title: (row == null ? '$_k.add_title' : '$_k.edit_title').tr(args: {'name': title}),
        row: row,
        supportsProject: supportsProject,
        save: (body) => onSave(row?.id, {...body, ...extra}),
      ),
    );
    if (saved == true && context.mounted) {
      AppToast.success(context, '$_k.saved'.tr());
      onChanged();
    }
  }

  @override
  Widget build(BuildContext context) {
    return FinanceCard(
      title: title,
      trailing: FilledButton.icon(
        style: FilledButton.styleFrom(
          backgroundColor: FinanceColors.primary,
          foregroundColor: Colors.white,
          visualDensity: VisualDensity.compact,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
        onPressed: () => _open(context, null),
        icon: const Icon(LucideIcons.plus, size: 18),
        label: Text('common.add'.tr()),
      ),
      child: rows.isEmpty
          ? Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Text('$_k.catalog_empty'.tr(),
                  textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, color: FinanceColors.muted)),
            )
          : Column(
              children: [
                for (var i = 0; i < rows.length; i++) ...[
                  if (i > 0) const Divider(height: 1, color: FinanceColors.border),
                  _CatalogTile(row: rows[i], supportsProject: supportsProject, onTap: () => _open(context, rows[i])),
                ],
              ],
            ),
    );
  }
}

class _CatalogTile extends StatelessWidget {
  final FinanceCatalogRow row;
  final bool supportsProject;
  final VoidCallback onTap;
  const _CatalogTile({required this.row, required this.supportsProject, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(row.name,
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: FinanceColors.text)),
                  const SizedBox(height: 2),
                  Text(
                    [
                      row.code,
                      if (supportsProject && row.requireProject) '$_k.require_project_tag'.tr(),
                    ].join(' · '),
                    style: const TextStyle(fontSize: 12, color: FinanceColors.muted),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            _ActiveBadge(active: row.isActive),
            const SizedBox(width: 4),
            const Icon(LucideIcons.pencil, size: 18, color: FinanceColors.muted),
          ],
        ),
      ),
    );
  }
}

class _ActiveBadge extends StatelessWidget {
  final bool active;
  const _ActiveBadge({required this.active});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
          color: active ? WebPalette.success50Xecfdf5 : WebPalette.neutral100,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          (active ? '$_k.active' : '$_k.inactive').tr(),
          style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: active ? WebPalette.success700X047857 : FinanceColors.muted),
        ),
      );
}

class _CatalogDialog extends StatefulWidget {
  final String title;
  final FinanceCatalogRow? row;
  final bool supportsProject;
  final Future<void> Function(Map<String, dynamic> body) save;
  const _CatalogDialog({required this.title, required this.row, required this.supportsProject, required this.save});

  @override
  State<_CatalogDialog> createState() => _CatalogDialogState();
}

class _CatalogDialogState extends State<_CatalogDialog> {
  late final TextEditingController _code = TextEditingController(text: widget.row?.code ?? '');
  late final TextEditingController _name = TextEditingController(text: widget.row?.name ?? '');
  late bool _active = widget.row?.isActive ?? true;
  late bool _requireProject = widget.row?.requireProject ?? false;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_code.text.trim().isEmpty || _name.text.trim().isEmpty) {
      setState(() => _error = '$_k.code_name_required'.tr());
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.save(financeCatalogBody(
        code: _code.text,
        name: _name.text,
        isActive: _active,
        requireProject: widget.supportsProject ? _requireProject : null,
      ));
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      FinanceScope.instance.onError(e);
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = financeErrorMessage(e);
      });
    }
  }

  InputDecoration _decoration(String label) => InputDecoration(
        labelText: label,
        isDense: true,
        counterText: '',
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
      );

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      title: Text(widget.title, style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700)),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text(_error!, style: const TextStyle(fontSize: 13, color: WebPalette.danger600Xb91c1c)),
              ),
            TextField(controller: _code, maxLength: 50, decoration: _decoration('$_k.field_code'.tr())),
            const SizedBox(height: 10),
            TextField(controller: _name, maxLength: 255, decoration: _decoration('$_k.field_name'.tr())),
            const SizedBox(height: 4),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              value: _active,
              onChanged: _saving ? null : (v) => setState(() => _active = v),
              title: Text('$_k.active'.tr(), style: const TextStyle(fontSize: 14)),
            ),
            if (widget.supportsProject)
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                value: _requireProject,
                onChanged: _saving ? null : (v) => setState(() => _requireProject = v),
                title: Text('$_k.require_project'.tr(), style: const TextStyle(fontSize: 14)),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
            onPressed: _saving ? null : () => Navigator.of(context).pop(false), child: Text('common.cancel'.tr())),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: FinanceColors.primary, foregroundColor: Colors.white),
          onPressed: _saving ? null : _submit,
          child: Text('common.save'.tr()),
        ),
      ],
    );
  }
}

/* ------------------------------- Quy trình duyệt ------------------------------- */

/// Lựa chọn đang sửa của một loại phiếu (web `draft`).
typedef FinanceBindingDraft = ({FinanceApprovalMode mode, String definitionId});

/// Đã đổi so với cấu hình đang lưu chưa (web `dirty`).
bool financeBindingDirty(FinanceApprovalBinding binding, FinanceBindingDraft value) =>
    value.mode != binding.mode ||
    (value.mode == FinanceApprovalMode.procedure && value.definitionId != (binding.procedureDefinitionId ?? ''));

/// Chọn "qua quy trình" mà chưa chọn quy trình thì chưa lưu được (web `invalid`).
bool financeBindingInvalid(FinanceBindingDraft value) =>
    value.mode == FinanceApprovalMode.procedure && value.definitionId.isEmpty;

/// Mỗi loại phiếu chọn cách duyệt (web `ApprovalPanel`): trực tiếp bởi người có quyền, hoặc theo một quy trình đã công bố.
class FinanceApprovalPanel extends StatefulWidget {
  const FinanceApprovalPanel({super.key});

  @override
  State<FinanceApprovalPanel> createState() => _FinanceApprovalPanelState();
}

class _FinanceApprovalPanelState extends State<FinanceApprovalPanel> {
  final _repo = FinanceScope.instance.repository;
  List<FinanceApprovalBinding>? _bindings;
  List<FinanceProcedureDefinitionOption>? _definitions;
  String? _error;
  String? _definitionsError;
  final Map<FinanceVoucherKind, FinanceBindingDraft> _draft = {};
  final Map<FinanceVoucherKind, List<String>> _warnings = {};
  FinanceVoucherKind? _savingKind;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final b = await _repo.getApprovalBindings();
      if (mounted) setState(() => _bindings = b);
    } catch (e) {
      FinanceScope.instance.onError(e);
      if (mounted) setState(() => _error = financeErrorMessage(e, '$_k.approval_load_error'));
    }
    try {
      final d = await _repo.getProcedureDefinitions();
      if (mounted) setState(() => _definitions = d);
    } catch (e) {
      if (mounted) setState(() => _definitionsError = financeErrorMessage(e, '$_k.definitions_load_error'));
    }
  }

  FinanceBindingDraft _valueOf(FinanceApprovalBinding b) =>
      _draft[b.kind] ?? (mode: b.mode, definitionId: b.procedureDefinitionId ?? '');

  List<({String id, String label, String? description})> _options(FinanceApprovalBinding b) {
    final list = [
      for (final d in _definitions ?? const <FinanceProcedureDefinitionOption>[])
        (id: d.id, label: d.name, description: d.code.isEmpty ? null : d.code),
    ];
    // Quy trình đang gán đã không còn công bố: vẫn hiện để người dùng thấy đang dùng gì.
    final current = b.procedureDefinitionId;
    if (current != null && current.isNotEmpty && !list.any((o) => o.id == current)) {
      list.insert(0, (
        id: current,
        label: b.procedureDefinitionName ?? '$_k.assigned_procedure'.tr(),
        description: '$_k.not_published'.tr(),
      ));
    }
    return list;
  }

  Future<void> _save(FinanceApprovalBinding b) async {
    final value = _valueOf(b);
    setState(() {
      _savingKind = b.kind;
      _error = null;
    });
    try {
      final result = await _repo.saveApprovalBinding(b.kind, {
        'mode': value.mode.api,
        'procedureDefinitionId':
            value.mode == FinanceApprovalMode.procedure && value.definitionId.isNotEmpty ? value.definitionId : null,
      });
      if (!mounted) return;
      setState(() {
        _bindings = [for (final x in _bindings ?? const <FinanceApprovalBinding>[]) x.kind == b.kind ? result.binding : x];
        _draft.remove(b.kind);
        _warnings[b.kind] = result.warnings;
        _savingKind = null;
      });
      AppToast.success(context, '$_k.binding_saved'.tr(args: {'kind': b.kind.name.toLowerCase()}));
    } catch (e) {
      FinanceScope.instance.onError(e);
      if (!mounted) return;
      setState(() {
        _savingKind = null;
        _error = financeErrorMessage(e);
      });
    }
  }

  Future<void> _pickDefinition(FinanceApprovalBinding b) async {
    final options = _options(b);
    final value = _valueOf(b);
    final picked = await showAppModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.white,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.7),
          child: options.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text('$_k.no_definitions'.tr(), textAlign: TextAlign.center),
                )
              : ListView(
                  shrinkWrap: true,
                  children: [
                    for (final o in options)
                      ListTile(
                        title: Text(o.label),
                        subtitle: o.description == null ? null : Text(o.description!),
                        trailing: o.id == value.definitionId
                            ? const Icon(LucideIcons.check, color: FinanceColors.primary)
                            : null,
                        onTap: () => Navigator.pop(ctx, o.id),
                      ),
                  ],
                ),
        ),
      ),
    );
    if (picked == null || !mounted) return;
    setState(() => _draft[b.kind] = (mode: value.mode, definitionId: picked));
  }

  @override
  Widget build(BuildContext context) {
    final bindings = _bindings;
    if (bindings == null) {
      return _error != null ? FinanceStateView(error: _error) : const FinanceStateView(loading: true);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(_error!, style: const TextStyle(fontSize: 13, color: WebPalette.danger600Xb91c1c)),
          ),
        if (_definitionsError != null)
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: WebPalette.primary50, borderRadius: BorderRadius.circular(8)),
            child: Text(_definitionsError!, style: const TextStyle(fontSize: 13, color: WebPalette.warning800X92400e)),
          ),
        for (final b in bindings) _bindingCard(b),
        Text('$_k.binding_hint'.tr(), style: const TextStyle(fontSize: 12, color: FinanceColors.muted, height: 1.4)),
      ],
    );
  }

  Widget _bindingCard(FinanceApprovalBinding b) {
    final value = _valueOf(b);
    final dirty = financeBindingDirty(b, value);
    final invalid = financeBindingInvalid(value);
    final saving = _savingKind == b.kind;
    final options = _options(b);
    final selected = options.where((o) => o.id == value.definitionId).firstOrNull;
    final warnings = _warnings[b.kind] ?? const <String>[];
    return FinanceCard(
      title: b.kind.name,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('$_k.binding_mode'.tr(), style: const TextStyle(fontSize: 12.5, color: FinanceColors.muted)),
          const SizedBox(height: 6),
          SegmentedButton<FinanceApprovalMode>(
            showSelectedIcon: false,
            segments: [
              ButtonSegment(value: FinanceApprovalMode.direct, label: Text('$_k.mode_direct'.tr())),
              ButtonSegment(value: FinanceApprovalMode.procedure, label: Text('$_k.mode_procedure'.tr())),
            ],
            selected: {value.mode == FinanceApprovalMode.procedure ? FinanceApprovalMode.procedure : FinanceApprovalMode.direct},
            onSelectionChanged:
                saving ? null : (s) => setState(() => _draft[b.kind] = (mode: s.first, definitionId: value.definitionId)),
          ),
          if (value.mode == FinanceApprovalMode.procedure) ...[
            const SizedBox(height: 10),
            Text('$_k.binding_procedure'.tr(), style: const TextStyle(fontSize: 12.5, color: FinanceColors.muted)),
            const SizedBox(height: 6),
            InkWell(
              onTap: saving ? null : () => _pickDefinition(b),
              borderRadius: BorderRadius.circular(8),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                decoration: BoxDecoration(
                  border: Border.all(color: FinanceColors.border),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        selected?.label ?? '$_k.pick_procedure'.tr(),
                        style: TextStyle(
                            fontSize: 14, color: selected == null ? FinanceColors.faint : FinanceColors.text),
                      ),
                    ),
                    const Icon(LucideIcons.chevronDown, color: FinanceColors.muted),
                  ],
                ),
              ),
            ),
          ],
          if (warnings.isNotEmpty) ...[
            const SizedBox(height: 8),
            for (final w in warnings)
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Text('- $w', style: const TextStyle(fontSize: 12.5, color: WebPalette.warning800X92400e)),
              ),
          ],
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton(
              style: FilledButton.styleFrom(backgroundColor: FinanceColors.primary, foregroundColor: Colors.white),
              onPressed: !dirty || invalid || saving ? null : () => _save(b),
              child: Text('common.save'.tr()),
            ),
          ),
        ],
      ),
    );
  }
}

/* -------------------------------- Khoá sổ và duyệt -------------------------------- */

/// Thân lưu cấu hình (web `BooksPanel.save`): chỉ gửi phần người dùng có quyền.
Map<String, dynamic> financeSettingsBody({
  required bool canLock,
  required bool canManage,
  required String booksLockedUntil,
  required bool allowSelfApproval,
  required bool requireAllocation,
}) =>
    {
      if (canLock) 'booksLockedUntil': booksLockedUntil.isEmpty ? null : booksLockedUntil,
      if (canManage) ...{'allowSelfApproval': allowSelfApproval, 'requireAllocation': requireAllocation},
    };

/// Khoá sổ đến ngày (quyền khoá sổ) và luật duyệt (quyền quản trị) — web `BooksPanel`.
class FinanceBooksPanel extends StatefulWidget {
  final FinanceSettings settings;
  final bool canLock;
  final bool canManage;
  final ValueChanged<FinanceSettings> onSaved;
  const FinanceBooksPanel({
    super.key,
    required this.settings,
    required this.canLock,
    required this.canManage,
    required this.onSaved,
  });

  @override
  State<FinanceBooksPanel> createState() => _FinanceBooksPanelState();
}

class _FinanceBooksPanelState extends State<FinanceBooksPanel> {
  late String _lock = widget.settings.booksLockedUntil ?? '';
  late bool _selfApproval = widget.settings.allowSelfApproval;
  late bool _requireAllocation = widget.settings.requireAllocation;
  bool _saving = false;
  String? _error;

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: parseFinanceDate(_lock) ?? DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (!mounted || picked == null) return;
    setState(() => _lock = financeApiDate(picked));
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final next = await FinanceScope.instance.repository.saveSettings(financeSettingsBody(
        canLock: widget.canLock,
        canManage: widget.canManage,
        booksLockedUntil: _lock,
        allowSelfApproval: _selfApproval,
        requireAllocation: _requireAllocation,
      ));
      if (!mounted) return;
      setState(() => _saving = false);
      widget.onSaved(next);
      AppToast.success(context, '$_k.settings_saved'.tr());
    } catch (e) {
      FinanceScope.instance.onError(e);
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = financeErrorMessage(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final current = widget.settings.booksLockedUntil;
    return FinanceCard(
      title: '$_k.tab_books'.tr(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(_error!, style: const TextStyle(fontSize: 13, color: WebPalette.danger600Xb91c1c)),
            ),
          if (widget.canLock) ...[
            Text('$_k.lock_until'.tr(), style: const TextStyle(fontSize: 12.5, color: FinanceColors.muted)),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _saving ? null : _pickDate,
                    icon: const Icon(LucideIcons.calendar, size: 18),
                    label: Text(_lock.isEmpty ? '$_k.not_locked'.tr() : formatFinanceDate(_lock)),
                  ),
                ),
                if (_lock.isNotEmpty)
                  IconButton(
                    tooltip: '$_k.clear_lock'.tr(),
                    onPressed: _saving ? null : () => setState(() => _lock = ''),
                    icon: const Icon(LucideIcons.x),
                  ),
              ],
            ),
            if (current != null && current.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text('$_k.locked_now'.tr(args: {'date': formatFinanceDate(current)}),
                    style: const TextStyle(fontSize: 12, color: FinanceColors.muted)),
              ),
            const SizedBox(height: 8),
          ],
          if (widget.canManage) ...[
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              value: _selfApproval,
              onChanged: _saving ? null : (v) => setState(() => _selfApproval = v),
              title: Text('$_k.allow_self_approval'.tr(), style: const TextStyle(fontSize: 14)),
            ),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              value: _requireAllocation,
              onChanged: _saving ? null : (v) => setState(() => _requireAllocation = v),
              title: Text('$_k.require_allocation'.tr(), style: const TextStyle(fontSize: 14)),
              subtitle: Text('$_k.require_allocation_hint'.tr(), style: const TextStyle(fontSize: 12)),
            ),
          ],
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton(
              style: FilledButton.styleFrom(backgroundColor: FinanceColors.primary, foregroundColor: Colors.white),
              onPressed: _saving ? null : _save,
              child: Text('$_k.save_settings'.tr()),
            ),
          ),
        ],
      ),
    );
  }
}
