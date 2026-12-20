import 'dart:math';
import '../../../../core/i18n/app_i18n.dart';
import 'procedure_linked_models.dart';
import 'procedure_material_models.dart';
export 'procedure_linked_models.dart';
export 'procedure_material_models.dart';

String generateProcedureUuidV4() {
  final random = Random.secure();
  final values = List<int>.generate(16, (i) => random.nextInt(256));
  values[6] = (values[6] & 0x0f) | 0x40; // Version 4
  values[8] = (values[8] & 0x3f) | 0x80; // Variant RFC4122
  final hex = values.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
}

enum ProcedureSlaState { none, ok, warning, breached }

class ProcedureRuntimeAuthorization {
  final List<String> myRoles;
  final String? currentRoleStage;
  final List<String> availableActions;
  final bool canComment;
  final bool canDelete;
  final bool canSupplement;
  final bool isOverride;
  final List<String> returnTargetStepIds;
  final List<String> editableAttributeKeys;
  final bool canWithdraw;
  final String? withdrawStepName;
  final String? withdrawStepId;
  final String? currentStepPart;
  final bool isDelegated;
  final bool isEscalated;
  final bool canManageSubtasks;
  final bool canRelinkWorkspace;
  final List<String> mySubtaskIds;

  ProcedureRuntimeAuthorization({
    this.myRoles = const [],
    this.currentRoleStage,
    this.availableActions = const [],
    this.canComment = false,
    this.canDelete = false,
    this.canSupplement = false,
    this.isOverride = false,
    this.returnTargetStepIds = const [],
    this.editableAttributeKeys = const [],
    this.canWithdraw = false,
    this.withdrawStepName,
    this.withdrawStepId,
    this.currentStepPart,
    this.isDelegated = false,
    this.isEscalated = false,
    this.canManageSubtasks = false,
    this.canRelinkWorkspace = false,
    this.mySubtaskIds = const [],
  });

  factory ProcedureRuntimeAuthorization.fromJson(Map<String, dynamic> json) {
    return ProcedureRuntimeAuthorization(
      myRoles: (json['myRoles'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? [],
      currentRoleStage: json['currentRoleStage']?.toString(),
      availableActions: (json['availableActions'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? [],
      canComment: json['canComment'] == true,
      canDelete: json['canDelete'] == true,
      canSupplement: json['canSupplement'] == true,
      isOverride: json['isOverride'] == true,
      returnTargetStepIds: (json['returnTargetStepIds'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? [],
      editableAttributeKeys: (json['editableAttributeKeys'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? [],
      canWithdraw: json['canWithdraw'] == true,
      withdrawStepName: json['withdrawStepName']?.toString(),
      withdrawStepId: json['withdrawStepId']?.toString(),
      currentStepPart: json['currentStepPart']?.toString(),
      isDelegated: json['isDelegated'] == true,
      isEscalated: json['isEscalated'] == true,
      canManageSubtasks: json['canManageSubtasks'] == true,
      canRelinkWorkspace: json['canRelinkWorkspace'] == true,
      mySubtaskIds: (json['mySubtaskIds'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? [],
    );
  }

  bool get canApprove => availableActions.contains('approve');
  bool get canComplete => availableActions.contains('complete');
  bool get canReject => availableActions.contains('reject');
  bool get canReturn => availableActions.contains('return');
  bool get canCancel => availableActions.contains('cancel');
  bool get isActionable => availableActions.any((a) => a != 'comment');
}

class ProcedureInstanceStep {
  final String id;
  final String definitionStepId;
  final String key;
  final int order;
  final String name;
  final String status; // 'pending' | 'active' | 'ready' | 'completed' | 'returned' | 'rejected' | 'cancelled' | 'skipped'
  final String? currentRoleStage;
  final List<ProcedureRaciAssignment> assignments;
  final int? slaHours;
  final String? slaDueAt;
  final String? completedAt;
  final ProcedureStepIntegration? integration;
  final ProcedureStepFinanceVoucher? financeVoucher;
  final List<ProcedureAttributeDefinition> attributes;
  /// Vật tư bước cần; thiếu hàng thì bước bị chặn hoàn tất.
  final List<ProcedureStepMaterial> materials;
  /// Kết quả kiểm tồn gần nhất của bước (null khi chưa kiểm).
  final ProcedureStepMaterialCheck? materialCheck;
  /// Mã phiếu giữ hàng trong kho cho bước.
  final List<String> materialReservations;
  /// Cách chạy các đầu việc WBS của bước: `parallel` (mặc định) hay `sequential`.
  final String subtaskExecutionMode;

  ProcedureInstanceStep({
    required this.id,
    required this.definitionStepId,
    required this.key,
    required this.order,
    required this.name,
    required this.status,
    this.currentRoleStage,
    this.assignments = const [],
    this.slaHours,
    this.slaDueAt,
    this.completedAt,
    this.integration,
    this.financeVoucher,
    this.attributes = const [],
    this.materials = const [],
    this.materialCheck,
    this.materialReservations = const [],
    this.subtaskExecutionMode = 'parallel',
  });

  factory ProcedureInstanceStep.fromJson(Map<String, dynamic> json) {
    final rawAssignments = json['assignments'] as List<dynamic>? ?? [];
    final rawAttrs = json['attributes'] as List<dynamic>? ?? [];
    return ProcedureInstanceStep(
      id: json['id']?.toString() ?? '',
      definitionStepId: json['definitionStepId']?.toString() ?? '',
      key: json['key']?.toString() ?? '',
      order: (json['order'] as num?)?.toInt() ?? 0,
      name: json['name']?.toString() ?? '',
      status: json['status']?.toString() ?? 'pending',
      currentRoleStage: json['currentRoleStage']?.toString(),
      assignments: rawAssignments.map((e) => ProcedureRaciAssignment.fromJson(e)).toList(),
      slaHours: (json['slaHours'] as num?)?.toInt(),
      slaDueAt: json['slaDueAt']?.toString(),
      completedAt: json['completedAt']?.toString(),
      integration: json['integration'] is Map<String, dynamic>
          ? ProcedureStepIntegration.fromJson(json['integration'] as Map<String, dynamic>)
          : null,
      financeVoucher: json['financeVoucher'] is Map<String, dynamic>
          ? ProcedureStepFinanceVoucher.fromJson(json['financeVoucher'] as Map<String, dynamic>)
          : null,
      attributes: rawAttrs
          .whereType<Map>()
          .map((e) => ProcedureAttributeDefinition.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
      materials: ProcedureStepMaterial.listFrom(json['materials']),
      materialCheck: ProcedureStepMaterialCheck.fromJson(json['materialCheck']),
      materialReservations: (json['materialReservations'] as List?)?.map((e) => e.toString()).toList() ?? const [],
      subtaskExecutionMode: json['subtaskExecutionMode']?.toString() == 'sequential' ? 'sequential' : 'parallel',
    );
  }

  bool get isCurrent => status == 'active' || status == 'ready';
  bool get isCompleted => status == 'completed';
  /// Bước ở nhánh không đi (quy trình rẽ nhánh theo điều kiện): không ai phải làm, không tính vào tiến độ.
  bool get isSkipped => status == 'skipped';
  bool get isFinanceStep =>
      (integration != null && integration!.isFinance) ||
      financeVoucher != null ||
      name.toLowerCase().contains('phiếu chi') ||
      name.toLowerCase().contains('phiếu thu');
}

class ProcedureStepIntegration {
  final String module;
  final String action;
  final String voucherKind;
  final String? returnToStepId;
  final Map<String, String> mapping;
  /// "Tách phiếu theo dự án": hồ sơ chia số tiền cho nhiều dự án, mỗi dự án một phiếu (web `splitByProject`).
  final bool splitByProject;
  /// Số dự án tối đa trong một hồ sơ; null = không giới hạn.
  final int? maxProjects;

  ProcedureStepIntegration({
    required this.module,
    required this.action,
    required this.voucherKind,
    this.returnToStepId,
    this.mapping = const {},
    this.splitByProject = false,
    this.maxProjects,
  });

  factory ProcedureStepIntegration.fromJson(Map<String, dynamic> json) {
    final rawMapping = json['mapping'] as Map<dynamic, dynamic>? ?? {};
    final map = <String, String>{};
    rawMapping.forEach((k, v) => map[k.toString()] = v.toString());
    return ProcedureStepIntegration(
      module: json['module']?.toString() ?? '',
      action: json['action']?.toString() ?? '',
      voucherKind: json['voucherKind']?.toString() ?? 'PAYMENT',
      returnToStepId: json['returnToStepId']?.toString(),
      mapping: map,
      splitByProject: json['splitByProject'] == true,
      maxProjects: (json['maxProjects'] is num && (json['maxProjects'] as num) > 0) ? (json['maxProjects'] as num).toInt() : null,
    );
  }

  bool get isFinance => module.toLowerCase() == 'finance';
}

/// Một phiếu của bước Tài chính tách theo dự án (web `ProcedureStepFinanceVoucherItem`).
class ProcedureStepFinanceVoucherItem {
  final String allocationKey;
  final String projectId;
  final String projectCode;
  final String? projectName;
  final double? requestedAmount;
  /// 'requested' | 'linked' | 'posted' | 'cancelled'
  final String state;
  final String? voucherId;
  final String? code;
  final double? amount;
  final String? postedByName;
  final String? cancelledReason;

  const ProcedureStepFinanceVoucherItem({
    required this.allocationKey,
    required this.projectId,
    required this.projectCode,
    this.projectName,
    this.requestedAmount,
    required this.state,
    this.voucherId,
    this.code,
    this.amount,
    this.postedByName,
    this.cancelledReason,
  });

  factory ProcedureStepFinanceVoucherItem.fromJson(Map<String, dynamic> json) => ProcedureStepFinanceVoucherItem(
        allocationKey: json['allocationKey']?.toString() ?? '',
        projectId: json['projectId']?.toString() ?? '',
        projectCode: json['projectCode']?.toString() ?? '',
        projectName: json['projectName']?.toString(),
        requestedAmount: json['requestedAmount'] is num ? (json['requestedAmount'] as num).toDouble() : null,
        state: json['state']?.toString() ?? 'requested',
        voucherId: json['voucherId']?.toString(),
        code: json['code']?.toString(),
        amount: json['amount'] is num ? (json['amount'] as num).toDouble() : null,
        postedByName: json['postedByName']?.toString(),
        cancelledReason: json['cancelledReason']?.toString(),
      );

  bool get isLive => state != 'cancelled';
}

/// Một dòng phân bổ theo dự án của hồ sơ nhiều dự án (web `ProcedureProjectAllocation`).
class ProcedureProjectAllocation {
  final String key;
  final String projectId;
  final String projectCode;
  final String? projectName;
  /// Null khi server che số tiền (người xem thiếu quyền).
  final double? amount;
  final String? content;
  final String? counterpartyName;
  final String? counterpartyAccountNo;
  final String? counterpartyBank;

  const ProcedureProjectAllocation({
    required this.key,
    required this.projectId,
    required this.projectCode,
    this.projectName,
    this.amount,
    this.content,
    this.counterpartyName,
    this.counterpartyAccountNo,
    this.counterpartyBank,
  });

  factory ProcedureProjectAllocation.fromJson(Map<String, dynamic> json) => ProcedureProjectAllocation(
        key: json['key']?.toString() ?? '',
        projectId: json['projectId']?.toString() ?? '',
        projectCode: json['projectCode']?.toString() ?? '',
        projectName: json['projectName']?.toString(),
        amount: json['amount'] is num ? (json['amount'] as num).toDouble() : null,
        content: json['content']?.toString(),
        counterpartyName: json['counterpartyName']?.toString(),
        counterpartyAccountNo: json['counterpartyAccountNo']?.toString(),
        counterpartyBank: json['counterpartyBank']?.toString(),
      );

  bool get hasOverrides =>
      [content, counterpartyName, counterpartyAccountNo, counterpartyBank].any((value) => value != null && value.trim().isNotEmpty);
}

class ProcedureStepFinanceVoucher {
  final int activation;
  final String state; // 'requested' | 'linked' | 'posted' | 'returned'
  final String? requestedAt;
  final String? voucherId;
  final String? code;
  final double? amount;
  final String? postedAt;
  final String? postedBy;
  final String? postedByName;
  final String? returnedReason;
  final String? updatedAt;
  /// Bước tách phiếu theo dự án: mỗi dự án một phiếu; rỗng ở bước một phiếu.
  final List<ProcedureStepFinanceVoucherItem> vouchers;

  ProcedureStepFinanceVoucher({
    required this.activation,
    required this.state,
    this.requestedAt,
    this.voucherId,
    this.code,
    this.amount,
    this.postedAt,
    this.postedBy,
    this.postedByName,
    this.returnedReason,
    this.updatedAt,
    this.vouchers = const [],
  });

  factory ProcedureStepFinanceVoucher.fromJson(Map<String, dynamic> json) {
    final rawItems = json['vouchers'] is List ? json['vouchers'] as List : const [];
    return ProcedureStepFinanceVoucher(
      vouchers: [
        for (final item in rawItems)
          if (item is Map) ProcedureStepFinanceVoucherItem.fromJson(Map<String, dynamic>.from(item)),
      ],
      activation: (json['activation'] as num?)?.toInt() ?? 1,
      state: json['state']?.toString() ?? 'requested',
      requestedAt: json['requestedAt']?.toString(),
      voucherId: json['voucherId']?.toString(),
      code: json['code']?.toString(),
      amount: (json['amount'] is num) ? (json['amount'] as num).toDouble() : null,
      postedAt: json['postedAt']?.toString(),
      postedBy: json['postedBy']?.toString(),
      postedByName: json['postedByName']?.toString(),
      returnedReason: json['returnedReason']?.toString(),
      updatedAt: json['updatedAt']?.toString(),
    );
  }
}

class ProcedureActivity {
  final String id;
  final String action;
  final String actorId;
  final String actorName;
  final String summary;
  final String? comment;
  final String createdAt;
  final String? editedAt;
  final bool canEdit;
  final bool canDelete;
  final String? stepInstanceId;

  ProcedureActivity({
    required this.id,
    required this.action,
    required this.actorId,
    required this.actorName,
    required this.summary,
    this.comment,
    required this.createdAt,
    this.editedAt,
    this.canEdit = false,
    this.canDelete = false,
    this.stepInstanceId,
  });

  factory ProcedureActivity.fromJson(Map<String, dynamic> json) {
    return ProcedureActivity(
      id: json['id']?.toString() ?? '',
      action: json['action']?.toString() ?? '',
      actorId: json['actorId']?.toString() ?? '',
      actorName: json['actorName']?.toString() ?? '',
      summary: json['summary']?.toString() ?? '',
      comment: json['comment']?.toString(),
      createdAt: json['createdAt']?.toString() ?? '',
      editedAt: json['editedAt']?.toString(),
      canEdit: json['canEdit'] == true,
      canDelete: json['canDelete'] == true,
      stepInstanceId: json['stepInstanceId']?.toString(),
    );
  }
}

class ProcedureAttachment {
  final String id;
  final String instanceId;
  final String fileName;
  final String contentType;
  final int? sizeBytes;
  final String uploadedBy;
  final String createdAt;
  final String? downloadUrl;
  final String? origin; // 'step' | 'supplement' | 'system'
  final bool canDelete;
  /// Tài liệu bằng chứng của một đầu việc WBS (null với tệp của hồ sơ).
  final String? subtaskId;

  ProcedureAttachment({
    required this.id,
    required this.instanceId,
    required this.fileName,
    required this.contentType,
    this.sizeBytes,
    required this.uploadedBy,
    required this.createdAt,
    this.downloadUrl,
    this.origin,
    this.canDelete = false,
    this.subtaskId,
  });

  factory ProcedureAttachment.fromJson(Map<String, dynamic> json) {
    return ProcedureAttachment(
      id: json['id']?.toString() ?? '',
      instanceId: json['instanceId']?.toString() ?? '',
      fileName: json['fileName']?.toString() ?? '',
      contentType: json['contentType']?.toString() ?? '',
      sizeBytes: (json['sizeBytes'] as num?)?.toInt(),
      uploadedBy: json['uploadedBy']?.toString() ?? '',
      createdAt: json['createdAt']?.toString() ?? '',
      downloadUrl: json['downloadUrl']?.toString(),
      origin: json['origin']?.toString(),
      canDelete: json['canDelete'] == true,
      subtaskId: (json['subtaskId']?.toString().isNotEmpty ?? false) ? json['subtaskId'].toString() : null,
    );
  }
}

/// Tiến độ do máy chủ tính trên ĐƯỜNG ĐI thực tế (web `instance.progress`): bước ở nhánh không đi không nằm trong tổng.
class ProcedureProgress {
  final int completed;
  final int total;
  /// Phía trước còn điểm rẽ nhánh chưa quyết nên tổng chỉ là ước lượng (hiện `2/~5`).
  final bool isEstimate;

  const ProcedureProgress({required this.completed, required this.total, this.isEstimate = false});

  static ProcedureProgress? fromJson(Object? json) {
    if (json is! Map) return null;
    final completed = json['completed'];
    final total = json['total'];
    if (completed is! num || total is! num) return null;
    return ProcedureProgress(completed: completed.toInt(), total: total.toInt(), isEstimate: json['isEstimate'] == true);
  }

  String get label => '$completed/${isEstimate ? '~' : ''}$total';
}

class ProcedureInstance {
  final String id;
  final String code;
  final String title;
  final String definitionId;
  final String definitionCode;
  final String definitionName;
  final int definitionVersion;
  final String status; // 'running' | 'completed' | 'rejected' | 'cancelled' | 'reversed'
  final String? currentStepId;
  final String initiatedBy;
  final String? creatorName;
  final String startedAt;
  final String? completedAt;
  final List<ProcedureInstanceStep> steps;
  final List<ProcedureActivity> activity;
  final ProcedureRuntimeAuthorization? authorization;
  final Map<String, ProcedureAttributeValueRecord> attributeValues;
  final ProcedureFlowSnapshot? flow;
  final ProcedureWorkspaceLinkInfo? workspaceLink;
  final String? workspaceProjectId;
  final String? workspaceProjectName;
  final List<ProcedureSubtaskItem> subtasks;
  final List<ProcedureGatewayDecision> decisions;
  final String category;
  final String stage;
  final String priority;
  final String? assigneeName;
  final String? slaStatus;
  final int subtasksCount;
  final int completedSubtasksCount;
  final String? source;
  /// Hồ sơ mẹ đã mở ra hồ sơ này (web `sourceId`), để hiện "Hồ sơ liên quan".
  final String? sourceId;
  /// Thiết bị vai E đã chọn cho hồ sơ (`POST /instances/:id/asset`).
  final String? assetCode;
  /// Đơn vật tư đã mở từ hồ sơ này (nhánh rẽ mượn/xuất, mua sắm).
  final List<ProcedureMaterialOrder> materialOrders;
  /// Hồ sơ cha đã mở hồ sơ này qua "Quy trình nối tiếp" (`sourceType = linked_procedure`).
  final ProcedureLinkedRef? linkedFrom;
  /// Các hồ sơ nối tiếp hồ sơ này đã mở.
  final List<ProcedureLinkedRef> linkedChildren;
  /// Hồ sơ nhiều dự án: bảng phân bổ theo dự án; rỗng ở hồ sơ một dự án.
  final List<ProcedureProjectAllocation> projectAllocations;
  /// Tiến độ máy chủ tính trên đường đi thực tế; null ở hồ sơ cũ chưa có (rơi về đếm theo [steps]).
  final ProcedureProgress? progress;

  ProcedureInstance({
    required this.id,
    required this.code,
    required this.title,
    this.definitionId = '',
    this.definitionCode = '',
    this.definitionName = '',
    this.definitionVersion = 1,
    required this.status,
    this.currentStepId,
    this.initiatedBy = '',
    this.creatorName,
    required this.startedAt,
    this.completedAt,
    this.steps = const [],
    this.activity = const [],
    this.authorization,
    this.attributeValues = const {},
    this.flow,
    this.workspaceLink,
    this.workspaceProjectId,
    this.workspaceProjectName,
    this.subtasks = const [],
    this.decisions = const [],
    String? category,
    this.stage = 'IN_PROGRESS',
    this.priority = 'MEDIUM',
    this.assigneeName,
    this.slaStatus = 'ON_TIME',
    this.subtasksCount = 0,
    this.completedSubtasksCount = 0,
    this.source,
    this.sourceId,
    this.assetCode,
    this.materialOrders = const [],
    this.linkedFrom,
    this.linkedChildren = const [],
    this.projectAllocations = const [],
    this.progress,
  }) : category = category ?? 'models.procedure.default_category'.tr();

  factory ProcedureInstance.fromJson(Map<String, dynamic> json) {
    final rawSteps = json['steps'] as List<dynamic>? ?? [];
    final List<ProcedureInstanceStep> stepsList = [];
    for (final s in rawSteps) {
      if (s is Map) {
        stepsList.add(ProcedureInstanceStep.fromJson(Map<String, dynamic>.from(s)));
      }
    }
    stepsList.sort((a, b) => a.order.compareTo(b.order));

    final rawActivity = json['activity'] as List<dynamic>? ?? [];
    final List<ProcedureActivity> activityList = [];
    for (final a in rawActivity) {
      if (a is Map) {
        activityList.add(ProcedureActivity.fromJson(Map<String, dynamic>.from(a)));
      }
    }
    activityList.sort((a, b) => b.createdAt.compareTo(a.createdAt));

    final authJson = json['authorization'] is Map ? Map<String, dynamic>.from(json['authorization'] as Map) : null;
    final authorization = authJson != null ? ProcedureRuntimeAuthorization.fromJson(authJson) : null;

    final rawVals = json['attributeValues'] as Map<dynamic, dynamic>? ?? {};
    final Map<String, ProcedureAttributeValueRecord> attrVals = {};
    rawVals.forEach((k, v) {
      if (v is Map) {
        attrVals[k.toString()] = ProcedureAttributeValueRecord.fromJson(Map<String, dynamic>.from(v));
      }
    });

    final flowJson = json['flow'] is Map ? Map<String, dynamic>.from(json['flow'] as Map) : null;
    final flow = flowJson != null ? ProcedureFlowSnapshot.fromJson(flowJson) : null;

    final rawStatus = (json['status'] ?? json['stage'])?.toString().toLowerCase() ?? 'running';
    String normStatus = 'running';
    if (rawStatus.contains('complete')) {
      normStatus = 'completed';
    } else if (rawStatus.contains('reject')) {
      normStatus = 'rejected';
    } else if (rawStatus.contains('cancel')) {
      normStatus = 'cancelled';
    } else if (rawStatus.contains('reverse')) {
      normStatus = 'reversed';
    }

    final createdAt = json['startedAt']?.toString() ?? json['createdAt']?.toString() ?? '';

    // Calculate SLA status
    String calculatedSla = 'ON_TIME';
    if (normStatus == 'completed') {
      calculatedSla = 'ON_TIME';
    } else {
      ProcedureInstanceStep? activeStep;
      if (json['currentStepId'] != null) {
        for (final s in stepsList) {
          if (s.id == json['currentStepId']) {
            activeStep = s;
            break;
          }
        }
      }
      activeStep ??= stepsList.where((s) => s.isCurrent).firstOrNull ?? (stepsList.isNotEmpty ? stepsList.first : null);
      if (activeStep?.slaDueAt != null && activeStep!.slaDueAt!.isNotEmpty) {
        try {
          final due = DateTime.parse(activeStep.slaDueAt!);
          final now = DateTime.now();
          if (now.isAfter(due)) {
            calculatedSla = 'BREACHED';
          } else if (due.difference(now).inHours <= 4) {
            calculatedSla = 'AT_RISK';
          }
        } catch (_) {}
      }
    }

    return ProcedureInstance(
      id: json['id']?.toString() ?? '',
      code: json['code']?.toString() ?? json['id']?.toString() ?? 'PRC-001',
      title: json['title']?.toString() ?? json['name']?.toString() ?? 'models.procedure.default_title'.tr(),
      definitionId: json['definitionId']?.toString() ?? '',
      definitionCode: json['definitionCode']?.toString() ?? '',
      definitionName: json['definitionName']?.toString() ?? json['category']?.toString() ?? 'models.notif.cat_procedure'.tr(),
      definitionVersion: (json['definitionVersion'] as num?)?.toInt() ?? 1,
      status: normStatus,
      currentStepId: json['currentStepId']?.toString(),
      initiatedBy: json['initiatedBy']?.toString() ?? '',
      creatorName: json['creatorName']?.toString() ??
          json['actorName']?.toString() ??
          (json['createdOnBehalfBy'] is Map ? json['createdOnBehalfBy']['name']?.toString() : null) ??
          (json['createdOnBehalfBy'] is String ? json['createdOnBehalfBy'].toString() : null),
      startedAt: createdAt,
      completedAt: json['completedAt']?.toString(),
      steps: stepsList,
      activity: activityList,
      authorization: authorization,
      attributeValues: attrVals,
      flow: flow,
      workspaceLink: json['workspaceLink'] is Map
          ? ProcedureWorkspaceLinkInfo.fromJson(Map<String, dynamic>.from(json['workspaceLink'] as Map))
          : null,
      workspaceProjectId: json['workspaceProject'] is Map
          ? (json['workspaceProject']['projectId'] ?? json['workspaceProject']['id'])?.toString()
          : null,
      workspaceProjectName: json['workspaceProject'] is Map
          ? (json['workspaceProject']['projectName'] ?? json['workspaceProject']['name'])?.toString()
          : null,
      subtasks: (json['subtasks'] as List<dynamic>? ?? [])
          .whereType<Map>()
          .map((e) => ProcedureSubtaskItem.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
      decisions: (json['decisions'] as List<dynamic>? ?? [])
          .whereType<Map>()
          .map((e) => ProcedureGatewayDecision.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
      category: json['category']?.toString() ?? json['definitionName']?.toString() ?? 'models.procedure.default_category'.tr(),
      stage: normStatus == 'completed' ? 'COMPLETED' : 'IN_PROGRESS',
      priority: json['priority']?.toString().toUpperCase() ?? 'MEDIUM',
      assigneeName: json['assigneeName']?.toString() ?? json['actorName']?.toString() ?? authorization?.currentRoleStage,
      slaStatus: json['slaStatus']?.toString().toUpperCase() ?? calculatedSla,
      subtasksCount: (json['subtasksCount'] as num?)?.toInt() ?? (json['subtasks'] is List ? (json['subtasks'] as List).length : 0),
      completedSubtasksCount: (json['completedSubtasksCount'] as num?)?.toInt() ?? 0,
      source: json['sourceType']?.toString() ?? json['source_type']?.toString() ?? json['source']?.toString() ?? json['origin']?.toString() ?? 'MANUAL',
      sourceId: (json['sourceId']?.toString().trim().isNotEmpty ?? false) ? json['sourceId'].toString().trim() : null,
      assetCode: (json['assetCode']?.toString().trim().isNotEmpty ?? false) ? json['assetCode'].toString().trim() : null,
      materialOrders: ProcedureMaterialOrder.listFrom(json['materialOrders']),
      linkedFrom: ProcedureLinkedRef.fromJson(json['linkedFrom']),
      linkedChildren: ProcedureLinkedRef.listFrom(json['linkedChildren']),
      projectAllocations: [
        if (json['projectAllocations'] is List)
          for (final item in json['projectAllocations'] as List)
            if (item is Map) ProcedureProjectAllocation.fromJson(Map<String, dynamic>.from(item)),
      ],
      progress: ProcedureProgress.fromJson(json['progress']),
    );
  }

  /// Các bước ĐI thực tế (bỏ bước ở nhánh không đi), theo thứ tự. Quy trình tuyến tính: bằng [steps].
  List<ProcedureInstanceStep> get pathSteps => [for (final step in steps) if (!step.isSkipped) step];

  /// Các bước ở nhánh không đi: gom một dòng ở cuối tiến trình để không ai nhầm là việc còn phải làm (như web).
  List<ProcedureInstanceStep> get skippedSteps => [for (final step in steps) if (step.isSkipped) step];

  /// Nhãn tiến độ `đã xong/tổng`: ưu tiên số máy chủ tính; hồ sơ cũ chưa có thì đếm trên đường đi (không tính nhánh không đi).
  String get progressLabel {
    final server = progress;
    if (server != null) return server.label;
    final path = pathSteps;
    return '${path.where((step) => step.isCompleted).length}/${path.length}';
  }

  String get createdAt => startedAt.isNotEmpty ? startedAt : (completedAt ?? '');

  bool get isOneOfficeHistory => source?.toLowerCase() == 'oneoffice_history';
  /// Mở bởi "Quy trình nối tiếp" khi một bước của hồ sơ cha xong.
  bool get isLinkedProcedure => source == 'linked_procedure';
  bool get isHistoryOpen => isOneOfficeHistory && status == 'running';

  bool get isRunning => status == 'running';
  bool get isCompleted => status == 'completed';
  bool get isRejected => status == 'rejected';
  bool get isCancelled => status == 'cancelled';
  bool get isReversed => status == 'reversed';

  /// Kiểm tra xem hồ sơ có đang tới lượt người dùng hiện tại xử lý hay không (đồng bộ 1:1 với Web `isMyActive`)
  bool isMyActive([String? currentUserId]) {
    if (status != 'running' || isOneOfficeHistory) return false;
    if (authorization != null && authorization!.availableActions.any((a) => a != 'comment')) return true;
    return authorization?.currentStepPart == 'act';
  }

  /// Kiểm tra xem người dùng hiện tại đã từng thao tác trên hồ sơ này hay chưa
  bool hasUserActed(String? currentUserId) {
    if (currentUserId == null || currentUserId.isEmpty) return false;
    const actedActions = {'complete', 'approve', 'reject', 'return', 'withdraw', 'start'};
    return activity.any((a) => a.actorId == currentUserId && actedActions.contains(a.action));
  }

  /// Kiểm tra xem người dùng đã hoàn thành phần việc của mình trên hồ sơ hay chưa (tab "Bạn đã xử lý" - `isMyDone`)
  bool isMyDone([String? currentUserId]) {
    if (isMyActive(currentUserId)) return false;
    final part = authorization?.currentStepPart;
    return part == 'done' || hasUserActed(currentUserId);
  }

  /// Đồng bộ với Web: chỉ actionable khi thực sự tới lượt người dùng hiện tại.
  bool get isActionable => isMyActive();

  /// Khoá gom nhóm theo Dự án (đồng bộ Web `NO_PROJECT_KEY`).
  String get projectGroupKey {
    final pid = workspaceLink?.projectId.isNotEmpty == true
        ? workspaceLink!.projectId
        : (workspaceProjectId?.isNotEmpty == true ? workspaceProjectId! : '');
    return pid.isNotEmpty ? pid : '__no_project__';
  }

  /// Tên hiển thị nhóm Dự án trên danh sách hồ sơ.
  String get projectGroupLabel {
    final name = workspaceLink?.projectName?.trim().isNotEmpty == true
        ? workspaceLink!.projectName!.trim()
        : (workspaceProjectName?.trim().isNotEmpty == true
            ? workspaceProjectName!.trim()
            : (workspaceLink?.projectCode.trim().isNotEmpty == true ? workspaceLink!.projectCode.trim() : ''));
    return name.isNotEmpty ? name : 'procedure.group.no_project'.tr();
  }

  /// Nhãn ngắn gọn người đang chờ xử lý ở bước hiện tại (đồng bộ Web `overviewWaitingLabel`).
  String? get waitingSummaryLabel {
    if (!isRunning) return null;
    final step = currentStep;
    if (step == null) return null;
    if (step.integration?.module == 'finance') return 'Tài chính';
    final stage = authorization?.currentRoleStage ?? step.currentRoleStage;
    if (stage == 'S') return submitterDisplayName;
    final names = <String>[];
    for (final a in step.assignments) {
      if (stage != null && a.role != stage) continue;
      final label = a.subjectLabel?.trim();
      if (label != null && label.isNotEmpty) names.add(label);
    }
    final unique = names.toSet().toList();
    if (unique.isEmpty) return stage != null ? 'vai $stage' : null;
    if (unique.length <= 2) return unique.join(', ');
    return '${unique.take(2).join(', ')} +${unique.length - 2}';
  }

  String get currentStepOnlyName {
    final step = currentStep;
    if (step == null) return 'models.status.processing'.tr();
    return 'models.procedure.step_label'.tr(args: {'order': step.order, 'name': step.name});
  }

  String get currentRole {
    return authorization?.currentRoleStage ??
        (currentStep?.assignments.isNotEmpty == true ? currentStep!.assignments.first.role : 'S');
  }

  String get submitterDisplayName {
    if (creatorName != null && creatorName!.isNotEmpty) return creatorName!;
    for (final act in activity) {
      if (act.action == 'start' && act.actorName.isNotEmpty) {
        return act.actorName;
      }
    }
    for (final act in activity) {
      if (act.actorName.isNotEmpty) return act.actorName;
    }
    return initiatedBy.isNotEmpty ? initiatedBy : 'Ngô Tấn Trình';
  }

  String get sourceLabel => (source?.toUpperCase() == 'SYSTEM' || source?.toLowerCase() == 'automated')
      ? 'models.procedure.system'.tr()
      : 'models.procedure.manual'.tr();

  ProcedureInstanceStep? get currentStep {
    if (steps.isEmpty) return null;
    if (currentStepId != null) {
      for (final s in steps) {
        if (s.id == currentStepId) return s;
      }
    }
    for (final s in steps) {
      if (s.isCurrent) return s;
    }
    return steps.first;
  }

  ProcedureSlaState get slaState {
    final step = currentStep;
    final dueStr = step?.slaDueAt;
    if (dueStr == null || dueStr.isEmpty) return ProcedureSlaState.none;
    try {
      final due = DateTime.parse(dueStr).toLocal();
      final stoppedAtStr = step?.completedAt ?? completedAt;
      final ref = stoppedAtStr != null && stoppedAtStr.isNotEmpty
          ? DateTime.parse(stoppedAtStr).toLocal()
          : DateTime.now();
      final remainingMs = due.millisecondsSinceEpoch - ref.millisecondsSinceEpoch;
      if (remainingMs <= 0) return ProcedureSlaState.breached;
      // 4 hours warning threshold (PROCEDURE_SLA_WARNING_MS = 4 * 60 * 60 * 1000)
      if (remainingMs <= 4 * 3600 * 1000) return ProcedureSlaState.warning;
      return ProcedureSlaState.ok;
    } catch (_) {
      return ProcedureSlaState.none;
    }
  }

  String? get slaCountdownText {
    final step = currentStep;
    final dueStr = step?.slaDueAt;
    if (dueStr == null || dueStr.isEmpty) return null;
    try {
      final due = DateTime.parse(dueStr).toLocal();
      final stoppedAtStr = step?.completedAt ?? completedAt;
      final ref = stoppedAtStr != null && stoppedAtStr.isNotEmpty
          ? DateTime.parse(stoppedAtStr).toLocal()
          : DateTime.now();
      final diffMs = due.millisecondsSinceEpoch - ref.millisecondsSinceEpoch;
      final totalMinutes = (diffMs.abs() / 60000).round();
      final hours = totalMinutes ~/ 60;
      final minutes = totalMinutes % 60;
      final durStr = hours == 0 ? '${minutes}p' : (minutes == 0 ? '${hours}h' : '${hours}h ${minutes}p');
      if (diffMs <= 0) {
        return 'models.procedure.overdue_by'.tr(args: {'duration': durStr});
      } else {
        return 'models.procedure.remaining'.tr(args: {'duration': durStr});
      }
    } catch (_) {
      return null;
    }
  }

  bool get isSlaBreached => slaState == ProcedureSlaState.breached;
  bool get isSlaWarning => slaState == ProcedureSlaState.warning;
  bool get isSlaOk => slaState == ProcedureSlaState.ok;
  bool get isSlaNone => slaState == ProcedureSlaState.none;

  String get currentStepLabel {
    final step = currentStep;
    if (step == null) return 'models.procedure.initializing'.tr();
    final role = authorization?.currentRoleStage ?? (step.assignments.isNotEmpty ? step.assignments.first.role : null);
    final roleText = role != null && role.isNotEmpty ? 'models.procedure.role_suffix'.tr(args: {'role': role}) : '';
    return 'models.procedure.step_label_role'.tr(args: {'order': step.order, 'name': step.name, 'role': roleText});
  }
}

class ProcedureWorkspaceStats {
  final int total;
  final int inProgress;
  final int pendingApproval;
  final int completed;
  final int slaBreached;

  ProcedureWorkspaceStats({
    required this.total,
    required this.inProgress,
    required this.pendingApproval,
    required this.completed,
    required this.slaBreached,
  });
}

class ProcedureRaciAssignment {
  final String role; // 'S', 'R', 'A', 'C', 'I', 'E'
  final String? subjectType;
  final String? subjectId;
  final String? subjectLabel;

  /// Vai E: mã thiết bị và danh sách đầu việc chụp lúc công bố (`eTaskConfig`).
  final String? eAssetCode;
  final List<Map<String, dynamic>> eTaskTemplate;

  ProcedureRaciAssignment({
    required this.role,
    this.subjectType,
    this.subjectId,
    this.subjectLabel,
    this.eAssetCode,
    this.eTaskTemplate = const [],
  });

  factory ProcedureRaciAssignment.fromJson(dynamic json) {
    if (json == null) return ProcedureRaciAssignment(role: 'S');
    if (json is String) return ProcedureRaciAssignment(role: json.trim().toUpperCase());
    if (json is Map) {
      final roleStr = json['role']?.toString().trim().toUpperCase() ?? 'S';
      final config = json['eTaskConfig'] is Map ? Map<String, dynamic>.from(json['eTaskConfig'] as Map) : const <String, dynamic>{};
      final template = config['taskTemplate'] is List
          ? (config['taskTemplate'] as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
          : const <Map<String, dynamic>>[];
      final asset = config['assetCode']?.toString();
      return ProcedureRaciAssignment(
        role: roleStr.isNotEmpty ? roleStr : 'S',
        subjectType: json['subjectType']?.toString(),
        subjectId: json['subjectId']?.toString(),
        subjectLabel: json['subjectLabel']?.toString(),
        eAssetCode: (asset == null || asset.isEmpty) ? null : asset,
        eTaskTemplate: template,
      );
    }
    return ProcedureRaciAssignment(role: 'S');
  }
}

class ProcedureStepDefinition {
  final String id;
  final String key;
  final int order;
  final String name;
  final String? description;
  final List<ProcedureRaciAssignment> assignments;
  final ProcedureStepIntegration? integration;

  ProcedureStepDefinition({
    required this.id,
    required this.key,
    required this.order,
    required this.name,
    this.description,
    this.assignments = const [],
    this.integration,
  });

  factory ProcedureStepDefinition.fromJson(Map<String, dynamic> json) {
    final rawAssignments = json['assignments'] as List<dynamic>? ?? [];
    return ProcedureStepDefinition(
      id: json['id']?.toString() ?? '',
      key: json['key']?.toString() ?? '',
      order: (json['order'] as num?)?.toInt() ?? 0,
      name: json['name']?.toString() ?? '',
      description: json['description']?.toString(),
      assignments: rawAssignments
          .map((e) => ProcedureRaciAssignment.fromJson(e))
          .toList(),
      integration: json['integration'] is Map
          ? ProcedureStepIntegration.fromJson(Map<String, dynamic>.from(json['integration'] as Map))
          : null,
    );
  }

  List<String> get roles {
    final set = <String>{};
    for (final a in assignments) {
      if (a.role.isNotEmpty) set.add(a.role);
    }
    return set.toList();
  }
}

class ProcedureDefinition {
  final String id;
  final String code;
  final String name;
  final String? description;
  final String? category;
  final String status; // 'published' | 'draft' | 'archived'
  final int versionNumber;
  final List<ProcedureStepDefinition> steps;

  ProcedureDefinition({
    required this.id,
    required this.code,
    required this.name,
    this.description,
    this.category,
    required this.status,
    this.versionNumber = 1,
    this.steps = const [],
  });

  factory ProcedureDefinition.fromJson(Map<String, dynamic> json) {
    final rawSteps = json['steps'] as List<dynamic>? ?? [];
    final List<ProcedureStepDefinition> stepsList = [];
    for (final s in rawSteps) {
      if (s is Map) {
        stepsList.add(ProcedureStepDefinition.fromJson(Map<String, dynamic>.from(s)));
      }
    }
    stepsList.sort((a, b) => a.order.compareTo(b.order));

    return ProcedureDefinition(
      id: json['id']?.toString() ?? '',
      code: json['code']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      description: json['description']?.toString(),
      category: json['category']?.toString(),
      status: json['status']?.toString() ?? 'draft',
      versionNumber: (json['versionNumber'] as num?)?.toInt() ?? 1,
      steps: stepsList,
    );
  }

  /// Mẫu bật "Tách phiếu theo dự án" ở bước Tài chính: form tạo đơn dùng bảng phân bổ thay cho một dự án.
  bool get splitsByProject => steps.any((step) => step.integration?.isFinance == true && step.integration!.splitByProject);

  /// Số dự án tối đa của mẫu (nhỏ nhất trong các bước tách phiếu); null = không giới hạn.
  int? get maxProjects {
    final limits = steps
        .map((step) => step.integration?.splitByProject == true ? step.integration!.maxProjects : null)
        .whereType<int>()
        .toList();
    if (limits.isEmpty) return null;
    return limits.reduce((a, b) => a < b ? a : b);
  }

  String get displayName {
    final count = steps.length;
    final statusText = status == 'published' ? 'models.procedure.published'.tr() : 'models.status.draft'.tr();
    return 'models.procedure.def_summary'.tr(args: {'name': name, 'count': count, 'status': statusText});
  }
}

class ProcedureWorkspaceData {
  final String tenantId;
  final Map<String, dynamic> actor;
  final Map<String, dynamic> permissions;
  final List<ProcedureInstance> instances;
  final List<ProcedureDefinition> definitions;

  ProcedureWorkspaceData({
    this.tenantId = '',
    this.actor = const {},
    this.permissions = const {},
    required this.instances,
    required this.definitions,
  });

  factory ProcedureWorkspaceData.fromJson(Map<String, dynamic> json) {
    final map = (json['data'] is Map) ? Map<String, dynamic>.from(json['data'] as Map) : json;
    final rawInstances = (map['instances'] ?? json['instances']) as List<dynamic>? ?? [];
    final rawDefs = (map['definitions'] ?? json['definitions']) as List<dynamic>? ?? [];

    final List<ProcedureInstance> instances = [];
    for (final raw in rawInstances) {
      try {
        if (raw is Map) {
          instances.add(ProcedureInstance.fromJson(Map<String, dynamic>.from(raw)));
        }
      } catch (_) {}
    }

    final List<ProcedureDefinition> definitions = [];
    for (final raw in rawDefs) {
      try {
        if (raw is Map) {
          final def = ProcedureDefinition.fromJson(Map<String, dynamic>.from(raw));
          if (def.steps.isNotEmpty) {
            definitions.add(def);
          }
        }
      } catch (_) {}
    }

    return ProcedureWorkspaceData(
      tenantId: (map['tenantId'] ?? json['tenantId'])?.toString() ?? '',
      actor: map['actor'] is Map ? Map<String, dynamic>.from(map['actor'] as Map) : (json['actor'] is Map ? Map<String, dynamic>.from(json['actor'] as Map) : {}),
      permissions: map['permissions'] is Map ? Map<String, dynamic>.from(map['permissions'] as Map) : (json['permissions'] is Map ? Map<String, dynamic>.from(json['permissions'] as Map) : {}),
      instances: instances,
      definitions: definitions,
    );
  }
}

/// Dự án Workspace liên quan khi tạo hồ sơ/đơn quy trình (khớp web `RelatedProject`).
class ProcedureRelatedProject {
  final String id;
  final String code;
  final String name;
  /// Trạng thái dự án (chỉ để hiển thị cạnh tên, không chặn chọn).
  final String? status;
  final bool canAssignOthers;
  final bool canManageMembers;

  const ProcedureRelatedProject({
    required this.id,
    required this.code,
    required this.name,
    this.status,
    this.canAssignOthers = false,
    this.canManageMembers = false,
  });

  String get displayName => '$code · $name';

  /// Nhãn trạng thái (web `projectStatusLabel`); trạng thái lạ hiện nguyên mã.
  String? get statusLabel {
    final value = status;
    if (value == null || value.isEmpty) return null;
    const labels = {
      'planning': 'Đang lập kế hoạch',
      'active': 'Đang thực hiện',
      'on_hold': 'Tạm dừng',
      'completed': 'Hoàn thành',
      'cancelled': 'Đã huỷ',
    };
    return labels[value] ?? value;
  }
}

/// Công việc trong dự án cho ô "Công việc cha" (khớp web `ProjectWorkItemOption`).
class ProcedureProjectWorkItemOption {
  final String id;
  final String code;
  final String title;
  final int depth;

  const ProcedureProjectWorkItemOption({
    required this.id,
    required this.code,
    required this.title,
    this.depth = 0,
  });

  String get indentedTitle => '${'— ' * (depth > 6 ? 6 : depth)}$code · $title';
}

/// Thành viên dự án cho ô "Người phụ trách" (khớp web `ProjectPerson`).
class ProcedureProjectPerson {
  final String userId;
  final String displayName;

  const ProcedureProjectPerson({
    required this.userId,
    required this.displayName,
  });
}

/// Người submit cho ô "Người submit" (khớp web `SubmitterOption`).
class ProcedureSubmitterOption {
  final String userId;
  final String name;
  final String? hint;

  const ProcedureSubmitterOption({
    required this.userId,
    required this.name,
    this.hint,
  });
}

class ProcedureAttributeOption {
  final String code;
  final String label;

  const ProcedureAttributeOption({required this.code, required this.label});

  factory ProcedureAttributeOption.fromJson(Map<String, dynamic> json) => ProcedureAttributeOption(
        code: json['code']?.toString() ?? '',
        label: json['label']?.toString() ?? '',
      );
}

class ProcedureAttributeDefinition {
  final String id;
  final String code;
  final String name;
  final String type; // 'text' | 'number' | 'money' | 'percent' | 'date' | 'select' | 'boolean' | 'user' | 'file'
  final bool required;
  final List<ProcedureAttributeOption> options;
  final List<String> entryStepKeys;

  const ProcedureAttributeDefinition({
    required this.id,
    required this.code,
    required this.name,
    required this.type,
    this.required = false,
    this.options = const [],
    this.entryStepKeys = const [],
  });

  factory ProcedureAttributeDefinition.fromJson(Map<String, dynamic> json) {
    final rawOptions = json['options'] as List<dynamic>? ?? [];
    final rawKeys = json['entryStepKeys'] as List<dynamic>? ?? [];
    return ProcedureAttributeDefinition(
      id: json['id']?.toString() ?? '',
      code: json['code']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      type: json['type']?.toString() ?? 'text',
      required: json['required'] == true,
      options: rawOptions
          .whereType<Map>()
          .map((e) => ProcedureAttributeOption.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
      entryStepKeys: rawKeys.map((e) => e.toString()).toList(),
    );
  }
}

class ProcedureAttributeValueRecord {
  final String type;
  final dynamic value;
  final String? label;
  final String enteredBy;
  final String enteredAt;

  const ProcedureAttributeValueRecord({
    required this.type,
    required this.value,
    this.label,
    this.enteredBy = '',
    this.enteredAt = '',
  });

  factory ProcedureAttributeValueRecord.fromJson(Map<String, dynamic> json) {
    final valMap = json['value'] is Map ? json['value'] as Map : json;
    return ProcedureAttributeValueRecord(
      type: valMap['type']?.toString() ?? 'text',
      value: valMap['value'],
      label: valMap['label']?.toString(),
      enteredBy: json['enteredBy']?.toString() ?? '',
      enteredAt: json['enteredAt']?.toString() ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
        'type': type,
        'value': value,
        if (label != null) 'label': label,
      };
}

class ProcedureFlowSnapshot {
  final List<ProcedureAttributeDefinition> attributes;

  const ProcedureFlowSnapshot({this.attributes = const []});

  factory ProcedureFlowSnapshot.fromJson(Map<String, dynamic> json) {
    final raw = json['attributes'] as List<dynamic>? ?? [];
    return ProcedureFlowSnapshot(
      attributes: raw
          .whereType<Map>()
          .map((e) => ProcedureAttributeDefinition.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
    );
  }
}

class ProcedureWorkspaceLinkInfo {
  final String status;
  final String projectId;
  final String projectCode;
  final String? projectName;
  final String? workItemId;
  final String? workItemCode;

  const ProcedureWorkspaceLinkInfo({
    this.status = 'linked',
    this.projectId = '',
    this.projectCode = '',
    this.projectName,
    this.workItemId,
    this.workItemCode,
  });

  factory ProcedureWorkspaceLinkInfo.fromJson(Map<String, dynamic> json) {
    return ProcedureWorkspaceLinkInfo(
      status: json['status']?.toString() ?? 'linked',
      projectId: json['projectId']?.toString() ?? '',
      projectCode: json['projectCode']?.toString() ?? '',
      projectName: json['projectName']?.toString(),
      workItemId: json['workItemId']?.toString(),
      workItemCode: json['workItemCode']?.toString(),
    );
  }
}

class ProcedureSubtaskItem {
  final String id;
  final String instanceId;
  final String? stepInstanceId;
  final String title;
  final int order;
  final String? assigneeId;
  final String? assigneeName;
  final double weight;
  final String status; // 'open' | 'in_progress' | 'completed' | 'cancelled'
  final String? dueAt;
  final String? completedAt;
  /// Vật tư khai cho đầu việc (`materials`).
  final List<ProcedureStepMaterial> materials;

  const ProcedureSubtaskItem({
    required this.id,
    this.instanceId = '',
    this.stepInstanceId,
    required this.title,
    this.order = 1,
    this.assigneeId,
    this.assigneeName,
    this.weight = 0,
    this.status = 'open',
    this.dueAt,
    this.completedAt,
    this.materials = const [],
  });

  factory ProcedureSubtaskItem.fromJson(Map<String, dynamic> json) {
    return ProcedureSubtaskItem(
      id: json['id']?.toString() ?? '',
      instanceId: json['instanceId']?.toString() ?? '',
      stepInstanceId: json['stepInstanceId']?.toString(),
      title: json['title']?.toString() ?? '',
      order: (json['order'] as num?)?.toInt() ?? 1,
      assigneeId: json['assigneeId']?.toString(),
      assigneeName: json['assigneeName']?.toString(),
      weight: (json['weight'] as num?)?.toDouble() ?? 0,
      status: json['status']?.toString() ?? 'open',
      dueAt: json['dueAt']?.toString(),
      completedAt: json['completedAt']?.toString(),
      materials: ProcedureStepMaterial.listFrom(json['materials']),
    );
  }

  bool get isCompleted => status == 'completed';
  bool get isCancelled => status == 'cancelled';
}

class ProcedureGatewayDecision {
  final String id;
  final String gatewayId;
  final String gatewayName;
  final String chosenBranchLabel;
  final String? reason;
  final String createdAt;
  final String? afterStepInstanceId;

  const ProcedureGatewayDecision({
    required this.id,
    this.gatewayId = '',
    this.gatewayName = '',
    this.chosenBranchLabel = '',
    this.reason,
    this.createdAt = '',
    this.afterStepInstanceId,
  });

  factory ProcedureGatewayDecision.fromJson(Map<String, dynamic> json) {
    return ProcedureGatewayDecision(
      id: json['id']?.toString() ?? '',
      gatewayId: json['gatewayId']?.toString() ?? '',
      gatewayName: (json['gatewayName'] ?? json['name'] ?? '').toString(),
      chosenBranchLabel: (json['chosenBranchLabel'] ?? json['branchLabel'] ?? json['chosenBranchName'] ?? '').toString(),
      reason: json['reason']?.toString() ?? json['summary']?.toString(),
      createdAt: (json['decidedAt'] ?? json['createdAt'] ?? '').toString(),
      afterStepInstanceId: (json['afterStepInstanceId'] ?? json['stepInstanceId'])?.toString(),
    );
  }
}

