import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../data/datasources/workspace_custom_reports_api.dart';
import '../../../data/models/workspace_models.dart';
import '../../../data/services/workspace_service.dart';
import '../../../domain/models/custom_report_models.dart';
import '../../../domain/models/workspace_report_models.dart';
import '../../../domain/workspace_search.dart';
import '../../utils/custom_report_excel.dart';
import '../searchable_dropdown_field.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

const Color _blue = WebPalette.info500;
const Color _border = WebPalette.neutral200;
const Color _muted = WebPalette.neutral500;
const Color _ink = WebPalette.neutral900;

/// Kỳ của DỰ ÁN (thanh kỳ thứ hai): thêm "Tất cả" = toàn bộ dự án từ trước đến giờ.
enum _ProjectPeriod { all, month, quarter, year, custom }

/// Một báo cáo riêng của công ty (web `CustomReportView`): chọn kỳ, tải tài liệu (máy chủ tự kẹp phạm vi theo người
/// xem), vẽ khối, chọn cột hiển thị (nhớ riêng từng báo cáo) và xuất Excel từ chính tài liệu đó.
class WorkspaceCustomReportView extends StatefulWidget {
  final CustomReportListItem report;
  final List<ProjectItem> projects;
  final WorkspaceService service;
  final WorkspaceCustomReportsApi? api;

  const WorkspaceCustomReportView({
    super.key,
    required this.report,
    required this.projects,
    required this.service,
    this.api,
  });

  @override
  State<WorkspaceCustomReportView> createState() => _WorkspaceCustomReportViewState();
}

class _WorkspaceCustomReportViewState extends State<WorkspaceCustomReportView> {
  late final WorkspaceCustomReportsApi _api = widget.api ?? WorkspaceCustomReportsApi();

  ReportPeriodPreset _preset = ReportPeriodPreset.month;
  late String _from;
  late String _to;
  _ProjectPeriod _projectPreset = _ProjectPeriod.all;
  String? _projectFrom;
  String? _projectTo;

  String? _projectId;
  String? _group;
  String? _status;
  String? _userId;
  bool _latest = false;

  List<String> _groups = const [];
  List<WorkspaceDirectoryPerson> _people = const [];

  CustomReportDocument? _doc;
  Set<String> _hidden = {};
  bool _loading = false;
  bool _exporting = false;
  String? _error;
  int _loadSeq = 0;

  CustomReportListItem get _report => widget.report;

  @override
  void initState() {
    super.initState();
    final range = WorkspaceReportDateHelper.getPresetRange(_preset);
    _from = range.from;
    _to = range.to;
    _status = _report.defaultStatus;
    _loadHidden();
    _loadLookups();
    _load();
  }

  Future<void> _loadHidden() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getStringList(CustomReportLogic.hiddenColumnsStorageKey(_report.key)) ?? const [];
      if (mounted) setState(() => _hidden = saved.toSet());
    } catch (_) {
      // Không đọc được bộ nhớ máy: hiện hết cột.
    }
  }

  Future<void> _saveHidden(Set<String> next) async {
    setState(() => _hidden = next);
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = CustomReportLogic.hiddenColumnsStorageKey(_report.key);
      if (next.isEmpty) {
        await prefs.remove(key);
      } else {
        await prefs.setStringList(key, next.toList());
      }
    } catch (_) {
      // Chỉ mất việc ghi nhớ, báo cáo vẫn dùng bình thường.
    }
  }

  Future<void> _loadLookups() async {
    if (_report.uses(CustomReportFilters.projectType)) {
      try {
        final groups = await widget.service.getProjectGroups();
        if (mounted) setState(() => _groups = groups);
      } catch (_) {}
    }
    if (_report.uses(CustomReportFilters.person)) {
      try {
        final dir = await widget.service.getDirectory();
        if (mounted && dir != null) setState(() => _people = dir.people);
      } catch (_) {}
    }
  }

  static String? _dayStartIso(String day) =>
      day.isEmpty ? null : DateTime.parse('${day}T00:00:00').toUtc().toIso8601String();
  static String? _dayEndIso(String day) =>
      day.isEmpty ? null : DateTime.parse('${day}T23:59:59').toUtc().toIso8601String();

  Future<void> _load() async {
    final seq = ++_loadSeq;
    setState(() {
      _loading = true;
      _error = null;
    });
    final usesProjectPeriod = _report.uses(CustomReportFilters.projectPeriod);
    final res = await _api.run(
      _report.key,
      CustomReportParams(
        from: _dayStartIso(_from),
        to: _dayEndIso(_to),
        projectFrom: usesProjectPeriod ? _projectFrom : null,
        projectTo: usesProjectPeriod ? _projectTo : null,
        projectId: _projectId,
        group: _group,
        status: _status,
        userId: _userId,
        latest: _latest,
      ),
    );
    if (!mounted || seq != _loadSeq) return;
    setState(() {
      _loading = false;
      if (res.ok && res.data != null) {
        _doc = res.data;
        _error = null;
      } else {
        _doc = null;
        _error = res.error ?? 'Không tải được báo cáo.';
      }
    });
  }

  Future<({String from, String to})?> _pickRange(String from, String to, String help) async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2015),
      lastDate: DateTime(now.year + 5),
      initialDateRange: DateTimeRange(
        start: DateTime.tryParse(from) ?? now,
        end: DateTime.tryParse(to) ?? now,
      ),
      helpText: help,
      cancelText: 'Huỷ',
      confirmText: 'Áp dụng',
    );
    if (picked == null) return null;
    return (
      from: WorkspaceReportDateHelper.formatKey(picked.start),
      to: WorkspaceReportDateHelper.formatKey(picked.end),
    );
  }

  Future<void> _onPreset(ReportPeriodPreset preset) async {
    if (preset == ReportPeriodPreset.custom) {
      final picked = await _pickRange(_from, _to, _report.periodLabel ?? 'Kỳ báo cáo');
      if (picked == null) return;
      setState(() {
        _preset = preset;
        _from = picked.from;
        _to = picked.to;
      });
    } else {
      final range = WorkspaceReportDateHelper.getPresetRange(preset);
      setState(() {
        _preset = preset;
        _from = range.from;
        _to = range.to;
      });
    }
    _load();
  }

  Future<void> _onProjectPreset(_ProjectPeriod preset) async {
    if (preset == _ProjectPeriod.custom) {
      final fallback = WorkspaceReportDateHelper.getPresetRange(ReportPeriodPreset.year);
      final picked = await _pickRange(_projectFrom ?? fallback.from, _projectTo ?? fallback.to, 'Dự án thực hiện trong kỳ');
      if (picked == null) return;
      setState(() {
        _projectPreset = preset;
        _projectFrom = picked.from;
        _projectTo = picked.to;
      });
    } else if (preset == _ProjectPeriod.all) {
      setState(() {
        _projectPreset = preset;
        _projectFrom = null;
        _projectTo = null;
      });
    } else {
      final range = WorkspaceReportDateHelper.getPresetRange(switch (preset) {
        _ProjectPeriod.month => ReportPeriodPreset.month,
        _ProjectPeriod.quarter => ReportPeriodPreset.quarter,
        _ => ReportPeriodPreset.year,
      });
      setState(() {
        _projectPreset = preset;
        _projectFrom = range.from;
        _projectTo = range.to;
      });
    }
    _load();
  }

  Future<void> _export(CustomReportDocument shown) async {
    setState(() => _exporting = true);
    try {
      await CustomReportExcel.share(shown);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Không xuất được tệp Excel: $e'), behavior: SnackBarBehavior.floating),
        );
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _openColumnPicker(List<CustomReportColumnChoice> choices) async {
    await showAppModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) {
          final visible = choices.where((c) => !_hidden.contains(c.key)).length;
          return SafeArea(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.75),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 8, 4),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Cột hiển thị ($visible/${choices.length})',
                            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: _ink),
                          ),
                        ),
                        TextButton(
                          onPressed: _hidden.isEmpty
                              ? null
                              : () async {
                                  await _saveHidden({});
                                  setSheet(() {});
                                },
                          child: const Text('Hiện tất cả'),
                        ),
                        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Xong')),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                  Flexible(
                    child: ListView(
                      shrinkWrap: true,
                      children: [
                        for (final choice in choices)
                          CheckboxListTile(
                            dense: true,
                            value: !_hidden.contains(choice.key),
                            controlAffinity: ListTileControlAffinity.leading,
                            title: Text(choice.label, style: const TextStyle(fontSize: 13.5)),
                            // Luôn giữ ít nhất một cột: ô cuối cùng bị khoá.
                            onChanged: (!_hidden.contains(choice.key) && visible <= 1)
                                ? null
                                : (_) async {
                                    await _saveHidden(CustomReportLogic.toggleColumn(_hidden, choice.key, choices));
                                    setSheet(() {});
                                  },
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  static String _fmtDay(String? ymd) {
    if (ymd == null || ymd.isEmpty) return '';
    final p = ymd.split('-');
    return p.length == 3 ? '${p[2]}/${p[1]}/${p[0]}' : ymd;
  }

  Widget _chip(String label, bool selected, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
          decoration: BoxDecoration(
            color: selected ? _blue : Colors.white,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: selected ? _blue : WebPalette.neutral300),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: selected ? FontWeight.bold : FontWeight.w500,
              color: selected ? Colors.white : WebPalette.neutral700,
            ),
          ),
        ),
      ),
    );
  }

  Widget _periodBar() {
    const labels = {
      ReportPeriodPreset.week: 'Tuần này',
      ReportPeriodPreset.month: 'Tháng này',
      ReportPeriodPreset.quarter: 'Quý này',
      ReportPeriodPreset.year: 'Năm nay',
      ReportPeriodPreset.custom: 'Tuỳ chọn',
    };
    return _section(
      title: _report.periodLabel ?? 'Kỳ báo cáo',
      chips: [for (final e in labels.entries) _chip(e.value, _preset == e.key, () => _onPreset(e.key))],
      rangeText: '${_fmtDay(_from)} – ${_fmtDay(_to)}',
    );
  }

  Widget _projectPeriodBar() {
    const labels = {
      _ProjectPeriod.all: 'Tất cả',
      _ProjectPeriod.month: 'Tháng này',
      _ProjectPeriod.quarter: 'Quý này',
      _ProjectPeriod.year: 'Năm nay',
      _ProjectPeriod.custom: 'Tuỳ chọn',
    };
    return _section(
      title: 'Dự án thực hiện trong kỳ',
      chips: [for (final e in labels.entries) _chip(e.value, _projectPreset == e.key, () => _onProjectPreset(e.key))],
      rangeText: _projectFrom == null ? 'Toàn bộ dự án từ trước đến giờ' : '${_fmtDay(_projectFrom)} – ${_fmtDay(_projectTo)}',
    );
  }

  Widget _section({required String title, required List<Widget> chips, required String rangeText}) {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: _ink)),
          const SizedBox(height: 6),
          SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: chips)),
          const SizedBox(height: 6),
          Row(
            children: [
              const Icon(LucideIcons.calendarDays, size: 14, color: _muted),
              const SizedBox(width: 4),
              Expanded(
                child: Text(rangeText, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: _muted)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _filters() {
    final widgets = <Widget>[];
    if (_report.uses(CustomReportFilters.project) && widget.projects.isNotEmpty) {
      ProjectItem? current;
      for (final p in widget.projects) {
        if (p.id == _projectId) current = p;
      }
      widgets.add(SearchableDropdownField<ProjectItem>(
        value: current,
        items: widget.projects,
        hintText: 'Tất cả dự án',
        icon: LucideIcons.briefcase,
        itemLabel: (p) => '${p.code} · ${p.name}',
        searchFields: projectSearchFields,
        onChanged: (p) {
          setState(() => _projectId = p.id);
          _load();
        },
        onClear: () {
          setState(() => _projectId = null);
          _load();
        },
        showClear: _projectId != null,
      ));
    }
    if (_report.uses(CustomReportFilters.projectType)) {
      widgets.add(SearchableDropdownField<String>(
        value: _group,
        items: [..._groups, customReportNoGroup],
        hintText: 'Mọi phân loại dự án',
        icon: LucideIcons.folderHeart,
        itemLabel: (g) => g == customReportNoGroup ? 'Chưa phân loại' : g,
        onChanged: (g) {
          setState(() => _group = g);
          _load();
        },
        onClear: () {
          setState(() => _group = null);
          _load();
        },
        showClear: _group != null,
      ));
    }
    if (_report.uses(CustomReportFilters.projectStatus)) {
      widgets.add(SearchableDropdownField<String>(
        value: _status,
        items: customReportProjectStatusLabels.keys.toList(),
        hintText: 'Mọi trạng thái',
        icon: LucideIcons.flag,
        itemLabel: (s) => customReportProjectStatusLabels[s] ?? s,
        onChanged: (s) {
          setState(() => _status = s);
          _load();
        },
        onClear: () {
          setState(() => _status = null);
          _load();
        },
        showClear: _status != null,
      ));
    }
    if (_report.uses(CustomReportFilters.person)) {
      WorkspaceDirectoryPerson? current;
      for (final p in _people) {
        if (p.userId == _userId) current = p;
      }
      widgets.add(SearchableDropdownField<WorkspaceDirectoryPerson>(
        value: current,
        items: _people,
        hintText: 'Mọi nhân viên',
        icon: LucideIcons.user,
        itemLabel: (p) => p.displayName,
        itemSubtitle: (p) {
          final parts = [if ((p.positionName ?? '').isNotEmpty) p.positionName!, if (p.unitNames.isNotEmpty) p.unitNames.join(', ')];
          return parts.isEmpty ? null : parts.join(' · ');
        },
        onChanged: (p) {
          setState(() => _userId = p.userId);
          _load();
        },
        onClear: () {
          setState(() => _userId = null);
          _load();
        },
        showClear: _userId != null,
      ));
    }
    if (_report.uses(CustomReportFilters.latestOnly)) {
      widgets.add(CheckboxListTile(
        dense: true,
        contentPadding: EdgeInsets.zero,
        controlAffinity: ListTileControlAffinity.leading,
        value: _latest,
        title: const Text('Mỗi dự án chỉ lấy báo cáo mới nhất trong kỳ', style: TextStyle(fontSize: 13)),
        onChanged: (v) {
          setState(() => _latest = v ?? false);
          _load();
        },
      ));
    }
    if (widgets.isEmpty) return const SizedBox.shrink();
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 8),
      child: Column(
        children: [
          for (final w in widgets) Padding(padding: const EdgeInsets.only(bottom: 8), child: w),
        ],
      ),
    );
  }

  Widget _toolbar(CustomReportDocument? shown, List<CustomReportColumnChoice> choices) {
    final visible = choices.where((c) => !_hidden.contains(c.key)).length;
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
      child: Wrap(
        spacing: 8,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          OutlinedButton.icon(
            onPressed: _loading ? null : _load,
            icon: _loading
                ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(LucideIcons.refreshCw, size: 16),
            label: const Text('Tải lại', style: TextStyle(fontSize: 12.5)),
          ),
          if (choices.length > 1)
            OutlinedButton.icon(
              onPressed: () => _openColumnPicker(choices),
              icon: const Icon(LucideIcons.columns3, size: 16),
              label: Text('Cột hiển thị ($visible/${choices.length})', style: const TextStyle(fontSize: 12.5)),
            ),
          FilledButton.icon(
            onPressed: shown == null || _exporting ? null : () => _export(shown),
            icon: _exporting
                ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Icon(LucideIcons.download, size: 16),
            label: const Text('Xuất Excel', style: TextStyle(fontSize: 12.5)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final doc = _doc;
    final choices = CustomReportLogic.columnChoices(doc);
    final shown = doc == null ? null : CustomReportLogic.withVisibleColumns(doc, _hidden);
    return RefreshIndicator(
      onRefresh: _load,
      color: _blue,
      child: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          _periodBar(),
          if (_report.uses(CustomReportFilters.projectPeriod)) ...[
            const Divider(height: 1, color: _border),
            _projectPeriodBar(),
          ],
          const Divider(height: 1, color: _border),
          _filters(),
          _toolbar(shown, choices),
          const Divider(height: 1, color: _border),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(_error!, style: const TextStyle(color: WebPalette.danger500, fontSize: 13)),
            ),
          if (_loading && doc == null)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 48),
              child: Center(child: CircularProgressIndicator(color: _blue)),
            ),
          if (doc != null && shown != null) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(doc.title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: _ink)),
                  if (doc.subtitle != null) ...[
                    const SizedBox(height: 4),
                    Text(doc.subtitle!, style: const TextStyle(fontSize: 12.5, color: _muted, height: 1.4)),
                  ],
                ],
              ),
            ),
            for (final block in shown.blocks) CustomReportBlockView(block: block),
          ],
        ],
      ),
    );
  }
}

/// Vẽ một khối của tài liệu báo cáo; mọi báo cáo riêng dùng chung (web `CustomReportBlockView`).
class CustomReportBlockView extends StatelessWidget {
  final CustomReportBlock block;
  const CustomReportBlockView({super.key, required this.block});

  @override
  Widget build(BuildContext context) {
    final b = block;
    return switch (b) {
      CustomReportKpisBlock() => _KpisView(block: b),
      CustomReportTableBlock() => _TableView(block: b),
      CustomReportBarsBlock() => _BarsView(block: b),
      CustomReportTextBlock() => _panel(
          b.title,
          Text(b.text, style: const TextStyle(fontSize: 13, color: WebPalette.neutral700, height: 1.4)),
        ),
    };
  }
}

Widget _panel(String? title, Widget child) {
  return Container(
    margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: _border),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (title != null) ...[
          Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: _ink)),
          const SizedBox(height: 8),
        ],
        child,
      ],
    ),
  );
}

class _KpisView extends StatelessWidget {
  final CustomReportKpisBlock block;
  const _KpisView({required this.block});

  static Color _tone(String tone) => switch (tone) {
        'good' => WebPalette.success600X059669,
        'warn' => WebPalette.warning600Xd97706,
        'bad' => WebPalette.danger500,
        _ => _ink,
      };

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (block.title != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(block.title!, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: _ink)),
            ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final item in block.items)
                Container(
                  constraints: const BoxConstraints(minWidth: 140),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: _border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(item.label, style: const TextStyle(fontSize: 11.5, color: _muted)),
                      const SizedBox(height: 2),
                      Text(item.value,
                          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: _tone(item.tone))),
                      if (item.hint != null)
                        Text(item.hint!, style: const TextStyle(fontSize: 11, color: WebPalette.neutral400)),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Bảng của báo cáo: cuộn ngang, bấm tiêu đề để sắp xếp, cột chữ dài xuống dòng; hiện dần từng trang để danh sách
/// dài (tới 5.000 dòng) không làm chậm máy.
class _TableView extends StatefulWidget {
  final CustomReportTableBlock block;
  const _TableView({required this.block});

  @override
  State<_TableView> createState() => _TableViewState();
}

class _TableViewState extends State<_TableView> {
  static const int _page = 100;
  int _shown = _page;
  String? _sortKey;
  bool _asc = true;

  static double _width(CustomReportColumn c) {
    if (c.width != null) return (c.width! * 7.5).clamp(80, 340).toDouble();
    return c.wrap ? 240 : 130;
  }

  static int _compare(dynamic a, dynamic b) {
    final emptyA = a == null || a == '';
    final emptyB = b == null || b == '';
    if (emptyA || emptyB) return emptyA == emptyB ? 0 : (emptyA ? 1 : -1);
    if (a is num && b is num) return a.compareTo(b);
    return a.toString().toLowerCase().compareTo(b.toString().toLowerCase());
  }

  List<Map<String, dynamic>> _sorted() {
    final rows = widget.block.rows;
    final key = _sortKey;
    if (key == null) return rows;
    final copy = [...rows];
    copy.sort((x, y) {
      final r = _compare(x[key], y[key]);
      return _asc ? r : -r;
    });
    return copy;
  }

  TextAlign _align(CustomReportColumn c) => switch (c.align) {
        'right' => TextAlign.right,
        'center' => TextAlign.center,
        _ => (c.format == 'money' || c.format == 'number' || c.format == 'percent') ? TextAlign.right : TextAlign.left,
      };

  @override
  Widget build(BuildContext context) {
    final block = widget.block;
    final columns = block.columns;
    final rows = _sorted();
    final visibleRows = rows.take(_shown).toList();
    final totalWidth = columns.fold<double>(0, (sum, c) => sum + _width(c)) + 40;

    Widget cell(String text, CustomReportColumn c, {bool header = false}) => Container(
          width: _width(c),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
          child: Text(
            text,
            textAlign: _align(c),
            maxLines: header || c.wrap ? null : 3,
            overflow: header || c.wrap ? null : TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: header ? 12 : 12.5,
              fontWeight: header ? FontWeight.w700 : FontWeight.w400,
              color: header ? WebPalette.neutral700 : _ink,
              height: 1.35,
            ),
          ),
        );

    return _panel(
      block.title,
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (rows.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Text('Không có dữ liệu.', style: TextStyle(color: _muted, fontSize: 13)),
            )
          else
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: SizedBox(
                width: totalWidth,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      color: WebPalette.neutral100,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SizedBox(width: 40, child: Padding(padding: EdgeInsets.all(7), child: Text('#', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: _muted)))),
                          for (final c in columns)
                            InkWell(
                              onTap: () => setState(() {
                                if (_sortKey == c.key) {
                                  if (_asc) {
                                    _asc = false;
                                  } else {
                                    _sortKey = null;
                                    _asc = true;
                                  }
                                } else {
                                  _sortKey = c.key;
                                  _asc = true;
                                }
                              }),
                              child: cell(
                                _sortKey == c.key ? '${c.label} ${_asc ? '↑' : '↓'}' : c.label,
                                c,
                                header: true,
                              ),
                            ),
                        ],
                      ),
                    ),
                    for (var i = 0; i < visibleRows.length; i++)
                      Container(
                        decoration: const BoxDecoration(border: Border(top: BorderSide(color: _border))),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(
                              width: 40,
                              child: Padding(
                                padding: const EdgeInsets.all(7),
                                child: Text('${i + 1}', style: const TextStyle(fontSize: 12, color: _muted)),
                              ),
                            ),
                            for (final c in columns)
                              cell(CustomReportLogic.formatCell(visibleRows[i][c.key], c.format), c),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
          if (rows.length > _shown)
            Center(
              child: TextButton(
                onPressed: () => setState(() => _shown += _page),
                child: Text('Hiện thêm (${rows.length - _shown} dòng còn lại)'),
              ),
            ),
          if (block.note != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(block.note!, style: const TextStyle(fontSize: 12, color: _muted, fontStyle: FontStyle.italic)),
            ),
        ],
      ),
    );
  }
}

class _BarsView extends StatelessWidget {
  final CustomReportBarsBlock block;
  const _BarsView({required this.block});

  static const _colors = [
    WebPalette.info400X3b82f6,
    WebPalette.success500X10b981,
    WebPalette.warning500,
    WebPalette.danger400Xef4444,
    Color(0xFF8B5CF6),
    WebPalette.neutral500,
  ];

  @override
  Widget build(BuildContext context) {
    final all = block.series.expand((s) => s.values);
    final max = all.isEmpty ? 1.0 : all.reduce((a, b) => a > b ? a : b).clamp(1, double.infinity).toDouble();
    return _panel(
      block.title,
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (block.series.length > 1)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Wrap(
                spacing: 10,
                children: [
                  for (var s = 0; s < block.series.length; s++)
                    Row(mainAxisSize: MainAxisSize.min, children: [
                      Container(width: 10, height: 10, color: _colors[s % _colors.length]),
                      const SizedBox(width: 4),
                      Text(block.series[s].name, style: const TextStyle(fontSize: 11.5, color: _muted)),
                    ]),
                ],
              ),
            ),
          for (var i = 0; i < block.labels.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(block.labels[i], style: const TextStyle(fontSize: 12, color: WebPalette.neutral700)),
                  for (var s = 0; s < block.series.length; s++)
                    Builder(builder: (_) {
                      final value = i < block.series[s].values.length ? block.series[s].values[i] : 0.0;
                      return Row(
                        children: [
                          Expanded(
                            child: LayoutBuilder(
                              builder: (_, c) => Align(
                                alignment: Alignment.centerLeft,
                                child: Container(
                                  height: 8,
                                  margin: const EdgeInsets.symmetric(vertical: 2),
                                  width: c.maxWidth * (value / max).clamp(0, 1),
                                  decoration: BoxDecoration(
                                    color: _colors[s % _colors.length],
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(CustomReportLogic.formatCell(value, 'number'),
                              style: const TextStyle(fontSize: 11.5, color: _muted)),
                        ],
                      );
                    }),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
