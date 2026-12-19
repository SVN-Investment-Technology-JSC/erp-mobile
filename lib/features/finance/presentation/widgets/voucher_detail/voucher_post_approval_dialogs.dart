import 'package:flutter/material.dart';
import '../../../../../core/i18n/app_i18n.dart';
import '../../../domain/models/finance_models.dart';
import '../../utils/finance_format.dart';
import '../../utils/finance_labels.dart';
import '../../utils/finance_scope.dart';
import '../common/finance_ui.dart';
import '../voucher_form/voucher_select_field.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';

const _k = 'finance.voucher_detail.post_approval';

/// Dự án chọn được khi liên kết: bỏ dự án hiện tại và dự án đã huỷ, sắp theo mã (web `LinkProjectDialog`).
List<FinanceWorkspaceProject> financeLinkableProjects(Iterable<FinanceWorkspaceProject> projects, String currentProjectId) {
  final list = projects.where((p) => p.id != currentProjectId && p.status != 'cancelled').toList();
  list.sort((a, b) => _naturalCompare(a.code, b.code));
  return list;
}

int _naturalCompare(String a, String b) {
  final re = RegExp(r'(\d+)|(\D+)');
  final pa = re.allMatches(a.toLowerCase()).map((m) => m.group(0)!).toList();
  final pb = re.allMatches(b.toLowerCase()).map((m) => m.group(0)!).toList();
  for (var i = 0; i < pa.length && i < pb.length; i++) {
    final na = int.tryParse(pa[i]), nb = int.tryParse(pb[i]);
    final c = (na != null && nb != null) ? na.compareTo(nb) : pa[i].compareTo(pb[i]);
    if (c != 0) return c;
  }
  return pa.length.compareTo(pb.length);
}

/// Có thay đổi so với phiếu hiện tại không (web `EditApprovedDialog.changed`): nội dung hoặc diễn giải một dòng.
bool financeApprovedEditChanged(FinanceVoucher v, String content, Map<String, String> lines) =>
    content.trim() != v.content ||
    v.lines.any((l) => l.id != null && (lines[l.id] ?? l.description).trim() != l.description);

/// Liên kết (đổi) dự án hạch toán nội bộ của phiếu đã duyệt, không cần huỷ phiếu. Trả phiếu đã lưu, hoặc null nếu đóng.
Future<FinanceVoucher?> showLinkProjectDialog(BuildContext context, FinanceVoucher voucher) =>
    showDialog<FinanceVoucher>(context: context, builder: (_) => _LinkProjectDialog(voucher: voucher));

/// Người đã duyệt sửa nội dung, diễn giải của phiếu đã duyệt; số tiền, tài khoản, ngày giữ nguyên. Trả phiếu đã lưu.
Future<FinanceVoucher?> showEditApprovedDialog(BuildContext context, FinanceVoucher voucher) =>
    showDialog<FinanceVoucher>(context: context, builder: (_) => _EditApprovedDialog(voucher: voucher));

InputDecoration _decoration() => InputDecoration(isDense: true, border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)));

Widget _labeled(String label, Widget child) => Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: WebPalette.neutral700)),
          const SizedBox(height: 6),
          child,
        ],
      ),
    );

Widget _errorText(String? message) => message == null
    ? const SizedBox.shrink()
    : Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Text(message, style: const TextStyle(fontSize: 12.5, color: WebPalette.danger600Xb91c1c, fontWeight: FontWeight.w600)),
      );

class _LinkProjectDialog extends StatefulWidget {
  final FinanceVoucher voucher;
  const _LinkProjectDialog({required this.voucher});

  @override
  State<_LinkProjectDialog> createState() => _LinkProjectDialogState();
}

class _LinkProjectDialogState extends State<_LinkProjectDialog> {
  final _repo = FinanceScope.instance.repository;
  final _note = TextEditingController();
  List<FinanceWorkspaceProject>? _projects;
  String _projectId = '';
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final result = await _repo.getWorkspaceProjectOptions();
      if (mounted) setState(() => _projects = result.items);
    } catch (e) {
      if (mounted) setState(() => _error = financeErrorMessage(e, '$_k.link_load_error'));
    }
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final saved = await _repo.linkProject(widget.voucher.id,
          projectId: _projectId, note: _note.text.trim().isEmpty ? null : _note.text.trim(), revision: widget.voucher.revision);
      if (mounted) Navigator.of(context).pop(saved);
    } catch (e) {
      FinanceScope.instance.onError(e);
      if (mounted) {
        setState(() {
          _busy = false;
          _error = financeErrorMessage(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final current = widget.voucher.allocation;
    final options = [
      for (final p in financeLinkableProjects(_projects ?? const [], current?.projectId ?? ''))
        VoucherSelectOption(value: p.id, label: p.label, description: financeProjectStatusLabel(p.status)),
    ];
    return AlertDialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      title: Text('$_k.link_title'.tr(), style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700)),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '$_k.link_current'.tr(args: {'value': current?.label ?? '$_k.link_none'.tr()}),
              style: const TextStyle(fontSize: 13.5, height: 1.4),
            ),
            _labeled(
              '$_k.link_project'.tr(),
              VoucherSelectField(
                options: options,
                value: _projectId,
                clearable: false,
                enabled: !_busy && _projects != null,
                placeholder: '$_k.link_choose'.tr(),
                sheetTitle: '$_k.link_project'.tr(),
                searchPlaceholder: '$_k.link_search'.tr(),
                emptyText: '$_k.link_empty'.tr(),
                onChanged: (v) => setState(() => _projectId = v),
              ),
            ),
            _labeled('$_k.note'.tr(), TextField(controller: _note, maxLength: 300, enabled: !_busy, decoration: _decoration())),
            _errorText(_error),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.of(context).pop(), child: Text('common.close'.tr())),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: FinanceColors.primary, foregroundColor: Colors.white),
          onPressed: _busy || _projectId.isEmpty ? null : _save,
          child: Text('$_k.link_ok'.tr()),
        ),
      ],
    );
  }
}

class _EditApprovedDialog extends StatefulWidget {
  final FinanceVoucher voucher;
  const _EditApprovedDialog({required this.voucher});

  @override
  State<_EditApprovedDialog> createState() => _EditApprovedDialogState();
}

class _EditApprovedDialogState extends State<_EditApprovedDialog> {
  final _repo = FinanceScope.instance.repository;
  late final TextEditingController _content = TextEditingController(text: widget.voucher.content);
  final _note = TextEditingController();
  late final Map<String, TextEditingController> _lines = {
    for (final l in widget.voucher.lines)
      if (l.id != null) l.id!: TextEditingController(text: l.description),
  };
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _content.dispose();
    _note.dispose();
    for (final c in _lines.values) {
      c.dispose();
    }
    super.dispose();
  }

  Map<String, String> get _lineTexts => {for (final e in _lines.entries) e.key: e.value.text};

  bool get _canSave =>
      !_busy && _content.text.trim().isNotEmpty && financeApprovedEditChanged(widget.voucher, _content.text, _lineTexts);

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final v = widget.voucher;
      final saved = await _repo.editApproved(
        v.id,
        content: _content.text.trim(),
        lines: [for (final l in v.lines) if (l.id != null) (id: l.id!, description: (_lines[l.id!]?.text ?? l.description).trim())],
        note: _note.text.trim().isEmpty ? null : _note.text.trim(),
        revision: v.revision,
      );
      if (mounted) Navigator.of(context).pop(saved);
    } catch (e) {
      FinanceScope.instance.onError(e);
      if (mounted) {
        setState(() {
          _busy = false;
          _error = financeErrorMessage(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final lines = widget.voucher.lines;
    return AlertDialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      title: Text('$_k.edit_title'.tr(), style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700)),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('$_k.edit_hint'.tr(), style: const TextStyle(fontSize: 13.5, height: 1.4, color: WebPalette.neutral600)),
            _labeled(
              '$_k.edit_content'.tr(),
              TextField(controller: _content, maxLength: 500, enabled: !_busy, onChanged: (_) => setState(() {}), decoration: _decoration()),
            ),
            for (var i = 0; i < lines.length; i++)
              if (lines[i].id != null)
                _labeled(
                  '$_k.edit_line'.tr(args: {'n': '${i + 1}'}),
                  TextField(
                    controller: _lines[lines[i].id!],
                    maxLength: 500,
                    enabled: !_busy,
                    onChanged: (_) => setState(() {}),
                    decoration: _decoration(),
                  ),
                ),
            _labeled('$_k.edit_note'.tr(), TextField(controller: _note, maxLength: 300, enabled: !_busy, decoration: _decoration())),
            _errorText(_error),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.of(context).pop(), child: Text('common.close'.tr())),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: FinanceColors.primary, foregroundColor: Colors.white),
          onPressed: _canSave ? _save : null,
          child: Text('$_k.edit_save'.tr()),
        ),
      ],
    );
  }
}
