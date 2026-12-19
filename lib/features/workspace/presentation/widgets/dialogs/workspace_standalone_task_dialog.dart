import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../../auth/data/models/platform_models.dart';
import '../../../../procedure/data/models/procedure_models.dart';
import '../../../../../core/services/module_business_service.dart';
import '../../../../auth/data/services/platform_service.dart';
import '../../../data/services/workspace_service.dart';
import '../searchable_dropdown_field.dart';
import '../../../../../core/utils/user_resolver.dart';
import '../../../../../core/utils/app_toast.dart';
import '../../../../../shared/widgets/user_avatar.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Giá trị điền sẵn của form "Giao việc" (web `StandaloneTaskPrefill`); chỉ ô khác null mới được điền.
class StandaloneTaskPrefill {
  final String? title;
  final String? description;
  final String? priority;
  final String? assigneeUserId;
  final List<String>? participantUserIds;
  final List<String>? followerUserIds;
  final DateTime? plannedStart;
  final DateTime? dueDate;

  const StandaloneTaskPrefill({
    this.title,
    this.description,
    this.priority,
    this.assigneeUserId,
    this.participantUserIds,
    this.followerUserIds,
    this.plannedStart,
    this.dueDate,
  });
}

/// Hiển thị Modal "Giao việc" (Công việc không thuộc dự án nào)
/// Đồng bộ 1:1 với Web modal giao việc độc lập
/// [prefill] điền sẵn form (Trợ lý Savina); [onTaskCreated] nhận bản ghi `task` server trả về khi tạo xong.
Future<void> showWorkspaceAssignStandaloneTaskModal(
  BuildContext context, {
  required WorkspaceService service,
  required VoidCallback onCreated,
  String? parentId,
  StandaloneTaskPrefill? prefill,
  ValueChanged<Map<String, dynamic>>? onTaskCreated,
}) {
  return showAppModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => _AssignStandaloneTaskSheet(
      service: service,
      onCreated: onCreated,
      parentId: parentId,
      prefill: prefill,
      onTaskCreated: onTaskCreated,
    ),
  );
}

class _AssignStandaloneTaskSheet extends StatefulWidget {
  final WorkspaceService service;
  final VoidCallback onCreated;
  final String? parentId;
  final StandaloneTaskPrefill? prefill;
  final ValueChanged<Map<String, dynamic>>? onTaskCreated;

  const _AssignStandaloneTaskSheet({
    required this.service,
    required this.onCreated,
    this.parentId,
    this.prefill,
    this.onTaskCreated,
  });

  @override
  State<_AssignStandaloneTaskSheet> createState() => _AssignStandaloneTaskSheetState();
}

class _AssignStandaloneTaskSheetState extends State<_AssignStandaloneTaskSheet> {
  final _titleCtrl = TextEditingController();
  final _descCtrl = TextEditingController();

  TenantUser? _selectedAssignee;
  String _selectedPriority = 'normal';
  String _selectedExecutionType = 'manual';

  final List<TenantUser> _participantUsers = [];
  final List<TenantUser> _followerUsers = [];

  List<ProcedureDefinition> _procedureDefinitions = [];
  ProcedureDefinition? _selectedProcedure;
  bool _isLoadingProcedures = false;

  DateTime? _startDate;
  DateTime? _dueDate;

  bool _isLoadingUsers = true;
  List<TenantUser> _allUsers = [];
  bool _isSubmitting = false;
  String? _errorMessage;

  final DateFormat _dateFmt = DateFormat('dd/MM/yyyy');

  @override
  void initState() {
    super.initState();
    final prefill = widget.prefill;
    if (prefill != null) {
      _titleCtrl.text = prefill.title ?? '';
      _descCtrl.text = prefill.description ?? '';
      _selectedPriority = prefill.priority ?? _selectedPriority;
      _startDate = prefill.plannedStart;
      _dueDate = prefill.dueDate;
    }
    _loadTenantUsers();
    _loadProcedureDefinitions();
  }

  /// Người trong bản nháp chỉ chọn được khi có trong danh sách người dùng của tenant (nguồn của ô chọn).
  void _applyPeoplePrefill() {
    final prefill = widget.prefill;
    if (prefill == null) return;
    TenantUser? find(String id) => _allUsers.where((u) => u.id == id).firstOrNull;
    final assigneeId = prefill.assigneeUserId;
    if (assigneeId != null) _selectedAssignee = find(assigneeId);
    for (final id in prefill.participantUserIds ?? const <String>[]) {
      final user = find(id);
      if (user != null) _participantUsers.add(user);
    }
    for (final id in prefill.followerUserIds ?? const <String>[]) {
      final user = find(id);
      if (user != null) _followerUsers.add(user);
    }
  }

  Future<void> _loadProcedureDefinitions() async {
    setState(() => _isLoadingProcedures = true);
    try {
      final ws = await ModuleBusinessService().getProcedureWorkspace();
      if (mounted) {
        setState(() {
          _procedureDefinitions = ws.definitions;
          _isLoadingProcedures = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isLoadingProcedures = false);
      }
    }
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadTenantUsers() async {
    try {
      final users = await PlatformService().getTenantUsers();
      if (mounted) {
        setState(() {
          _allUsers = users;
          _isLoadingUsers = false;
          _applyPeoplePrefill();
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isLoadingUsers = false);
      }
    }
  }

  Future<void> _pickDate({required bool isStart}) async {
    final now = DateTime.now();
    final initial = isStart ? (_startDate ?? now) : (_dueDate ?? _startDate ?? now);
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: WebPalette.primary600Xeab308,
              onPrimary: Colors.black,
              onSurface: WebPalette.neutral900,
            ),
          ),
          child: child!,
        );
      },
    );

    if (picked != null && mounted) {
      setState(() {
        if (isStart) {
          _startDate = picked;
          if (_dueDate != null && _dueDate!.isBefore(picked)) {
            _dueDate = picked;
          }
        } else {
          _dueDate = picked;
        }
      });
    }
  }

  void _openMultiUserPicker({
    required String title,
    required List<TenantUser> currentSelected,
    required ValueChanged<List<TenantUser>> onConfirmed,
  }) {
    final tempSelected = List<TenantUser>.from(currentSelected);
    String query = '';

    showAppModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => StatefulBuilder(
        builder: (context, setSheetState) {
          final filtered = _allUsers.where((u) {
            if (query.isEmpty) return true;
            final q = query.toLowerCase();
            return u.fullName.toLowerCase().contains(q) ||
                u.email.toLowerCase().contains(q);
          }).toList();

          return Container(
            height: MediaQuery.of(context).size.height * 0.7,
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
            ),
            child: Column(
              children: [
                // Top Header
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  child: Row(
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: WebPalette.neutral900,
                        ),
                      ),
                      const Spacer(),
                      IconButton(
                        icon: const Icon(LucideIcons.x, size: 20),
                        onPressed: () => Navigator.pop(sheetCtx),
                      ),
                    ],
                  ),
                ),
                // Search Input
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: TextField(
                    decoration: InputDecoration(
                      prefixIcon: const Icon(LucideIcons.search, size: 18),
                      hintText: 'Tìm người theo tên, email...',
                      hintStyle: const TextStyle(fontSize: 13, color: WebPalette.neutral400),
                      isDense: true,
                      filled: true,
                      fillColor: WebPalette.neutral50,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: const BorderSide(color: WebPalette.neutral200),
                      ),
                    ),
                    onChanged: (val) {
                      setSheetState(() => query = val.trim());
                    },
                  ),
                ),
                const SizedBox(height: 8),
                // List of users with checkbox
                Expanded(
                  child: filtered.isEmpty
                      ? const Center(
                          child: Text(
                            'Không tìm thấy nhân sự phù hợp',
                            style: TextStyle(fontSize: 13, color: WebPalette.neutral500),
                          ),
                        )
                      : ListView.separated(
                          itemCount: filtered.length,
                          separatorBuilder: (_, _) => const Divider(height: 1, indent: 56),
                          itemBuilder: (context, index) {
                            final user = filtered[index];
                            final isChecked = tempSelected.any((u) => u.id == user.id);
                            return CheckboxListTile(
                              value: isChecked,
                              activeColor: WebPalette.primary600Xeab308,
                              checkColor: Colors.black,
                              secondary: UserAvatar(
                                userId: user.id,
                                name: user.fullName,
                                size: 32,
                                background: WebPalette.neutral200,
                                foreground: WebPalette.neutral700,
                                fontSize: 12,
                              ),
                              title: Text(
                                user.fullName,
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                  color: WebPalette.neutral900,
                                ),
                              ),
                              subtitle: Text(
                                user.email,
                                style: const TextStyle(fontSize: 12, color: WebPalette.neutral500),
                              ),
                              onChanged: (checked) {
                                setSheetState(() {
                                  if (checked == true) {
                                    if (!tempSelected.any((u) => u.id == user.id)) {
                                      tempSelected.add(user);
                                    }
                                  } else {
                                    tempSelected.removeWhere((u) => u.id == user.id);
                                  }
                                });
                              },
                            );
                          },
                        ),
                ),
                // Footer
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    border: Border(top: BorderSide(color: WebPalette.neutral200)),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      OutlinedButton(
                        onPressed: () => Navigator.pop(sheetCtx),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: WebPalette.neutral500,
                          side: const BorderSide(color: WebPalette.neutral300),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                        child: const Text('Huỷ'),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton(
                        onPressed: () {
                          Navigator.pop(sheetCtx);
                          onConfirmed(tempSelected);
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: WebPalette.primary600Xeab308,
                          foregroundColor: WebPalette.neutral900,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          elevation: 0,
                        ),
                        child: Text(
                          'Xác nhận (${tempSelected.length})',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _submit() async {
    final title = _titleCtrl.text.trim();
    if (title.isEmpty) {
      setState(() => _errorMessage = 'Vui lòng nhập tên công việc');
      return;
    }

    if (_selectedAssignee == null) {
      setState(() => _errorMessage = 'Vui lòng chọn người phụ trách');
      return;
    }

    if (_selectedExecutionType == 'procedure' && _selectedProcedure == null) {
      setState(() => _errorMessage = 'Vui lòng chọn quy trình áp dụng khi cách thực hiện là Quy trình');
      return;
    }

    setState(() {
      _errorMessage = null;
      _isSubmitting = true;
    });

    try {
      UserResolver.registerUser(_selectedAssignee!.id, _selectedAssignee!.fullName, email: _selectedAssignee!.email);
      for (final u in _participantUsers) {
        UserResolver.registerUser(u.id, u.fullName, email: u.email);
      }
      for (final u in _followerUsers) {
        UserResolver.registerUser(u.id, u.fullName, email: u.email);
      }

      final res = await widget.service.createStandaloneTask(
        title: title,
        description: _descCtrl.text.trim().isNotEmpty ? _descCtrl.text.trim() : null,
        priority: _selectedPriority,
        assigneeUserId: _selectedAssignee!.id,
        plannedStart: _startDate,
        dueDate: _dueDate,
        participantUserIds: _participantUsers.map((u) => u.id).toList(),
        followerUserIds: _followerUsers.map((u) => u.id).toList(),
        executionType: _selectedExecutionType,
        procedureDefinitionId: _selectedExecutionType == 'procedure' ? _selectedProcedure?.id : null,
        parentId: widget.parentId,
      );

      if (mounted) {
        setState(() => _isSubmitting = false);
        if (res.success) {
          final record = widget.service.lastCreated;
          if (record != null) widget.onTaskCreated?.call(record);
          Navigator.pop(context);
          widget.onCreated();
          AppToast.success(context, 'Đã giao việc thành công!');
        } else {
          final err = res.error ?? 'Không thể tạo công việc. Vui lòng thử lại!';
          setState(() {
            _errorMessage = err;
          });
          AppToast.error(context, err);
        }
      }
    } catch (e) {
      if (mounted) {
        final err = 'Đã có lỗi xảy ra: $e';
        setState(() {
          _isSubmitting = false;
          _errorMessage = err;
        });
        AppToast.error(context, err);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.9,
      ),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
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

          // Header: Giao việc - Công việc không thuộc dự án nào
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 4, 12, 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: const [
                      Text(
                        'Giao việc',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: WebPalette.neutral900,
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'Công việc không thuộc dự án nào.',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: WebPalette.neutral500,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(LucideIcons.x, size: 20, color: WebPalette.neutral500),
                  onPressed: () => Navigator.pop(context),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: WebPalette.neutral100),

          // Body Form
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (_errorMessage != null) ...[
                    Container(
                      margin: const EdgeInsets.only(bottom: 14),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: WebPalette.danger50Xfef2f2,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: WebPalette.danger100Xfecaca),
                      ),
                      child: Row(
                        children: [
                          const Icon(LucideIcons.circleAlert, color: WebPalette.danger500, size: 20),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _errorMessage!,
                              style: const TextStyle(color: WebPalette.danger500, fontSize: 12.5),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],

                  // 1. Tên công việc *
                  _buildLabel('Tên công việc', isRequired: true),
                  TextField(
                    controller: _titleCtrl,
                    style: const TextStyle(fontSize: 13.5),
                    decoration: _inputDecoration(
                      hintText: 'Ví dụ: Soạn báo giá cho khách hàng A',
                    ),
                  ),
                  const SizedBox(height: 14),

                  // 2. Mô tả
                  _buildLabel('Mô tả'),
                  TextField(
                    controller: _descCtrl,
                    minLines: 3,
                    maxLines: 4,
                    style: const TextStyle(fontSize: 13.5),
                    decoration: _inputDecoration(
                      hintText: 'Yêu cầu, kết quả cần nộp, lưu ý',
                    ),
                  ),
                  const SizedBox(height: 14),

                  // 3. Row: Người phụ trách * & Mức ưu tiên
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Người phụ trách
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildLabel('Người phụ trách', isRequired: true),
                            _isLoadingUsers
                                ? Container(
                                    height: 42,
                                    decoration: BoxDecoration(
                                      color: WebPalette.neutral50,
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(color: WebPalette.neutral300),
                                    ),
                                    alignment: Alignment.center,
                                    child: const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(strokeWidth: 2),
                                    ),
                                  )
                                : SearchableDropdownField<TenantUser>(
                                    value: _selectedAssignee,
                                    items: _allUsers,
                                    hintText: 'Chọn người',
                                    icon: LucideIcons.search,
                                    itemLabel: (u) => u.fullName,
                                    itemSubtitle: (u) => u.email,
                                    onChanged: (u) {
                                      setState(() => _selectedAssignee = u);
                                    },
                                    onClear: () {
                                      setState(() => _selectedAssignee = null);
                                    },
                                  ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      // Mức ưu tiên
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildLabel('Mức ưu tiên'),
                            DropdownButtonFormField<String>(
                              initialValue: _selectedPriority,
                              isDense: true,
                              style: const TextStyle(fontSize: 12.5, color: WebPalette.neutral900),
                              decoration: _inputDecoration(),
                              icon: const Icon(LucideIcons.chevronDown, size: 16, color: WebPalette.neutral500),
                              items: const [
                                DropdownMenuItem(value: 'low', child: Text('Thấp')),
                                DropdownMenuItem(value: 'normal', child: Text('Bình thường')),
                                DropdownMenuItem(value: 'high', child: Text('Cao')),
                                DropdownMenuItem(value: 'urgent', child: Text('Khẩn cấp')),
                              ],
                              onChanged: (val) {
                                if (val != null) setState(() => _selectedPriority = val);
                              },
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),

                  // 4. Cách thực hiện
                  _buildLabel('Cách thực hiện'),
                  DropdownButtonFormField<String>(
                    initialValue: _selectedExecutionType,
                    isDense: true,
                    style: const TextStyle(fontSize: 12.5, color: WebPalette.neutral900),
                    decoration: _inputDecoration(),
                    icon: const Icon(LucideIcons.chevronDown, size: 16, color: WebPalette.neutral500),
                    items: const [
                      DropdownMenuItem(value: 'manual', child: Text('Thủ công')),
                      DropdownMenuItem(value: 'procedure', child: Text('Quy trình')),
                    ],
                    onChanged: (val) {
                      if (val != null) {
                        setState(() {
                          _selectedExecutionType = val;
                          if (val != 'procedure') {
                            _selectedProcedure = null;
                          }
                        });
                      }
                    },
                  ),
                  if (_selectedExecutionType == 'procedure') ...[
                    const SizedBox(height: 14),
                    _buildLabel('Quy trình áp dụng', isRequired: true),
                    _isLoadingProcedures
                        ? Container(
                            height: 42,
                            decoration: BoxDecoration(
                              color: WebPalette.neutral50,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: WebPalette.neutral300),
                            ),
                            alignment: Alignment.center,
                            child: const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                          )
                        : SearchableDropdownField<ProcedureDefinition>(
                            value: _selectedProcedure,
                            items: _procedureDefinitions,
                            hintText: 'Chọn quy trình áp dụng...',
                            icon: LucideIcons.network,
                            itemLabel: (p) => p.name,
                            itemSubtitle: (p) => p.code,
                            onChanged: (p) {
                              setState(() => _selectedProcedure = p);
                            },
                            onClear: () {
                              setState(() => _selectedProcedure = null);
                            },
                          ),
                  ],
                  const SizedBox(height: 14),

                  // 5. Người cùng thực hiện
                  _buildLabel('Người cùng thực hiện'),
                  _buildMultiSelectBox(
                    placeholder: 'Tìm người trong tổ chức',
                    selectedUsers: _participantUsers,
                    onTap: () {
                      _openMultiUserPicker(
                        title: 'Chọn người cùng thực hiện',
                        currentSelected: _participantUsers,
                        onConfirmed: (users) {
                          setState(() {
                            _participantUsers.clear();
                            _participantUsers.addAll(users);
                          });
                        },
                      );
                    },
                    onRemove: (user) {
                      setState(() => _participantUsers.removeWhere((u) => u.id == user.id));
                    },
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Cùng làm và được gửi duyệt như người phụ trách.',
                    style: TextStyle(fontSize: 11.5, color: WebPalette.neutral500),
                  ),
                  const SizedBox(height: 14),

                  // 6. Người theo dõi
                  _buildLabel('Người theo dõi'),
                  _buildMultiSelectBox(
                    placeholder: 'Tìm người trong tổ chức',
                    selectedUsers: _followerUsers,
                    onTap: () {
                      _openMultiUserPicker(
                        title: 'Chọn người theo dõi',
                        currentSelected: _followerUsers,
                        onConfirmed: (users) {
                          setState(() {
                            _followerUsers.clear();
                            _followerUsers.addAll(users);
                          });
                        },
                      );
                    },
                    onRemove: (user) {
                      setState(() => _followerUsers.removeWhere((u) => u.id == user.id));
                    },
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Chỉ xem và nhận thông báo khi việc hoàn thành.',
                    style: TextStyle(fontSize: 11.5, color: WebPalette.neutral500),
                  ),
                  const SizedBox(height: 14),

                  // 7. Row: Ngày bắt đầu & Hạn hoàn thành
                  Row(
                    children: [
                      // Ngày bắt đầu
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildLabel('Ngày bắt đầu'),
                            InkWell(
                              onTap: () => _pickDate(isStart: true),
                              borderRadius: BorderRadius.circular(6),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: WebPalette.neutral300),
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        _startDate != null ? _dateFmt.format(_startDate!) : 'dd/mm/yyyy',
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          color: _startDate != null ? WebPalette.neutral900 : WebPalette.neutral400,
                                        ),
                                      ),
                                    ),
                                    const Icon(LucideIcons.calendar, size: 15, color: WebPalette.neutral400),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      // Hạn hoàn thành
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildLabel('Hạn hoàn thành'),
                            InkWell(
                              onTap: () => _pickDate(isStart: false),
                              borderRadius: BorderRadius.circular(6),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: WebPalette.neutral300),
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        _dueDate != null ? _dateFmt.format(_dueDate!) : 'dd/mm/yyyy',
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          color: _dueDate != null ? WebPalette.neutral900 : WebPalette.neutral400,
                                        ),
                                      ),
                                    ),
                                    const Icon(LucideIcons.calendar, size: 15, color: WebPalette.neutral400),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          // Error Alert Banner inside Modal (luôn hiển thị rõ ràng ngay trên nút bấm)
          if (_errorMessage != null)
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: WebPalette.danger50Xfef2f2,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: WebPalette.danger200Xfca5a5),
              ),
              child: Row(
                children: [
                  const Icon(LucideIcons.circleAlert, size: 18, color: WebPalette.danger500),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _errorMessage!,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: WebPalette.danger600Xb91c1c,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  InkWell(
                    onTap: () => setState(() => _errorMessage = null),
                    child: const Icon(LucideIcons.x, size: 16, color: WebPalette.danger600Xb91c1c),
                  ),
                ],
              ),
            ),

          // Footer Action Buttons
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(top: BorderSide(color: WebPalette.neutral100)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                OutlinedButton(
                  onPressed: _isSubmitting ? null : () => Navigator.pop(context),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: WebPalette.neutral500,
                    side: const BorderSide(color: WebPalette.neutral300),
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                  ),
                  child: const Text('Huỷ', style: TextStyle(fontSize: 13)),
                ),
                const SizedBox(width: 10),
                ElevatedButton(
                  onPressed: _isSubmitting ? null : _submit,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: WebPalette.primary600Xeab308,
                    foregroundColor: WebPalette.neutral900,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 10),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                  ),
                  child: _isSubmitting
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black),
                        )
                      : const Text(
                          'Giao việc',
                          style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                        ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLabel(String text, {bool isRequired = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: RichText(
        text: TextSpan(
          text: text,
          style: const TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: WebPalette.neutral700,
          ),
          children: [
            if (isRequired)
              const TextSpan(
                text: ' *',
                style: TextStyle(color: WebPalette.danger400Xef4444),
              ),
          ],
        ),
      ),
    );
  }

  InputDecoration _inputDecoration({String? hintText}) {
    return InputDecoration(
      hintText: hintText,
      hintStyle: const TextStyle(fontSize: 12.5, color: WebPalette.neutral400),
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      filled: true,
      fillColor: Colors.white,
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(6),
        borderSide: const BorderSide(color: WebPalette.neutral300),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(6),
        borderSide: const BorderSide(color: WebPalette.info500, width: 1.5),
      ),
    );
  }

  Widget _buildMultiSelectBox({
    required String placeholder,
    required List<TenantUser> selectedUsers,
    required VoidCallback onTap,
    required ValueChanged<TenantUser> onRemove,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: WebPalette.neutral300),
        ),
        child: selectedUsers.isEmpty
            ? Text(
                placeholder,
                style: const TextStyle(fontSize: 12.5, color: WebPalette.neutral400),
              )
            : Wrap(
                spacing: 6,
                runSpacing: 6,
                children: selectedUsers.map((u) {
                  return Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: WebPalette.neutral100,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: WebPalette.neutral200),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        UserAvatar(
                          userId: u.id,
                          name: u.fullName,
                          size: 18,
                          background: WebPalette.neutral300,
                          foreground: WebPalette.neutral800,
                          fontSize: 9,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          u.fullName,
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: WebPalette.neutral800),
                        ),
                        const SizedBox(width: 4),
                        InkWell(
                          onTap: () => onRemove(u),
                          child: const Icon(LucideIcons.x, size: 13, color: WebPalette.neutral500),
                        ),
                      ],
                    ),
                  );
                }).toList(),
              ),
      ),
    );
  }
}
