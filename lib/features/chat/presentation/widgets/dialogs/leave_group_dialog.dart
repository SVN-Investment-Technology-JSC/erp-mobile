import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';

/// Giải thích ô "Rời nhóm trong im lặng" (cùng câu với web).
const leaveSilentHint = 'Chỉ trưởng nhóm và phó nhóm biết bạn rời nhóm. Thành viên khác không thấy thông báo nào.';

/// Hộp xác nhận "Rời khỏi nhóm?" có ô "Rời nhóm trong im lặng" (như Zalo).
/// Trả `null` khi huỷ, `true` khi rời trong im lặng, `false` khi rời bình thường.
Future<bool?> showLeaveGroupDialog(BuildContext context, {required String groupTitle, bool isOwner = false}) {
  return showDialog<bool>(
    context: context,
    builder: (_) => _LeaveGroupDialog(groupTitle: groupTitle, isOwner: isOwner),
  );
}

class _LeaveGroupDialog extends StatefulWidget {
  final String groupTitle;
  final bool isOwner;

  const _LeaveGroupDialog({required this.groupTitle, required this.isOwner});

  @override
  State<_LeaveGroupDialog> createState() => _LeaveGroupDialogState();
}

class _LeaveGroupDialogState extends State<_LeaveGroupDialog> {
  bool _silent = false;

  @override
  Widget build(BuildContext context) {
    final body = widget.isOwner
        ? 'Bạn là trưởng nhóm: quyền trưởng nhóm sẽ chuyển cho phó nhóm (hoặc người vào nhóm sớm nhất).'
        : 'Bạn sẽ không còn nhận tin nhắn mới từ nhóm "${widget.groupTitle}".';
    return AlertDialog(
      title: const Text('Rời khỏi nhóm?'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(body),
          const SizedBox(height: 10),
          InkWell(
            key: const Key('leaveSilentToggle'),
            borderRadius: BorderRadius.circular(6),
            onTap: () => setState(() => _silent = !_silent),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  SizedBox(
                    width: 22,
                    height: 22,
                    child: Checkbox(
                      value: _silent,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      visualDensity: VisualDensity.compact,
                      onChanged: (value) => setState(() => _silent = value ?? false),
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Expanded(child: Text('Rời nhóm trong im lặng', style: TextStyle(fontSize: 14))),
                  const Tooltip(
                    message: leaveSilentHint,
                    triggerMode: TooltipTriggerMode.tap,
                    child: Icon(LucideIcons.circleHelp, size: 18, color: WebPalette.neutral500X71717a),
                  ),
                ],
              ),
            ),
          ),
          if (_silent)
            const Padding(
              padding: EdgeInsets.only(left: 30, top: 2),
              child: Text(leaveSilentHint, style: TextStyle(fontSize: 12, color: WebPalette.neutral500X71717a)),
            ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Hủy')),
        ElevatedButton(
          onPressed: () => Navigator.pop(context, _silent),
          style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent, foregroundColor: Colors.white),
          child: const Text('Rời nhóm'),
        ),
      ],
    );
  }
}
