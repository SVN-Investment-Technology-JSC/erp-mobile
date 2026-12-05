import '../common/crm_json.dart';

/// Việc cần xử lý trong CRM (contracts `tasks.ts`, `GET /my-tasks`) và phần logic thuần của web `tasks.model.ts`.

/// Loại việc (contracts `CRM_TASK_KINDS`).
const List<String> kCrmTaskKinds = [
  'QUOTE_APPROVAL',
  'BUSINESS_PLAN_APPROVAL',
  'QUOTE_REJECTED',
  'QUOTE_READY_TO_SEND',
  'BUSINESS_PLAN_REJECTED',
  'QUOTE_PENDING',
  'BUSINESS_PLAN_PENDING',
];

/// Đích duyệt (contracts `CrmTaskApprovalTarget`).
class CrmTaskApprovalTarget {
  /// `QUOTE` | `BUSINESS_PLAN`.
  final String subject;

  /// `DIRECT` | `PROCEDURE`.
  final String mode;
  final String? procedureInstanceId;
  final String? procedureInstanceCode;
  const CrmTaskApprovalTarget({
    required this.subject,
    required this.mode,
    this.procedureInstanceId,
    this.procedureInstanceCode,
  });

  static CrmTaskApprovalTarget? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final json = CrmJson.map(raw);
    return CrmTaskApprovalTarget(
      subject: CrmJson.str(json['subject'], 'QUOTE'),
      mode: CrmJson.str(json['mode'], 'DIRECT'),
      procedureInstanceId: CrmJson.strOrNull(json['procedureInstanceId']),
      procedureInstanceCode: CrmJson.strOrNull(json['procedureInstanceCode']),
    );
  }

  /// Web `procedureHrefOf` có giá trị: duyệt qua Quy trình và hồ sơ đã tạo.
  String? get procedureId =>
      (mode == 'PROCEDURE' && procedureInstanceId != null && procedureInstanceId!.isNotEmpty)
          ? procedureInstanceId
          : null;
}

class CrmTask {
  final String kind;
  final String? subjectType;
  final String? subjectId;
  final String? subjectCode;
  final String? subjectTitle;
  final double? amount;
  final int? revision;
  final String? orderId;
  final String? orderCode;
  final String? opportunityId;
  final String? adjustmentDirection;
  final String? receiptId;
  final String quoteId;
  final String quoteCode;
  final String? quoteName;
  final int versionNo;
  final String? customerId;
  final String? customerName;
  final String ownerUserId;
  final String? ownerName;
  final String? actorUserId;
  final String? actorName;
  final String? at;
  final double totalAmount;
  final double? marginPercent;
  final List<String> reasons;
  final CrmTaskApprovalTarget? approval;
  final String? waitingOn;

  const CrmTask({
    required this.kind,
    this.subjectType,
    this.subjectId,
    this.subjectCode,
    this.subjectTitle,
    this.amount,
    this.revision,
    this.orderId,
    this.orderCode,
    this.opportunityId,
    this.adjustmentDirection,
    this.receiptId,
    required this.quoteId,
    required this.quoteCode,
    this.quoteName,
    required this.versionNo,
    this.customerId,
    this.customerName,
    required this.ownerUserId,
    this.ownerName,
    this.actorUserId,
    this.actorName,
    this.at,
    required this.totalAmount,
    this.marginPercent,
    this.reasons = const [],
    this.approval,
    this.waitingOn,
  });

  factory CrmTask.fromJson(Map<String, dynamic> json) => CrmTask(
        kind: CrmJson.str(json['kind']),
        subjectType: CrmJson.strOrNull(json['subjectType']),
        subjectId: CrmJson.strOrNull(json['subjectId']),
        subjectCode: CrmJson.strOrNull(json['subjectCode']),
        subjectTitle: CrmJson.strOrNull(json['subjectTitle']),
        amount: CrmJson.numOrNull(json['amount']),
        revision: CrmJson.intOrNull(json['revision']),
        orderId: CrmJson.strOrNull(json['orderId']),
        orderCode: CrmJson.strOrNull(json['orderCode']),
        opportunityId: CrmJson.strOrNull(json['opportunityId']),
        adjustmentDirection: CrmJson.strOrNull(json['adjustmentDirection']),
        receiptId: CrmJson.strOrNull(json['receiptId']),
        quoteId: CrmJson.str(json['quoteId']),
        quoteCode: CrmJson.str(json['quoteCode']),
        quoteName: CrmJson.strOrNull(json['quoteName']),
        versionNo: CrmJson.integer(json['versionNo'], 1),
        customerId: CrmJson.strOrNull(json['customerId']),
        customerName: CrmJson.strOrNull(json['customerName']),
        ownerUserId: CrmJson.str(json['ownerUserId']),
        ownerName: CrmJson.strOrNull(json['ownerName']),
        actorUserId: CrmJson.strOrNull(json['actorUserId']),
        actorName: CrmJson.strOrNull(json['actorName']),
        at: CrmJson.strOrNull(json['at']),
        totalAmount: CrmJson.number(json['totalAmount']),
        marginPercent: CrmJson.numOrNull(json['marginPercent']),
        reasons: CrmJson.strings(json['reasons']),
        approval: CrmTaskApprovalTarget.fromJson(json['approval']),
        waitingOn: CrmJson.strOrNull(json['waitingOn']),
      );

  /// Web `crmTaskSubject`: QUOTE | BUSINESS_PLAN | ORDER_CREDIT | ADJUSTMENT | TENDER_PLAN | RECEIPT.
  String get subject {
    if (subjectType != null && subjectType!.isNotEmpty) return subjectType!;
    if (kind.startsWith('BUSINESS_PLAN_')) return 'BUSINESS_PLAN';
    if (kind.startsWith('ORDER_CREDIT_')) return 'ORDER_CREDIT';
    if (kind.startsWith('ADJUSTMENT_')) return 'ADJUSTMENT';
    if (kind.startsWith('TENDER_PLAN_')) return 'TENDER_PLAN';
    if (kind.startsWith('RECEIPT_')) return 'RECEIPT';
    return 'QUOTE';
  }

  String get effectiveSubjectId => (subjectId != null && subjectId!.isNotEmpty) ? subjectId! : quoteId;

  String get rowKey => '$kind:$effectiveSubjectId:$versionNo';

  /// Web `isBusinessPlanTask`.
  bool get isBusinessPlan => subject == 'BUSINESS_PLAN';

  /// Web `isQuoteTask`: chỉ báo giá & phương án kinh doanh (dùng lọc khối trên trang Báo giá).
  bool get isQuoteTask => subject == 'QUOTE' || subject == 'BUSINESS_PLAN';

  /// Web `isWaitingTask`: chỉ theo dõi, luôn mở hồ sơ trong CRM.
  bool get isWaiting => kind.endsWith('_PENDING');

  /// Hồ sơ Quy trình cần mở (web `taskTarget` kind `procedure`); null → mở hồ sơ CRM.
  String? get procedureTarget => isWaiting ? null : approval?.procedureId;

  /// Có thể duyệt/từ chối trực tiếp ngay trên trang Việc cần xử lý (web `decideTask`).
  bool get canDecideInline => !isWaiting && subject != 'RECEIPT' && procedureTarget == null;

  String get displayCode {
    if (subjectCode != null && subjectCode!.isNotEmpty) return subjectCode!;
    if (orderCode != null && orderCode!.isNotEmpty) return orderCode!;
    return quoteCode;
  }

  double get displayAmount => amount ?? totalAmount;

  /// Web `taskQuoteLabel` / nhãn hồ sơ hiển thị.
  String get quoteLabel {
    if (isQuoteTask) {
      return '$quoteCode${(quoteName != null && quoteName!.isNotEmpty) ? ' - $quoteName' : ''} (v$versionNo)';
    }
    final code = displayCode;
    final title = subjectTitle ?? quoteName ?? '';
    if (code.isNotEmpty && title.isNotEmpty) return '$code - $title';
    return code.isNotEmpty ? code : title;
  }
}

class CrmTaskList {
  final List<CrmTask> awaitingMe;
  final List<CrmTask> mine;
  final List<CrmTask> waiting;
  const CrmTaskList({required this.awaitingMe, required this.mine, required this.waiting});

  factory CrmTaskList.fromJson(Map<String, dynamic> json) => CrmTaskList(
        awaitingMe: CrmJson.list(json['awaitingMe'], CrmTask.fromJson),
        mine: CrmJson.list(json['mine'], CrmTask.fromJson),
        waiting: CrmJson.list(json['waiting'], CrmTask.fromJson),
      );
}

/// Việc được chỉ tới từ liên kết `#tasks/<id>` (web `focusedTask`): khớp `subjectId` (điều chỉnh công nợ, đơn vượt hạn
/// mức, phương án thầu) hoặc `quoteId`; tìm lần lượt Chờ tôi duyệt (0), Việc của tôi (1), Đang chờ người khác duyệt (2).
({int group, String rowKey})? crmFocusedTask(CrmTaskList list, String raw) {
  var id = raw.trim();
  try {
    id = Uri.decodeComponent(id);
  } catch (_) {
    // Giữ nguyên đoạn hash không giải mã được.
  }
  if (id.isEmpty) return null;
  final groups = [list.awaitingMe, list.mine, list.waiting];
  for (var g = 0; g < groups.length; g++) {
    for (final task in groups[g]) {
      if (task.subjectId == id || (task.quoteId.isNotEmpty && task.quoteId == id)) {
        return (group: g, rowKey: task.rowKey);
      }
    }
  }
  return null;
}

/// Web `hasMargin`.
bool crmTasksHaveMargin(List<CrmTask> tasks) => tasks.any((t) => t.marginPercent != null);
