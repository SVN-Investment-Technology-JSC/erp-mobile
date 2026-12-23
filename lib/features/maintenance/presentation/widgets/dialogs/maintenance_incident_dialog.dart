import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import '../../../../workspace/presentation/widgets/searchable_dropdown_field.dart';
import '../../../../inventory/data/models/inventory_models.dart';
import '../../../../procedure/data/models/procedure_models.dart';
import '../../../../../core/i18n/app_i18n.dart';
import '../../../data/services/maintenance_incident_api.dart';
import '../../../data/services/maintenance_occurrence_api.dart';
import '../../../../../core/services/module_business_service.dart';
import '../../../../../core/utils/user_resolver.dart';
import '../../../../auth/presentation/providers/auth_provider.dart';
import '../../../../../core/theme/text_scale.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Giá trị điền sẵn của form "Tạo sự cố" (web `IncidentFormValues`); chỉ ô khác null mới được điền.
/// Mã thiết bị, quy trình, người phụ trách không có trong danh mục đang hiện thì bỏ qua, để người dùng tự chọn.
class MaintenanceIncidentPrefill {
  final String? assetCode;
  final String? title;
  final String? description;

  /// `High` | `Normal` | `Low`.
  final String? priority;
  final String? procedureDefinitionId;
  final String? assigneeId;

  const MaintenanceIncidentPrefill({
    this.assetCode,
    this.title,
    this.description,
    this.priority,
    this.procedureDefinitionId,
    this.assigneeId,
  });
}

/// Mức ưu tiên của sự cố (web `MaintenancePriority`): có Khẩn cấp (dừng máy, cần người ngay) như form sự cố web.
const _incidentPriorities = ['Emergency', 'High', 'Normal', 'Low'];

class MaintenanceIncidentDialog extends StatefulWidget {
  final String? initialAssetCode;
  final MaintenanceIncidentPrefill? prefill;

  /// Nhận phiếu vừa tạo (`MaintenanceOccurrence`) — Trợ lý Savina báo kết quả.
  final ValueChanged<Map<String, dynamic>>? onCreated;

  const MaintenanceIncidentDialog({super.key, this.initialAssetCode, this.prefill, this.onCreated});

  @override
  State<MaintenanceIncidentDialog> createState() => _MaintenanceIncidentDialogState();
}

class _MaintenanceIncidentDialogState extends State<MaintenanceIncidentDialog> {
  final _formKey = GlobalKey<FormState>();
  final ModuleBusinessService _service = ModuleBusinessService();
  final MaintenanceIncidentApi _incidentApi = MaintenanceIncidentApi();

  // Selected values
  String? _selectedAssetCode;
  String _selectedPriority = 'High';
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _descController = TextEditingController();

  String? _selectedEmployeeId;
  String? _selectedProcedureId;

  // Data lists
  List<AssetItem> _assets = [];
  List<Map<String, String>> _employees = [];
  List<ProcedureDefinition> _procedures = [];
  final List<PlatformFile> _selectedFiles = [];

  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _selectedAssetCode = widget.initialAssetCode;
    final prefill = widget.prefill;
    if (prefill != null) {
      _titleController.text = prefill.title ?? '';
      _descController.text = prefill.description ?? '';
      final priority = prefill.priority;
      if (priority != null && _incidentPriorities.contains(priority)) _selectedPriority = priority;
    }
    _loadInitialData();
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descController.dispose();
    super.dispose();
  }

  Future<void> _loadInitialData() async {
    // 1. Populate employees from cache first
    _populateEmployeesFromCache();

    try {
      final results = await Future.wait([
        _service.getAssets(),
        _service.getProcedureWorkspace(),
        _incidentApi.members(),
      ]);

      if (mounted) {
        final assets = results[0] as List<AssetItem>;
        final procWs = results[1] as ProcedureWorkspaceData;
        final members = results[2] as List<MaintenanceMember>;

        // Merge employees: người phụ trách là `userId` của tenant (web `members[]` của organization-context).
        final employeeMapList = List<Map<String, String>>.from(_employees);
        final indexById = {for (int i = 0; i < employeeMapList.length; i++) employeeMapList[i]['id']!: i};

        for (final member in members) {
          _addOrUpdatePerson(employeeMapList, indexById, member.userId, member.displayName);
        }

        setState(() {
          _assets = assets;
          _procedures = procWs.definitions.where((d) => d.status == 'published').toList();
          _employees = employeeMapList;
          _applyListPrefill(members.map((m) => m.userId).toList());
        });
      }
    } catch (_) {
      // Load failure: keep the current (empty) option lists.
    }
  }

  /// Web `incidentDraftToFormValues`: thiết bị so mã không phân biệt hoa thường, quy trình phải đang công bố,
  /// người phụ trách phải có trong danh bạ (danh bạ rỗng thì giữ nguyên mã).
  void _applyListPrefill(List<String> memberIds) {
    final prefill = widget.prefill;
    if (prefill == null) return;
    final assetCode = prefill.assetCode?.toLowerCase();
    if (assetCode != null) {
      final asset = _assets.where((a) => a.code.toLowerCase() == assetCode).firstOrNull;
      if (asset != null) _selectedAssetCode = asset.code;
    }
    final procedureId = prefill.procedureDefinitionId;
    if (procedureId != null && _procedures.any((p) => p.id == procedureId)) _selectedProcedureId = procedureId;
    final assigneeId = prefill.assigneeId;
    if (assigneeId != null &&
        (memberIds.isEmpty || memberIds.contains(assigneeId)) &&
        _employees.any((e) => e['id'] == assigneeId)) {
      _selectedEmployeeId = assigneeId;
    }
  }

  void _populateEmployeesFromCache() {
    final list = <Map<String, String>>[];
    final indexById = <String, int>{};

    final auth = AuthProvider.instance;
    if (auth?.userId != null && auth?.fullName != null) {
      _addOrUpdatePerson(list, indexById, auth!.userId!, auth.fullName!);
    }

    for (final entry in UserResolver.allUserDisplayNames.entries) {
      _addOrUpdatePerson(list, indexById, entry.key, entry.value);
    }

    if (list.isNotEmpty) {
      _employees = list;
    }
  }

  void _addOrUpdatePerson(
    List<Map<String, String>> targetList,
    Map<String, int> indexById,
    String id,
    String name, {
    String? position,
    String? department,
  }) {
    final cleanId = id.trim();
    var cleanName = name.trim();
    if (cleanId.isEmpty || cleanName.isEmpty) return;

    final parenIdx = cleanName.indexOf('(');
    if (parenIdx > 0) {
      cleanName = cleanName.substring(0, parenIdx).trim();
    }
    if (cleanName.contains('@')) {
      cleanName = cleanName.split('@').first.trim();
    }

    final pos = position?.trim() ?? '';
    final dept = department?.trim() ?? '';
    String sub = '';
    if (pos.isNotEmpty && dept.isNotEmpty) {
      sub = '$pos • $dept';
    } else if (pos.isNotEmpty) {
      sub = pos;
    } else if (dept.isNotEmpty) {
      sub = dept;
    }

    if (indexById.containsKey(cleanId)) {
      final idx = indexById[cleanId]!;
      if (sub.isNotEmpty) targetList[idx]['subtitle'] = sub;
      if (cleanName.isNotEmpty) targetList[idx]['name'] = cleanName;
      return;
    }

    indexById[cleanId] = targetList.length;
    targetList.add({
      'id': cleanId,
      'name': cleanName,
      if (sub.isNotEmpty) 'subtitle': sub,
    });
  }

  Future<void> _pickFiles() async {
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.any,
      );
      if (files.isNotEmpty) {
        setState(() {
          _selectedFiles.addAll(files);
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Không thể chọn tệp: $e')),
        );
      }
    }
  }

  void _removeFile(int index) {
    setState(() {
      _selectedFiles.removeAt(index);
    });
  }

  Future<void> _submit() async {
    if (_selectedAssetCode == null || _selectedAssetCode!.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Vui lòng chọn thiết bị gặp sự cố')),
      );
      return;
    }

    if (!_formKey.currentState!.validate()) return;
    setState(() => _isSubmitting = true);

    // Web `CreateMaintenanceIncidentRequest` (`POST /api/maintenance/v1/occurrences/incidents`).
    final description = _descController.text.trim();
    final assigneeId = _selectedEmployeeId;
    final assigneeName = assigneeId == null
        ? null
        : _employees.where((e) => e['id'] == assigneeId).firstOrNull?['name'];
    final res = await _incidentApi.createIncident({
      'assetCode': _selectedAssetCode!.trim(),
      'title': _titleController.text.trim(),
      if (description.isNotEmpty) 'description': description,
      'priority': _selectedPriority,
      if (_selectedProcedureId != null && _selectedProcedureId!.isNotEmpty)
        'procedureDefinitionId': _selectedProcedureId,
      'assigneeId': ?assigneeId,
      'assigneeName': ?assigneeName,
    });
    final occurrence = res.occurrence;

    // Web `submitIncident`: sự cố đã tạo thì tải từng tệp độc lập; tệp lỗi báo riêng để tải lại trong chi tiết phiếu.
    final failedFiles = <String>[];
    final occurrenceId = occurrence?['id']?.toString() ?? '';
    if (occurrenceId.isNotEmpty && _selectedFiles.isNotEmpty) {
      await Future.wait(_selectedFiles.map((file) async {
        try {
          final bytes = await file.readAsBytes();
          await MaintenanceOccurrenceApi.instance.uploadAttachment(occurrenceId, fileName: file.name, bytes: bytes);
        } catch (_) {
          failedFiles.add(file.name);
        }
      }));
    }

    if (mounted) {
      setState(() => _isSubmitting = false);
      if (occurrence != null) {
        widget.onCreated?.call(occurrence);
        Navigator.pop(context, true);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(failedFiles.isEmpty
                ? 'Đã ghi nhận sự cố thành công'
                : 'maintenance.occ.incident_files_failed'.tr(args: {'list': failedFiles.join(', ')})),
            backgroundColor: failedFiles.isEmpty ? WebPalette.success600X059669 : WebPalette.warning600Xd97706,
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(res.error ?? 'maintenance.incident.create_failed'.tr()),
            backgroundColor: WebPalette.danger500,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: Container(
        constraints: const BoxConstraints(maxWidth: 520),
        padding: const EdgeInsets.all(20),
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header matching Web ERP 1:1
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Tạo sự cố bảo trì',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: WebPalette.neutral900,
                            ),
                          ),
                          SizedBox(height: 4),
                          Text(
                            'Ghi nhận hỏng hóc đột xuất và tạo phiếu xử lý ngay khi cần.',
                            style: TextStyle(fontSize: 12, color: WebPalette.neutral500, height: 1.3),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(LucideIcons.x, size: 20, color: WebPalette.neutral500),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      onPressed: _isSubmitting ? null : () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // Badge: Phát sinh ngoài kế hoạch
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: WebPalette.danger50Xfef2f2,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: WebPalette.danger100Xfecaca),
                  ),
                  child: const Text(
                    'Phát sinh ngoài kế hoạch',
                    style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: WebPalette.danger500),
                  ),
                ),
                const SizedBox(height: 16),

                // Row: Thiết bị gặp sự cố * & Mức ưu tiên *
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Thiết bị gặp sự cố *
                    Expanded(
                      flex: 3,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Thiết bị gặp sự cố *',
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: WebPalette.neutral700),
                          ),
                          const SizedBox(height: 6),
                          SearchableDropdownField<String>(
                            value: _selectedAssetCode,
                            items: [
                              if (widget.initialAssetCode != null &&
                                  !_assets.any((a) => a.code == widget.initialAssetCode))
                                widget.initialAssetCode!,
                              ..._assets.map((a) => a.code),
                            ],
                            hintText: 'Tìm mã hoặc tên thiết bị...',
                            itemLabel: (code) {
                              final a = _assets.firstWhere(
                                (x) => x.code == code,
                                orElse: () => AssetItem(id: '', code: code, name: code),
                              );
                              return '${a.code} - ${a.name}';
                            },
                            itemSubtitle: (code) {
                              final a = _assets.firstWhere(
                                (x) => x.code == code,
                                orElse: () => AssetItem(id: '', code: code, name: code),
                              );
                              return a.statusLabel;
                            },
                            showClear: false,
                            onChanged: (code) => setState(() => _selectedAssetCode = code),
                            maxHeight: 220,
                          ),
                          const SizedBox(height: 3),
                          const Text(
                            'Gõ mã hoặc tên để chọn nhanh thiết bị',
                            style: TextStyle(fontSize: 10.5, color: WebPalette.neutral400),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),

                    // Mức ưu tiên *
                    Expanded(
                      flex: 2,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Mức ưu tiên *',
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: WebPalette.neutral700),
                          ),
                          const SizedBox(height: 6),
                          Container(
                            height: scaledExtent(context, 42),
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: WebPalette.neutral300),
                            ),
                            child: DropdownButtonHideUnderline(
                              child: DropdownButton<String>(
                                isExpanded: true,
                                value: _selectedPriority,
                                items: [
                                  for (final p in _incidentPriorities)
                                    DropdownMenuItem(
                                      value: p,
                                      child: Text('maintenance.incident.priority_${p.toLowerCase()}'.tr(),
                                          style: const TextStyle(fontSize: 12.5)),
                                    ),
                                ],
                                onChanged: (val) => setState(() => _selectedPriority = val ?? 'High'),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // Tiêu đề sự cố *
                const Text(
                  'Tiêu đề sự cố *',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: WebPalette.neutral700),
                ),
                const SizedBox(height: 6),
                TextFormField(
                  controller: _titleController,
                  validator: (v) => v == null || v.trim().isEmpty ? 'Vui lòng nhập tiêu đề sự cố' : null,
                  decoration: InputDecoration(
                    hintText: 'VD: Van AP-003 bị rò rỉ khí nén, động cơ quá nhiệt...',
                    hintStyle: const TextStyle(fontSize: 12, color: WebPalette.neutral400),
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
                const SizedBox(height: 14),

                // Mô tả chi tiết
                const Text(
                  'Mô tả chi tiết',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: WebPalette.neutral700),
                ),
                const SizedBox(height: 6),
                TextFormField(
                  controller: _descController,
                  maxLines: 3,
                  decoration: InputDecoration(
                    hintText: 'Hiện tượng, thông số đo được, vị trí cụm máy, thời điểm phát hiện...',
                    hintStyle: const TextStyle(fontSize: 12, color: WebPalette.neutral400),
                    contentPadding: const EdgeInsets.all(12),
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
                const SizedBox(height: 14),

                // Tệp đính kèm hiện trường (Ảnh, tài liệu sự cố)
                const Text(
                  'Tệp đính kèm hiện trường (Ảnh, tài liệu sự cố)',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: WebPalette.neutral700),
                ),
                const SizedBox(height: 6),
                InkWell(
                  onTap: _pickFiles,
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(
                      color: WebPalette.neutral50,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: WebPalette.neutral200),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: WebPalette.neutral300),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(LucideIcons.upload, size: 16, color: WebPalette.info500),
                              SizedBox(width: 4),
                              Text('Tải tệp lên', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: WebPalette.info500)),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Text(
                            '(Ảnh chụp hiện trường, biên bản, video ngắn - Tối đa 25MB)',
                            style: TextStyle(fontSize: 11, color: WebPalette.neutral500),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (_selectedFiles.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  ..._selectedFiles.asMap().entries.map((entry) {
                    final idx = entry.key;
                    final file = entry.value;
                    final size = file.lengthSync();
                    final sizeKb = size != null ? ' (${(size / 1024).toStringAsFixed(1)} KB)' : '';
                    return Container(
                      margin: const EdgeInsets.only(bottom: 6),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: WebPalette.neutral200),
                      ),
                      child: Row(
                        children: [
                          const Icon(LucideIcons.paperclip, size: 16, color: WebPalette.neutral500),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              '${file.name}$sizeKb',
                              style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral700),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          InkWell(
                            onTap: () => _removeFile(idx),
                            child: const Padding(
                              padding: EdgeInsets.all(2),
                              child: Icon(LucideIcons.x, size: 16, color: WebPalette.danger500),
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                ],
                const SizedBox(height: 14),

                // Row: Người chịu trách nhiệm & Quy trình xử lý
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Người chịu trách nhiệm
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Người chịu trách nhiệm',
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: WebPalette.neutral700),
                          ),
                          const SizedBox(height: 6),
                          SearchableDropdownField<String>(
                            value: _selectedEmployeeId,
                            items: _employees.map((e) => e['id']!).toList(),
                            hintText: 'Tìm và giao nhân sự ...',
                            itemLabel: (id) {
                              final e = _employees.firstWhere((x) => x['id'] == id, orElse: () => {'id': id, 'name': id});
                              return e['name'] ?? id;
                            },
                            itemSubtitle: (id) {
                              final e = _employees.firstWhere((x) => x['id'] == id, orElse: () => {'id': id, 'name': id});
                              return e['subtitle'];
                            },
                            showClear: true,
                            onClear: () => setState(() => _selectedEmployeeId = null),
                            onChanged: (id) => setState(() => _selectedEmployeeId = id),
                            maxHeight: 200,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),

                    // Quy trình xử lý
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Quy trình xử lý',
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: WebPalette.neutral700),
                          ),
                          const SizedBox(height: 6),
                          SearchableDropdownField<String>(
                            value: _selectedProcedureId,
                            items: _procedures.map((p) => p.id).toList(),
                            hintText: 'Chọn quy trình (hoặc để trống)...',
                            itemLabel: (id) {
                              final p = _procedures.firstWhere((x) => x.id == id, orElse: () => ProcedureDefinition(id: id, code: id, name: id, status: 'published'));
                              return p.name;
                            },
                            itemSubtitle: (id) {
                              final p = _procedures.firstWhere((x) => x.id == id, orElse: () => ProcedureDefinition(id: id, code: id, name: id, status: 'published'));
                              return p.code;
                            },
                            showClear: true,
                            onClear: () => setState(() => _selectedProcedureId = null),
                            onChanged: (id) => setState(() => _selectedProcedureId = id),
                            maxHeight: 200,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // Footer Buttons matching Web ERP 1:1
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    OutlinedButton(
                      onPressed: _isSubmitting ? null : () => Navigator.of(context).pop(),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                        side: const BorderSide(color: WebPalette.neutral300),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      child: const Text('Huỷ', style: TextStyle(color: WebPalette.neutral500, fontWeight: FontWeight.w600)),
                    ),
                    const SizedBox(width: 10),
                    ElevatedButton(
                      onPressed: _isSubmitting ? null : _submit,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: WebPalette.info500,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                        elevation: 0,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      child: Text(
                        _isSubmitting ? 'Đang tạo...' : 'Tạo sự cố',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
