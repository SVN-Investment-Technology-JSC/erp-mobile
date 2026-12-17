import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../../../core/utils/app_toast.dart';
import '../../domain/meeting_logic.dart';

/// Sao chép link cuộc họp vào bộ nhớ tạm.
Future<void> copyMeetingLink(BuildContext context, String link) async {
  await Clipboard.setData(ClipboardData(text: link));
  if (context.mounted) AppToast.show(context, 'meeting.link_copied'.tr());
}

/// Chia sẻ lời mời cho KHÁCH (link khách), không mở được bảng chia sẻ thì sao chép.
Future<void> shareGuestMeeting(BuildContext context, MeetingInfo meeting) async {
  if (meeting.guestUrl.isEmpty) return;
  try {
    await SharePlus.instance.share(ShareParams(text: meetingGuestShareText(meeting), subject: meeting.title));
  } catch (_) {
    if (context.mounted) await copyMeetingLink(context, meeting.guestUrl);
  }
}

/// Mở bảng chia sẻ của hệ điều hành với lời mời + link.
Future<void> shareMeeting(BuildContext context, MeetingInfo meeting) async {
  try {
    await SharePlus.instance.share(ShareParams(text: meetingShareText(meeting), subject: meeting.title));
  } catch (_) {
    // Máy không mở được bảng chia sẻ: sao chép link để người dùng dán đi.
    if (context.mounted) await copyMeetingLink(context, meeting.link);
  }
}
