import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../../core/i18n/app_i18n.dart';
import '../../../../../core/utils/app_toast.dart';
import '../../../../../shared/widgets/in_app_file_viewer_screen.dart';
import '../../../data/datasources/workspace_report_center_api.dart';
import '../../../data/models/workspace_models.dart';
import '../../../data/services/workspace_service.dart';
import '../../../domain/models/report_center_models.dart';
import 'report_document_view.dart';
import 'report_params_form.dart';
import 'report_tone_colors.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Một báo cáo đang mở: form tham số, xem trước (vẽ native từ `ReportDocument`) và các nút xuất Excel / PDF / CSV.
class ReportRunnerScreen extends StatefulWidget {
  final ReportCenterCatalogItem item;
  final bool canSeeMoney;
  final WorkspaceReportCenterApi api;
  final List<ProjectItem> projects;
  final WorkspaceService? service;

  /// Mở tệp đã xuất (PDF trong trình xem chung, còn lại chia sẻ); thay được khi kiểm thử.
  final Future<void> Function(BuildContext context, ReportCenterFile file)? openFile;

  const ReportRunnerScreen({
    super.key,
    required this.item,
    required this.api,
    required this.projects,
    this.service,
    this.canSeeMoney = true,
    this.openFile,
  });

  @override
  State<ReportRunnerScreen> createState() => _ReportRunnerScreenState();
}

class _ReportRunnerScreenState extends State<ReportRunnerScreen> {
  late ReportCenterForm _form = ReportCenterForm.initial(widget.item.key);
  ReportParamLookups _lookups = const ReportParamLookups();
  ReportDocument? _doc;
  bool _loading = false;
  String? _error;
  String? _exporting;
  int _seq = 0;
  Timer? _debounce;

  ReportCenterCatalogItem get _item => widget.item;

  @override
  void initState() {
    super.initState();
    _lookups = ReportParamLookups(
      projects: ReportParamLookups.projectOptions(widget.projects),
      groups: [ReportOption(reportCenterNoGroup, 'workspace.report_center.param.no_group'.tr())],
    );
    _loadLookups();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  Future<void> _loadLookups() async {
    final service = widget.service;
    if (service == null) return;
    var next = _lookups;
    if (_item.uses(ReportParam.unit)) {
      try {
        final units = await service.getDepartments();
        next = ReportParamLookups(
          projects: next.projects,
          units: [for (final u in units) ReportOption(u.id, u.name, u.parentPath)],
          people: next.people,
          customers: next.customers,
          groups: next.groups,
        );
      } catch (_) {}
    }
    if (_item.uses(ReportParam.person)) {
      try {
        final dir = await service.getDirectory();
        if (dir != null) {
          next = ReportParamLookups(
            projects: next.projects,
            units: next.units,
            people: [
              for (final p in dir.people)
                ReportOption(
                  p.userId,
                  p.displayName,
                  [if (p.positionName != null) p.positionName!, ...p.unitNames].join(' · '),
                ),
            ],
            customers: next.customers,
            groups: next.groups,
          );
        }
      } catch (_) {}
    }
    if (_item.uses(ReportParam.customer)) {
      try {
        final list = await service.getCustomers();
        next = ReportParamLookups(
          projects: next.projects,
          units: next.units,
          people: next.people,
          customers: [for (final c in list) ReportOption(c.id, c.name)],
          groups: next.groups,
        );
      } catch (_) {}
    }
    if (_item.uses(ReportParam.projectType)) {
      try {
        final groups = await service.getProjectGroups();
        next = ReportParamLookups(
          projects: next.projects,
          units: next.units,
          people: next.people,
          customers: next.customers,
          groups: [...next.groups, for (final g in groups) ReportOption(g, g)],
        );
      } catch (_) {}
    }
    if (mounted) setState(() => _lookups = next);
  }

  String? get _blocked => _form.validate(_item);

  void _onFormChanged(ReportCenterForm next) {
    setState(() => _form = next);
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), _load);
  }

  Future<void> _load() async {
    final run = ++_seq;
    if (_blocked != null) {
      setState(() {
        _doc = null;
        _error = null;
        _loading = false;
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    final res = await widget.api.run(_item.key, _form.toQuery(_item));
    if (!mounted || run != _seq) return;
    setState(() {
      _loading = false;
      if (res.ok && res.data != null) {
        _doc = res.data;
      } else {
        _doc = null;
        _error = res.error ?? 'workspace.report_center.err.load'.tr();
      }
    });
  }

  Future<void> _export(String format) async {
    if (_blocked != null || _exporting != null) return;
    setState(() => _exporting = format);
    try {
      final res = await widget.api.export(_item.key, format, _form.toQuery(_item));
      if (!mounted) return;
      if (!res.ok || res.data == null) {
        AppToast.error(context, res.error ?? 'workspace.report_center.err.export'.tr());
        return;
      }
      await (widget.openFile ?? _defaultOpen)(context, res.data!);
    } catch (_) {
      if (mounted) AppToast.error(context, 'workspace.report_center.err.export'.tr());
    } finally {
      if (mounted) setState(() => _exporting = null);
    }
  }

  /// PDF xem ngay trong trình xem tệp chung của app; Excel / CSV lưu tệp tạm rồi chia sẻ / mở bằng ứng dụng khác.
  static Future<void> _defaultOpen(BuildContext context, ReportCenterFile file) async {
    if (file.format == 'pdf') {
      await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => InAppFileViewerScreen(
          fileName: file.fileName,
          initialBytes: file.bytes,
          contentType: file.mime,
        ),
      ));
      return;
    }
    XFile xfile;
    try {
      final dir = await getTemporaryDirectory();
      final saved = await File('${dir.path}/${file.fileName}').writeAsBytes(file.bytes, flush: true);
      xfile = XFile(saved.path, mimeType: file.mime, name: file.fileName);
    } catch (_) {
      xfile = XFile.fromData(file.bytes, mimeType: file.mime, name: file.fileName);
    }
    await SharePlus.instance.share(ShareParams(files: [xfile], fileNameOverrides: [file.fileName]));
  }

  Widget _exportButton(String format, String label, IconData icon) {
    final enabled = _blocked == null && _exporting == null && _item.canExport(format);
    final busy = _exporting == format;
    return OutlinedButton.icon(
      onPressed: enabled ? () => _export(format) : null,
      icon: busy
          ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
          : Icon(icon, size: 16),
      label: Text(label, style: const TextStyle(fontSize: 12.5)),
      style: OutlinedButton.styleFrom(visualDensity: VisualDensity.compact),
    );
  }

  @override
  Widget build(BuildContext context) {
    final blocked = _blocked;
    final moneyHidden = _item.hasMoney && !widget.canSeeMoney;
    return Scaffold(
      backgroundColor: WebPalette.neutral50,
      appBar: AppBar(
        title: Text(_item.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        actions: [
          IconButton(
            tooltip: 'workspace.report_center.reload'.tr(),
            icon: const Icon(LucideIcons.refreshCw),
            onPressed: blocked == null && !_loading ? _load : null,
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 28),
          children: [
            if (_item.description.isNotEmpty)
              Text(_item.description, style: const TextStyle(fontSize: 12.5, color: ReportToneColors.muted)),
            if (moneyHidden)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text('workspace.report_center.no_money'.tr(),
                    style: const TextStyle(fontSize: 12, color: WebPalette.warning700Xb45309)),
              ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                border: Border.all(color: ReportToneColors.border),
                borderRadius: BorderRadius.circular(10),
              ),
              child: ReportParamsForm(item: _item, form: _form, lookups: _lookups, onChanged: _onFormChanged),
            ),
            const SizedBox(height: 10),
            Wrap(spacing: 8, runSpacing: 4, children: [
              _exportButton('xlsx', 'workspace.report_center.export_excel'.tr(), LucideIcons.table2),
              _exportButton('pdf', 'workspace.report_center.export_pdf'.tr(), LucideIcons.fileText),
              _exportButton('csv', 'workspace.report_center.export_csv'.tr(), LucideIcons.fileText),
            ]),
            if (blocked != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(blocked, style: const TextStyle(fontSize: 12.5, color: WebPalette.warning700Xb45309)),
              ),
            if (_error != null) _errorBox(_error!),
            if (_loading && _doc == null)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 36),
                child: Center(child: CircularProgressIndicator()),
              ),
            if (_doc != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Opacity(opacity: _loading ? 0.5 : 1, child: ReportDocumentView(doc: _doc!)),
              ),
          ],
        ),
      ),
    );
  }

  Widget _errorBox(String message) => Container(
        width: double.infinity,
        margin: const EdgeInsets.only(top: 12),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: WebPalette.danger50Xfef2f2,
          border: Border.all(color: WebPalette.danger100Xfecaca),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Icon(LucideIcons.circleAlert, size: 18, color: WebPalette.danger500),
            const SizedBox(width: 6),
            Expanded(child: Text(message, style: const TextStyle(fontSize: 13, color: WebPalette.danger600Xb91c1c))),
          ]),
          const SizedBox(height: 6),
          TextButton(onPressed: _load, child: Text('workspace.report_center.retry'.tr())),
        ]),
      );
}
