/// Chia sẻ link họp vào chat (logic thuần, thử nghiệm được; cùng luật với web `meeting-share-model.ts`): dựng nội dung tin và gửi tới
/// NHIỀU nơi nhận (nhóm/hội thoại sẵn có hoặc người chưa có hội thoại → mở 1-1 rồi gửi), ghi kết quả từng nơi để thử lại riêng nơi lỗi
/// mà không gửi trùng nơi đã gửi được.
library;

import 'meeting_logic.dart';

/// Ghi chú ngắn người chia sẻ thêm vào đầu tin.
const int kMeetingShareNoteMax = 300;

/// Số nơi nhận tối đa mỗi lần chia sẻ.
const int kMeetingShareMaxTargets = 20;

/// Nội dung tin: ghi chú (nếu có), lời mời + giờ bắt đầu + link nội bộ, và link khách CHỈ khi chủ phòng ([mine]) tích "Kèm link cho
/// khách" và phòng đang có link khách. Người được mời không bao giờ gửi link khách.
String meetingChatShareText(MeetingInfo m, {String note = '', bool includeGuest = false, required bool mine}) {
  final parts = <String>[];
  var memo = note.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (memo.length > kMeetingShareNoteMax) memo = memo.substring(0, kMeetingShareNoteMax);
  if (memo.isNotEmpty) parts.add(memo);
  final at = m.scheduledAt;
  parts.add('Mời bạn tham gia cuộc họp "${m.title}"${at == null ? '' : ' (${formatMeetingTime(at)})'}:\n${m.link}');
  if (mine && includeGuest && m.guestUrl.isNotEmpty) parts.add('Link cho khách (người ngoài công ty, không cần tài khoản):\n${m.guestUrl}');
  return parts.join('\n\n');
}

/// Một nơi nhận: hội thoại sẵn có ([conversationId]) hoặc một người chưa có hội thoại 1-1 ([userId]).
class MeetingShareTarget {
  const MeetingShareTarget({required this.key, required this.label, this.conversationId, this.userId, this.subtitle = ''});

  final String key;
  final String label;
  final String? conversationId;
  final String? userId;
  final String subtitle;
}

class MeetingShareResult {
  const MeetingShareResult.sent(String this.conversationId) : error = null;
  const MeetingShareResult.failed(String this.error) : conversationId = null;

  final String? conversationId;
  final String? error;

  bool get ok => conversationId != null;
}

/// Lỗi gửi tới một nơi (câu tiếng Việt để hiện cạnh nơi đó).
class MeetingShareException implements Exception {
  const MeetingShareException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Một hội thoại có thể nhận tin (đã đặt tên hiển thị).
class MeetingChatConversation {
  const MeetingChatConversation({required this.id, required this.kind, this.title, this.peerUserId, this.memberCount = 0});

  final String id;

  /// `company`, `direct`, `group`.
  final String kind;
  final String? title;
  final String? peerUserId;
  final int memberCount;
}

/// Cổng chat cho việc chia sẻ (bản thật dùng `ChatService`; thử nghiệm dùng bản giả).
abstract class MeetingChatGateway {
  Future<List<MeetingChatConversation>> conversations();

  /// Mở (hoặc lấy) hội thoại 1-1, trả id. Ném [MeetingShareException] khi lỗi.
  Future<String> openDirect(String userId);

  /// Gửi một tin chữ. Ném [MeetingShareException] khi lỗi.
  Future<void> send(String conversationId, String body);
}

/// Gửi lần lượt tới các nơi CHƯA gửi được ([done] = kết quả các lần trước). Một hội thoại chỉ nhận một tin. Lỗi một nơi không chặn nơi
/// khác. Trả kết quả gộp (cũ + mới).
Future<Map<String, MeetingShareResult>> shareMeetingToTargets(
  List<MeetingShareTarget> targets,
  String body,
  MeetingChatGateway gateway, {
  Map<String, MeetingShareResult> done = const {},
}) async {
  final results = Map<String, MeetingShareResult>.of(done);
  final sent = {
    for (final r in results.values)
      if (r.ok) r.conversationId!,
  };
  for (final t in targets) {
    if (results[t.key]?.ok ?? false) continue;
    try {
      final id = t.conversationId ?? (t.userId != null ? await gateway.openDirect(t.userId!) : '');
      if (id.isEmpty) throw const MeetingShareException('Nơi nhận không hợp lệ.');
      if (!sent.contains(id)) {
        await gateway.send(id, body);
        sent.add(id);
      }
      results[t.key] = MeetingShareResult.sent(id);
    } on MeetingShareException catch (e) {
      results[t.key] = MeetingShareResult.failed(e.message);
    } catch (_) {
      results[t.key] = const MeetingShareResult.failed('Không gửi được.');
    }
  }
  return results;
}

/// Số HỘI THOẠI đã nhận tin.
int meetingSharedCount(Map<String, MeetingShareResult> results) => {
  for (final r in results.values)
    if (r.ok) r.conversationId!,
}.length;
