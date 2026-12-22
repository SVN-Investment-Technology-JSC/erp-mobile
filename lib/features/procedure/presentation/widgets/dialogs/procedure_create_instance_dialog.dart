import 'package:power_quality_analysis/shared/utils/search_match.dart';
import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../../../core/i18n/app_i18n.dart';
import '../../../data/models/procedure_models.dart';
import '../../../../auth/presentation/providers/auth_provider.dart';
import '../../../../../core/services/module_business_service.dart';
import '../../../../workspace/presentation/widgets/searchable_dropdown_field.dart';
import '../../services/procedure_workspace_api.dart';
import '../../../utils/procedure_search_fields.dart';
import '../components/procedure_project_allocation_editor.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Hiển thị Modal "Tạo Đơn / Yêu cầu Mới" (Đồng bộ 1:1 với Web `StartInstanceForm`).
Future<void> showCreateProcedureInstanceDialog({
  required BuildContext context,
  required List<ProcedureDefinition> definitions,
  required ModuleBusinessService service,
  required VoidCallback onCreated,
  String? initialDefinitionId,
  String? initialTitle,
  DateTime? initialStartDueAt,
  DateTime? initialEndDueAt,
  String? initialProjectId,
  String? initialDescription,
  ValueChanged<ProcedureInstance>? onCreatedInstance,
}) {
  return showAppModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => ProcedureCreateInstanceSheet(
      definitions: definitions,
      service: service,
      onCreated: onCreated,
      initialDefinitionId: initialDefinitionId,
      initialTitle: initialTitle,
      initialStartDueAt: initialStartDueAt,
      initialEndDueAt: initialEndDueAt,
      initialProjectId: initialProjectId,
      initialDescription: initialDescription,
      onCreatedInstance: onCreatedInstance,
    ),
  );
}

class ProcedureCreateInstanceSheet extends StatefulWidget {
  final List<ProcedureDefinition> definitions;
  final ModuleBusinessService service;
  final VoidCallback onCreated;
  final String? initialDefinitionId;
  final String? initialTitle;
  final DateTime? initialStartDueAt;
  final DateTime? initialEndDueAt;
  final String? initialProjectId;
  final String? initialDescription;
  final ValueChanged<ProcedureInstance>? onCreatedInstance;

  const ProcedureCreateInstanceSheet({
    super.key,
    required this.definitions,
    required this.service,
    required this.onCreated,
    this.initialDefinitionId,
    this.initialTitle,
    this.initialStartDueAt,
    this.initialEndDueAt,
    this.initialProjectId,
    this.initialDescription,
    this.onCreatedInstance,
  });

  @override
  State<ProcedureCreateInstanceSheet> createState() => _ProcedureCreateInstanceSheetState();
}

class _ProcedureCreateInstanceSheetState extends State<ProcedureCreateInstanceSheet> {
  final _titleController = TextEditingController();
  final _descController = TextEditingController();
  final _hoursController = TextEditingController();
  final _dateFormat = DateFormat('dd/MM/yyyy');

  ProcedureDefinition? _selectedDef;
  ProcedureRelatedProject? _selectedProject;
  ProcedureProjectWorkItemOption? _selectedParentWorkItem;
  ProcedureProjectPerson? _selectedAssignee;
  ProcedureSubmitterOption? _selectedSubmitter;

  String _itemType = 'task'; // 'task' | 'milestone'
  String _itemPriority = 'normal'; // 'low' | 'normal' | 'high' | 'urgent'

  late DateTime _startDate;
  late TimeOfDay _startTime;
  late DateTime _endDate;
  late TimeOfDay _endTime;

  List<ProcedureRelatedProject> _relatedProjects = [];
  List<ProcedureProjectWorkItemOption> _projectWorkItems = [];
  List<ProcedureProjectPerson> _projectPeople = [];
  List<ProcedureSubmitterOption> _submitters = [];
  Set<String> _projectMemberIds = {};

  bool _isLoadingProjects = true;
  bool _isLoadingProjectDetails = false;
  bool _isLoadingSubmitters = true;
  bool _isSubmitting = false;
  String? _errorMessage;

  /// Mẫu "Tách phiếu theo dự án": bảng phân bổ (dòng đầu là dự án chính, nơi tạo công việc với các trường bên dưới).
  final List<ProcedureAllocationDraft> _allocations = [ProcedureAllocationDraft()];
  bool _applyToAll = true;
  bool _allocationTouched = false;

  bool get _splitByProject => _selectedDef?.splitsByProject == true;

  /// Dự án chính theo dòng đầu bảng phân bổ: đổi thì nạp lại công việc cha, người phụ trách như chọn ở ô dự án.
  void _onAllocationsChanged() {
    final first = _allocations.isEmpty ? null : _allocations.first.project;
    if (first?.id != _selectedProject?.id) {
      _onProjectChanged(first);
    } else {
      setState(() {});
    }
  }

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();

    // Khởi tạo thời gian mặc định 07:30 và 17:00 ngày hôm nay (khớp Web)
    if (widget.initialStartDueAt != null) {
      _startDate = widget.initialStartDueAt!;
      _startTime = TimeOfDay.fromDateTime(widget.initialStartDueAt!);
    } else {
      _startDate = DateTime(now.year, now.month, now.day);
      _startTime = const TimeOfDay(hour: 7, minute: 30);
    }

    if (widget.initialEndDueAt != null) {
      _endDate = widget.initialEndDueAt!;
      _endTime = TimeOfDay.fromDateTime(widget.initialEndDueAt!);
    } else {
      _endDate = DateTime(now.year, now.month, now.day);
      _endTime = const TimeOfDay(hour: 17, minute: 0);
    }

    _titleController.text = widget.initialTitle ?? '';
    _descController.text = widget.initialDescription ?? '';

    // Khởi tạo quy trình
    final initDefId = widget.initialDefinitionId;
    if (initDefId != null && widget.definitions.any((d) => d.id == initDefId)) {
      _selectedDef = widget.definitions.firstWhere((d) => d.id == initDefId);
    } else if (widget.definitions.isNotEmpty) {
      _selectedDef = widget.definitions.first;
    }

    _loadInitialData();
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descController.dispose();
    _hoursController.dispose();
    for (final row in _allocations) {
      row.dispose();
    }
    super.dispose();
  }

  Future<void> _loadInitialData() async {
    final curUserId = AuthProvider.instance?.userId ?? '';
    final curUserName = AuthProvider.instance?.fullName ?? curUserId;

    // Tải dự án liên quan & danh sách submitters song song
    final results = await Future.wait([
      ProcedureWorkspaceApi.loadRelatedProjects(widget.service.dio),
      ProcedureWorkspaceApi.loadSubmitters(
        service: widget.service,
        actorId: curUserId,
        actorName: curUserName,
      ),
    ]);

    if (!mounted) return;

    final projects = results[0] as List<ProcedureRelatedProject>;
    final submitters = results[1] as List<ProcedureSubmitterOption>;

    ProcedureRelatedProject? preselectedProject;
    if (widget.initialProjectId != null && projects.any((p) => p.id == widget.initialProjectId)) {
      preselectedProject = projects.firstWhere((p) => p.id == widget.initialProjectId);
    } else if (projects.isNotEmpty) {
      preselectedProject = projects.first;
    }

    ProcedureSubmitterOption? defaultSubmitter;
    if (submitters.isNotEmpty) {
      defaultSubmitter = submitters.first; // Người đăng nhập đứng đầu
    }

    setState(() {
      _relatedProjects = projects;
      _selectedProject = preselectedProject;
      _submitters = submitters;
      _selectedSubmitter = defaultSubmitter;
      _isLoadingProjects = false;
      _isLoadingSubmitters = false;
    });

    if (preselectedProject != null) {
      await _onProjectChanged(preselectedProject);
    }
  }

  Future<void> _onProjectChanged(ProcedureRelatedProject? project) async {
    setState(() {
      _selectedProject = project;
      _selectedParentWorkItem = null;
      _selectedAssignee = null;
      _projectWorkItems = [];
      _projectPeople = [];
      _projectMemberIds = {};
      _isLoadingProjectDetails = project != null;
    });

    if (project == null) return;

    final results = await Future.wait([
      ProcedureWorkspaceApi.loadProjectWorkItems(widget.service.dio, project.id),
      ProcedureWorkspaceApi.loadProjectPeople(widget.service.dio, project.id),
    ]);

    if (!mounted) return;

    final workItems = results[0] as List<ProcedureProjectWorkItemOption>;
    final people = results[1] as List<ProcedureProjectPerson>;

    setState(() {
      _projectWorkItems = workItems;
      _projectPeople = people;
      _projectMemberIds = people.map((p) => p.userId).toSet();
      _isLoadingProjectDetails = false;
    });
  }

  DateTime get _startDateTime => DateTime(
        _startDate.year,
        _startDate.month,
        _startDate.day,
        _startTime.hour,
        _startTime.minute,
      );

  DateTime get _endDateTime => DateTime(
        _endDate.year,
        _endDate.month,
        _endDate.day,
        _endTime.hour,
        _endTime.minute,
      );

  bool get _isScheduleInvalid => !_endDateTime.isAfter(_startDateTime);

  bool get _cannotAddSubmitter {
    if (_selectedProject == null || _selectedSubmitter == null || _projectMemberIds.isEmpty) return false;
    final outside = !_projectMemberIds.contains(_selectedSubmitter!.userId);
    return outside && !_selectedProject!.canManageMembers;
  }

  bool get _isSubmitterOutsideProject {
    if (_selectedProject == null || _selectedSubmitter == null || _projectMemberIds.isEmpty) return false;
    return !_projectMemberIds.contains(_selectedSubmitter!.userId);
  }

  Future<void> _pickDate(bool isStart) async {
    final current = isStart ? _startDate : _endDate;
    final picked = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (isStart) {
        _startDate = picked;
        if (_endDate.isBefore(_startDate)) {
          _endDate = picked;
        }
      } else {
        _endDate = picked;
      }
    });
  }

  Future<void> _pickTime(bool isStart) async {
    final current = isStart ? _startTime : _endTime;
    final picked = await showTimePicker(
      context: context,
      initialTime: current,
      builder: (ctx, child) => MediaQuery(
        data: MediaQuery.of(ctx).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (isStart) {
        _startTime = picked;
      } else {
        _endTime = picked;
      }
    });
  }

  Future<void> _submit() async {
    final title = _titleController.text.trim();
    if (title.isEmpty) {
      setState(() => _errorMessage = 'procedure.create.title_required_error'.tr());
      return;
    }

    if (_selectedDef == null) {
      setState(() => _errorMessage = 'procedure.create.procedure_required_error'.tr());
      return;
    }

    if (_splitByProject) {
      final issues = procedureAllocationIssues(_allocations, maxProjects: _selectedDef!.maxProjects);
      if (issues.isNotEmpty) {
        setState(() {
          _allocationTouched = true;
          _errorMessage = issues.first;
        });
        return;
      }
    }

    if (_selectedProject == null) {
      setState(() => _errorMessage = 'procedure.create.project_required_error'.tr());
      return;
    }

    if (_isScheduleInvalid) {
      setState(() => _errorMessage = 'procedure.create.schedule_error'.tr());
      return;
    }

    if (_cannotAddSubmitter) {
      setState(() => _errorMessage = 'procedure.create.cannot_add_submitter'.tr(
            args: {'code': _selectedProject!.code},
          ));
      return;
    }

    final hoursText = _hoursController.text.trim();
    double? hoursVal;
    if (hoursText.isNotEmpty) {
      hoursVal = double.tryParse(hoursText);
      if (hoursVal == null || hoursVal <= 0) {
        setState(() => _errorMessage = 'Giờ ước lượng phải là số dương lớn hơn 0.');
        return;
      }
    }

    setState(() {
      _errorMessage = null;
      _isSubmitting = true;
    });

    final currentUserId = AuthProvider.instance?.userId ?? '';
    final onBehalf = _selectedSubmitter != null &&
        _selectedSubmitter!.userId.isNotEmpty &&
        _selectedSubmitter!.userId != currentUserId;

    final startIso = _startDateTime.toUtc().toIso8601String();
    final endIso = _endDateTime.toUtc().toIso8601String();

    final workspaceLink = {
      'projectId': _selectedProject!.id,
      'projectCode': _selectedProject!.code,
      'workItem': {
        'itemType': _itemType,
        if (_descController.text.trim().isNotEmpty) 'description': _descController.text.trim(),
        'priority': _itemPriority,
        'assigneeUserId': ?_selectedAssignee?.userId,
        'plannedStart': DateFormat('yyyy-MM-dd').format(_startDate),
        'plannedEnd': DateFormat('yyyy-MM-dd').format(_endDate),
        'estimateHours': ?hoursVal,
        'parentId': ?_selectedParentWorkItem?.id,
      },
    };

    final newInst = await widget.service.createProcedureInstance(
      definitionId: _selectedDef!.id,
      title: title,
      startDueAt: startIso,
      endDueAt: endIso,
      workspaceLink: workspaceLink,
      submitterUserId: onBehalf ? _selectedSubmitter!.userId : null,
      submitterName: onBehalf ? _selectedSubmitter!.name.replaceAll(' (tôi)', '') : null,
      projectAllocations: _splitByProject ? procedureAllocationPayload(_allocations, applyToAll: _applyToAll) : null,
    );

    if (!mounted) return;

    if (newInst == null) {
      setState(() {
        _isSubmitting = false;
        _errorMessage = widget.service.lastProcedureError ?? 'procedure.create.failed'.tr();
      });
      return;
    }

    widget.onCreatedInstance?.call(newInst);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('procedure.create.success'.tr(args: {'code': newInst.code}))),
    );
    Navigator.pop(context);
    widget.onCreated();
  }

  Widget _buildFieldLabel(String text, {bool isRequired = false}) {
    final cleanText = text.replaceAll(RegExp(r'\s*\*+$'), '').trim();
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: RichText(
        text: TextSpan(
          text: cleanText,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: WebPalette.neutral700,
          ),
          children: isRequired
              ? const [
                  TextSpan(
                    text: ' *',
                    style: TextStyle(color: WebPalette.danger400Xef4444, fontWeight: FontWeight.bold),
                  ),
                ]
              : null,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.92,
      ),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Padding(
        padding: EdgeInsets.only(bottom: bottomInset),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Drag handle
            Center(
              child: Container(
                margin: const EdgeInsets.only(top: 10, bottom: 6),
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: WebPalette.neutral200,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),

            // Header: Title & Close Button
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 6, 12, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'procedure.create.modal_title'.tr(),
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: WebPalette.neutral900,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'procedure.create.modal_subtitle'.tr(),
                          style: const TextStyle(
                            fontSize: 12,
                            color: WebPalette.neutral500,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(LucideIcons.x, color: WebPalette.neutral500),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: WebPalette.neutral100),

            // Form Content
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Tên công việc *
                    _buildFieldLabel('procedure.create.job_title'.tr(), isRequired: true),
                    TextField(
                      controller: _titleController,
                      maxLength: 255,
                      decoration: InputDecoration(
                        hintText: 'procedure.create.job_title_hint'.tr(),
                        hintStyle: const TextStyle(fontSize: 13, color: WebPalette.neutral400),
                        counterText: '',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: const BorderSide(color: WebPalette.neutral300),
                        ),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Áp dụng quy trình *
                    _buildFieldLabel('procedure.create.procedure_apply'.tr(), isRequired: true),
                    SearchableDropdownField<ProcedureDefinition>(
                      value: _selectedDef,
                      items: widget.definitions,
                      hintText: 'procedure.create.procedure_search_hint'.tr(),
                      itemLabel: (def) => '${def.name} (${def.code})',
                      itemSubtitle: (def) => (def.description?.isNotEmpty == true) ? def.description! : 'Mã quy trình: ${def.code}',
                      onChanged: (def) {
                        setState(() {
                          _selectedDef = def;
                          // Chuyển sang mẫu tách phiếu: dự án đã chọn thành dòng đầu bảng phân bổ.
                          if (def.splitsByProject && _allocations.isNotEmpty && _allocations.first.project == null && _selectedProject != null) {
                            _allocations.first.project = _selectedProject;
                          }
                          if (_titleController.text.trim().isEmpty) {
                            _titleController.text = def.name;
                          }
                        });
                      },
                    ),
                    const SizedBox(height: 14),

                    // Mẫu tách phiếu theo dự án: bảng phân bổ thay cho ô "Dự án liên quan".
                    if (_splitByProject) ...[
                      if (_isLoadingProjects)
                        const Center(child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)))
                      else
                        ProcedureProjectAllocationEditor(
                          rows: _allocations,
                          projects: _relatedProjects,
                          applyToAll: _applyToAll,
                          onApplyToAllChanged: (value) => setState(() => _applyToAll = value),
                          onChanged: _onAllocationsChanged,
                          maxProjects: _selectedDef!.maxProjects,
                          showIssues: _allocationTouched,
                        ),
                      const SizedBox(height: 14),
                    ] else ...[
                    // Dự án liên quan *
                    _buildFieldLabel('procedure.create.related_project'.tr(), isRequired: true),
                    _isLoadingProjects
                        ? const Center(
                            child: Padding(
                              padding: EdgeInsets.all(8.0),
                              child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
                            ),
                          )
                        : SearchableDropdownField<ProcedureRelatedProject>(
                            value: _selectedProject,
                            items: _relatedProjects,
                            hintText: 'procedure.create.project_placeholder'.tr(),
                            itemLabel: (p) => p.statusLabel == null ? p.displayName : '${p.displayName} (${p.statusLabel})',
                            searchFields: (p) => [...procedureProjectSearchFields(p), SearchField(p.statusLabel)],
                            onChanged: _onProjectChanged,
                          ),
                    const SizedBox(height: 14),
                    ],

                    // Phần công việc dự án khi đã chọn dự án
                    if (_selectedProject != null) ...[
                      if (_isLoadingProjectDetails)
                        const Center(
                          child: Padding(
                            padding: EdgeInsets.symmetric(vertical: 8),
                            child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
                          ),
                        )
                      else ...[
                        // Công việc cha
                        _buildFieldLabel('procedure.create.parent_work_item'.tr()),
                        SearchableDropdownField<ProcedureProjectWorkItemOption?>(
                          value: _selectedParentWorkItem,
                          items: [null, ..._projectWorkItems],
                          hintText: 'procedure.create.parent_root'.tr(),
                          itemLabel: (item) => item == null ? 'procedure.create.parent_root'.tr() : item.indentedTitle,
                          searchFields: (item) => item == null
                              ? [SearchField('procedure.create.parent_root'.tr(), primary: true)]
                              : procedureWorkItemSearchFields(item),
                          onChanged: (item) => setState(() => _selectedParentWorkItem = item),
                        ),
                        const SizedBox(height: 14),

                        // Mô tả công việc
                        _buildFieldLabel('procedure.create.description'.tr()),
                        TextField(
                          controller: _descController,
                          maxLines: 2,
                          decoration: InputDecoration(
                            hintText: 'procedure.create.description_hint'.tr(),
                            hintStyle: const TextStyle(fontSize: 13, color: WebPalette.neutral400),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(8),
                              borderSide: const BorderSide(color: WebPalette.neutral300),
                            ),
                            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          ),
                        ),
                        const SizedBox(height: 14),

                        // Row: Loại & Độ ưu tiên
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _buildFieldLabel('procedure.create.item_type'.tr()),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 12),
                                    decoration: BoxDecoration(
                                      border: Border.all(color: WebPalette.neutral300),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: DropdownButtonHideUnderline(
                                      child: DropdownButton<String>(
                                        isExpanded: true,
                                        value: _itemType,
                                        items: [
                                          DropdownMenuItem(
                                            value: 'task',
                                            child: Text('procedure.create.type_task'.tr(), style: const TextStyle(fontSize: 13)),
                                          ),
                                          DropdownMenuItem(
                                            value: 'milestone',
                                            child: Text('procedure.create.type_milestone'.tr(), style: const TextStyle(fontSize: 13)),
                                          ),
                                        ],
                                        onChanged: (val) {
                                          if (val != null) setState(() => _itemType = val);
                                        },
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _buildFieldLabel('procedure.create.priority'.tr()),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 12),
                                    decoration: BoxDecoration(
                                      border: Border.all(color: WebPalette.neutral300),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: DropdownButtonHideUnderline(
                                      child: DropdownButton<String>(
                                        isExpanded: true,
                                        value: _itemPriority,
                                        items: [
                                          DropdownMenuItem(
                                            value: 'low',
                                            child: Text('procedure.create.priority_low'.tr(), style: const TextStyle(fontSize: 13)),
                                          ),
                                          DropdownMenuItem(
                                            value: 'normal',
                                            child: Text('procedure.create.priority_normal'.tr(), style: const TextStyle(fontSize: 13)),
                                          ),
                                          DropdownMenuItem(
                                            value: 'high',
                                            child: Text('procedure.create.priority_high'.tr(), style: const TextStyle(fontSize: 13)),
                                          ),
                                          DropdownMenuItem(
                                            value: 'urgent',
                                            child: Text('procedure.create.priority_urgent'.tr(), style: const TextStyle(fontSize: 13, color: WebPalette.danger400Xef4444, fontWeight: FontWeight.bold)),
                                          ),
                                        ],
                                        onChanged: (val) {
                                          if (val != null) setState(() => _itemPriority = val);
                                        },
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),

                        // Row: Người phụ trách & Giờ ước lượng
                        Row(
                          children: [
                            Expanded(
                              flex: 3,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _buildFieldLabel('procedure.create.assignee'.tr()),
                                  SearchableDropdownField<ProcedureProjectPerson?>(
                                    value: _selectedAssignee,
                                    items: [null, ..._projectPeople],
                                    hintText: 'procedure.create.assignee_unassigned'.tr(),
                                    itemLabel: (person) => person == null ? 'procedure.create.assignee_unassigned'.tr() : person.displayName,
                                    onChanged: (p) => setState(() => _selectedAssignee = p),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              flex: 2,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _buildFieldLabel('procedure.create.estimate_hours'.tr()),
                                  TextField(
                                    controller: _hoursController,
                                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                    decoration: InputDecoration(
                                      hintText: 'procedure.create.estimate_hours_hint'.tr(),
                                      hintStyle: const TextStyle(fontSize: 13, color: WebPalette.neutral400),
                                      border: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(8),
                                        borderSide: const BorderSide(color: WebPalette.neutral300),
                                      ),
                                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                      ],
                    ],

                    // Người submit
                    _buildFieldLabel('procedure.create.submitter'.tr()),
                    if (_isLoadingSubmitters)
                      const Center(
                        child: Padding(
                          padding: EdgeInsets.all(8.0),
                          child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
                        ),
                      )
                    else ...[
                      SearchableDropdownField<ProcedureSubmitterOption>(
                        value: _selectedSubmitter,
                        items: _submitters,
                        hintText: 'procedure.create.submitter_placeholder'.tr(),
                        itemLabel: (s) => s.name,
                        itemSubtitle: (s) {
                          final inside = _projectMemberIds.contains(s.userId);
                          final tag = _selectedProject != null
                              ? (inside ? '[Trong dự án] ' : '[Ngoài dự án] ')
                              : '';
                          return '$tag${s.hint ?? ''}'.trim();
                        },
                        onChanged: (s) => setState(() => _selectedSubmitter = s),
                      ),
                      if (_cannotAddSubmitter)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            'procedure.create.cannot_add_submitter'.tr(args: {'code': _selectedProject!.code}),
                            style: const TextStyle(fontSize: 12, color: WebPalette.danger400Xef4444),
                          ),
                        )
                      else if (_isSubmitterOutsideProject)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            'procedure.create.outside_project_note'.tr(args: {'code': _selectedProject!.code}),
                            style: const TextStyle(fontSize: 12, color: WebPalette.info700X0284c7),
                          ),
                        ),
                    ],
                    const SizedBox(height: 14),

                    // Thời gian Bắt đầu (Giờ + Ngày)
                    _buildFieldLabel('procedure.create.start_due'.tr()),
                    Row(
                      children: [
                        Expanded(
                          flex: 2,
                          child: _buildTimeBox(_startTime, () => _pickTime(true)),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 3,
                          child: _buildDateBox(_startDate, () => _pickDate(true)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    // Thời gian Kết thúc (Giờ + Ngày)
                    _buildFieldLabel('procedure.create.end_due'.tr()),
                    Row(
                      children: [
                        Expanded(
                          flex: 2,
                          child: _buildTimeBox(_endTime, () => _pickTime(false)),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 3,
                          child: _buildDateBox(_endDate, () => _pickDate(false)),
                        ),
                      ],
                    ),

                    if (_isScheduleInvalid)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          'procedure.create.schedule_error'.tr(),
                          style: const TextStyle(fontSize: 12, color: WebPalette.danger400Xef4444),
                        ),
                      ),

                    if (_errorMessage != null)
                      Container(
                        width: double.infinity,
                        margin: const EdgeInsets.only(top: 14),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        decoration: BoxDecoration(
                          color: WebPalette.danger50Xfef2f2,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: WebPalette.danger100Xfecaca),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Padding(
                              padding: EdgeInsets.only(top: 1),
                              child: Icon(LucideIcons.circleAlert, size: 18, color: WebPalette.danger500),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _errorMessage!,
                                style: const TextStyle(fontSize: 13, color: WebPalette.danger600Xb91c1c, height: 1.3),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),

            const Divider(height: 1, color: WebPalette.neutral100),

            // Footer Actions: Đóng & Tạo đơn
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  OutlinedButton(
                    onPressed: _isSubmitting ? null : () => Navigator.pop(context),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: WebPalette.neutral500,
                      side: const BorderSide(color: WebPalette.neutral300),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                    ),
                    child: Text('procedure.create.btn_close'.tr()),
                  ),
                  const SizedBox(width: 10),
                  ElevatedButton(
                    onPressed: _isSubmitting || _cannotAddSubmitter || _isScheduleInvalid ? null : _submit,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: WebPalette.info500,
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: WebPalette.info300X93c5fd,
                      disabledForegroundColor: Colors.white70,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
                    ),
                    child: _isSubmitting
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : Text(
                            'procedure.create.btn_submit'.tr(),
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTimeBox(TimeOfDay time, VoidCallback onTap) {
    final hour = time.hour.toString().padLeft(2, '0');
    final min = time.minute.toString().padLeft(2, '0');

    return InkWell(
      onTap: _isSubmitting ? null : onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        decoration: BoxDecoration(
          border: Border.all(color: WebPalette.neutral300),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('$hour:$min', style: const TextStyle(fontSize: 13, color: WebPalette.neutral900)),
            const Icon(LucideIcons.clock, size: 16, color: WebPalette.neutral500),
          ],
        ),
      ),
    );
  }

  Widget _buildDateBox(DateTime date, VoidCallback onTap) {
    return InkWell(
      onTap: _isSubmitting ? null : onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        decoration: BoxDecoration(
          border: Border.all(color: WebPalette.neutral300),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(_dateFormat.format(date), style: const TextStyle(fontSize: 13, color: WebPalette.neutral900)),
            const Icon(LucideIcons.calendar, size: 16, color: WebPalette.neutral500),
          ],
        ),
      ),
    );
  }
}
