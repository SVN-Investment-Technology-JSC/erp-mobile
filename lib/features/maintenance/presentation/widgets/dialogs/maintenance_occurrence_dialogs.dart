import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';
import 'package:flutter/material.dart';
import '../../../../../core/i18n/app_i18n.dart';
import '../../../../../core/theme/colors.dart';
import '../../../data/services/maintenance_incident_api.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Hộp ghi nội dung bắt buộc rồi gửi (web `ResubmitDialog`, `OverrideCompleteDialog`): [onSubmit] ném lỗi thì hộp giữ
/// nguyên nội dung và hiện lời lỗi do [describeError] trả. Trả `true` khi gửi xong.
Future<bool> showMaintenanceNoteDialog(
  BuildContext context, {
  required String title,
  required String subtitle,
  required String label,
  required String hint,
  required String submitLabel,
  required Future<void> Function(String note) onSubmit,
  required String Function(Object error) describeError,
  bool danger = false,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (_) => _NoteDialog(
      title: title,
      subtitle: subtitle,
      label: label,
      hint: hint,
      submitLabel: submitLabel,
      onSubmit: onSubmit,
      describeError: describeError,
      danger: danger,
    ),
  );
  return ok == true;
}

class _NoteDialog extends StatefulWidget {
  final String title;
  final String subtitle;
  final String label;
  final String hint;
  final String submitLabel;
  final Future<void> Function(String note) onSubmit;
  final String Function(Object error) describeError;
  final bool danger;

  const _NoteDialog({
    required this.title,
    required this.subtitle,
    required this.label,
    required this.hint,
    required this.submitLabel,
    required this.onSubmit,
    required this.describeError,
    required this.danger,
  });

  @override
  State<_NoteDialog> createState() => _NoteDialogState();
}

class _NoteDialogState extends State<_NoteDialog> {
  final _ctrl = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final note = _ctrl.text.trim();
    if (note.isEmpty || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.onSubmit(note);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = widget.describeError(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.danger ? WebPalette.danger500 : WebPalette.info500;
    return AlertDialog(
      title: Text(widget.title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.subtitle.isNotEmpty) ...[
              Text(widget.subtitle, style: const TextStyle(fontSize: 12.5, color: AppColors.slate500)),
              const SizedBox(height: 12),
            ],
            Text(widget.label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            TextField(
              controller: _ctrl,
              autofocus: true,
              minLines: 3,
              maxLines: 6,
              maxLength: 2000,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: widget.hint,
                hintStyle: const TextStyle(fontSize: 13, color: AppColors.slate400),
                border: const OutlineInputBorder(),
                isDense: true,
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 4),
              Text(_error!, style: const TextStyle(fontSize: 12.5, color: WebPalette.danger500)),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
          child: Text('maintenance.occ.cancel'.tr()),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: color, foregroundColor: Colors.white),
          onPressed: _busy || _ctrl.text.trim().isEmpty ? null : _submit,
          child: _busy
              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              : Text(widget.submitLabel),
        ),
      ],
    );
  }
}

/// Chọn người phụ trách (web `AssigneeSelect`): dòng đầu "Chưa giao người" để bỏ người. Trả `null` khi đóng không chọn,
/// [MaintenanceMember] có `userId` rỗng khi chọn bỏ người.
Future<MaintenanceMember?> pickMaintenanceAssignee(
  BuildContext context, {
  required List<MaintenanceMember> members,
  String? currentId,
}) {
  return showAppModalBottomSheet<MaintenanceMember>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
    builder: (_) => _AssigneeSheet(members: members, currentId: currentId),
  );
}

class _AssigneeSheet extends StatefulWidget {
  final List<MaintenanceMember> members;
  final String? currentId;

  const _AssigneeSheet({required this.members, this.currentId});

  @override
  State<_AssigneeSheet> createState() => _AssigneeSheetState();
}

class _AssigneeSheetState extends State<_AssigneeSheet> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final q = _q.trim().toLowerCase();
    final list = q.isEmpty
        ? widget.members
        : widget.members.where((m) => m.displayName.toLowerCase().contains(q)).toList();
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.7,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
              child: Text('maintenance.occ.assignee_pick'.tr(),
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(
                onChanged: (v) => setState(() => _q = v),
                decoration: InputDecoration(
                  hintText: 'maintenance.occ.assignee_search'.tr(),
                  prefixIcon: const Icon(LucideIcons.search, size: 20),
                  isDense: true,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Expanded(
              child: ListView(
                children: [
                  ListTile(
                    leading: const Icon(LucideIcons.userX, color: AppColors.slate500),
                    title: Text('maintenance.occ.unassigned'.tr()),
                    trailing: widget.currentId == null ? const Icon(LucideIcons.check, color: WebPalette.info500) : null,
                    onTap: () => Navigator.of(context).pop(const MaintenanceMember(userId: '', displayName: '')),
                  ),
                  for (final m in list)
                    ListTile(
                      leading: const Icon(LucideIcons.user, color: AppColors.slate500),
                      title: Text(m.displayName.isEmpty ? m.userId : m.displayName),
                      trailing: m.userId == widget.currentId ? const Icon(LucideIcons.check, color: WebPalette.info500) : null,
                      onTap: () => Navigator.of(context).pop(m),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
