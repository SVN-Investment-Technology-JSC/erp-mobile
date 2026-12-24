/// Thẻ cuộc gọi NGAY TRONG khung tin nhắn (như Zalo). Khi cuộc gọi kết thúc máy chủ tạo một tin nhắn loại `call` trong hội
/// thoại; tin có khối `call` (xem [CallCardInfo.tryParse]) và `body` chữ dự phòng cho bản app cũ. Phần này là logic thuần
/// (không phụ thuộc Flutter): đọc khối `call` dung sai, dựng nhãn THEO GÓC NHÌN NGƯỜI XEM, định dạng thời lượng.
///
/// Nhãn trả về là khoá dịch (`call.card.*`) kèm tham số; giao diện tự `.tr()`.
library;

import 'call_models.dart';

const String kCallMessageKind = 'call';

/// Một người trong cuộc gọi (trạng thái cuối): `joined`, `left`, `declined`, `missed`, `busy`, `invited`.
class CallCardParticipant {
  const CallCardParticipant({required this.userId, required this.status});

  final String userId;
  final String status;

  bool get answered => status == 'joined' || status == 'left';
}

/// Khối `call` của tin nhắn cuộc gọi.
class CallCardInfo {
  const CallCardInfo({
    required this.callId,
    required this.media,
    required this.mode,
    required this.initiatorId,
    required this.startedAt,
    required this.answeredAt,
    required this.endedAt,
    required this.durationSeconds,
    required this.endReason,
    required this.participants,
    this.connectGroup = false,
    this.joinedCount,
    this.names = const {},
  });

  /// Thẻ cuộc gọi NHÓM của ERP Connect (`group` / `mode: room` trong meta `ConnectCallCardMeta`, đợt 23/12): "Cuộc gọi nhóm · n người".
  final bool connectGroup;

  /// Số người đã vào cuộc (cuộc nhóm Connect); null = đếm theo [participants].
  final int? joinedCount;

  /// Tên người trong thẻ (cuộc nhóm Connect), theo `participants[].userId`.
  final Map<String, String> names;

  /// Số người đã nói chuyện (đã vào rồi rời).
  int get joined => joinedCount ?? participants.where((p) => p.answered).length;

  final String callId;
  final CallMedia media;

  /// `pair` | `room`.
  final String mode;
  final String initiatorId;
  final DateTime? startedAt;
  final DateTime? answeredAt;
  final DateTime? endedAt;
  final int durationSeconds;

  /// `hangup`, `cancelled`, `declined`, `timeout`, `busy`, `host_ended` (rỗng nếu máy chủ không gửi).
  final String endReason;
  final List<CallCardParticipant> participants;

  /// Cuộc gọi nhiều người: gọi nhóm hoặc đã mời thêm người giữa chừng.
  bool get isGroup => mode == 'room' || participants.length > 2;

  String? statusOf(String userId) {
    final key = userId.toLowerCase();
    for (final p in participants) {
      if (p.userId.toLowerCase() == key) return p.status;
    }
    return null;
  }

  /// Giây đã nói chuyện: `durationSeconds`, thiếu thì lấy `endedAt - answeredAt`.
  int get talkSeconds {
    if (durationSeconds > 0) return durationSeconds;
    final a = answeredAt;
    final e = endedAt;
    if (a != null && e != null && e.isAfter(a)) return e.difference(a).inSeconds;
    return 0;
  }

  /// Đọc khối `call` dung sai: chỉ cần `callId` và `media` hợp lệ (`audio`|`video`); người gọi lấy `initiatorId`, thiếu thì
  /// [fallbackInitiatorId] (người gửi tin). Thiếu/sai thì `null` — khung chat rơi về bong bóng chữ `body`.
  static CallCardInfo? tryParse(Object? raw, {String fallbackInitiatorId = ''}) {
    if (raw is! Map) return null;
    final callId = raw['callId']?.toString().trim() ?? '';
    final mediaRaw = raw['media']?.toString().trim();
    if (callId.isEmpty || (mediaRaw != 'audio' && mediaRaw != 'video')) return null;
    final initiator = raw['initiatorId']?.toString().trim() ?? '';
    final list = raw['participants'];
    final participants = <CallCardParticipant>[];
    if (list is List) {
      for (final p in list) {
        if (p is! Map) continue;
        final id = p['userId']?.toString().trim() ?? '';
        if (id.isEmpty) continue;
        participants.add(CallCardParticipant(userId: id, status: p['status']?.toString().trim() ?? 'invited'));
      }
    }
    final duration = raw['durationSeconds'];
    return CallCardInfo(
      callId: callId,
      media: CallMedia.parse(mediaRaw),
      mode: raw['mode']?.toString() == 'room' ? 'room' : 'pair',
      initiatorId: initiator.isNotEmpty ? initiator : fallbackInitiatorId.trim(),
      startedAt: _time(raw['startedAt']),
      answeredAt: _time(raw['answeredAt']),
      endedAt: _time(raw['endedAt']),
      durationSeconds: duration is num ? duration.toInt().clamp(0, 1 << 30) : 0,
      endReason: raw['endReason']?.toString().trim() ?? '',
      participants: participants,
      connectGroup: raw['group'] == true,
      joinedCount: raw['joinedCount'] is num ? (raw['joinedCount'] as num).toInt() : null,
      names: {
        if (raw['names'] is Map)
          for (final e in (raw['names'] as Map).entries)
            if ((e.value?.toString().trim() ?? '').isNotEmpty) e.key.toString(): e.value.toString().trim(),
      },
    );
  }

  static DateTime? _time(Object? raw) {
    final text = raw?.toString().trim() ?? '';
    return text.isEmpty ? null : DateTime.tryParse(text);
  }
}

/// Kết quả cuộc gọi theo góc nhìn người xem.
enum CallCardOutcome {
  outgoingAnswered,
  outgoingCancelled,
  outgoingNoAnswer,
  outgoingDeclined,
  outgoingBusy,
  incomingAnswered,
  incomingMissed,
  incomingDeclined,
}

/// Một nhãn: khoá dịch + tham số thay vào `{name}`.
class CallCardText {
  const CallCardText(this.key, [this.args = const {}]);

  final String key;
  final Map<String, Object?> args;

  @override
  bool operator ==(Object other) =>
      other is CallCardText && other.key == key && _sameArgs(other.args, args);

  @override
  int get hashCode => Object.hash(key, args.length);

  static bool _sameArgs(Map<String, Object?> a, Map<String, Object?> b) =>
      a.length == b.length && a.entries.every((e) => b[e.key] == e.value);

  @override
  String toString() => 'CallCardText($key, $args)';
}

/// Thẻ đã dựng sẵn cho một người xem.
class CallCardView {
  const CallCardView({
    required this.outcome,
    required this.title,
    required this.subtitle,
    required this.durationSeconds,
    required this.media,
    required this.outgoing,
    required this.missed,
  });

  final CallCardOutcome outcome;

  /// Dòng đậm: "Cuộc gọi video đi", "Bạn đã hủy", "Cuộc gọi nhỡ"...
  final CallCardText title;

  /// Dòng phụ khi không có thời lượng: "Cuộc gọi video" / "Cuộc gọi thoại" (thêm "nhóm" nếu là cuộc nhóm).
  final CallCardText subtitle;

  /// Cuộc gọi đã nói chuyện: số giây, hiện ở dòng phụ thay cho [subtitle] ("2 phút 5 giây", xem [formatCallCardDuration]).
  final int? durationSeconds;
  final CallMedia media;

  /// Mình là người gọi (biểu tượng mũi tên đi) hay người nhận (mũi tên đến).
  final bool outgoing;

  /// Màu nhấn đỏ nhẹ (cuộc gọi nhỡ của người nhận).
  final bool missed;
}

/// Kết quả cuộc gọi theo góc nhìn [me].
CallCardOutcome callCardOutcome(CallCardInfo info, String me) {
  final mine = me.toLowerCase();
  final iAmCaller = info.initiatorId.toLowerCase() == mine;
  if (iAmCaller) {
    final others = info.participants.where((p) => p.userId.toLowerCase() != mine).toList();
    final someoneAnswered = info.answeredAt != null || others.any((p) => p.answered);
    if (someoneAnswered) return CallCardOutcome.outgoingAnswered;
    switch (info.endReason) {
      case 'cancelled':
      case 'hangup':
        return CallCardOutcome.outgoingCancelled;
      case 'declined':
        return CallCardOutcome.outgoingDeclined;
      case 'busy':
        return CallCardOutcome.outgoingBusy;
      case 'timeout':
        return CallCardOutcome.outgoingNoAnswer;
    }
    // Máy chủ không nêu lý do: suy từ trạng thái từng người.
    if (others.isNotEmpty && others.every((p) => p.status == 'declined')) return CallCardOutcome.outgoingDeclined;
    if (others.isNotEmpty && others.every((p) => p.status == 'busy')) return CallCardOutcome.outgoingBusy;
    return CallCardOutcome.outgoingNoAnswer;
  }
  switch (info.statusOf(me)) {
    case 'joined':
    case 'left':
      return CallCardOutcome.incomingAnswered;
    case 'declined':
      return CallCardOutcome.incomingDeclined;
    default:
      // `missed`, `invited`, `busy` (đang bận cuộc khác) hoặc không có tên trong danh sách: người nhận không bắt máy.
      return CallCardOutcome.incomingMissed;
  }
}

/// "Cuộc gọi video" / "Cuộc gọi thoại" / "Cuộc gọi video nhóm"...
CallCardText callCardKindText(CallMedia media, {required bool group}) =>
    CallCardText(group ? 'call.card.kind.group.${media.wire}' : 'call.card.kind.${media.wire}');

/// Thời lượng dạng chữ: "1 giờ 2 phút 3 giây", "2 phút 5 giây", "2 phút", "45 giây", "0 giây". [translate] dịch một khoá có
/// tham số (`call.card.duration.hours|minutes|seconds` với `{n}`).
String formatCallCardDuration(int seconds, String Function(String key, Map<String, Object?> args) translate) =>
    callCardDurationParts(seconds).map((p) => translate(p.key, p.args)).join(' ');

/// Các phần của thời lượng (bỏ phần bằng 0, trừ khi cả thời lượng là 0).
List<CallCardText> callCardDurationParts(int seconds) {
  final total = seconds < 0 ? 0 : seconds;
  final h = total ~/ 3600;
  final m = (total % 3600) ~/ 60;
  final s = total % 60;
  return [
    if (h > 0) CallCardText('call.card.duration.hours', {'n': h}),
    if (m > 0) CallCardText('call.card.duration.minutes', {'n': m}),
    if (s > 0 || total == 0) CallCardText('call.card.duration.seconds', {'n': s}),
  ];
}

/// Dựng thẻ cho người xem [me].
CallCardView buildCallCardView(CallCardInfo info, String me) {
  final outcome = callCardOutcome(info, me);
  final group = info.isGroup;
  final kind = callCardKindText(info.media, group: group);
  final answeredTitle = CallCardText(
    outcome == CallCardOutcome.outgoingAnswered
        ? (group ? 'call.card.title.outgoing.group.${info.media.wire}' : 'call.card.title.outgoing.${info.media.wire}')
        : (group ? 'call.card.title.incoming.group.${info.media.wire}' : 'call.card.title.incoming.${info.media.wire}'),
  );

  CallCardText title;
  int? durationSeconds;
  switch (outcome) {
    case CallCardOutcome.outgoingAnswered:
    case CallCardOutcome.incomingAnswered:
      title = answeredTitle;
      durationSeconds = info.talkSeconds;
    case CallCardOutcome.outgoingCancelled:
      title = const CallCardText('call.card.title.cancelled');
    case CallCardOutcome.outgoingNoAnswer:
      title = const CallCardText('call.card.title.no_answer');
    case CallCardOutcome.outgoingDeclined:
      title = const CallCardText('call.card.title.declined_by_peer');
    case CallCardOutcome.outgoingBusy:
      title = const CallCardText('call.card.title.busy');
    case CallCardOutcome.incomingMissed:
      title = const CallCardText('call.card.title.missed');
    case CallCardOutcome.incomingDeclined:
      title = const CallCardText('call.card.title.declined_by_me');
  }
  return CallCardView(
    outcome: outcome,
    title: title,
    subtitle: kind,
    durationSeconds: durationSeconds,
    media: info.media,
    outgoing: info.initiatorId.toLowerCase() == me.toLowerCase(),
    missed: outcome == CallCardOutcome.incomingMissed,
  );
}

/// Dòng xem trước (danh sách hội thoại): cuộc nhỡ → "Cuộc gọi nhỡ"; còn lại "Cuộc gọi video" (kèm đi/đến nếu đã nói chuyện).
CallCardText callCardPreviewText(CallCardInfo info, String me) {
  final outcome = callCardOutcome(info, me);
  final group = info.isGroup;
  switch (outcome) {
    case CallCardOutcome.incomingMissed:
      return const CallCardText('call.card.title.missed');
    case CallCardOutcome.outgoingAnswered:
      return CallCardText(group ? 'call.card.title.outgoing.group.${info.media.wire}' : 'call.card.title.outgoing.${info.media.wire}');
    case CallCardOutcome.incomingAnswered:
      return CallCardText(group ? 'call.card.title.incoming.group.${info.media.wire}' : 'call.card.title.incoming.${info.media.wire}');
    default:
      return callCardKindText(info.media, group: group);
  }
}
