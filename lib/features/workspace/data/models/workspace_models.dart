import '../../../../core/utils/user_resolver.dart';
import '../../../../core/i18n/app_i18n.dart';
import 'work_item_meta.dart';
export 'work_item_meta.dart';
// Workspace Models: Customers, Contracts, Projects, Roles, and Standalone Tasks (1:1 Web Parity)

class CustomerItem {
  final String id;
  final String code;
  final String name;
  final String? note;
  final int contractCount;
  final int projectCount;
  final DateTime createdAt;

  const CustomerItem({
    required this.id,
    required this.code,
    required this.name,
    this.note,
    this.contractCount = 0,
    this.projectCount = 0,
    required this.createdAt,
  });

  factory CustomerItem.fromJson(Map<String, dynamic> json) {
    return CustomerItem(
      id: json['id']?.toString() ?? '',
      code: json['code']?.toString() ?? '',
      name: json['name']?.toString() ?? 'models.workspace.customer_unnamed'.tr(),
      note: json['note']?.toString(),
      contractCount: parseInt(json['contractCount']),
      projectCount: parseInt(json['projectCount']),
      createdAt: json['createdAt'] != null
          ? DateTime.tryParse(json['createdAt'].toString()) ?? DateTime.now()
          : DateTime.now(),
    );
  }

  static int parseInt(dynamic val, [int fallback = 0]) {
    if (val == null) return fallback;
    if (val is int) return val;
    if (val is num) return val.toInt();
    if (val is String) return int.tryParse(val) ?? fallback;
    return fallback;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CustomerItem && runtimeType == other.runtimeType && id == other.id;

  @override
  int get hashCode => id.hashCode;
}

class ContractItem {
  final String id;
  final String customerId;
  final String code;
  final String name;
  final String status; // 'draft' | 'active' | 'completed' | 'cancelled'
  final double? value;
  final DateTime? signedDate;
  final String? note;
  final String? projectId;
  final String? projectName;
  final DateTime createdAt;

  const ContractItem({
    required this.id,
    required this.customerId,
    required this.code,
    required this.name,
    required this.status,
    this.value,
    this.signedDate,
    this.note,
    this.projectId,
    this.projectName,
    required this.createdAt,
  });

  factory ContractItem.fromJson(Map<String, dynamic> json, [Map<String, String>? projectMap]) {
    final pid = json['projectId']?.toString();
    return ContractItem(
      id: json['id']?.toString() ?? '',
      customerId: json['customerId']?.toString() ?? '',
      code: json['code']?.toString() ?? '',
      name: json['name']?.toString() ?? 'models.workspace.contract_unnamed'.tr(),
      status: json['status']?.toString() ?? 'draft',
      value: json['value'] != null ? double.tryParse(json['value'].toString()) : null,
      signedDate: json['signedDate'] != null ? DateTime.tryParse(json['signedDate'].toString()) : null,
      note: json['note']?.toString(),
      projectId: pid,
      projectName: pid != null && projectMap != null ? projectMap[pid] : json['projectName']?.toString(),
      createdAt: json['createdAt'] != null
          ? DateTime.tryParse(json['createdAt'].toString()) ?? DateTime.now()
          : DateTime.now(),
    );
  }

  String get statusLabel {
    switch (status) {
      case 'active':
        return 'models.workspace.in_progress'.tr();
      case 'completed':
        return 'models.workspace.completed'.tr();
      case 'cancelled':
        return 'models.workspace.cancelled'.tr();
      case 'draft':
      default:
        return 'models.status.draft'.tr();
    }
  }
}

class ProjectItem {
  final String id;
  final String code;
  final String name;
  final String? description;
  final String status; // 'draft' | 'active' | 'completed' | 'cancelled'
  final String? projectType;
  final String? customerId;
  final String? customerName;
  final double progressPercent;
  final int totalItems;
  final int closedItems;
  final int overdueItems;
  final String? myRole;
  final List<String> myPermissions;
  /// Cờ server tính: thẩm quyền chủ nhiệm / huỷ-xoá dự án (web `ProjectSummary.myCanOwn` / `myCanCancel`); null khi server cũ.
  final bool? myCanOwn;
  final bool? myCanCancel;
  final DateTime? startDate;
  final DateTime? endDate;
  final List<StandaloneTaskItem> tasks;
  /// Dự án đã lưu trữ: chỉ xem, mọi quyền ghi bị bỏ (web `projects-view.tsx`).
  final DateTime? archivedAt;
  /// `false` khi server bản cũ không trả `myPermissions`: dùng quyền mặc định của vai.
  final bool permissionsProvided;
  /// Server chỉ trả khối tài chính cho vai được xem tài chính.
  final Map<String, dynamic>? finance;
  final String? createdBy;
  /// Chủ nhiệm dự án và phòng ban phụ trách (web `ProjectSummary.ownerUserId` / `orgUnitId`), để lọc theo vai trò.
  final String? ownerUserId;
  final String? orgUnitId;
  /// Nhóm báo cáo của dự án (web `ProjectSummary.reportGroupId`); vắng là chưa phân nhóm.
  final String? reportGroupId;
  /// Nhãn, ngày tạo / cập nhật, giá trị hợp đồng (web `ProjectSummary`), cho điều kiện lọc của tab tự tạo.
  final List<String> tagIds;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final double? contractValue;

  const ProjectItem({
    required this.id,
    required this.code,
    required this.name,
    this.description,
    required this.status,
    this.projectType,
    this.customerId,
    this.customerName,
    this.progressPercent = 0.0,
    this.totalItems = 0,
    this.closedItems = 0,
    this.overdueItems = 0,
    this.myRole,
    this.myPermissions = const [],
    this.myCanOwn,
    this.myCanCancel,
    this.startDate,
    this.endDate,
    this.tasks = const [],
    this.archivedAt,
    this.permissionsProvided = false,
    this.finance,
    this.createdBy,
    this.ownerUserId,
    this.orgUnitId,
    this.reportGroupId,
    this.tagIds = const [],
    this.createdAt,
    this.updatedAt,
    this.contractValue,
  });

  bool get isArchived => archivedAt != null;

  factory ProjectItem.fromJson(Map<String, dynamic> json, [Map<String, String>? customerMap]) {
    final cid = json['customerId']?.toString();
    final pId = json['id']?.toString() ?? '';
    final pCode = json['code']?.toString() ?? '';
    final pName = json['name']?.toString() ?? 'models.workspace.project_unnamed'.tr();
    final rawTasks = json['tasks'] ?? json['items'] ?? json['children'];
    List<StandaloneTaskItem> taskList = [];
    if (rawTasks is List) {
      taskList = rawTasks.map((t) {
        final tMap = Map<String, dynamic>.from(t as Map);
        tMap['projectId'] ??= pId;
        tMap['projectCode'] ??= pCode;
        tMap['projectName'] ??= pName;
        return StandaloneTaskItem.fromJson(tMap);
      }).toList();
    }

    final rawPerms = json['myPermissions'];
    List<String> perms = [];
    if (rawPerms is List) {
      perms = rawPerms.map((e) => e.toString()).toList();
    }

    return ProjectItem(
      id: json['id']?.toString() ?? '',
      code: json['code']?.toString() ?? '',
      name: json['name']?.toString() ?? 'models.workspace.project_unnamed'.tr(),
      description: json['description']?.toString(),
      status: json['status']?.toString() ?? 'active',
      projectType: json['projectType']?.toString(),
      customerId: cid,
      customerName: cid != null && customerMap != null ? customerMap[cid] : json['customerName']?.toString(),
      progressPercent: json['progressPercent'] != null ? (double.tryParse(json['progressPercent'].toString()) ?? 0.0) : 0.0,
      totalItems: CustomerItem.parseInt(json['totalItems']),
      closedItems: CustomerItem.parseInt(json['closedItems']),
      overdueItems: CustomerItem.parseInt(json['overdueItems']),
      myRole: json['myRole']?.toString(),
      myPermissions: perms,
      myCanOwn: json['myCanOwn'] is bool ? json['myCanOwn'] as bool : null,
      myCanCancel: json['myCanCancel'] is bool ? json['myCanCancel'] as bool : null,
      startDate: json['startDate'] != null ? DateTime.tryParse(json['startDate'].toString()) : null,
      endDate: json['endDate'] != null ? DateTime.tryParse(json['endDate'].toString()) : null,
      tasks: taskList,
      archivedAt: json['archivedAt'] != null ? DateTime.tryParse(json['archivedAt'].toString()) : null,
      permissionsProvided: rawPerms is List,
      finance: json['finance'] is Map ? Map<String, dynamic>.from(json['finance'] as Map) : null,
      createdBy: json['createdBy']?.toString(),
      ownerUserId: json['ownerUserId']?.toString(),
      orgUnitId: json['orgUnitId']?.toString(),
      reportGroupId: (json['reportGroupId']?.toString() ?? '').isEmpty ? null : json['reportGroupId'].toString(),
      tagIds: json['tagIds'] is List ? (json['tagIds'] as List).map((e) => e.toString()).toList() : const [],
      createdAt: json['createdAt'] != null ? DateTime.tryParse(json['createdAt'].toString()) : null,
      updatedAt: json['updatedAt'] != null ? DateTime.tryParse(json['updatedAt'].toString()) : null,
      contractValue: json['contractValue'] is num
          ? (json['contractValue'] as num).toDouble()
          : double.tryParse(json['contractValue']?.toString() ?? ''),
    );
  }

  bool get canSubmit {
    if (myRole == null || myRole!.isEmpty) return false;
    const submitterRoles = {'owner', 'manager', 'member'};
    if (myPermissions.isEmpty) {
      return submitterRoles.contains(myRole);
    }
    return myPermissions.contains('project.update_all') ||
        myPermissions.contains('project.update_related');
  }

  String get statusLabel {
    switch (status) {
      case 'active':
      case 'deploying':
      case 'in_progress':
        return 'Đang triển khai';
      case 'planning':
        return 'Đang lập kế hoạch';
      case 'paused':
      case 'blocked':
      case 'on_hold':
        return 'Tạm dừng';
      case 'completed':
      case 'done':
        return 'models.workspace.completed'.tr();
      case 'cancelled':
        return 'models.workspace.cancelled'.tr();
      case 'draft':
      default:
        return 'models.workspace.initiated'.tr();
    }
  }

  String get typeLabel => projectType != null && projectType!.isNotEmpty ? projectType! : 'models.workspace.uncategorized'.tr();

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ProjectItem && runtimeType == other.runtimeType && id == other.id;

  @override
  int get hashCode => id.hashCode;
}

class ProjectMemberItem {
  final String userId;
  final String? fullName;
  final String? email;
  final String role; // 'manager' | 'technician' | 'viewer'

  const ProjectMemberItem({
    required this.userId,
    this.fullName,
    this.email,
    required this.role,
  });

  factory ProjectMemberItem.fromJson(Map<String, dynamic> json) {
    return ProjectMemberItem(
      userId: json['userId']?.toString() ?? json['id']?.toString() ?? '',
      fullName: json['fullName']?.toString() ?? json['name']?.toString() ?? 'models.workspace.member'.tr(),
      email: json['email']?.toString(),
      role: json['role']?.toString() ?? 'technician',
    );
  }

  String get roleLabel {
    switch (role.toLowerCase()) {
      case 'owner':
        return 'Chủ nhiệm';
      case 'manager':
      case 'pm':
        return 'Quản lý';
      case 'member':
      case 'technician':
        return 'Thành viên';
      case 'viewer':
      default:
        return 'Người xem';
    }
  }
}

class StandaloneTaskItem {
  final String id;
  final String code;
  final String title;
  final String? description;
  final String status; // 'todo' | 'in_progress' | 'review' | 'done' | 'cancelled' | 'blocked'
  final String priority; // 'urgent' | 'high' | 'normal' | 'low'
  final String assigneeUserId;
  final String? assigneeName;
  final String createdBy;
  final String? creatorName;
  final double progressPercent;
  final DateTime? plannedStart;
  final DateTime? dueDate;
  final DateTime? createdAt;
  final List<String> participantUserIds;
  final List<String> followerUserIds;
  final String myRole; // 'assigner' | 'assignee' | 'participant' | 'follower'
  final int childCount;
  final int openChildCount;
  final bool isReversed;

  /// `true` khi việc hiện ở Công việc của tôi nhờ quyền xem tất cả công việc của dự án (`work_item.view_all_items`), không giao cho mình.
  final bool notAssignedToMe;
  final String? reversalReason;
  final String? blockedReason;
  final String? projectId;
  final String? projectCode;
  final String? projectName;
  final double? estimatedHours;
  final double? actualHours;
  final String? parentId;
  final double? weight;
  final String? progressMethod;
  final List<String> tagIds;
  final String? reopenPolicy;
  final Map<String, dynamic>? completion;
  /// Trường contract còn lại (loại, độ sâu, khối lượng, huỷ hiệu lực...).
  final WorkItemMeta meta;

  bool get isProjectTask => projectId != null && projectId!.isNotEmpty;

  const StandaloneTaskItem({
    required this.id,
    required this.code,
    required this.title,
    this.description,
    required this.status,
    required this.priority,
    required this.assigneeUserId,
    this.assigneeName,
    this.createdBy = '',
    this.creatorName,
    this.progressPercent = 0.0,
    this.plannedStart,
    this.dueDate,
    this.createdAt,
    this.participantUserIds = const [],
    this.followerUserIds = const [],
    this.myRole = 'assignee',
    this.childCount = 0,
    this.openChildCount = 0,
    this.isReversed = false,
    this.notAssignedToMe = false,
    this.reversalReason,
    this.blockedReason,
    this.projectId,
    this.projectCode,
    this.projectName,
    this.estimatedHours,
    this.actualHours,
    this.parentId,
    this.weight,
    this.progressMethod,
    this.tagIds = const [],
    this.reopenPolicy,
    this.completion,
    this.meta = const WorkItemMeta(),
  });

  factory StandaloneTaskItem.fromJson(Map<String, dynamic> json) {
    final task = json['task'] is Map ? json['task'] as Map<String, dynamic> : (json['item'] is Map ? json['item'] as Map<String, dynamic> : json);
    final role = json['myRole']?.toString() ?? task['myRole']?.toString() ?? 'assignee';

    DateTime? parsedDue;
    for (final key in ['dueDate', 'plannedEnd', 'endDate', 'due_date', 'deadline']) {
      if (task[key] != null) {
        parsedDue = DateTime.tryParse(task[key].toString());
        if (parsedDue != null) break;
      }
    }

    DateTime? parsedStart;
    for (final key in ['plannedStart', 'startDate', 'start_date']) {
      if (task[key] != null) {
        parsedStart = DateTime.tryParse(task[key].toString());
        if (parsedStart != null) break;
      }
    }

    DateTime? parsedCreated;
    if (task['createdAt'] != null) {
      parsedCreated = DateTime.tryParse(task['createdAt'].toString());
    }

    final assigneeId = task['assigneeUserId']?.toString() ?? '';
    final creatorId = task['createdBy']?.toString() ?? '';

    final pUsers = (task['participantUserIds'] as List?)?.map((e) => e.toString()).toList() ?? [];
    final fUsers = (task['followerUserIds'] as List?)?.map((e) => e.toString()).toList() ?? [];

    String? resolvedAssignee = task['assigneeName']?.toString() ??
        task['assignee']?['name']?.toString() ??
        task['assignee']?['fullName']?.toString() ??
        task['assigneeUserName']?.toString();
    if (resolvedAssignee != null && (UserResolver.isUuid(resolvedAssignee) || resolvedAssignee == assigneeId)) {
      resolvedAssignee = null;
    }
    if (resolvedAssignee == null && assigneeId.isNotEmpty) {
      final name = UserResolver.resolveName(assigneeId);
      if (name != '—' && !UserResolver.isUuid(name)) {
        resolvedAssignee = name;
      }
    }

    String? resolvedCreator = task['creatorName']?.toString() ??
        task['creator']?['name']?.toString() ??
        task['creator']?['fullName']?.toString() ??
        task['creatorUserName']?.toString();
    if (resolvedCreator != null && (UserResolver.isUuid(resolvedCreator) || resolvedCreator == creatorId)) {
      resolvedCreator = null;
    }
    if (resolvedCreator == null && creatorId.isNotEmpty) {
      final name = UserResolver.resolveName(creatorId);
      if (name != '—' && !UserResolver.isUuid(name)) {
        resolvedCreator = name;
      }
    }

    return StandaloneTaskItem(
      id: task['id']?.toString() ?? '',
      code: task['code']?.toString() ?? '',
      title: task['title']?.toString() ?? 'models.workspace.task_unnamed'.tr(),
      description: task['description']?.toString(),
      status: task['status']?.toString() ?? 'todo',
      priority: task['priority']?.toString() ?? 'normal',
      assigneeUserId: assigneeId,
      assigneeName: resolvedAssignee,
      createdBy: creatorId,
      creatorName: resolvedCreator,
      progressPercent: task['progressPercent'] != null ? (double.tryParse(task['progressPercent'].toString()) ?? 0.0) : 0.0,
      plannedStart: parsedStart,
      dueDate: parsedDue,
      createdAt: parsedCreated,
      participantUserIds: pUsers,
      followerUserIds: fUsers,
      myRole: role,
      childCount: CustomerItem.parseInt(task['childCount']),
      openChildCount: CustomerItem.parseInt(task['openChildCount']),
      isReversed: task['reversal'] != null,
      notAssignedToMe: json['notAssignedToMe'] == true || task['notAssignedToMe'] == true,
      reversalReason: task['reversal'] is Map ? task['reversal']['reason']?.toString() : null,
      blockedReason: task['blockedReason']?.toString() ?? task['blocked_reason']?.toString(),
      projectId: task['projectId']?.toString() ?? json['projectId']?.toString(),
      projectCode: task['projectCode']?.toString() ?? json['projectCode']?.toString(),
      projectName: task['projectName']?.toString() ?? json['projectName']?.toString(),
      // Contract dùng `estimateHours`; giữ `estimatedHours` cho API cũ.
      estimatedHours: (task['estimateHours'] ?? task['estimatedHours']) != null
          ? double.tryParse((task['estimateHours'] ?? task['estimatedHours']).toString())
          : null,
      actualHours: task['actualHours'] != null ? double.tryParse(task['actualHours'].toString()) : null,
      parentId: task['parentId']?.toString() ?? task['parentTaskId']?.toString(),
      weight: task['weight'] != null ? double.tryParse(task['weight'].toString()) : null,
      progressMethod: task['progressMethod']?.toString() ?? task['progress_method']?.toString(),
      tagIds: (task['tagIds'] as List?)?.map((e) => e.toString()).toList() ??
          (task['tags'] as List?)?.map((e) => e is Map ? e['id']?.toString() ?? '' : e.toString()).where((e) => e.isNotEmpty).toList() ??
          const [],
      reopenPolicy: task['reopenPolicy']?.toString(),
      completion: task['completion'] is Map ? Map<String, dynamic>.from(task['completion'] as Map) : null,
      meta: WorkItemMeta.fromJson(Map<String, dynamic>.from(task)),
    );
  }

  StandaloneTaskItem copyWith({
    String? id,
    String? code,
    String? title,
    String? description,
    String? status,
    String? priority,
    String? assigneeUserId,
    String? assigneeName,
    String? createdBy,
    String? creatorName,
    double? progressPercent,
    DateTime? plannedStart,
    DateTime? dueDate,
    DateTime? createdAt,
    List<String>? participantUserIds,
    List<String>? followerUserIds,
    String? myRole,
    int? childCount,
    int? openChildCount,
    bool? isReversed,
    String? reversalReason,
    String? blockedReason,
    String? projectId,
    String? projectCode,
    String? projectName,
    double? estimatedHours,
    double? actualHours,
    String? parentId,
    double? weight,
    String? progressMethod,
    List<String>? tagIds,
    String? reopenPolicy,
    Map<String, dynamic>? completion,
    WorkItemMeta? meta,
  }) {
    return StandaloneTaskItem(
      id: id ?? this.id,
      code: code ?? this.code,
      title: title ?? this.title,
      description: description ?? this.description,
      status: status ?? this.status,
      priority: priority ?? this.priority,
      assigneeUserId: assigneeUserId ?? this.assigneeUserId,
      assigneeName: assigneeName ?? this.assigneeName,
      createdBy: createdBy ?? this.createdBy,
      creatorName: creatorName ?? this.creatorName,
      progressPercent: progressPercent ?? this.progressPercent,
      plannedStart: plannedStart ?? this.plannedStart,
      dueDate: dueDate ?? this.dueDate,
      createdAt: createdAt ?? this.createdAt,
      participantUserIds: participantUserIds ?? this.participantUserIds,
      followerUserIds: followerUserIds ?? this.followerUserIds,
      myRole: myRole ?? this.myRole,
      childCount: childCount ?? this.childCount,
      openChildCount: openChildCount ?? this.openChildCount,
      isReversed: isReversed ?? this.isReversed,
      notAssignedToMe: notAssignedToMe,
      reversalReason: reversalReason ?? this.reversalReason,
      blockedReason: blockedReason ?? this.blockedReason,
      projectId: projectId ?? this.projectId,
      projectCode: projectCode ?? this.projectCode,
      projectName: projectName ?? this.projectName,
      estimatedHours: estimatedHours ?? this.estimatedHours,
      actualHours: actualHours ?? this.actualHours,
      parentId: parentId ?? this.parentId,
      weight: weight ?? this.weight,
      progressMethod: progressMethod ?? this.progressMethod,
      tagIds: tagIds ?? this.tagIds,
      reopenPolicy: reopenPolicy ?? this.reopenPolicy,
      completion: completion ?? this.completion,
      meta: meta ?? this.meta,
    );
  }

  String get myRoleLabel {
    switch (myRole) {
      case 'assigner':
        return 'Người giao';
      case 'assignee':
        return 'Người phụ trách';
      case 'participant':
        return 'Người cùng thực hiện';
      case 'follower':
        return 'Người theo dõi';
      default:
        return 'Người giao';
    }
  }

  String get statusLabel {
    if (isReversed) return 'Đã huỷ hiệu lực';
    switch (status) {
      case 'in_progress':
        return 'Đang làm';
      case 'blocked':
        return 'Vướng mắc';
      case 'review':
        return 'Chờ duyệt';
      case 'done':
        return 'Hoàn thành';
      case 'cancelled':
        return 'Đã huỷ';
      case 'todo':
      default:
        return 'Chưa làm';
    }
  }

  String get priorityLabel {
    switch (priority) {
      case 'urgent':
        return 'Khẩn cấp';
      case 'high':
        return 'Cao';
      case 'low':
        return 'Thấp';
      case 'normal':
      default:
        return 'Bình thường';
    }
  }
}

class DepartmentItem {
  final String id;
  final String name;
  final String? parentPath;
  final String? parentId;

  const DepartmentItem({
    required this.id,
    required this.name,
    this.parentPath,
    this.parentId,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DepartmentItem && runtimeType == other.runtimeType && id == other.id;

  @override
  int get hashCode => id.hashCode;
}
/// Thư mục tài liệu Workspace: GET /api/workspace/v1/folders
class WorkspaceFolderItem {
  final String id;
  final String name;
  final String? parentId;
  final String? projectId;
  final String? color;
  final String? icon;
  final bool isActive;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  const WorkspaceFolderItem({
    required this.id,
    required this.name,
    this.parentId,
    this.projectId,
    this.color,
    this.icon,
    this.isActive = true,
    this.createdAt,
    this.updatedAt,
  });

  factory WorkspaceFolderItem.fromJson(Map<String, dynamic> json) {
    return WorkspaceFolderItem(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      parentId: json['parentId']?.toString(),
      projectId: json['projectId']?.toString(),
      color: json['color']?.toString(),
      icon: json['icon']?.toString(),
      isActive: json['isActive'] != false,
      createdAt: DateTime.tryParse(json['createdAt']?.toString() ?? '')?.toLocal(),
      updatedAt: DateTime.tryParse(json['updatedAt']?.toString() ?? '')?.toLocal(),
    );
  }

  bool get isProjectFolder => projectId != null && projectId!.isNotEmpty;
}

/// A document of the workspace (GET /workspace/v1/documents), flattened with its current version.
class WorkspaceDocumentItem {
  final String id;
  final String name;
  final String? description;
  final String? projectId;
  final String? folderId;
  final List<String> refFolderIds;
  final String status;
  final String fileName;
  final String contentType;
  final int? sizeBytes;
  final int versionCount;
  final String? uploadedBy;
  final DateTime? updatedAt;

  /// Tên dự án và thư mục gốc do máy chủ kèm trong danh sách (vắng ở máy chủ cũ).
  final String? projectName;
  final String? folderName;

  const WorkspaceDocumentItem({
    required this.id,
    required this.name,
    this.description,
    this.projectId,
    this.folderId,
    this.refFolderIds = const [],
    this.status = 'active',
    this.fileName = '',
    this.contentType = '',
    this.sizeBytes,
    this.versionCount = 0,
    this.uploadedBy,
    this.updatedAt,
    this.projectName,
    this.folderName,
  });

  factory WorkspaceDocumentItem.fromJson(Map<String, dynamic> json) {
    final v = json['currentVersion'];
    final ver = v is Map<String, dynamic> ? v : const <String, dynamic>{};
    final refs = <String>[];
    if (json['refFolderIds'] is List) {
      for (final r in json['refFolderIds']) {
        if (r != null && r.toString().isNotEmpty) refs.add(r.toString());
      }
    }
    return WorkspaceDocumentItem(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      description: json['description']?.toString(),
      projectId: json['projectId']?.toString(),
      folderId: json['folderId']?.toString(),
      refFolderIds: refs,
      status: json['status']?.toString() ?? 'active',
      fileName: ver['fileName']?.toString() ?? '',
      contentType: ver['contentType']?.toString() ?? '',
      sizeBytes: (ver['sizeBytes'] as num?)?.toInt(),
      versionCount: (json['versionCount'] as num?)?.toInt() ?? 1,
      uploadedBy: ver['uploadedBy']?.toString() ?? json['createdBy']?.toString(),
      updatedAt: DateTime.tryParse(json['updatedAt']?.toString() ?? '')?.toLocal(),
      projectName: json['projectName']?.toString(),
      folderName: json['folderName']?.toString(),
    );
  }

  String get versionName => 'v${versionCount > 0 ? versionCount : 1}';

  /// 'PDF' | 'WORD' | 'EXCEL' | 'IMAGE' | 'ARCHIVE' | 'OTHER'
  String get kind {
    final n = (fileName.isNotEmpty ? fileName : name).toLowerCase();
    final t = contentType.toLowerCase();
    if (t.contains('pdf') || n.endsWith('.pdf')) return 'PDF';
    if (t.contains('word') || n.endsWith('.doc') || n.endsWith('.docx')) return 'WORD';
    if (t.contains('sheet') || t.contains('excel') || n.endsWith('.xls') || n.endsWith('.xlsx') || n.endsWith('.csv')) return 'EXCEL';
    if (t.startsWith('image/') || n.endsWith('.png') || n.endsWith('.jpg') || n.endsWith('.jpeg') || n.endsWith('.webp')) return 'IMAGE';
    if (t.contains('zip') || t.contains('rar') || t.contains('tar') || t.contains('7z') || n.endsWith('.zip') || n.endsWith('.rar')) return 'ARCHIVE';
    return 'OTHER';
  }

  String get sizeLabel {
    final b = sizeBytes;
    if (b == null) return '';
    if (b >= 1024 * 1024) return '${(b / (1024 * 1024)).toStringAsFixed(1)} MB';
    if (b >= 1024) return '${(b / 1024).round()} KB';
    return '$b B';
  }
}

/// Người trong danh bạ Workspace: GET /api/workspace/v1/directory
class WorkspaceDirectoryPerson {
  final String userId;
  final String displayName;
  final String? email;
  final List<String> unitNames;
  final String? positionName;

  const WorkspaceDirectoryPerson({
    required this.userId,
    required this.displayName,
    this.email,
    this.unitNames = const [],
    this.positionName,
  });

  factory WorkspaceDirectoryPerson.fromJson(Map<String, dynamic> json) {
    final units = <String>[];
    final rawUnits = json['unitNames'] ?? json['units'] ?? json['departmentNames'];
    if (rawUnits is List) {
      for (final u in rawUnits) {
        if (u != null && u.toString().isNotEmpty) {
          units.add(u.toString());
        }
      }
    }
    final uid = json['userId']?.toString() ?? json['id']?.toString() ?? json['uid']?.toString() ?? '';
    final name = json['displayName']?.toString() ??
        json['fullName']?.toString() ??
        json['name']?.toString() ??
        json['username']?.toString() ??
        '';
    return WorkspaceDirectoryPerson(
      userId: uid,
      displayName: name,
      email: json['email']?.toString(),
      unitNames: units,
      positionName: json['positionName']?.toString() ?? json['position']?.toString() ?? json['systemRole']?.toString(),
    );
  }

  String get subtitle {
    final parts = <String>[displayName];
    if (positionName != null && positionName!.trim().isNotEmpty) {
      parts.add(positionName!.trim());
    }
    if (unitNames.isNotEmpty) {
      parts.add(unitNames.join(', '));
    } else if (email != null && email!.trim().isNotEmpty) {
      parts.add(email!.trim());
    }
    return parts.join(' · ');
  }
}

class WorkspaceDirectoryResponse {
  final List<WorkspaceDirectoryPerson> people;
  final bool degraded;

  const WorkspaceDirectoryResponse({
    this.people = const [],
    this.degraded = false,
  });

  factory WorkspaceDirectoryResponse.fromJson(Map<String, dynamic> json) {
    dynamic rawPeople = json['people'];
    if (rawPeople == null && json['data'] is Map) {
      rawPeople = json['data']['people'] ?? json['data']['users'];
    } else if (rawPeople == null && json['data'] is List) {
      rawPeople = json['data'];
    } else if (rawPeople == null && json['users'] is List) {
      rawPeople = json['users'];
    }
    final list = <WorkspaceDirectoryPerson>[];
    if (rawPeople is List) {
      for (final p in rawPeople) {
        if (p is Map) {
          list.add(WorkspaceDirectoryPerson.fromJson(Map<String, dynamic>.from(p)));
        }
      }
    }
    return WorkspaceDirectoryResponse(
      people: list,
      degraded: json['degraded'] == true,
    );
  }
}

/// Một công việc trong danh sách của màn "Trao đổi công việc" (Chat Feed)
class ProjectChatFeedItem {
  final String workItemId;
  final String? latestAt;
  final String? latestBy;
  final String? latestBody;
  final int messageCount;

  const ProjectChatFeedItem({
    required this.workItemId,
    this.latestAt,
    this.latestBy,
    this.latestBody,
    this.messageCount = 0,
  });

  factory ProjectChatFeedItem.fromJson(Map<String, dynamic> json) {
    return ProjectChatFeedItem(
      workItemId: json['workItemId']?.toString() ?? '',
      latestAt: json['latestAt']?.toString(),
      latestBy: json['latestBy']?.toString(),
      latestBody: json['latestBody']?.toString(),
      messageCount: CustomerItem.parseInt(json['messageCount']),
    );
  }
}

/// Một trang danh sách công việc của dự án cho màn Trao đổi công việc
class ProjectChatFeedPage {
  final List<ProjectChatFeedItem> items;
  final int total;
  final int page;
  final int pageSize;

  const ProjectChatFeedPage({
    this.items = const [],
    this.total = 0,
    this.page = 1,
    this.pageSize = 20,
  });

  factory ProjectChatFeedPage.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'];
    final list = <ProjectChatFeedItem>[];
    if (rawItems is List) {
      for (final item in rawItems) {
        if (item is Map<String, dynamic>) {
          list.add(ProjectChatFeedItem.fromJson(item));
        }
      }
    }
    return ProjectChatFeedPage(
      items: list,
      total: CustomerItem.parseInt(json['total']),
      page: CustomerItem.parseInt(json['page']) == 0 ? 1 : CustomerItem.parseInt(json['page']),
      pageSize: CustomerItem.parseInt(json['pageSize']) == 0 ? 20 : CustomerItem.parseInt(json['pageSize']),
    );
  }
}

/// Tin được trích dẫn khi "Trả lời" trong chat công việc (contract `ChatMessageQuote`).
class ProjectChatQuote {
  final String id;
  final String createdBy;
  final String excerpt;
  final bool isDeleted;
  final bool hasAttachment;

  const ProjectChatQuote({
    required this.id,
    required this.createdBy,
    required this.excerpt,
    this.isDeleted = false,
    this.hasAttachment = false,
  });

  factory ProjectChatQuote.fromJson(Map<String, dynamic> json) => ProjectChatQuote(
        id: json['id']?.toString() ?? '',
        createdBy: json['createdBy']?.toString() ?? '',
        excerpt: json['excerpt']?.toString() ?? '',
        isDeleted: json['isDeleted'] == true,
        hasAttachment: json['hasAttachment'] == true,
      );
}

/// Cảm xúc đã thả cho một tin, gom theo loại (`like|love|haha|wow|sad|angry`).
class ProjectChatReaction {
  final String reaction;
  final List<String> userIds;

  const ProjectChatReaction({required this.reaction, this.userIds = const []});

  factory ProjectChatReaction.fromJson(Map<String, dynamic> json) => ProjectChatReaction(
        reaction: json['reaction']?.toString() ?? '',
        userIds: (json['userIds'] as List?)?.map((e) => e.toString()).toList() ?? const [],
      );
}

/// Tin nhắn trao đổi công việc
class ProjectChatMessage {
  final String id;
  final String body;
  final String createdBy;
  final String createdAt;
  final String updatedAt;
  final bool isDeleted;
  final bool isEdited;
  final String? parentId;
  final String? attachmentDocumentId;
  final List<String> attachmentDocumentIds;
  final List<String> mentions;
  final ProjectChatQuote? replyTo;
  final List<ProjectChatReaction> reactions;

  const ProjectChatMessage({
    required this.id,
    required this.body,
    required this.createdBy,
    required this.createdAt,
    this.updatedAt = '',
    this.isDeleted = false,
    this.isEdited = false,
    this.parentId,
    this.attachmentDocumentId,
    this.attachmentDocumentIds = const [],
    this.mentions = const [],
    this.replyTo,
    this.reactions = const [],
  });

  factory ProjectChatMessage.fromJson(Map<String, dynamic> json) {
    final list = (json['attachmentDocumentIds'] as List?)?.map((e) => e.toString()).toList() ??
        (json['attachment_document_ids'] as List?)?.map((e) => e.toString()).toList() ??
        [];
    final singleId = json['attachmentDocumentId']?.toString() ?? json['attachment_document_id']?.toString();
    if (list.isEmpty && singleId != null && singleId.isNotEmpty) {
      list.add(singleId);
    }
    final quote = json['replyTo'];
    final reactions = json['reactions'];

    return ProjectChatMessage(
      id: json['id']?.toString() ?? '',
      body: json['body']?.toString() ?? '',
      createdBy: json['createdBy']?.toString() ?? '',
      createdAt: json['createdAt']?.toString() ?? '',
      updatedAt: json['updatedAt']?.toString() ?? json['createdAt']?.toString() ?? '',
      isDeleted: json['isDeleted'] == true,
      isEdited: json['isEdited'] == true,
      parentId: json['parentId']?.toString(),
      attachmentDocumentId: singleId,
      attachmentDocumentIds: list,
      mentions: (json['mentions'] as List?)?.map((e) => e.toString()).toList() ?? const [],
      replyTo: quote is Map ? ProjectChatQuote.fromJson(Map<String, dynamic>.from(quote)) : null,
      reactions: reactions is List
          ? reactions
              .whereType<Map>()
              .map((r) => ProjectChatReaction.fromJson(Map<String, dynamic>.from(r)))
              .toList()
          : const [],
    );
  }
}

/// Người đã đọc tới tin nào trong luồng (`messageId` vắng nếu mốc đọc cũ hơn mọi tin còn lại).
class ProjectChatReader {
  final String userId;
  final String? messageId;

  const ProjectChatReader({required this.userId, this.messageId});

  factory ProjectChatReader.fromJson(Map<String, dynamic> json) => ProjectChatReader(
        userId: json['userId']?.toString() ?? '',
        messageId: json['messageId']?.toString(),
      );
}

/// Một tin được ghim ở đầu luồng.
class ProjectChatPin {
  final ProjectChatMessage message;
  final String pinnedBy;
  final String pinnedAt;

  const ProjectChatPin({required this.message, required this.pinnedBy, required this.pinnedAt});

  factory ProjectChatPin.fromJson(Map<String, dynamic> json) {
    final raw = json['message'];
    return ProjectChatPin(
      message: ProjectChatMessage.fromJson(raw is Map ? Map<String, dynamic>.from(raw) : const {}),
      pinnedBy: json['pinnedBy']?.toString() ?? '',
      pinnedAt: json['pinnedAt']?.toString() ?? '',
    );
  }

  static List<ProjectChatPin> listFrom(dynamic raw) => raw is List
      ? raw.whereType<Map>().map((p) => ProjectChatPin.fromJson(Map<String, dynamic>.from(p))).toList()
      : const [];
}

/// Luồng trao đổi của một công việc
class ProjectChatThread {
  final List<ProjectChatMessage> messages;
  final bool hasMore;

  /// Chỉ có ở trang mới nhất.
  final List<ProjectChatReader> readers;
  final List<ProjectChatPin> pins;

  /// Chỉ có khi xin theo `until`: danh sách bắt đầu đúng từ tin đó.
  final bool focusFound;

  const ProjectChatThread({
    this.messages = const [],
    this.hasMore = false,
    this.readers = const [],
    this.pins = const [],
    this.focusFound = false,
  });

  factory ProjectChatThread.fromJson(Map<String, dynamic> json) {
    final rawMessages = json['messages'];
    final list = <ProjectChatMessage>[];
    if (rawMessages is List) {
      for (final m in rawMessages) {
        if (m is Map) {
          list.add(ProjectChatMessage.fromJson(Map<String, dynamic>.from(m)));
        }
      }
    }
    final rawReaders = json['readers'];
    return ProjectChatThread(
      messages: list,
      hasMore: json['hasMore'] == true,
      readers: rawReaders is List
          ? rawReaders
              .whereType<Map>()
              .map((r) => ProjectChatReader.fromJson(Map<String, dynamic>.from(r)))
              .toList()
          : const [],
      pins: ProjectChatPin.listFrom(json['pins']),
      focusFound: json['focusFound'] == true,
    );
  }
}

/// Điều kiện hoàn thành công việc
class WorkItemCompletionCondition {
  final String id;
  final String label;

  const WorkItemCompletionCondition({
    required this.id,
    required this.label,
  });

  factory WorkItemCompletionCondition.fromJson(Map<String, dynamic> json) {
    return WorkItemCompletionCondition(
      id: json['id']?.toString() ?? '',
      label: json['label']?.toString() ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'label': label,
  };
}

/// Cấu hình điều kiện hoàn thành công việc
class WorkItemCompletionPolicy {
  final String rule; // 'all' | 'at_least' | 'none'
  final int? minRequired;
  final List<WorkItemCompletionCondition> conditions;

  const WorkItemCompletionPolicy({
    this.rule = 'all',
    this.minRequired,
    this.conditions = const [],
  });

  factory WorkItemCompletionPolicy.fromJson(Map<String, dynamic> json) {
    final rawConds = json['conditions'];
    final condList = <WorkItemCompletionCondition>[];
    if (rawConds is List) {
      for (final c in rawConds) {
        if (c is Map<String, dynamic>) {
          condList.add(WorkItemCompletionCondition.fromJson(c));
        }
      }
    }
    return WorkItemCompletionPolicy(
      rule: json['rule']?.toString() ?? 'all',
      minRequired: json['minRequired'] != null ? CustomerItem.parseInt(json['minRequired']) : null,
      conditions: condList,
    );
  }

  int get requiredCount {
    if (conditions.isEmpty) return 0;
    if (rule == 'all') return conditions.length;
    if (rule == 'at_least') return (minRequired ?? 1).clamp(1, conditions.length);
    return 0; // 'none'
  }

  bool isSatisfied(Set<String> confirmedIds) {
    if (conditions.isEmpty) return true;
    final confirmedCount = conditions.where((c) => confirmedIds.contains(c.id)).length;
    if (rule == 'all') return confirmedCount >= conditions.length;
    if (rule == 'at_least') return confirmedCount >= (minRequired ?? 1);
    return true; // 'none'
  }
}

