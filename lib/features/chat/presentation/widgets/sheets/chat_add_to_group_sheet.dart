import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';
import 'package:flutter/material.dart';
import '../../../data/models/chat_models.dart';
import '../components/chat_attachment_widgets.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

/// "Thêm vào nhóm" (web `AddToGroupDialog`): thêm người của chat 1-1 vào một nhóm đã có, hoặc tạo nhóm mới với người đó.
/// [groups] là các nhóm mình đang ở mà người này chưa có trong đó. [onPick] trả lời nhắn lỗi (null là thành công).
Future<void> showChatAddToGroupSheet(
  BuildContext context, {
  required String personName,
  required List<ChatConversation> groups,
  required Future<String?> Function(ChatConversation group) onPick,
  required VoidCallback onCreateNew,
}) {
  return showAppModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) =>
        _ChatAddToGroupSheet(personName: personName, groups: groups, onPick: onPick, onCreateNew: onCreateNew),
  );
}

class _ChatAddToGroupSheet extends StatefulWidget {
  final String personName;
  final List<ChatConversation> groups;
  final Future<String?> Function(ChatConversation group) onPick;
  final VoidCallback onCreateNew;

  const _ChatAddToGroupSheet({
    required this.personName,
    required this.groups,
    required this.onPick,
    required this.onCreateNew,
  });

  @override
  State<_ChatAddToGroupSheet> createState() => _ChatAddToGroupSheetState();
}

class _ChatAddToGroupSheetState extends State<_ChatAddToGroupSheet> {
  String? _busyId;
  String? _error;

  Future<void> _pick(ChatConversation group) async {
    setState(() {
      _busyId = group.id;
      _error = null;
    });
    final error = await widget.onPick(group);
    if (!mounted) return;
    if (error == null) {
      Navigator.pop(context);
    } else {
      setState(() {
        _busyId = null;
        _error = error;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.7),
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 4),
              child: Text(
                'Thêm vào nhóm',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: WebPalette.neutral900),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 8),
              child: Text(
                'Chọn nhóm để thêm ${widget.personName}.',
                style: const TextStyle(fontSize: 12.5, color: WebPalette.neutral500),
              ),
            ),
            ListTile(
              leading: Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(color: WebPalette.neutral100Xeff6ff, borderRadius: BorderRadius.circular(10)),
                child: BrandSlotIcon.lucide(MobileIconSlots.chatGroupCreate, LucideIcons.plus, color: WebPalette.info500),
              ),
              title: Text(
                'Tạo nhóm mới với ${widget.personName}',
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
              ),
              enabled: _busyId == null,
              onTap: () {
                Navigator.pop(context);
                widget.onCreateNew();
              },
            ),
            if (widget.groups.isEmpty)
              const Padding(
                padding: EdgeInsets.fromLTRB(18, 8, 18, 14),
                child: Text(
                  'Không có nhóm nào để thêm (người này đã ở trong tất cả các nhóm của bạn).',
                  style: TextStyle(fontSize: 12.5, color: WebPalette.neutral500),
                ),
              ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final group in widget.groups)
                    ListTile(
                      enabled: _busyId == null,
                      leading: ChatConversationAvatar(
                        conversation: group,
                        displayName: group.title ?? 'Nhóm',
                        size: 36,
                      ),
                      title: Text(
                        (group.title ?? '').isNotEmpty ? group.title! : 'Nhóm',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text('${group.memberCount} thành viên', style: const TextStyle(fontSize: 12)),
                      trailing: _busyId == group.id
                          ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                          : null,
                      onTap: () => _pick(group),
                    ),
                ],
              ),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 4, 18, 12),
                child: Text(_error!, style: const TextStyle(fontSize: 12.5, color: WebPalette.danger500)),
              ),
          ],
        ),
      ),
    );
  }
}
