import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';
import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../../core/services/module_business_service.dart';
import '../../../../../core/utils/app_toast.dart';
import '../../../../auth/presentation/providers/auth_provider.dart';
import '../../../data/datasources/workspace_links_api.dart';
import '../../../data/datasources/workspace_procedure_api.dart';
import '../../../data/datasources/workspace_project_load_api.dart';
import '../../../data/models/workspace_models.dart';
import '../../../domain/procedure_actions_model.dart';
import '../../../domain/procedure_steps_model.dart';
import 'task_detail_format.dart';
import '../../../../../core/lifecycle/polling_controller.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Nút "Quy trình" của một công việc trong dự án (web `ProcedureActions` + `ProcedureRetryDialog`):
/// Tạo quy trình / Thử mở lại / Đổi quy trình. Workspace chỉ ghi yêu cầu, module Quy trình tự mở hồ sơ rồi báo về,
/// nên sau khi gửi thì nạp lại vài giây một lần cho tới khi hồ sơ xuất hiện (hoặc bị từ chối).
class WorkspaceProcedureActions extends StatefulWidget {
  final StandaloneTaskItem item;
  final bool canWrite;

  /// Việc đã có liên kết sang module khác (có thể gồm hồ sơ quy trình).
  final bool hasLinks;

  /// Gọi khi hồ sơ quy trình vừa mở hoặc vừa đổi, để màn cha nạp lại.
  final VoidCallback onChanged;

  const WorkspaceProcedureActions({
    super.key,
    required this.item,
    required this.canWrite,
    required this.hasLinks,
    required this.onChanged,
  });

  @override
  State<WorkspaceProcedureActions> createState() => _WorkspaceProcedureActionsState();
}

class _WorkspaceProcedureActionsState extends State<WorkspaceProcedureActions> {
  final WorkspaceLinksApi _links = WorkspaceLinksApi();
  final WorkspaceProcedureApi _api = WorkspaceProcedureApi();

  Map<String, dynamic>? _ref;
  WorkItemProcedureSteps? _steps;
  ProcedureRequestState? _request;
  ProcedureGateSettings _gate = const ProcedureGateSettings();
  bool _loaded = false;
  PollingController? _poll;
  int _pollCount = 0;

  bool get _isProcedure => widget.item.meta.executionType == 'procedure';
  bool get _eligible => !widget.item.meta.isPhase && !widget.item.isReversed && widget.item.status != 'cancelled';

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void didUpdateWidget(covariant WorkspaceProcedureActions old) {
    super.didUpdateWidget(old);
    if (old.item.id != widget.item.id) {
      _poll?.dispose();
      _ref = null;
      _steps = null;
      _request = null;
      _loaded = false;
      _refresh();
    }
  }

  @override
  void dispose() {
    _poll?.dispose();
    super.dispose();
  }

  /// Nạp con trỏ sang hồ sơ quy trình, các bước (để biết hồ sơ đã được xử lý chưa) và yêu cầu đang chờ.
  Future<void> _refresh() async {
    if (!_isProcedure && !widget.hasLinks && _request == null) {
      if (mounted) setState(() => _loaded = true);
      return;
    }
    final id = widget.item.id;
    final links = await _links.listWorkItemLinks(id);
    Map<String, dynamic>? ref;
    if (links.ok) {
      for (final r in links.data!.items) {
        if (r['moduleKey'] == 'procedure-engine' && (r['entityType'] == null || r['entityType'] == 'work_item')) {
          ref = r;
          break;
        }
      }
    }
    WorkItemProcedureSteps? steps;
    ProcedureRequestState? request;
    if (ref != null) {
      final res = await _links.procedureSteps(id);
      if (res.ok) steps = res.data;
    } else if (_isProcedure) {
      final projectId = widget.item.projectId;
      if (projectId != null && projectId.isNotEmpty) {
        final res = await _api.requestOf(projectId, id);
        if (res.ok) request = res.data;
      }
    }
    if (!mounted || id != widget.item.id) return;
    final hadRef = _ref != null;
    setState(() {
      _loaded = true;
      _ref = ref;
      _steps = steps;
      _request = ref != null ? null : (request ?? _request);
    });
    if (ref != null && !hadRef && _pollCount > 0) {
      _stopPolling();
      AppToast.show(context, 'Đã mở hồ sơ quy trình ${ref['externalCode'] ?? ''}'.trim());
      widget.onChanged();
    } else if (ref == null && _request?.status == 'rejected') {
      _stopPolling();
    }
  }

  void _stopPolling() {
    _poll?.dispose();
    _poll = null;
    _pollCount = 0;
  }

  /// Quy trình mở hồ sơ qua sự kiện (vài giây): nạp lại định kỳ tới khi hồ sơ xuất hiện, tối đa 40 giây.
  void _startPolling() {
    _poll?.dispose();
    _pollCount = 1;
    _poll = PollingController(
      name: 'procedure_open_wait',
      interval: const Duration(seconds: 3),
      onTick: () {
        _pollCount++;
        if (_pollCount > 14 || !mounted) {
          _stopPolling();
          return null;
        }
        return _refresh();
      },
    )..start();
  }

  Future<ProcedureGateSettings> _loadGate() async {
    final res = await _api.gateSettings();
    if (res.ok && res.data != null) _gate = res.data!;
    return _gate;
  }

  /// Quy trình người này khởi tạo được: đã công bố và được phân vai S; quản trị được ghi đè thì mọi quy trình đã công bố.
  Future<List<ProcedureOption>> _startable({required bool onlyStartable}) async {
    final ws = await ModuleBusinessService().getProcedureWorkspace();
    final defs = [
      for (final d in ws.definitions)
        {
          'id': d.id,
          'code': d.code,
          'name': d.name,
          'status': d.status,
          'steps': [
            for (final s in d.steps)
              {
                'assignments': [
                  for (final a in s.assignments) {'role': a.role, 'subjectType': a.subjectType, 'subjectId': a.subjectId},
                ],
              },
          ],
        },
    ];
    if (!onlyStartable) return publishedProcedures(defs);
    final userId = AuthProvider.instance?.userId ?? '';
    var nodes = const <String>{};
    if (userId.isNotEmpty) {
      final res = await WorkspaceProjectLoadApi().loadViewerOrgNodeIds(userId);
      if (res.ok) nodes = res.data ?? const {};
    }
    return startableProcedures(
      defs,
      userId: userId,
      orgNodeIds: nodes,
      canOverride: ws.permissions['canOverrideActions'] == true,
    );
  }

  Future<void> _openMenu() async {
    final gate = await _loadGate();
    if (!mounted) return;
    final item = widget.item;
    final linked = _ref != null;
    final pending = _request?.status == 'pending';
    final startReason = linked
        ? 'Công việc này đã gắn một hồ sơ quy trình.'
        : pending
            ? 'Đang mở hồ sơ cho công việc này; chờ vài giây.'
            : startProcedureGateReason(gate, item.status);
    final changeReason = !linked
        ? 'Công việc chưa gắn hồ sơ quy trình nào.'
        : pending
            ? 'Đang mở hồ sơ cho công việc này; chờ vài giây.'
            : changeProcedureGateReason(gate, item.status) ?? procedureChangeBlockReason(_steps);
    final retry = _isProcedure && !linked;
    final action = await showAppModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              enabled: startReason == null,
              leading: const Icon(LucideIcons.circlePlay),
              title: Text(retry ? 'Thử mở lại quy trình' : 'Tạo quy trình'),
              subtitle: startReason == null ? null : Text(startReason),
              onTap: startReason == null ? () => Navigator.of(ctx).pop('start') : null,
            ),
            ListTile(
              enabled: changeReason == null,
              leading: const Icon(LucideIcons.arrowLeftRight),
              title: const Text('Đổi quy trình'),
              subtitle: changeReason == null ? null : Text(changeReason),
              onTap: changeReason == null ? () => Navigator.of(ctx).pop('change') : null,
            ),
          ],
        ),
      ),
    );
    if (!mounted || action == null) return;
    await _openPicker(change: action == 'change', retry: retry);
  }

  Future<void> _openPicker({required bool change, required bool retry}) async {
    final item = widget.item;
    final code = (_ref?['externalCode'] ?? _steps?.instanceCode ?? '').toString();
    final current = _request?.definitionId;
    await showAppModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => _ProcedurePickerSheet(
        title: change
            ? 'Đổi quy trình'
            : retry
                ? 'Thử mở lại quy trình'
                : 'Tạo quy trình cho công việc',
        intro: change
            ? 'Hồ sơ $code sẽ bị xoá và thay bằng hồ sơ mới theo quy trình bạn chọn. Công việc giữ nguyên.'
            : '${item.code} · ${item.title}',
        submitLabel: change ? 'Đổi quy trình' : 'Mở hồ sơ',
        preselect: retry ? current : null,
        load: () => _startable(onlyStartable: !retry),
        emptyText: retry
            ? 'Không đọc được quy trình nào. Module Quy trình có thể đang tạm ngưng.'
            : 'Bạn chưa được phân vai S ở quy trình nào đã công bố.',
        onSubmit: (option) async {
          final res = change ? await _api.change(item.id, option.id) : await _api.request(item.id, option.id);
          if (!res.ok) return res.error ?? (change ? 'Không đổi được quy trình.' : 'Không mở được hồ sơ quy trình.');
          if (!mounted) return null;
          if (change) {
            AppToast.show(context, 'Đã đổi quy trình.');
            await _refresh();
            widget.onChanged();
          } else {
            setState(() => _request = res.data);
            AppToast.show(context, 'Đã gửi yêu cầu mở quy trình.');
            _startPolling();
          }
          return null;
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_eligible || !_loaded) return const SizedBox.shrink();
    final linked = _ref != null;
    final pending = _isProcedure && !linked ? pendingProcedureOf(_request) : null;
    if (!widget.canWrite && pending == null) return const SizedBox.shrink();
    final isPending = _request?.status == 'pending';
    final tone = pending?.status == 'rejected' ? WebPalette.danger600Xb91c1c : kTaskMuted;
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: WebPalette.neutral50,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: WebPalette.neutral200),
      ),
      child: Row(
        children: [
          isPending
              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
              : Icon(LucideIcons.network, size: 18, color: tone),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  linked
                      ? 'Hồ sơ quy trình ${_ref!['externalCode'] ?? ''}'.trim()
                      : (pending?.label ?? 'Chưa gắn hồ sơ quy trình'),
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: linked ? kTaskInk : tone),
                ),
                if (pending != null && pending.status != 'pending')
                  Text(pending.hint, style: const TextStyle(fontSize: 11.5, color: kTaskMuted)),
              ],
            ),
          ),
          if (widget.canWrite)
            TextButton(
              onPressed: isPending ? null : _openMenu,
              style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
              child: const Text('Quy trình'),
            ),
        ],
      ),
    );
  }
}

/// Hộp chọn quy trình: tải danh sách khi mở, báo lỗi của máy chủ ngay trong hộp.
class _ProcedurePickerSheet extends StatefulWidget {
  final String title;
  final String intro;
  final String submitLabel;
  final String? preselect;
  final String emptyText;
  final Future<List<ProcedureOption>> Function() load;

  /// Trả lời nhắn lỗi để hiện trong hộp; `null` là thành công (hộp tự đóng).
  final Future<String?> Function(ProcedureOption option) onSubmit;

  const _ProcedurePickerSheet({
    required this.title,
    required this.intro,
    required this.submitLabel,
    required this.preselect,
    required this.emptyText,
    required this.load,
    required this.onSubmit,
  });

  @override
  State<_ProcedurePickerSheet> createState() => _ProcedurePickerSheetState();
}

class _ProcedurePickerSheetState extends State<_ProcedurePickerSheet> {
  List<ProcedureOption>? _options;
  String? _selected;
  String? _error;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _selected = widget.preselect;
    widget.load().then((list) {
      if (!mounted) return;
      setState(() {
        _options = list;
        if (_selected != null && !list.any((o) => o.id == _selected)) _selected = null;
      });
    });
  }

  Future<void> _submit() async {
    final option = _options?.where((o) => o.id == _selected).firstOrNull;
    if (option == null) {
      setState(() => _error = 'Hãy chọn một quy trình.');
      return;
    }
    setState(() {
      _error = null;
      _submitting = true;
    });
    final error = await widget.onSubmit(option);
    if (!mounted) return;
    if (error == null) {
      Navigator.of(context).pop();
    } else {
      setState(() {
        _submitting = false;
        _error = error;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final options = _options;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.75),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                child: Text(widget.title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Text(widget.intro, style: const TextStyle(fontSize: 12.5, color: kTaskMuted)),
              ),
              Flexible(
                child: options == null
                    ? const Padding(
                        padding: EdgeInsets.all(24),
                        child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
                      )
                    : options.isEmpty
                        ? Padding(
                            padding: const EdgeInsets.all(16),
                            child: Text(widget.emptyText, style: const TextStyle(color: kTaskMuted)),
                          )
                        : RadioGroup<String>(
                            groupValue: _selected,
                            onChanged: (v) => _submitting ? null : setState(() => _selected = v),
                            child: ListView(
                              shrinkWrap: true,
                              children: [
                                for (final o in options)
                                  RadioListTile<String>(
                                    value: o.id,
                                    dense: true,
                                    title: Text(o.label, style: const TextStyle(fontSize: 13.5)),
                                  ),
                              ],
                            ),
                          ),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                  child: Text(_error!, style: const TextStyle(fontSize: 12.5, color: WebPalette.danger600Xb91c1c)),
                ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _submitting ? null : () => Navigator.of(context).pop(),
                        child: const Text('Huỷ'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton(
                        onPressed: _submitting || (options?.isEmpty ?? true) ? null : _submit,
                        child: _submitting
                            ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                            : Text(widget.submitLabel),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
