import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../domain/meeting_logic.dart';
import 'meeting_share.dart';

/// Khối "khách" của một cuộc họp (người tạo xem): công tắc "Cho khách tham gia" (khi có [onChanged]) và, nếu đang bật, link khách kèm Gửi lời mời /
/// Sao chép. Khách mở link trên trình duyệt (máy tính hay điện thoại), nhập tên rồi vào họp, không cần tài khoản hay cài app.
class MeetingGuestSection extends StatelessWidget {
  const MeetingGuestSection({super.key, required this.meeting, this.onChanged, this.dense = false});

  final MeetingInfo meeting;
  final ValueChanged<bool>? onChanged;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final hasLink = meeting.allowGuests && meeting.guestUrl.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (onChanged != null)
          SwitchListTile.adaptive(
            key: Key('meetingGuests-${meeting.id}'),
            contentPadding: EdgeInsets.zero,
            dense: dense,
            value: meeting.allowGuests,
            onChanged: onChanged,
            title: Text('meeting.guest.allow'.tr(), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
            subtitle: dense ? null : Text('meeting.guest.allow_hint'.tr(), style: const TextStyle(fontSize: 12.5)),
          ),
        if (hasLink) ...[
          Text('meeting.guest.link'.tr(), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
          const SizedBox(height: 4),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFFF0FDF4),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFBBF7D0)),
            ),
            child: SelectableText(meeting.guestUrl, style: const TextStyle(color: Color(0xFF15803D), fontSize: 13)),
          ),
          const SizedBox(height: 4),
          Text('meeting.guest.link_hint'.tr(), style: const TextStyle(color: Color(0xFF64748B), fontSize: 12)),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              OutlinedButton.icon(
                key: Key('meetingGuestShare-${meeting.id}'),
                onPressed: () => unawaited(shareGuestMeeting(context, meeting)),
                icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
                label: Text('meeting.guest.share'.tr()),
              ),
              TextButton.icon(
                onPressed: () => unawaited(copyMeetingLink(context, meeting.guestUrl)),
                icon: const Icon(Icons.copy_rounded, size: 18),
                label: Text('meeting.guest.copy'.tr()),
              ),
            ],
          ),
        ],
      ],
    );
  }
}
