/// Logic thuần (không phụ thuộc Flutter) của việc nhặt cuộc đang đổ chuông (`GET /calls/ringing`) và gói FCM `call.missed`:
/// chọn cuộc đáng hiện hộp Nhận/Từ chối, chống trùng, quyết định có hỏi máy chủ lúc này không, đọc gói thông báo nhỡ.
library;

import 'call_models.dart';

/* ------------------------------------------------------------------ nhặt cuộc đang chuông */

/// Đọc `GET /calls/ringing` → `{ items: [ { call, ringTimeoutMs, ringOn } ] }`. Máy chủ chưa có endpoint / dữ liệu lạ thì rỗng.
List<CallIncoming> parseRingingResponse(Object? raw) {
  if (raw is! Map) return const [];
  final list = raw['items'];
  if (list is! List) return const [];
  return [for (final item in list) ?CallIncoming.tryParse(item)];
}

/// Chuông còn lại ít hơn mức này thì khỏi hiện (tới lúc hiện đã hết).
const Duration kCallRingingMinLeft = Duration(seconds: 2);

/// Chọn cuộc gọi đáng hiện hộp Nhận/Từ chối trong danh sách máy chủ trả về. Bỏ qua cuộc: đã kết thúc, do chính mình gọi,
/// mình không còn ở trạng thái "được mời", chuông gần hết, hoặc nằm trong [skip] (đã từ chối chờ gửi bù / đã huỷ / vừa xử lý).
/// Nhiều cuộc: lấy cuộc bắt đầu sau cùng.
CallIncoming? pickRingingCall(Iterable<CallIncoming> items, {required String me, Set<String> skip = const {}}) {
  final mine = me.toLowerCase();
  CallIncoming? best;
  for (final item in items) {
    final call = item.call;
    if (call.isEnded) continue;
    if (call.initiatorId.toLowerCase() == mine) continue;
    if (call.statusOf(me) != 'invited') continue;
    if (item.ringTimeout < kCallRingingMinLeft) continue;
    if (skip.contains(call.callId)) continue;
    if (best == null || call.startedAt.compareTo(best.call.startedAt) > 0) best = item;
  }
  return best;
}

/// Có nên hỏi `calls/ringing` lúc này không (chỉ khi rảnh, và không dồn dập: hai lần cách nhau ít nhất [minGap]).
bool shouldPollRinging({
  required bool idle,
  required bool hasIncoming,
  required bool inFlight,
  required DateTime now,
  required DateTime? lastAt,
  Duration minGap = const Duration(seconds: 2),
}) {
  if (!idle || hasIncoming || inFlight) return false;
  return lastAt == null || now.difference(lastAt) >= minGap;
}

/* ------------------------------------------------------------------ gói FCM call.missed */

const String kCallPushMissedType = 'call.missed';

/// Gói thông báo cuộc gọi nhỡ (FCM có khối hiển thị): `callId`, `conversationId`, `fromUserId`, `fromName`, `media`,
/// `deepLink` (`/chat/<conversationId>`), `webLink`.
class CallMissedPush {
  const CallMissedPush({
    required this.callId,
    required this.conversationId,
    required this.fromUserId,
    required this.fromName,
    required this.media,
    required this.deepLink,
  });

  final String callId;
  final String conversationId;
  final String fromUserId;
  final String fromName;
  final CallMedia media;
  final String deepLink;

  static bool isMissedPush(Map<String, dynamic>? data) => data?['type']?.toString().trim() == kCallPushMissedType;

  static CallMissedPush? tryParse(Map<String, dynamic>? data) {
    if (data == null || !isMissedPush(data)) return null;
    String text(String key) => data[key]?.toString().trim() ?? '';
    final callId = text('callId');
    if (callId.isEmpty) return null;
    return CallMissedPush(
      callId: callId,
      conversationId: text('conversationId'),
      fromUserId: text('fromUserId'),
      fromName: text('fromName'),
      media: CallMedia.parse(text('media')),
      deepLink: text('deepLink'),
    );
  }
}
