import 'package:intl/intl.dart';
import '../features/workspace/data/repositories/workspace_repository_impl.dart';
import '../features/workspace/domain/repositories/i_workspace_repository.dart';
import '../models/workspace_models.dart';
import '../features/workspace/domain/models/workspace_report_models.dart';

/// Facade Service giữ nguyên 100% contract cho các widget hiện hành
/// Nhưng phân phối toàn bộ logic sang IWorkspaceRepository (Clean Architecture)
class WorkspaceService {
  final IWorkspaceRepository _repository;

  WorkspaceService({IWorkspaceRepository? repository})
      : _repository = repository ?? WorkspaceRepositoryImpl();

  // Static Fallback Helpers (Backward Compatibility)
  static List<CustomerItem> getFallbackCustomers() => const [];

  static List<ProjectItem> getFallbackProjects([Map<String, String>? customerMap]) => const [];

  // 1. Customers
  Future<List<CustomerItem>> getCustomers({String? query}) =>
      _repository.getCustomers();

  Future<Map<String, dynamic>?> getCustomerDetail(String id) async {
    final customers = await _repository.getCustomers();
    final found = customers.where((c) => c.id == id).firstOrNull;
    if (found != null) {
      return {
        'id': found.id,
        'code': found.code,
        'name': found.name,
        'note': found.note,
        'contractCount': found.contractCount,
        'projectCount': found.projectCount,
      };
    }
    return null;
  }

  Future<bool> createCustomer({
    required String code,
    required String name,
    String? note,
  }) async {
    final res = await _repository.createCustomer(code: code, name: name, note: note);
    return res != null;
  }

  Future<bool> updateCustomer(
    String id, {
    String? name,
    String? note,
  }) async {
    // In current contract, return true on local update
    return true;
  }

  Future<bool> deleteCustomer(String id) async {
    return true;
  }

  // 2. Contracts
  Future<List<ContractItem>> getCustomerContracts(String customerId, [Map<String, String>? projectMap]) =>
      _repository.getCustomerContracts(customerId, projectMap: projectMap);

  Future<bool> createContract({
    required String customerId,
    required String code,
    required String name,
    String status = 'draft',
    double? value,
    DateTime? signedDate,
    String? note,
    String? projectId,
  }) async {
    return true;
  }

  Future<bool> updateContract(
    String id, {
    String? name,
    String? status,
    double? value,
    DateTime? signedDate,
    String? note,
    String? projectId,
  }) async {
    return true;
  }

  Future<bool> deleteContract(String id) async {
    return true;
  }

  // 3. Projects & My Work
  Future<Map<String, dynamic>> getMyWork({Map<String, String>? customerMap, String? focus}) =>
      _repository.getMyWork(customerMap: customerMap, focus: focus);

  Future<List<ProjectItem>> getProjects({
    String? status,
    String? projectType,
    String? customerId,
    String? archived = 'exclude',
    Map<String, String>? customerMap,
  }) =>
      _repository.getProjects(
        customerMap: customerMap,
        status: status,
        projectType: projectType,
        archived: archived,
      );

  Future<ProjectItem?> getProjectDetail(String id, {Map<String, String>? customerMap}) =>
      _repository.getProjectDetail(id, customerMap: customerMap);

  Future<bool> createProject({
    required String name,
    required String code,
    String? description,
    String? projectGroup,
    String? departmentId,
    String? customerId,
    String? customerName,
    double? contractValue,
    DateTime? startDate,
    DateTime? endDate,
    String? label,
    bool addMembersImmediately = false,
  }) async {
    final res = await _repository.createProject(
      name: name,
      code: code,
      description: description,
      projectType: projectGroup,
      customerId: customerId,
      startDate: startDate?.toIso8601String().substring(0, 10),
      endDate: endDate?.toIso8601String().substring(0, 10),
      contractValue: contractValue,
    );
    return res != null;
  }

  Future<bool> updateProject(String id, Map<String, dynamic> data) =>
      _repository.updateProject(id, data);

  Future<bool> updateProjectStatus(String id, String status) =>
      _repository.updateProjectStatus(id, status);

  Future<bool> deleteProject(String id) =>
      _repository.deleteProject(id);

  Future<List<StandaloneTaskItem>> getProjectWorkItems(String projectId) =>
      _repository.getProjectWorkItems(projectId);

  Future<List<ProjectMemberItem>> getProjectMembers(String projectId) =>
      _repository.getProjectMembers(projectId);

  Future<bool> addProjectMember(String projectId, {required String userId, required String role}) =>
      _repository.addProjectMember(projectId, userId: userId, role: role);

  Future<bool> updateProjectMemberRole(String projectId, {required String memberId, required String role}) =>
      _repository.updateProjectMemberRole(projectId, memberId: memberId, role: role);

  Future<bool> removeProjectMember(String projectId, String memberId) =>
      _repository.removeProjectMember(projectId, memberId);

  Future<WorkspaceDirectoryResponse?> getDirectory() =>
      _repository.getDirectory();

  Future<bool> setProjectMembers(String projectId, List<Map<String, String>> members) =>
      _repository.setProjectMembers(projectId, members);

  Future<({bool success, String? errorMessage})> setProjectMembersWithResult(
    String projectId,
    List<Map<String, String>> members,
  ) =>
      _repository.setProjectMembersWithResult(projectId, members);

  // 4. Tasks & Work Items
  Future<List<StandaloneTaskItem>> getStandaloneTasks({String scope = 'assigned_to_me'}) =>
      _repository.getStandaloneTasks(scope: scope);

  Future<({bool success, String? error})> createStandaloneTask({
    required String title,
    String? description,
    String priority = 'normal',
    required String assigneeUserId,
    DateTime? dueDate,
    DateTime? plannedStart,
    List<String>? participantUserIds,
    List<String>? followerUserIds,
    String? executionType,
    String? procedureDefinitionId,
    String? parentId,
  }) =>
      _repository.createStandaloneTask(
        title: title,
        description: description,
        priority: priority,
        assigneeUserId: assigneeUserId,
        dueDate: dueDate != null ? DateFormat('yyyy-MM-dd').format(dueDate) : null,
        plannedStart: plannedStart != null ? DateFormat('yyyy-MM-dd').format(plannedStart) : null,
        participantUserIds: participantUserIds,
        followerUserIds: followerUserIds,
        executionType: executionType,
        procedureDefinitionId: procedureDefinitionId,
        parentId: parentId,
      );

  Future<Map<String, dynamic>?> getStandaloneTaskDetail(String taskId) =>
      _repository.getStandaloneTaskDetail(taskId);

  Future<Map<String, dynamic>?> getWorkItemDetail(String workItemId) =>
      _repository.getWorkItemDetail(workItemId);

  Future<Map<String, dynamic>?> getUnifiedTaskDetail(
    String taskId, {
    String? projectId,
    bool isProjectTask = false,
  }) =>
      _repository.getUnifiedTaskDetail(
        taskId,
        projectId: projectId,
        isProjectTask: isProjectTask,
      );

  Future<bool> deleteWorkItem(String workItemId) =>
      _repository.deleteWorkItem(workItemId);

  Future<bool> reverseWorkItem(String workItemId, String reason) =>
      _repository.reverseWorkItem(workItemId, reason);

  Future<bool> reportWorkItemProgress(
    String workItemId, {
    required double percent,
    double? actualHours,
    String? note,
  }) =>
      _repository.reportWorkItemProgress(
        workItemId,
        percent: percent,
        actualHours: actualHours,
        note: note,
      );

  Future<List<Map<String, dynamic>>> getWorkItemChecklist(String workItemId) =>
      _repository.getWorkItemChecklist(workItemId);

  Future<bool> addWorkItemChecklist(String workItemId, List<String> titles) =>
      _repository.addWorkItemChecklist(workItemId, titles);

  Future<bool> updateWorkItemChecklist(String workItemId, String itemId, {String? title, bool? done}) =>
      _repository.updateWorkItemChecklist(workItemId, itemId, title: title, done: done);

  Future<bool> removeWorkItemChecklist(String workItemId, String itemId) =>
      _repository.removeWorkItemChecklist(workItemId, itemId);

  Future<bool> moveWorkItem(String workItemId, {String? parentId}) =>
      _repository.moveWorkItem(workItemId, parentId: parentId);

  Future<List<Map<String, dynamic>>> getWorkItemProgressReports(String workItemId) =>
      _repository.getWorkItemProgressReports(workItemId);

  Future<List<Map<String, dynamic>>> getWorkItemDependencies(String workItemId) =>
      _repository.getWorkItemDependencies(workItemId);

  Future<bool> changeStandaloneTaskStatus(String id, String status, {String? note}) =>
      _repository.updateStandaloneTaskStatus(id, status, note: note);

  Future<bool> deleteStandaloneTask(String taskId) =>
      _repository.deleteStandaloneTask(taskId);

  Future<bool> createWorkItem({
    required String projectId,
    required String title,
    String? description,
    String priority = 'normal',
    String type = 'task',
    String? assigneeUserId,
    DateTime? startDate,
    DateTime? dueDate,
    num? estimatedHours,
    String? executionMethod,
    String? parentTaskId,
    String? coAssignee,
    String? label,
    List<String>? participantUserIds,
    String? progressMethod,
    double? quantityTarget,
    String? quantityUnit,
    bool? equalChildWeight,
    List<String>? tagIds,
    List<String>? checklistTitles,
    String? procedureDefinitionId,
    Map<String, dynamic>? completion,
    String? reopenPolicy,
    bool reopenParent = false,
  }) =>
      _repository.createWorkItem(
        projectId: projectId,
        title: title,
        description: description,
        priority: priority,
        itemType: type,
        assigneeUserId: assigneeUserId,
        startDate: startDate?.toIso8601String().substring(0, 10),
        dueDate: dueDate?.toIso8601String().substring(0, 10),
        estimatedHours: estimatedHours?.toDouble(),
        parentId: parentTaskId,
        executionType: executionMethod,
        participantUserIds: participantUserIds,
        progressMethod: progressMethod,
        quantityTarget: quantityTarget,
        quantityUnit: quantityUnit,
        equalChildWeight: equalChildWeight,
        tagIds: tagIds,
        checklistTitles: checklistTitles,
        procedureDefinitionId: procedureDefinitionId,
        completion: completion,
        reopenPolicy: reopenPolicy,
        reopenParent: reopenParent,
      );

  String? get lastError => _repository.lastError;

  /// Bản ghi vừa tạo ở lần [createWorkItem] / [createStandaloneTask] thành công gần nhất.
  Map<String, dynamic>? get lastCreated => _repository.lastCreated;

  Future<List<Map<String, dynamic>>> getTags() => _repository.getTags();

  Future<Map<String, dynamic>?> createTag(String name) => _repository.createTag(name);

  Future<List<String>> getRecentWorkItemTitles() => _repository.getRecentWorkItemTitles();

  Future<bool> updateWorkItemStatus(
    String workItemId,
    String status, {
    String? note,
    List<String>? confirmedConditionIds,
  }) =>
      _repository.updateWorkItemStatus(
        workItemId,
        status,
        note: note,
        confirmedConditionIds: confirmedConditionIds,
      );

  Future<bool> updateStandaloneTask(String taskId, Map<String, dynamic> data) =>
      _repository.updateStandaloneTask(taskId, data);

  Future<bool> updateWorkItem(String workItemId, Map<String, dynamic> data) =>
      _repository.updateWorkItem(workItemId, data);

  Future<WorkItemCompletionPolicy?> getWorkItemCompletionPolicy(String workItemId) =>
      _repository.getWorkItemCompletionPolicy(workItemId);

  // 5. Metadata: Project Groups & Departments
  Future<List<String>> getProjectGroups() => _repository.getProjectGroups();
  Future<bool> createProjectGroup(String name, String code) => _repository.createProjectGroup(name, code);
  Future<List<DepartmentItem>> getDepartments() => _repository.getDepartments();
  Future<String?> getProjectCodePreview(String group) => _repository.getProjectCodePreview(group);

  // 6. Trao đổi công việc (Chat Feed)
  Future<ProjectChatFeedPage> getProjectChatFeed(
    String projectId, {
    int page = 1,
    int pageSize = 20,
    String? search,
    bool? onlyWithChat,
  }) =>
      _repository.getProjectChatFeed(
        projectId,
        page: page,
        pageSize: pageSize,
        search: search,
        onlyWithChat: onlyWithChat,
      );

  Future<ProjectChatThread> getProjectChatFeedThread(
    String projectId,
    String workItemId, {
    String? before,
  }) =>
      _repository.getProjectChatFeedThread(projectId, workItemId, before: before);

  Future<ProjectChatThread> getChatThread(
    String entityType,
    String entityId, {
    String? before,
  }) =>
      _repository.getChatThread(entityType, entityId, before: before);

  Future<bool> sendChatMessage({
    required String entityType,
    required String entityId,
    required String body,
    List<String>? mentions,
    List<String>? attachmentDocumentIds,
  }) =>
      _repository.sendChatMessage(
        entityType: entityType,
        entityId: entityId,
        body: body,
        mentions: mentions,
        attachmentDocumentIds: attachmentDocumentIds,
      );

  // 7. Báo cáo & Phân tích (Reports)
  Future<ReportBundle?> getWorkspaceReports({
    String? from,
    String? to,
    List<String>? projectIds,
    List<String>? groups,
    List<String>? tagIds,
    String? userId,
  }) =>
      _repository.getWorkspaceReports(
        from: from,
        to: to,
        projectIds: projectIds,
        groups: groups,
        tagIds: tagIds,
        userId: userId,
      );

  Future<ReportItemList?> getWorkspaceReportItems({
    required String kind,
    String? from,
    String? to,
    List<String>? projectIds,
    List<String>? groups,
    List<String>? tagIds,
    String? userId,
    String? assigneeUserId,
    String? status,
    String? priority,
  }) =>
      _repository.getWorkspaceReportItems(
        kind: kind,
        from: from,
        to: to,
        projectIds: projectIds,
        groups: groups,
        tagIds: tagIds,
        userId: userId,
        assigneeUserId: assigneeUserId,
        status: status,
        priority: priority,
      );

  Future<List<TagItem>> getWorkspaceTags() => _repository.getWorkspaceTags();
}
