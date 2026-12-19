import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../../../../core/i18n/app_i18n.dart';
import '../../data/tasks/tasks_repository.dart';
import '../../domain/common/crm_directory_models.dart';
import '../../domain/common/crm_page.dart';
import '../../domain/tasks/crm_task_models.dart';
import '../common/crm_dialogs.dart';
import '../common/crm_format.dart';
import '../common/crm_page_guard.dart';
import '../common/crm_pager.dart';
import '../common/crm_paging.dart';
import '../common/crm_state_views.dart';
import '../common/crm_ui.dart';
import '../crm_nav.dart';
import '../utils/crm_scope.dart';
import 'crm_task_actions.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Trang "Việc cần xử lý" (web `tasks/tasks-page.tsx`): "Chờ tôi duyệt", "Việc của tôi", "Đang chờ duyệt". Bấm thẻ:
/// duyệt qua Quy trình thì mở hồ sơ bên Quy trình; còn lại mở báo giá kèm nút quay về. Đóng màn đã mở → tải lại.
class CrmTasksScreen extends StatefulWidget {
  const CrmTasksScreen({super.key, this.focusId});

  /// Id đối tượng từ liên kết `#tasks/<id>` (thông báo chờ duyệt điều chỉnh công nợ, đơn vượt hạn mức, phương án
  /// thầu, báo giá): mở đúng tab, tô và cuộn tới việc đó (web `TasksPage focusId`).
  final String? focusId;

  /// Màn đã dựng xong: `true` thì ô Trang chủ của trang này hiện (CrmRoutes.isReady).
  static const bool ready = true;

  @override
  State<CrmTasksScreen> createState() => _CrmTasksScreenState();
}

enum _TaskGroup { awaiting, mine, waiting }

class _CrmTasksScreenState extends State<CrmTasksScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 3, vsync: this);
  CrmTaskList? _list;
  bool _loading = true;
  bool _pickedInitialTab = false;
  String? _error;
  String? _subjectFilter;
  int _request = 0;

  /// Việc được chỉ tới từ liên kết: chỉ áp một lần (tải lại sau khi duyệt không kéo tab về chỗ cũ).
  bool _focusApplied = false;
  String? _focusRowKey;
  bool _focusMissing = false;

  @override
  void initState() {
    super.initState();
    _tabs.addListener(() {
      if (mounted) setState(() => _subjectFilter = null);
    });
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final id = ++_request;
    setState(() => _loading = true);
    try {
      final next = await CrmTasksRepository.instance.myTasks();
      if (!mounted || id != _request) return;
      final focusId = widget.focusId?.trim() ?? '';
      if (!_focusApplied && focusId.isNotEmpty) {
        _focusApplied = true;
        _pickedInitialTab = true;
        final hit = crmFocusedTask(next, focusId);
        if (hit != null && _tabs.index != hit.group) _tabs.index = hit.group;
        _focusRowKey = hit?.rowKey;
        _focusMissing = hit == null;
      }
      if (!_pickedInitialTab) {
        _pickedInitialTab = true;
        final idx = next.awaitingMe.isNotEmpty
            ? 0
            : next.mine.isNotEmpty
            ? 1
            : next.waiting.isNotEmpty
            ? 2
            : 0;
        if (_tabs.index != idx) _tabs.index = idx;
      }
      setState(() {
        _list = next;
        _error = null;
        _loading = false;
      });
    } catch (e) {
      CrmScope.instance.onError(e);
      if (!mounted || id != _request) return;
      setState(() {
        _error = crmErrorMessage(e, 'crm.tasks.load_failed');
        _loading = false;
      });
    }
  }

  Future<void> _open(CrmTask task) async {
    await openCrmTask(context, task);
    if (!mounted) return;
    _load();
  }

  Future<void> _decide(CrmTask task, String decision) async {
    final isReject = decision == 'reject';
    await showCrmReasonPrompt(
      context,
      title: (isReject ? 'crm.tasks.decide.reject_title' : 'crm.tasks.decide.approve_title').tr(),
      label: (isReject ? 'crm.tasks.decide.reject_label' : 'crm.tasks.decide.approve_label').tr(),
      confirmLabel: (isReject ? 'crm.tasks.decide.reject' : 'crm.tasks.decide.approve').tr(),
      danger: isReject,
      required: isReject,
      onSubmit: (comment) async {
        try {
          await decideCrmTask(task, decision, comment);
          if (mounted) {
            showCrmSnack(
              context,
              (isReject ? 'crm.tasks.decide.rejected' : 'crm.tasks.decide.approved').tr(),
            );
            _load();
          }
          return null;
        } catch (e) {
          CrmScope.instance.onError(e);
          return crmErrorMessage(e, 'crm.common.error_generic');
        }
      },
    );
  }

  static String _subjectLabel(String subject) => switch (subject) {
        'QUOTE' => 'crm.tasks.subject.quote'.tr(),
        'BUSINESS_PLAN' => 'crm.tasks.subject.business_plan'.tr(),
        'ORDER_CREDIT' => 'crm.tasks.subject.order_credit'.tr(),
        'ADJUSTMENT' => 'crm.tasks.subject.adjustment'.tr(),
        'TENDER_PLAN' => 'crm.tasks.subject.tender_plan'.tr(),
        'RECEIPT' => 'crm.tasks.subject.receipt'.tr(),
        _ => subject,
      };

  Widget _tabBody({
    required _TaskGroup group,
    required List<CrmTask> allTasks,
    required String emptyText,
    Future<void> Function(CrmTask task, String decision)? onDecide,
  }) {
    final subjects = <String>{for (final t in allTasks) t.subject}.toList();
    final activeFilter = (_subjectFilter != null && subjects.contains(_subjectFilter)) ? _subjectFilter : null;
    final filtered = activeFilter == null ? allTasks : allTasks.where((t) => t.subject == activeFilter).toList();
    return RefreshIndicator(
      onRefresh: _load,
      child: ValueListenableBuilder<List<CrmPerson>>(
        valueListenable: CrmScope.instance.people,
        builder: (context, _, _) => ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          children: [
            if (_error != null) CrmBanner(message: _error!),
            if (_focusMissing && _error == null)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: CrmCard(
                  child: Text(
                    'crm.tasks.focus_missing'.tr(),
                    style: const TextStyle(fontSize: 13, color: CrmColors.muted),
                  ),
                ),
              ),
            if (subjects.length > 1)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    ChoiceChip(
                      label: Text('${'crm.common.all'.tr()} (${allTasks.length})'),
                      selected: activeFilter == null,
                      onSelected: (_) => setState(() => _subjectFilter = null),
                    ),
                    for (final s in subjects)
                      ChoiceChip(
                        label: Text('${_subjectLabel(s)} (${allTasks.where((t) => t.subject == s).length})'),
                        selected: activeFilter == s,
                        onSelected: (_) => setState(() => _subjectFilter = s),
                      ),
                  ],
                ),
              ),
            _TaskSection(
              title: '',
              group: group,
              tasks: filtered,
              loading: _loading,
              emptyText: emptyText,
              onOpen: _open,
              onDecide: onDecide,
              focusRowKey: _focusRowKey,
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final awaiting = _list?.awaitingMe ?? const <CrmTask>[];
    final mine = _list?.mine ?? const <CrmTask>[];
    final waiting = _list?.waiting ?? const <CrmTask>[];
    return Scaffold(
      backgroundColor: CrmColors.bg,
      appBar: crmAppBar(
        context,
        CrmView.tasks.label,
        actions: [
          IconButton(
            tooltip: 'crm.tasks.refresh'.tr(),
            icon: const Icon(LucideIcons.refreshCw),
            onPressed: _loading ? null : _load,
          ),
        ],
        bottom: TabBar(
          controller: _tabs,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          labelColor: CrmColors.primary,
          unselectedLabelColor: CrmColors.muted,
          indicatorColor: CrmColors.primary,
          tabs: [
            Tab(text: '${'crm.tasks.group.awaiting'.tr()} (${awaiting.length})'),
            Tab(text: '${'crm.tasks.group.mine'.tr()} (${mine.length})'),
            Tab(text: '${'crm.tasks.group.waiting'.tr()} (${waiting.length})'),
          ],
        ),
      ),
      body: CrmPageGuard(
        view: CrmView.tasks,
        onAllowed: _load,
        builder: (context, status) {
          final caps = status.capabilities;
          return TabBarView(
            controller: _tabs,
            children: [
              _tabBody(
                group: _TaskGroup.awaiting,
                allTasks: awaiting,
                emptyText: 'crm.tasks.empty.awaiting'.tr(),
                onDecide: _decide,
              ),
              _tabBody(
                group: _TaskGroup.mine,
                allTasks: mine,
                emptyText: 'crm.tasks.empty.mine'.tr(),
              ),
              _tabBody(
                group: _TaskGroup.waiting,
                allTasks: waiting,
                emptyText: (caps.isTenantAdmin || caps.canManage)
                    ? 'crm.tasks.empty.waiting_admin'.tr()
                    : 'crm.tasks.empty.waiting'.tr(),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Một nhóm việc (web `TaskTable`): thẻ thay dòng bảng, phân trang 15 việc ngay trên trang.
class _TaskSection extends StatefulWidget {
  final String title;
  final _TaskGroup group;
  final List<CrmTask> tasks;
  final bool loading;
  final String emptyText;
  final Future<void> Function(CrmTask task) onOpen;
  final Future<void> Function(CrmTask task, String decision)? onDecide;

  /// Việc được chỉ tới từ liên kết: chuyển tới trang chứa việc, tô và cuộn tới.
  final String? focusRowKey;

  const _TaskSection({
    required this.title,
    required this.group,
    required this.tasks,
    required this.loading,
    required this.emptyText,
    required this.onOpen,
    this.onDecide,
    this.focusRowKey,
  });

  @override
  State<_TaskSection> createState() => _TaskSectionState();
}

class _TaskSectionState extends State<_TaskSection> {
  int _page = 1;
  final GlobalKey _focusKey = GlobalKey();
  String? _scrolledTo;

  @override
  void initState() {
    super.initState();
    _jumpToFocus();
  }

  @override
  void didUpdateWidget(covariant _TaskSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    _jumpToFocus();
  }

  /// Một lần cho mỗi việc được chỉ tới: chọn trang chứa việc rồi cuộn tới thẻ sau khi dựng xong.
  void _jumpToFocus() {
    final key = widget.focusRowKey;
    if (key == null || _scrolledTo == key) return;
    final index = widget.tasks.indexWhere((t) => t.rowKey == key);
    if (index < 0) return;
    _scrolledTo = key;
    _page = index ~/ kCrmListPageSize + 1;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _focusKey.currentContext;
      if (ctx != null && ctx.mounted) {
        Scrollable.ensureVisible(ctx, alignment: 0.3, duration: const Duration(milliseconds: 300));
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final tasks = widget.tasks;
    final showMargin = crmTasksHaveMargin(tasks);
    // Danh sách tải lại ít đi: không để trang hiện tại vượt quá số trang.
    final current = math.min(_page, crmPageCount(tasks.length, kCrmListPageSize));
    final shown = tasks.skip((current - 1) * kCrmListPageSize).take(kCrmListPageSize).toList();
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.title.isNotEmpty)
            CrmSectionTitle(widget.loading ? widget.title : '${widget.title} (${tasks.length})'),
          if (widget.loading && tasks.isEmpty)
            const CrmStateView(loading: true)
          else if (tasks.isEmpty)
            CrmCard(
              child: Text(widget.emptyText, style: const TextStyle(fontSize: 13, color: CrmColors.muted)),
            )
          else
            for (final task in shown)
              _TaskCard(
                key: task.rowKey == widget.focusRowKey ? _focusKey : null,
                highlighted: task.rowKey == widget.focusRowKey,
                task: task,
                group: widget.group,
                showMargin: showMargin,
                onTap: () => widget.onOpen(task),
                onApprove: widget.onDecide != null && task.canDecideInline
                    ? () => widget.onDecide!(task, 'approve')
                    : null,
                onReject: widget.onDecide != null && task.canDecideInline
                    ? () => widget.onDecide!(task, 'reject')
                    : null,
              ),
          if (tasks.length > kCrmListPageSize)
            CrmPagerBar(
              page: current,
              total: tasks.length,
              pageSize: kCrmListPageSize,
              loading: widget.loading,
              noun: 'crm.tasks.noun'.tr(),
              onChanged: (page) => setState(() => _page = page),
            ),
        ],
      ),
    );
  }
}

class _TaskCard extends StatelessWidget {
  final CrmTask task;
  final _TaskGroup group;
  final bool showMargin;
  final VoidCallback onTap;
  final VoidCallback? onApprove;
  final VoidCallback? onReject;

  /// Việc được chỉ tới từ liên kết thông báo: viền nổi bật.
  final bool highlighted;

  const _TaskCard({
    super.key,
    this.highlighted = false,
    required this.task,
    required this.group,
    required this.showMargin,
    required this.onTap,
    this.onApprove,
    this.onReject,
  });

  String _person(String? userId, String? name) =>
      (name != null && name.isNotEmpty) ? name : CrmScope.instance.personName(userId);

  @override
  Widget build(BuildContext context) {
    final mine = group == _TaskGroup.mine;
    final reasons = task.reasons;
    const lw = 116.0;
    final card = CrmCard(
      onTap: onTap,
      margin: highlighted ? EdgeInsets.zero : const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (task.displayCode.isNotEmpty) CrmCodeBadge(task.displayCode),
              if (task.isQuoteTask) ...[
                const SizedBox(width: 6),
                Text('v${task.versionNo}', style: const TextStyle(fontSize: 12, color: CrmColors.muted)),
              ],
              const Spacer(),
              Flexible(
                child: CrmStatusPill(label: crmTaskKindLabel(task.kind), tone: crmTaskKindTone(task.kind), dense: true),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            task.quoteLabel,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: CrmColors.text),
          ),
          if (task.customerName != null && task.customerName!.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(task.customerName!, style: const TextStyle(fontSize: 12.5, color: CrmColors.body)),
          ],
          const SizedBox(height: 6),
          CrmInfoRow(label: 'crm.tasks.field.total'.tr(), value: formatCrmMoney(task.displayAmount), labelWidth: lw),
          if (showMargin)
            CrmInfoRow(
              label: 'crm.tasks.field.margin'.tr(),
              value: formatCrmPercent(task.marginPercent),
              labelWidth: lw,
            ),
          if (group == _TaskGroup.waiting)
            CrmInfoRow(label: 'crm.tasks.field.waiting_on'.tr(), value: task.waitingOn ?? '', labelWidth: lw),
          if (group == _TaskGroup.awaiting)
            CrmInfoRow(label: 'crm.tasks.field.mode'.tr(), value: crmApprovalModeText(task.approval), labelWidth: lw),
          CrmInfoRow(
            label: (mine ? 'crm.tasks.field.approver' : 'crm.tasks.field.actor').tr(),
            value: _person(task.actorUserId, task.actorName),
            labelWidth: lw,
          ),
          CrmInfoRow(
            label: (mine ? 'crm.tasks.field.result_at' : 'crm.tasks.field.submitted_at').tr(),
            value: formatCrmDateTime(task.at),
            labelWidth: lw,
          ),
          if (reasons.isNotEmpty)
            CrmInfoRow(
              label: (mine ? 'crm.tasks.field.reason' : 'crm.tasks.field.approval_reason').tr(),
              value: reasons.join('\n'),
              labelWidth: lw,
            ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.spaceBetween,
            children: [
              if (onApprove != null) CrmButton(label: 'crm.tasks.decide.approve'.tr(), onPressed: onApprove),
              if (onReject != null)
                CrmButton(label: 'crm.tasks.decide.reject'.tr(), outlined: true, danger: true, onPressed: onReject),
              Text(
                crmTaskActionLabel(task),
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: CrmColors.link),
              ),
            ],
          ),
        ],
      ),
    );
    if (!highlighted) return card;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: CrmColors.primary, width: 2),
      ),
      child: card,
    );
  }
}
