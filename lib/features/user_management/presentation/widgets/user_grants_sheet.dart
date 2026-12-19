import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';
import 'package:flutter/material.dart';
import '../../../../core/i18n/app_i18n.dart';
import '../../../auth/data/models/platform_models.dart';
import '../../data/user_security_service.dart';
import '../../domain/user_security_models.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Bổ sung quyền hạn ngoài vai trò cho một người dùng (web `UserPermissionGrantsDialog`).
/// Quyền đã có từ vai trò đang gán bị khoá; quyền bổ sung trùng vai trò vẫn bỏ chọn được để gỡ.
class UserGrantsSheet extends StatefulWidget {
  final String userId;
  final String userName;
  final List<TenantRole> roles;
  final List<TenantPermission> permissions;
  final List<TenantRole> selectedRoles;
  final List<PermissionActionDef> catalog;
  final Map<String, String> userNameById;

  const UserGrantsSheet({
    super.key,
    required this.userId,
    required this.userName,
    required this.roles,
    required this.permissions,
    required this.selectedRoles,
    required this.catalog,
    required this.userNameById,
  });

  /// Trả `true` khi đã lưu.
  static Future<bool?> show(BuildContext context, UserGrantsSheet sheet) => showAppModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.white,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
        builder: (_) => sheet,
      );

  @override
  State<UserGrantsSheet> createState() => _UserGrantsSheetState();
}

class _UserGrantsSheetState extends State<UserGrantsSheet> {
  UserGrants? _loaded;
  Set<String>? _edited;
  String? _error;
  bool _saving = false;
  String _query = '';
  final Set<String> _open = {};

  Set<String> get _draft => _edited ?? {...?_loaded?.actionKeys};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final g = await UserSecurityService.instance.grants(widget.userId);
      if (mounted) setState(() => _loaded = g);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  List<PermissionActionDef> get _grantable => grantableActions(widget.catalog);

  bool _matches(PermissionActionDef a) {
    final q = foldQuery(_query);
    return q.isEmpty || foldQuery('${a.label} ${a.key} ${a.group}').contains(q);
  }

  Future<void> _save() async {
    final loaded = _loaded;
    if (_saving || loaded == null) return;
    setState(() => _saving = true);
    try {
      await UserSecurityService.instance.saveGrants(widget.userId, _draft.toList());
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('users.sec.grants_saved'.tr(args: {'name': widget.userName}))));
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  Widget _row(PermissionActionDef a) {
    final holders = rolesHoldingAction(a.key, widget.selectedRoles, widget.permissions);
    final checked = _draft.contains(a.key);
    final info = _loaded?.grants.where((g) => g.actionKey == a.key).firstOrNull;
    final locked = holders.isNotEmpty;
    final disabled = _saving || _loaded == null || (locked && !checked);
    final isGrant = _loaded?.actionKeys.contains(a.key) == true;
    final by = info?.grantedBy == null ? null : widget.userNameById[info!.grantedBy];
    return CheckboxListTile(
      dense: true,
      controlAffinity: ListTileControlAffinity.leading,
      activeColor: WebPalette.warning500Xea580c, checkColor: Colors.white,
      value: checked,
      onChanged: disabled ? null : (_) => setState(() => _edited = toggleGrant(_draft, a.key)),
      title: Text(a.label, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
      subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(a.key, style: const TextStyle(fontSize: 11, color: WebPalette.neutral400, fontFamily: 'monospace')),
        if (locked) Text('users.sec.from_role'.tr(args: {'roles': holders.join(', ')}), style: const TextStyle(fontSize: 12, color: WebPalette.neutral600)),
        if (checked && isGrant && info != null)
          Text(
            [
              'users.sec.granted'.tr(),
              if (by != null) 'users.sec.granted_by'.tr(args: {'name': by}),
              if (info.grantedAt != null) 'users.sec.granted_on'.tr(args: {'date': _date(info.grantedAt!)}),
            ].join(' '),
            style: const TextStyle(fontSize: 12, color: WebPalette.warning700X9a3412),
          ),
      ]),
    );
  }

  String _date(DateTime d) => '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

  @override
  Widget build(BuildContext context) {
    final grantable = _grantable;
    final byKey = {for (final a in grantable) a.key: a};
    final sections = buildRoleSections(widget.roles, widget.permissions, grantable);
    final unassigned = buildUnassignedGroups(widget.roles, widget.permissions, grantable);
    final q = foldQuery(_query);
    final assigned = widget.selectedRoles.map((r) => r.id).toSet();
    final diff = diffGrants(_loaded?.actionKeys ?? const [], _draft);

    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.9,
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('users.sec.grants_title'.tr(), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              const SizedBox(height: 2),
              Text('users.sec.grants_for'.tr(args: {'name': widget.userName}), style: const TextStyle(fontSize: 13, color: WebPalette.neutral500)),
              const SizedBox(height: 10),
              TextField(
                decoration: InputDecoration(
                  hintText: 'users.sec.grants_search'.tr(),
                  prefixIcon: const Icon(LucideIcons.search, size: 20),
                  isDense: true,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                ),
                onChanged: (v) => setState(() => _query = v),
              ),
              const SizedBox(height: 6),
              Text('users.sec.grants_selected'.tr(args: {'n': _draft.length}), style: const TextStyle(fontSize: 12.5, color: WebPalette.neutral600)),
            ]),
          ),
          Expanded(
            child: _error != null
                ? Center(child: Padding(padding: const EdgeInsets.all(16), child: Column(mainAxisSize: MainAxisSize.min, children: [Text(_error!, style: const TextStyle(color: WebPalette.danger600Xb91c1c)), TextButton(onPressed: _load, child: Text('common.retry'.tr()))])))
                : _loaded == null
                    ? const Center(child: CircularProgressIndicator())
                    : ListView(padding: const EdgeInsets.fromLTRB(8, 0, 8, 12), children: [
                        Padding(padding: const EdgeInsets.fromLTRB(8, 4, 8, 4), child: Text('users.sec.by_role'.tr(), style: const TextStyle(fontWeight: FontWeight.w800))),
                        for (final s in sections)
                          Builder(builder: (_) {
                            final shown = [for (final k in s.actionKeys) if (byKey[k] != null && _matches(byKey[k]!)) byKey[k]!];
                            if (q.isNotEmpty && shown.isEmpty) return const SizedBox.shrink();
                            final expanded = q.isNotEmpty || _open.contains(s.role.id);
                            final picked = s.actionKeys.where(_draft.contains).length;
                            return Container(
                              margin: const EdgeInsets.fromLTRB(8, 4, 8, 4),
                              decoration: BoxDecoration(border: Border.all(color: WebPalette.neutral200), borderRadius: BorderRadius.circular(10)),
                              child: Column(children: [
                                InkWell(
                                  onTap: () => setState(() => _open.contains(s.role.id) ? _open.remove(s.role.id) : _open.add(s.role.id)),
                                  child: Padding(
                                    padding: const EdgeInsets.all(10),
                                    child: Row(children: [
                                      Icon(expanded ? LucideIcons.chevronDown : LucideIcons.chevronRight, size: 20),
                                      const SizedBox(width: 6),
                                      Expanded(child: Text(s.role.name, style: const TextStyle(fontWeight: FontWeight.w700))),
                                      if (assigned.contains(s.role.id))
                                        Container(
                                          margin: const EdgeInsets.only(right: 8),
                                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                                          decoration: BoxDecoration(color: WebPalette.neutral100Xeff6ff, borderRadius: BorderRadius.circular(6)),
                                          child: Text('users.sec.assigned'.tr(), style: const TextStyle(fontSize: 11, color: WebPalette.info600X1d4ed8, fontWeight: FontWeight.w700)),
                                        ),
                                      Text('${picked > 0 ? '$picked/' : ''}${s.actionKeys.length}', style: const TextStyle(fontSize: 12, color: WebPalette.neutral500)),
                                    ]),
                                  ),
                                ),
                                if (expanded) ...shown.map(_row),
                              ]),
                            );
                          }),
                        Padding(padding: const EdgeInsets.fromLTRB(8, 12, 8, 4), child: Text('users.sec.unassigned'.tr(), style: const TextStyle(fontWeight: FontWeight.w800))),
                        for (final e in unassigned.entries)
                          Builder(builder: (_) {
                            final shown = e.value.where(_matches).toList();
                            if (shown.isEmpty) return const SizedBox.shrink();
                            return Container(
                              margin: const EdgeInsets.fromLTRB(8, 4, 8, 4),
                              decoration: BoxDecoration(border: Border.all(color: WebPalette.neutral200), borderRadius: BorderRadius.circular(10)),
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Padding(padding: const EdgeInsets.fromLTRB(12, 8, 12, 2), child: Text(e.key, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: WebPalette.neutral600))),
                                ...shown.map(_row),
                              ]),
                            );
                          }),
                      ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: Row(children: [
              Expanded(child: OutlinedButton(onPressed: _saving ? null : () => Navigator.pop(context, false), child: Text('common.cancel'.tr()))),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  onPressed: _saving || _loaded == null || !diff.changed ? null : _save,
                  child: _saving ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : Text('users.sec.grants_save'.tr()),
                ),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// Bỏ dấu, chữ thường: tìm quyền không phân biệt dấu.
String foldQuery(String input) {
  const from = 'àáảãạăằắẳẵặâầấẩẫậèéẻẽẹêềếểễệìíỉĩịòóỏõọôồốổỗộơờớởỡợùúủũụưừứửữựỳýỷỹỵđ';
  const to = 'aaaaaaaaaaaaaaaaaeeeeeeeeeeeiiiiiooooooooooooooooouuuuuuuuuuuyyyyyd';
  final b = StringBuffer();
  for (final r in input.trim().toLowerCase().runes) {
    final ch = String.fromCharCode(r);
    final i = from.indexOf(ch);
    b.write(i >= 0 ? to[i] : ch);
  }
  return b.toString();
}
