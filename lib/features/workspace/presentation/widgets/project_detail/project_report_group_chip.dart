import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';
import 'package:flutter/material.dart';

import '../../../../../core/utils/app_toast.dart';
import '../../../data/datasources/workspace_project_api.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Chip "Nhóm báo cáo: …" trong khối đầu dự án (web `ProjectReportGroupChip`). Nhóm báo cáo chỉ dùng khi xuất báo cáo doanh thu
/// theo lĩnh vực. Người được sửa bấm vào chip để chọn nhóm khác (hoặc bỏ nhóm); id không còn trong danh mục (nhóm đã xoá)
/// coi như chưa phân nhóm. Tenant chưa lập danh mục thì không hiện gì (nhóm do quản trị lập ở Cài đặt trên web).
class ProjectReportGroupChip extends StatefulWidget {
  final String? reportGroupId;
  final Future<String?> Function(String? reportGroupId)? onChange;

  const ProjectReportGroupChip({super.key, required this.reportGroupId, this.onChange});

  @override
  State<ProjectReportGroupChip> createState() => _ProjectReportGroupChipState();
}

class _ProjectReportGroupChipState extends State<ProjectReportGroupChip> {
  final WorkspaceProjectApi _api = WorkspaceProjectApi();
  List<ProjectReportGroupItem>? _groups;
  String? _override;
  bool _overridden = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant ProjectReportGroupChip old) {
    super.didUpdateWidget(old);
    if (old.reportGroupId != widget.reportGroupId) _overridden = false;
  }

  Future<void> _load() async {
    final res = await _api.listReportGroups();
    if (!mounted) return;
    setState(() => _groups = res.ok ? res.data : (_groups ?? const []));
  }

  String? get _currentId => _overridden ? _override : widget.reportGroupId;

  Future<void> _pick() async {
    await _load();
    if (!mounted) return;
    final groups = _groups ?? const [];
    final current = _currentId;
    final picked = await showAppModalBottomSheet<({String? id})>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text('Nhóm báo cáo', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            ),
            if (groups.isEmpty)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text('Công ty chưa lập nhóm báo cáo nào. Quản trị viên lập ở Cài đặt trên bản web.',
                    style: TextStyle(color: WebPalette.neutral500)),
              ),
            RadioGroup<String>(
              groupValue: current ?? '',
              onChanged: (v) => Navigator.of(ctx).pop((id: (v == null || v.isEmpty) ? null : v)),
              child: Column(children: [
                if (groups.isNotEmpty)
                  const RadioListTile<String>(value: '', dense: true, title: Text('Chưa có nhóm báo cáo')),
                for (final g in groups) RadioListTile<String>(value: g.id, dense: true, title: Text(g.name)),
              ]),
            ),
          ],
        ),
      ),
    );
    if (picked == null || !mounted || picked.id == current) return;
    final error = await widget.onChange?.call(picked.id);
    if (!mounted) return;
    if (error != null) {
      AppToast.error(context, error);
      return;
    }
    setState(() {
      _override = picked.id;
      _overridden = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final groups = _groups;
    if (groups == null) return const SizedBox.shrink();
    final current = groups.where((g) => g.id == _currentId).firstOrNull;
    final editable = widget.onChange != null;
    // Tenant chưa lập danh mục mà không sửa được thì không có gì để hiện.
    if (groups.isEmpty && !editable) return const SizedBox.shrink();
    final label = current != null ? 'Nhóm báo cáo: ${current.name}' : 'Chưa có nhóm báo cáo';
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Align(
        alignment: Alignment.centerLeft,
        child: InkWell(
          onTap: editable ? _pick : null,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: WebPalette.neutral100,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: WebPalette.neutral200),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const Icon(LucideIcons.chartPie, size: 13, color: WebPalette.neutral500),
              const SizedBox(width: 4),
              Flexible(
                child: Text(label,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral600, fontWeight: FontWeight.w500)),
              ),
              if (editable) const Icon(LucideIcons.chevronDown, size: 16, color: WebPalette.neutral500),
            ]),
          ),
        ),
      ),
    );
  }
}
