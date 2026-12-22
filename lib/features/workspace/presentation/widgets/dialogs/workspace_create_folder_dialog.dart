import 'package:flutter/material.dart';
import 'package:power_quality_analysis/shared/utils/search_match.dart';
import '../../../../../core/i18n/app_i18n.dart';
import '../../../domain/models/document_explorer_models.dart';
import '../../../domain/workspace_search.dart';
import '../sheets/workspace_folder_picker_sheet.dart';
import '../../../data/datasources/workspace_remote_datasource.dart';
import '../searchable_dropdown_field.dart';
import '../../../data/models/workspace_models.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Modal tạo thư mục tài liệu mới, đồng bộ 1:1 với Web React
Future<bool> showCreateWorkspaceFolderDialog(
  BuildContext context, {
  required WorkspaceRemoteDataSource remote,
  List<WorkspaceFolderItem> existingFolders = const [],
  List<ProjectItem> projects = const [],
  String? defaultParentId,
  String? defaultParentLabel,
  String? defaultProjectId,
  Future<List<DocFolderHit>> Function(String text)? folderSearch,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) => _CreateWorkspaceFolderDialog(
      remote: remote,
      existingFolders: existingFolders,
      projects: projects,
      defaultParentId: defaultParentId,
      defaultParentLabel: defaultParentLabel,
      defaultProjectId: defaultProjectId,
      folderSearch: folderSearch,
    ),
  );
  return result ?? false;
}

class _CreateWorkspaceFolderDialog extends StatefulWidget {
  final WorkspaceRemoteDataSource remote;
  final List<WorkspaceFolderItem> existingFolders;
  final List<ProjectItem> projects;
  final String? defaultParentId;
  final String? defaultParentLabel;
  final String? defaultProjectId;
  final Future<List<DocFolderHit>> Function(String text)? folderSearch;

  const _CreateWorkspaceFolderDialog({
    required this.remote,
    required this.existingFolders,
    required this.projects,
    this.defaultParentId,
    this.defaultParentLabel,
    this.defaultProjectId,
    this.folderSearch,
  });

  @override
  State<_CreateWorkspaceFolderDialog> createState() => _CreateWorkspaceFolderDialogState();
}

class _CreateWorkspaceFolderDialogState extends State<_CreateWorkspaceFolderDialog> {
  final TextEditingController _nameController = TextEditingController();
  String? _selectedParentId;
  String? _selectedProjectId;
  String? _parentLabel;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _selectedParentId = widget.defaultParentId;
    _selectedProjectId = widget.defaultProjectId;
    _parentLabel = widget.defaultParentLabel;
  }

  /// Chọn thư mục cha bằng tìm kiếm ở máy chủ (không nạp cả cây).
  Future<void> _pickParent() async {
    final search = widget.folderSearch;
    if (search == null) return;
    final pick = await showWorkspaceFolderPickerSheet(
      context,
      search: search,
      title: 'workspace.docs.parent_folder'.tr(),
      rootLabel: 'workspace.docs.folder_root'.tr(),
    );
    if (pick == null || !mounted) return;
    setState(() {
      if (pick.isRoot) {
        _selectedParentId = null;
        _parentLabel = null;
      } else {
        _selectedParentId = pick.id;
        _parentLabel = pick.path;
        if ((pick.projectId ?? '').isNotEmpty) _selectedProjectId = pick.projectId;
      }
    });
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _handleCreate() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Vui lòng nhập tên thư mục'),
          backgroundColor: Colors.orange,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      final res = await widget.remote.createFolderRaw(
        name: name,
        parentId: _selectedParentId,
        projectId: _selectedProjectId,
      );
      if (mounted) {
        if (res != null) {
          Navigator.of(context).pop(true);
        } else {
          setState(() => _isSubmitting = false);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Không thể tạo thư mục. Vui lòng thử lại!'),
              backgroundColor: Colors.red,
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSubmitting = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Lỗi: $e'),
            backgroundColor: Colors.red,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      backgroundColor: Colors.white,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: WebPalette.primary100Xfef3c7,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(LucideIcons.folderPlus, color: WebPalette.warning600Xd97706, size: 22),
                  ),
                  const SizedBox(width: 12),
                  const Text(
                    'Tạo thư mục mới',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: WebPalette.neutral900,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              const Text(
                'Tên thư mục *',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: WebPalette.neutral700),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _nameController,
                autofocus: true,
                style: const TextStyle(fontSize: 13),
                decoration: InputDecoration(
                  hintText: 'Nhập tên thư mục...',
                  hintStyle: const TextStyle(fontSize: 13, color: WebPalette.neutral400),
                  filled: true,
                  fillColor: WebPalette.neutral50,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: const BorderSide(color: WebPalette.neutral300),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: const BorderSide(color: WebPalette.neutral300),
                  ),
                ),
              ),
              if (widget.folderSearch != null) ...[
                const SizedBox(height: 14),
                Text(
                  'workspace.docs.parent_folder'.tr(),
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: WebPalette.neutral700),
                ),
                const SizedBox(height: 6),
                InkWell(
                  key: const ValueKey('create-folder-parent'),
                  onTap: _isSubmitting ? null : _pickParent,
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                    decoration: BoxDecoration(
                      color: WebPalette.neutral50,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: WebPalette.neutral300),
                    ),
                    child: Row(children: [
                      const Icon(LucideIcons.folder, size: 16, color: WebPalette.neutral500),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _parentLabel ?? 'workspace.docs.folder_root'.tr(),
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 13),
                        ),
                      ),
                      const Icon(LucideIcons.search, size: 16, color: WebPalette.neutral500),
                    ]),
                  ),
                ),
              ],
              const SizedBox(height: 14),
              const Text(
                'Dự án (tuỳ chọn)',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: WebPalette.neutral700),
              ),
              const SizedBox(height: 6),
              SearchableDropdownField<ProjectItem>(
                value: (_selectedProjectId != null && _selectedProjectId!.isNotEmpty)
                    ? widget.projects.where((p) => p.id == _selectedProjectId).firstOrNull
                    : null,
                items: [
                  ProjectItem(
                    id: '',
                    name: 'Kho đơn vị (Dùng chung toàn công ty)',
                    code: '',
                    status: '',
                  ),
                  ...widget.projects,
                ],
                hintText: 'Kho đơn vị (Dùng chung toàn công ty)',
                itemLabel: (p) => p.id.isEmpty
                    ? 'Kho đơn vị (Dùng chung toàn công ty)'
                    : (p.code.isNotEmpty ? '${p.code} - ${p.name}' : p.name),
                itemSubtitle: (p) => p.id.isEmpty ? null : (p.typeLabel.isNotEmpty ? p.typeLabel : null),
                searchFields: (p) => [...projectSearchFields(p), if (p.id.isNotEmpty) SearchField(p.typeLabel)],
                maxHeight: 250,
                showClear: true,
                onChanged: (p) {
                  setState(() {
                    _selectedProjectId = p.id.isEmpty ? null : p.id;
                    _selectedParentId = null;
                  });
                },
                onClear: () {
                  setState(() {
                    _selectedProjectId = null;
                    _selectedParentId = null;
                  });
                },
              ),
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  OutlinedButton(
                    onPressed: _isSubmitting ? null : () => Navigator.of(context).pop(false),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                      side: const BorderSide(color: WebPalette.neutral300),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      foregroundColor: WebPalette.neutral600,
                    ),
                    child: const Text('Huỷ', style: TextStyle(fontSize: 13)),
                  ),
                  const SizedBox(width: 10),
                  ElevatedButton(
                    onPressed: _isSubmitting ? null : _handleCreate,
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                      backgroundColor: WebPalette.warning500,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    child: _isSubmitting
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : const Text('Tạo thư mục', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
