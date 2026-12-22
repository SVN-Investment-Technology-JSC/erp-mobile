import 'dart:convert';

/// Số nháp tối đa lưu cho mỗi tài khoản; vượt thì bỏ nháp cũ nhất.
const int kChatDraftMaxCount = 200;

/// Nháp quá hạn này (ngày) bị dọn.
const int kChatDraftMaxAgeDays = 30;

/// Độ dài tối đa của đoạn xem trước trong danh sách hội thoại.
const int kChatDraftPreviewMax = 80;

/// Một bản nháp tin nhắn chưa gửi.
class ChatDraft {
  final String text;

  /// Id tin đang trả lời (nếu có).
  final String? replyToId;

  /// Id ảnh/tệp đang trả lời trong tin [replyToId] (trả lời một ảnh trong album); null là cả tin.
  final String? replyAttachmentId;

  /// Id người được nhắc tên (nếu ô soạn đang lưu cấu trúc nhắc).
  final List<String> mentionIds;

  /// Với nháp sửa tin: id tin đang sửa.
  final String? editMessageId;

  /// Mốc cập nhật (ms từ epoch).
  final int updatedAt;

  const ChatDraft({
    required this.text,
    this.replyToId,
    this.replyAttachmentId,
    this.mentionIds = const [],
    this.editMessageId,
    required this.updatedAt,
  });

  bool get isEmpty => text.trim().isEmpty;

  Map<String, dynamic> toJson() => {
    't': text,
    if (replyToId != null) 'r': replyToId,
    if (replyToId != null && replyAttachmentId != null) 'ra': replyAttachmentId,
    if (mentionIds.isNotEmpty) 'm': mentionIds,
    if (editMessageId != null) 'e': editMessageId,
    'at': updatedAt,
  };

  static ChatDraft? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final t = raw['t'];
    final at = raw['at'];
    if (t is! String || at is! num) return null;
    final m = raw['m'];
    return ChatDraft(
      text: t,
      replyToId: raw['r'] is String ? raw['r'] as String : null,
      replyAttachmentId: raw['r'] is String && raw['ra'] is String ? raw['ra'] as String : null,
      mentionIds: m is List ? m.whereType<String>().toList() : const [],
      editMessageId: raw['e'] is String ? raw['e'] as String : null,
      updatedAt: at.toInt(),
    );
  }
}

/// Khoá kho lưu: gắn tài khoản + tenant để không lẫn nháp giữa các tài khoản trên cùng máy.
String chatDraftStorageKey(String tenantId, String userId) => 'chat_drafts_v1|$tenantId|$userId';

/// Khoá nháp theo từng hội thoại / luồng / kênh. [kind] vd `chat`, `wschat`, `task`, `comment`.
String chatDraftScope(String kind, String id, {String? thread, bool edit = false}) =>
    '$kind:$id${thread != null && thread.isNotEmpty ? '/$thread' : ''}${edit ? ':edit' : ''}';

/// Bỏ nháp rỗng/hỏng/quá hạn, rồi giữ tối đa [maxCount] nháp mới nhất.
Map<String, ChatDraft> pruneChatDrafts(
  Map<String, ChatDraft> drafts, {
  required int nowMs,
  int maxCount = kChatDraftMaxCount,
  int maxAgeDays = kChatDraftMaxAgeDays,
}) {
  final cutoff = nowMs - maxAgeDays * Duration.millisecondsPerDay;
  final alive = drafts.entries.where((e) => !e.value.isEmpty && e.value.updatedAt >= cutoff).toList()
    ..sort((a, b) => b.value.updatedAt.compareTo(a.value.updatedAt));
  return {for (final e in alive.take(maxCount)) e.key: e.value};
}

String encodeChatDrafts(Map<String, ChatDraft> drafts) =>
    jsonEncode({for (final e in drafts.entries) e.key: e.value.toJson()});

Map<String, ChatDraft> decodeChatDrafts(String? raw) {
  if (raw == null || raw.isEmpty) return {};
  try {
    final decoded = jsonDecode(raw);
    if (decoded is! Map) return {};
    final out = <String, ChatDraft>{};
    decoded.forEach((k, v) {
      final d = ChatDraft.fromJson(v);
      if (k is String && d != null) out[k] = d;
    });
    return out;
  } catch (_) {
    return {};
  }
}

/// Dòng xem trước một dòng của nháp (gộp xuống dòng, cắt gọn).
String chatDraftPreview(String text, {int max = kChatDraftPreviewMax}) {
  final one = text.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (one.length <= max) return one;
  return '${one.substring(0, max).trimRight()}…';
}
