import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../../core/i18n/app_i18n.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../data/models/assistant_insight_models.dart';
import '../../data/services/assistant_service.dart';
import 'assistant_message_view.dart' show openAssistantLink;
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

const _amber = WebPalette.primary500Xfbbf24;

/// Thẻ "Trợ lý báo" (web `AssistantReport`): việc đang chờ người dùng ở từng phân hệ, kèm việc nên làm trước.
/// Tự đọc khi mở; Trợ lý lỗi, chưa bật hoặc không có việc thì không hiện gì. Bấm một dòng thì mở trang ERP tương ứng.
class AssistantReportCard extends StatefulWidget {
  /// true (màn Trang chủ): chỉ hiện khi có việc chưa từng báo cho người này; đóng rồi thì không hiện lại tới khi có việc mới.
  /// false (màn Trợ lý): luôn hiện việc đang chờ.
  final bool onlyNews;
  const AssistantReportCard({super.key, this.onlyNews = false});

  @override
  State<AssistantReportCard> createState() => _AssistantReportCardState();
}

class _AssistantReportCardState extends State<AssistantReportCard> {
  AssistantReportData? _report;
  bool _closed = false;
  int _retries = 10;

  @override
  void initState() {
    super.initState();
    _read();
  }

  Future<void> _read() async {
    final svc = AssistantService();
    if (!await svc.isEnabled()) return;
    final report = await svc.report();
    if (!mounted || report == null) return;
    if (widget.onlyNews) {
      final userId = context.read<AuthProvider>().userId ?? '';
      final seen = userId.isEmpty ? <String>{} : await svc.reportSeen(userId);
      if (!mounted) return;
      if (!report.hasNews(seen)) {
        setState(() => _report = null);
        return;
      }
    }
    setState(() => _report = report);
    final wait = report.retryAfterMs;
    if (wait != null && _retries-- > 0) {
      await Future<void>.delayed(Duration(milliseconds: wait));
      if (mounted) _read();
    }
  }

  Future<void> _close() async {
    final report = _report;
    setState(() => _closed = true);
    final userId = context.read<AuthProvider>().userId;
    if (report != null && userId != null && userId.isNotEmpty) {
      final seen = await AssistantService().reportSeen(userId);
      await AssistantService().markReportSeen(userId, {...seen, ...report.marks}.toList());
    }
  }

  @override
  Widget build(BuildContext context) {
    final report = _report;
    if (_closed || report == null || report.rows.isEmpty) return const SizedBox.shrink();
    final first = report.firstTitle;
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: WebPalette.neutral200Xe5e7eb),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 8, offset: const Offset(0, 2))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 6, 4),
          child: Row(children: [
            const Icon(LucideIcons.sparkles, size: 18, color: WebPalette.warning600Xd97706),
            const SizedBox(width: 8),
            Expanded(child: Text('assistant.report.title'.tr(), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14))),
            IconButton(visualDensity: VisualDensity.compact, icon: const Icon(LucideIcons.x, size: 18), onPressed: _close),
          ]),
        ),
        if (first != null && first.isNotEmpty)
          InkWell(
            onTap: (report.firstHref ?? '').isEmpty ? null : () => openAssistantLink(context, report.firstHref!),
            child: Container(
              margin: const EdgeInsets.fromLTRB(12, 0, 12, 6),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: WebPalette.primary50, borderRadius: BorderRadius.circular(10)),
              child: Row(children: [
                Expanded(
                  child: Text.rich(TextSpan(children: [
                    TextSpan(text: '${'assistant.report.do_first'.tr()} ', style: const TextStyle(fontSize: 13)),
                    TextSpan(text: first, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                  ])),
                ),
                if ((report.firstDue ?? '').isNotEmpty)
                  Text('assistant.report.due'.tr(args: {'when': assistantDueLabel(report.firstDue!, DateTime.now())}), style: const TextStyle(fontSize: 12, color: WebPalette.warning800X92400e)),
              ]),
            ),
          ),
        for (final r in report.rows)
          InkWell(
            onTap: r.href.isEmpty ? null : () => openAssistantLink(context, r.href),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(r.label, style: const TextStyle(fontSize: 13.5)),
                    if (r.note != null) Text(r.note!, style: const TextStyle(fontSize: 12, color: WebPalette.neutral500X6b7280)),
                  ]),
                ),
                Text('${r.count} ${r.unit}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5)),
                const Icon(LucideIcons.chevronRight, size: 18, color: WebPalette.neutral400X9ca3af),
              ]),
            ),
          ),
        const SizedBox(height: 4),
      ]),
    );
  }
}

/// Nút "Trợ lý" gom nhóm một danh sách đơn chờ (web `AssistantBrief`): Trợ lý trả mã đơn của từng nhóm; số đơn, số giờ tính
/// từ [items], nên đơn vừa duyệt xong tự rời nhóm. Ít đơn hơn [minItems] hoặc chưa bật Trợ lý thì không hiện gì.
///
/// Gắn vào đầu danh sách chờ duyệt, ví dụ HRM `briefKey: 'hrm.ot-queue.brief'`, `minItems: 8`.
class AssistantBriefButton extends StatefulWidget {
  final String briefKey;
  final List<AssistantBriefRow> items;
  final int minItems;

  /// Chọn cả nhóm (chỉ các đơn không có cảnh báo).
  final void Function(List<String> ids) onSelect;

  /// Mở riêng một đơn có cảnh báo.
  final void Function(String id) onOpen;

  const AssistantBriefButton({super.key, required this.briefKey, required this.items, required this.minItems, required this.onSelect, required this.onOpen});

  @override
  State<AssistantBriefButton> createState() => _AssistantBriefButtonState();
}

class _AssistantBriefButtonState extends State<AssistantBriefButton> {
  AssistantBriefReady? _brief;
  String _notice = '';
  bool _enabled = false;
  bool _loading = false;
  final Set<String> _seen = {};

  bool get _available => widget.items.length >= widget.minItems;

  @override
  void initState() {
    super.initState();
    AssistantService().isEnabled().then((v) {
      if (mounted) setState(() => _enabled = v);
    });
  }

  Future<void> _ask() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _notice = 'assistant.brief.grouping'.tr();
    });
    final brief = await AssistantService().brief(widget.briefKey, [for (final i in widget.items) i.id]);
    if (!mounted) return;
    setState(() {
      _loading = false;
      _brief = brief;
      _notice = brief == null ? 'assistant.brief.failed'.tr() : '';
    });
  }

  @override
  Widget build(BuildContext context) {
    _seen.addAll(widget.items.map((i) => i.id));
    if (!_enabled || !_available) return const SizedBox.shrink();
    return ActionChip(
      avatar: _loading ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(LucideIcons.sparkles, size: 16, color: WebPalette.warning600Xd97706),
      label: Text('assistant.brief.label'.tr()),
      backgroundColor: WebPalette.primary50,
      side: const BorderSide(color: _amber),
      onPressed: () async {
        if (_brief == null) _ask();
        await showAppModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          backgroundColor: Colors.white,
          shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
          builder: (ctx) => _BriefSheet(state: this),
        );
      },
    );
  }
}

class _BriefSheet extends StatefulWidget {
  final _AssistantBriefButtonState state;
  const _BriefSheet({required this.state});

  @override
  State<_BriefSheet> createState() => _BriefSheetState();
}

class _BriefSheetState extends State<_BriefSheet> {
  @override
  void initState() {
    super.initState();
    _poll();
  }

  Future<void> _poll() async {
    while (mounted && widget.state._loading) {
      await Future<void>.delayed(const Duration(milliseconds: 400));
      if (mounted) setState(() {});
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.state;
    final brief = s._brief;
    final items = s.widget.items;
    final groups = brief == null ? const <AssistantBriefView>[] : assistantBriefGroups(brief, items);
    final flags = brief == null ? const <({AssistantBriefFlag flag, AssistantBriefRow row})>[] : assistantBriefFlags(brief, items);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(LucideIcons.sparkles, size: 18, color: WebPalette.warning600Xd97706),
            const SizedBox(width: 8),
            Expanded(child: Text(brief?.title.isNotEmpty == true ? brief!.title : 'assistant.brief.label'.tr(), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800))),
            Text(assistantBriefTotals(items), style: const TextStyle(fontSize: 12.5, color: WebPalette.neutral500X6b7280)),
          ]),
          const SizedBox(height: 8),
          if (brief == null)
            Padding(padding: const EdgeInsets.symmetric(vertical: 16), child: Row(children: [if (s._loading) const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)), if (s._loading) const SizedBox(width: 10), Text(s._notice, style: const TextStyle(color: WebPalette.neutral500X6b7280))]))
          else
            Flexible(
              child: ListView(shrinkWrap: true, children: [
                for (final g in groups)
                  Builder(builder: (_) {
                    final ids = assistantSelectableIds(g.rows, flags);
                    return ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      enabled: ids.isNotEmpty,
                      title: Text(g.label, style: const TextStyle(fontWeight: FontWeight.w700)),
                      trailing: Text(assistantBriefTotals(g.rows), style: const TextStyle(fontSize: 12.5)),
                      onTap: ids.isEmpty
                          ? null
                          : () {
                              Navigator.pop(context);
                              s.widget.onSelect(ids);
                            },
                    );
                  }),
                for (final f in flags)
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(LucideIcons.triangleAlert, color: WebPalette.warning600Xd97706),
                    title: Text(f.row.label, style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text([
                      if (f.row.minutes != null) 'assistant.brief.stated_actual'.tr(args: {'stated': assistantHours(f.flag.stated), 'actual': assistantHours(f.flag.actual)}),
                      f.flag.text,
                    ].join(' · ')),
                    onTap: () {
                      Navigator.pop(context);
                      s.widget.onOpen(f.flag.id);
                    },
                  ),
              ]),
            ),
        ]),
      ),
    );
  }
}

/// Nút "Tóm tắt" một hồ sơ dài (web `AssistantSummary`): vài câu và các việc còn chờ, mỗi việc dẫn tới dòng trao đổi làm căn cứ.
/// Tổng phần chữ ngắn hơn [minChars] hoặc chưa bật Trợ lý thì không hiện gì.
///
/// Gắn vào chi tiết công việc: `summaryKey: 'workspace.task.summary'`, `minChars: 600`; hồ sơ quy trình dùng khoá riêng của phân hệ.
class AssistantSummaryButton extends StatefulWidget {
  final String summaryKey;
  final String title;
  final String subject;
  final List<AssistantSummaryNote> notes;
  final int minChars;

  /// Cuộn tới dòng trao đổi (vị trí trong [notes]) làm căn cứ của một việc còn chờ.
  final void Function(int index)? onOpenNote;

  const AssistantSummaryButton({super.key, required this.summaryKey, required this.title, required this.subject, required this.notes, this.minChars = 600, this.onOpenNote});

  @override
  State<AssistantSummaryButton> createState() => _AssistantSummaryButtonState();
}

class _AssistantSummaryButtonState extends State<AssistantSummaryButton> {
  bool _enabled = false;
  AssistantSummaryReady? _answer;
  List<AssistantSummaryNote> _sent = const [];
  String _content = '';
  bool _loading = false;
  String _notice = '';

  @override
  void initState() {
    super.initState();
    AssistantService().isEnabled().then((v) {
      if (mounted) setState(() => _enabled = v);
    });
  }

  bool get _available => widget.notes.fold<int>(0, (sum, n) => sum + n.text.length) >= widget.minChars;

  String get _currentContent {
    final newest = widget.notes.isEmpty ? null : widget.notes.last;
    return '${newest?.at.toIso8601String()}|${newest?.text}';
  }

  Future<void> _ask() async {
    setState(() {
      _loading = true;
      _notice = 'assistant.summary.summarizing'.tr();
    });
    final sent = [for (final n in widget.notes) if (n.text.trim().isNotEmpty) n];
    final content = _currentContent;
    final answer = await AssistantService().summary(widget.summaryKey, widget.subject, sent);
    if (!mounted) return;
    setState(() {
      _loading = false;
      _answer = answer;
      _sent = sent.length > assistantSummaryMaxNotes ? sent.sublist(sent.length - assistantSummaryMaxNotes) : sent;
      _content = content;
      _notice = answer == null ? 'assistant.summary.failed'.tr() : '';
    });
  }

  int _indexOf(AssistantSummaryNote n) => widget.notes.indexWhere((x) => x.at == n.at && x.by == n.by && x.text == n.text);

  @override
  Widget build(BuildContext context) {
    if (!_enabled || !_available) return const SizedBox.shrink();
    return ActionChip(
      avatar: _loading ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(LucideIcons.sparkles, size: 16, color: WebPalette.warning600Xd97706),
      label: Text('assistant.summary.label'.tr()),
      backgroundColor: WebPalette.primary50,
      side: const BorderSide(color: _amber),
      onPressed: () async {
        if (_answer == null || _content != _currentContent) _ask();
        await showAppModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          backgroundColor: Colors.white,
          shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
          builder: (ctx) => _SummarySheet(state: this),
        );
      },
    );
  }
}

class _SummarySheet extends StatefulWidget {
  final _AssistantSummaryButtonState state;
  const _SummarySheet({required this.state});

  @override
  State<_SummarySheet> createState() => _SummarySheetState();
}

class _SummarySheetState extends State<_SummarySheet> {
  @override
  void initState() {
    super.initState();
    _poll();
  }

  Future<void> _poll() async {
    while (mounted && widget.state._loading) {
      await Future<void>.delayed(const Duration(milliseconds: 400));
      if (mounted) setState(() {});
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.state;
    final answer = s._answer;
    final points = <({String text, int index, AssistantSummaryNote note})>[];
    if (answer != null) {
      for (final p in answer.open) {
        if (p.note < 0 || p.note >= s._sent.length) continue;
        final note = s._sent[p.note];
        final index = s._indexOf(note);
        if (index >= 0) points.add((text: p.text, index: index, note: note));
      }
    }
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(LucideIcons.sparkles, size: 18, color: WebPalette.warning600Xd97706),
            const SizedBox(width: 8),
            Expanded(child: Text(s.widget.title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800))),
          ]),
          const SizedBox(height: 8),
          if (answer == null)
            Row(children: [if (s._loading) const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)), if (s._loading) const SizedBox(width: 10), Expanded(child: Text(s._notice, style: const TextStyle(color: WebPalette.neutral500X6b7280)))])
          else
            Flexible(
              child: ListView(shrinkWrap: true, children: [
                Text(answer.text, style: const TextStyle(fontSize: 14, height: 1.4)),
                if (points.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text('assistant.summary.pending'.tr(), style: const TextStyle(fontWeight: FontWeight.w800)),
                  for (final p in points)
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(p.text),
                      subtitle: Text('${p.note.by} · ${p.note.at.day.toString().padLeft(2, '0')}/${p.note.at.month.toString().padLeft(2, '0')}/${p.note.at.year}'),
                      onTap: s.widget.onOpenNote == null
                          ? null
                          : () {
                              Navigator.pop(context);
                              s.widget.onOpenNote!(p.index);
                            },
                    ),
                ],
                const SizedBox(height: 8),
                Text('assistant.summary.source'.tr(), style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral400X9ca3af)),
              ]),
            ),
        ]),
      ),
    );
  }
}
