import 'package:flutter/material.dart';
import '../../../data/models/maintenance_models.dart';
import '../../../../../core/theme/colors.dart';
import '../dialogs/maintenance_incident_dialog.dart';
import '../maintenance_ui.dart' show maintPriorityColor, maintPriorityLabel;
import '../../../domain/maintenance_occurrence.dart' show maintPriorities, maintPriorityUrgency, maintSlaText;
import '../../../../../core/theme/text_scale.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

class MaintenanceOccurrencesTabView extends StatefulWidget {
  final List<MaintenanceIncident> incidents;
  final List<Map<String, dynamic>> occurrences;
  final VoidCallback onRefresh;

  /// Chạm một phiếu hoặc vừa tạo xong sự cố: mở chi tiết phiếu (web `OccurrenceDetail`).
  final ValueChanged<Map<String, dynamic>>? onOpen;

  const MaintenanceOccurrencesTabView({
    super.key,
    required this.incidents,
    required this.occurrences,
    required this.onRefresh,
    this.onOpen,
  });

  @override
  State<MaintenanceOccurrencesTabView> createState() => _MaintenanceOccurrencesTabViewState();
}

class _MaintenanceOccurrencesTabViewState extends State<MaintenanceOccurrencesTabView> {
  String _searchQuery = '';
  String _kindFilter = 'ALL';
  String _priorityFilter = 'ALL';
  String _statusFilter = 'ALL';

  List<MaintenanceIncident> get _filteredIncidents {
    return widget.incidents.where((inc) {
      if (_priorityFilter != 'ALL' && inc.severity.toUpperCase() != _legacySeverity(_priorityFilter)) return false;
      if (_statusFilter != 'ALL') {
        final status = inc.status.toLowerCase();
        final filter = _statusFilter.toLowerCase();
        if (filter == 'completed' && (status == 'resolved' || status == 'completed')) {
          // match
        } else if (filter == 'planned' && (status == 'open' || status == 'planned')) {
          // match
        } else if (status != filter) {
          return false;
        }
      }

      if (_searchQuery.isNotEmpty) {
        final q = _searchQuery.toLowerCase();
        final title = inc.title.toLowerCase();
        final code = inc.assetCode.toLowerCase();
        final asset = inc.assetName.toLowerCase();
        if (!title.contains(q) && !code.contains(q) && !asset.contains(q)) return false;
      }
      return true;
    }).toList();
  }

  /// Sự cố kiểu cũ (`severity`) theo mức đang lọc.
  static String _legacySeverity(String priority) => switch (priority) { 'Emergency' || 'High' => 'CRITICAL', 'Low' => 'LOW', _ => 'MEDIUM' };

  /// Phiếu đã lọc, gấp trước (Khẩn cấp → Cao → Thường → Thấp, web `MAINTENANCE_PRIORITY_RANK`), giữ thứ tự máy chủ trong cùng mức.
  List<Map<String, dynamic>> get _filteredOccurrences {
    final list = _matchingOccurrences;
    final indexed = [for (var i = 0; i < list.length; i++) (i, list[i])];
    indexed.sort((a, b) {
      final r = maintPriorityUrgency('${a.$2['priority'] ?? ''}') - maintPriorityUrgency('${b.$2['priority'] ?? ''}');
      return r != 0 ? r : a.$1 - b.$1;
    });
    return [for (final e in indexed) e.$2];
  }

  List<Map<String, dynamic>> get _matchingOccurrences {
    return widget.occurrences.where((occ) {
      if (_priorityFilter != 'ALL' && (occ['priority'] ?? 'Normal').toString() != _priorityFilter) return false;
      if (_kindFilter != 'ALL') {
        final kind = (occ['kind'] ?? '').toString();
        if (kind != _kindFilter) return false;
      }
      if (_statusFilter != 'ALL') {
        final status = (occ['status'] ?? '').toString();
        if (status != _statusFilter) return false;
      }
      if (_searchQuery.isNotEmpty) {
        final q = _searchQuery.toLowerCase();
        final title = (occ['title'] ?? occ['name'] ?? '').toString().toLowerCase();
        final code = (occ['code'] ?? occ['assetCode'] ?? '').toString().toLowerCase();
        if (!title.contains(q) && !code.contains(q)) return false;
      }
      return true;
    }).toList();
  }

  void _openCreateIncidentDialog() async {
    Map<String, dynamic>? created;
    final result = await showDialog<bool>(
      context: context,
      builder: (_) => MaintenanceIncidentDialog(onCreated: (occurrence) => created = occurrence),
    );
    if (result == true) {
      widget.onRefresh();
      // Web `submitIncident`: tạo xong mở ngay chi tiết phiếu vừa tạo.
      final occurrence = created;
      if (occurrence != null && mounted) widget.onOpen?.call(occurrence);
    }
  }

  static const _statusLabels = {
    'planned': 'Đã lên lịch',
    'in_progress': 'Đang xử lý',
    'dispatch_pending': 'Chờ tạo phiếu',
    'generated': 'Đã tạo phiếu',
    'completed': 'Hoàn thành',
    'failed': 'Thất bại',
    'blocked': 'Bị chặn',
  };

  @override
  Widget build(BuildContext context) {
    final filteredInc = _filteredIncidents;
    final filteredOcc = _filteredOccurrences;
    final totalCount = widget.incidents.length + widget.occurrences.length;
    final displayCount = filteredInc.length + filteredOcc.length;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: TextField(
            onChanged: (val) => setState(() => _searchQuery = val),
            decoration: InputDecoration(
              hintText: 'Tìm mã sự cố, thiết bị, tiêu đề, quy trình',
              hintStyle: const TextStyle(fontSize: 13, color: AppColors.slate400),
              prefixIcon: const Icon(LucideIcons.search, size: 20, color: AppColors.slate400),
              filled: true,
              fillColor: Colors.white,
              contentPadding: const EdgeInsets.symmetric(vertical: 0, horizontal: 16),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: WebPalette.neutral200),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: WebPalette.neutral200),
              ),
            ),
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
            children: [
        // Title, Subtitle & Action Button matching Web ERP 1:1
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Phiếu công việc phát sinh',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: WebPalette.neutral900,
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(
                    'Theo dõi danh sách các sự cố đột xuất và phiếu bảo trì phát sinh ngoài kế hoạch định kỳ.',
                    style: TextStyle(fontSize: 12.5, color: WebPalette.neutral500, height: 1.4),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            ElevatedButton.icon(
              onPressed: _openCreateIncidentDialog,
              icon: const Icon(LucideIcons.bellPlus, size: 16),
              label: const Text('Tạo sự cố', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold)),
              style: ElevatedButton.styleFrom(
                backgroundColor: WebPalette.danger500,
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),

        // Filter rows matching Web ERP (Loại phát sinh, Ưu tiên, Trạng thái) - Bố cục 2 hàng không cuộn ngang
        Row(
          children: [
            Expanded(
              child: _buildDropdown(
                value: _kindFilter,
                hint: 'Tất cả loại phát sinh',
                items: const [
                  DropdownMenuItem(value: 'ALL', child: Text('Tất cả loại phát sinh', overflow: TextOverflow.ellipsis)),
                  DropdownMenuItem(value: 'incident', child: Text('Sự cố đột xuất', overflow: TextOverflow.ellipsis)),
                  DropdownMenuItem(value: 'preventive', child: Text('Bảo trì định kỳ', overflow: TextOverflow.ellipsis)),
                ],
                onChanged: (val) => setState(() => _kindFilter = val ?? 'ALL'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _buildDropdown(
                value: _priorityFilter,
                hint: 'Tất cả mức ưu tiên',
                // Như web `PRIORITY_OPTIONS`: Mọi mức ưu tiên, Khẩn cấp, Cao, Thường, Thấp.
                items: [
                  const DropdownMenuItem(value: 'ALL', child: Text('Mọi mức ưu tiên', overflow: TextOverflow.ellipsis)),
                  for (final p in maintPriorities)
                    DropdownMenuItem(value: p, child: Text(maintPriorityLabel(p), overflow: TextOverflow.ellipsis)),
                ],
                onChanged: (val) => setState(() => _priorityFilter = val ?? 'ALL'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        _buildDropdown(
          value: _statusFilter,
          hint: 'Tất cả trạng thái',
          items: const [
            DropdownMenuItem(value: 'ALL', child: Text('Tất cả trạng thái', overflow: TextOverflow.ellipsis)),
            DropdownMenuItem(value: 'planned', child: Text('Đã lên lịch', overflow: TextOverflow.ellipsis)),
            DropdownMenuItem(value: 'in_progress', child: Text('Đang xử lý', overflow: TextOverflow.ellipsis)),
            DropdownMenuItem(value: 'dispatch_pending', child: Text('Chờ tạo phiếu', overflow: TextOverflow.ellipsis)),
            DropdownMenuItem(value: 'generated', child: Text('Đã tạo phiếu', overflow: TextOverflow.ellipsis)),
            DropdownMenuItem(value: 'completed', child: Text('Hoàn thành', overflow: TextOverflow.ellipsis)),
            DropdownMenuItem(value: 'failed', child: Text('Thất bại', overflow: TextOverflow.ellipsis)),
            DropdownMenuItem(value: 'blocked', child: Text('Bị chặn', overflow: TextOverflow.ellipsis)),
          ],
          onChanged: (val) => setState(() => _statusFilter = val ?? 'ALL'),
        ),
        const SizedBox(height: 14),

        // Content / Empty state matching Web ERP 1:1
        if (displayCount == 0)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 36),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: WebPalette.neutral200),
            ),
            alignment: Alignment.center,
            child: Column(
              children: [
                Icon(LucideIcons.clipboardX, size: 40, color: WebPalette.neutral300),
                const SizedBox(height: 12),
                const Text(
                  'Chưa có phiếu công việc phát sinh.',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: WebPalette.neutral500,
                  ),
                ),
              ],
            ),
          )
        else ...[
          ...filteredInc.map(_buildIncidentCard),
          ...filteredOcc.map(_buildOccurrenceCard),
        ],

        const SizedBox(height: 14),

        // Pagination / Counter matching Web ERP: Hiển thị 0–0 / 0 phiếu
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: WebPalette.neutral200),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Hiển thị ${displayCount == 0 ? '0–0' : '1–$displayCount'} / $totalCount phiếu',
                style: const TextStyle(fontSize: 12.5, color: WebPalette.neutral500),
              ),
              const Text(
                'Trang 1/1',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: WebPalette.neutral700),
              ),
            ],
          ),
        ),
      ],
    ),
        ),
      ],
    );
  }

  Widget _buildDropdown({
    required String value,
    required String hint,
    required List<DropdownMenuItem<String>> items,
    required ValueChanged<String?> onChanged,
  }) {
    return Container(
      height: scaledExtent(context, 38),
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: WebPalette.neutral300),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          isExpanded: true,
          value: value,
          hint: Text(hint, style: const TextStyle(fontSize: 12, color: WebPalette.neutral700), overflow: TextOverflow.ellipsis),
          icon: const Icon(LucideIcons.chevronDown, size: 20, color: WebPalette.neutral500),
          items: items,
          onChanged: onChanged,
        ),
      ),
    );
  }

  Widget _buildIncidentCard(MaintenanceIncident inc) {
    Color severityColor;
    String severityText;
    if (inc.severity == 'CRITICAL') {
      severityColor = Colors.red.shade700;
      severityText = 'Nghiêm trọng';
    } else if (inc.severity == 'MEDIUM') {
      severityColor = Colors.orange.shade700;
      severityText = 'Trung bình';
    } else {
      severityColor = Colors.blue.shade700;
      severityText = 'Thấp';
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: WebPalette.neutral200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                inc.assetCode,
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: WebPalette.neutral500),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: severityColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  severityText,
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: severityColor),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            inc.title,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
          ),
          const SizedBox(height: 4),
          Text(
            'Thiết bị: ${inc.assetName}',
            style: const TextStyle(fontSize: 12, color: WebPalette.neutral600),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 16,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(LucideIcons.user, size: 13, color: WebPalette.neutral400),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(inc.reportedBy ?? 'Kỹ thuật viên', style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral500)),
                  ),
                ],
              ),
              if (inc.reportedAt.isNotEmpty)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(LucideIcons.clock, size: 13, color: WebPalette.neutral400),
                    const SizedBox(width: 4),
                    Text(inc.reportedAt, style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral500)),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildOccurrenceCard(Map<String, dynamic> occ) {
    final code = occ['code']?.toString() ?? occ['id']?.toString() ?? '';
    final assetCode = occ['assetCode']?.toString() ?? '';
    final title = occ['title']?.toString() ?? occ['name']?.toString() ?? 'Phiếu công tác bảo trì';
    final status = occ['status']?.toString() ?? 'OPEN';
    final priority = occ['priority']?.toString();
    final sla = occ['kind'] == 'incident' ? maintSlaText(occ['slaResolveDueAt']?.toString(), done: status == 'completed') : null;

    final card = Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: WebPalette.neutral200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                code.isNotEmpty ? code : assetCode,
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: WebPalette.neutral500),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: WebPalette.neutral100Xeff6ff,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  _statusLabels[status] ?? status,
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: WebPalette.info600X1d4ed8),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            title,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
          ),
          if (priority != null || sla != null) ...[
            const SizedBox(height: 6),
            Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
              if (priority != null)
                Container(
                  key: Key('occPriority-${occ['id']}'),
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(color: maintPriorityColor(priority).withValues(alpha: 0.12), borderRadius: BorderRadius.circular(6)),
                  child: Text(maintPriorityLabel(priority), style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: maintPriorityColor(priority))),
                ),
              if (sla != null)
                Text(sla, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: sla.startsWith('Quá hạn') ? WebPalette.danger600Xb91c1c : WebPalette.warning800X92400e)),
            ]),
          ],
        ],
      ),
    );
    final onOpen = widget.onOpen;
    if (onOpen == null || (occ['id']?.toString() ?? '').isEmpty) return card;
    return GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => onOpen(occ), child: card);
  }
}

