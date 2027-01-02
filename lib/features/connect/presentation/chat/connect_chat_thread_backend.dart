import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../../call/domain/call_launch_inbox.dart';
import '../../../chat/data/models/chat_models.dart';
import '../../../chat/data/services/chat_image_compress.dart';
import '../../../chat/presentation/thread/chat_attachment_mime.dart';
import '../../../chat/data/services/chat_service.dart' show LocationGone;
import '../../../chat/data/services/live_location_service.dart';
import '../../../chat/presentation/thread/chat_thread_backend.dart';
import '../../../chat/presentation/thread/chat_thread_card_hooks.dart';
import '../../../chat/presentation/thread/core_chat_thread_backend.dart' show ChatUploadFailure;
import '../../../chat/presentation/widgets/components/chat_image_gallery_source.dart';
import '../../../chat/presentation/widgets/sheets/chat_thread_search_sheet.dart';
import '../../call/connect_goi_hop_api.dart';
import '../../call/connect_meeting_chat_card.dart';
import '../../data/connect_chat_mapper.dart';
import '../../data/connect_presence.dart';
import '../../data/api/connect_client_id.dart';
import '../../data/api/connect_http.dart' show ConnectApiException;
import '../../domain/connect_message_actions.dart';
import '../../domain/connect_models.dart';
import '../../domain/connect_repositories.dart';
import '../crm/connect_erp_chat_binding.dart';
import 'connect_chat_sheets.dart';
import 'connect_composer_triggers.dart';
import 'connect_conversation_info_parts.dart' show ConnectInfoExtrasBuilder;
import 'connect_quick_replies.dart';
import 'connect_saved_messages.dart';
import 'connect_group_avatar.dart';
import '../customer/cx_theme.dart' show cxRoute;
import 'connect_group_info_screen.dart';
import '../../data/api/connect_w3_api.dart';
import '../../domain/connect_w3_models.dart';
import '../w3/connect_group_events.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

/// Mốc nạp lùi đầu tiên của mục Ảnh/Video Connect cho [images] (đã xếp cũ → mới): máy chủ xếp theo (thứ tự tin, mã tệp) giảm dần nên
/// lấy mã tệp NHỎ NHẤT của tin cũ nhất đang có — trang sau chỉ gồm ảnh cũ hơn mọi ảnh đã có. Null khi chưa có ảnh nào.
String? connectGalleryOlderCursor(List<ChatGalleryImage> images) {
  if (images.isEmpty) return null;
  final oldest = images.first.messageId;
  final ids = [for (final i in images) if (i.messageId == oldest) i.attachment.id.toLowerCase()]..sort();
  return ids.first;
}

/// Đường gửi vị trí trực tiếp của kênh khách cho [LiveLocationService]: 403 / 404 (không còn quyền, tin không còn) là [LocationGone];
/// lỗi mạng trả null (thử lại ở nhịp sau).
class ConnectLiveLocationApi implements LiveLocationApi {
  const ConnectLiveLocationApi(this.repository);
  final ConnectChatRepository repository;

  @override
  Future<bool?> update(String conversationId, String messageId, LiveFix fix) async {
    try {
      return await repository.updateLiveLocation(conversationId, messageId, lat: fix.lat, lng: fix.lng, accuracy: fix.accuracy);
    } on ConnectApiException catch (e) {
      if (e.status == 403 || e.status == 404) throw const LocationGone();
      return null;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> stop(String conversationId, String messageId) async {
    try {
      await repository.stopLiveLocation(conversationId, messageId);
    } catch (_) {
      // Hết hạn tự dừng ở máy chủ.
    }
  }
}

/// Mã "người gõ" ẩn danh ở dòng "đang nhập" (nhân viên mà khách chưa được biết: máy chủ gửi `actorId: null`, không tên).
const String connectAnonymousTypingId = 'connect-typing-anonymous';

/// Chọn tệp để đính kèm (thay được khi test). Trả (tên, nội dung).
typedef ConnectFilePicker = Future<List<({String name, List<int> bytes})>> Function({required bool imagesOnly});

Future<List<({String name, List<int> bytes})>> _defaultPicker({required bool imagesOnly}) async {
  // Ảnh và video (máy chủ nhận video); iPhone trả bản tương thích (HEIC thành JPEG, HEVC thành H.264).
  final files = await FilePicker.pickFiles(
    type: imagesOnly ? FileType.media : FileType.any,
    darwinOptions: const DarwinOptions(assetRepresentationMode: DarwinAssetRepresentationMode.compatible),
  );
  final out = <({String name, List<int> bytes})>[];
  for (final f in files) {
    out.add((name: f.name, bytes: await f.readAsBytes()));
  }
  return out;
}

/// Nguồn thứ ba của `ChatThreadBackend` (cạnh chat nội bộ và chat công việc): hội thoại kênh khách ERP Connect, NGANG BẰNG chat nội bộ:
/// trả lời, sửa/thu hồi, cảm xúc, ghim tin, chuyển tiếp (chỉ trong kênh khách), @nhắc, tệp/ảnh, nhãn dán, vị trí, nhắc hẹn, tìm tin,
/// đã nhận/đã xem, đang gõ, cuộn tải thêm, quản lý nhóm theo vai trò. Dùng chung cho hai phía: KHÁCH (`selfId` = mã người tham gia của
/// khách trong doanh nghiệp) và NHÂN VIÊN trong tab "Khách hàng" (`selfId` = mã nhân viên). Không gọi API ERP nào: mọi thứ qua
/// [ConnectChatRepository]. Không có ghi chú nội bộ (không nằm trong DTO tin nhắn).
class ConnectChatThreadBackend extends ChatThreadBackend with ChatThreadCardHooks {
  ConnectChatThreadBackend({
    required this.repository,
    required this.conversationId,
    required String title,
    required this.selfId,
    List<ConnectParticipant> participants = const [],
    this.maxUploadBytes = 200 * 1024 * 1024,
    ConnectFilePicker? picker,
    this.isGroup = false,
    this.onLeftGroup,
    this.onRead,
    this.onSent,
    this.onDirectInfo,
    this.onOpenMessage,
    ConnectConversation? initialConversation,
    ConnectGroupW3Api? w3Api,
    this.erp,
    this.onOpenMemberDirect,
    this.subtitleOf,
    this.infoExtras,
    this.customerLayout = false,
    this.inlineCard,
  }) : _picker = picker ?? _defaultPicker,
       _w3Api = w3Api,
       _participants = List.of(participants),
       _state = initialConversation,
       _baseTitle = title,
       conversation = ChatConversation(
         id: conversationId,
         kind: kConnectConversationKind,
         title: title,
         memberIds: [for (final p in participants) p.id],
         memberCount: participants.length,
         createdAt: DateTime.fromMillisecondsSinceEpoch(0, isUtc: true).toIso8601String(),
       );

  final ConnectChatRepository repository;
  final String conversationId;
  final String selfId;
  final int maxUploadBytes;
  final bool isGroup;

  /// Gọi khi người dùng rời nhóm từ màn thông tin nhóm (để đóng màn chat).
  final VoidCallback? onLeftGroup;

  /// Gọi sau khi máy chủ đã ghi "đã đọc" (nhân viên: làm mới ngay số chưa đọc ở huy hiệu chat, tab, mục Khách hàng).
  final VoidCallback? onRead;

  /// Gọi sau khi gửi thành công (nhân viên: danh sách Khách hàng tải lại ngay để hội thoại vừa có tin lên đầu, không chờ tín hiệu realtime).
  final VoidCallback? onSent;

  @override
  void afterSent() => onSent?.call();

  /// Chat 1-1: bấm tiêu đề mở màn thông tin (khách: thông tin hội thoại; nhân viên: thông tin khách). Null là tiêu đề không bấm được.
  final Future<void> Function(BuildContext context, ConnectChatThreadBackend backend)? onDirectInfo;

  /// Mở tin [messageId] ở hội thoại KHÁC (bấm "Xem trong cuộc trò chuyện" ở "Tin nhắn đã lưu"); null = chỉ nhảy trong hội thoại này.
  final Future<void> Function(BuildContext context, String conversationId, String messageId)? onOpenMessage;

  /// Thẻ nghiệp vụ ERP (đơn hàng, hoá đơn, hợp đồng, công nợ, khuyến mãi...) và bảng chọn "#" của ô soạn. Null = không có (vẽ tin thẻ như chữ).
  final ConnectErpChatBinding? erp;

  /// Nhóm: bấm ảnh/tên người gửi để nhắn riêng (phía nhân viên: khách → hội thoại 1-1 với khách, đồng nghiệp → chat nội bộ 1-1, như web
  /// `onOpenDirect`). Null = ảnh/tên không bấm được (phía khách).
  final Future<void> Function(BuildContext context, ConnectParticipant participant)? onOpenMemberDirect;

  /// Dòng phụ ở đầu khung theo trạng thái hội thoại mới nhất (phía nhân viên: "Nhóm khách · 5 thành viên", "Chưa xác minh SĐT"...).
  final String? Function(ConnectConversation conversation)? subtitleOf;

  /// Phần thêm của màn thông tin (nhóm: truyền vào [ConnectGroupInfoScreen]; 1-1: nơi mở tự truyền vào màn của [onDirectInfo]).
  final ConnectInfoExtrasBuilder? infoExtras;

  /// Vỏ khách kiểu Zalo (khung dùng `kCxThreadLook`): màn thông tin nhóm là màn "Tuỳ chọn" (nút tròn, dòng có icon, vùng đỏ), mở trong theme khách.
  final bool customerLayout;

  @override
  Widget? buildMessageCard(BuildContext context, ChatMessage message, {required bool isMe, required VoidCallback refresh}) =>
      erp?.buildCard(context, conversationId, message, isMe: isMe, refresh: refresh);

  /// Thẻ trong bong bóng (vùng Cá nhân: tin chia sẻ bài Nhật ký `kind: social_post`); null = vẽ chữ dự phòng.
  final Widget? Function(BuildContext context, ChatMessage message, {required bool isMe})? inlineCard;

  @override
  Widget? buildInlineCard(BuildContext context, ChatMessage message, {required bool isMe}) => inlineCard?.call(context, message, isMe: isMe);

  /// "#" gắn đơn / chứng từ: chỉ phía nhân viên ERP. Phía khách (02/01/2027, user: "bỏ chức năng dấu # đơn hàng") không có nút / gõ "#";
  /// thẻ đơn nhân viên đã gửi vẫn vẽ và mở được ([buildMessageCard]).
  @override
  bool get supportsHashRefs => erp != null && erp!.hashRefsEnabled && composerLockedReason == null;

  @override
  Future<bool> openHashPicker(BuildContext context, {String query = ''}) async => erp == null ? false : erp!.openPicker(context, conversationId, query: query);

  /// Trạng thái hội thoại mới nhất (giải tán, thiết lập nhóm, vai trò, tên gợi nhớ): khoá ô soạn và tên đầu khung theo đó.
  ConnectConversation? _state;
  String? _liveTitle;
  final String _baseTitle;
  final ValueNotifier<int> _ui = ValueNotifier<int>(0);
  bool _uiDisposed = false;

  ConnectConversation? get state => _state;

  /// API phần W3 (sự kiện nhóm, lịch nhóm) theo đúng phía của [repository]; null khi nguồn không hỗ trợ.
  ConnectGroupW3Api? _w3Api;
  bool _w3Resolved = false;
  ConnectGroupW3Api? get w3Api {
    if (!_w3Resolved) {
      _w3Resolved = true;
      _w3Api ??= ConnectGroupW3Api.forRepository(repository);
    }
    return _w3Api;
  }

  /// Cập nhật trạng thái hội thoại (màn thông tin đổi tên gợi nhớ, nhóm giải tán...): đầu khung và ô soạn vẽ lại.
  void applyConversation(ConnectConversation c) {
    final before = (composerLockedReason, _liveTitle, liveSubtitle, _state?.avatarVersion, _state?.friendship, _state?.friendRequestId);
    _state = c;
    // 1-1: tên gợi nhớ nếu có, không thì giữ tên lúc mở (khách: tên nhân viên phụ trách). Nhóm: tên nhóm mới nhất.
    _liveTitle = c.isGroup ? c.title : (c.hasAlias ? c.alias!.trim() : _baseTitle);
    // Dải "Kết bạn" của chat người lạ (vùng Cá nhân) vẽ lại theo quan hệ mới nhất.
    if (!_uiDisposed && before != (composerLockedReason, _liveTitle, liveSubtitle, c.avatarVersion, c.friendship, c.friendRequestId)) _ui.value++;
  }

  /// Báo đầu khung vẽ lại khi trạng thái ngoài hội thoại đổi (vd. khách vừa bị khoá: dòng phụ đổi).
  void refreshHeader() {
    if (!_uiDisposed) _ui.value++;
  }

  @override
  Listenable? get uiChanges => _ui;

  @override
  String? get liveTitle => _liveTitle;

  /// Phía nhân viên: [subtitleOf] tự chen trạng thái trực tuyến (giữ "Đã khoá" / "Chưa mở link mời"). Phía khách: trạng thái của nhân viên
  /// đang trao đổi (1-1) khi máy chủ có.
  @override
  String? get liveSubtitle {
    final c = _state;
    if (subtitleOf != null) return c == null ? null : subtitleOf!(c);
    return presenceText;
  }

  /// Ảnh nhóm thật (API ảnh nhóm Connect, như dòng danh sách); 1-1 là chữ cái đầu của tên, kèm chấm xanh khi người bên kia trực tuyến.
  @override
  Widget? headerAvatar(BuildContext context, {required String displayName, required double size}) => ConnectOnlineDot(
    online: presence?.online ?? false,
    size: size,
    child: ConnectConversationAvatar(
      key: const Key('connectHeaderAvatar'),
      name: displayName,
      conversationId: conversationId,
      group: isGroup,
      avatarVersion: _state?.avatarVersion,
      repository: repository,
      size: size,
    ),
  );

  /// Nhóm đã giải tán: chỉ xem lịch sử. Nhóm tắt "thành viên gửi tin": chỉ trưởng/phó gửi.
  @override
  String? get composerLockedReason {
    final c = _state;
    if (c == null) return null;
    // Chat 1-1 cá nhân bị khoá vì chặn nhau (máy chủ `dissolvedAt`): không phải "nhóm giải tán".
    if (c.isDissolved && c.personalDirect) return 'Không nhắn được trong cuộc trò chuyện này.';
    if (c.isDissolved) return 'connect.group.dissolved_notice'.tr();
    if (c.isGroup && !connectMayPost(c.myRole, c.groupSettings)) return 'connect.group.post_locked'.tr();
    return null;
  }
  final ConnectFilePicker _picker;
  List<ConnectParticipant> _participants;
  ChatMessagePageData? _cache;

  @override
  final ChatConversation conversation;

  @override
  bool get isGroupThread => isGroup;

  // Chat kênh khách để lại dòng "Tin nhắn đã được thu hồi" như chat nội bộ.
  @override
  bool get tombstoneOnRecall => true;
  @override
  bool get supportsMentionAll => false;
  @override
  bool get usesStaffDirectory => false;
  @override
  String? get selfParticipantId => selfId;
  @override
  List<ChatPerson>? get participantDirectory => [for (final p in _participants) connectParticipantToPerson(p)];

  /// @nhắc: các thành viên khác trong hội thoại (không có danh bạ toàn nhân viên ERP).
  @override
  List<ChatPerson>? get mentionPeople => [for (final p in _participants) if (p.id != selfId) connectParticipantToPerson(p)];

  // Chức năng tuỳ nguồn: bản API thật chưa có nhắc hẹn / nhãn dán / vị trí thì ẩn thay vì lỗi (`ConnectChatCapabilities`).
  @override
  bool get supportsStickers => repository.capabilities.stickers;
  @override
  bool get supportsLocation => repository.capabilities.location;

  /// Vị trí trực tiếp 15 / 60 / 480 phút (svn-connect.md 4.3.6), ba phía; cập nhật / dừng / hành trình qua đường Connect của phía này.
  @override
  bool get supportsLiveLocation => repository.capabilities.location;

  @override
  String get liveLocationChannel => _registerLiveChannel();

  /// Gắn đường gửi của kênh trước khi bắt đầu chia sẻ (và nối lại các lần chia sẻ đã lưu của kênh này).
  String _registerLiveChannel() {
    final channel = repository.liveLocationChannel;
    // App khách không có ChatProvider (nơi chat nội bộ nối lại chia sẻ đã lưu): đọc lại một lần khi mở khung chat đầu tiên.
    if (!_liveResumed) {
      _liveResumed = true;
      unawaited(LiveLocationService.instance.resume());
    }
    LiveLocationService.instance.registerChannel(channel, ConnectLiveLocationApi(repository));
    return channel;
  }

  static bool _liveResumed = false;

  @override
  ChatLocationSource? get locationSource => _locationSource ??= ChatLocationSource(
    api: ConnectLiveLocationApi(repository),
    trail: (c, m) async {
      try {
        return await repository.locationTrail(c, m);
      } catch (_) {
        return null;
      }
    },
    changes: (c) => repository.events().where((e) => e.conversationId == c && e.kind == ConnectEventKind.message).map((_) {}),
  );
  ChatLocationSource? _locationSource;
  @override
  bool get supportsReminders => repository.capabilities.reminders;
  @override
  bool get hasMessageReminder => repository.capabilities.reminders;

  /// Tiêu đề nhóm bấm được -> thông tin nhóm (vai trò, thêm/bớt, link mời, rời nhóm, giải tán...). Chat 1-1: màn thông tin [onDirectInfo].
  @override
  Future<void> Function(BuildContext context)? get onHeaderTap => isGroup
      ? (context) async {
          Widget info(BuildContext _) => ConnectGroupInfoScreen(
            repository: repository,
            conversationId: conversationId,
            selfId: selfId,
            onConversationChanged: applyConversation,
            control: threadControl,
            extras: infoExtras,
            customer: customerLayout,
          );
          final left = await Navigator.of(context).push<bool>(customerLayout ? cxRoute(info) : MaterialPageRoute(builder: info));
          if (left == true) onLeftGroup?.call();
        }
      : (onDirectInfo == null ? null : (context) => onDirectInfo!(context, this));

  @override
  ChatMessagePageData? cachedPage() => _cache;

  /// Tin tự xoá của khách (có hạn / đã tự xoá): không đưa cho Trợ lý tóm tắt (khách đã chọn không lưu lâu).
  final Set<String> _ephemeral = {};

  /// Như web (`unread-summary.ts`): chỉ phía nhân viên.
  @override
  bool get supportsUnreadSummary => staffSide;

  @override
  bool unreadSummarizable(ChatMessage m) => super.unreadSummarizable(m) && !_ephemeral.contains(m.id);

  ChatMessagePageData _map(ConnectMessagePage page) {
    for (final m in page.messages) {
      if (m.expiresAt != null || m.autoDeleted) _ephemeral.add(m.id);
      if (m.saved) {
        _saved.add(m.id);
      } else {
        _saved.remove(m.id);
      }
    }
    if (page.participants.isNotEmpty) _participants = List.of(page.participants);
    final c = page.conversation;
    if (c != null) applyConversation(c);
    return connectPageToChat(page, conversation);
  }

  @override
  void dispose() {
    _uiDisposed = true;
    _ui.dispose();
    super.dispose();
  }

  @override
  Future<ChatMessagePageData?> loadLatest() async {
    try {
      return _cache = _map(await repository.loadMessages(conversationId));
    } catch (_) {
      return null;
    }
  }

  @override
  Future<ChatMessagePageData?> loadOlder(String beforeId) async {
    try {
      return _map(await repository.loadMessages(conversationId, beforeId: beforeId));
    } catch (_) {
      return null;
    }
  }

  Future<ChatSendResult> _send(Future<ConnectMessage> Function() call) async {
    try {
      return ChatSendResult(message: connectMessageToChat(await call()));
    } on ConnectApiException catch (e) {
      // Người lạ tắt "nhận tin nhắn từ người lạ" (403 `stranger_messages_off`) và các lỗi có câu của máy chủ: báo đúng câu đó.
      if (e.status == 403 && (e.message ?? '').trim().isNotEmpty) return ChatSendResult(errorMessage: e.message!.trim());
      return const ChatSendResult(errorMessage: 'Không gửi được tin nhắn. Vui lòng thử lại.');
    } catch (_) {
      return const ChatSendResult(errorMessage: 'Không gửi được tin nhắn. Vui lòng thử lại.');
    }
  }

  @override
  bool get supportsReplyToAttachment => true;

  @override
  Future<ChatSendResult> send({
    required String body,
    required List<String> mentions,
    String? replyToId,
    String? replyToAttachmentId,
    required List<String> attachmentIds,
    required String clientId,
  }) => _send(
    () => repository.sendMessage(
      conversationId: conversationId,
      body: body,
      attachmentIds: attachmentIds,
      clientId: clientId,
      replyToId: replyToId,
      replyToAttachmentId: replyToAttachmentId,
      mentions: mentions,
    ),
  );

  @override
  Future<ChatSendResult> sendSticker({required String sticker, String? replyToId, String? replyToAttachmentId, required String clientId}) => _send(
    () => repository.sendMessage(
      conversationId: conversationId,
      body: '',
      clientId: clientId,
      replyToId: replyToId,
      replyToAttachmentId: replyToAttachmentId,
      sticker: sticker,
    ),
  );

  /// Vị trí tĩnh, hoặc chia sẻ trực tiếp [liveMinutes] (15 / 60 / 480) — tin trả về có `location.liveUntil` để khung chat bắt đầu gửi vị trí.
  @override
  Future<ChatSendResult> sendLocation({
    required double lat,
    required double lng,
    double? accuracy,
    String? label,
    int? liveMinutes,
    required String clientId,
  }) => _send(
    () => repository.sendMessage(
      conversationId: conversationId,
      body: label ?? '',
      clientId: clientId,
      location: ConnectLocation(lat: lat, lng: lng, label: label, accuracy: accuracy, liveMinutes: liveMinutes),
    ),
  );

  @override
  Future<ChatEditResult> edit(String messageId, String body, List<String> mentions) async {
    try {
      final m = await repository.editMessage(messageId, body, mentions: mentions);
      return (message: connectMessageToChat(m), error: null);
    } catch (_) {
      return (message: null, error: 'Không sửa được tin nhắn.');
    }
  }

  @override
  Future<bool> remove(String messageId) async {
    try {
      await repository.recallMessage(messageId);
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<ChatMessage?> react(String messageId, String? reaction) async {
    try {
      return connectMessageToChat(await repository.reactToMessage(messageId, reaction));
    } catch (_) {
      return null;
    }
  }

  @override
  Future<ChatPinResult> setPinned(String messageId, {required bool pinned}) async {
    try {
      final pins = await repository.setMessagePinned(conversationId, messageId, pinned);
      return (
        pins: [for (final p in pins) ChatPinnedMessage(message: connectMessageToChat(p.message), pinnedBy: p.pinnedBy, pinnedAt: p.pinnedAt.toUtc().toIso8601String())],
        error: null,
      );
    } catch (_) {
      return (pins: null, error: 'Không ghim được tin nhắn.');
    }
  }

  @override
  Future<List<ChatAttachment>> pickAndUpload(BuildContext context, {required bool imagesOnly}) async {
    final files = await _picker(imagesOnly: imagesOnly);
    if (files.isEmpty) return const [];
    final uploaded = <ChatAttachment>[];
    var failed = 0;
    for (final f in files) {
      if (f.bytes.isEmpty) {
        failed++;
        continue;
      }
      try {
        final contentType = guessChatMimeType(f.name);
        // Nút "Ảnh, video": ảnh được nén trước khi tải lên (nút "Tệp" gửi nguyên bản); giới hạn dung lượng tính theo bản gửi đi.
        final compressed = imagesOnly ? await compressChatImage(f.bytes, fileName: f.name, contentType: contentType) : null;
        if ((compressed?.bytes.length ?? f.bytes.length) > maxUploadBytes) {
          failed++;
          continue;
        }
        final a = await repository.uploadAttachment(
          conversationId: conversationId,
          bytes: compressed?.bytes ?? f.bytes,
          fileName: compressed?.fileName ?? f.name,
          contentType: compressed?.contentType ?? contentType,
        );
        uploaded.add(connectAttachmentToChat(a));
      } catch (_) {
        failed++;
      }
    }
    if (failed > 0) throw ChatUploadFailure(failed);
    return uploaded;
  }

  @override
  Set<String> get pasteImageTypes => const {'image/png', 'image/jpeg', 'image/gif', 'image/webp'};

  @override
  Future<({ChatAttachment? attachment, String? error})> uploadPasted(List<int> bytes, String mimeType) async {
    try {
      final a = await repository.uploadAttachment(
        conversationId: conversationId,
        bytes: bytes,
        fileName: pastedImageFileName(mimeType),
        contentType: mimeType,
      );
      return (attachment: connectAttachmentToChat(a), error: null);
    } catch (_) {
      return (attachment: null, error: 'Không tải được ảnh vừa dán.');
    }
  }

  // Tin nhắn thoại (mẫu composer 🎤): máy chủ nhận tệp âm thanh như mọi đính kèm. Dùng chung đường tải đính kèm của kênh khách.
  @override
  bool get supportsVoiceMessages => true;

  @override
  Future<({ChatAttachment? attachment, String? error})> uploadVoice({required List<int> bytes, required String fileName, required String contentType}) async {
    try {
      final a = await repository.uploadAttachment(conversationId: conversationId, bytes: bytes, fileName: fileName, contentType: contentType);
      return (attachment: connectAttachmentToChat(a), error: null);
    } catch (_) {
      return (attachment: null, error: 'Không gửi được tin nhắn thoại.');
    }
  }

  /// Máy chủ Connect lưu mã tin dạng UUID (`connectWireClientId`): cùng mã gốc luôn ra cùng UUID.
  @override
  String wireClientId(String clientId) => connectWireClientId(clientId);

  @override
  void markRead(String lastMessageId) {
    unawaited(repository.markRead(conversationId, lastMessageId).then((_) => onRead?.call()).catchError((_) {}));
  }

  Timer? _viewingTimer;
  bool _disposedViewing = false;

  /// Nhịp "đang xem" mỗi 15 giây khi màn chat mở: máy chủ không đẩy thông báo cho hội thoại khách đang xem.
  void _beat() {
    if (_disposedViewing) return;
    unawaited(repository.markViewing(conversationId).catchError((_) {}));
    _viewingTimer = Timer(const Duration(seconds: 15), _beat);
  }

  @override
  VoidCallback subscribe(ChatThreadListener listener) {
    _loadMessageSettings();
    // Mở khung chat của kênh này: nối lại các lần chia sẻ vị trí trực tiếp đã lưu (mở lại app) qua đúng đường Connect.
    try {
      if (repository.capabilities.location) _registerLiveChannel();
    } catch (_) {}
    _disposedViewing = false;
    _viewingTimer?.cancel();
    _beat();
    final offPresence = _watchPresence();
    Timer? broadReload;
    final sub = repository.events().where((e) => e.conversationId == conversationId || e.conversationId.isEmpty).listen((e) {
      // Tín hiệu chung tới nhân viên (không kèm mã hội thoại): tin/hội thoại đổi thì tải lại khung đang mở (gom nhịp), "đã đọc" chung bỏ qua.
      if (e.conversationId.isEmpty) {
        if (e.kind == ConnectEventKind.message || e.kind == ConnectEventKind.conversation) {
          broadReload?.cancel();
          broadReload = Timer(const Duration(milliseconds: 350), () => listener.onChanged(const ChatThreadSignal(ChatThreadChange.reload)));
        }
        return;
      }
      switch (e.kind) {
        case ConnectEventKind.message:
        case ConnectEventKind.conversation:
          listener.onChanged(ChatThreadSignal(ChatThreadChange.reload, messageId: e.messageId, actorUserId: e.participantId));
        case ConnectEventKind.read:
          listener.onChanged(ChatThreadSignal(ChatThreadChange.read, actorUserId: e.participantId));
        case ConnectEventKind.typing:
          final who = e.participantId;
          // Tín hiệu của chính mình (máy chủ không gửi lại, phòng hờ): bỏ qua.
          if (who != null && who.toLowerCase() == selfId.toLowerCase()) return;
          // Nhân viên khách chưa được biết (`actorId: null`): một "người gõ" ẩn danh, hiện "Đang soạn tin...".
          final key = who ?? connectAnonymousTypingId;
          _typingNames[key] = who == null ? '' : _typingName(who, e.actorType, e.actorName);
          listener.onTyping(key, e.typing);
      }
    });
    return () {
      _disposedViewing = true;
      _viewingTimer?.cancel();
      broadReload?.cancel();
      offPresence();
      unawaited(sub.cancel());
    };
  }

  // ---- trạng thái trực tuyến (1-1; svn-connect.md 4.3.15)
  ConnectPresenceStore? _presence;

  /// Theo dõi trạng thái của người bên kia (chỉ 1-1); trả hàm huỷ. Nguồn chưa có thì bỏ qua (trạng thái là phụ, không làm hỏng khung chat).
  VoidCallback _watchPresence() {
    if (isGroup) return () {};
    try {
      final store = ConnectPresenceStore.of(repository);
      _presence = store;
      final off = store.watch([conversationId]);
      store.addListener(_onPresence);
      return () {
        store.removeListener(_onPresence);
        off();
      };
    } catch (_) {
      return () {};
    }
  }

  void _onPresence() {
    if (!_uiDisposed) _ui.value++;
  }

  /// Người bên kia (khách / nhân viên) đang trực tuyến hay lần cuối; null = không hiện gì (khách tắt, ngoài phạm vi, nhóm).
  ConnectPresence? get presence => isGroup ? null : _presence?.presenceOf(conversationId);

  /// "Đang trực tuyến" / "Hoạt động 5 phút trước"; null = giữ dòng phụ cũ.
  String? get presenceText => connectPresenceText(presence);

  @override
  void emitTyping(bool typing) {
    unawaited(repository.sendTyping(conversationId, typing).catchError((_) {}));
  }

  /// Tên người đang gõ theo mã (đã tra lúc nhận tín hiệu); rỗng = ẩn danh.
  final Map<String, String> _typingNames = {};

  /// Tra người gõ theo LOẠI + mã (`actorType` + `actorId`): thành viên hội thoại đúng loại, không thì tên máy chủ gửi kèm.
  String _typingName(String id, String? actorType, String? serverName) {
    final staff = actorType == null ? null : actorType == 'staff';
    for (final p in _participants) {
      if (p.id.toLowerCase() == id.toLowerCase() && (staff == null || p.isStaff == staff) && p.displayName.trim().isNotEmpty) return p.displayName;
    }
    final n = (serverName ?? '').trim();
    if (n.isNotEmpty) return n;
    return staff == true ? 'Nhân viên' : 'Khách';
  }

  @override
  String? typingNameOf(String userId) => _typingNames[userId];

  @override
  List<ChatMember> applyRead(List<ChatMember> members, List<ChatMessage> messages, ChatThreadSignal signal) {
    final who = signal.actorUserId;
    if (who == null) return members;
    final now = DateTime.now().toUtc().toIso8601String();
    return [
      for (final m in members)
        if (m.userId == who) ChatMember(userId: m.userId, role: m.role, lastReadAt: now, lastDeliveredAt: now) else m,
    ];
  }

  @override
  Future<String?> openSearch(BuildContext context) => showChatThreadSearchSheet(
    context,
    search: (q, {before}) async {
      final page = await repository.searchMessages(conversationId, q, beforeId: before);
      return (messages: [for (final m in page.messages) connectMessageToChat(m)], hasMore: page.hasMore);
    },
  );

  @override
  Future<void> forward(BuildContext context, ChatMessage message) async {
    final ok = await showConnectForwardSheet(context, repository: repository, messageId: message.id, currentConversationId: conversationId);
    if (ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Đã chuyển tiếp tin nhắn.'), behavior: SnackBarBehavior.floating));
    }
  }

  @override
  Future<void> openReminders(BuildContext context, {ChatMessage? message}) => showConnectRemindersSheet(
    context,
    repository: repository,
    conversationId: conversationId,
    messageId: message?.id,
    initialTitle: (message?.body.trim().isNotEmpty ?? false) ? message!.body.trim() : null,
  );

  /// Thẻ sự kiện nhóm (tin hệ thống `{type: 'group.event', eventId}`, mẫu màn 22) hoặc thẻ cuộc họp online
  /// (lời mời / nhắc giờ / huỷ / biên bản, tin hệ thống `connect.meeting`, mẫu màn 14).
  @override
  Widget? systemCard(BuildContext context, ChatMessage message) {
    // Thẻ cuộc họp online (m6) trước.
    final meeting = connectMeetingChatCardFor(message);
    if (meeting != null) return meeting;
    // Thẻ sự kiện nhóm (m3).
    final eventId = connectGroupEventIdOf(message.systemEvent);
    final api = w3Api;
    if (eventId == null || api == null) return null;
    return ConnectGroupEventCard(key: ValueKey('groupEvent_$eventId'), api: api, conversationId: conversationId, eventId: eventId, fallback: message.body);
  }

  /// 📅 "Lịch nhóm & sự kiện" (nhóm, phía NHÂN VIÊN): mục trong menu "⋯" của thanh đầu. Phía khách (02/01/2027): lịch, sự kiện nằm trong màn
  /// thông tin nhóm (khối "Lịch"), không ở thanh đầu.
  ChatThreadMenuAction _calendarAction(ConnectGroupW3Api api) => ChatThreadMenuAction(
    id: 'calendar',
    label: 'Lịch nhóm & sự kiện',
    slot: MobileIconSlots.connectGroupCalendar,
    icon: LucideIcons.calendarDays,
    run: (ctx) async {
      final c = _state;
      final canCreate = c == null || (!c.isDissolved && connectMayPin(c.myRole, c.groupSettings));
      await showConnectGroupCalendar(ctx, api: api, conversationId: conversationId, groupTitle: _liveTitle ?? _baseTitle, canCreate: canCreate);
      return null;
    },
  );

  /// Nút "Gọi" họp bằng link (chỉ nhân viên, chỉ NHÓM khách: hội thoại 1-1 gọi thoại/video thật qua `ConnectCallButtons`).
  @override
  List<Widget> headerActions(BuildContext context) => _callActions(context);

  /// Nút "Gọi" họp bằng link; có máy chủ họp thật (đợt 23/12, `ConnectGoiHop.staff()`) thì ẩn (nhóm gọi thật + "Họp online" thay thế).
  List<Widget> _callActions(BuildContext context) => !repository.capabilities.calls || !isGroup || ConnectGoiHop.staff() != null
      ? const []
      : [
          IconButton(
            key: const Key('callButton'),
            tooltip: 'connect.chat.call'.tr(),
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            icon: BrandSlotIcon.lucide(MobileIconSlots.connectActionCallLink, LucideIcons.video, size: 22, color: WebPalette.neutral600),
            onPressed: () async {
              final messenger = ScaffoldMessenger.of(context);
              try {
                final code = await repository.startCall(conversationId, title: conversation.title ?? '');
                if (code.isNotEmpty) CallLaunchInbox.putMeeting(code);
              } catch (_) {
                messenger.showSnackBar(SnackBar(content: Text('connect.inbox.error'.tr())));
              }
            },
          ),
        ];

  @override
  Future<String?> attachmentUrl(ChatAttachment attachment) => repository.attachmentUrl(attachment.id);

  @override
  Future<String?> attachmentDownloadUrl(ChatAttachment attachment) => repository.attachmentUrl(attachment.id, download: true);

  /// Màn xem ảnh lướt CẢ hội thoại (#44): ảnh các tin đã tải (luôn gồm phần mới nhất) rồi nạp lùi bằng mục Ảnh/Video của Connect
  /// (`GET .../shared?kind=media`, mốc `before` là mã tệp), không phải tải từng trang tin.
  @override
  ChatImageGallerySource? gallerySource({
    required List<ChatGalleryImage> seed,
    required List<ChatMessage> loaded,
    required bool hasOlder,
    String Function(String userId)? nameOf,
  }) {
    final images = chatGalleryMergeStable(const [], [...chatGalleryImagesOfMessages(loaded), ...seed]);
    return ChatOlderPagedGallery(
      seed: images,
      olderCursor: hasOlder ? connectGalleryOlderCursor(images) : null,
      nameOf: nameOf,
      loader: ({String? before, required int limit}) async {
        try {
          return connectSharedPageToChat(await repository.listShared(conversationId, ConnectSharedKind.media, before: before, limit: limit));
        } catch (_) {
          return null;
        }
      },
    );
  }

  /// API bảng tin của nhóm (một đối tượng cho cả khung chat).
  late final GroupBoardApi _boardApi = repository.groupBoard(conversationId);

  /// Nhóm khách: thanh bảng tin (ghi chú đang ghim, bình chọn đang mở) ở đầu khung qua API nhóm Connect, quyền theo nhóm (như GIS).
  @override
  ChatBoardAccess? boardAccess(ChatConversation conversation) {
    if (!isGroup || !repository.capabilities.groupBoard) return null;
    final c = _state;
    final me = _participants.where((p) => p.id.toLowerCase() == selfId.toLowerCase()).firstOrNull;
    final role = c?.myRole ?? me?.role ?? ConnectRole.member;
    final settings = c?.groupSettings ?? const ConnectGroupSettings();
    final live = !(c?.isDissolved ?? false);
    return ChatBoardAccess(
      api: _boardApi,
      canWrite: live && connectMayPin(role, settings),
      isAdmin: live && connectIsGroupAdmin(role),
      nameOf: (id) => _participants.where((p) => p.id == id).map((p) => p.displayName).firstOrNull ?? 'connect.group.someone'.tr(),
    );
  }

  /// Đặt ảnh làm ảnh nhóm (menu tin, màn xem ảnh): nhóm còn hoạt động, mình là trưởng/phó hoặc nhóm cho thành viên đổi ảnh (như web).
  @override
  bool get canSetGroupAvatar {
    if (!isGroup || !repository.capabilities.groupAvatar) return false;
    final c = _state;
    if (c != null) return !c.isDissolved && connectMayEditInfo(c.myRole, c.groupSettings);
    final me = _participants.where((p) => p.id.toLowerCase() == selfId.toLowerCase()).firstOrNull;
    return me != null && connectMayEditInfo(me.role, const ConnectGroupSettings());
  }

  /// Tải ảnh của người gửi khác: thay được khi test.
  ConnectBytesFetcher? avatarBytesFetcher;

  @override
  Future<String?> setGroupAvatar(ChatAttachment attachment, {String? senderId}) async {
    try {
      final v = await setConnectGroupAvatarFromAttachment(
        repository: repository,
        conversationId: conversationId,
        attachmentId: attachment.id,
        fileName: attachment.fileName,
        contentType: attachment.contentType,
        mine: senderId == null ? null : senderId.toLowerCase() == selfId.toLowerCase(),
        fetchBytes: avatarBytesFetcher,
      );
      final c = _state;
      if (c != null) applyConversation(c.copyWith(avatarVersion: v));
      return null;
    } catch (e) {
      return _errorText(e, 'connect.group.avatar_failed'.tr());
    }
  }

  /// Kênh khách không tạo chat 1-1 nội bộ qua API chat ERP: nhắn riêng đi qua [onOpenMemberDirect] (chỉ phía nhân viên, chỉ nhóm).
  @override
  Future<ChatConversation?> openDirect(String userId) async => null;

  @override
  bool canOpenSenderDirect(String userId) => isGroup && onOpenMemberDirect != null && userId.toLowerCase() != selfId.toLowerCase();

  /// Người gửi không còn trong nhóm (đã rời): coi như đồng nghiệp, như web (`customerIds` không có → `staff`).
  @override
  Future<bool> openSenderDirect(BuildContext context, String userId, String name) async {
    final open = onOpenMemberDirect;
    if (open == null || !canOpenSenderDirect(userId)) return true;
    final who = _participants.where((p) => p.id.toLowerCase() == userId.toLowerCase()).firstOrNull ??
        ConnectParticipant(id: userId, displayName: name, isStaff: true);
    await open(context, who);
    return true;
  }

  // ---------------------------------------------------------------- Thao tác tin theo mẫu màn 12 (web W2)

  /// Nguồn có thao tác tin nhắn (bản API thật và mock); nguồn giả trong test không có thì menu giữ như cũ.
  ConnectMessageActions? get messageActions => repository is ConnectMessageActions ? repository as ConnectMessageActions : null;

  /// Phía nhân viên (`/api/platform/v1/connect`).
  bool get staffSide => messageActions?.messageActionsStaffSide ?? false;

  final Set<String> _saved = {};
  int _recallWindow = kConnectDefaultRecallWindowMinutes;
  bool _recallLate = false;
  bool _settingsLoaded = false;

  void _loadMessageSettings() {
    final a = messageActions;
    if (a == null || _settingsLoaded) return;
    _settingsLoaded = true;
    unawaited(a.messageSettings().then((v) {
      _recallWindow = v.recallWindowMinutes;
      _recallLate = v.canRecallLate;
    }).catchError((Object _) {}));
  }

  static String _errorText(Object e, String fallback) => e is ConnectApiException && (e.message ?? '').trim().isNotEmpty ? e.message!.trim() : fallback;

  @override
  bool get supportsSaveMessage => messageActions != null;

  @override
  bool get supportsHideForMe => messageActions != null;

  @override
  bool get supportsMarkUnreadFrom => messageActions != null;

  @override
  bool isMessageSaved(String messageId) => _saved.contains(messageId);

  @override
  Future<String?> setMessageSaved(String messageId, bool saved) async {
    final a = messageActions;
    if (a == null) return super.setMessageSaved(messageId, saved);
    try {
      final now = await a.setMessageSaved(messageId, saved);
      now ? _saved.add(messageId) : _saved.remove(messageId);
      return null;
    } catch (e) {
      return _errorText(e, 'Không lưu được tin nhắn.');
    }
  }

  @override
  Future<String?> hideForMe(String messageId) async {
    final a = messageActions;
    if (a == null) return super.hideForMe(messageId);
    try {
      await a.hideMessage(messageId);
      _saved.remove(messageId);
      return null;
    } catch (e) {
      return _errorText(e, 'Không xoá được tin nhắn.');
    }
  }

  @override
  Future<String?> markUnreadFrom(String messageId) async {
    final a = messageActions;
    if (a == null) return super.markUnreadFrom(messageId);
    try {
      await a.markUnreadFrom(messageId);
      onRead?.call();
      return null;
    } catch (e) {
      return _errorText(e, 'Không đánh dấu chưa đọc được.');
    }
  }

  @override
  int get recallWindowMinutes => messageActions == null ? 0 : _recallWindow;

  @override
  bool get canRecallLate => _recallLate;

  @override
  Future<String?> recall(String messageId) async {
    try {
      await repository.recallMessage(messageId);
      _saved.remove(messageId);
      return null;
    } catch (e) {
      return _errorText(e, 'Không thể thu hồi tin nhắn.');
    }
  }

  /// Quyền riêng tư "Hiện “Đã xem”" (điểm móc [connectShowsReadReceipts]): người tắt thì không vào "Đã xem" của dòng trạng thái.
  @override
  bool showsReadReceiptOf(ChatMember member) {
    final shows = connectShowsReadReceipts;
    if (shows == null) return true;
    return shows(ConnectReceiptMember(
      userId: member.userId,
      lastReadAt: member.lastReadAt == null ? null : DateTime.tryParse(member.lastReadAt!),
      lastDeliveredAt: member.lastDeliveredAt == null ? null : DateTime.tryParse(member.lastDeliveredAt!),
    ));
  }

  /// Tên khách cho biến `{ten_khach}` (1-1: khách đối diện; nhóm: để trống thành "anh/chị").
  String? get customerName {
    if (isGroup) return null;
    for (final p in _participants) {
      if (!p.isStaff && p.id != selfId) return p.displayName;
    }
    return null;
  }

  /// Tên của chính mình (biến `{ten_nhan_vien}`).
  String? get selfName {
    for (final p in _participants) {
      if (p.id.toLowerCase() == selfId.toLowerCase()) return p.displayName;
    }
    return null;
  }

  @override
  List<ChatComposerTrigger> get composerTriggers {
    final a = messageActions;
    if (a == null) return const [];
    final out = <String, ChatComposerTrigger>{};
    if (staffSide) out['/'] = connectQuickReplyTrigger(this, a);
    for (final e in ConnectComposerTriggers.of(staff: staffSide).entries) {
      out[e.key] = e.value(this);
    }
    return out.values.toList();
  }

  @override
  List<ChatThreadMenuAction> threadMenuActions(BuildContext context) {
    final calendar = isGroup && staffSide && w3Api != null ? _calendarAction(w3Api!) : null;
    final a = messageActions;
    if (a == null) return [?calendar];
    return [
      ?calendar,
      ChatThreadMenuAction(
        id: 'saved',
        label: 'Tin nhắn đã lưu',
        slot: MobileIconSlots.connectToolsSavedMessages,
        icon: LucideIcons.star,
        run: (ctx) async {
          final pick = await Navigator.of(ctx).push<ConnectSavedPick>(
            MaterialPageRoute(
              builder: (_) => ConnectSavedMessagesScreen(
                sources: [ConnectSavedSource(key: 'self', actions: a, meId: selfId)],
                conversationId: conversationId,
                conversationTitle: liveTitle ?? _baseTitle,
                customerSide: !staffSide,
              ),
            ),
          );
          if (pick == null) return null;
          if (pick.conversationId == conversationId) return pick.messageId;
          final open = onOpenMessage;
          if (open != null && ctx.mounted) await open(ctx, pick.conversationId, pick.messageId);
          return null;
        },
      ),
      if (staffSide)
        ChatThreadMenuAction(
          id: 'quickReplies',
          label: 'Mẫu trả lời nhanh',
          slot: MobileIconSlots.connectToolsQuickReplies,
          icon: LucideIcons.messageSquareText,
          run: (ctx) async {
            await openConnectQuickRepliesManager(ctx, a);
            return null;
          },
        ),
    ];
  }

  /// Nhảy tới tin chưa tải (tin ghim, trích dẫn, kết quả tìm, mở từ Hub): tải lùi từng trang tới khi thấy như web (tối đa
  /// [kChatJumpMaxPages] trang, tiếp từ [oldestLoadedId] nếu khung đã có nhiều trang).
  @override
  Future<ChatMessagePageData?> loadAround(String messageId, {String? oldestLoadedId}) async {
    try {
      return await chatPageBackTo(
        messageId,
        oldestLoadedId: oldestLoadedId,
        fetch: (before) async => _map(await repository.loadMessages(conversationId, beforeId: before)),
      );
    } catch (_) {
      return null;
    }
  }
}
