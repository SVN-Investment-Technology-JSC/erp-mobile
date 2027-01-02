import 'package:flutter/material.dart';
import '../../data/models/chat_models.dart';
import '../../data/services/chat_service.dart';
import '../../data/services/live_location_service.dart' show ChatLocationSource, kLiveChatChannel;
export '../../data/services/live_location_service.dart' show ChatLocationSource, kLiveChatChannel;
import '../widgets/components/chat_group_board_bar.dart';
import '../widgets/components/chat_image_gallery_source.dart';
import 'chat_composer_trigger.dart';
import 'chat_thread_control.dart';

export '../widgets/components/chat_group_board_bar.dart' show ChatBoardAccess;
export 'chat_composer_trigger.dart';
export 'chat_thread_control.dart';

/// Kết quả ghim / bỏ ghim: danh sách ghim mới hoặc lời nhắn lỗi.
typedef ChatPinResult = ({List<ChatPinnedMessage>? pins, String? error});

/// Kết quả sửa tin: tin đã sửa hoặc lời nhắn lỗi.
typedef ChatEditResult = ({ChatMessage? message, String? error});

/// Kết quả tìm tin trong luồng (mới → cũ).
typedef ChatSearchPage = ({List<ChatMessage> messages, bool hasMore});

/// Loại thay đổi mà tín hiệu realtime báo cho một luồng đang mở.
enum ChatThreadChange {
  /// Có tin mới / sửa / xoá / cảm xúc / ghim: tải lại trang mới nhất (đã gộp tín hiệu).
  reload,

  /// Ai đó vừa đọc tới một tin: cập nhật "Đã xem" tại chỗ, không tải lại.
  read,

  /// Một tin vừa bị xoá hẳn (chat công việc): bỏ khỏi danh sách ngay.
  deleted,
}

class ChatThreadSignal {
  final ChatThreadChange change;
  final String? messageId;
  final String? actorUserId;

  const ChatThreadSignal(this.change, {this.messageId, this.actorUserId});
}

/// Các callback màn thread đăng ký với [ChatThreadBackend.subscribe].
class ChatThreadListener {
  final void Function(ChatThreadSignal signal) onChanged;
  final void Function(String userId, bool typing) onTyping;
  final VoidCallback onReconnected;

  const ChatThreadListener({required this.onChanged, required this.onTyping, required this.onReconnected});
}

/// Lớp trừu tượng giữa màn thread (giao diện kiểu Messenger dùng chung) và nguồn dữ liệu:
/// chat nội bộ (`/api/platform/v1/chat`) hoặc chat công việc / dự án (`/api/workspace/v1/chat`).
/// Giống web: một khung chat, hai nguồn, nơi nào chưa hỗ trợ thì trả `false`/`null` để màn ẩn tính năng.
abstract class ChatThreadBackend {
  /// Hội thoại (hoặc kênh công việc dựng giả) mà màn thread hiển thị.
  ChatConversation get conversation;

  /// Điều khiển khung chat đang mở (tin ghim, tới tin, bỏ ghim, tìm tin) cho các màn nguồn mở từ khung (thông tin khách / nhóm khách).
  /// Khung chat gắn khi mở, gỡ khi đóng; null khi chưa mở.
  ChatThreadControl? threadControl;

  /// Chat công việc / dự án xoá tin là xoá hẳn; chat nội bộ để lại dòng "Tin nhắn đã được thu hồi".
  bool get tombstoneOnRecall;

  /// `@all` dùng được (nhóm, cuộc chung, kênh công việc/dự án), không dùng ở 1-1.
  bool get supportsMentionAll;

  /// Có màn thông tin hội thoại (chỉ chat nội bộ).
  bool get hasInfoScreen => false;

  /// Hội thoại nhóm (khung kiểu Zalo: tên người gửi chỉ hiện ở nhóm). Nguồn khác tự xác định nhóm thì ghi đè.
  bool get isGroupThread => conversation.kind == 'group' || conversation.kind == 'company';

  /// Có nút "Gửi ảnh" riêng cạnh nút đính kèm tệp (chat công việc dùng chung một hộp tải tài liệu).
  bool get hasImageButton => true;

  /// Có "Nhắc về tin này" trong menu tin nhắn.
  bool get hasMessageReminder => true;

  // ---- Điểm tiêm phụ thuộc cho nguồn KHÔNG thuộc ERP (kênh khách ERP Connect). Mặc định giữ nguyên hành vi chat nội bộ.

  /// Dùng danh bạ nhân viên của ERP (`ChatProvider.people`, biệt danh, hiện diện). Nguồn kênh khách đặt `false`:
  /// khung chat không gọi API ERP nào để tải danh bạ/biệt danh.
  bool get usesStaffDirectory => true;

  /// Mã người dùng hiện tại trong hội thoại này; null là lấy từ `AuthProvider.userId` (nhân viên ERP).
  String? get selfParticipantId => null;

  /// Danh sách người tham gia để tra tên người gửi; null là dùng danh bạ công ty của `ChatProvider`.
  List<ChatPerson>? get participantDirectory => null;

  /// Phản ứng cảm xúc, ghim, chuyển tiếp, trả lời, sửa/xoá tin, tìm tin, nhắc hẹn trên thanh tiêu đề.
  bool get supportsReactions => true;
  bool get supportsReply => true;

  /// Trả lời đúng MỘT ảnh/tệp của tin (máy chủ nhận `replyToAttachmentId`): chat nội bộ và kênh khách. Chat công việc chưa có: trả
  /// lời cả tin (trích dẫn lấy ảnh đầu).
  bool get supportsReplyToAttachment => false;
  bool get supportsPins => true;
  bool get supportsForward => true;
  bool get supportsEditAndRemove => true;
  bool get supportsSearch => true;
  bool get supportsReminders => true;

  /// Có chia sẻ vị trí / hành trình (chat nội bộ).
  bool get supportsLocation => false;

  /// Có chia sẻ vị trí TRỰC TIẾP (15 / 60 / 480 phút) ngoài vị trí tĩnh.
  bool get supportsLiveLocation => true;

  /// Kênh ghi vào [LiveShare] (đường gửi cập nhật vị trí trực tiếp); chat nội bộ [kLiveChatChannel].
  String get liveLocationChannel => kLiveChatChannel;

  /// Dừng / hành trình / bản đồ riêng của nguồn (chat với khách); null là chat nội bộ.
  ChatLocationSource? get locationSource => null;

  /// Gửi vị trí (tĩnh hoặc chia sẻ trực tiếp). Chỉ gọi khi [supportsLocation].
  Future<ChatSendResult> sendLocation({
    required double lat,
    required double lng,
    double? accuracy,
    String? label,
    int? liveMinutes,
    required String clientId,
  }) async => const ChatSendResult(errorMessage: 'Kênh này chưa hỗ trợ chia sẻ vị trí.');

  /// Có nhãn dán (chat nội bộ).
  bool get supportsStickers => false;

  /// Gửi nhãn dán [sticker] (`noto-1f600`). Chỉ gọi khi [supportsStickers]. [replyToAttachmentId]: ảnh/tệp được trả lời trong tin
  /// [replyToId] (chỉ khi [supportsReplyToAttachment]).
  Future<ChatSendResult> sendSticker({required String sticker, String? replyToId, String? replyToAttachmentId, required String clientId}) async =>
      const ChatSendResult(errorMessage: 'Kênh này chưa hỗ trợ nhãn dán.');

  /// Người để gợi ý `@`; null là dùng danh bạ toàn công ty của [ChatProvider].
  List<ChatPerson>? get mentionPeople => null;

  /// "Trợ lý tóm tắt tin chưa đọc" (web, khoá `chat.unread.summary`): khung này có thẻ "Tóm tắt N tin chưa đọc" khi mở cuộc có nhiều tin chưa đọc.
  bool get supportsUnreadSummary => false;

  /// Tin được đưa cho Trợ lý tóm tắt: tin chữ còn nội dung.
  bool unreadSummarizable(ChatMessage m) => m.kind == 'text' && !m.isDeleted && m.body.trim().isNotEmpty;

  /// Tin đã tải gần nhất (cache), hiện ngay khi mở màn.
  ChatMessagePageData? cachedPage() => null;

  /// Trang mới nhất; null là tải lỗi (giữ nguyên dữ liệu đang có).
  Future<ChatMessagePageData?> loadLatest();

  /// Trang liền trước tin có id [beforeId].
  Future<ChatMessagePageData?> loadOlder(String beforeId);

  /// Luồng "từ tin [messageId] tới mới nhất" để nhảy tới tin chưa tải (bấm tin ghim, trích dẫn, kết quả tìm); null là không hỗ trợ / không
  /// có. [oldestLoadedId]: tin cũ nhất khung đang có, để tải lùi tiếp từ đó thay vì tải lại các trang đã có.
  Future<ChatMessagePageData?> loadAround(String messageId, {String? oldestLoadedId}) async => null;

  /// Gửi tin. [replyToAttachmentId]: ảnh/tệp được trả lời trong tin [replyToId] (chỉ khi [supportsReplyToAttachment]).
  Future<ChatSendResult> send({
    required String body,
    required List<String> mentions,
    String? replyToId,
    String? replyToAttachmentId,
    required List<String> attachmentIds,
    required String clientId,
  });

  Future<ChatEditResult> edit(String messageId, String body, List<String> mentions);

  /// Thu hồi (chat nội bộ) hoặc xoá hẳn (chat công việc).
  Future<bool> remove(String messageId);

  Future<ChatMessage?> react(String messageId, String? reaction);

  Future<ChatPinResult> setPinned(String messageId, {required bool pinned});

  /// Mở bộ chọn tệp / ảnh và tải lên; trả các tệp đã sẵn sàng để đính kèm (rỗng nếu huỷ hoặc lỗi).
  Future<List<ChatAttachment>> pickAndUpload(BuildContext context, {required bool imagesOnly});

  /// Có mục "Tài liệu dự án" trong menu ⋯ của ô soạn (trao đổi dự án / công việc): đính kèm tài liệu có sẵn, không tải lại.
  bool get supportsProjectDocuments => false;

  /// Chọn tài liệu có sẵn để đính kèm theo tham chiếu (không bị dọn khi bỏ khỏi ô soạn); rỗng là không chọn gì.
  Future<List<ChatAttachment>> pickProjectDocuments(BuildContext context) async => const [];

  /// Loại ảnh nhận khi dán / chèn từ bàn phím (rỗng là không hỗ trợ).
  Set<String> get pasteImageTypes => const {};

  /// Tải một ảnh dán từ bàn phím (Gboard, bộ nhớ tạm) lên để đính kèm như web dán ảnh vào khung soạn.
  Future<({ChatAttachment? attachment, String? error})> uploadPasted(List<int> bytes, String mimeType) async =>
      (attachment: null, error: 'Khung chat này chưa nhận dán ảnh.');

  /// Có ghi âm tin nhắn thoại (nút 🎤 nhấn giữ ở ô soạn) không.
  bool get supportsVoiceMessages => false;

  /// Tải một đoạn ghi âm (m4a/aac) lên để gửi như tệp đính kèm thoại. Chỉ gọi khi [supportsVoiceMessages].
  Future<({ChatAttachment? attachment, String? error})> uploadVoice({required List<int> bytes, required String fileName, required String contentType}) async =>
      (attachment: null, error: 'Khung chat này chưa hỗ trợ tin nhắn thoại.');

  /// Bỏ một tệp đã tải lên mà chưa gửi (chat công việc dọn tệp mồ côi).
  Future<void> discardAttachment(ChatAttachment attachment) async {}

  /// Báo đã đọc tới tin [lastMessageId]. Khung chat chỉ gọi khi người xem đang ở cuối dải tin (như web).
  void markRead(String lastMessageId);

  /// Mã tin của máy gửi như máy chủ lưu (`ChatMessage.clientId` của tin trả về) cho mã [clientId] khung chat tạo; mặc định giữ nguyên.
  String wireClientId(String clientId) => clientId;

  /// Gọi sau khi gửi thành công (làm mới danh sách hội thoại bên ngoài).
  void afterSent() {}

  /// Đăng ký nghe realtime; trả hàm huỷ.
  VoidCallback subscribe(ChatThreadListener listener);

  /// Báo "đang nhập".
  void emitTyping(bool typing);

  /// Tên hiện ở dòng "… đang nhập" cho mã người gõ [userId] (nguồn biết tên kèm tín hiệu); null là để khung chat tự tra.
  /// Chuỗi RỖNG = người gõ không được lộ tên (kênh khách: nhân viên khách chưa biết) — khung chat hiện "Đang soạn tin...".
  String? typingNameOf(String userId) => null;

  /// Cập nhật mốc đọc theo tín hiệu `read`; mặc định không đổi.
  List<ChatMember> applyRead(List<ChatMember> members, List<ChatMessage> messages, ChatThreadSignal signal) => members;

  /// Mở tìm tin; trả id tin được chọn.
  Future<String?> openSearch(BuildContext context);

  /// Chuyển tiếp một tin sang cuộc khác.
  Future<void> forward(BuildContext context, ChatMessage message);

  /// Mở danh sách nhắc hẹn (kèm tin nguồn nếu có).
  Future<void> openReminders(BuildContext context, {ChatMessage? message});

  /// Lấy đường dẫn XEM một tệp đính kèm (URL ký inline).
  Future<String?> attachmentUrl(ChatAttachment attachment);

  /// Đường dẫn TẢI VỀ (nút "Tải về"); mặc định dùng chung đường dẫn xem.
  Future<String?> attachmentDownloadUrl(ChatAttachment attachment) => attachmentUrl(attachment);

  /// Bản PDF xem trước của tệp Office đời cũ (`.doc .xls .ppt .pptx .odt .ods .odp .rtf`); lỗi là lời nhắn tiếng Việt.
  Future<({String? url, String? error})> attachmentPdfPreview(ChatAttachment attachment) async =>
      (url: null, error: 'Chưa xem trước được loại tệp này, hãy tải về.');

  /// Mở (hoặc tạo) chat 1-1 với [userId] khi bấm avatar / tên người gửi (web `onOpenDirect`).
  Future<ChatConversation?> openDirect(String userId) => ChatService().createDirectChat(userId);

  /// Bấm avatar / tên người gửi [userId] có mở chat riêng không (false: avatar / tên không bấm được).
  bool canOpenSenderDirect(String userId) => true;

  /// Nguồn tự mở chat riêng với người gửi (kênh khách: khách → hội thoại 1-1 với khách, đồng nghiệp → chat nội bộ 1-1). Trả `true` khi
  /// đã xử lý; `false` là để khung chat mở chat 1-1 nội bộ qua [openDirect].
  Future<bool> openSenderDirect(BuildContext context, String userId, String name) async => false;

  /// Ảnh ở đầu khung riêng của nguồn (kênh khách: ảnh nhóm thật qua API ảnh nhóm Connect); null là ảnh hội thoại mặc định.
  Widget? headerAvatar(BuildContext context, {required String displayName, required double size}) => null;

  /// Dòng phụ ở đầu khung, thay dòng phụ lúc mở (kênh khách: "Nhóm khách · 5 thành viên", "Chưa xác minh SĐT"); null là giữ nguyên.
  /// Đổi thì báo qua [uiChanges].
  String? get liveSubtitle => null;

  /// Nguồn ảnh của màn xem ảnh cho CẢ cuộc ([seed]: ảnh của tin vừa bấm; [loaded]: các tin đang có, luôn gồm tin mới nhất; [hasOlder]:
  /// còn tin cũ hơn chưa tải). Null là để khung chat tự chọn (chat nội bộ: mục Ảnh/Video của hội thoại; chat công việc: ảnh các tin đã tải).
  ChatImageGallerySource? gallerySource({
    required List<ChatGalleryImage> seed,
    required List<ChatMessage> loaded,
    required bool hasOlder,
    String Function(String userId)? nameOf,
  }) => null;

  /// Bảng tin nhóm (ghi chú, bình chọn) cho thanh ở đầu khung của [conversation] (bản mới nhất khung chat có), như web `BoardBar`; null
  /// là không có (1-1, chat công việc).
  ChatBoardAccess? boardAccess(ChatConversation conversation) => null;

  /// Người xem đặt được một ảnh trong tin làm ảnh nhóm QUA NGUỒN NÀY (kênh khách: trưởng/phó nhóm, hoặc nhóm cho thành viên đổi ảnh).
  /// Chat nội bộ để `false`: khung chat tự xét nhóm và gọi API nhóm nội bộ như cũ.
  bool get canSetGroupAvatar => false;

  /// Đặt ảnh [attachment] (trong tin của [senderId], null là chưa biết) làm ảnh nhóm; trả lời nhắn lỗi, hoặc null khi xong.
  Future<String?> setGroupAvatar(ChatAttachment attachment, {String? senderId}) async => 'Không đặt được ảnh nhóm.';

  /// Việc làm khi bấm vào tiêu đề khung chat (chat công việc: nhảy sang dự án); null là tiêu đề không bấm được.
  /// Khung chat vẽ thêm mũi tên `›` bên phải tiêu đề để người dùng biết bấm được.
  Future<void> Function(BuildContext context)? get onHeaderTap => null;

  /// Nút phụ trên thanh tiêu đề (vd. "Chi tiết công việc").
  List<Widget> headerActions(BuildContext context) => const [];

  /// Thẻ riêng cho một tin hệ thống (vd. thẻ sự kiện nhóm `systemEvent.type == 'group.event'` hoặc thẻ cuộc họp online của kênh khách);
  /// null là vẽ dòng chữ hệ thống như cũ.
  Widget? systemCard(BuildContext context, ChatMessage message) => null;

  /// Báo khung chat vẽ lại khi [liveTitle] / [composerLockedReason] đổi (vd. đổi tên gợi nhớ, nhóm vừa giải tán); null là không đổi.
  Listenable? get uiChanges => null;

  /// Tên hiện ở đầu khung (thay tên lúc mở); null là giữ tên đang có.
  String? get liveTitle => null;

  /// Khoá ô soạn tin kèm lý do (vd. "Nhóm đã giải tán"); null là gửi được bình thường.
  String? get composerLockedReason => null;

  // ---- Thao tác tin của menu dùng chung (docs/chat-thao-tac-chuan.md §2). Nguồn nào chưa có thì để `false`: mục tương ứng ẨN.

  /// Có "Lưu tin nhắn" / "Bỏ lưu tin nhắn" (chat nội bộ, kênh khách).
  bool get supportsSaveMessage => false;

  /// Có "Xoá chỉ ở phía tôi" (chat nội bộ, kênh khách).
  bool get supportsHideForMe => false;

  /// Có "Đánh dấu chưa đọc" từ một tin (chat nội bộ, kênh khách).
  bool get supportsMarkUnreadFrom => false;

  /// Tin đã được người xem lưu chưa ("Lưu tin nhắn" / "Bỏ lưu tin nhắn").
  bool isMessageSaved(String messageId) => false;

  /// Lưu / bỏ lưu; trả lời nhắn lỗi hoặc null khi xong.
  Future<String?> setMessageSaved(String messageId, bool saved) async => 'Khung chat này chưa hỗ trợ lưu tin nhắn.';

  /// Xoá chỉ ở phía tôi; trả lời nhắn lỗi hoặc null.
  Future<String?> hideForMe(String messageId) async => 'Khung chat này chưa hỗ trợ xoá ở phía bạn.';

  /// Đánh dấu chưa đọc TỪ tin này; trả lời nhắn lỗi hoặc null (khung chat đóng lại để dấu chưa đọc còn đó).
  Future<String?> markUnreadFrom(String messageId) async => 'Khung chat này chưa hỗ trợ đánh dấu chưa đọc.';

  /// Thời hạn thu hồi (phút, 0 = không giới hạn) và quyền thu hồi quá hạn: quá hạn thì mục "Thu hồi" mờ kèm "Quá hạn".
  int get recallWindowMinutes => 0;
  bool get canRecallLate => false;

  /// Thu hồi kèm lời nhắn lỗi của máy chủ (vd. 409 quá hạn); mặc định gọi [remove].
  Future<String?> recall(String messageId) async => await remove(messageId) ? null : 'Không thể thu hồi tin nhắn.';

  /// Người này có cho người khác thấy "Đã xem" không (quyền riêng tư); mặc định có.
  bool showsReadReceiptOf(ChatMember member) => true;

  /// Bảng chọn theo ký tự gợi mở ("/" mẫu trả lời, "#" chứng từ); rỗng là không có.
  List<ChatComposerTrigger> get composerTriggers => const [];

  /// Mục thêm vào menu "⋯" ở đầu khung (vd. "Tin nhắn đã lưu", "Mẫu trả lời nhanh"); chỉ hiện khi khung dùng menu công cụ.
  List<ChatThreadMenuAction> threadMenuActions(BuildContext context) => const [];

  void dispose() {}
}

/// Gộp [incoming] vào [current]: trùng id lấy bản mới, sắp theo thời gian rồi id; bỏ tin đã xoá nếu [dropDeleted].
/// Tin không đổi giữ nguyên đối tượng cũ để danh sách không vẽ lại thừa.
List<ChatMessage> mergeChatMessages(List<ChatMessage> current, List<ChatMessage> incoming, {bool dropDeleted = false}) {
  final byId = <String, ChatMessage>{for (final m in current) m.id: m};
  for (final m in incoming) {
    final existing = byId[m.id];
    if (existing != null && chatMessageSignature(existing) == chatMessageSignature(m)) continue;
    byId[m.id] = m;
  }
  final merged = byId.values.where((m) => !(dropDeleted && m.isDeleted)).toList()
    ..sort((a, b) {
      final byTime = a.createdAt.compareTo(b.createdAt);
      return byTime != 0 ? byTime : a.id.compareTo(b.id);
    });
  return merged;
}

/// Số trang tối đa khi tải lùi tìm một tin chưa tải (như web `MAX_JUMP_PAGES`).
const int kChatJumpMaxPages = 30;

/// Tìm tin [messageId] chưa tải như web `jumpTo` (`thread-view.tsx`): trang mới nhất (tin có thể mới hơn phần đang có), rồi tải lùi từng trang
/// `fetch(before: tin cũ nhất)` — bắt đầu từ [oldestLoadedId] (tin cũ nhất khung đang hiện) nếu có — cho tới khi gặp, tối đa [maxPages] trang.
/// Trả MỌI tin đã tải (gộp theo thời gian; khung tự gộp với phần đang có), `hasMore` của trang cũ nhất đã tải, thành viên / ghim của trang mới
/// nhất. null khi lỗi mạng hoặc thật sự không thấy (đã thu hồi, trước mốc xoá hội thoại, quá xa).
Future<ChatMessagePageData?> chatPageBackTo(
  String messageId, {
  required Future<ChatMessagePageData?> Function(String? before) fetch,
  String? oldestLoadedId,
  int maxPages = kChatJumpMaxPages,
}) async {
  bool has(List<ChatMessage> list) => list.any((m) => m.id == messageId);
  final latest = await fetch(null);
  if (latest == null) return null;
  var all = mergeChatMessages(const [], latest.messages);
  var hasMore = latest.hasMore;
  // Khung đã có từ [oldestLoadedId] tới mới nhất: tải lùi tiếp từ đó (chỉ khi trang mới nhất chưa đi xa hơn).
  final from = oldestLoadedId;
  var cursor = all.isEmpty ? from : all.first.id;
  if (from != null && !all.any((m) => m.id == from)) {
    cursor = from;
    hasMore = true;
  }
  for (var page = 0; page < maxPages && !has(all) && hasMore && cursor != null; page++) {
    final older = await fetch(cursor);
    if (older == null) return null;
    hasMore = older.hasMore;
    final before = all.length;
    all = mergeChatMessages(all, older.messages);
    // Máy chủ không trả thêm tin nào cũ hơn: dừng (tránh lặp mãi một trang).
    if (all.length == before || older.messages.isEmpty) break;
    cursor = all.first.id;
  }
  if (!has(all)) return null;
  return ChatMessagePageData(conversation: latest.conversation, messages: all, members: latest.members, pins: latest.pins, hasMore: hasMore);
}

/// Dấu vết nội dung hiển thị của một tin (so sánh khi gộp, bắt cả sửa, xoá, cảm xúc).
String chatMessageSignature(ChatMessage m) {
  final reactions = [for (final r in m.reactions) '${r.reaction}:${(List<String>.of(r.userIds)..sort()).join(",")}']
    ..sort();
  // Thẻ ERP được máy chủ cập nhật tại chỗ (cùng mã tin): so cả mốc cập nhật và trạng thái đã chốt của thẻ.
  final card = m.erpCard == null ? '' : '|${m.erpCard!['updatedAt']}|${m.erpCard!['resolved'] != null}|${m.erpCard!['status']}';
  return '${m.id}|${m.updatedAt}|${m.body}|${m.isDeleted}|${m.isEdited}|${m.attachments.length}|${reactions.join(";")}$card';
}
