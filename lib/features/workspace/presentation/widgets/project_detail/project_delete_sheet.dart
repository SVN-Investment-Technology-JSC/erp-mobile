import 'package:flutter/material.dart';
import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';
import '../../../../../core/i18n/app_i18n.dart';
import '../../../data/datasources/workspace_project_delete_api.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';

/// Hộp "Xoá dự án" cho dự án ĐÃ HUỶ (web `DeleteProjectDialog`): nêu hậu quả, hiện lý do bị chặn / cảnh báo,
/// bắt buộc lý do và gõ lại đúng mã dự án. Trả `true` khi đã xoá.
Future<bool> showDeleteProjectSheet(
  BuildContext context, {
  required String projectId,
  required String code,
  required String name,
  WorkspaceProjectDeleteApi? api,
}) async {
  final done = await showAppModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
    builder: (ctx) => ProjectDeleteSheet(
      projectId: projectId,
      code: code,
      name: name,
      api: api ?? WorkspaceProjectDeleteApi(),
    ),
  );
  return done == true;
}

class ProjectDeleteSheet extends StatefulWidget {
  final String projectId;
  final String code;
  final String name;
  final WorkspaceProjectDeleteApi api;

  const ProjectDeleteSheet({
    super.key,
    required this.projectId,
    required this.code,
    required this.name,
    required this.api,
  });

  @override
  State<ProjectDeleteSheet> createState() => _ProjectDeleteSheetState();
}

class _ProjectDeleteSheetState extends State<ProjectDeleteSheet> {
  final _reason = TextEditingController();
  final _code = TextEditingController();
  ProjectDeletionCheck? _check;
  bool _checking = true;
  bool _busy = false;
  String? _error;
  List<ProjectDeletionIssue> _serverBlockers = const [];

  @override
  void initState() {
    super.initState();
    _loadCheck();
  }

  @override
  void dispose() {
    _reason.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _loadCheck() async {
    final res = await widget.api.check(widget.projectId);
    if (!mounted) return;
    setState(() {
      _checking = false;
      _check = res.data;
      if (!res.ok) _error = res.error ?? 'workspace.project_delete.check_failed'.tr();
    });
  }

  bool get _ready => !_busy &&
      !_checking &&
      WorkspaceProjectDeleteApi.canSubmit(
        check: _check,
        reason: _reason.text,
        typedCode: _code.text,
        code: widget.code,
      );

  Future<void> _submit() async {
    if (!_ready) return;
    setState(() {
      _busy = true;
      _error = null;
      _serverBlockers = const [];
    });
    final res = await widget.api.delete(widget.projectId, reason: _reason.text, confirmCode: _code.text);
    if (!mounted) return;
    if (res.ok) {
      Navigator.pop(context, true);
      return;
    }
    setState(() {
      _busy = false;
      _error = res.error ?? 'workspace.project_delete.failed'.tr();
      _serverBlockers = WorkspaceProjectDeleteApi.blockersOf(res);
    });
  }

  Widget _issues(String title, List<ProjectDeletionIssue> issues, {required Color border, required Color fill, required Color ink}) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(color: fill, border: Border.all(color: border), borderRadius: BorderRadius.circular(8)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: ink)),
          for (final issue in issues)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text('• ${issue.message}', style: TextStyle(fontSize: 12.5, color: ink)),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final check = _check;
    final blockers = check != null && !check.canDelete ? check.blockers : _serverBlockers;
    final blocked = check != null && !check.canDelete;
    final consequence = check == null
        ? 'workspace.project_delete.message_plain'.tr()
        : 'workspace.project_delete.message'.tr(args: {
            'items': '${check.workItemCount}',
            'documents': '${check.documentCount}',
            'members': '${check.memberCount}',
          });
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'workspace.project_delete.title'.tr(args: {'code': widget.code, 'name': widget.name}),
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(consequence, style: const TextStyle(fontSize: 13.5)),
            const SizedBox(height: 10),
            if (_checking)
              const Padding(
                padding: EdgeInsets.only(bottom: 10),
                child: LinearProgressIndicator(minHeight: 2),
              ),
            if (blockers.isNotEmpty)
              _issues(
                'workspace.project_delete.blocked'.tr(),
                blockers,
                border: WebPalette.danger100Xfecaca,
                fill: WebPalette.danger50Xfef2f2,
                ink: WebPalette.danger800X7f1d1d,
              ),
            if (check != null && check.warnings.isNotEmpty)
              _issues(
                'workspace.project_delete.warnings'.tr(),
                check.warnings,
                border: WebPalette.warning200Xfed7aa,
                fill: WebPalette.warning50Xfff7ed,
                ink: WebPalette.warning800X7c2d12,
              ),
            TextField(
              controller: _reason,
              enabled: !blocked && !_busy,
              maxLines: 3,
              maxLength: 1000,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: 'workspace.project_delete.reason'.tr(),
                hintText: 'workspace.project_delete.reason_hint'.tr(),
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _code,
              enabled: !blocked && !_busy,
              autocorrect: false,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: 'workspace.project_delete.type_code'.tr(args: {'code': widget.code}),
                hintText: widget.code,
                border: const OutlineInputBorder(),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: const TextStyle(fontSize: 12.5, color: WebPalette.danger600Xb91c1c)),
            ],
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: _busy ? null : () => Navigator.pop(context, false),
                  child: Text('common.no'.tr()),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: WebPalette.danger500, foregroundColor: Colors.white),
                  onPressed: _ready ? _submit : null,
                  child: _busy
                      ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : Text('workspace.project_delete.confirm'.tr()),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
