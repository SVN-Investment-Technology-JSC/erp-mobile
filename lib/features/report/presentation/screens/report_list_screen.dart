import 'package:flutter/material.dart';

import '../../data/report_api.dart';
import '../../domain/report_logic.dart';
import '../../domain/report_models.dart';
import '../report_scope.dart';
import 'report_view_screen.dart';

/// Danh sách báo cáo (chỉ xem): ô tìm không dấu, các nhóm (Đã ghim, Mẫu hệ thống, Tôi tạo, Được chia sẻ, theo phân hệ),
/// chạm để mở. Không có trình tạo báo cáo trên mobile.
class ReportListScreen extends StatefulWidget {
  final ReportApi? api;

  const ReportListScreen({super.key, this.api});

  @override
  State<ReportListScreen> createState() => _ReportListScreenState();
}

class _ReportListScreenState extends State<ReportListScreen> {
  ReportApi get _api => widget.api ?? ReportScope.instance.api;

  List<ReportSummary> _reports = const [];
  bool _loading = true;
  String _error = '';
  String _group = 'all';
  String _search = '';
  final TextEditingController _searchCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final list = await _api.list();
      if (!mounted) return;
      setState(() {
        _reports = list;
        _error = '';
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e is ReportApiException ? e.message : 'Không tải được báo cáo.';
        _loading = false;
      });
    }
  }

  Future<void> _open(ReportSummary r) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ReportViewScreen(reportId: r.id, initialName: r.name, api: widget.api),
      ),
    );
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    final groups = reportGroups(_reports);
    final group = groups.any((g) => g.key == _group) ? _group : 'all';
    final visible = filterReports(_reports, group, _search);
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: const Text('Báo cáo', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
        backgroundColor: Colors.white,
        foregroundColor: const Color(0xFF0F172A),
        elevation: 0.5,
      ),
      body: Column(
        children: [
          Container(
            color: const Color(0xFFF8FAFC),
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: _searchCtrl,
                  onChanged: (v) => setState(() => _search = v),
                  decoration: InputDecoration(
                    hintText: 'Tìm báo cáo...',
                    prefixIcon: const Icon(Icons.search_rounded, size: 20),
                    suffixIcon: _search.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Xoá',
                            icon: const Icon(Icons.clear_rounded, size: 18),
                            onPressed: () {
                              _searchCtrl.clear();
                              setState(() => _search = '');
                            },
                          ),
                    isDense: true,
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                    ),
                  ),
                ),
                if (groups.length > 1) ...[
                  const SizedBox(height: 10),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final g in groups)
                          Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: () {
                              final active = g.key == group;
                              return ChoiceChip(
                                label: Text('${g.label} (${g.count})'),
                                selected: active,
                                showCheckmark: false,
                                labelStyle: TextStyle(
                                  fontSize: 12,
                                  fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                                  color: active ? const Color(0xFF92400E) : const Color(0xFF334155),
                                ),
                                selectedColor: const Color(0xFFFEF3C7),
                                backgroundColor: Colors.white,
                                side: BorderSide(color: active ? const Color(0xFFFCD34D) : const Color(0xFFE2E8F0)),
                                visualDensity: VisualDensity.compact,
                                onSelected: (_) => setState(() => _group = g.key),
                              );
                            }(),
                          ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                children: [
                  if (_loading)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 48),
                      child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
                    )
                  else if (_error.isNotEmpty && _reports.isEmpty)
                    _Message(
                      text: _error,
                      color: const Color(0xFFB91C1C),
                      action: TextButton(onPressed: _load, child: const Text('Thử lại')),
                    )
                  else if (visible.isEmpty)
                    _Message(
                      text: _search.trim().isEmpty ? 'Chưa có báo cáo nào.' : 'Không có báo cáo phù hợp.',
                      color: const Color(0xFF94A3B8),
                    )
                  else
                    for (final r in visible) _ReportCard(report: r, onTap: () => _open(r)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Message extends StatelessWidget {
  final String text;
  final Color color;
  final Widget? action;

  const _Message({required this.text, required this.color, this.action});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 12),
      child: Column(
        children: [
          Text(
            text,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: color),
          ),
          ?action,
        ],
      ),
    );
  }
}

class _ReportCard extends StatelessWidget {
  final ReportSummary report;
  final VoidCallback onTap;

  const _ReportCard({required this.report, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final kinds = report.blockKinds.map((k) => reportBlockKindLabels[k] ?? k).toSet().join(' · ');
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: report.isTemplate ? const Color(0xFFF5F3FF) : const Color(0xFFEFF6FF),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    Icons.insert_chart_outlined_rounded,
                    size: 20,
                    color: report.isTemplate ? const Color(0xFF7C3AED) : const Color(0xFF2563EB),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Text(
                              report.name,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF0F172A),
                              ),
                            ),
                          ),
                          if (report.pinned)
                            const Padding(
                              padding: EdgeInsets.only(left: 6),
                              child: Icon(
                                Icons.star_rounded,
                                size: 18,
                                color: Color(0xFFF59E0B),
                                semanticLabel: 'Đã ghim',
                              ),
                            ),
                        ],
                      ),
                      if (report.description.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(
                          report.description,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12.5, color: Color(0xFF475569), height: 1.3),
                        ),
                      ],
                      const SizedBox(height: 5),
                      Text(
                        kinds.isEmpty ? reportOriginLabel(report) : '${reportOriginLabel(report)} · $kinds',
                        style: const TextStyle(fontSize: 11.5, color: Color(0xFF94A3B8)),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
