import 'package:flutter/material.dart';
import '../../../../core/i18n/app_i18n.dart';
import '../../../../core/services/module_business_service.dart';
import '../../../../core/theme/colors.dart';
import '../../utils/procedure_settings_logic.dart';
import '../services/procedure_extras_api.dart';
import '../widgets/components/procedure_option_picker.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Cài đặt module Quy trình cho người quản trị (web: Quản trị → Cài đặt): danh mục nhóm quy trình và
/// danh mục duyệt ngoại lệ. Mỗi mục lưu riêng với phiên bản đã đọc; máy chủ chặn xoá / tắt mục đang được dùng.
class ProcedureSettingsScreen extends StatefulWidget {
  final ModuleBusinessService service;

  /// Mã nhóm đang được quy trình dùng (không cho xoá, chỉ cho tắt).
  final Set<String> usedGroupCodes;

  const ProcedureSettingsScreen({super.key, required this.service, this.usedGroupCodes = const {}});

  @override
  State<ProcedureSettingsScreen> createState() => _ProcedureSettingsScreenState();
}

class _ProcedureSettingsScreenState extends State<ProcedureSettingsScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 2, vsync: this);
  bool _loading = true;
  String? _loadError;
  bool _saving = false;

  ProcedureGroupCatalogDraft _groups = ProcedureGroupCatalogDraft.empty();
  ProcedureGroupCatalogDraft _groupsSaved = ProcedureGroupCatalogDraft.empty();
  int _groupsVersion = 0;
  ProcedureExceptionCatalogDraft _exceptions = ProcedureExceptionCatalogDraft.empty();
  ProcedureExceptionCatalogDraft _exceptionsSaved = ProcedureExceptionCatalogDraft.empty();
  int _exceptionsVersion = 0;
  List<ProcedureSubjectOption> _subjects = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    final results = await Future.wait([
      ProcedureExtrasApi.loadSettings(widget.service.dio),
      widget.service.getProcedureOrganizationContext(),
    ]);
    if (!mounted) return;
    final settings = results[0] as ({Map<String, ProcedureSettingEntry> entries, String? error});
    final org = results[1] as Map<String, dynamic>?;
    if (settings.error != null) {
      setState(() {
        _loading = false;
        _loadError = settings.error;
      });
      return;
    }
    final g = settings.entries['catalog.group'] ?? const ProcedureSettingEntry();
    final e = settings.entries['approval.exceptions'] ?? const ProcedureSettingEntry();
    setState(() {
      _groups = ProcedureGroupCatalogDraft.fromJson(g.value);
      _groupsSaved = ProcedureGroupCatalogDraft.fromJson(g.value);
      _groupsVersion = g.version;
      _exceptions = ProcedureExceptionCatalogDraft.fromJson(e.value);
      _exceptionsSaved = ProcedureExceptionCatalogDraft.fromJson(e.value);
      _exceptionsVersion = e.version;
      _subjects = ProcedureSettingsLogic.subjectOptions(org);
      _loading = false;
    });
  }

  void _snack(String message, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(message),
      backgroundColor: error ? WebPalette.danger500 : WebPalette.success500,
      behavior: SnackBarBehavior.floating,
    ));
  }

  bool get _groupsDirty => _groups.toJson().toString() != _groupsSaved.toJson().toString();
  bool get _exceptionsDirty => _exceptions.toJson().toString() != _exceptionsSaved.toJson().toString();

  Future<void> _saveGroups() async {
    setState(() => _saving = true);
    final res = await ProcedureExtrasApi.saveSetting(widget.service.dio, key: 'catalog.group', value: _groups.toJson(), expectedVersion: _groupsVersion);
    if (!mounted) return;
    setState(() => _saving = false);
    if (res.entry != null) {
      setState(() {
        _groups = ProcedureGroupCatalogDraft.fromJson(res.entry!.value);
        _groupsSaved = ProcedureGroupCatalogDraft.fromJson(res.entry!.value);
        _groupsVersion = res.entry!.version;
      });
      _snack('procedure.settings.saved'.tr());
    } else {
      _snack(res.error ?? 'procedure.settings.save_failed'.tr(), error: true);
    }
  }

  Future<void> _saveExceptions() async {
    setState(() => _saving = true);
    final res = await ProcedureExtrasApi.saveSetting(widget.service.dio, key: 'approval.exceptions', value: _exceptions.toJson(), expectedVersion: _exceptionsVersion);
    if (!mounted) return;
    setState(() => _saving = false);
    if (res.entry != null) {
      setState(() {
        _exceptions = ProcedureExceptionCatalogDraft.fromJson(res.entry!.value);
        _exceptionsSaved = ProcedureExceptionCatalogDraft.fromJson(res.entry!.value);
        _exceptionsVersion = res.entry!.version;
      });
      _snack('procedure.settings.saved'.tr());
    } else {
      _snack(res.error ?? 'procedure.settings.save_failed'.tr(), error: true);
    }
  }

  Future<String?> _askText(String title, String hint) {
    final controller = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(controller: controller, autofocus: true, decoration: InputDecoration(hintText: hint, border: const OutlineInputBorder())),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text('common.cancel'.tr())),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, controller.text.trim()), child: Text('common.add'.tr())),
        ],
      ),
    );
  }

  Future<void> _addGroup() async {
    final label = await _askText('procedure.settings.group_add'.tr(), 'procedure.settings.group_hint'.tr());
    if (label == null || !mounted) return;
    final error = _groups.validateNew(label);
    if (error != null) {
      _snack(error, error: true);
      return;
    }
    setState(() => _groups = _groups.withAdded(label));
  }

  Future<void> _addException() async {
    final nameController = TextEditingController();
    String? role;
    String? subject;
    final created = await showDialog<ProcedureExceptionItem>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text('procedure.settings.exc_add'.tr()),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(controller: nameController, decoration: InputDecoration(labelText: 'procedure.settings.exc_name'.tr(), border: const OutlineInputBorder(), isDense: true)),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  children: [
                    for (final r in ProcedureSettingsLogic.exceptionRoles)
                      ChoiceChip(label: Text(r.label), selected: role == r.value, onSelected: (_) => setLocal(() => role = r.value)),
                  ],
                ),
                const SizedBox(height: 10),
                OutlinedButton(
                  onPressed: () async {
                    final res = await showProcedureOptionPicker<String>(
                      ctx,
                      title: 'procedure.settings.exc_subject'.tr(),
                      selected: subject,
                      options: [for (final s in _subjects) ProcedureOption(value: s.key, label: s.label, subtitle: s.description)],
                    );
                    if (res?.value != null) setLocal(() => subject = res!.value);
                  },
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(subject == null ? 'procedure.settings.exc_subject'.tr() : _subjects.firstWhere((s) => s.key == subject).label, maxLines: 1, overflow: TextOverflow.ellipsis),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: Text('common.cancel'.tr())),
            ElevatedButton(
              onPressed: () {
                final error = _exceptions.validateNew(name: nameController.text, role: role, subjectKey: subject);
                if (error != null) {
                  ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text(error), behavior: SnackBarBehavior.floating));
                  return;
                }
                final picked = _subjects.firstWhere((s) => s.key == subject);
                Navigator.pop(
                  ctx,
                  ProcedureExceptionItem(
                    id: ProcedureSettingsLogic.newId(),
                    name: nameController.text.trim(),
                    role: role!,
                    subjectType: picked.type,
                    subjectId: picked.id,
                    subjectLabel: picked.label,
                    isActive: true,
                    sortOrder: 0,
                  ),
                );
              },
              child: Text('common.add'.tr()),
            ),
          ],
        ),
      ),
    );
    nameController.dispose();
    if (created != null && mounted) setState(() => _exceptions = _exceptions.withAdded(created));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: WebPalette.neutral50,
      appBar: AppBar(
        backgroundColor: AppColors.slate900,
        foregroundColor: Colors.white,
        title: Text('procedure.settings.title'.tr(), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
        bottom: TabBar(
          controller: _tabs,
          labelColor: Colors.white,
          unselectedLabelColor: AppColors.slate400,
          indicatorColor: Colors.white,
          tabs: [Tab(text: 'procedure.settings.tab_groups'.tr()), Tab(text: 'procedure.settings.tab_exceptions'.tr())],
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _loadError != null
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(_loadError!, textAlign: TextAlign.center, style: const TextStyle(color: WebPalette.danger500)),
                      const SizedBox(height: 8),
                      ElevatedButton(onPressed: _load, child: Text('common.retry'.tr())),
                    ],
                  ),
                )
              : TabBarView(controller: _tabs, children: [_buildGroups(), _buildExceptions()]),
    );
  }

  Widget _saveBar({required bool dirty, required VoidCallback onSave, required VoidCallback onReset}) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      decoration: const BoxDecoration(color: Colors.white, border: Border(top: BorderSide(color: WebPalette.neutral200))),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            TextButton(onPressed: dirty && !_saving ? onReset : null, child: Text('procedure.settings.reset'.tr())),
            const Spacer(),
            ElevatedButton(
              onPressed: dirty && !_saving ? onSave : null,
              child: _saving ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : Text('procedure.settings.save'.tr()),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildGroups() {
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(12),
            children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text('procedure.settings.auto_assign'.tr(), style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
                value: _groups.autoAssignEnabled,
                onChanged: (v) => setState(() => _groups = _groups.copyWith(autoAssignEnabled: v)),
              ),
              for (var i = 0; i < _groups.options.length; i++) _groupTile(i),
              if (_groups.options.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: Center(child: Text('procedure.settings.groups_empty'.tr(), style: const TextStyle(color: WebPalette.neutral400))),
                ),
              Align(alignment: Alignment.centerLeft, child: TextButton.icon(onPressed: _addGroup, icon: const Icon(LucideIcons.plus), label: Text('procedure.settings.group_add'.tr()))),
            ],
          ),
        ),
        _saveBar(dirty: _groupsDirty, onSave: _saveGroups, onReset: () => setState(() => _groups = _groupsSaved)),
      ],
    );
  }

  Widget _groupTile(int index) {
    final option = _groups.options[index];
    final inUse = widget.usedGroupCodes.contains(option.code);
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextFormField(
                    key: ValueKey('g-${option.code}'),
                    initialValue: option.label,
                    onChanged: (v) => setState(() => _groups = _groups.withLabel(index, v)),
                    style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
                    decoration: const InputDecoration(isDense: true, border: InputBorder.none),
                  ),
                  Text(option.code, style: const TextStyle(fontSize: 11, color: WebPalette.neutral400)),
                ],
              ),
            ),
            Switch(value: option.isActive, onChanged: (v) => setState(() => _groups = _groups.withActive(index, v))),
            if (inUse)
              Padding(padding: const EdgeInsets.symmetric(horizontal: 6), child: Text('procedure.settings.in_use'.tr(), style: const TextStyle(fontSize: 10.5, color: WebPalette.neutral500)))
            else
              IconButton(icon: const Icon(LucideIcons.trash2, size: 20, color: WebPalette.danger500), onPressed: () => setState(() => _groups = _groups.withoutIndex(index))),
          ],
        ),
      ),
    );
  }

  Widget _buildExceptions() {
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(12),
            children: [
              Text('procedure.settings.exc_hint'.tr(), style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral500)),
              const SizedBox(height: 8),
              for (var i = 0; i < _exceptions.items.length; i++) _exceptionTile(i),
              if (_exceptions.items.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: Center(child: Text('procedure.settings.exc_empty'.tr(), style: const TextStyle(color: WebPalette.neutral400))),
                ),
              Align(alignment: Alignment.centerLeft, child: TextButton.icon(onPressed: _addException, icon: const Icon(LucideIcons.plus), label: Text('procedure.settings.exc_add'.tr()))),
            ],
          ),
        ),
        _saveBar(dirty: _exceptionsDirty, onSave: _saveExceptions, onReset: () => setState(() => _exceptions = _exceptionsSaved)),
      ],
    );
  }

  Widget _exceptionTile(int index) {
    final item = _exceptions.items[index];
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    key: ValueKey('e-${item.id}'),
                    initialValue: item.name,
                    onChanged: (v) => setState(() => _exceptions = _exceptions.withName(index, v)),
                    style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                    decoration: const InputDecoration(isDense: true, border: InputBorder.none),
                  ),
                ),
                IconButton(icon: const Icon(LucideIcons.arrowUp, size: 18), onPressed: index == 0 ? null : () => setState(() => _exceptions = _exceptions.moved(index, -1))),
                IconButton(icon: const Icon(LucideIcons.arrowDown, size: 18), onPressed: index == _exceptions.items.length - 1 ? null : () => setState(() => _exceptions = _exceptions.moved(index, 1))),
                IconButton(icon: const Icon(LucideIcons.trash2, size: 20, color: WebPalette.danger500), onPressed: () => setState(() => _exceptions = _exceptions.withoutIndex(index))),
              ],
            ),
            Wrap(
              spacing: 6,
              children: [
                for (final r in ProcedureSettingsLogic.exceptionRoles)
                  ChoiceChip(label: Text(r.label, style: const TextStyle(fontSize: 11.5)), selected: item.role == r.value, onSelected: (_) => setState(() => _exceptions = _exceptions.withRole(index, r.value))),
              ],
            ),
            Row(
              children: [
                Expanded(
                  child: TextButton.icon(
                    style: TextButton.styleFrom(alignment: Alignment.centerLeft, padding: EdgeInsets.zero),
                    onPressed: () async {
                      final res = await showProcedureOptionPicker<String>(
                        context,
                        title: 'procedure.settings.exc_subject'.tr(),
                        selected: '${item.subjectType}:${item.subjectId}',
                        options: [for (final s in _subjects) ProcedureOption(value: s.key, label: s.label, subtitle: s.description)],
                      );
                      final picked = res?.value == null ? null : _subjects.where((s) => s.key == res!.value).firstOrNull;
                      if (picked != null && mounted) setState(() => _exceptions = _exceptions.withSubject(index, picked));
                    },
                    icon: const Icon(LucideIcons.user, size: 16),
                    label: Text(item.subjectLabel, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5)),
                  ),
                ),
                Switch(value: item.isActive, onChanged: (v) => setState(() => _exceptions = _exceptions.withActive(index, v))),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

