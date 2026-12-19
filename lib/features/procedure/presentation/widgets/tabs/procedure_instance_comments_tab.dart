import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import '../../../../../core/i18n/app_i18n.dart';
import '../../../../../core/theme/app_colors.dart';
import '../../../data/models/procedure_models.dart';
import '../../../../../shared/widgets/user_avatar.dart';
import '../../services/procedure_runtime_api.dart';
import '../dialogs/procedure_modals.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Tab 2: Trao đổi của hồ sơ Quy trình (hỗ trợ gửi, sửa trong 15 phút, và xoá trao đổi 1:1 Web).
class ProcedureInstanceCommentsTab extends StatefulWidget {
  final Dio dio;
  final String instanceId;
  final List<ProcedureActivity> comments;
  final TextEditingController chatController;
  final Future<void> Function(String text) onSendComment;
  final ValueChanged<ProcedureInstance> onInstanceUpdated;

  /// Máy chủ cho gửi trao đổi (`authorization.canComment`); false: người chỉ xem (vd. phạm vi xem theo nhánh) hoặc
  /// hồ sơ đã huỷ — ẩn ô nhập.
  final bool canComment;

  const ProcedureInstanceCommentsTab({
    super.key,
    required this.dio,
    required this.instanceId,
    required this.comments,
    required this.chatController,
    required this.onSendComment,
    required this.onInstanceUpdated,
    this.canComment = true,
  });

  @override
  State<ProcedureInstanceCommentsTab> createState() => _ProcedureInstanceCommentsTabState();
}

class _ProcedureInstanceCommentsTabState extends State<ProcedureInstanceCommentsTab> {
  bool _sending = false;
  String? _busyCommentId;

  Future<void> _handleSend() async {
    final text = widget.chatController.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      await widget.onSendComment(text);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _promptEditComment(ProcedureActivity act) async {
    final editedText = await showDialog<String>(
      context: context,
      builder: (_) => _EditCommentDialog(initialText: act.comment ?? act.summary),
    );
    if (editedText == null || !mounted) return;

    setState(() => _busyCommentId = act.id);
    final res = await ProcedureRuntimeApi.editComment(
      widget.dio,
      instanceId: widget.instanceId,
      commentId: act.id,
      body: editedText,
    );
    if (!mounted) return;
    setState(() => _busyCommentId = null);

    if (res.instance != null) {
      widget.onInstanceUpdated(res.instance!);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Đã cập nhật trao đổi.'), behavior: SnackBarBehavior.floating),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res.error ?? 'Không sửa được trao đổi.'),
          backgroundColor: WebPalette.danger500,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _promptDeleteComment(ProcedureActivity act) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xoá trao đổi này?', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        content: const Text(
          'Trao đổi sẽ bị xoá hẳn khỏi hồ sơ và thông báo nhắc tên liên quan (nếu có) cũng sẽ bị thu hồi.',
          style: TextStyle(fontSize: 13, color: WebPalette.neutral600),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Huỷ')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: WebPalette.danger500, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Xoá'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _busyCommentId = act.id);
    final res = await ProcedureRuntimeApi.deleteComment(
      widget.dio,
      instanceId: widget.instanceId,
      commentId: act.id,
    );
    if (!mounted) return;
    setState(() => _busyCommentId = null);

    if (res.instance != null) {
      widget.onInstanceUpdated(res.instance!);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Đã xoá trao đổi.'), behavior: SnackBarBehavior.floating),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res.error ?? 'Không xoá được trao đổi.'),
          backgroundColor: WebPalette.danger500,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Expanded(
          child: widget.comments.isEmpty
              ? Center(
                  child: Text(
                    'procedure.detail.no_discussion'.tr(),
                    style: const TextStyle(color: AppColors.slate400, fontSize: 13),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: widget.comments.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (context, index) {
                    final act = widget.comments[index];
                    final isBusy = _busyCommentId == act.id;
                    final isEdited = (act.editedAt ?? '').isNotEmpty;
                    return Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: WebPalette.neutral50,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: WebPalette.neutral200),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              UserAvatar(
                                userId: act.actorId,
                                name: act.actorName,
                                size: 20,
                                background: WebPalette.info100Xdbeafe,
                                foreground: WebPalette.info500,
                                fontSize: 8,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        act.actorName,
                                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
                                      ),
                                    ),
                                    if (isEdited) ...[
                                      const SizedBox(width: 5),
                                      const Text(
                                        '(đã sửa)',
                                        style: TextStyle(fontSize: 10, fontStyle: FontStyle.italic, color: AppColors.slate400),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              Text(
                                formatProcedureDateTime(act.createdAt),
                                style: const TextStyle(fontSize: 10, color: AppColors.slate400),
                              ),
                              if (isBusy) ...[
                                const SizedBox(width: 8),
                                const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
                              ] else ...[
                                if (act.canEdit)
                                  InkWell(
                                    borderRadius: BorderRadius.circular(6),
                                    onTap: () => _promptEditComment(act),
                                    child: const Padding(
                                      padding: EdgeInsets.only(left: 8, top: 2, bottom: 2),
                                      child: Icon(LucideIcons.pencil, size: 15, color: WebPalette.neutral500),
                                    ),
                                  ),
                                if (act.canDelete)
                                  InkWell(
                                    borderRadius: BorderRadius.circular(6),
                                    onTap: () => _promptDeleteComment(act),
                                    child: const Padding(
                                      padding: EdgeInsets.only(left: 8, top: 2, bottom: 2),
                                      child: Icon(LucideIcons.trash2, size: 15, color: WebPalette.danger500),
                                    ),
                                  ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            act.comment ?? act.summary,
                            style: const TextStyle(fontSize: 12.5, color: WebPalette.neutral700, height: 1.35),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
        if (!widget.canComment)
          Container(
            key: const Key('procedureCommentsReadOnly'),
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: const BoxDecoration(
              color: WebPalette.neutral50,
              border: Border(top: BorderSide(color: WebPalette.neutral200)),
            ),
            child: const Text(
              'Bạn chỉ xem hồ sơ này, không gửi trao đổi.',
              style: TextStyle(fontSize: 12, color: WebPalette.neutral500),
            ),
          )
        else
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(top: BorderSide(color: WebPalette.neutral200)),
          ),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: widget.chatController,
                  decoration: InputDecoration(
                    hintText: 'procedure.detail.discussion_hint'.tr(),
                    hintStyle: const TextStyle(fontSize: 13, color: AppColors.slate400),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    filled: true,
                    fillColor: WebPalette.neutral50,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(20),
                      borderSide: const BorderSide(color: WebPalette.neutral300),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                icon: _sending
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(LucideIcons.send, color: WebPalette.info500),
                onPressed: _sending ? null : _handleSend,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _EditCommentDialog extends StatefulWidget {
  final String initialText;
  const _EditCommentDialog({required this.initialText});

  @override
  State<_EditCommentDialog> createState() => _EditCommentDialogState();
}

class _EditCommentDialogState extends State<_EditCommentDialog> {
  late final TextEditingController _ctrl = TextEditingController(text: widget.initialText);
  String? _errorText;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Sửa trao đổi', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
      content: TextField(
        controller: _ctrl,
        autofocus: true,
        minLines: 2,
        maxLines: 6,
        decoration: InputDecoration(
          hintText: 'Nhập nội dung trao đổi...',
          errorText: _errorText,
          border: const OutlineInputBorder(),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Huỷ')),
        FilledButton(
          onPressed: () {
            final v = _ctrl.text.trim();
            if (v.isEmpty) {
              setState(() => _errorText = 'Nội dung trao đổi không được để trống.');
              return;
            }
            Navigator.pop(context, v);
          },
          child: const Text('Lưu'),
        ),
      ],
    );
  }
}
