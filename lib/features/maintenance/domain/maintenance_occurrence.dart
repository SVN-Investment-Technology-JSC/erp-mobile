/// Phiếu bảo trì (web `MaintenanceOccurrence`, `@enterprise-platform/contracts-maintenance`) và các luật hiển thị/thao
/// tác của web `occurrence-rules.ts`, `maintenance-messages.ts`. Thuần Dart để kiểm thử: chữ hiển thị trả dạng khoá dịch
/// kèm tham số ([MaintText]), màn hình tự dịch.
library;

/// Một câu hiển thị: khoá dịch và tham số.
typedef MaintText = ({String key, Map<String, Object?> args});

MaintText _t(String key, [Map<String, Object?> args = const {}]) => (key: key, args: args);

String? _str(dynamic v) {
  if (v == null) return null;
  final s = v.toString().trim();
  return s.isEmpty ? null : s;
}

int? _int(dynamic v) => v is num ? v.toInt() : int.tryParse(v?.toString() ?? '');

/// Id phiếu mở từ hash `#history/<id>` của Bảo trì (thông báo, `/maintenance/occurrences/<id>`), như web
/// `useHashView` + `loadMaintenanceOccurrence(sub)`. Nhận hash hoặc cả đường dẫn có `#`. Hash khác trả `null`.
String? maintenanceHistoryHashTarget(String link) {
  final hashIndex = link.indexOf('#');
  if (hashIndex < 0) return null;
  final hash = link.substring(hashIndex + 1);
  final slash = hash.indexOf('/');
  if (slash < 0 || hash.substring(0, slash) != 'history') return null;
  final sub = hash.substring(slash + 1).trim();
  if (sub.isEmpty) return null;
  try {
    final value = Uri.decodeComponent(sub).trim();
    return value.isEmpty ? null : value;
  } catch (_) {
    return sub;
  }
}

/// Tóm tắt hồ sơ Quy trình của phiếu (web `OccurrenceProcedureSummary`).
class MaintProcedureSummary {
  final int attempt;
  final String instanceId;
  final String instanceCode;

  /// `running` | `completed` | `rejected` | `cancelled` | `reversed`.
  final String status;
  final String? currentStepName;
  final String? currentAssigneeLabel;
  final int? stepsDone;
  final int? stepsTotal;
  final int? checklistDone;
  final int? checklistTotal;
  final String? rejectionReason;

  const MaintProcedureSummary({
    required this.attempt,
    required this.instanceId,
    required this.instanceCode,
    required this.status,
    this.currentStepName,
    this.currentAssigneeLabel,
    this.stepsDone,
    this.stepsTotal,
    this.checklistDone,
    this.checklistTotal,
    this.rejectionReason,
  });

  factory MaintProcedureSummary.fromJson(Map<String, dynamic> j) => MaintProcedureSummary(
        attempt: _int(j['attempt']) ?? 1,
        instanceId: _str(j['instanceId']) ?? '',
        instanceCode: _str(j['instanceCode']) ?? '',
        status: _str(j['status']) ?? 'running',
        currentStepName: _str(j['currentStepName']),
        currentAssigneeLabel: _str(j['currentAssigneeLabel']),
        stepsDone: _int(j['stepsDone']),
        stepsTotal: _int(j['stepsTotal']),
        checklistDone: _int(j['checklistDone']),
        checklistTotal: _int(j['checklistTotal']),
        rejectionReason: _str(j['rejectionReason']),
      );
}

/// Phiếu bảo trì định kỳ hoặc sự cố.
class MaintOccurrence {
  final String id;

  /// `preventive` | `incident`.
  final String kind;
  final String? code;
  final String? scheduleId;
  final String? scheduleTitle;
  final String title;
  final String? description;
  final String assetCode;
  final String? assetName;
  final String dueAt;

  /// `Emergency` (chỉ sự cố, bảo trì 0013) | `High` | `Normal` | `Low`.
  final String priority;

  /// `planned` | `in_progress` | `dispatch_pending` | `generated` | `completed` | `failed` | `blocked`.
  final String status;
  final String? procedureInstanceId;
  final String? procedureInstanceCode;
  final String? failureReason;
  final String? assigneeId;
  final String? assigneeName;
  final String? completionNote;
  final String? completedByName;
  final String? createdByName;
  final String createdAt;
  final String? completedAt;
  final MaintProcedureSummary? procedure;

  /// `procedure` | `manual` | `override`.
  final String? completionMode;

  /// Sự cố từ chat khách (SVN Connect, bảo trì 0013): khách CRM, chat phiếu + tin gốc, hạn SLA, check-in hiện trường, nghiệm thu của khách.
  final String? crmCustomerId;
  final String? connectConversationId;
  final String? connectMessageId;
  final String? slaResponseDueAt;
  final String? slaResolveDueAt;
  final String? checkedInAt;
  final String? checkInNote;
  final MaintAcceptance? acceptance;

  const MaintOccurrence({
    required this.id,
    required this.kind,
    required this.title,
    required this.assetCode,
    required this.dueAt,
    required this.priority,
    required this.status,
    required this.createdAt,
    this.code,
    this.scheduleId,
    this.scheduleTitle,
    this.description,
    this.assetName,
    this.procedureInstanceId,
    this.procedureInstanceCode,
    this.failureReason,
    this.assigneeId,
    this.assigneeName,
    this.completionNote,
    this.completedByName,
    this.createdByName,
    this.completedAt,
    this.procedure,
    this.completionMode,
    this.crmCustomerId,
    this.connectConversationId,
    this.connectMessageId,
    this.slaResponseDueAt,
    this.slaResolveDueAt,
    this.checkedInAt,
    this.checkInNote,
    this.acceptance,
  });

  factory MaintOccurrence.fromJson(Map<String, dynamic> j) {
    final proc = j['procedure'];
    final connect = j['connect'] is Map ? Map<String, dynamic>.from(j['connect'] as Map) : const <String, dynamic>{};
    final acceptance = j['acceptance'];
    return MaintOccurrence(
      id: _str(j['id']) ?? '',
      kind: _str(j['kind']) ?? 'preventive',
      code: _str(j['code']),
      scheduleId: _str(j['scheduleId']),
      scheduleTitle: _str(j['scheduleTitle']),
      title: _str(j['title']) ?? '',
      description: _str(j['description']),
      assetCode: _str(j['assetCode']) ?? '',
      assetName: _str(j['assetName']),
      dueAt: _str(j['dueAt']) ?? '',
      priority: _str(j['priority']) ?? 'Normal',
      status: _str(j['status']) ?? 'planned',
      procedureInstanceId: _str(j['procedureInstanceId']),
      procedureInstanceCode: _str(j['procedureInstanceCode']),
      failureReason: _str(j['failureReason']),
      assigneeId: _str(j['assigneeId']),
      assigneeName: _str(j['assigneeName']),
      completionNote: _str(j['completionNote']),
      completedByName: _str(j['completedByName']),
      createdByName: _str(j['createdByName']),
      createdAt: _str(j['createdAt']) ?? '',
      completedAt: _str(j['completedAt']),
      procedure: proc is Map ? MaintProcedureSummary.fromJson(Map<String, dynamic>.from(proc)) : null,
      completionMode: _str(j['completionMode']),
      crmCustomerId: _str(j['crmCustomerId']),
      connectConversationId: _str(connect['conversationId']),
      connectMessageId: _str(connect['messageId']),
      slaResponseDueAt: _str(j['slaResponseDueAt']),
      slaResolveDueAt: _str(j['slaResolveDueAt']),
      checkedInAt: _str(j['checkedInAt']),
      checkInNote: _str(j['checkInNote']),
      acceptance: acceptance is Map ? MaintAcceptance.fromJson(Map<String, dynamic>.from(acceptance)) : null,
    );
  }

  bool get isIncident => kind == 'incident';

  /// Có phần "Khách hàng & SLA" ở chi tiết phiếu (web `IncidentCustomerPanel`): sự cố gắn chat khách / có SLA / check-in / nghiệm thu.
  bool get hasCustomerPanel =>
      isIncident && (connectConversationId != null || slaResolveDueAt != null || checkedInAt != null || acceptance != null || crmCustomerId != null);

  /// Người được giao (hoặc quản trị Bảo trì) check-in được khi phiếu chưa xong; máy chủ kiểm lại đúng người.
  bool canCheckIn({required String? userId, required bool canManage}) =>
      isIncident && status != 'completed' && (canManage || (userId != null && assigneeId != null && assigneeId!.toLowerCase() == userId.toLowerCase()));

  /// Thiết bị như web: "Tên (Mã)" hoặc chỉ mã.
  String get assetLabel => assetName != null ? '$assetName ($assetCode)' : assetCode;
}

/// Kết quả nghiệm thu của khách qua thẻ "Báo cáo xử lý" trong chat (web `MaintenanceIncidentAcceptance`).
class MaintAcceptance {
  /// `accepted` | `rejected`.
  final String decision;
  final String? note;
  final String? byName;
  final String at;

  const MaintAcceptance({required this.decision, required this.at, this.note, this.byName});

  bool get accepted => decision == 'accepted';

  factory MaintAcceptance.fromJson(Map<String, dynamic> j) =>
      MaintAcceptance(decision: _str(j['decision']) ?? 'accepted', note: _str(j['note']), byName: _str(j['byName']), at: _str(j['at']) ?? '');
}

/// Mức ưu tiên theo web `MAINTENANCE_PRIORITIES`, gấp nhất trước; `Emergency` (Khẩn cấp) chỉ dành cho sự cố.
const List<String> maintPriorities = ['Emergency', 'High', 'Normal', 'Low'];

/// Hạng gấp (nhỏ là gấp hơn; giá trị lạ xếp như Thường), web `MAINTENANCE_PRIORITY_RANK`.
int maintPriorityUrgency(String p) => switch (p) { 'Emergency' => 0, 'High' => 1, 'Low' => 3, _ => 2 };

/// "SLA còn 3h12" / "Quá hạn SLA 25 phút" (như thẻ phiếu trong chat, web `slaText`); xong hoặc không có hạn → null.
String? maintSlaText(String? dueAt, {DateTime? now, bool done = false}) {
  if (dueAt == null || dueAt.isEmpty || done) return null;
  final due = DateTime.tryParse(dueAt);
  if (due == null) return null;
  final diff = ((due.millisecondsSinceEpoch - (now ?? DateTime.now()).millisecondsSinceEpoch) / 60000).round();
  final m = diff.abs();
  final span = m < 60
      ? '$m phút'
      : m >= 1440
          ? '${m ~/ 1440} ngày${(m % 1440) ~/ 60 > 0 ? ' ${(m % 1440) ~/ 60}h' : ''}'
          : '${m ~/ 60}h${(m % 60).toString().padLeft(2, '0')}';
  return diff >= 0 ? 'SLA còn $span' : 'Quá hạn SLA $span';
}

/// Một dòng lịch sử thao tác của phiếu (web `OccurrenceEvent`).
class MaintOccurrenceEvent {
  final String id;
  final String at;
  final String type;
  final String? actorName;
  final String summary;

  const MaintOccurrenceEvent({required this.id, required this.at, required this.type, required this.summary, this.actorName});

  factory MaintOccurrenceEvent.fromJson(Map<String, dynamic> j) => MaintOccurrenceEvent(
        id: _str(j['id']) ?? '',
        at: _str(j['at']) ?? '',
        type: _str(j['type']) ?? '',
        actorName: _str(j['actorName']),
        summary: _str(j['summary']) ?? '',
      );
}

/// Tệp đính kèm của phiếu (web `OccurrenceAttachment`).
class MaintAttachment {
  final String id;
  final String fileName;
  final String contentType;
  final int? sizeBytes;
  final String? note;
  final String uploadedBy;
  final String createdAt;

  const MaintAttachment({
    required this.id,
    required this.fileName,
    required this.contentType,
    required this.uploadedBy,
    required this.createdAt,
    this.sizeBytes,
    this.note,
  });

  factory MaintAttachment.fromJson(Map<String, dynamic> j) => MaintAttachment(
        id: _str(j['id']) ?? '',
        fileName: _str(j['fileName']) ?? '',
        contentType: _str(j['contentType']) ?? 'application/octet-stream',
        sizeBytes: _int(j['sizeBytes']),
        note: _str(j['note']),
        uploadedBy: _str(j['uploadedBy']) ?? '',
        createdAt: _str(j['createdAt']) ?? '',
      );
}

/// Quyền trên phiếu, đọc từ `permissions` của `GET /workspace`.
class MaintPermissions {
  final bool canManageOccurrences;
  final bool canOverrideOccurrences;
  final bool canDeleteAttachments;

  /// Quản lý lịch và ma trận (web `canManageSchedules`), xoá lịch / gỡ thiết bị (web `canDeleteSchedules`).
  final bool canManageSchedules;
  final bool canDeleteSchedules;

  const MaintPermissions({
    this.canManageOccurrences = false,
    this.canOverrideOccurrences = false,
    this.canDeleteAttachments = false,
    this.canManageSchedules = false,
    this.canDeleteSchedules = false,
  });

  static const none = MaintPermissions();

  /// Từ thân `GET /workspace`; thiếu khối quyền thì không có quyền gì.
  factory MaintPermissions.fromWorkspace(Map<String, dynamic>? workspace) {
    final p = workspace?['permissions'];
    if (p is! Map) return none;
    return MaintPermissions(
      canManageOccurrences: p['canManageOccurrences'] == true,
      canOverrideOccurrences: p['canOverrideOccurrences'] == true,
      canDeleteAttachments: p['canDeleteAttachments'] == true,
      canManageSchedules: p['canManageSchedules'] == true,
      canDeleteSchedules: p['canDeleteSchedules'] == true,
    );
  }
}

// ---------------------------------------------------------------- Luật của web `occurrence-rules.ts`

/// Lý do phiếu chưa hoàn thành được bằng cách ghi nội dung thực hiện (web `completionBlockReason`).
enum MaintCompletionBlock { none, rejected, cancelled, reversed, running }

class MaintRules {
  MaintRules._();

  static bool isOpen(MaintOccurrence o) => o.status != 'completed';

  /// Đóng phiếu được với mọi phiếu chưa hoàn thành (web `canCompleteOccurrence`).
  static bool canComplete(MaintOccurrence o) => isOpen(o);

  /// Hồ sơ Quy trình bị từ chối hoặc huỷ và phiếu chưa đóng (web `isProcedureRejected`).
  static bool isProcedureRejected(MaintOccurrence o) {
    final s = o.procedure?.status;
    return isOpen(o) && (s == 'rejected' || s == 'cancelled');
  }

  static bool canResubmit(MaintOccurrence o) => isProcedureRejected(o);

  /// Máy chủ chỉ cho gửi lại phiếu đã báo lỗi và chưa có hồ sơ bên Quy trình (web `canRetryDispatch`).
  static bool canRetryDispatch(MaintOccurrence o) =>
      o.status == 'failed' && o.procedureInstanceId == null && o.procedureInstanceCode == null;

  /// Giao người được khi có quyền xử lý và phiếu chưa đóng (web `canAssignOccurrence`).
  static bool canAssign(MaintOccurrence o, bool canManage) => canManage && isOpen(o);

  static MaintCompletionBlock completionBlock(MaintOccurrence o) {
    final p = o.procedure;
    if (p == null || !isOpen(o) || p.status == 'completed') return MaintCompletionBlock.none;
    switch (p.status) {
      case 'rejected':
        return MaintCompletionBlock.rejected;
      case 'cancelled':
        return MaintCompletionBlock.cancelled;
      case 'reversed':
        return MaintCompletionBlock.reversed;
      default:
        return MaintCompletionBlock.running;
    }
  }

  static bool canCompleteNow(MaintOccurrence o) => canComplete(o) && completionBlock(o) == MaintCompletionBlock.none;

  /// Quản trị đóng tay được phiếu đang bị hồ sơ Quy trình chặn (web `canOverrideComplete`).
  static bool canOverrideComplete(MaintOccurrence o, bool isAdmin) =>
      isAdmin && canComplete(o) && completionBlock(o) != MaintCompletionBlock.none;

  /// Câu nói lý do bị chặn (web `completionBlockReason`); `null` khi không bị chặn.
  static MaintText? completionBlockText(MaintOccurrence o) {
    final p = o.procedure;
    final code = (p?.instanceCode.isNotEmpty ?? false) ? p!.instanceCode : (o.procedureInstanceCode ?? '');
    switch (completionBlock(o)) {
      case MaintCompletionBlock.none:
        return null;
      case MaintCompletionBlock.rejected:
        return _t('maintenance.occ.block_rejected', {'code': code});
      case MaintCompletionBlock.cancelled:
        return _t('maintenance.occ.block_cancelled', {'code': code});
      case MaintCompletionBlock.reversed:
        return _t('maintenance.occ.block_reversed', {'code': code});
      case MaintCompletionBlock.running:
        final where = <String>[
          if (p?.currentStepName != null) 'step',
          if ((p?.checklistTotal ?? 0) > 0) 'checklist',
        ];
        final key = where.isEmpty
            ? 'maintenance.occ.block_running'
            : where.length == 2
                ? 'maintenance.occ.block_running_step_checklist'
                : where.first == 'step'
                    ? 'maintenance.occ.block_running_step'
                    : 'maintenance.occ.block_running_checklist';
        return _t(key, {
          'code': code,
          'step': p?.currentStepName ?? '',
          'done': p?.checklistDone ?? 0,
          'total': p?.checklistTotal ?? 0,
        });
    }
  }

  static DateTime? _parse(String raw) => raw.isEmpty ? null : DateTime.tryParse(raw)?.toLocal();

  static DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

  /// Số ngày từ hôm nay tới hạn (âm là quá hạn); `null` khi hạn không đọc được (web `daysUntilDue`).
  static int? daysUntilDue(MaintOccurrence o, DateTime now) {
    final due = _parse(o.dueAt);
    if (due == null) return null;
    return (_day(due).difference(_day(now)).inHours / 24).round();
  }

  /// Hạn bằng lời cho phiếu đang mở (web `describeDue`); `null` khi phiếu đã đóng hoặc không có hạn.
  static ({MaintText text, bool late})? describeDue(MaintOccurrence o, DateTime now) {
    if (!isOpen(o)) return null;
    final days = daysUntilDue(o, now);
    if (days == null) return null;
    if (days < 0) return (text: _t('maintenance.occ.due_overdue', {'n': -days}), late: true);
    if (days == 0) return (text: _t('maintenance.occ.due_today'), late: false);
    if (days == 1) return (text: _t('maintenance.occ.due_tomorrow'), late: false);
    return (text: _t('maintenance.occ.due_remaining', {'n': days}), late: false);
  }

  /// Phiếu đã đóng: "Đúng hạn" hoặc "Trễ n ngày" (web `describeCompletion`); `null` khi chưa đóng hoặc thiếu ngày.
  static ({MaintText text, bool late})? describeCompletion(MaintOccurrence o) {
    if (o.status != 'completed' || o.completedAt == null) return null;
    final done = _parse(o.completedAt!);
    final due = _parse(o.dueAt);
    if (done == null || due == null) return null;
    final days = (_day(done).difference(_day(due)).inHours / 24).round();
    return days > 0
        ? (text: _t('maintenance.occ.done_late', {'n': days}), late: true)
        : (text: _t('maintenance.occ.done_on_time'), late: false);
  }

  /// Một câu nói phiếu đang ở đâu và nên làm gì tiếp (web `describeNextStep`).
  static MaintText describeNextStep(MaintOccurrence o) {
    final p = o.procedure;
    if (p != null && isOpen(o)) {
      if (p.status == 'rejected') return _t('maintenance.occ.next_proc_rejected', {'code': p.instanceCode});
      if (p.status == 'cancelled') return _t('maintenance.occ.next_proc_cancelled', {'code': p.instanceCode});
      if (p.status == 'completed') return _t('maintenance.occ.next_proc_completed', {'code': p.instanceCode});
      if (p.currentStepName != null) {
        return _t(
          p.currentAssigneeLabel != null ? 'maintenance.occ.next_proc_running_step_assignee' : 'maintenance.occ.next_proc_running_step',
          {'code': p.instanceCode, 'step': p.currentStepName, 'assignee': p.currentAssigneeLabel ?? ''},
        );
      }
      return _t('maintenance.occ.next_proc_running', {'code': p.instanceCode});
    }
    switch (o.status) {
      case 'planned':
      case 'dispatch_pending':
      case 'generated':
      case 'in_progress':
      case 'blocked':
        return _t('maintenance.occ.next_${o.status}');
      case 'failed':
        return _t(canRetryDispatch(o) ? 'maintenance.occ.next_failed_retry' : 'maintenance.occ.next_failed');
      case 'completed':
        return _t(o.completionMode == 'procedure' ? 'maintenance.occ.next_completed_procedure' : 'maintenance.occ.next_completed');
      default:
        return _t('maintenance.occ.raw', {'text': ''});
    }
  }

  /// Các mốc dựng từ dữ liệu phiếu khi chưa có nhật ký (web `describeTimeline`), cũ trước.
  static List<({String? at, MaintText text})> describeTimeline(MaintOccurrence o) {
    final out = <({String? at, MaintText text})>[];
    out.add((
      at: o.createdAt.isEmpty ? null : o.createdAt,
      text: o.isIncident
          ? (o.createdByName != null
              ? _t('maintenance.occ.tl_incident_by', {'name': o.createdByName})
              : _t('maintenance.occ.tl_incident'))
          : _t('maintenance.occ.tl_generated'),
    ));
    if (o.assigneeName != null) out.add((at: null, text: _t('maintenance.occ.tl_assigned', {'name': o.assigneeName})));
    if (o.procedureInstanceCode != null) {
      out.add((at: null, text: _t('maintenance.occ.tl_procedure_created')));
    } else if (o.status == 'failed') {
      out.add((at: null, text: _t('maintenance.occ.tl_procedure_failed')));
    } else if (o.status == 'dispatch_pending') {
      out.add((at: null, text: _t('maintenance.occ.tl_procedure_pending')));
    }
    if (o.completedAt != null) {
      out.add((
        at: o.completedAt,
        text: o.completedByName != null
            ? _t('maintenance.occ.tl_completed_by', {'name': o.completedByName})
            : _t('maintenance.occ.tl_completed'),
      ));
    }
    return out;
  }

  /// Chip tiến độ quy trình (web `describeProcedureChips`): tone `blue|red|green|slate|amber`; chữ của chip là các
  /// phần nối bằng ` · `.
  static List<({String tone, List<MaintText> parts})> procedureChips(MaintOccurrence o) {
    final p = o.procedure;
    if (p == null) return const [];
    final chips = <({String tone, List<MaintText> parts})>[];
    if (p.status == 'rejected' || p.status == 'cancelled') {
      chips.add((
        tone: 'red',
        parts: [_t(p.status == 'rejected' ? 'maintenance.occ.chip_rejected' : 'maintenance.occ.chip_cancelled')],
      ));
    } else if (p.status == 'completed') {
      chips.add((
        tone: 'green',
        parts: [
          (p.stepsTotal ?? 0) > 0
              ? _t('maintenance.occ.chip_steps_done', {'total': p.stepsTotal})
              : _t('maintenance.occ.chip_completed'),
        ],
      ));
    } else if (p.status == 'reversed') {
      chips.add((tone: 'amber', parts: [_t('maintenance.occ.chip_reversed')]));
    } else {
      final total = p.stepsTotal ?? 0;
      chips.add((
        tone: 'blue',
        parts: [
          total > 0
              ? _t('maintenance.occ.chip_step_pos', {'pos': ((p.stepsDone ?? 0) + 1).clamp(1, total), 'total': total})
              : _t('maintenance.occ.chip_running'),
          if (p.currentStepName != null) _t('maintenance.occ.raw', {'text': p.currentStepName}),
          if (p.currentAssigneeLabel != null) _t('maintenance.occ.chip_waiting', {'name': p.currentAssigneeLabel}),
        ],
      ));
    }
    if ((p.checklistTotal ?? 0) > 0 && p.status != 'completed') {
      final done = p.checklistDone ?? 0;
      chips.add((
        tone: done >= p.checklistTotal! ? 'green' : 'slate',
        parts: [_t('maintenance.occ.chip_checklist', {'done': done, 'total': p.checklistTotal})],
      ));
    }
    if (p.attempt > 1) chips.add((tone: 'amber', parts: [_t('maintenance.occ.chip_attempt', {'n': p.attempt})]));
    return chips;
  }

  /// Lý do hồ sơ bị từ chối/huỷ (web `rejectionReasonOf`); rỗng khi không có.
  static String rejectionReason(MaintOccurrence o) =>
      isProcedureRejected(o) ? (o.procedure?.rejectionReason?.trim() ?? '') : '';
}

// ---------------------------------------------------------------- Lời báo lỗi gửi Quy trình (web `maintenance-messages.ts`)

final _procedureReason = RegExp(r'^Procedure API trả về (\d{3})(?:\s*:\s*([\s\S]*?))?\.?\s*$');
final _networkFailure = RegExp(
    r'fetch failed|failed to fetch|networkerror|load failed|econnrefused|econnreset|enotfound|etimedout|socket hang up|timed? ?out|aborted|network request failed',
    caseSensitive: false);
final _technical = RegExp(
    r'^(?:[A-Za-z]*Error\b|HTTP \d{3}|Unexpected token|Request failed|status code \d{3})|\b(?:HTTP|status code) \d{3}\b|<!doctype|<html',
    caseSensitive: false);
final _retryPrefix = RegExp(r'^Đang thử lại\s*\(\s*(\d+)\s*\/\s*(\d+)\s*\)\s*:?\s*([\s\S]*)$');
final _vietnameseLetter = RegExp(r'[À-ỹ]');

/// Lý do phiếu không tạo được bên Quy trình, viết cho người dùng (web `describeDispatchFailure`). Rỗng khi không có lý do.
List<MaintText> describeDispatchFailure(String? reason) {
  final text = reason?.trim() ?? '';
  if (text.isEmpty) return const [];
  final retry = _retryPrefix.firstMatch(text);
  if (retry != null) {
    return [
      _t('maintenance.occ.dispatch_retrying', {'n': retry.group(1), 'total': retry.group(2)}),
      ...describeDispatchFailure(retry.group(3)),
    ];
  }
  final match = _procedureReason.firstMatch(text);
  if (match != null) {
    final status = int.parse(match.group(1)!);
    final detail = (match.group(2) ?? '').trim().replaceAll(RegExp(r'\.$'), '');
    if (RegExp('chưa được công bố', caseSensitive: false).hasMatch(detail)) {
      return [_t('maintenance.occ.dispatch_unpublished')];
    }
    if (status == 401 || status == 403) return [_t('maintenance.occ.dispatch_forbidden')];
    if (status == 404) return [_t('maintenance.occ.dispatch_not_found')];
    if (status == 408 || status == 429 || status >= 500) return [_t('maintenance.occ.dispatch_busy')];
    if (_vietnameseLetter.hasMatch(detail) && !_technical.hasMatch(detail) && detail.length <= 160) {
      return [_t('maintenance.occ.dispatch_refused_detail', {'detail': detail})];
    }
    return [_t('maintenance.occ.dispatch_refused')];
  }
  if (_networkFailure.hasMatch(text)) return [_t('maintenance.occ.dispatch_network')];
  if (_technical.hasMatch(text)) return [_t('maintenance.occ.dispatch_technical')];
  return [_t('maintenance.occ.raw', {'text': text})];
}

// ---------------------------------------------------------------- Tệp đính kèm (web `checkAttachment`)

/// Đuôi tệp → kiểu nội dung máy chủ nhận (web `MAINTENANCE_ATTACHMENT_TYPES`).
const Map<String, String> maintenanceAttachmentTypes = {
  'jpg': 'image/jpeg',
  'jpeg': 'image/jpeg',
  'png': 'image/png',
  'webp': 'image/webp',
  'pdf': 'application/pdf',
  'doc': 'application/msword',
  'docx': 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  'xls': 'application/vnd.ms-excel',
  'xlsx': 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
  'csv': 'text/csv',
  'txt': 'text/plain',
  'mp4': 'video/mp4',
  'mov': 'video/quicktime',
};

const int maintenanceAttachmentMaxBytes = 25 * 1024 * 1024;

String _extensionOf(String fileName) => fileName.contains('.') ? fileName.split('.').last.toLowerCase() : '';

/// Kiểu nội dung theo đuôi tệp; đuôi lạ là `application/octet-stream`.
String maintenanceAttachmentContentType(String fileName) =>
    maintenanceAttachmentTypes[_extensionOf(fileName)] ?? 'application/octet-stream';

/// Lý do không đính kèm được tệp (khoá dịch kèm tên tệp), hoặc `null` khi hợp lệ.
MaintText? checkMaintenanceAttachment(String fileName, int sizeBytes) {
  if (!maintenanceAttachmentTypes.containsKey(_extensionOf(fileName))) {
    return _t('maintenance.occ.attach_bad_type', {'name': fileName});
  }
  if (sizeBytes > maintenanceAttachmentMaxBytes) return _t('maintenance.occ.attach_too_large', {'name': fileName});
  return null;
}

/// "12.3 KB" / "1.5 MB" như web `formatFileSize`.
String formatMaintenanceFileSize(int bytes) =>
    bytes < 1024 * 1024 ? '${(bytes / 1024).toStringAsFixed(1)} KB' : '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';

/// Ngày giờ theo giờ máy, `dd/MM/yyyy HH:mm` (hoặc chỉ ngày với [withTime] = false). Không đọc được thì trả nguyên.
String formatMaintenanceDate(String? raw, {bool withTime = true}) {
  final value = raw?.trim() ?? '';
  if (value.isEmpty) return '—';
  final d = DateTime.tryParse(value)?.toLocal();
  if (d == null) return value;
  String two(int n) => n.toString().padLeft(2, '0');
  final date = '${two(d.day)}/${two(d.month)}/${d.year}';
  return withTime ? '$date ${two(d.hour)}:${two(d.minute)}' : date;
}
