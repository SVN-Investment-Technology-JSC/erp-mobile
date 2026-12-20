import 'package:flutter/material.dart';

import '../../../../../core/i18n/app_i18n.dart';
import '../../../../../core/utils/app_toast.dart';
import '../../../../../shared/widgets/app_bottom_sheet.dart';
import '../../../data/datasources/workspace_report_center_api.dart';
import '../../../domain/models/report_center_models.dart';
import 'report_tone_colors.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';

/// Cài đặt Trung tâm báo cáo của tenant (web `ReportCenterSettings`): bật/tắt từng báo cáo và giới hạn người xem
/// (theo nhóm đối tượng hoặc chỉ quản trị). Chỉ người có quyền mới sửa được; máy chủ kiểm lại bằng `canEdit`.
Future<bool> showReportCenterSettingsSheet(BuildContext context, WorkspaceReportCenterApi api) async {
  final changed = await showAppModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
    builder: (ctx) => _SettingsBody(api: api),
  );
  return changed == true;
}

class _SettingsBody extends StatefulWidget {
  final WorkspaceReportCenterApi api;
  const _SettingsBody({required this.api});

  @override
  State<_SettingsBody> createState() => _SettingsBodyState();
}

class _SettingsBodyState extends State<_SettingsBody> {
  ReportCenterSettingsView? _view;
  List<ReportCenterSetting> _drafts = const [];
  String? _error;
  bool _saving = false;
  bool _saved = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    final res = await widget.api.settings();
    if (!mounted) return;
    setState(() {
      if (res.ok && res.data != null) {
        _view = res.data;
        _drafts = [for (final c in res.data!.catalog) res.data!.settingOf(c.key)];
      } else {
        _error = res.error ?? 'workspace.report_center.settings.load_failed'.tr();
      }
    });
  }

  bool get _dirty {
    final view = _view;
    if (view == null) return false;
    for (final d in _drafts) {
      final o = view.settingOf(d.key);
      if (o.enabled != d.enabled || o.viewers != d.viewers) return true;
    }
    return false;
  }

  void _patch(String key, ReportCenterSetting Function(ReportCenterSetting) change) {
    setState(() => _drafts = [for (final d in _drafts) d.key == key ? change(d) : d]);
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    final res = await widget.api.saveSettings(_drafts);
    if (!mounted) return;
    setState(() => _saving = false);
    if (res.ok && res.data != null) {
      AppToast.success(context, 'workspace.report_center.settings.saved'.tr());
      _saved = true;
      Navigator.pop(context, true);
    } else {
      setState(() => _error = res.error ?? 'workspace.report_center.settings.save_failed'.tr());
    }
  }

  @override
  Widget build(BuildContext context) {
    final view = _view;
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.85),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 8, 6),
            child: Row(children: [
              Expanded(
                child: Text('workspace.report_center.settings.title'.tr(),
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: ReportToneColors.ink)),
              ),
              TextButton(onPressed: () => Navigator.pop(context, _saved), child: Text('workspace.report_center.close'.tr())),
            ]),
          ),
          const Divider(height: 1),
          if (view == null)
            Padding(
              padding: const EdgeInsets.all(28),
              child: _error != null
                  ? Column(mainAxisSize: MainAxisSize.min, children: [
                      Text(_error!, style: const TextStyle(color: WebPalette.danger600Xb91c1c)),
                      TextButton(onPressed: _load, child: Text('workspace.report_center.retry'.tr())),
                    ])
                  : const CircularProgressIndicator(),
            )
          else ...[
            Flexible(
              child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 8), children: [
                Text('workspace.report_center.settings.intro'.tr(),
                    style: const TextStyle(fontSize: 12.5, color: ReportToneColors.muted)),
                for (final report in view.catalog) _reportCard(view, report),
                if (!view.canEdit)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text('workspace.report_center.settings.read_only'.tr(),
                        style: const TextStyle(fontSize: 12.5, color: ReportToneColors.muted)),
                  ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text(_error!, style: const TextStyle(fontSize: 12.5, color: WebPalette.danger600Xb91c1c)),
                  ),
              ]),
            ),
            if (view.canEdit)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: _dirty && !_saving ? _save : null,
                    child: Text(_saving
                        ? 'workspace.report_center.settings.saving'.tr()
                        : 'workspace.report_center.settings.save'.tr()),
                  ),
                ),
              ),
          ],
        ]),
      ),
    );
  }

  Widget _reportCard(ReportCenterSettingsView view, ReportCenterCatalogItem report) {
    final draft = _drafts.firstWhere((d) => d.key == report.key, orElse: () => ReportCenterSetting(key: report.key));
    final editable = view.canEdit;
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        border: Border.all(color: ReportToneColors.border),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(report.name, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
              Text(report.audience.label, style: const TextStyle(fontSize: 11.5, color: ReportToneColors.muted)),
            ]),
          ),
          Switch(
            value: draft.enabled,
            onChanged: editable ? (v) => _patch(report.key, (d) => d.copyWith(enabled: v)) : null,
          ),
        ]),
        if (report.description.isNotEmpty)
          Text(report.description, style: const TextStyle(fontSize: 12, color: ReportToneColors.muted)),
        const SizedBox(height: 8),
        Wrap(spacing: 6, children: [
          ChoiceChip(
            label: Text('workspace.report_center.settings.viewers_default'.tr(), style: const TextStyle(fontSize: 12)),
            selected: draft.viewers == 'default',
            onSelected: editable && draft.enabled ? (_) => _patch(report.key, (d) => d.copyWith(viewers: 'default')) : null,
          ),
          ChoiceChip(
            label: Text('workspace.report_center.settings.viewers_admins'.tr(), style: const TextStyle(fontSize: 12)),
            selected: draft.viewers == 'admins',
            onSelected: editable && draft.enabled ? (_) => _patch(report.key, (d) => d.copyWith(viewers: 'admins')) : null,
          ),
        ]),
      ]),
    );
  }
}
