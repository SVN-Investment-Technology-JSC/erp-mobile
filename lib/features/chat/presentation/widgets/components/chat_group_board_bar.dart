import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';

import '../../../data/models/chat_group_models.dart';
import '../../../data/services/group_board_api.dart';

/// Bảng tin nhóm (ghi chú, bình chọn) mà nguồn chat cho khung chat dùng ở thanh đầu khung và màn Ghi chú / Bình chọn: API theo đúng nguồn
/// (chat nội bộ hoặc nhóm khách Connect) và quyền của người xem.
class ChatBoardAccess {
  const ChatBoardAccess({required this.api, required this.canWrite, required this.isAdmin, this.nameOf});

  final GroupBoardApi api;

  /// Tạo / sửa / ghim ghi chú, tạo bình chọn (theo thiết lập nhóm).
  final bool canWrite;

  /// Trưởng / phó nhóm: sửa / xoá của người khác, đóng bình chọn.
  final bool isAdmin;

  /// Tên người tạo / người bình chọn; null là danh bạ chat nội bộ.
  final String Function(String userId)? nameOf;
}

/// Thanh bảng tin nhóm ở đầu khung chat (web `BoardBar`): ghi chú đang ghim đầu tiên và bình chọn đang mở đầu tiên, mỗi mục MỘT dòng;
/// bấm mở màn Ghi chú / Bình chọn. Không có gì để hiện thì không chiếm chỗ.
class ChatGroupBoardBar extends StatelessWidget {
  const ChatGroupBoardBar({super.key, required this.notes, required this.polls, required this.onOpenNotes, required this.onOpenPolls});

  final List<ChatNote> notes;
  final List<ChatPoll> polls;
  final VoidCallback onOpenNotes;
  final VoidCallback onOpenPolls;

  @override
  Widget build(BuildContext context) {
    final note = notes.where((n) => n.pinned).firstOrNull;
    final poll = polls.where((p) => !p.closed).firstOrNull;
    if (note == null && poll == null) return const SizedBox.shrink();
    return Container(
      key: const Key('chatBoardBar'),
      decoration: const BoxDecoration(color: Colors.white, border: Border(bottom: BorderSide(color: WebPalette.neutral200))),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (note != null)
            _BoardRow(
              key: const Key('chatBoardNote'),
              slot: MobileIconSlots.chatGroupNotes,
              icon: LucideIcons.stickyNote,
              label: note.title.trim().isEmpty ? 'Ghi chú' : note.title.trim(),
              text: note.body.replaceAll(RegExp(r'\s+'), ' ').trim(),
              onTap: onOpenNotes,
            ),
          if (note != null && poll != null) const Divider(height: 1, indent: 40, color: WebPalette.neutral100),
          if (poll != null)
            _BoardRow(
              key: const Key('chatBoardPoll'),
              slot: MobileIconSlots.chatGroupPolls,
              icon: LucideIcons.chartColumn,
              label: 'Bình chọn',
              text: poll.question.trim(),
              onTap: onOpenPolls,
            ),
        ],
      ),
    );
  }
}

class _BoardRow extends StatelessWidget {
  const _BoardRow({super.key, required this.slot, required this.icon, required this.label, required this.text, required this.onTap});

  final String slot;
  final IconData icon;
  final String label;
  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 40),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          child: Row(
            children: [
              BrandSlotIcon.lucide(slot, icon, size: 16, color: WebPalette.info500),
              const SizedBox(width: 10),
              Expanded(
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(text: label, style: const TextStyle(fontWeight: FontWeight.w700, color: WebPalette.neutral900)),
                      if (text.isNotEmpty) TextSpan(text: '  $text', style: const TextStyle(color: WebPalette.neutral600)),
                    ],
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13),
                ),
              ),
              const Icon(LucideIcons.chevronRight, size: 16, color: WebPalette.neutral400),
            ],
          ),
        ),
      ),
    );
  }
}
