import 'connect_models.dart';

/// THAO TÁC TIN NHẮN của ERP Connect trên mobile (mẫu màn 12 "Nhấn giữ tin nhắn", màn 3 ô tìm, màn 4/7 ô soạn), khớp hợp đồng web
/// `packages/contracts/connect/src/lib/connect-message-actions.ts`: lưu tin, đánh dấu chưa đọc từ một tin, xoá với tôi, thu hồi có hạn,
/// mẫu trả lời nhanh "/" của nhân viên, tìm tin trên mọi hội thoại. Hai phía dùng CÙNG đường dẫn (khách `/api/connect/v1/chat/...`,
/// nhân viên `/api/platform/v1/connect/chat/...`).

/// Chữ hiện thay cho tin đã thu hồi, cả hai phía: CÙNG câu với chat nội bộ (docs/chat-thao-tac-chuan.md §3).
const String kConnectRecalledText = 'Tin nhắn đã được thu hồi';

/// Thời hạn thu hồi mặc định khi chưa đọc được cấu hình (web `DEFAULT_CONNECT_MESSAGE_SETTINGS.recallWindowMinutes`).
const int kConnectDefaultRecallWindowMinutes = 15;

/// Số ký tự tối thiểu để tìm tin trên mọi hội thoại (web `CONNECT_SEARCH_MIN_LENGTH`).
const int kConnectSearchMinLength = 2;

const int kQuickReplyTitleMax = 80;
const int kQuickReplyBodyMax = 2000;
const int kQuickReplyShortcutMax = 30;

/// Cấu hình tin nhắn người gọi đọc được (`GET chat/message-settings`). Khách chỉ có [recallWindowMinutes]; nhân viên có thêm hạn mức và quyền.
class ConnectMessageSettingsView {
  const ConnectMessageSettingsView({
    this.recallWindowMinutes = kConnectDefaultRecallWindowMinutes,
    this.quickReplyPersonalMax,
    this.quickReplySharedMax,
    this.savedMessagesMax,
    this.canConfigure = false,
    this.canRecallLate = false,
    this.canManageSharedQuickReplies = false,
  });

  /// Thu hồi được trong bao nhiêu phút sau khi gửi; 0 = không giới hạn.
  final int recallWindowMinutes;
  final int? quickReplyPersonalMax;
  final int? quickReplySharedMax;
  final int? savedMessagesMax;
  final bool canConfigure;
  final bool canRecallLate;
  final bool canManageSharedQuickReplies;

  factory ConnectMessageSettingsView.fromJson(Map<String, dynamic> j) {
    int? n(Object? v) => v is num ? v.toInt() : null;
    return ConnectMessageSettingsView(
      recallWindowMinutes: n(j['recallWindowMinutes']) ?? kConnectDefaultRecallWindowMinutes,
      quickReplyPersonalMax: n(j['quickReplyPersonalMax']),
      quickReplySharedMax: n(j['quickReplySharedMax']),
      savedMessagesMax: n(j['savedMessagesMax']),
      canConfigure: j['canConfigure'] == true,
      canRecallLate: j['canRecallLate'] == true,
      canManageSharedQuickReplies: j['canManageSharedQuickReplies'] == true,
    );
  }
}

/// Còn trong thời hạn thu hồi không ([windowMinutes] 0 = không giới hạn). Giao diện dùng để tắt mục "Thu hồi với mọi người"; máy chủ kiểm lại.
bool connectWithinRecallWindow(DateTime createdAt, int windowMinutes, {DateTime? now}) {
  if (windowMinutes <= 0) return true;
  final at = (now ?? DateTime.now()).toUtc();
  return at.difference(createdAt.toUtc()).inMilliseconds <= windowMinutes * 60000;
}

/// "Thu hồi trong 15 phút sau khi gửi" / "... 2 giờ ..." / "... 1 ngày ..." / "Thu hồi không giới hạn thời gian" (web `recallWindowText`).
String connectRecallWindowText(int windowMinutes) {
  if (windowMinutes <= 0) return 'Thu hồi không giới hạn thời gian';
  if (windowMinutes % 1440 == 0) return 'Thu hồi trong ${windowMinutes ~/ 1440} ngày sau khi gửi';
  if (windowMinutes % 60 == 0) return 'Thu hồi trong ${windowMinutes ~/ 60} giờ sau khi gửi';
  return 'Thu hồi trong $windowMinutes phút sau khi gửi';
}

/* --------------------------------------- Tin đã lưu / kết quả tìm --------------------------------------- */

/// Hội thoại của một tin (đã lưu / kết quả tìm), tên như CHÍNH người xem thấy.
class ConnectMessageConversationRef {
  const ConnectMessageConversationRef({required this.id, required this.title, this.isGroup = false});
  final String id;
  final String title;
  final bool isGroup;
}

class ConnectSavedMessage {
  const ConnectSavedMessage({required this.message, required this.conversation, required this.savedAt});
  final ConnectMessage message;
  final ConnectMessageConversationRef conversation;
  final DateTime savedAt;
}

class ConnectSavedMessagePage {
  const ConnectSavedMessagePage({this.items = const [], this.hasMore = false, this.nextBefore});
  final List<ConnectSavedMessage> items;
  final bool hasMore;

  /// Truyền vào `before` để lấy trang kế; null = hết.
  final String? nextBefore;
}

class ConnectMessageSearchHit {
  const ConnectMessageSearchHit({required this.message, required this.conversation});
  final ConnectMessage message;
  final ConnectMessageConversationRef conversation;
}

class ConnectMessageSearchPage {
  const ConnectMessageSearchPage({this.hits = const [], this.hasMore = false, this.nextBefore});
  final List<ConnectMessageSearchHit> hits;
  final bool hasMore;
  final String? nextBefore;
}

/// Người gửi tin chứa tệp (`senderType` của `GET chat/search/files`).
enum ConnectSenderType { staff, customer, system }

/// Một tệp khớp tên khi tìm trên mọi hội thoại (`GET chat/search/files`): tên tệp khớp không dấu theo từng từ.
class ConnectFileSearchHit {
  const ConnectFileSearchHit({
    required this.conversation,
    required this.messageId,
    required this.senderId,
    this.senderType = ConnectSenderType.customer,
    this.senderName,
    required this.createdAt,
    required this.attachment,
  });
  final ConnectMessageConversationRef conversation;
  final String messageId;
  final String senderId;
  final ConnectSenderType senderType;
  final String? senderName;
  final DateTime createdAt;
  final ConnectAttachment attachment;
}

/// Trang tệp khớp (không có mốc trang sau, như chat nội bộ).
class ConnectFileSearchPage {
  const ConnectFileSearchPage({this.hits = const [], this.hasMore = false});
  final List<ConnectFileSearchHit> hits;
  final bool hasMore;
}

/// Tên tệp khớp chữ tìm không (như máy chủ `search/files`): bỏ dấu, `_ - .` coi như dấu cách, mỗi từ của [query] đều phải có
/// ("thong bao" khớp "Thong_Bao_Ford.docx").
bool connectFileNameMatches(String fileName, String query) {
  String norm(String v) => foldVietnamese(v).replaceAll(RegExp(r'[_\-.]+'), ' ');
  final words = norm(query).split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  if (words.isEmpty) return false;
  final name = norm(fileName);
  return words.every(name.contains);
}

/// Chữ ngắn của một tin đã lưu / kết quả tìm (web `messageExcerpt`).
String connectMessageExcerpt(ConnectMessage m) {
  if (m.isDeleted) return kConnectRecalledText;
  if (m.sticker != null) return '[Nhãn dán]';
  if (m.body.isNotEmpty) return m.body;
  if (m.attachments.isNotEmpty) return m.attachments.length == 1 ? '📎 ${m.attachments.first.fileName}' : '📎 ${m.attachments.length} tệp đính kèm';
  return '';
}

/// Đoạn ngắn quanh chỗ khớp (không phân biệt dấu) để tô đậm: (trước, khớp, sau). Không khớp thì cả đoạn nằm ở phần "trước".
({String before, String match, String after}) connectHighlightExcerpt(String text, String query, {int radius = 40}) {
  final line = text.replaceAll(RegExp(r'\s+'), ' ').trim();
  final needle = foldVietnamese(query.trim());
  String cut(String s) => s.length > radius * 2 ? s.substring(0, radius * 2) : s;
  if (needle.isEmpty) return (before: cut(line), match: '', after: '');
  final folded = foldVietnamese(line);
  final at = folded.length == line.length ? folded.indexOf(needle) : -1;
  if (at < 0) return (before: cut(line), match: '', after: '');
  final from = at - radius < 0 ? 0 : at - radius;
  final end = at + needle.length;
  final tail = end + radius > line.length ? line.length : end + radius;
  return (before: '${from > 0 ? '…' : ''}${line.substring(from, at)}', match: line.substring(at, end), after: line.substring(end, tail));
}

/* ---------------------------------- Mẫu trả lời nhanh (nhân viên) ---------------------------------- */

enum QuickReplyScope { shared, personal }

class ConnectQuickReply {
  const ConnectQuickReply({
    required this.id,
    required this.scope,
    required this.title,
    required this.body,
    this.shortcut,
    this.updatedAt,
    this.canEdit = false,
  });

  final String id;
  final QuickReplyScope scope;
  final String title;

  /// Có thể chứa biến `{ten_khach}`, `{ten_nhan_vien}`, `{ten_cong_ty}`, `{ngay}` (xem [expandQuickReply]).
  final String body;

  /// Từ gõ tắt sau "/" (chữ thường không dấu); null = chỉ tìm theo tên.
  final String? shortcut;
  final DateTime? updatedAt;
  final bool canEdit;

  factory ConnectQuickReply.fromJson(Map<String, dynamic> j) => ConnectQuickReply(
    id: (j['id'] ?? '').toString(),
    scope: j['scope'] == 'shared' ? QuickReplyScope.shared : QuickReplyScope.personal,
    title: (j['title'] ?? '').toString(),
    body: (j['body'] ?? '').toString(),
    shortcut: (j['shortcut'] == null || j['shortcut'].toString().isEmpty) ? null : j['shortcut'].toString(),
    updatedAt: j['updatedAt'] == null ? null : DateTime.tryParse(j['updatedAt'].toString()),
    canEdit: j['canEdit'] == true,
  );
}

class ConnectQuickReplyList {
  const ConnectQuickReplyList({this.items = const [], this.canManageShared = false});
  final List<ConnectQuickReply> items;
  final bool canManageShared;
}

/// Biến chèn được trong mẫu (khớp web `QUICK_REPLY_VARIABLES`).
const List<({String key, String label})> kQuickReplyVariables = [
  (key: 'ten_khach', label: 'Tên khách'),
  (key: 'ten_nhan_vien', label: 'Tên nhân viên (bạn)'),
  (key: 'ten_cong_ty', label: 'Tên công ty'),
  (key: 'ngay', label: 'Ngày hôm nay'),
];

/// Thay biến trong mẫu (web `expandQuickReply`): biến chưa có giá trị thì `{ten_khach}` thành "anh/chị", biến khác thành rỗng;
/// tên biến lạ giữ nguyên chữ.
String expandQuickReply(String body, Map<String, String?> values, {DateTime? now}) {
  final d = now ?? DateTime.now();
  final fallback = <String, String>{
    'ten_khach': 'anh/chị',
    'ten_nhan_vien': '',
    'ten_cong_ty': '',
    'ngay': '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}',
  };
  return body.replaceAllMapped(RegExp(r'\{([a-z_]+)\}'), (m) {
    final key = m.group(1)!;
    if (!fallback.containsKey(key)) return m.group(0)!;
    final v = values[key];
    return (v != null && v.trim().isNotEmpty) ? v.trim() : fallback[key]!;
  });
}

const String _accented = 'àáảãạăằắẳẵặâầấẩẫậèéẻẽẹêềếểễệìíỉĩịòóỏõọôồốổỗộơờớởỡợùúủũụưừứửữựỳýỷỹỵđ';
final String _plain = '${'a' * 17}${'e' * 11}${'i' * 5}${'o' * 17}${'u' * 11}${'y' * 5}d';

/// Bỏ dấu tiếng Việt, chữ thường; giữ nguyên độ dài với chữ dựng sẵn (để vị trí khớp dùng lại được cho chữ gốc).
String foldVietnamese(String value) {
  final lower = value.toLowerCase();
  final out = StringBuffer();
  for (final ch in lower.split('')) {
    final i = _accented.indexOf(ch);
    out.write(i >= 0 ? _plain[i] : ch);
  }
  return out.toString();
}

/// Chuẩn hoá từ gõ tắt: không dấu, chữ thường, chỉ `a-z0-9-_`; rỗng = null (web `normalizeQuickReplyShortcut`).
String? normalizeQuickReplyShortcut(String? value) {
  if (value == null) return null;
  var s = foldVietnamese(value).trim().replaceFirst(RegExp(r'^/+'), '').trim();
  s = s.replaceAll(RegExp(r'\s+'), '-').replaceAll(RegExp(r'[^a-z0-9_-]'), '').replaceAll(RegExp(r'^-+|-+$'), '');
  if (s.length > kQuickReplyShortcutMax) s = s.substring(0, kQuickReplyShortcutMax);
  return s.isEmpty ? null : s;
}

/// Lọc mẫu theo chữ gõ sau "/" (web `filterQuickReplies`): khớp đầu từ gõ tắt, rồi đầu tên, rồi trong tên/từ gõ tắt, rồi trong nội dung;
/// không phân biệt dấu và khoảng trắng. Chuỗi rỗng = mọi mẫu (riêng trước chung, theo tên).
List<ConnectQuickReply> filterQuickReplies(List<ConnectQuickReply> items, String query, {int limit = 8}) {
  String squash(String v) => foldVietnamese(v).replaceAll(RegExp(r'\s+'), '');
  final needle = squash(query);
  final ranked = <({ConnectQuickReply item, int rank, int index})>[];
  for (var i = 0; i < items.length; i++) {
    final item = items[i];
    final shortcut = item.shortcut ?? '';
    final title = squash(item.title);
    var rank = -1;
    if (needle.isEmpty) {
      rank = item.scope == QuickReplyScope.personal ? 0 : 1;
    } else if (shortcut.startsWith(needle)) {
      rank = 0;
    } else if (title.startsWith(needle)) {
      rank = 1;
    } else if (shortcut.contains(needle) || title.contains(needle)) {
      rank = 2;
    } else if (squash(item.body).contains(needle)) {
      rank = 3;
    }
    if (rank >= 0) ranked.add((item: item, rank: rank, index: i));
  }
  ranked.sort((a, b) {
    final r = a.rank.compareTo(b.rank);
    if (r != 0) return r;
    final t = foldVietnamese(a.item.title).compareTo(foldVietnamese(b.item.title));
    return t != 0 ? t : a.index.compareTo(b.index);
  });
  return [for (final e in ranked.take(limit)) e.item];
}

/* ---------------------------------- Trạng thái đã gửi / đã xem ---------------------------------- */

enum ConnectReceiptState { sent, delivered, seen }

/// Vị trí đọc của một thành viên (từ `members[].lastReadAt/lastDeliveredAt` của trang tin).
class ConnectReceiptMember {
  const ConnectReceiptMember({required this.userId, this.lastReadAt, this.lastDeliveredAt});
  final String userId;
  final DateTime? lastReadAt;
  final DateTime? lastDeliveredAt;
}

/// ĐIỂM MÓC quyền riêng tư "Hiện “Đã xem”" (phần W1/M1): người này có cho người khác thấy "Đã xem" không. Vắng = có. Mọi dòng
/// "✓ Đã xem" của mobile đi qua [connectReceiptOf].
bool Function(ConnectReceiptMember member)? connectShowsReadReceipts;

/// Trạng thái tin CỦA MÌNH từ vị trí đọc của người khác (web `connectReceiptOf`): có người đọc tới sau lúc gửi = đã xem, có thiết bị
/// đã nhận = đã nhận, còn lại = đã gửi.
({ConnectReceiptState state, List<String> readers}) connectReceiptOf(DateTime createdAt, List<ConnectReceiptMember> members, String meId) {
  final me = meId.toLowerCase();
  final shows = connectShowsReadReceipts ?? (_) => true;
  final others = [for (final m in members) if (m.userId.toLowerCase() != me) m];
  bool after(DateTime? at) => at != null && !at.toUtc().isBefore(createdAt.toUtc());
  final readers = [for (final m in others) if (shows(m) && after(m.lastReadAt)) m.userId];
  if (readers.isNotEmpty) return (state: ConnectReceiptState.seen, readers: readers);
  final delivered = others.any((m) => after(m.lastDeliveredAt) || after(m.lastReadAt));
  return (state: delivered ? ConnectReceiptState.delivered : ConnectReceiptState.sent, readers: const []);
}

/// "10:42 ✓ Đã gửi" / "10:42 ✓ Đã nhận" / "10:42 ✓ Đã xem": chỉ MỘT dấu ✓ (chuẩn thao tác chat mục 3); giờ theo máy.
String connectBubbleReceiptText(DateTime createdAt, ConnectReceiptState state) {
  final t = createdAt.toLocal();
  final time = '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
  return switch (state) {
    ConnectReceiptState.seen => '$time ✓ Đã xem',
    ConnectReceiptState.delivered => '$time ✓ Đã nhận',
    ConnectReceiptState.sent => '$time ✓ Đã gửi',
  };
}

/* ----------------------------------------- Nguồn dữ liệu ----------------------------------------- */

/// Thao tác tin nhắn của MỘT phía (khách hoặc nhân viên) của một doanh nghiệp. `ApiConnectChatRepository` và bản mock cùng cài;
/// khung chat hỏi `repository is ConnectMessageActions` nên nguồn chưa có (bản giả trong test) thì ẩn các mục mới.
abstract class ConnectMessageActions {
  /// Phía nhân viên (`/api/platform/v1/connect`): có mẫu trả lời nhanh "/".
  bool get messageActionsStaffSide;

  Future<ConnectMessageSettingsView> messageSettings();

  /// `PUT|DELETE chat/messages/:id/save`; trả trạng thái đã lưu mới.
  Future<bool> setMessageSaved(String messageId, bool saved);

  /// `GET chat/saved-messages?conversationId=&before=&limit=` (mới lưu trước).
  Future<ConnectSavedMessagePage> savedMessages({String? conversationId, String? before, int? limit});

  /// `POST chat/messages/:id/hide`: Xoá với tôi (chỉ ẩn với chính người gọi).
  Future<void> hideMessage(String messageId);

  /// `POST chat/messages/:id/unread`: Đánh dấu chưa đọc TỪ tin này; trả số tin chưa đọc mới.
  Future<int> markUnreadFrom(String messageId);

  /// `GET chat/search?q=&before=&limit=`: tìm tin trên mọi hội thoại của người gọi.
  Future<ConnectMessageSearchPage> searchAllMessages(String query, {String? before, int? limit});

  /// `GET chat/search/files?q=&limit=`: tệp khớp tên trên mọi hội thoại của người gọi (mặc định 30, tối đa 50).
  Future<ConnectFileSearchPage> searchAllFiles(String query, {int? limit});

  // ---- chỉ nhân viên
  Future<ConnectQuickReplyList> quickReplies({String? query});
  Future<ConnectQuickReply> createQuickReply({required String title, required String body, String? shortcut, bool shared = false});
  Future<ConnectQuickReply> updateQuickReply(String id, {String? title, String? body, String? shortcut});
  Future<void> deleteQuickReply(String id);

  /// Tên công ty (biến `{ten_cong_ty}` của mẫu): nhân viên đọc `GET capabilities`; khách: rỗng.
  Future<String> companyName();
}
