import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../../../../core/i18n/app_i18n.dart';
import '../../../../core/theme/colors.dart';
import '../../../../core/utils/app_toast.dart';
import '../../../../core/utils/user_resolver.dart';
import '../../../../shared/widgets/in_app_file_viewer_screen.dart';
import '../../data/services/maintenance_incident_api.dart';
import '../../data/services/maintenance_occurrence_api.dart';
import '../../domain/maintenance_occurrence.dart';
import '../widgets/dialogs/maintenance_occurrence_dialogs.dart';

/// Chi tiết một phiếu bảo trì / sự cố (web `OccurrenceDetail`): tình trạng và việc cần làm tiếp, hồ sơ Quy trình,
/// thông tin, nhật ký, tệp đính kèm (xem trong app), và xử lý phiếu: hoàn thành (nội dung thực hiện + tệp), gửi lại
/// quy trình khi bị từ chối, thử lại tạo phiếu, giao người, quản trị đóng tay.
class MaintenanceOccurrenceDetailScreen extends StatefulWidget {
  final String occurrenceId;

  /// Quyền đọc từ `GET /workspace`; thiếu thì màn tự nạp.
  final MaintPermissions? permissions;

  /// Gọi mỗi khi phiếu đổi (hoàn thành, gửi lại, giao người...) để màn danh sách nạp lại.
  final VoidCallback? onChanged;

  const MaintenanceOccurrenceDetailScreen({
    super.key,
    required this.occurrenceId,
    this.permissions,
    this.onChanged,
  });

  static Future<void> open(
    BuildContext context,
    String occurrenceId, {
    MaintPermissions? permissions,
    VoidCallback? onChanged,
  }) =>
      Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => MaintenanceOccurrenceDetailScreen(
          occurrenceId: occurrenceId,
          permissions: permissions,
          onChanged: onChanged,
        ),
      ));

  @override
  State<MaintenanceOccurrenceDetailScreen> createState() => _MaintenanceOccurrenceDetailScreenState();
}

const _blue = Color(0xFF2563EB);
const _red = Color(0xFFDC2626);
const _green = Color(0xFF16A34A);
const _amber = Color(0xFFD97706);
const _border = Color(0xFFE2E8F0);

String _tx(MaintText t) => t.key.tr(args: t.args);

const _knownStatuses = {'planned', 'in_progress', 'dispatch_pending', 'generated', 'completed', 'failed', 'blocked'};
const _knownPriorities = {'high', 'normal', 'low'};

String _statusLabel(String s) => _knownStatuses.contains(s) ? 'maintenance.occ.status_$s'.tr() : s;
String _priorityLabel(String p) =>
    _knownPriorities.contains(p.toLowerCase()) ? 'maintenance.occ.priority_${p.toLowerCase()}'.tr() : p;

class _MaintenanceOccurrenceDetailScreenState extends State<MaintenanceOccurrenceDetailScreen> {
  final _api = MaintenanceOccurrenceApi.instance;
  final _noteCtrl = TextEditingController();

  MaintOccurrence? _occ;
  MaintPermissions _perm = MaintPermissions.none;
  bool _loading = true;
  String? _loadError;

  List<MaintOccurrenceEvent>? _events;
  List<MaintAttachment> _attachments = const [];
  bool _loadingAttachments = false;
  List<MaintenanceMember>? _members;

  // Hoàn thành phiếu: tệp chờ tải lên, tệp đã lên (bấm thử lại không tải lại).
  final List<PlatformFile> _files = [];
  final Set<PlatformFile> _uploaded = {};
  bool _busy = false;
  bool _retrying = false;
  String? _formError;

  @override
  void initState() {
    super.initState();
    _perm = widget.permissions ?? MaintPermissions.none;
    UserResolver.ensureLoaded();
    _load();
  }

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  String _err(Object e, String fallbackKey) {
    if (e is MaintApiException) {
      if (e.isProcedureNotCompleted) return 'maintenance.occ.err_procedure_not_completed'.tr();
      if ((e.message ?? '').isNotEmpty) return e.message!;
    }
    return fallbackKey.tr();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final results = await Future.wait<Object?>([
        _api.load(widget.occurrenceId),
        if (widget.permissions == null) _api.workspace().then<Object?>((v) => v).catchError((_) => null),
      ]);
      if (!mounted) return;
      setState(() {
        _occ = results[0] as MaintOccurrence;
        if (widget.permissions == null && results.length > 1) {
          _perm = MaintPermissions.fromWorkspace(results[1] as Map<String, dynamic>?);
        }
        _loading = false;
      });
      _loadSide();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadError = _err(e, 'maintenance.occ.err_load');
      });
    }
  }

  /// Nhật ký và tệp đính kèm: lỗi thì nhật ký dùng các mốc dựng từ phiếu, tệp coi như rỗng (như web).
  void _loadSide() {
    final id = widget.occurrenceId;
    _api.events(id).then((v) {
      if (mounted) setState(() => _events = v);
    }).catchError((_) {
      if (mounted) setState(() => _events = const []);
    });
    _refreshAttachments();
  }

  Future<void> _refreshAttachments() async {
    setState(() => _loadingAttachments = true);
    try {
      final list = await _api.attachments(widget.occurrenceId);
      if (mounted) setState(() => _attachments = list);
    } catch (_) {
      if (mounted) setState(() => _attachments = const []);
    } finally {
      if (mounted) setState(() => _loadingAttachments = false);
    }
  }

  void _applySaved(MaintOccurrence saved) {
    if (!mounted) return;
    setState(() => _occ = saved);
    widget.onChanged?.call();
    _loadSide();
  }

  // ---------------------------------------------------------------- Thao tác

  Future<void> _openAttachment(MaintAttachment a) async {
    try {
      final url = await _api.attachmentUrl(widget.occurrenceId, a.id);
      if (!mounted) return;
      if (url.isEmpty) throw const MaintApiException();
      await InAppFileViewerScreen.open(context, fileName: a.fileName, url: url, contentType: a.contentType);
    } catch (e) {
      if (mounted) AppToast.error(context, _err(e, 'maintenance.occ.err_attachment_url'));
    }
  }

  Future<void> _removeAttachment(MaintAttachment a) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('maintenance.occ.attach_remove_title'.tr()),
        content: Text('maintenance.occ.attach_remove_desc'.tr(args: {'name': a.fileName})),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('maintenance.occ.cancel'.tr())),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: _red),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('maintenance.occ.attach_remove'.tr()),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await _api.removeAttachment(widget.occurrenceId, a.id);
      await _refreshAttachments();
    } catch (e) {
      if (mounted) AppToast.error(context, _err(e, 'maintenance.occ.err_attachment_remove'));
    }
  }

  Future<void> _pickFiles() async {
    try {
      final picked = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: maintenanceAttachmentTypes.keys.toList(),
      );
      if (!mounted || picked.isEmpty) return;
      final rejected = <String>[];
      final accepted = <PlatformFile>[];
      for (final f in picked) {
        final size = f.lengthSync() ?? await f.length() ?? 0;
        final reason = checkMaintenanceAttachment(f.name, size);
        if (reason != null) {
          rejected.add(_tx(reason));
        } else {
          accepted.add(f);
        }
      }
      if (!mounted) return;
      setState(() {
        _files.addAll(accepted);
        _formError = rejected.isEmpty ? null : 'maintenance.occ.attach_rejected'.tr(args: {'list': rejected.join('; ')});
      });
    } catch (_) {
      if (mounted) AppToast.error(context, 'maintenance.occ.err_pick_file'.tr());
    }
  }

  /// Web `useCompletion.submit`: tải tệp lên trước (tệp đã lên thì bỏ qua), rồi đóng phiếu với nội dung thực hiện.
  Future<void> _complete() async {
    final occ = _occ;
    final note = _noteCtrl.text.trim();
    if (occ == null || note.isEmpty || _busy) return;
    setState(() {
      _busy = true;
      _formError = null;
    });
    try {
      for (final f in _files) {
        if (_uploaded.contains(f)) continue;
        final bytes = await f.readAsBytes();
        await _api.uploadAttachment(occ.id,
            fileName: f.name, bytes: bytes, note: 'maintenance.occ.attach_note_on_complete'.tr());
        _uploaded.add(f);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _formError = _err(e, 'maintenance.occ.err_upload');
        });
      }
      return;
    }
    try {
      final saved = await _api.complete(occ.id, note);
      if (!mounted) return;
      _noteCtrl.clear();
      setState(() {
        _files.clear();
        _uploaded.clear();
        _busy = false;
      });
      AppToast.success(context, 'maintenance.occ.completed_ok'.tr());
      _applySaved(saved);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      AppToast.error(context, _err(e, 'maintenance.occ.err_complete'));
    }
  }

  Future<void> _retryDispatch() async {
    final occ = _occ;
    if (occ == null || _retrying) return;
    setState(() => _retrying = true);
    try {
      final saved = await _api.redispatch(occ.id);
      if (!mounted) return;
      if (saved.status == 'failed') {
        final why = describeDispatchFailure(saved.failureReason).map(_tx).join(' ');
        AppToast.error(context, '${'maintenance.occ.redispatch_still_failed'.tr()}${why.isEmpty ? '' : ': $why'}');
      } else {
        AppToast.success(context, 'maintenance.occ.redispatch_ok'.tr());
      }
      _applySaved(saved);
    } catch (e) {
      if (mounted) AppToast.error(context, _err(e, 'maintenance.occ.err_redispatch'));
    } finally {
      if (mounted) setState(() => _retrying = false);
    }
  }

  String _subtitle(MaintOccurrence o) => [o.title, o.assetName ?? o.assetCode].where((s) => s.isNotEmpty).join(' · ');

  Future<void> _resubmit() async {
    final occ = _occ;
    if (occ == null) return;
    await showMaintenanceNoteDialog(
      context,
      title: 'maintenance.occ.resubmit_title'.tr(),
      subtitle: _subtitle(occ),
      label: 'maintenance.occ.resubmit_label'.tr(),
      hint: 'maintenance.occ.resubmit_hint'.tr(),
      submitLabel: 'maintenance.occ.resubmit'.tr(),
      describeError: (e) => _err(e, 'maintenance.occ.err_resubmit'),
      onSubmit: (note) async {
        final saved = await _api.resubmit(occ.id, note);
        if (!mounted) return;
        AppToast.success(
          context,
          saved.procedure != null
              ? 'maintenance.occ.resubmit_ok_attempt'.tr(args: {'n': saved.procedure!.attempt})
              : 'maintenance.occ.resubmit_ok'.tr(),
        );
        _applySaved(saved);
      },
    );
  }

  Future<void> _override() async {
    final occ = _occ;
    if (occ == null) return;
    await showMaintenanceNoteDialog(
      context,
      title: 'maintenance.occ.override_title'.tr(),
      subtitle: _subtitle(occ),
      label: 'maintenance.occ.override_label'.tr(),
      hint: 'maintenance.occ.override_hint'.tr(),
      submitLabel: 'maintenance.occ.override'.tr(),
      danger: true,
      describeError: (e) => _err(e, 'maintenance.occ.err_complete'),
      onSubmit: (note) async {
        final saved = await _api.complete(occ.id, note, override: true);
        if (!mounted) return;
        AppToast.success(context, 'maintenance.occ.override_ok'.tr());
        _applySaved(saved);
      },
    );
  }

  Future<void> _assign() async {
    final occ = _occ;
    if (occ == null) return;
    _members ??= await MaintenanceIncidentApi().members();
    if (!mounted) return;
    final picked = await pickMaintenanceAssignee(context, members: _members!, currentId: occ.assigneeId);
    if (picked == null || !mounted) return;
    final none = picked.userId.isEmpty;
    if ((none && occ.assigneeId == null) || picked.userId == occ.assigneeId) return;
    try {
      final saved = await _api.assign(
        occ.id,
        assigneeId: none ? null : picked.userId,
        assigneeName: none ? null : picked.displayName,
      );
      if (!mounted) return;
      AppToast.success(
        context,
        none ? 'maintenance.occ.unassigned_ok'.tr() : 'maintenance.occ.assigned_ok'.tr(args: {'name': picked.displayName}),
      );
      _applySaved(saved);
    } catch (e) {
      if (mounted) AppToast.error(context, _err(e, 'maintenance.occ.err_assign'));
    }
  }

  // ---------------------------------------------------------------- Giao diện

  @override
  Widget build(BuildContext context) {
    final occ = _occ;
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: AppColors.slate900,
        foregroundColor: Colors.white,
        elevation: 0,
        title: Text(
          occ?.title ?? 'maintenance.occ.screen_title'.tr(),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), tooltip: 'maintenance.occ.refresh'.tr(), onPressed: _load),
        ],
      ),
      body: _loading && occ == null
          ? const Center(child: CircularProgressIndicator())
          : occ == null
              ? _message(_loadError ?? 'maintenance.occ.err_load'.tr())
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
                    children: _content(occ),
                  ),
                ),
    );
  }

  Widget _message(String text) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(text, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.slate600)),
            const SizedBox(height: 12),
            OutlinedButton(onPressed: _load, child: Text('maintenance.occ.retry'.tr())),
          ]),
        ),
      );

  List<Widget> _content(MaintOccurrence o) {
    final open = MaintRules.isOpen(o);
    final canManage = _perm.canManageOccurrences;
    final blockText = MaintRules.completionBlockText(o);
    final canResubmit = canManage && MaintRules.canResubmit(o);
    final canOverride = canManage && _perm.canOverrideOccurrences && blockText != null && open;
    final failure = (o.status == 'failed' || o.status == 'dispatch_pending')
        ? describeDispatchFailure(o.failureReason).map(_tx).join(' ')
        : '';
    return [
      _header(o),
      const SizedBox(height: 12),
      _summary(o),
      if (MaintRules.canResubmit(o)) ...[const SizedBox(height: 12), _rejection(o, canResubmit)],
      if (failure.isNotEmpty) ...[const SizedBox(height: 12), _failure(o, failure, canManage)],
      if (o.procedure != null) ...[const SizedBox(height: 12), _procedure(o)],
      const SizedBox(height: 12),
      _info(o, canManage),
      if (o.procedureInstanceCode != null && o.procedure == null) ...[
        const SizedBox(height: 12),
        _section('maintenance.occ.section_procedure'.tr(), [
          Text('maintenance.occ.procedure_code'.tr(args: {'code': o.procedureInstanceCode}),
              style: const TextStyle(fontSize: 13, color: AppColors.slate700)),
        ]),
      ],
      const SizedBox(height: 12),
      _timeline(o),
      const SizedBox(height: 12),
      _attachmentSection(o, open),
      const SizedBox(height: 12),
      if (!open)
        _result(o)
      else if (blockText != null)
        _blocked(blockText, canManage: canManage, canResubmit: canResubmit, canOverride: canOverride)
      else if (canManage)
        _completion()
      else
        _note('maintenance.occ.read_only'.tr()),
    ];
  }

  Widget _pill(String text, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(6)),
        child: Text(text, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: color)),
      );

  static Color statusColor(String status) => switch (status) {
        'completed' => _green,
        'in_progress' => _blue,
        'planned' => const Color(0xFF6366F1),
        'dispatch_pending' || 'generated' => _amber,
        'failed' || 'blocked' => _red,
        _ => AppColors.slate500,
      };

  Widget _header(MaintOccurrence o) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(o.title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
      const SizedBox(height: 6),
      Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
        _pill(o.isIncident ? 'maintenance.occ.kind_incident'.tr() : 'maintenance.occ.kind_preventive'.tr(),
            o.isIncident ? _red : _blue),
        Text(o.assetLabel, style: const TextStyle(fontSize: 13, color: AppColors.slate600)),
        if (o.code != null)
          Text(o.code!, style: const TextStyle(fontSize: 12, fontFamily: 'monospace', color: AppColors.slate600)),
      ]),
    ]);
  }

  Widget _summary(MaintOccurrence o) {
    final due = MaintRules.isOpen(o) ? MaintRules.describeDue(o, DateTime.now()) : MaintRules.describeCompletion(o);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.slate50,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _border),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
          _pill(_statusLabel(o.status), statusColor(o.status)),
          _pill(_priorityLabel(o.priority),
              o.priority == 'High' ? _red : (o.priority == 'Low' ? AppColors.slate500 : _blue)),
          if (due != null)
            Text(_tx(due.text),
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: due.late ? _red : AppColors.slate700)),
        ]),
        const SizedBox(height: 8),
        Text(_tx(MaintRules.describeNextStep(o)),
            style: const TextStyle(fontSize: 13, color: AppColors.slate700, height: 1.4)),
      ]),
    );
  }

  Widget _alert({required Color color, required Color bg, required List<Widget> children}) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: color.withValues(alpha: 0.35)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children),
      );

  Widget _rejection(MaintOccurrence o, bool canResubmit) {
    final reason = MaintRules.rejectionReason(o);
    final rejected = o.procedure?.status == 'rejected';
    return _alert(color: _red, bg: const Color(0xFFFEF2F2), children: [
      Text(
        rejected ? 'maintenance.occ.rejected_title'.tr() : 'maintenance.occ.cancelled_title'.tr(),
        style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold, color: Color(0xFF991B1B)),
      ),
      const SizedBox(height: 4),
      Text(
        reason.isEmpty ? 'maintenance.occ.no_reason'.tr() : 'maintenance.occ.reason'.tr(args: {'reason': reason}),
        style: const TextStyle(fontSize: 13, color: Color(0xFF991B1B)),
      ),
      if (canResubmit) ...[
        const SizedBox(height: 8),
        FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: _red),
          onPressed: _resubmit,
          icon: const Icon(Icons.send_outlined, size: 16),
          label: Text('maintenance.occ.resubmit'.tr()),
        ),
      ],
    ]);
  }

  Widget _failure(MaintOccurrence o, String text, bool canManage) {
    final failed = o.status == 'failed';
    return _alert(
      color: failed ? _red : _amber,
      bg: failed ? const Color(0xFFFEF2F2) : const Color(0xFFFFFBEB),
      children: [
        Text(
          failed ? 'maintenance.occ.failure_title'.tr() : 'maintenance.occ.pending_title'.tr(),
          style: TextStyle(
              fontSize: 13.5, fontWeight: FontWeight.bold, color: failed ? const Color(0xFF991B1B) : const Color(0xFF92400E)),
        ),
        const SizedBox(height: 4),
        Text(text, style: const TextStyle(fontSize: 13, color: AppColors.slate700)),
        if (canManage && MaintRules.canRetryDispatch(o)) ...[
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: _retrying ? null : _retryDispatch,
            icon: const Icon(Icons.replay, size: 16),
            label: Text(_retrying ? 'maintenance.occ.redispatching'.tr() : 'maintenance.occ.redispatch'.tr()),
          ),
        ],
      ],
    );
  }

  Widget _section(String title, List<Widget> children, {Widget? aside}) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _border),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
              child: Text(title,
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
            ),
            ?aside,
          ]),
          const SizedBox(height: 10),
          ...children,
        ]),
      );

  Widget _procedure(MaintOccurrence o) {
    final p = o.procedure!;
    final chips = MaintRules.procedureChips(o);
    Color tone(String t) => switch (t) {
          'red' => _red,
          'green' => _green,
          'amber' => _amber,
          'slate' => AppColors.slate500,
          _ => _blue,
        };
    return _section('maintenance.occ.section_procedure'.tr(), [
      Text('maintenance.occ.procedure_code'.tr(args: {'code': p.instanceCode}),
          style: const TextStyle(fontSize: 13, color: AppColors.slate700)),
      const SizedBox(height: 8),
      Wrap(spacing: 6, runSpacing: 6, children: [
        for (final c in chips) _pill(c.parts.map(_tx).join(' · '), tone(c.tone)),
      ]),
    ]);
  }

  Widget _fact(String label, Widget value) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label.toUpperCase(),
              style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: AppColors.slate500, letterSpacing: 0.4)),
          const SizedBox(height: 2),
          value,
        ]),
      );

  Widget _text(String v) => Text(v, style: const TextStyle(fontSize: 13.5, color: Color(0xFF1E293B)));

  Widget _info(MaintOccurrence o, bool canManage) {
    final canAssign = MaintRules.canAssign(o, canManage);
    final assignee = o.assigneeName ?? 'maintenance.occ.unassigned'.tr();
    return _section('maintenance.occ.section_info'.tr(), [
      _fact('maintenance.occ.f_asset'.tr(), _text(o.assetLabel.isEmpty ? '—' : o.assetLabel)),
      _fact('maintenance.occ.f_schedule'.tr(), _text(o.scheduleTitle ?? 'maintenance.occ.unscheduled'.tr())),
      _fact('maintenance.occ.f_due'.tr(), _text(formatMaintenanceDate(o.dueAt, withTime: false))),
      _fact('maintenance.occ.f_created'.tr(), _text(formatMaintenanceDate(o.createdAt))),
      _fact(
        'maintenance.occ.f_assignee'.tr(),
        canAssign
            ? InkWell(
                onTap: _assign,
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Flexible(
                    child: Text(assignee,
                        style: const TextStyle(fontSize: 13.5, color: _blue, fontWeight: FontWeight.w600)),
                  ),
                  const SizedBox(width: 4),
                  const Icon(Icons.edit_outlined, size: 15, color: _blue),
                ]),
              )
            : _text(assignee),
      ),
      if (o.createdByName != null) _fact('maintenance.occ.f_reporter'.tr(), _text(o.createdByName!)),
      if (o.description != null) ...[
        const Divider(height: 16, color: _border),
        _fact('maintenance.occ.f_description'.tr(), _text(o.description!)),
      ],
    ]);
  }

  Widget _timeline(MaintOccurrence o) {
    final events = _events;
    final rows = <({String? at, String text})>[
      if (events != null && events.isNotEmpty)
        for (final e in events) (at: e.at, text: e.summary)
      else
        for (final e in MaintRules.describeTimeline(o)) (at: e.at, text: _tx(e.text)),
    ];
    return _section(
      'maintenance.occ.section_history'.tr(),
      [
        for (final r in rows)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                margin: const EdgeInsets.only(top: 6, right: 10),
                width: 8,
                height: 8,
                decoration: const BoxDecoration(color: _blue, shape: BoxShape.circle),
              ),
              Expanded(
                child: Text.rich(TextSpan(children: [
                  TextSpan(text: r.text, style: const TextStyle(fontSize: 13, color: Color(0xFF1E293B))),
                  if (r.at != null)
                    TextSpan(
                      text: '  ${formatMaintenanceDate(r.at)}',
                      style: const TextStyle(fontSize: 11.5, color: AppColors.slate500),
                    ),
                ])),
              ),
            ]),
          ),
      ],
      aside: events == null
          ? Text('maintenance.occ.loading'.tr(), style: const TextStyle(fontSize: 11.5, color: AppColors.slate500))
          : null,
    );
  }

  Widget _attachmentSection(MaintOccurrence o, bool open) {
    return _section(
      'maintenance.occ.section_attachments'.tr(args: {'n': _attachments.length}),
      [
        if (_attachments.isEmpty && !_loadingAttachments)
          Text('maintenance.occ.attach_empty'.tr(), style: const TextStyle(fontSize: 13, color: AppColors.slate500)),
        for (final a in _attachments)
          Container(
            margin: const EdgeInsets.only(bottom: 6),
            padding: const EdgeInsets.fromLTRB(10, 8, 4, 8),
            decoration: BoxDecoration(
              color: AppColors.slate50,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: _border),
            ),
            child: Row(children: [
              Expanded(
                child: InkWell(
                  onTap: () => _openAttachment(a),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(
                      a.sizeBytes != null ? '${a.fileName} (${formatMaintenanceFileSize(a.sizeBytes!)})' : a.fileName,
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF0F172A)),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      [
                        formatMaintenanceDate(a.createdAt, withTime: false),
                        if (a.uploadedBy.isNotEmpty) UserResolver.resolve(a.uploadedBy, fallback: a.uploadedBy),
                        ?a.note,
                      ].join(' · '),
                      style: const TextStyle(fontSize: 11.5, color: AppColors.slate500),
                    ),
                  ]),
                ),
              ),
              TextButton(onPressed: () => _openAttachment(a), child: Text('maintenance.occ.attach_open'.tr())),
              if (_perm.canDeleteAttachments && open)
                IconButton(
                  tooltip: 'maintenance.occ.attach_remove'.tr(),
                  icon: const Icon(Icons.delete_outline, size: 20, color: _red),
                  onPressed: () => _removeAttachment(a),
                ),
            ]),
          ),
      ],
      aside: _loadingAttachments
          ? Text('maintenance.occ.loading'.tr(), style: const TextStyle(fontSize: 11.5, color: AppColors.slate500))
          : null,
    );
  }

  Widget _result(MaintOccurrence o) {
    final note = o.completionNote ??
        (o.completionMode == 'procedure' ? 'maintenance.occ.result_auto'.tr() : 'maintenance.occ.result_no_note'.tr());
    final meta = [
      if (o.completedAt != null) formatMaintenanceDate(o.completedAt),
      ?o.completedByName,
    ].join(' · ');
    return _section(
      'maintenance.occ.section_result'.tr(),
      [
        if (o.completionMode != null) ...[
          Text(
            'maintenance.occ.completion_mode'.tr(args: {
              'mode': const {'procedure', 'manual', 'override'}.contains(o.completionMode)
                  ? 'maintenance.occ.mode_${o.completionMode}'.tr()
                  : o.completionMode,
              'code': o.completionMode == 'procedure' && o.procedure != null
                  ? ' (${'maintenance.occ.procedure_code'.tr(args: {'code': o.procedure!.instanceCode})})'
                  : '',
            }),
            style: const TextStyle(fontSize: 13, color: AppColors.slate700),
          ),
          const SizedBox(height: 6),
        ],
        _text(note),
      ],
      aside: meta.isEmpty ? null : Text(meta, style: const TextStyle(fontSize: 11.5, color: AppColors.slate500)),
    );
  }

  Widget _note(String text) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.slate50,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: _border),
        ),
        child: Text(text, style: const TextStyle(fontSize: 13, color: AppColors.slate600)),
      );

  Widget _blocked(MaintText reason, {required bool canManage, required bool canResubmit, required bool canOverride}) {
    if (!canManage) return _note(_tx(reason));
    return _alert(color: _amber, bg: const Color(0xFFFFFBEB), children: [
      Text(_tx(reason), style: const TextStyle(fontSize: 13, color: Color(0xFF92400E))),
      if (canResubmit || canOverride) ...[
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 6, children: [
          if (canResubmit)
            FilledButton.icon(
              onPressed: _resubmit,
              icon: const Icon(Icons.send_outlined, size: 16),
              label: Text('maintenance.occ.resubmit'.tr()),
            ),
          if (canOverride)
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(foregroundColor: _red),
              onPressed: _override,
              icon: const Icon(Icons.lock_outline, size: 16),
              label: Text('maintenance.occ.override'.tr()),
            ),
        ]),
      ],
    ]);
  }

  Widget _completion() {
    return _section('maintenance.occ.section_complete'.tr(), [
      Text('maintenance.occ.complete_label'.tr(), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
      const SizedBox(height: 6),
      TextField(
        controller: _noteCtrl,
        enabled: !_busy,
        minLines: 3,
        maxLines: 6,
        maxLength: 2000,
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(
          hintText: 'maintenance.occ.complete_hint'.tr(),
          hintStyle: const TextStyle(fontSize: 13, color: AppColors.slate400),
          border: const OutlineInputBorder(),
          isDense: true,
        ),
      ),
      for (var i = 0; i < _files.length; i++)
        Row(children: [
          const Icon(Icons.attach_file, size: 16, color: AppColors.slate500),
          const SizedBox(width: 4),
          Expanded(
            child: Text(_files[i].name,
                maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5)),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.close, size: 16),
            onPressed: _busy
                ? null
                : () => setState(() {
                      _uploaded.remove(_files.removeAt(i));
                    }),
          ),
        ]),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: _busy ? null : _pickFiles,
          icon: const Icon(Icons.attach_file, size: 16),
          label: Text('maintenance.occ.attach_add'.tr()),
        ),
      ),
      if (_formError != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text(_formError!, style: const TextStyle(fontSize: 12.5, color: _red)),
        ),
      SizedBox(
        width: double.infinity,
        child: FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: _green),
          onPressed: _busy || _noteCtrl.text.trim().isEmpty ? null : _complete,
          icon: _busy
              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              : const Icon(Icons.check_circle_outline, size: 18),
          label: Text('maintenance.occ.complete'.tr()),
        ),
      ),
    ]);
  }
}
