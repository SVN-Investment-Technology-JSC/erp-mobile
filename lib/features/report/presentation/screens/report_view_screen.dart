import 'package:flutter/material.dart';

import '../../../../shared/widgets/app_bottom_sheet.dart';
import '../../../../shared/widgets/search_pick_sheet.dart';
import '../../data/report_api.dart';
import '../../domain/report_logic.dart';
import '../../domain/report_models.dart';
import '../report_scope.dart';
import '../widgets/report_block_view.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Xem một báo cáo (chỉ xem): thanh lọc Kỳ + Đơn vị, nhãn phạm vi dữ liệu, các khối thẻ số / bảng / cột / tròn.
/// Số liệu mỗi khối hỏi thẳng phân hệ nguồn bằng phiên người xem, kèm bộ lọc trang mà nguồn nhận.
class ReportViewScreen extends StatefulWidget {
  final String reportId;
  final String? initialName;
  final ReportApi? api;

  /// Đồng hồ (để test cố định "hôm nay").
  final DateTime Function()? clock;

  const ReportViewScreen({super.key, required this.reportId, this.initialName, this.api, this.clock});

  @override
  State<ReportViewScreen> createState() => _ReportViewScreenState();
}

class _ReportViewScreenState extends State<ReportViewScreen> {
  ReportApi get _api => widget.api ?? ReportScope.instance.api;

  ReportDetail? _detail;
  bool _loading = true;
  String _error = '';
  ReportOptions _options = const ReportOptions();
  Map<String, ReportSourceDescriptor> _bySource = const {};

  String _preset = 'none';
  String? _unitId;
  bool _pinned = false;
  bool _pinBusy = false;

  Map<String, ReportBlockState> _blocks = {};
  int _runGeneration = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = '';
    });
    final optionsF = _api.options().catchError((_) => const ReportOptions());
    final sourcesF = () async {
      ReportCapabilities? caps;
      try {
        caps = await _api.capabilities();
      } catch (_) {}
      final modules = caps?.sourceModules ?? reportSourceBases.keys.toList();
      try {
        return await _api.sources(modules);
      } catch (_) {
        return <ReportSourceDescriptor>[];
      }
    }();
    try {
      final detail = await _api.detail(widget.reportId);
      final results = await Future.wait([optionsF, sourcesF]);
      if (!mounted) return;
      setState(() {
        _detail = detail;
        _options = results[0] as ReportOptions;
        _bySource = {for (final s in results[1] as List<ReportSourceDescriptor>) s.key: s};
        _preset = detail.period;
        _pinned = detail.info.pinned;
        _loading = false;
      });
      await _runBlocks();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e is ReportApiException ? e.message : 'Không mở được báo cáo.';
        _loading = false;
      });
    }
  }

  ({String? from, String? to}) get _period {
    final today = reportVietnamToday(widget.clock?.call());
    return resolveReportPeriod(_preset, today, customFrom: _detail?.from, customTo: _detail?.to);
  }

  List<String> get _unitIds => _unitId == null ? const [] : expandReportUnits([_unitId!], _options.units);

  /// Hỏi lại số liệu mọi khối theo bộ lọc hiện tại; kết quả của lượt cũ bị bỏ qua.
  Future<void> _runBlocks() async {
    final detail = _detail;
    if (detail == null) return;
    final generation = ++_runGeneration;
    final period = _period;
    final unitIds = _unitIds;
    setState(() {
      _blocks = {for (final b in detail.blocks) b.id: ReportBlockState(loading: true, result: _blocks[b.id]?.result)};
    });
    await Future.wait([
      for (final block in detail.blocks)
        () async {
          ReportBlockState next;
          if (block.source.isEmpty) {
            next = const ReportBlockState(error: 'Khối chưa chọn nguồn dữ liệu.');
          } else {
            final query = withReportPageFilters(
              block.query,
              period: period,
              unitIds: unitIds,
              source: _bySource[block.source],
            );
            try {
              next = ReportBlockState(result: await _api.run(block.source, query));
            } catch (e) {
              next = ReportBlockState(error: e is ReportApiException ? e.message : 'Không tải được dữ liệu.');
            }
          }
          if (!mounted || generation != _runGeneration) return;
          setState(() => _blocks = {..._blocks, block.id: next});
        }(),
    ]);
  }

  Future<void> _togglePin() async {
    if (_pinBusy) return;
    setState(() => _pinBusy = true);
    try {
      final pinned = await _api.pin(widget.reportId, !_pinned);
      if (mounted) setState(() => _pinned = pinned);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(e is ReportApiException ? e.message : 'Không ghim được báo cáo.')));
      }
    } finally {
      if (mounted) setState(() => _pinBusy = false);
    }
  }

  bool _anySource(bool Function(ReportPageFilterSpec f) test) => (_detail?.blocks ?? const <ReportBlock>[]).any((b) {
    final s = _bySource[b.source];
    return s != null && test(s.pageFilters);
  });

  Future<void> _pickPeriod() async {
    final choices = [...reportPeriodChoices, if (_detail?.period == 'custom') 'custom'];
    final picked = await showAppModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 14, 16, 6),
              child: Text('Kỳ báo cáo', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
            ),
            for (final p in choices)
              ListTile(
                dense: true,
                title: Text(
                  reportPeriodLabel(p, from: _detail?.from, to: _detail?.to),
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: p == _preset ? FontWeight.w700 : FontWeight.w500,
                    color: p == _preset ? WebPalette.info600X1d4ed8 : WebPalette.neutral900,
                  ),
                ),
                trailing: p == _preset ? const Icon(LucideIcons.check, size: 18, color: WebPalette.info600X1d4ed8) : null,
                onTap: () => Navigator.pop(ctx, p),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (picked == null || picked == _preset || !mounted) return;
    setState(() => _preset = picked);
    _runBlocks();
  }

  Future<void> _pickUnit() async {
    final res = await showSearchPickSheet(
      context,
      title: 'Đơn vị',
      items: [for (final u in _options.units) SearchPickItem(value: u.id, label: u.name, subtitle: u.path)],
      selected: _unitId,
      allLabel: 'Mọi đơn vị (gồm đơn vị con)',
      searchHint: 'Tìm đơn vị...',
    );
    if (res == null || res.value == _unitId || !mounted) return;
    setState(() => _unitId = res.value);
    _runBlocks();
  }

  String? get _scope {
    for (final b in _detail?.blocks ?? const <ReportBlock>[]) {
      final s = _blocks[b.id]?.result?.scope;
      if (s != null && s.isNotEmpty) return s;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final detail = _detail;
    return Scaffold(
      backgroundColor: WebPalette.neutral50,
      appBar: AppBar(
        title: Text(
          detail?.info.name ?? widget.initialName ?? 'Báo cáo',
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
        backgroundColor: Colors.white,
        foregroundColor: WebPalette.neutral900,
        elevation: 0.5,
        actions: [
          if (detail != null)
            IconButton(
              tooltip: _pinned ? 'Bỏ ghim' : 'Ghim lên đầu',
              onPressed: _pinBusy ? null : _togglePin,
              icon: Icon(
                _pinned ? Icons.star_rounded : LucideIcons.star,
                color: _pinned ? WebPalette.warning500 : WebPalette.neutral600,
              ),
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
          : detail == null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _error,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: WebPalette.danger600Xb91c1c),
                    ),
                    TextButton(onPressed: _load, child: const Text('Thử lại')),
                  ],
                ),
              ),
            )
          : RefreshIndicator(
              onRefresh: _runBlocks,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                children: [
                  _header(detail),
                  const SizedBox(height: 10),
                  _filterBar(),
                  const SizedBox(height: 12),
                  if (detail.blocks.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 32),
                      child: Center(
                        child: Text('Báo cáo chưa có khối nào.', style: TextStyle(color: WebPalette.neutral400)),
                      ),
                    ),
                  ..._segments(detail.blocks),
                ],
              ),
            ),
    );
  }

  Widget _header(ReportDetail detail) {
    final info = detail.info;
    final origin = info.isTemplate ? 'Mẫu hệ thống' : 'Người tạo: ${info.ownerName}';
    return Text(
      info.description.isEmpty ? origin : '$origin · ${info.description}',
      style: const TextStyle(fontSize: 12.5, color: WebPalette.neutral500, height: 1.35),
    );
  }

  Widget _chip({required IconData icon, required String label, required bool active, required VoidCallback onTap}) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        height: 36,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: active ? WebPalette.neutral100Xeff6ff : Colors.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: active ? WebPalette.info300X93c5fd : WebPalette.neutral300),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: active ? WebPalette.info600X1d4ed8 : WebPalette.neutral500),
            const SizedBox(width: 6),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 200),
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: active ? WebPalette.info600X1d4ed8 : WebPalette.neutral700,
                ),
              ),
            ),
            Icon(
              LucideIcons.chevronDown,
              size: 18,
              color: active ? WebPalette.info600X1d4ed8 : WebPalette.neutral500,
            ),
          ],
        ),
      ),
    );
  }

  Widget _filterBar() {
    final showPeriod = _anySource((f) => f.period != null);
    final showUnit = _options.units.isNotEmpty && _anySource((f) => f.unit);
    String unitLabel = 'Mọi đơn vị';
    if (_unitId != null) {
      for (final u in _options.units) {
        if (u.id == _unitId) unitLabel = u.name;
      }
    }
    final scope = _scope;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (showPeriod)
          _chip(
            icon: LucideIcons.calendar,
            label: reportPeriodLabel(_preset, from: _detail?.from, to: _detail?.to),
            active: _preset != 'none',
            onTap: _pickPeriod,
          ),
        if (showUnit)
          _chip(icon: LucideIcons.network, label: unitLabel, active: _unitId != null, onTap: _pickUnit),
        if (scope != null)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(color: WebPalette.neutral100Xeff6ff, borderRadius: BorderRadius.circular(20)),
            child: Text(
              'Phạm vi: $scope',
              style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: WebPalette.info600X1d4ed8),
            ),
          ),
      ],
    );
  }

  /// Thẻ số liền nhau gom thành lưới 2 cột; bảng và biểu đồ chiếm cả chiều ngang.
  List<Widget> _segments(List<ReportBlock> blocks) {
    final out = <Widget>[];
    var i = 0;
    while (i < blocks.length) {
      if (blocks[i].kind == 'kpi') {
        final kpis = <ReportBlock>[];
        while (i < blocks.length && blocks[i].kind == 'kpi') {
          kpis.add(blocks[i++]);
        }
        out.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: LayoutBuilder(
              builder: (_, c) {
                final w = (c.maxWidth - 10) / 2;
                return Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (final b in kpis)
                      SizedBox(
                        width: w,
                        child: ReportKpiTile(block: b, state: _blocks[b.id] ?? const ReportBlockState(loading: true)),
                      ),
                  ],
                );
              },
            ),
          ),
        );
      } else {
        final b = blocks[i++];
        out.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: ReportSectionCard(block: b, state: _blocks[b.id] ?? const ReportBlockState(loading: true)),
          ),
        );
      }
    }
    return out;
  }
}
