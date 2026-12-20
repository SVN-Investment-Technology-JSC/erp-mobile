import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';
import 'package:flutter/material.dart';
import '../../../../../core/i18n/app_i18n.dart';
import '../../../domain/models/correspondence_models.dart';
import '../../../domain/repositories/i_correspondence_repository.dart';
import '../../../utils/correspondence_config_logic.dart';
import '../../utils/correspondence_error.dart';
import 'config_fields.dart';
import 'config_settings_section.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Sổ và đánh số: cấu hình sổ văn thư (ký hiệu, hạn, cách giao, văn thư, uỷ quyền) và các sổ đăng ký công văn
/// đến / đi (web `RegisterManager` + `SettingsView`).
class ConfigRegisterTab extends StatelessWidget {
  final CorrespondenceConfig config;
  final CorrespondenceDirectory directory;
  final bool canConfigure;
  final bool canManageDelegations;
  final Future<void> Function() onChanged;
  final ICorrespondenceRepository repository;

  const ConfigRegisterTab({
    super.key,
    required this.config,
    required this.directory,
    required this.canConfigure,
    required this.canManageDelegations,
    required this.onChanged,
    required this.repository,
  });

  Future<void> _edit(BuildContext context, String direction, RegisterBookModel? book) async {
    final saved = await showAppModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (_) => _RegisterForm(direction: direction, book: book, config: config, repository: repository),
    );
    if (saved == true) await onChanged();
  }

  Future<void> _delete(BuildContext context, RegisterBookModel book) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('correspondence.config.delete_item_title'.tr(args: {'name': book.name})),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('common.cancel'.tr())),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text('common.delete'.tr(), style: const TextStyle(color: WebPalette.danger500))),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    try {
      await repository.deleteRegister(book.id);
      await onChanged();
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(correspondenceErrorMessage(e, 'correspondence.config.delete_failed'.tr()))));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final typeName = {for (final c in config.catalog.where((c) => c.kind == 'letter_type')) c.code: c.name};
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        ConfigSettingsSection(
          settings: config.settings,
          directory: directory,
          canConfigure: canConfigure,
          canManageDelegations: canManageDelegations,
          repository: repository,
          onSaved: onChanged,
        ),
        for (final direction in const ['incoming', 'outgoing']) ...[
          Padding(
            padding: const EdgeInsets.only(top: 16, bottom: 6),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    direction == 'incoming' ? 'correspondence.config.registers_incoming'.tr() : 'correspondence.config.registers_outgoing'.tr(),
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                  ),
                ),
                if (canConfigure) TextButton.icon(onPressed: () => _edit(context, direction, null), icon: const Icon(LucideIcons.plus, size: 18), label: Text('common.add'.tr())),
              ],
            ),
          ),
          for (final book in config.books.where((b) => b.direction == direction).toList()..sort((a, b) => a.sortOrder.compareTo(b.sortOrder)))
            Card(
              margin: const EdgeInsets.only(bottom: 6),
              child: ListTile(
                dense: true,
                title: Text(book.name, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: book.isActive ? null : WebPalette.neutral400)),
                subtitle: Text(
                  [
                    book.numberFormat,
                    if (book.isDefault) 'correspondence.config.register_default'.tr(),
                    if (book.confidential) 'correspondence.config.register_confidential'.tr(),
                    if (!book.isActive) 'correspondence.config.inactive'.tr(),
                    if (book.letterTypes.isNotEmpty) book.letterTypes.map((c) => typeName[c] ?? c).join(', '),
                    'correspondence.config.issued_this_year'.tr(args: {'count': book.issuedThisYear}),
                  ].join(' · '),
                  style: const TextStyle(fontSize: 11.5),
                ),
                trailing: canConfigure
                    ? Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(icon: const Icon(LucideIcons.pencil, size: 18), onPressed: () => _edit(context, direction, book)),
                          if (!book.inUse && !book.isDefault) IconButton(icon: const Icon(LucideIcons.trash2, size: 18, color: WebPalette.danger500), onPressed: () => _delete(context, book)),
                        ],
                      )
                    : null,
              ),
            ),
        ],
      ],
    );
  }
}

class _RegisterForm extends StatefulWidget {
  final String direction;
  final RegisterBookModel? book;
  final CorrespondenceConfig config;
  final ICorrespondenceRepository repository;

  const _RegisterForm({required this.direction, required this.book, required this.config, required this.repository});

  @override
  State<_RegisterForm> createState() => _RegisterFormState();
}

class _RegisterFormState extends State<_RegisterForm> {
  late final TextEditingController _name = TextEditingController(text: widget.book?.name ?? '');
  late final TextEditingController _format = TextEditingController(text: widget.book?.numberFormat ?? CorrespondenceConfigLogic.defaultNumberFormat(widget.direction));
  late bool _confidential = widget.book?.confidential ?? false;
  late bool _isDefault = widget.book?.isDefault ?? false;
  late bool _active = widget.book?.isActive ?? true;
  late List<String> _types = [...?widget.book?.letterTypes];
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _format.dispose();
    super.dispose();
  }

  String? get _formatError => CorrespondenceConfigLogic.numberFormatError(_format.text);

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.repository.saveRegister(widget.book?.id, {
        'direction': widget.direction,
        'name': _name.text.trim(),
        'numberFormat': _format.text.trim(),
        'confidential': _confidential,
        'letterTypes': _types,
        'isDefault': _isDefault,
        'isActive': _active,
        if (widget.book != null) 'sortOrder': widget.book!.sortOrder,
      });
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = correspondenceErrorMessage(e, 'correspondence.config.save_failed'.tr());
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final book = widget.book;
    final example = _formatError == null
        ? CorrespondenceConfigLogic.formatLetterNumber(_format.text, seq: 5, year: DateTime.now().year, type: 'QĐ', org: widget.config.settings.orgCode.isEmpty ? 'SVN' : widget.config.settings.orgCode, unit: 'KD')
        : null;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 14, 16, 14 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '${book == null ? 'common.add'.tr() : 'common.edit'.tr()} ${widget.direction == 'incoming' ? 'correspondence.config.register_incoming_noun'.tr() : 'correspondence.config.register_outgoing_noun'.tr()}',
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
            ),
            if (book?.inUse == true)
              Padding(padding: const EdgeInsets.only(top: 4), child: Text('correspondence.config.register_in_use'.tr(), style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral500))),
            const SizedBox(height: 12),
            TextField(
              controller: _name,
              enabled: !_busy,
              maxLength: 160,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(labelText: '${'correspondence.config.register_name'.tr()} *', isDense: true, counterText: '', border: const OutlineInputBorder()),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _format,
              enabled: !_busy,
              maxLength: 80,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(labelText: '${'correspondence.config.number_format'.tr()} *', isDense: true, counterText: '', border: const OutlineInputBorder()),
            ),
            Wrap(
              spacing: 6,
              children: [
                for (final t in CorrespondenceConfigLogic.numberTokens)
                  ActionChip(
                    label: Text(t.token, style: const TextStyle(fontSize: 11.5)),
                    tooltip: t.label,
                    visualDensity: VisualDensity.compact,
                    onPressed: _busy ? null : () => setState(() => _format.text = '${_format.text}${t.token}'),
                  ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(top: 4, bottom: 10),
              child: Text(
                _formatError ?? 'correspondence.config.number_example'.tr(args: {'example': example ?? ''}),
                style: TextStyle(fontSize: 11.5, color: _formatError == null ? WebPalette.neutral500 : WebPalette.danger500),
              ),
            ),
            ConfigMultiField(
              label: 'correspondence.config.register_types'.tr(),
              options: [for (final c in widget.config.catalog.where((c) => c.kind == 'letter_type' && c.isActive)) ConfigOption(c.code, c.name)],
              values: _types,
              onChanged: (v) => setState(() => _types = v),
              enabled: !_busy,
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text('correspondence.config.register_confidential_note'.tr(), style: const TextStyle(fontSize: 13)),
              value: _confidential,
              onChanged: _busy || _isDefault ? null : (v) => setState(() => _confidential = v),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text('correspondence.config.register_default_note'.tr(), style: const TextStyle(fontSize: 13)),
              value: _isDefault,
              onChanged: _busy || _confidential || book?.isDefault == true ? null : (v) => setState(() => _isDefault = v),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text('correspondence.config.active'.tr(), style: const TextStyle(fontSize: 13)),
              value: _active || _isDefault,
              onChanged: _busy || _isDefault ? null : (v) => setState(() => _active = v),
            ),
            if (_error != null) Text(_error!, style: const TextStyle(fontSize: 12, color: WebPalette.danger500)),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(onPressed: _busy ? null : () => Navigator.pop(context), child: Text('common.cancel'.tr())),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: _busy || _name.text.trim().isEmpty || _formatError != null ? null : _save,
                  child: _busy ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : Text('common.save'.tr()),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
