import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';
import 'package:flutter/material.dart';
import '../../../../../core/i18n/app_i18n.dart';
import '../../utils/project_access_extension.dart';
import '../../../data/models/workspace_models.dart';
import '../../../data/services/workspace_service.dart';
import '../../../data/datasources/workspace_project_roles_api.dart';
import '../../../../../core/utils/user_resolver.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

void showWorkspaceProjectMembersSheet(
  BuildContext context, {
  required ProjectItem project,
  required WorkspaceService service,
  required List<ProjectMemberItem> initialMembers,
  required VoidCallback onMembersUpdated,
  ProjectAccess? access,
}) {
  showAppModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => WorkspaceProjectMembersSheet(
      project: project,
      service: service,
      initialMembers: initialMembers,
      onMembersUpdated: onMembersUpdated,
      access: access ?? project.access,
    ),
  );
}

class WorkspaceProjectMembersSheet extends StatefulWidget {
  final ProjectItem project;
  final WorkspaceService service;
  final List<ProjectMemberItem> initialMembers;
  final VoidCallback onMembersUpdated;

  /// Quyền trong dự án: sửa danh sách cần `project.manage_members`, trao chủ nhiệm cần canOwn (như web).
  final ProjectAccess? access;

  const WorkspaceProjectMembersSheet({
    super.key,
    required this.project,
    required this.service,
    required this.initialMembers,
    required this.onMembersUpdated,
    this.access,
  });

  @override
  State<WorkspaceProjectMembersSheet> createState() => _WorkspaceProjectMembersSheetState();
}

class _WorkspaceProjectMembersSheetState extends State<WorkspaceProjectMembersSheet> {
  bool _isLoadingDirectory = false;
  bool _isSaving = false;
  String? _errorMessage;

  List<ProjectMemberItem> _members = [];
  final Map<String, WorkspaceDirectoryPerson> _directoryMap = {};
  final Map<String, WorkspaceDirectoryPerson> _directoryByNameOrEmail = {};
  List<WorkspaceDirectoryPerson> _allDirectoryPeople = [];

  // Search in "Thêm người"
  final TextEditingController _searchCtrl = TextEditingController();
  String _addSearchQuery = '';

  /// Vai trò dự án do tenant định nghĩa (web `useProjectRoles`); rỗng thì dùng 4 vai mặc định.
  List<ProjectRoleDefinition> _roles = const [];

  bool _hasRole(String key) => _roles.any((r) => r.key == key);

  @override
  void initState() {
    super.initState();
    _initMembersList();
    _loadDirectory();
    WorkspaceProjectRolesApi().list().then((roles) {
      if (mounted) setState(() => _roles = roles);
    });
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  bool get _canEdit => widget.access?.canManageMembers ?? true;
  bool get _canTransferOwner => widget.access?.canOwn ?? true;

  // Chỉ thành viên thật của dự án (GET /projects/{id}/members); không ghép người được giao việc,
  // vì lưu (PUT cả danh sách) sẽ âm thầm thêm họ vào dự án.
  void _initMembersList() {
    final Map<String, ProjectMemberItem> memberMap = {};
    for (final m in widget.initialMembers) {
      if (m.userId.isNotEmpty) {
        memberMap[m.userId] = m;
      }
    }
    _members = memberMap.values.toList();
  }

  Future<void> _loadDirectory() async {
    setState(() => _isLoadingDirectory = true);
    try {
      final res = await widget.service.getDirectory();
      if (res != null && mounted) {
        setState(() {
          _allDirectoryPeople = res.people;
          for (final p in res.people) {
            _directoryMap[p.userId] = p;
            if (p.email != null && p.email!.isNotEmpty) {
              _directoryByNameOrEmail[p.email!.toLowerCase()] = p;
            }
            if (p.displayName.isNotEmpty) {
              _directoryByNameOrEmail[p.displayName.trim().toLowerCase()] = p;
            }
            UserResolver.registerUser(p.userId, p.displayName, email: p.email);
          }

          // Reconcile any existing members whose userId might have been from HRM instead of Workspace Directory
          for (int i = 0; i < _members.length; i++) {
            final m = _members[i];
            if (!_directoryMap.containsKey(m.userId)) {
              WorkspaceDirectoryPerson? matched;
              if (m.email != null && m.email!.isNotEmpty) {
                matched = _directoryByNameOrEmail[m.email!.toLowerCase()];
              }
              if (matched == null && m.fullName != null && m.fullName!.isNotEmpty) {
                matched = _directoryByNameOrEmail[m.fullName!.trim().toLowerCase()];
              }
              if (matched != null) {
                _members[i] = ProjectMemberItem(
                  userId: matched.userId,
                  fullName: matched.displayName,
                  email: matched.email ?? m.email,
                  role: m.role,
                );
              }
            }
          }
        });
      }
    } catch (e) {
      debugPrint('[WorkspaceProjectMembersSheet] loadDirectory error: $e');
    } finally {
      if (mounted) setState(() => _isLoadingDirectory = false);
    }
  }

  String _formatMemberSubtitle(ProjectMemberItem m) {
    WorkspaceDirectoryPerson? person = _directoryMap[m.userId];
    if (person == null && m.email != null && m.email!.isNotEmpty) {
      person = _directoryByNameOrEmail[m.email!.toLowerCase()];
    }
    if (person == null && m.fullName != null && m.fullName!.isNotEmpty) {
      person = _directoryByNameOrEmail[m.fullName!.trim().toLowerCase()];
    }

    if (person != null) {
      return person.subtitle;
    }

    final name = m.fullName != null && m.fullName!.isNotEmpty && m.fullName != '—'
        ? m.fullName!
        : UserResolver.resolveName(m.userId);
    if (m.email != null && m.email!.isNotEmpty) {
      return '$name · ${m.email}';
    }
    return name;
  }

  List<Map<String, String>> _buildMembersPayload(List<ProjectMemberItem> list) {
    final Map<String, String> userRoleMap = {};
    String? ownerUserId;

    for (final m in list) {
      if (m.userId.isEmpty) continue;

      // Re-verify that the userId is from directory
      String validUserId = m.userId;
      if (!_directoryMap.containsKey(validUserId)) {
        WorkspaceDirectoryPerson? matched;
        if (m.email != null && m.email!.isNotEmpty) {
          matched = _directoryByNameOrEmail[m.email!.toLowerCase()];
        }
        if (matched == null && m.fullName != null && m.fullName!.isNotEmpty) {
          matched = _directoryByNameOrEmail[m.fullName!.trim().toLowerCase()];
        }
        if (matched != null) {
          validUserId = matched.userId;
        }
      }

      // Vai tuỳ tenant giữ nguyên khoá; chỉ đổi khoá cũ `technician`/`pm` khi tenant không có vai đó.
      String apiRole = _hasRole(m.role) ? m.role : m.role.toLowerCase();
      if (apiRole == 'technician' && !_hasRole('technician')) apiRole = 'member';
      if (apiRole == 'pm' && !_hasRole('pm')) apiRole = 'manager';
      if (apiRole == 'owner') {
        ownerUserId = validUserId;
      }
      userRoleMap[validUserId] = apiRole;
    }

    // Backend rule #16: Danh sách phải có ĐÚNG MỘT người vai owner
    if (ownerUserId == null && userRoleMap.isNotEmpty) {
      ownerUserId = userRoleMap.keys.first;
      userRoleMap[ownerUserId] = 'owner';
    }

    return userRoleMap.entries.map((e) {
      return <String, String>{
        'userId': e.key,
        'role': e.value,
      };
    }).toList();
  }

  void _onSelectPersonToAdd(WorkspaceDirectoryPerson person) {
    if (_members.any((m) => m.userId == person.userId)) {
      setState(() {
        _errorMessage = '${person.displayName} đã có trong danh sách thành viên!';
      });
      return;
    }

    setState(() {
      _errorMessage = null;
      _members.add(ProjectMemberItem(
        userId: person.userId,
        fullName: person.displayName,
        email: person.email ?? '',
        role: 'member',
      ));
      _searchCtrl.clear();
      _addSearchQuery = '';
    });
  }

  void _onUpdateRole(ProjectMemberItem member, String newRole) {
    setState(() {
      _errorMessage = null;
      if (newRole == 'owner') {
        for (int i = 0; i < _members.length; i++) {
          if (_members[i].role.toLowerCase() == 'owner' && _members[i].userId != member.userId) {
            _members[i] = ProjectMemberItem(
              userId: _members[i].userId,
              fullName: _members[i].fullName,
              email: _members[i].email,
              role: 'manager',
            );
          }
        }
      }

      final idx = _members.indexWhere((m) => m.userId == member.userId);
      if (idx != -1) {
        _members[idx] = ProjectMemberItem(
          userId: member.userId,
          fullName: member.fullName,
          email: member.email,
          role: newRole,
        );
      }
    });
  }

  void _onRemoveMember(ProjectMemberItem member) {
    if (member.role.toLowerCase() == 'owner') {
      setState(() {
        _errorMessage = 'Không thể xoá Chủ nhiệm khỏi dự án';
      });
      return;
    }

    setState(() {
      _errorMessage = null;
      _members.removeWhere((m) => m.userId == member.userId);
    });
  }

  Future<void> _saveAllMembers() async {
    if (_members.isEmpty) {
      setState(() {
        _errorMessage = 'Dự án phải có ít nhất 1 thành viên';
      });
      return;
    }

    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });

    final payload = _buildMembersPayload(_members);
    debugPrint('[WorkspaceProjectMembersSheet] PUT /projects/${widget.project.id}/members: $payload');

    final result = await widget.service.setProjectMembersWithResult(widget.project.id, payload);

    if (mounted) {
      setState(() => _isSaving = false);
      if (result.success) {
        widget.onMembersUpdated();
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Lưu danh sách thành viên dự án thành công!')),
        );
      } else {
        setState(() {
          _errorMessage = result.errorMessage ?? 'Không thể lưu danh sách thành viên lên máy chủ!';
        });
      }
    }
  }

  String _getRoleLabel(String role) {
    if (_hasRole(role)) return WorkspaceProjectRolesApi.labelOf(role, _roles);
    if (_roles.isNotEmpty && !const ['pm', 'technician'].contains(role.toLowerCase())) {
      return WorkspaceProjectRolesApi.labelOf(role.toLowerCase(), _roles);
    }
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

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    // Filter available people for "Thêm người"
    final currentMemberIds = _members.map((m) => m.userId).toSet();
    final matchingPeople = _addSearchQuery.isEmpty
        ? <WorkspaceDirectoryPerson>[]
        : _allDirectoryPeople.where((p) {
            if (currentMemberIds.contains(p.userId)) return false;
            final q = _addSearchQuery.toLowerCase();
            final matchesName = p.displayName.toLowerCase().contains(q);
            final matchesEmail = p.email != null && p.email!.toLowerCase().contains(q);
            final matchesPosition = p.positionName != null && p.positionName!.toLowerCase().contains(q);
            final matchesUnit = p.unitNames.any((u) => u.toLowerCase().contains(q));
            return matchesName || matchesEmail || matchesPosition || matchesUnit;
          }).take(6).toList();

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.9,
      ),
      padding: EdgeInsets.only(bottom: bottomInset),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Handle Bar
            const SizedBox(height: 10),
            Center(
              child: Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: WebPalette.neutral300,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),

            // Header matching Web: Title + Subtitle count + Close Button
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 16, 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Thành viên dự án',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: WebPalette.neutral900,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${_members.length} thành viên',
                          style: const TextStyle(
                            fontSize: 13,
                            color: WebPalette.neutral500,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(LucideIcons.x, size: 22, color: WebPalette.neutral500),
                    onPressed: () => Navigator.pop(context),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: WebPalette.neutral200),

            // Error banner inside modal (visible directly to user)
            if (_errorMessage != null) ...[
              Container(
                margin: const EdgeInsets.fromLTRB(20, 10, 20, 0),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: WebPalette.danger50Xfef2f2,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: WebPalette.danger200Xfca5a5),
                ),
                child: Row(
                  children: [
                    const Icon(LucideIcons.circleAlert, size: 20, color: WebPalette.danger500),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _errorMessage!,
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: WebPalette.danger700X991b1b,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(LucideIcons.x, size: 16, color: WebPalette.danger700X991b1b),
                      onPressed: () => setState(() => _errorMessage = null),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                    ),
                  ],
                ),
              ),
            ],

            // Content Area (Members list + Add Section)
            Expanded(
              child: _isLoadingDirectory && _members.isEmpty
                  ? const Center(child: CircularProgressIndicator(color: WebPalette.primary600Xeab308))
                  : ListView(
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                      children: [
                        // Members rows
                        for (int i = 0; i < _members.length; i++) ...[
                          _buildMemberRow(_members[i]),
                          if (i < _members.length - 1)
                            const Divider(height: 14, color: WebPalette.neutral100),
                        ],

                        const SizedBox(height: 24),

                        // Section: "Thêm người" matching Web 1:1
                        if (_canEdit) ...[
                          const Text(
                            'Thêm người',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: WebPalette.neutral900,
                            ),
                          ),
                          const SizedBox(height: 8),

                          // Search box
                          TextField(
                            controller: _searchCtrl,
                            onChanged: (val) => setState(() => _addSearchQuery = val.trim()),
                            decoration: InputDecoration(
                              hintText: 'Tìm theo tên, email hoặc đơn vị',
                              hintStyle: const TextStyle(fontSize: 13, color: WebPalette.neutral400),
                              prefixIcon: const Icon(LucideIcons.search, size: 18, color: WebPalette.neutral400),
                              suffixIcon: _addSearchQuery.isNotEmpty
                                  ? IconButton(
                                      icon: const Icon(LucideIcons.x, size: 16, color: WebPalette.neutral400),
                                      onPressed: () {
                                        _searchCtrl.clear();
                                        setState(() => _addSearchQuery = '');
                                      },
                                    )
                                  : null,
                              isDense: true,
                              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(8),
                                borderSide: const BorderSide(color: WebPalette.neutral300),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(8),
                                borderSide: const BorderSide(color: WebPalette.neutral300),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(8),
                                borderSide: const BorderSide(color: WebPalette.primary600Xeab308, width: 1.5),
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),

                          // Helper text matching Web 1:1
                          const Text(
                            'Người vừa chọn hiện thành một dòng bên trên; chọn vai trò ngay tại dòng đó.',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: WebPalette.neutral500,
                              fontStyle: FontStyle.italic,
                            ),
                          ),

                          // Suggestion list from Workspace Directory
                          if (matchingPeople.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Container(
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: WebPalette.neutral200),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.05),
                                    blurRadius: 8,
                                    offset: const Offset(0, 3),
                                  ),
                                ],
                              ),
                              child: Column(
                                children: matchingPeople.map((person) {
                                  return InkWell(
                                    onTap: () => _onSelectPersonToAdd(person),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                      child: Row(
                                        children: [
                                          const Icon(LucideIcons.userPlus, size: 16, color: WebPalette.primary600Xeab308),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Text(
                                              person.subtitle,
                                              style: const TextStyle(fontSize: 12.5, color: WebPalette.neutral900),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                }).toList(),
                              ),
                            ),
                          ],
                        ],

                        const SizedBox(height: 30),
                      ],
                    ),
            ),

            // Bottom Actions Footer: [Huỷ] and [Lưu] (matching Web 1:1)
            const Divider(height: 1, color: WebPalette.neutral200),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  OutlinedButton(
                    onPressed: () => Navigator.pop(context),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: WebPalette.neutral900,
                      side: const BorderSide(color: WebPalette.neutral300),
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    child: const Text('Huỷ', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                  ),
                  if (_canEdit) const SizedBox(width: 12),
                  if (_canEdit)
                    ElevatedButton(
                      onPressed: _isSaving ? null : _saveAllMembers,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: WebPalette.primary600Xeab308,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      child: _isSaving
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : const Text(
                              'Lưu',
                              style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Colors.white),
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

  // Row matching Web 1:1: Full Name · Position · Department + Role Dropdown + Trash Icon
  Widget _buildMemberRow(ProjectMemberItem member) {
    final title = _formatMemberSubtitle(member);
    final currentRoleLabel = _getRoleLabel(member.role);
    final isOwner = member.role.toLowerCase() == 'owner';

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Name and Department text on the left
          Expanded(
            child: Text(
              title,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: WebPalette.neutral800,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 8),

          if (!_canEdit)
            Text(currentRoleLabel, style: const TextStyle(fontSize: 12, color: WebPalette.neutral600))
          else if (isOwner && !_canTransferOwner)
            Tooltip(
              message: 'workspace.members.owner_locked'.tr(),
              child: Text(currentRoleLabel, style: const TextStyle(fontSize: 12, color: WebPalette.neutral600)),
            )
          else
            // Dropdown matching Web: [ 🔍 Role ▾ ]
            PopupMenuButton<String>(
              onSelected: (newRole) => _onUpdateRole(member, newRole),
              itemBuilder: (ctx) => _roles.isNotEmpty
                  ? [
                      for (final r in _roles)
                        if (r.key != 'owner' || _canTransferOwner || isOwner)
                          _buildRoleMenuItem(r.key, r.name.isNotEmpty ? r.name : r.key, member.role == r.key),
                    ]
                  : [
                if (_canTransferOwner || isOwner)
                  _buildRoleMenuItem('owner', 'Chủ nhiệm', isOwner),
                _buildRoleMenuItem('manager', 'Quản lý', member.role.toLowerCase() == 'manager' || member.role.toLowerCase() == 'pm'),
                _buildRoleMenuItem('member', 'Thành viên', member.role.toLowerCase() == 'member' || member.role.toLowerCase() == 'technician'),
                _buildRoleMenuItem('viewer', 'Người xem', member.role.toLowerCase() == 'viewer'),
              ],
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: WebPalette.neutral300),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(LucideIcons.search, size: 14, color: WebPalette.neutral400),
                    const SizedBox(width: 4),
                    Text(
                      currentRoleLabel,
                      style: const TextStyle(
                        fontSize: 12,
                        color: WebPalette.neutral900,
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Icon(LucideIcons.chevronDown, size: 16, color: WebPalette.neutral500),
                  ],
                ),
              ),
            ),
          const SizedBox(width: 4),

          // Trash icon
          if (_canEdit)
            IconButton(
              icon: const Icon(LucideIcons.trash2, size: 20, color: WebPalette.neutral400),
              onPressed: () => _onRemoveMember(member),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(),
              tooltip: 'Xoá thành viên',
            ),
        ],
      ),
    );
  }

  PopupMenuItem<String> _buildRoleMenuItem(String roleValue, String label, bool isSelected) {
    return PopupMenuItem<String>(
      value: roleValue,
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                color: isSelected ? WebPalette.primary600Xeab308 : WebPalette.neutral900,
              ),
            ),
          ),
          if (isSelected)
            const Icon(LucideIcons.check, size: 16, color: WebPalette.primary600Xeab308),
        ],
      ),
    );
  }
}
