import '../widgets/chat_bubble_logic.dart';
import '../../../notifications/domain/chat_push_logic.dart';
import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import '../../../../core/realtime/realtime_service.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../../../../core/i18n/app_i18n.dart';
import '../../data/models/chat_models.dart';
import '../../data/services/chat_draft_store.dart';
import '../../data/services/chat_image_compress.dart';
import '../../data/services/chat_draft_logic.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../providers/chat_provider.dart';
import '../chat_call_hooks.dart';
import '../../../../core/utils/user_resolver.dart';
import '../../../../core/theme/colors.dart';
import '../../../../core/theme/text_scale.dart';
import '../../../../shared/widgets/user_avatar.dart';
import '../widgets/components/chat_attachment_widgets.dart';
import '../widgets/components/chat_image_gallery_source.dart';
import '../widgets/components/chat_location_widgets.dart';
import '../../data/services/live_location_service.dart';
import '../../domain/chat_location_logic.dart' show typedTextOfLocationMessage;
import '../../domain/chat_reply_logic.dart';
import '../widgets/components/chat_composer_extras.dart';
import '../widgets/components/chat_contact_card_widgets.dart';
import '../widgets/components/mention_text_controller.dart';
import '../widgets/sheets/contact_picker_sheet.dart';
import '../thread/chat_composer_menu_logic.dart';
import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';
import '../thread/chat_contact_card.dart';
import '../widgets/components/chat_emoji_picker.dart';
import '../widgets/components/chat_sticker_widgets.dart';
import '../../domain/chat_sticker_logic.dart';
import '../widgets/components/chat_pinned_messages_bar.dart';
import '../widgets/components/chat_thread_status_widgets.dart';
import '../widgets/sheets/group_board_screens.dart';
import '../widgets/sheets/group_info_sheet.dart';
import '../widgets/components/chat_group_board_bar.dart';
import '../../data/models/chat_group_models.dart';
import '../../data/services/chat_group_service.dart' show GroupResult;
import '../../domain/chat_group_logic.dart';
import '../thread/chat_thread_backend.dart';
import '../thread/chat_thread_card_hooks.dart';
import '../thread/chat_thread_message_hooks.dart';
import '../thread/chat_thread_parts.dart';
import '../thread/chat_unread_summary.dart';
import '../../../assistant/data/models/assistant_insight_models.dart' show AssistantSummaryNote;
import '../thread/chat_message_menu.dart';
import '../thread/core_chat_thread_backend.dart';
import '../../../../core/lifecycle/polling_controller.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import '../thread/chat_mine_colors.dart';
import '../thread/chat_thread_look.dart';
import '../../domain/voice_recorder_logic.dart';
import '../../data/voice_recorder_device.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

/// Dựng thêm nút trên thanh tiêu đề khung chat cho [conversation] (`kind`: `direct`, `group`, `company`, `work`).
/// Trần cỡ chữ của tên / dòng phụ trên thanh đầu khung chat (chữ to của máy vẫn áp tới mức này).
const double _headerMaxTextScale = 1.2;

typedef ChatThreadHeaderActionsBuilder = List<Widget> Function(BuildContext context, ChatConversation conversation);

/// Khung chat kiểu Messenger dùng chung cho chat nội bộ và chat công việc / dự án.
/// [backend] null là chat nội bộ của [conversation]; chat công việc truyền `WorkChatThreadBackend`.
class ChatThreadScreen extends StatefulWidget {
  final ChatConversation conversation;
  final String title;
  final String? subtitle;
  final ChatThreadBackend? backend;

  /// Mở xong thì cuộn tới tin này (bấm thông báo / nhắc hẹn của một tin), tải thêm luồng nếu tin còn cũ.
  final String? initialMessageId;

  /// Chữ soạn sẵn trong ô soạn (vd. "Gửi lời chúc" sinh nhật): thay nháp cũ, người dùng sửa / gửi.
  final String? initialText;

  /// Nút thêm riêng cho một lần mở (đặt trước các nút mặc định).
  final List<Widget> trailingActions;

  /// Không còn tác dụng: mọi khung chat đều gom "Tìm tin", "Nhắc hẹn", "Thông tin"… vào menu "⋯" (thanh đầu chỉ còn tên + Gọi + Video + ⋯).
  final bool toolsInMenu;

  /// Mục thêm của menu "⋯" cho một lần mở (vd. "Họp online", "Phụ trách & chia sẻ", "Thông tin khách" của khung chat khách).
  final List<ChatThreadMenuAction> menuActions;

  /// Mục menu "⋯" cần hỏi máy chủ trước (vd. "Họp online" khi doanh nghiệp bật): tải một lần khi mở khung.
  final Future<List<ChatThreadMenuAction>> Function()? menuActionsLoader;

  /// Dải ngay dưới thanh tiêu đề (vd. trạng thái hội thoại khách + nút Nhận/Xong của nhân viên). Null = không có.
  final Widget? topBanner;

  /// Màu riêng của khung (cổng khách ERP Connect: thanh xanh, tin người khác nền xám nhạt). Null = màu chat nội bộ.
  final ChatThreadLook? look;

  /// ĐIỂM MÓC cho phân hệ khác gắn nút vào thanh tiêu đề MỌI khung chat (vd. nút gọi thoại/video của `lib/features/call`):
  /// gán một lần lúc khởi động, khung chat tự gọi khi dựng thanh tiêu đề. Trả rỗng cho cuộc không cần nút.
  static ChatThreadHeaderActionsBuilder? headerActionsHook;

  const ChatThreadScreen({
    super.key,
    required this.conversation,
    required this.title,
    this.subtitle,
    this.backend,
    this.initialMessageId,
    this.initialText,
    this.trailingActions = const [],
    this.topBanner,
    this.toolsInMenu = false,
    this.look,
    this.menuActions = const [],
    this.menuActionsLoader,
  });

  @override
  State<ChatThreadScreen> createState() => _ChatThreadScreenState();
}

/// Cách cuối dải tin chừng này trở xuống coi là "đang ở cuối": tin mới tới thì tự cuộn xuống (xa hơn là đang đọc tin cũ: hiện nút "Tin mới").
const double _kNearBottomPx = 160;

class _ChatThreadScreenState extends State<ChatThreadScreen> with WidgetsBindingObserver {
  late final ChatThreadBackend _backend;
  final MentionTextEditingController _textController = MentionTextEditingController();
  final ScrollController _scrollController = ScrollController();

  List<ChatMessage> _messages = [];
  List<ChatMember> _members = [];
  List<ChatPinnedMessage> _pins = [];
  bool _isLoading = true;
  bool _hasMore = false;
  bool _isLoadingMore = false;
  PollingController? _poll;

  final FocusNode _focusNode = FocusNode();
  ChatMessage? _replyTo;

  /// Ảnh/tệp đang trả lời trong [_replyTo] (nhấn giữ một ảnh trong album, hoặc "Trả lời" ở màn xem ảnh); null là trả lời cả tin.
  String? _replyAttachmentId;
  ChatMessage? _editingMessage;

  /// Ảnh/tệp đang được làm nổi (viền nháy) sau khi bấm trích dẫn của tin trả lời nó.
  String? _flashMessageId;
  String? _flashAttachmentId;
  Timer? _flashTimer;
  late ChatConversation _conv = widget.conversation;
  late String _groupTitle = widget.title;

  // Attachments, @mentions, Realtime & Typing
  final List<ChatAttachment> _pendingAttachments = [];
  bool _isUploadingAttachments = false;
  String? _mentionQuery;
  final Set<String> _selectedMentionIds = {};
  final Map<String, Timer> _typingTimers = {};
  VoidCallback? _unsubRealtime;
  Timer? _reloadTimer;
  DateTime? _lastTypingEmit;
  bool _atBottom = true;
  bool _unseenBelow = false;
  Timer? _stopTypingTimer;
  bool _showEmoji = false;

  // Tin nhắn thoại (nhấn giữ 🎤): máy trạng thái ghi âm, cờ "vuốt để huỷ" và đồng hồ đếm giây (PollingController, không Timer trần).
  VoiceRecorderController? _voice;
  bool _voiceWillCancel = false;
  PollingController? _voiceTick;

  // Nhãn dán: gợi ý khi gõ đúng một emoji / từ khoá ngắn, gõ tắt (`:)`) đổi thành emoji.
  ChatStickerCatalog? _stickerCatalog;
  List<ChatSticker> _suggestions = const [];
  TextEditingValue _prevComposer = TextEditingValue.empty;
  bool _converting = false;
  bool _jumpedToInitial = false;

  /// "Trợ lý tóm tắt tin chưa đọc": đã hỏi (một lần mỗi lần mở cuộc) và phần chưa đọc lấy được.
  bool _unreadAsked = false;
  ({int count, List<ChatMessage> messages})? _unreadSummary;

  // Tin đang mở menu tin nhắn (viền vàng).
  String? _menuMessageId;

  // Bảng chọn theo ký tự gợi mở ("/" mẫu trả lời, "#" chứng từ) của nguồn chat; bảng vừa đóng giữ đóng khi gõ tiếp cùng chữ.
  ChatComposerTriggerQuery? _trigger;
  ChatComposerTriggerQuery? _triggerDismissed;

  // Nháp tin nhắn (lưu theo hội thoại, như Zalo)
  final ChatDraftStore _drafts = ChatDraftStore.instance;
  Timer? _draftTimer;
  String? _pendingReplyId;
  String? _pendingReplyAttachmentId;
  bool _draftsReady = false;
  String get _draftScope => chatDraftScope('chat', widget.conversation.id);
  String get _editDraftScope => chatDraftScope('chat', widget.conversation.id, edit: true);

  /// Khung kiểu Zalo (vỏ khách ERP Connect, [ChatThreadLook.compact]).
  bool get _compact => widget.look?.compact ?? false;

  /// Vị trí icon của khung ([ChatThreadLook.slots]); vắng thì vị trí chung [fallback].
  String? _slot(String key, String? fallback) => widget.look?.slots[key] ?? fallback;

  /// Mục menu "⋯" tải từ [ChatThreadScreen.menuActionsLoader].
  List<ChatThreadMenuAction> _loadedMenuActions = const [];

  @override
  void initState() {
    super.initState();
    final preset = widget.initialText;
    if (preset != null && preset.isNotEmpty) _setComposerText(preset);
    final loader = widget.menuActionsLoader;
    if (loader != null) {
      loader().then((list) {
        if (mounted && list.isNotEmpty) setState(() => _loadedMenuActions = list);
      }).catchError((Object _) {});
    }
    ChatBubbleVisibility.enterChatScreen();
    // Đang xem cuộc này: tin mới của nó không phát thông báo đẩy; thông báo đang chờ của cuộc được gỡ.
    ChatActiveConversation.enter(widget.conversation.id);
    _backend =
        widget.backend ?? CoreChatThreadBackend(conversation: widget.conversation, chat: context.read<ChatProvider>());
    _backend.threadControl = _control = ChatThreadControl(
      pins: () => _pins,
      jumpTo: (id) async {
        _popToThread();
        await _scrollToMessageById(id);
      },
      unpin: _unpinForInfo,
      openSearch: () async {
        _popToThread();
        final hitId = await _backend.openSearch(context);
        if (hitId != null && mounted) unawaited(_scrollToMessageById(hitId));
      },
      // Khung kiểu Zalo: mục menu "⋯" (Tin nhắn đã lưu, Họp online…) hiện ở màn Tuỳ chọn.
      menu: () => [...widget.menuActions, ..._loadedMenuActions, ..._backend.threadMenuActions(context)],
      runMenu: (a) async {
        final jump = await a.run(context);
        if (jump != null && mounted) {
          _popToThread();
          await _scrollToMessageById(jump);
        }
      },
    );
    // Màn Ảnh/Video - Tệp - Liên kết mở từ thông tin hội thoại tìm khung chat này để "Xem tin nhắn gốc".
    _unregisterControl = ChatThreadControl.register(widget.conversation.id, _control);
    final cached = _backend.cachedPage();
    if (cached != null) {
      _messages = List<ChatMessage>.from(cached.messages);
      _members = cached.members;
      _hasMore = cached.hasMore;
      _isLoading = false;
      _scrollToBottom();
    }
    _scrollController.addListener(_onScroll);
    _textController.addListener(_onComposerTextChanged);
    if (_backend.supportsVoiceMessages) {
      _voice = VoiceRecorderController(
        device: RecordVoiceRecorderDevice(),
        onPermissionDenied: () {
          if (mounted) _snack('Cần cấp quyền micro để ghi âm tin nhắn thoại.', error: true);
        },
      )..addListener(_onVoicePhaseChanged);
    }
    if (_backend.supportsStickers) {
      ChatStickerCatalog.load().then((c) {
        if (mounted) setState(() => _stickerCatalog = c);
      }, onError: (_) {});
    }
    WidgetsBinding.instance.addObserver(this);
    _focusNode.addListener(_onComposerFocus);
    unawaited(_restoreDraft());
    _subscribeRealtime();
    _backend.uiChanges?.addListener(_onBackendUi);
    _loadMessages(silent: cached != null);
    _startPolling();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _backend.usesStaffDirectory) {
        final chat = context.read<ChatProvider>();
        unawaited(chat.loadAliases()); // mở lại màn hình thì lấy lại biệt danh mới nhất từ máy chủ
        if (chat.people.isEmpty) {
          chat.loadPeople();
        }
      }
    });
  }

  void _subscribeRealtime() {
    _unsubRealtime = _backend.subscribe(
      ChatThreadListener(
        onChanged: _onThreadSignal,
        onTyping: _onTypingSignal,
        onReconnected: () {
          if (mounted) _scheduleReload();
        },
      ),
    );
  }

  /// Gộp các tín hiệu liền nhau (~300 ms) rồi tải lại trang mới nhất, như web.
  void _scheduleReload() {
    _reloadTimer?.cancel();
    _reloadTimer = Timer(const Duration(milliseconds: 300), () {
      if (mounted) unawaited(_pollNewMessages());
    });
  }

  void _onThreadSignal(ChatThreadSignal signal) {
    if (!mounted) return;
    switch (signal.change) {
      case ChatThreadChange.read:
        setState(() => _members = _backend.applyRead(_members, _messages, signal));
      case ChatThreadChange.deleted:
        final id = signal.messageId;
        if (id == null) return;
        setState(() {
          _messages = _messages.where((m) => m.id != id).toList();
          _pins = _pins.where((p) => p.message.id != id).toList();
        });
      case ChatThreadChange.reload:
        _scheduleReload();
    }
  }

  void _onTypingSignal(String uid, bool isTyping) {
    if (!mounted) return;
    final myId = _backend.selfParticipantId ?? context.read<AuthProvider>().userId ?? '';
    if (uid.toLowerCase() == myId.toLowerCase()) return;
    _typingTimers[uid]?.cancel();
    if (isTyping) {
      _typingTimers[uid] = Timer(const Duration(seconds: 4), () {
        if (mounted) {
          setState(() => _typingTimers.remove(uid));
        }
      });
    } else {
      _typingTimers.remove(uid);
    }
    setState(() {});
  }

  void _emitTyping(bool typing) {
    if (typing) {
      final now = DateTime.now();
      if (_lastTypingEmit == null || now.difference(_lastTypingEmit!).inMilliseconds >= 2000) {
        _lastTypingEmit = now;
        _backend.emitTyping(true);
      }
      _stopTypingTimer?.cancel();
      _stopTypingTimer = Timer(const Duration(milliseconds: 2500), () {
        _lastTypingEmit = null;
        _backend.emitTyping(false);
      });
    } else {
      _stopTypingTimer?.cancel();
      _stopTypingTimer = null;
      _lastTypingEmit = null;
      _backend.emitTyping(false);
    }
  }

  // ---- Nháp ----

  Future<void> _restoreDraft() async {
    final auth = context.read<AuthProvider>();
    final connectSelf = _backend.selfParticipantId;
    _drafts.bind(userId: connectSelf ?? auth.userId, tenantId: connectSelf != null ? 'connect' : auth.tenantId);
    await _drafts.ensureLoaded();
    if (!mounted) return;
    final stash = _drafts.attachmentsOf<ChatAttachment>(_draftScope);
    final edit = _drafts.get(_editDraftScope);
    final normal = _drafts.get(_draftScope);
    _draftsReady = true;
    setState(() {
      for (final a in stash) {
        if (!_pendingAttachments.any((x) => x.id == a.id)) _pendingAttachments.add(a);
      }
      if (_textController.text.isEmpty && edit == null && normal != null) {
        _applyNormalDraft(normal);
      }
    });
    _tryRestoreEdit(edit);
    _applyPendingReply();
  }

  void _setComposerText(String text) {
    _textController.value = TextEditingValue(text: text, selection: TextSelection.collapsed(offset: text.length));
  }

  void _applyNormalDraft(ChatDraft d) {
    _setComposerText(d.text);
    _selectedMentionIds
      ..clear()
      ..addAll(d.mentionIds);
    _pendingReplyId = d.replyToId;
    _pendingReplyAttachmentId = d.replyAttachmentId;
  }

  /// Tin đang trả lời có thể chưa nằm trong trang đã tải: chờ tới khi thấy.
  void _applyPendingReply() {
    final id = _pendingReplyId;
    if (id == null || !mounted || _editingMessage != null) return;
    final msg = _messages.where((m) => m.id == id).firstOrNull;
    if (msg != null) {
      final attachmentId = _pendingReplyAttachmentId;
      setState(() {
        _replyTo = msg;
        // Ảnh đã chọn trong nháp mà tin không còn ảnh đó (đã thu hồi...): trả lời cả tin.
        _replyAttachmentId = attachmentId != null && msg.attachments.any((a) => a.id == attachmentId) ? attachmentId : null;
      });
      _pendingReplyId = null;
      _pendingReplyAttachmentId = null;
    }
  }

  void _tryRestoreEdit(ChatDraft? edit) {
    if (edit == null || edit.editMessageId == null || _editingMessage != null) return;
    final msg = _messages.where((m) => m.id == edit.editMessageId).firstOrNull;
    if (msg == null) return;
    if (!_canEditMessage(msg, true)) {
      unawaited(_drafts.remove(_editDraftScope));
      return;
    }
    setState(() {
      _editingMessage = msg;
      _replyTo = null;
      _replyAttachmentId = null;
      _setComposerText(edit.text);
    });
  }

  void _scheduleDraftSave() {
    _draftTimer?.cancel();
    _draftTimer = Timer(const Duration(milliseconds: 300), _persistDraftNow); // đã là debounce theo lần gõ cuối (không ghi mỗi 300ms); rời màn/ra nền thì ghi ngay
  }

  void _persistDraftNow() {
    _draftTimer?.cancel();
    _draftTimer = null;
    if (!_draftsReady) return;
    final text = _textController.text;
    // Ô soạn trống mà còn tin chưa gửi được (đang gửi / gửi lỗi): giữ tin đó làm nháp để rời màn / tắt app không mất chữ.
    final unsent = _outbox.where((p) => p.sticker == null).lastOrNull;
    if (_editingMessage == null && unsent != null && text.trim().isEmpty && _pendingAttachments.isEmpty && _replyTo == null) {
      unawaited(
        _drafts.save(
          _draftScope,
          unsent.body,
          replyToId: unsent.replyTo?.id,
          replyAttachmentId: unsent.replyTo == null ? null : unsent.replyAttachmentId,
          mentionIds: unsent.mentions,
        ),
      );
      _drafts.stashAttachments(_draftScope, List<Object>.from(unsent.attachments));
      return;
    }
    if (_editingMessage != null) {
      unawaited(_drafts.save(_editDraftScope, text, editMessageId: _editingMessage!.id));
    } else {
      unawaited(
        _drafts.save(
          _draftScope,
          text,
          replyToId: _replyTo?.id ?? _pendingReplyId,
          replyAttachmentId: _replyTo != null ? _replyAttachmentId : _pendingReplyAttachmentId,
          mentionIds: _selectedMentionIds.toList(),
        ),
      );
    }
    _drafts.stashAttachments(_draftScope, List<Object>.from(_pendingAttachments));
  }

  /// Thoát chế độ sửa tin: bỏ nháp sửa, nạp lại nháp thường của hội thoại.
  void _leaveEditMode({bool dropEditDraft = true}) {
    if (dropEditDraft) unawaited(_drafts.remove(_editDraftScope));
    final normal = _drafts.get(_draftScope);
    setState(() {
      _editingMessage = null;
      if (normal != null) {
        _applyNormalDraft(normal);
      } else {
        _textController.clear();
      }
    });
    _applyPendingReply();
  }

  /// Bàn phím bật/tắt, đổi bàn phím (emoji), xoay máy: khung tin thấp/cao lại. Quyết định "đang ở cuối" theo vị trí NGAY TRƯỚC khi khung đổi
  /// (lúc này danh sách chưa dựng lại theo cỡ mới) rồi bám cuối suốt lúc bàn phím trượt lên, để tin mới nhất không bị bàn phím che.
  @override
  void didChangeMetrics() {
    if (!mounted || !_scrollController.hasClients) return;
    final p = _scrollController.position;
    if (p.maxScrollExtent - p.pixels > _kNearBottomPx && !_stickWindowOpen) return;
    _openStickWindow();
    _stickToEndAfterFrame();
  }

  /// Bấm vào ô soạn khi đang ở cuối: bàn phím sắp trượt lên, giữ cuối trong lúc đó (kể cả máy báo đổi cỡ khung trễ).
  void _onComposerFocus() {
    if (!_focusNode.hasFocus || !mounted || !_scrollController.hasClients) return;
    final p = _scrollController.position;
    if (p.maxScrollExtent - p.pixels > _kNearBottomPx && !_atBottom) return;
    _openStickWindow();
    _stickToEndAfterFrame();
  }

  /// Cửa sổ thời gian (bàn phím đang trượt) được bám cuối dù cờ [_atBottom] vừa bị lật vì khung thấp lại.
  DateTime _stickUntil = DateTime.fromMillisecondsSinceEpoch(0);
  bool get _stickWindowOpen => DateTime.now().isBefore(_stickUntil);
  void _openStickWindow() {
    _stickUntil = DateTime.now().add(const Duration(milliseconds: 900));
    if (!_atBottom || _unseenBelow) {
      setState(() {
        _atBottom = true;
        _unseenBelow = false;
      });
    }
  }

  void _stickToEndAfterFrame() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _dragging || !_scrollController.hasClients) return;
      final pos = _scrollController.position;
      if ((pos.maxScrollExtent - pos.pixels).abs() > 0.5) _scrollController.jumpTo(pos.maxScrollExtent);
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      _persistDraftNow();
    }
    // Quay lại app với khung chat đang mở: giờ mới đánh dấu đã đọc phần tin tới lúc ở nền.
    if (state == AppLifecycleState.resumed && _readPending) _markLastRead();
  }

  void _onComposerTextChanged() {
    if (!_converting) {
      final converted = applyEmojiShortcut(_prevComposer, _textController.value);
      if (converted != null) {
        _converting = true;
        _textController.value = converted; // gọi lại hàm này một lần (đã bỏ qua đổi gõ tắt), phần còn lại chạy ở đó
        _converting = false;
        return;
      }
    }
    _prevComposer = _textController.value;
    _scheduleDraftSave();
    _refreshStickerSuggestions();
    final text = _textController.text;
    if (text.trim().isNotEmpty) {
      _emitTyping(true);
    } else {
      _emitTyping(false);
    }

    // Kiểm tra @mention autocomplete tại vị trí con trỏ
    final selection = _textController.selection;
    final cursor = selection.isValid && selection.baseOffset >= 0 ? selection.baseOffset : text.length;
    final beforeCursor = text.substring(0, cursor.clamp(0, text.length));
    final match = RegExp(r'(?:^|\s)@([^\s@]*)$').firstMatch(beforeCursor);
    final nextQuery = match?.group(1);
    if (nextQuery != _mentionQuery && mounted) {
      setState(() => _mentionQuery = nextQuery);
    }
    _detectComposerTrigger(text, cursor);
    _detectHashRef(text, cursor);
  }

  void _detectComposerTrigger(String text, int cursor) {
    final triggers = _backend.composerTriggers;
    var found = triggers.isEmpty || _editingMessage != null ? null : findChatComposerTrigger(text, cursor, [for (final t in triggers) t.char]);
    final was = _triggerDismissed;
    if (found != null && was != null && was.start == found.start && was.char == found.char && found.query.isNotEmpty && found.query.startsWith(was.query)) {
      found = null;
    } else {
      _triggerDismissed = null;
    }
    if (found != _trigger && mounted) setState(() => _trigger = found);
  }

  void _closeComposerTrigger() {
    if (_trigger == null) return;
    setState(() {
      _triggerDismissed = _trigger;
      _trigger = null;
    });
  }

  /// Chọn trong bảng gợi mở: thay đoạn từ ký tự gợi mở tới con trỏ bằng [value].
  void _insertFromTrigger(String value) {
    final active = _trigger;
    if (active == null) return;
    final text = _textController.text;
    final start = active.start.clamp(0, text.length);
    final end = active.end.clamp(start, text.length);
    final next = text.replaceRange(start, end, value);
    setState(() {
      _trigger = null;
      _triggerDismissed = null;
    });
    _textController.value = TextEditingValue(text: next, selection: TextSelection.collapsed(offset: start + value.length));
    _focusNode.requestFocus();
  }

  /// Vị trí `#` đã mở bảng chọn (không mở lại khi gõ tiếp sau cùng dấu `#` đó).
  int? _hashHandledAt;

  /// Chỗ cắm thẻ nghiệp vụ của nguồn chat (kênh khách ERP Connect); null với chat nội bộ / công việc.
  ChatThreadCardHooks? get _cardHooks {
    final b = _backend;
    return b is ChatThreadCardHooks ? b as ChatThreadCardHooks : null;
  }

  /// Gõ `#` (đầu dòng hoặc sau khoảng trắng) ở nguồn có thẻ nghiệp vụ: mở bảng chọn đơn hàng / chứng từ (mẫu màn 4 "gõ # để gắn đơn").
  void _detectHashRef(String text, int cursor) {
    final hooks = _cardHooks;
    if (hooks == null || !hooks.supportsHashRefs || _editingMessage != null) return;
    final hit = chatHashQueryBeforeCaret(text, cursor);
    if (hit == null) {
      _hashHandledAt = null;
      return;
    }
    if (_hashHandledAt == hit.start || hit.query.isNotEmpty) return;
    _hashHandledAt = hit.start;
    WidgetsBinding.instance.addPostFrameCallback((_) => _openHashPicker(typedAt: hit.start));
  }

  /// Mở bảng chọn "#"; gửi thẻ xong thì xoá `#…` đã gõ khỏi ô soạn và tải lại khung chat.
  Future<void> _openHashPicker({int? typedAt}) async {
    final hooks = _cardHooks;
    if (!mounted || hooks == null) return;
    final sent = await hooks.openHashPicker(context, query: '');
    if (!mounted || !sent) return;
    if (typedAt != null) {
      final text = _textController.text;
      if (typedAt < text.length && text[typedAt] == '#') {
        var end = typedAt + 1;
        while (end < text.length && !RegExp(r'\s').hasMatch(text[end])) {
          end++;
        }
        final next = text.replaceRange(typedAt, end, '');
        _textController.value = TextEditingValue(text: next.trim().isEmpty ? '' : next, selection: TextSelection.collapsed(offset: next.trim().isEmpty ? 0 : typedAt));
      }
    }
    _hashHandledAt = null;
    _scheduleReload();
    _scrollToBottom();
  }

  void _refreshStickerSuggestions() {
    final catalog = _stickerCatalog;
    final next = (catalog == null || _editingMessage != null || !_backend.supportsStickers)
        ? const <ChatSticker>[]
        : suggestStickers(catalog, _textController.text);
    final same = next.length == _suggestions.length && [for (var i = 0; i < next.length; i++) next[i].id == _suggestions[i].id].every((e) => e);
    if (!same && mounted) setState(() => _suggestions = next);
  }

  /// Gửi nhãn dán ngay (bấm trong bảng hoặc ở hàng gợi ý); [fromSuggestion] thì xoá chữ đã gõ. Tin trả lời đang soạn được giữ làm tin gốc.
  /// Hiện ngay như tin đang gửi; lỗi thì giữ lại với "Gửi lại" (như web).
  Future<void> _sendSticker(String id, {bool fromSuggestion = false}) async {
    if (!_backend.supportsStickers || !isChatStickerId(id)) return;
    final replyTo = _replyTo;
    final pending = _PendingSend(
      clientId: 'mob-stk-${DateTime.now().microsecondsSinceEpoch}-${widget.conversation.id.hashCode.abs()}',
      body: '',
      sticker: id,
      replyTo: replyTo,
      replyAttachmentId: replyTo == null ? null : _replyAttachmentId,
      createdAt: DateTime.now().toUtc().toIso8601String(),
    );
    if (fromSuggestion) _textController.clear();
    setState(() {
      if (replyTo != null) {
        _replyTo = null;
        _replyAttachmentId = null;
        _pendingReplyId = null;
        _pendingReplyAttachmentId = null;
      }
      _suggestions = const [];
      _outbox.add(pending);
      _atBottom = true;
      _unseenBelow = false;
    });
    _scrollToBottom();
    await _deliver(pending);
  }

  void _insertMention(ChatPerson person) {
    final text = _textController.text;
    final selection = _textController.selection;
    final cursor = selection.isValid && selection.baseOffset >= 0 ? selection.baseOffset : text.length;
    final beforeCursor = text.substring(0, cursor.clamp(0, text.length));
    final afterCursor = text.substring(cursor.clamp(0, text.length));
    final insertLabel = person.id == kChatMentionAllId ? 'all' : person.fullName;
    final replaced = beforeCursor.replaceFirst(RegExp(r'@([^\s@]*)$'), '@$insertLabel ');
    _selectedMentionIds.add(person.id);
    // Tô xanh ngay từ lần vẽ đầu (trước khi giá trị ô đổi).
    if (person.id != kChatMentionAllId) _textController.addMention(person.fullName);
    _textController.value = TextEditingValue(
      text: replaced + afterCursor,
      selection: TextSelection.collapsed(offset: replaced.length),
    );
    setState(() => _mentionQuery = null);
    _focusNode.requestFocus();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final nearBottom = _stickWindowOpen || _scrollController.position.maxScrollExtent - _scrollController.position.pixels < _kNearBottomPx;
    if (nearBottom != _atBottom || (nearBottom && _unseenBelow)) {
      setState(() {
        _atBottom = nearBottom;
        if (nearBottom) _unseenBelow = false;
      });
    }
    // Cuộn tới cuối: giờ mới đánh dấu đã đọc phần tin tới trong lúc đọc tin cũ (như web).
    if (nearBottom && _messages.isNotEmpty && _messages.last.id != _lastMarkedId) _markLastRead();
    if (_scrollController.position.pixels <= 80 && _hasMore && !_isLoadingMore && _messages.isNotEmpty) {
      unawaited(_loadOlderMessages());
    }
  }

  Future<void> _loadOlderMessages() async {
    if (_isLoadingMore || !_hasMore || _messages.isEmpty) return;
    setState(() => _isLoadingMore = true);
    final prevMaxExtent = _scrollController.hasClients ? _scrollController.position.maxScrollExtent : 0.0;
    final prevPixels = _scrollController.hasClients ? _scrollController.position.pixels : 0.0;

    final page = await _backend.loadOlder(_messages.first.id);
    if (!mounted) return;
    if (page == null) {
      setState(() => _isLoadingMore = false);
      return;
    }
    final existingIds = _messages.map((m) => m.id).toSet();
    final older = page.messages.where((m) => !existingIds.contains(m.id)).toList();
    setState(() {
      _messages = mergeChatMessages(_messages, older, dropDeleted: !_backend.tombstoneOnRecall);
      _hasMore = page.hasMore;
      _isLoadingMore = false;
    });
    if (older.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scrollController.hasClients) {
          final delta = _scrollController.position.maxScrollExtent - prevMaxExtent;
          if (delta > 0) {
            _scrollController.jumpTo((prevPixels + delta).clamp(0.0, _scrollController.position.maxScrollExtent));
          }
        }
      });
    }
  }

  /// Nguồn ảnh của màn xem ảnh (ảnh trước/sau theo thời gian): chat nội bộ nạp cả cuộc bằng mục Ảnh/Video của hội thoại; chat công
  /// việc (chưa có mục đó) dùng ảnh của các tin đã tải và tải thêm tin cũ khi người xem tới ảnh đầu.
  ChatImageGallerySource _gallerySource(List<ChatGalleryImage> seed, List<ChatPerson> people) => _lastGallery = _buildGallerySource(seed, people);

  ChatImageGallerySource _buildGallerySource(List<ChatGalleryImage> seed, List<ChatPerson> people) {
    String nameOf(String id) => chatSenderName(id, people);
    // Nguồn có mục ảnh của cả cuộc theo API riêng (kênh khách: mục Ảnh/Video Connect, nạp lùi).
    final own = _backend.gallerySource(seed: seed, loaded: _messages, hasOlder: _hasMore, nameOf: nameOf);
    if (own != null) return own;
    if (_conv.kind != 'work' && _backend.usesStaffDirectory) return ChatConversationGallery(conversationId: _conv.id, seed: seed, nameOf: nameOf);
    return ChatLoadedGallery(
      images: chatGalleryImagesOfMessages(_messages),
      nameOf: nameOf,
      olderLoader: () async {
        // Đang có lượt tải tin cũ khác (cuộn màn): chờ xong thay vì chồng thêm một lượt.
        while (_isLoadingMore && mounted) {
          await Future<void>.delayed(const Duration(milliseconds: 150));
        }
        if (!mounted) return null;
        final before = _messages.length;
        if (_hasMore) await _loadOlderMessages();
        if (!mounted) return null;
        // Không thêm được tin nào dù còn tin cũ: lỗi mạng, dừng để khỏi gọi lại mãi.
        if (_hasMore && _messages.length == before) return null;
        return (images: chatGalleryImagesOfMessages(_messages), hasMore: _hasMore);
      },
    );
  }

  Future<void> _pickAndUploadAttachments({bool imagesOnly = false}) async {
    if (_isUploadingAttachments) return;
    setState(() => _isUploadingAttachments = true);
    try {
      final uploaded = await _backend.pickAndUpload(context, imagesOnly: imagesOnly);
      if (!mounted) return;
      setState(() {
        _isUploadingAttachments = false;
        for (final a in uploaded) {
          if (!_pendingAttachments.any((x) => x.id == a.id)) _pendingAttachments.add(a);
        }
      });
    } on ChatUploadFailure catch (e) {
      if (!mounted) return;
      // Tệp nào lên được thì vẫn giữ để gửi; báo đúng lý do của tệp lỗi (quá 200 MB, loại không nhận, mất mạng).
      setState(() {
        _isUploadingAttachments = false;
        for (final a in e.uploaded) {
          if (!_pendingAttachments.any((x) => x.id == a.id)) _pendingAttachments.add(a);
        }
      });
      final detail = e.messages.isEmpty
          ? 'Không thể tải lên ${e.count} tệp đính kèm'
          : e.messages.length == 1
              ? e.messages.first
              : '${e.messages.first} (và ${e.messages.length - 1} tệp lỗi khác)';
      _snack(detail, error: true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _isUploadingAttachments = false);
      _snack('Lỗi chọn tệp: $e');
    }
  }

  Future<void> _captureAndUploadPhoto() async {
    if (_isUploadingAttachments) return;
    XFile? photo;
    try {
      // Không đặt imageQuality: ảnh chụp được nén một lần ở [compressChatImage] (2048 px, JPEG 80, bỏ EXIF/GPS).
      photo = await ImagePicker().pickImage(source: ImageSource.camera);
    } catch (e) {
      if (!mounted) return;
      _snack('chat.composer.camera_error'.tr(args: {'error': '$e'}), error: true);
      return;
    }
    if (photo == null || !mounted) return;
    setState(() => _isUploadingAttachments = true);
    try {
      final bytes = await photo.readAsBytes();
      if (bytes.isEmpty) {
        if (!mounted) return;
        setState(() => _isUploadingAttachments = false);
        _snack('chat.composer.camera_upload_error'.tr(), error: true);
        return;
      }
      final lower = photo.name.toLowerCase();
      final mimeType = lower.endsWith('.png')
          ? 'image/png'
          : lower.endsWith('.webp')
          ? 'image/webp'
          : 'image/jpeg';
      final compressed = await compressChatImage(bytes, fileName: photo.name, contentType: mimeType);
      final result = await _backend.uploadPasted(compressed?.bytes ?? bytes, compressed?.contentType ?? mimeType);
      if (!mounted) return;
      final uploaded = result.attachment;
      setState(() {
        _isUploadingAttachments = false;
        if (uploaded != null && !_pendingAttachments.any((x) => x.id == uploaded.id)) {
          _pendingAttachments.add(uploaded);
        }
      });
      if (uploaded == null) {
        _snack(result.error ?? 'chat.composer.camera_upload_error'.tr(), error: true);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isUploadingAttachments = false);
      _snack('chat.composer.camera_error'.tr(args: {'error': '$e'}), error: true);
    }
  }

  // ---- Tin nhắn thoại (nhấn giữ 🎤; thả để gửi, vuốt lên để huỷ) ----

  void _onVoicePhaseChanged() {
    if (!mounted) return;
    final v = _voice;
    if (v != null && v.isRecording) {
      (_voiceTick ??= PollingController(
        name: 'chat_voice_timer',
        interval: const Duration(seconds: 1),
        onTick: () {
          final c = _voice;
          if (!mounted || c == null || !c.isRecording) return;
          if (c.reachedLimit) {
            unawaited(_endVoice(forceSend: true));
            return;
          }
          setState(() {});
        },
      )).start();
    } else {
      _voiceTick?.dispose();
      _voiceTick = null;
    }
    setState(() {});
  }

  Future<void> _startVoice() async {
    final v = _voice;
    if (v == null || v.isActive || _isSendingMessage || _isUploadingAttachments || _editingMessage != null) return;
    _voiceWillCancel = false;
    await v.start();
  }

  void _updateVoiceDrag(double dy) {
    final v = _voice;
    if (v == null || !v.isRecording) return;
    final willCancel = dy < -60; // vuốt lên quá ngưỡng = huỷ
    if (willCancel != _voiceWillCancel) setState(() => _voiceWillCancel = willCancel);
  }

  Future<void> _endVoice({bool forceSend = false}) async {
    final v = _voice;
    if (v == null) return;
    if (_voiceWillCancel && !forceSend) {
      await v.cancelRecording();
      if (mounted) setState(() => _voiceWillCancel = false);
      return;
    }
    final rec = await v.stop();
    if (mounted) setState(() => _voiceWillCancel = false);
    if (rec != null) await _onVoiceRecorded(rec);
  }

  Future<void> _cancelVoice() async {
    await _voice?.cancelRecording();
    if (mounted) setState(() => _voiceWillCancel = false);
  }

  Future<void> _onVoiceRecorded(VoiceRecording rec) async {
    if (_isUploadingAttachments) return;
    setState(() => _isUploadingAttachments = true);
    List<int> bytes;
    try {
      bytes = await File(rec.path).readAsBytes();
    } catch (_) {
      bytes = const [];
    }
    unawaited(File(rec.path).delete().then((_) {}, onError: (_) {}));
    if (bytes.isEmpty) {
      if (mounted) setState(() => _isUploadingAttachments = false);
      _snack('Không đọc được đoạn ghi âm.', error: true);
      return;
    }
    final res = await _backend.uploadVoice(bytes: bytes, fileName: voiceFileName(), contentType: kVoiceContentType);
    if (!mounted) return;
    final a = res.attachment;
    setState(() {
      _isUploadingAttachments = false;
      if (a != null && !_pendingAttachments.any((x) => x.id == a.id)) _pendingAttachments.add(a);
    });
    if (a == null) {
      _snack(res.error ?? 'Không gửi được tin nhắn thoại.', error: true);
      return;
    }
    await _sendMessage();
  }

  /// Chọn người trong danh bạ rồi gửi ngay thành danh thiếp (như Zalo).
  Future<void> _sendContactCard() async {
    if (_isSendingMessage) return;
    final card = await showChatContactPicker(context);
    if (card == null || !mounted) return;
    final clientId = 'mob-card-${DateTime.now().microsecondsSinceEpoch}-${widget.conversation.id.hashCode.abs()}';
    setState(() => _isSendingMessage = true);
    final result = await _backend.send(
      body: card.toMessageBody(),
      mentions: const [],
      replyToId: _replyTo?.id,
      replyToAttachmentId: _replyTo == null ? null : _replyAttachmentId,
      attachmentIds: const [],
      clientId: clientId,
    );
    if (!mounted) return;
    setState(() => _isSendingMessage = false);
    if (result.ok) {
      setState(() {
        _replyTo = null;
        _replyAttachmentId = null;
        if (!_messages.any((m) => m.id == result.message!.id)) _messages.add(result.message!);
      });
      _scrollToBottom();
      _backend.afterSent();
    } else {
      _snack(result.errorMessage ?? 'Không thể gửi danh thiếp, vui lòng thử lại.', error: true);
    }
  }

  /// Chia sẻ vị trí / hành trình: chọn cách chia sẻ, gửi, và với chia sẻ trực tiếp thì bắt đầu theo dõi vị trí để cập nhật lên máy chủ.
  Future<void> _shareLocation() async {
    if (_isSendingMessage) return;
    final choice = await showShareLocationSheet(
      context,
      allowLive: widget.conversation.kind != 'company' && _backend.supportsLiveLocation,
      googleMaps: _backend.locationSource == null,
    );
    if (choice == null || !mounted) return;
    final clientId = 'mob-loc-${DateTime.now().microsecondsSinceEpoch}-${widget.conversation.id.hashCode.abs()}';
    setState(() => _isSendingMessage = true);
    final result = await _backend.sendLocation(lat: choice.lat, lng: choice.lng, accuracy: choice.accuracy, label: choice.label, liveMinutes: choice.liveMinutes, clientId: clientId);
    if (!mounted) return;
    setState(() => _isSendingMessage = false);
    final sent = result.message;
    if (sent == null) {
      _snack(result.errorMessage ?? 'Không thể gửi vị trí, vui lòng thử lại.', error: true);
      return;
    }
    setState(() {
      if (!_messages.any((m) => m.id == sent.id)) _messages.add(sent);
    });
    _scrollToBottom();
    _backend.afterSent();
    final until = sent.location?.liveUntil;
    if (sent.location?.live == true && until != null) {
      final started = LiveLocationService.instance.start(LiveShare(conversationId: sent.conversationId, messageId: sent.id, liveUntil: until, channel: _backend.liveLocationChannel));
      if (!started) _snack('Thiết bị không theo dõi được vị trí nên không cập nhật vị trí trực tiếp.', error: true);
    }
  }

  void _snack(String text, {bool error = false, Color? color}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(text),
        backgroundColor: color ?? (error ? Colors.redAccent : null),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _removePendingAttachment(String id) async {
    final att = _pendingAttachments.where((a) => a.id == id).firstOrNull;
    setState(() => _pendingAttachments.removeWhere((a) => a.id == id));
    if (att != null) await _backend.discardAttachment(att);
  }

  /// Đặt ảnh làm ảnh nhóm được không: nhóm chat nội bộ (API nhóm nội bộ) hoặc nguồn tự đặt ảnh nhóm (kênh khách, theo quyền nhóm).
  bool get _canSetGroupAvatar => _conv.kind == 'group' || _backend.canSetGroupAvatar;

  /// Nguồn ảnh của lần mở màn xem ảnh gần nhất (tìm ảnh cũ chưa có trong dải tin khi "Đặt ảnh nhóm" từ màn xem ảnh).
  ChatImageGallerySource? _lastGallery;

  Future<void> _setGroupAvatarFromMessage(String attachmentId) async {
    if (_backend.canSetGroupAvatar) {
      ChatAttachment? att;
      String? senderId;
      for (final m in _messages) {
        final hit = m.attachments.where((a) => a.id == attachmentId).firstOrNull;
        if (hit != null) {
          att = hit;
          senderId = m.senderId;
          break;
        }
      }
      if (att == null) {
        final image = _lastGallery?.items.where((i) => i.attachment.id == attachmentId).firstOrNull;
        att = image?.attachment;
        senderId = image?.senderId;
      }
      final error = await _backend.setGroupAvatar(
        att ?? ChatAttachment(id: attachmentId, fileName: 'group-avatar.jpg', contentType: 'image/jpeg', isImage: true),
        senderId: senderId,
      );
      if (!mounted) return;
      if (error != null) {
        _snack(error, error: true);
      } else {
        setState(() {});
        _snack('Đã đặt làm ảnh đại diện nhóm');
      }
      return;
    }
    final updated = await context.read<ChatProvider>().setGroupAvatar(_conv.id, attachmentId);
    if (!mounted) return;
    if (updated != null) {
      setState(() => _conv = updated);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Đã đặt làm ảnh đại diện nhóm'), behavior: SnackBarBehavior.floating),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Không thể đặt ảnh đại diện nhóm'),
          backgroundColor: Colors.redAccent,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  void _startPolling() {
    // Realtime là kênh chính; polling 15s làm dự phòng khi socket tạm ngắt
    // Dừng khi app ở nền / màn hình bị che; 15 giây khi socket mất, 45 giây khi realtime đang nối tốt.
    _poll?.dispose();
    _poll = PollingController(
      name: 'chat_thread',
      interval: const Duration(seconds: 15),
      intervalResolver: () => RealtimeService.instance.isConnected ? const Duration(seconds: 45) : const Duration(seconds: 15),
      rescheduleOn: RealtimeService.instance.connection,
      onTick: () => mounted ? _pollNewMessages() : null,
    )..start();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final poll = _poll;
    if (poll != null) syncPollingVisibility(poll, context);
    // Màn khác vừa đóng, khung chat hiện lại: đánh dấu đã đọc phần tin tới trong lúc bị che.
    if (_readPending) _markLastRead();
  }

  Future<void> _loadMessages({bool silent = false}) async {
    if (!silent && mounted) {
      setState(() => _isLoading = true);
    }
    final page = await _backend.loadLatest();
    if (!mounted) return;
    if (page == null) {
      setState(() {
        _isLoading = false;
        // Lỗi tải: dòng lỗi đóng được + "Thử lại" (tải lại ngầm khi đã có tin thì không làm phiền).
        if (!silent || _messages.isEmpty) _showError('Không tải được tin nhắn.', load: true);
      });
      return;
    }
    setState(() {
      if (_errorIsLoad) _error = null;
      _messages = List<ChatMessage>.from(page.messages);
      _members = page.members;
      // Nhóm: vai trò và thiết lập quản lý nhóm mới nhất (đổi quyền gửi tin, bổ nhiệm phó nhóm...).
      if (page.conversation != null && page.conversation!.id == _conv.id && _conv.kind == 'group') _conv = page.conversation!;
      _pins = page.pins;
      _hasMore = page.hasMore;
      _isLoading = false;
      _pruneEchoedFailed();
    });
    if (!silent) {
      _scrollToBottom();
    }
    _maybeLoadUnreadSummary(page);
    _scheduleBoardReload(delay: Duration.zero);
    // Mở tại một tin cũ (thông báo / tin đã lưu): chưa ở cuối nên chưa đánh dấu đã đọc; cuộn tới cuối mới đánh dấu.
    final openingAtMessage = !_jumpedToInitial && (widget.initialMessageId ?? '').isNotEmpty;
    if (!openingAtMessage) _markLastRead();
    _jumpToInitialMessage();
    _applyPendingReply();
    _tryRestoreEdit(_drafts.get(_editDraftScope));
  }

  /// Lấy phần chưa đọc MỘT lần mỗi lần mở cuộc (trang đầu tải trước khi đánh dấu đã đọc mang đúng số chưa đọc), như web: từ
  /// [kChatUnreadSummaryMin] tin chưa đọc, công ty bật Trợ lý, đủ [kChatUnreadSummaryMinChars] chữ.
  void _maybeLoadUnreadSummary(ChatMessagePageData page) {
    if (_unreadAsked || !_backend.supportsUnreadSummary) return;
    _unreadAsked = true;
    final fromPage = page.conversation?.id == widget.conversation.id ? page.conversation!.unreadCount : 0;
    final count = fromPage > widget.conversation.unreadCount ? fromPage : widget.conversation.unreadCount;
    if (count < kChatUnreadSummaryMin) return;
    final me = _backend.selfParticipantId ?? context.read<AuthProvider>().userId ?? '';
    final first = List<ChatMessage>.of(page.messages);
    unawaited(() async {
      if (!await ChatUnreadSummaryGate.enabled()) return;
      final list = await loadChatUnread(
        first: first,
        hasMore: page.hasMore,
        loadOlder: _backend.loadOlder,
        count: count,
        me: me,
        summarizable: _backend.unreadSummarizable,
      );
      final chars = list.fold<int>(0, (sum, m) => sum + m.body.length);
      if (!mounted || list.isEmpty || chars < kChatUnreadSummaryMinChars) return;
      setState(() => _unreadSummary = (count: count, messages: list));
    }().catchError((Object _) {}));
  }

  /// Mở từ thông báo của một tin: cuộn tới đúng tin đó (một lần), sau khi trang mới nhất đã vẽ.
  void _jumpToInitialMessage() {
    final id = widget.initialMessageId;
    if (_jumpedToInitial || id == null || id.isEmpty) return;
    _jumpedToInitial = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Future<void>.delayed(const Duration(milliseconds: 350), () {
        if (mounted) unawaited(_scrollToMessageById(id));
      });
    });
  }

  void _toggleEmoji() {
    if (_showEmoji) {
      setState(() => _showEmoji = false);
      _focusNode.requestFocus();
    } else {
      _focusNode.unfocus();
      setState(() => _showEmoji = true);
    }
  }

  void _insertEmoji(String emoji) {
    _textController.value = insertAtCursor(_textController.value, emoji);
  }

  /// Dán / chèn ảnh từ bàn phím (Gboard, bộ nhớ tạm): tải lên rồi để vào hàng tệp chờ gửi, như web dán ảnh vào khung soạn.
  Future<void> _onContentInserted(KeyboardInsertedContent content) async {
    final bytes = content.data;
    final mime = content.mimeType.toLowerCase();
    if (bytes == null || bytes.isEmpty || !_backend.pasteImageTypes.contains(mime)) {
      _snack('Không dán được nội dung này, hãy dùng nút đính kèm.', error: true);
      return;
    }
    if (_isUploadingAttachments) return;
    setState(() => _isUploadingAttachments = true);
    // Ảnh dán lớn (ảnh chụp màn hình, ảnh gốc) được nén như nút ảnh; GIF/nhãn động giữ nguyên.
    final compressed = await compressChatImage(bytes, fileName: 'anh-dan', contentType: mime);
    if (!mounted) return;
    final res = await _backend.uploadPasted(compressed?.bytes ?? bytes, compressed?.contentType ?? mime);
    if (!mounted) return;
    setState(() {
      _isUploadingAttachments = false;
      final a = res.attachment;
      if (a != null && !_pendingAttachments.any((x) => x.id == a.id)) _pendingAttachments.add(a);
    });
    if (res.attachment == null) _snack(res.error ?? 'Không tải được ảnh vừa dán.', error: true);
  }

  /// Tải lại trang mới nhất và GỘP vào danh sách đang hiện (giữ các tin cũ đã tải, bắt cả sửa/xoá/cảm xúc/ghim).
  Future<void> _pollNewMessages() async {
    final page = await _backend.loadLatest();
    if (!mounted || page == null) return;
    final merged = mergeChatMessages(_messages, page.messages, dropDeleted: !_backend.tombstoneOnRecall);
    final countChanged =
        merged.length != _messages.length ||
        (merged.isNotEmpty && _messages.isNotEmpty && merged.last.id != _messages.last.id);
    // `mergeChatMessages` giữ nguyên đối tượng tin không đổi nên so tham chiếu là đủ.
    final contentChanged = countChanged || merged.indexed.any((e) => !identical(e.$2, _messages[e.$1]));
    final membersChanged =
        page.members.length != _members.length ||
        page.members.any((pm) {
          final existing = _members.firstWhere(
            (m) => m.userId.toLowerCase() == pm.userId.toLowerCase(),
            orElse: () => ChatMember(userId: ''),
          );
          return existing.lastReadAt != pm.lastReadAt;
        });
    final pinsChanged =
        page.pins.length != _pins.length || page.pins.indexed.any((e) => e.$2.message.id != _pins[e.$1].message.id);
    if (!contentChanged && !membersChanged && !pinsChanged) return;
    setState(() {
      _messages = merged;
      _members = page.members;
      _pins = page.pins;
      if (countChanged && !_atBottom) _unseenBelow = true;
      _pruneEchoedFailed();
    });
    if (countChanged) {
      if (_atBottom) _scrollToBottom();
      _markLastRead();
      _scheduleBoardReload();
    }
  }

  // ---- Thanh bảng tin nhóm (ghi chú đang ghim, bình chọn đang mở) ----

  List<ChatNote> _boardNotes = const [];
  List<ChatPoll> _boardPolls = const [];
  Timer? _boardTimer;
  int _boardSeq = 0;

  /// Bảng tin của nhóm đang mở (nguồn nội bộ hoặc nhóm khách); null là không có thanh.
  ChatBoardAccess? get _board => _backend.boardAccess(_conv);

  /// Tải lại ghi chú + bình chọn (gom nhịp: nhiều tin tới liền chỉ tải một lần), như web tải lại khi số tin đổi.
  void _scheduleBoardReload({Duration delay = const Duration(milliseconds: 600)}) {
    if (_board == null) return;
    _boardTimer?.cancel();
    _boardTimer = Timer(delay, () => unawaited(_loadBoard()));
  }

  Future<void> _loadBoard() async {
    final board = _board;
    if (board == null || !mounted) return;
    final seq = ++_boardSeq;
    GroupResult<List<ChatNote>> notesRes;
    GroupResult<List<ChatPoll>> pollsRes;
    try {
      (notesRes, pollsRes) = await (board.api.notes(), board.api.polls()).wait;
    } catch (_) {
      return; // Lỗi mạng: giữ thanh như cũ.
    }
    if (!mounted || seq != _boardSeq) return;
    final notes = notesRes.data;
    final polls = pollsRes.data;
    setState(() {
      if (notes != null) _boardNotes = notes;
      if (polls != null) _boardPolls = polls;
    });
  }

  /// Mở màn Ghi chú / Bình chọn của nhóm (cùng màn với Thông tin nhóm), đóng lại thì tải lại thanh.
  Future<void> _openBoard({required bool polls}) async {
    final board = _board;
    if (board == null) return;
    final me = _backend.selfParticipantId ?? context.read<AuthProvider>().userId ?? '';
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => polls
            ? GroupPollsScreen(conversationId: _conv.id, myUserId: me, canCreate: board.canWrite, isAdmin: board.isAdmin, api: board.api, nameOf: board.nameOf)
            : GroupNotesScreen(conversationId: _conv.id, myUserId: me, canWrite: board.canWrite, isAdmin: board.isAdmin, api: board.api, nameOf: board.nameOf),
      ),
    );
    if (mounted) unawaited(_loadBoard());
  }

  /// Có tin tới trong lúc khung chat không hiện (app ở nền / màn khác che): chờ hiện lại mới đánh dấu đã đọc.
  bool _readPending = false;

  /// Chỉ đánh dấu đã đọc khi người dùng THẬT SỰ đang nhìn khung chat: app ở phía trước và màn này trên cùng. Socket còn nối ~30 giây
  /// sau khi vào nền nên tin mới vẫn được tải lại; đánh dấu lúc đó sẽ làm mất số chưa đọc và thông báo (lỗi web vừa sửa).
  bool get _canMarkRead {
    final state = WidgetsBinding.instance.lifecycleState;
    final foreground = state == null || state == AppLifecycleState.resumed;
    return foreground && (ModalRoute.of(context)?.isCurrent ?? true);
  }

  /// Tin cuối đã báo đọc (không báo lại cùng một tin).
  String? _lastMarkedId;

  /// Báo đã đọc tới tin cuối — CHỈ khi đang ở cuối dải tin (như web): đang đọc tin cũ thì chờ cuộn tới cuối ([_onScroll]).
  void _markLastRead() {
    if (_messages.isEmpty || !mounted) return;
    if (!_canMarkRead) {
      _readPending = true;
      return;
    }
    _readPending = false;
    if (!_atBottom) return;
    final last = _messages.last.id;
    if (last == _lastMarkedId) return;
    _lastMarkedId = last;
    _backend.markRead(last);
  }

  /// Cuối dải tin cao lên mà người xem đang ở cuối (ảnh vừa tải xong đổi tỉ lệ khung, thanh "Trả lời", dòng "đang nhập", bàn phím, ô soạn
  /// nhiều dòng làm khung tin thấp lại): bám theo cuối để tin mới nhất luôn hiện đủ, như chat nội bộ trên web.
  double? _lastMaxExtent;
  bool _stickQueued = false;

  bool _onListMetrics(ScrollMetricsNotification n) {
    if (n.metrics.axis != Axis.vertical || n.depth != 0) return false;
    final max = n.metrics.maxScrollExtent;
    final prev = _lastMaxExtent;
    _lastMaxExtent = max;
    // Quyết định theo vị trí NGAY trước khi khung đổi (sau đó `_onScroll` có thể thấy "không còn ở cuối" chỉ vì khung vừa thấp lại).
    if (prev == null || max <= prev + 0.5 || !(_atBottom || _stickWindowOpen) || _isLoadingMore || _dragging || _stickQueued) return false;
    _stickQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _stickQueued = false;
      if (!mounted || _dragging || !_scrollController.hasClients) return;
      final pos = _scrollController.position;
      if ((pos.maxScrollExtent - pos.pixels).abs() > 0.5) _scrollController.jumpTo(pos.maxScrollExtent);
    });
    return false;
  }

  /// Người xem đang kéo tay danh sách tin: không giành cuộn.
  bool _dragging = false;

  bool _onListScroll(ScrollNotification n) {
    if (n.depth != 0) return false;
    if (n is ScrollStartNotification && n.dragDetails != null) _dragging = true;
    if (n is ScrollEndNotification) _dragging = false;
    // Danh sách dựng lại giữa lúc kéo có thể không gửi ScrollEnd: hướng cuộn về "idle" cũng là đã thả tay (không kẹt cờ, không mất bám cuối).
    if (n is UserScrollNotification && n.direction == ScrollDirection.idle) _dragging = false;
    return false;
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!_scrollController.hasClients) return;
      await _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
      // Danh sách dựng dần (chiều cao các tin chưa dựng chỉ là ước lượng): đích lúc bắt đầu có thể hụt cuối thật một đoạn (bấm "Tin mới" từ xa
      // thì dừng cách cuối vài tin). Bám nốt tới cuối thật.
      for (var i = 0; i < 4 && mounted && _scrollController.hasClients && !_dragging; i++) {
        final p = _scrollController.position;
        if (p.maxScrollExtent - p.pixels <= 0.5) break;
        _scrollController.jumpTo(p.maxScrollExtent);
        await WidgetsBinding.instance.endOfFrame;
      }
    });
  }

  bool _isSendingMessage = false;

  /// Tin đang gửi / gửi lỗi, vẽ ở cuối dải tin (như web): lỗi thì "Gửi lại" cùng clientId.
  final List<_PendingSend> _outbox = [];

  bool get _supportsMentionAll => _backend.supportsMentionAll;

  Future<void> _sendMessage() async {
    final text = _textController.text.trim();
    if (text.isEmpty && _pendingAttachments.isEmpty) return;
    _emitTyping(false);

    // Check for @mentions & @all token (`00000000-0000-0000-0000-000000000000` chỉ cho nhóm & cuộc chung)
    final hasMentionAll =
        _supportsMentionAll &&
        (RegExp(r'(?:^|\s)@all(?=\s|$)', caseSensitive: false).hasMatch(text) ||
            _selectedMentionIds.contains(kChatMentionAllId));
    final mentionsSet = <String>{
      ..._selectedMentionIds.where((id) => id != kChatMentionAllId),
      if (hasMentionAll) kChatMentionAllId,
    };
    final mentions = mentionsSet.toList();

    // Mode: Edit message
    if (_editingMessage != null) {
      final msg = _editingMessage!;
      final msgId = msg.id;

      // Kiểm tra cửa sổ 15 phút đồng bộ với React & Backend (CHAT_EDIT_WINDOW_MINUTES = 15)
      if (!_canEditMessage(msg, true)) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Chỉ có thể chỉnh sửa tin nhắn trong vòng 15 phút sau khi gửi.'),
            backgroundColor: Colors.redAccent,
            behavior: SnackBarBehavior.floating,
          ),
        );
        _leaveEditMode();
        return;
      }

      _persistDraftNow();
      _leaveEditMode(dropEditDraft: false);

      final edited = await _backend.edit(msgId, text, mentions);
      final updated = edited.message;

      if (updated != null) unawaited(_drafts.remove(_editDraftScope));
      if (updated != null && mounted) {
        setState(() {
          final idx = _messages.indexWhere((m) => m.id == msgId);
          if (idx != -1) {
            _messages[idx] = updated;
          }
        });
      } else if (mounted) {
        _snack(edited.error ?? 'Không thể chỉnh sửa tin nhắn (đã quá 15 phút hoặc có lỗi xảy ra).', error: true);
      }
      return;
    }

    // Tin mới: hiện ngay ở cuối dải tin ("Đang gửi"), ô soạn sạch luôn; lỗi thì giữ lại với "Gửi lại" (cùng clientId, máy chủ không tạo
    // trùng — như web). Rời màn khi chưa gửi được: nội dung thành nháp ([_persistDraftNow]).
    final replyTo = _replyTo;
    final pending = _PendingSend(
      clientId: 'mob-${DateTime.now().microsecondsSinceEpoch}-${widget.conversation.id.hashCode.abs()}',
      body: text,
      mentions: mentions,
      attachments: List.of(_pendingAttachments),
      replyTo: replyTo,
      replyAttachmentId: replyTo == null ? null : _replyAttachmentId,
      createdAt: DateTime.now().toUtc().toIso8601String(),
    );
    _draftTimer?.cancel();
    _pendingReplyId = null;
    _pendingReplyAttachmentId = null;
    setState(() {
      _outbox.add(pending);
      _replyTo = null;
      _replyAttachmentId = null;
      _mentionQuery = null;
      _pendingAttachments.clear();
      _selectedMentionIds.clear();
      _atBottom = true;
      _unseenBelow = false;
    });
    _textController.clear();
    _scrollToBottom();
    await _deliver(pending);
  }

  /// Gửi (hoặc gửi lại) một tin trong hàng đợi; xong thì thay bằng tin máy chủ trả về, lỗi thì để "Gửi lại".
  Future<void> _deliver(_PendingSend p) async {
    final sticker = p.sticker;
    final result = sticker != null
        ? await _backend.sendSticker(sticker: sticker, replyToId: p.replyTo?.id, replyToAttachmentId: p.replyTo == null ? null : p.replyAttachmentId, clientId: p.clientId)
        : await _backend.send(
            body: p.body,
            mentions: p.mentions,
            replyToId: p.replyTo?.id,
            replyToAttachmentId: p.replyTo == null ? null : p.replyAttachmentId,
            attachmentIds: [for (final a in p.attachments) a.id],
            clientId: p.clientId,
          );
    if (!mounted) {
      // Rời màn khi đang gửi: nháp giữ nội dung tin này (lúc rời), gửi được thì bỏ nháp đó.
      if (result.ok && p.sticker == null && _drafts.get(_draftScope)?.text == p.body) {
        unawaited(_drafts.remove(_draftScope));
        _drafts.stashAttachments(_draftScope, const []);
      }
      return;
    }
    final sent = result.message;
    if (sent == null) {
      setState(() {
        p.failed = true;
        _showError(result.errorMessage ?? 'Không gửi được tin nhắn.');
      });
      _persistDraftNow();
      return;
    }
    setState(() {
      _outbox.remove(p);
      if (!_messages.any((m) => m.id == sent.id)) _messages.add(sent);
      if (!_errorIsLoad && _outbox.every((x) => !x.failed)) _error = null;
    });
    _persistDraftNow();
    _scrollToBottom();
    _backend.afterSent();
    if (result.droppedMentions.isNotEmpty) {
      _snack('chat.thread.dropped_mentions'.tr(), color: WebPalette.warning600Xd97706);
    }
  }

  /// "Gửi lại" tin gửi lỗi: cùng clientId nên máy chủ không tạo tin trùng.
  Future<void> _retryPending(_PendingSend p) async {
    if (!p.failed) return;
    setState(() => p.failed = false);
    await _deliver(p);
  }

  /// Bỏ tin gửi lỗi (và tệp đã tải lên của nó).
  Future<void> _discardPending(_PendingSend p) async {
    setState(() {
      _outbox.remove(p);
      if (!_errorIsLoad && _outbox.every((x) => !x.failed)) _error = null;
    });
    _persistDraftNow();
    for (final a in p.attachments) {
      await _backend.discardAttachment(a);
    }
  }

  /// Tin đang gửi đã về qua tải lại (realtime tới trước phản hồi gửi): không vẽ hai lần.
  bool _echoed(_PendingSend p) {
    final wire = _backend.wireClientId(p.clientId);
    return _messages.any((m) => m.clientId != null && (m.clientId == wire || m.clientId == p.clientId));
  }

  /// Tin gửi lỗi mà thật ra đã tới máy chủ (thấy lại khi tải): bỏ khỏi hàng đợi.
  void _pruneEchoedFailed() {
    _outbox.removeWhere((p) => p.failed && _echoed(p));
  }

  /// Dòng lỗi đóng được ở đầu khung (thay SnackBar cho lỗi tải / gửi, như web).
  String? _error;

  /// Dòng lỗi hiện là lỗi tải tin (có "Thử lại").
  bool _errorIsLoad = false;

  void _showError(String text, {bool load = false}) {
    _error = text;
    _errorIsLoad = load;
  }

  /// Giới hạn thời gian cho phép chỉnh sửa tin nhắn (15 phút, đồng bộ 1:1 với React Web ERP & Backend contracts)
  static const int chatEditWindowMinutes = 15;

  bool _canEditMessage(ChatMessage msg, bool isMe) {
    if (!isMe || msg.isDeleted || msg.sticker != null || msg.kind == kChatSocialPostKind) return false;
    try {
      final createdAt = DateTime.parse(msg.createdAt).toUtc();
      final now = DateTime.now().toUtc();
      final diffMinutes = now.difference(createdAt).inMinutes;
      return diffMinutes < chatEditWindowMinutes;
    } catch (_) {
      return false;
    }
  }

  /// Trả lời [msg]; [attachment] là ảnh/tệp cụ thể trong tin (nhấn giữ một ảnh trong album, "Trả lời" ở màn xem ảnh). Nguồn chưa nhận
  /// ảnh được trả lời (chat công việc) thì trả lời cả tin.
  void _startReply(ChatMessage msg, {ChatAttachment? attachment}) {
    if (_editingMessage != null) _leaveEditMode();
    setState(() {
      _replyTo = msg;
      _replyAttachmentId = _backend.supportsReplyToAttachment && attachment != null && msg.attachments.any((a) => a.id == attachment.id)
          ? attachment.id
          : null;
      _pendingReplyId = null;
      _pendingReplyAttachmentId = null;
    });
    _scheduleDraftSave();
    _focusNode.requestFocus();
  }

  /// Làm nổi (viền nháy ~1,6 giây) đúng ảnh/tệp [attachmentId] trong tin [messageId] sau khi cuộn tới.
  void _flashAttachment(String messageId, String attachmentId) {
    _flashTimer?.cancel();
    setState(() {
      _flashMessageId = messageId;
      _flashAttachmentId = attachmentId;
    });
    _flashTimer = Timer(const Duration(milliseconds: 1600), () {
      if (!mounted) return;
      setState(() {
        _flashMessageId = null;
        _flashAttachmentId = null;
      });
    });
  }

  /// Trích dẫn để vẽ: máy chủ cũ chưa gửi ảnh được trả lời thì lấy ảnh đầu từ tin gốc nếu tin gốc đang có trong danh sách.
  ChatReplyPreview _quoteOf(ChatReplyPreview reply) {
    if (reply.isDeleted || reply.attachment != null || reply.text != null || !reply.hasAttachments) return reply;
    return chatReplyPreviewResolved(reply, _messages.where((m) => m.id == reply.id).firstOrNull);
  }

  Widget _quoteBox(ChatReplyPreview reply, {required bool isMe, required List<ChatPerson> people}) {
    final quote = _quoteOf(reply);
    return ChatQuotedReplyBox(
      reply: quote,
      isMe: isMe,
      people: people,
      urlLoader: _backend.attachmentUrl,
      onTap: () => _scrollToMessageById(quote.id, highlightAttachmentId: quote.attachment?.id),
    );
  }

  void _startEdit(ChatMessage msg) {
    if (_editingMessage == null) _persistDraftNow();
    setState(() {
      _editingMessage = msg;
      _replyTo = null;
      _replyAttachmentId = null;
      _textController.text = msg.body;
      _textController.selection = TextSelection.fromPosition(TextPosition(offset: _textController.text.length));
    });
    _focusNode.requestFocus();
  }

  /// Bấm avatar / tên người gửi: nhắn tin riêng với họ (web `onOpenDirect`).
  Future<void> _openDirectChat(String userId, String name) async {
    if (await _backend.openSenderDirect(context, userId, name)) return;
    if (!mounted) return;
    final conv = await _backend.openDirect(userId);
    if (!mounted) return;
    if (conv == null) {
      _snack('Không mở được cuộc trò chuyện.', error: true);
      return;
    }
    unawaited(context.read<ChatProvider>().loadConversations(silent: true));
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => ChatThreadScreen(conversation: conv, title: name),
      ),
    );
  }

  void _copyMessage(String text) {
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Đã sao chép tin nhắn'),
        duration: Duration(seconds: 2),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _toggleReaction(ChatMessage msg, String reaction, String myUserId) async {
    final existing = msg.reactions.firstWhere(
      (r) => r.reaction == reaction && r.userIds.contains(myUserId),
      orElse: () => ChatReactionSummary(reaction: '', userIds: []),
    );

    final bool removing = existing.reaction.isNotEmpty;
    final String? newReaction = removing ? null : reaction;

    // Optimistic local update
    setState(() {
      final idx = _messages.indexWhere((m) => m.id == msg.id);
      if (idx != -1) {
        final oldMsg = _messages[idx];
        final newReactions = <ChatReactionSummary>[];

        for (final r in oldMsg.reactions) {
          final filteredUsers = r.userIds.where((uid) => uid != myUserId).toList();
          if (filteredUsers.isNotEmpty || (r.reaction == reaction && !removing)) {
            newReactions.add(ChatReactionSummary(reaction: r.reaction, userIds: filteredUsers));
          }
        }

        if (!removing) {
          final existingIdx = newReactions.indexWhere((r) => r.reaction == reaction);
          if (existingIdx != -1) {
            final users = List<String>.from(newReactions[existingIdx].userIds);
            if (!users.contains(myUserId)) users.add(myUserId);
            newReactions[existingIdx] = ChatReactionSummary(reaction: reaction, userIds: users);
          } else {
            newReactions.add(ChatReactionSummary(reaction: reaction, userIds: [myUserId]));
          }
        }

        _messages[idx] = ChatMessage(
          id: oldMsg.id,
          conversationId: oldMsg.conversationId,
          senderId: oldMsg.senderId,
          kind: oldMsg.kind,
          body: oldMsg.body,
          mentions: oldMsg.mentions,
          systemEvent: oldMsg.systemEvent,
          call: oldMsg.call,
          erpCard: oldMsg.erpCard,
          socialPost: oldMsg.socialPost,
          replyTo: oldMsg.replyTo,
          attachments: oldMsg.attachments,
          reactions: newReactions,
          isDeleted: oldMsg.isDeleted,
          isEdited: oldMsg.isEdited,
          createdAt: oldMsg.createdAt,
          updatedAt: oldMsg.updatedAt,
        );
      }
    });

    final updated = await _backend.react(msg.id, newReaction);
    if (updated != null && mounted) {
      setState(() {
        final idx = _messages.indexWhere((m) => m.id == msg.id);
        if (idx != -1) {
          _messages[idx] = updated;
        }
      });
    }
  }

  Future<void> _togglePinMessage(ChatMessage msg) async {
    final alreadyPinned = _pins.any((p) => p.message.id == msg.id);
    final res = await _backend.setPinned(msg.id, pinned: !alreadyPinned);
    if (!mounted) return;
    if (res.pins != null) {
      setState(() => _pins = res.pins!);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(alreadyPinned ? 'Đã bỏ ghim tin nhắn.' : 'Đã ghim tin nhắn.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } else if (res.error != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res.error!),
          backgroundColor: WebPalette.danger500,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  /// Điều khiển khung chat cho màn thông tin mở từ khung (gắn vào nguồn chat).
  late final ChatThreadControl _control;

  /// Đóng các màn đang đè lên khung chat (thông tin khách, thông tin nhóm...) để thấy tin vừa chọn.
  void _popToThread() {
    if (!mounted) return;
    final route = ModalRoute.of(context);
    if (route != null && !route.isCurrent) Navigator.of(context).popUntil((r) => r == route);
  }

  /// Bỏ ghim từ màn thông tin: trả danh sách ghim mới (null là lỗi, đã báo).
  Future<List<ChatPinnedMessage>?> _unpinForInfo(String messageId) async {
    final res = await _backend.setPinned(messageId, pinned: false);
    if (!mounted) return null;
    if (res.pins != null) {
      setState(() => _pins = res.pins!);
      return res.pins;
    }
    if (res.error != null) _snack(res.error!, error: true);
    return null;
  }

  Future<void> _unpinById(String messageId) async {
    final res = await _backend.setPinned(messageId, pinned: false);
    if (!mounted) return;
    if (res.pins != null) {
      setState(() => _pins = res.pins!);
    } else if (res.error != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res.error!),
          backgroundColor: WebPalette.danger500,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  /// Cuộn tới tin [messageId]; [highlightAttachmentId] (bấm trích dẫn của tin trả lời một ảnh) thì làm nổi đúng ảnh đó trong album.
  Future<void> _scrollToMessageById(String messageId, {String? highlightAttachmentId}) async {
    // Tin chưa tải (tìm thấy ở trang cũ): xin luồng "từ tin đó tới mới nhất" rồi gộp vào, như web.
    if (!_messages.any((m) => m.id == messageId)) {
      final page = await _backend.loadAround(messageId, oldestLoadedId: _messages.isEmpty ? null : _messages.first.id);
      if (!mounted) return;
      if (page == null) {
        _snack('chat.thread.jump_failed'.tr(), error: true);
        return;
      }
      final oldest = _messages.isEmpty ? null : _messages.first.createdAt;
      setState(() {
        _messages = mergeChatMessages(_messages, page.messages, dropDeleted: !_backend.tombstoneOnRecall);
        // Đã tải lùi xa hơn phần đang có: còn tin cũ hơn hay không theo trang cũ nhất vừa tải.
        final reachedOlder = page.messages.isNotEmpty && (oldest == null || page.messages.any((m) => m.createdAt.compareTo(oldest) < 0));
        _hasMore = reachedOlder ? page.hasMore : (page.hasMore || _hasMore);
        _atBottom = false;
      });
      await WidgetsBinding.instance.endOfFrame;
    }
    final idx = _messages.indexWhere((m) => m.id == messageId);
    if (idx < 0 || !_scrollController.hasClients || !mounted) return;
    final ratio = _messages.length <= 1 ? 0.0 : idx / (_messages.length - 1);
    final target = (_scrollController.position.maxScrollExtent * ratio).clamp(
      0.0,
      _scrollController.position.maxScrollExtent,
    );
    unawaited(
      _scrollController.animateTo(target, duration: const Duration(milliseconds: 280), curve: Curves.easeOutCubic),
    );
    if (highlightAttachmentId != null && _messages[idx].attachments.any((a) => a.id == highlightAttachmentId)) {
      _flashAttachment(messageId, highlightAttachmentId);
    }
  }

  // ---- Menu tin nhắn dùng chung (docs/chat-thao-tac-chuan.md §2): nhấn giữ bong bóng / ảnh / tệp hoặc nút "⋯", mọi khung chat như nhau.

  /// Hộp xác nhận chữ đỏ (thu hồi, xoá ở phía bạn).
  Future<bool> _confirmDanger({required String title, required String text, required String confirm}) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(text),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Huỷ')),
          TextButton(
            key: const Key('msgConfirm'),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(confirm, style: TextStyle(color: Theme.of(ctx).colorScheme.error)),
          ),
        ],
      ),
    );
    return ok == true;
  }

  Future<void> _toggleSaved(ChatMessage msg) async {
    final saved = !_backend.isMessageSaved(msg.id);
    final error = await _backend.setMessageSaved(msg.id, saved);
    if (!mounted) return;
    if (error != null) {
      _snack(error, error: true);
      return;
    }
    setState(() {});
    _snack(saved ? 'Đã lưu tin nhắn.' : 'Đã bỏ lưu tin nhắn.');
  }

  /// Bỏ một tin khỏi dải tin phía mình (xoá ở phía bạn, chat công việc thu hồi là xoá hẳn).
  void _dropMessage(String id) {
    setState(() {
      _messages = _messages.where((m) => m.id != id).toList();
      _pins = _pins.where((p) => p.message.id != id).toList();
      if (_replyTo?.id == id) {
        _replyTo = null;
        _replyAttachmentId = null;
      }
    });
    if (_editingMessage?.id == id) _leaveEditMode();
  }

  Future<void> _hideForMe(ChatMessage msg) async {
    final ok = await _confirmDanger(title: 'Xoá tin nhắn ở phía bạn?', text: 'Tin chỉ mất ở phía bạn, người khác vẫn thấy.', confirm: 'Xoá');
    if (!ok || !mounted) return;
    final error = await _backend.hideForMe(msg.id);
    if (!mounted) return;
    if (error != null) {
      _snack(error, error: true);
      return;
    }
    _dropMessage(msg.id);
  }

  Future<void> _markUnreadFrom(ChatMessage msg) async {
    final error = await _backend.markUnreadFrom(msg.id);
    if (!mounted) return;
    if (error != null) {
      _snack(error, error: true);
      return;
    }
    _snack('Đã đánh dấu chưa đọc từ tin này.');
    // Như "Đánh dấu chưa đọc" ở danh sách: đóng khung để dấu chưa đọc còn đó (mở lại là đọc).
    unawaited(Navigator.of(context).maybePop());
  }

  /// Thu hồi (chat nội bộ, kênh khách: để lại dòng "đã thu hồi"; chat công việc: tin biến mất hẳn).
  Future<void> _recall(ChatMessage msg) async {
    final ok = await _confirmDanger(
      title: 'Thu hồi tin nhắn?',
      text: 'Mọi người trong cuộc trò chuyện sẽ không còn thấy nội dung và tệp của tin này.',
      confirm: 'Thu hồi',
    );
    if (!ok || !mounted) return;
    final error = await _backend.recall(msg.id);
    if (!mounted) return;
    if (error != null) {
      _snack(error, error: true);
      return;
    }
    if (_backend.tombstoneOnRecall) {
      if (_editingMessage?.id == msg.id) _leaveEditMode();
      unawaited(_loadMessages());
      return;
    }
    _dropMessage(msg.id);
  }

  /// "Chia sẻ tệp": tệp đang trỏ / tệp duy nhất ra thẳng bảng chia sẻ của điện thoại; tin nhiều tệp thì chọn tệp trước.
  Future<void> _shareFiles(ChatMessage msg, ChatAttachment? focus) async {
    final pointed = focus != null && msg.attachments.any((a) => a.id == focus.id) ? focus : (msg.attachments.length == 1 ? msg.attachments.first : null);
    final attachment = pointed ?? await showChatShareFilesSheet(context, msg.attachments);
    if (attachment == null || !mounted) return;
    await downloadAndShareChatAttachment(context, attachment, urlLoader: _backend.attachmentUrl, downloadUrlLoader: _backend.attachmentDownloadUrl);
  }

  /// Khả năng + hàm của menu tin [msg] ([focus]: ảnh/tệp đang nhấn giữ trong album). Mục nào nguồn không có / không áp dụng thì null (ẩn).
  ChatMessageMenuItems _messageMenuItems(ChatMessage msg, {required bool isMe, required String myUserId, ChatAttachment? focus}) {
    // Tin đã thu hồi: chỉ còn "Xoá chỉ ở phía tôi".
    if (msg.isDeleted) return ChatMessageMenuItems(onHide: _backend.supportsHideForMe ? () => _hideForMe(msg) : null);
    final readOnly = _backend.composerLockedReason != null || _postLocked;
    final isText = msg.kind == 'text';
    String? myReaction;
    for (final r in msg.reactions) {
      if (r.userIds.contains(myUserId)) myReaction = r.reaction;
    }
    final downloadLabel = chatDownloadActionLabel(msg);
    // "Đặt làm ảnh nhóm": ảnh đang nhấn giữ trong album, hoặc ảnh duy nhất của tin (như web).
    final pointed = msg.attachments.length > 1 ? focus : msg.attachments.firstOrNull;
    final avatarImage = !readOnly && _canSetGroupAvatar && pointed != null && pointed.isImage ? pointed : null;
    final hooks = _backend is ChatThreadMessageHooks ? _backend as ChatThreadMessageHooks : null;
    return ChatMessageMenuItems(
      onReact: _backend.supportsReactions && !readOnly ? (r) => _toggleReaction(msg, r, myUserId) : null,
      myReaction: myReaction,
      onReply: _backend.supportsReply && !readOnly && msg.kind != 'call' ? () => _startReply(msg, attachment: focus) : null,
      replyLabel: chatReplyActionLabel(msg, focus, perAttachment: _backend.supportsReplyToAttachment),
      onForward: _backend.supportsForward && isText ? () => _backend.forward(context, msg) : null,
      onCopy: msg.body.trim().isNotEmpty && msg.sticker == null && isText ? () => _copyMessage(msg.body) : null,
      onDownload: downloadLabel == null
          ? null
          : () => downloadChatAttachmentsToDevice(context, msg.attachments, urlLoader: _backend.attachmentUrl, downloadUrlLoader: _backend.attachmentDownloadUrl),
      downloadLabel: downloadLabel ?? 'Tải xuống',
      onShare: showShareAction(msg) ? () => unawaited(_shareFiles(msg, focus)) : null,
      pinned: _pins.any((p) => p.message.id == msg.id),
      onTogglePin: _backend.supportsPins && !readOnly ? () => _togglePinMessage(msg) : null,
      saved: _backend.isMessageSaved(msg.id),
      onToggleSave: _backend.supportsSaveMessage && (msg.body.trim().isNotEmpty || msg.attachments.isNotEmpty) ? () => _toggleSaved(msg) : null,
      onRemind: _backend.supportsReminders && _backend.hasMessageReminder && !readOnly ? () => _backend.openReminders(context, message: msg) : null,
      onMarkUnread: _backend.supportsMarkUnreadFrom ? () => _markUnreadFrom(msg) : null,
      onEdit: !readOnly && _backend.supportsEditAndRemove && _canEditMessage(msg, isMe) ? () => _startEdit(msg) : null,
      onSetGroupAvatar: avatarImage == null ? null : () => _setGroupAvatarFromMessage(avatarImage.id),
      extras: [
        // Mục riêng của nguồn chat (Tạo việc, "⚡ Biến thành…", Gỡ tin) — giữ khoá widget riêng của mục (vd. workMenuItem).
        if (hooks != null)
          for (final a in hooks.extraMessageActions(context, msg))
            ChatMenuExtraItem(
              key: 'hook-${a.key ?? a.title}',
              widgetKey: a.key,
              icon: a.leading ?? '⚡',
              label: a.title,
              onTap: a.onTap,
              danger: a.danger,
              lucide: a.leading == null && a.icon != null ? (a.slot, a.icon!) : null,
            ),
      ],
      onRecall: isMe && !readOnly && msg.kind != 'call' && _backend.supportsEditAndRemove ? () => _recall(msg) : null,
      recallable: _backend.canRecallLate || _withinRecallWindow(msg),
      recallNote: chatRecallWindowText(_backend.recallWindowMinutes),
      onHide: _backend.supportsHideForMe ? () => _hideForMe(msg) : null,
      slots: {
        for (final key in const [ChatThreadLookSlot.reply, ChatThreadLookSlot.forward]) key: ?widget.look?.slots[key],
      },
    );
  }

  /// Mở menu tin [msg]; tin đang mở menu có viền vàng tới khi đóng.
  Future<void> _openMessageMenu(ChatMessage msg, {required bool isMe, required String myUserId, ChatAttachment? focus}) async {
    if (msg.kind == 'system') return;
    final items = _messageMenuItems(msg, isMe: isMe, myUserId: myUserId, focus: focus);
    if (!chatMessageMenuHasContent(items)) return;
    HapticFeedback.selectionClick();
    setState(() => _menuMessageId = msg.id);
    await showChatMessageMenu(context, items);
    if (mounted) setState(() => _menuMessageId = null);
  }

  bool _withinRecallWindow(ChatMessage msg) {
    final window = _backend.recallWindowMinutes;
    if (window <= 0) return true;
    final at = DateTime.tryParse(msg.createdAt);
    return at != null && DateTime.now().toUtc().difference(at.toUtc()).inMilliseconds <= window * 60000;
  }

  /// Nguồn báo đổi tên / khoá ô soạn (kênh khách: tên gợi nhớ, nhóm giải tán): vẽ lại đầu khung và ô soạn.
  void _onBackendUi() {
    if (!mounted) return;
    setState(() {
      final t = _backend.liveTitle;
      if (t != null && t.trim().isNotEmpty) _groupTitle = t;
    });
  }

  /// Gỡ ghi danh điều khiển khung chat ([ChatThreadControl.register]).
  void Function()? _unregisterControl;

  /// "Xem tin nhắn gốc" từ màn xem ảnh / tệp: đóng các màn phía trên rồi cuộn tới tin (tải lùi nếu cần).
  Future<void> _openOriginal(String messageId) => _control.jumpTo(messageId);

  /// Tin đã thu hồi / tự xoá (trong các tin đã tải) thì không có "Xem tin nhắn gốc"; tin chưa tải coi như còn (kho Ảnh/Video đã bỏ tin thu hồi).
  bool _originalAvailable(String messageId) {
    for (final m in _messages) {
      if (m.id == messageId) return !m.isDeleted;
    }
    return true;
  }

  @override
  void dispose() {
    _unregisterControl?.call();
    if (identical(_backend.threadControl, _control)) _backend.threadControl = null;
    _backend.uiChanges?.removeListener(_onBackendUi);
    ChatBubbleVisibility.leaveChatScreen();
    ChatActiveConversation.leave(widget.conversation.id);
    WidgetsBinding.instance.removeObserver(this);
    _persistDraftNow();
    _emitTyping(false);
    _poll?.dispose();
    _reloadTimer?.cancel();
    _boardTimer?.cancel();
    _stopTypingTimer?.cancel();
    _flashTimer?.cancel();
    _voiceTick?.dispose();
    _voice?.removeListener(_onVoicePhaseChanged);
    _voice?.dispose();
    for (final t in _typingTimers.values) {
      t.cancel();
    }
    _typingTimers.clear();
    _unsubRealtime?.call();
    _scrollController.removeListener(_onScroll);
    _textController.removeListener(_onComposerTextChanged);
    _textController.dispose();
    _scrollController.dispose();
    _focusNode.removeListener(_onComposerFocus);
    _focusNode.dispose();
    _backend.dispose();
    super.dispose();
  }

  void _openGroupInfo(String myUserId) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => GroupInfoSheet(
          conversationId: _conv.id,
          initialTitle: _groupTitle,
          members: _members,
          fallbackMemberIds: _conv.memberIds,
          myUserId: myUserId,
          conversation: _conv,
          onRenamed: (newTitle) {
            if (mounted) {
              setState(() => _groupTitle = newTitle);
              context.read<ChatProvider>().loadConversations(silent: true);
            }
          },
          onMembersChanged: () {
            _loadMessages(silent: true);
            context.read<ChatProvider>().loadConversations(silent: true);
          },
          onLeftGroup: () {
            context.read<ChatProvider>().loadConversations(silent: true);
            if (mounted) Navigator.of(context).pop();
          },
          onHistoryCleared: () {
            if (mounted) {
              setState(() {
                _messages = [];
                _hasMore = false;
              });
            }
          },
          onConversationUpdated: (updated) {
            if (mounted) setState(() => _conv = updated);
          },
          pins: _pins,
          onJumpToMessage: (id) => unawaited(_scrollToMessageById(id)),
          onUnpin: _unpinById,
          onOpenDirect: _openDirectChat,
          onOpenConversation: (created) {
            if (!mounted) return;
            Navigator.of(context).push<void>(
              MaterialPageRoute(builder: (_) => ChatThreadScreen(conversation: created, title: created.title ?? 'Nhóm mới')),
            );
          },
          onHidden: () {
            if (mounted) Navigator.of(context).pop();
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final authUserId = context.select<AuthProvider, String>((a) => a.userId ?? '');
    final staffPeople = context.select<ChatProvider, List<ChatPerson>>((p) => p.people);
    final myUserId = _backend.selfParticipantId ?? authUserId;
    final people = _backend.participantDirectory ?? staffPeople;
    final mentionPeople = _backend.mentionPeople ?? chatMentionCandidates(_conv, _members, people);
    // Tô xanh tên đã chọn (kể cả khi khôi phục bản nháp: chỉ có mã người, tên lấy từ danh sách).
    final pickedNames = <String>{
      for (final p in [...mentionPeople, ...people])
        if (_selectedMentionIds.contains(p.id) && p.id != kChatMentionAllId) p.fullName,
    };
    if (!_textController.hasMentions(pickedNames, allowAll: _supportsMentionAll)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _textController.setMentions(pickedNames, allowAll: _supportsMentionAll);
      });
    }
    context.select<ChatProvider, PresenceSnapshot?>((p) => p.presence);
    context.select<ChatProvider, Map<String, String>>((p) => p.aliasesSnapshot); // biệt danh đổi → vẽ lại tiêu đề
    final chatProvider = context.read<ChatProvider>();

    // Xác định peerUserId cho cuộc trò chuyện 1-1
    String? peerUserId = widget.conversation.peerUserId;
    if ((peerUserId == null || peerUserId.isEmpty) && widget.conversation.kind == 'direct') {
      peerUserId = widget.conversation.memberIds.firstWhere(
        (id) => id.toLowerCase() != myUserId.toLowerCase(),
        orElse: () => '',
      );
    }

    final bool isPeerOnline = peerUserId != null && peerUserId.isNotEmpty && chatProvider.isUserOnline(peerUserId);

    // Xác định tiêu đề hiển thị
    String displayTitle = _groupTitle;
    if (widget.conversation.kind == 'direct' && peerUserId != null && peerUserId.isNotEmpty) {
      // Chat 1-1: tên gợi nhớ (đồng bộ với web/Trợ lý) > tên thật. Nhóm/@ vẫn dùng tên thật như web.
      final peerName = chatProvider.aliasOf(peerUserId) ?? chatSenderName(peerUserId, people);
      if (peerName.isNotEmpty && peerName != 'Người dùng') {
        displayTitle = peerName;
      }
    }

    // Xác định phụ đề hiển thị & trạng thái trực tuyến
    String displaySubtitle = _backend.liveSubtitle ?? widget.subtitle ?? '';
    bool isSubtitleOnline = false;

    if (widget.conversation.kind == 'company') {
      displaySubtitle = 'Tin nhắn gửi đến toàn bộ ${widget.conversation.memberCount} người trong công ty';
    } else if (widget.conversation.kind == 'group') {
      final onlineCount = widget.conversation.memberIds.where((m) => chatProvider.isUserOnline(m)).length;
      final prefix = widget.conversation.companyWide ? '${ChatConversation.companyGroupLabel} · ' : '';
      displaySubtitle = '$prefix${widget.conversation.memberCount} thành viên · $onlineCount đang trực tuyến';
    } else if (widget.conversation.kind == 'direct') {
      if (isPeerOnline) {
        displaySubtitle = 'Đang trực tuyến';
        isSubtitleOnline = true;
      } else {
        final lastSeen = peerUserId != null ? chatProvider.lastSeenOf(peerUserId) : null;
        if (lastSeen != null && lastSeen.isNotEmpty) {
          displaySubtitle = chatProvider.formatLastSeen(lastSeen);
        } else if (widget.subtitle != null && widget.subtitle!.isNotEmpty) {
          displaySubtitle = widget.subtitle!;
        } else {
          displaySubtitle = 'Ngoại tuyến';
        }
      }
    }

    final headerOpensTarget = !_backend.hasInfoScreen && _backend.onHeaderTap != null;
    // Mũi tên "bấm được" chỉ khi thanh đầu còn chỗ (không có nút gọi), để tên không bị bóp.
    final showHeaderChevron = headerOpensTarget && widget.trailingActions.isEmpty;
    final allMenu = [...widget.menuActions, ..._loadedMenuActions, ..._backend.threadMenuActions(context)];

    // Tìm tin nhắn cuối cùng của chính mình để hiển thị trạng thái "Đã xem" / "Đã gửi"
    ChatMessage? lastOwnMsg;
    for (int i = _messages.length - 1; i >= 0; i--) {
      final m = _messages[i];
      final isSystemMsg = m.kind == 'system' || (m.body.trim().isEmpty && m.attachments.isEmpty);
      if (!isSystemMsg && m.senderId.toLowerCase() == myUserId.toLowerCase() && !m.isDeleted) {
        lastOwnMsg = m;
        break;
      }
    }

    // Tin đang gửi chưa về qua tải lại (về rồi thì chỉ vẽ tin thật).
    final shownOutbox = [for (final p in _outbox) if (!_echoed(p)) p];

    final look = widget.look;
    final barFg = look?.barForeground;
    return Scaffold(
      backgroundColor: look?.pageBackground ?? WebPalette.neutral50,
      appBar: AppBar(
        elevation: look?.barBorder == null ? 0.5 : 0,
        scrolledUnderElevation: look?.barBorder == null ? null : 0,
        shape: look?.barBorder == null ? null : Border(bottom: BorderSide(color: look!.barBorder!)),
        backgroundColor: look?.barBackground ?? Colors.white,
        foregroundColor: barFg,
        systemOverlayStyle: look?.barOverlayStyle ?? (look?.barBackground == null ? null : SystemUiOverlayStyle.light),
        surfaceTintColor: Colors.transparent,
        leadingWidth: 44,
        // Chữ to: thanh đầu cao theo cỡ chữ (có trần) để tên 2 dòng / tên + dòng phụ không bị cắt.
        toolbarHeight: kToolbarHeight * math.min(textScaleOf(context), _headerMaxTextScale),
        leading: IconButton(
          key: const Key('chatThreadBack'),
          icon: _compact
              ? BrandSlotIcon.lucide(_slot(ChatThreadLookSlot.back, null), LucideIcons.chevronLeft, size: 22, color: barFg ?? WebPalette.neutral900)
              : Icon(LucideIcons.chevronLeft, size: 18, color: barFg ?? WebPalette.neutral900),
          onPressed: () => Navigator.pop(context),
        ),
        titleSpacing: 0,
        // Thanh đầu MỌI khung chat chỉ còn: ảnh + tên (+ dòng phụ) + Gọi + Video + "⋯". Mọi nút khác (thông tin, tìm, nhắc hẹn, họp
        // online, lịch nhóm, chi tiết công việc, phụ trách…) nằm trong "⋯" để tên luôn đủ chỗ ở màn hẹp / chữ to.
        actions: [
          ...widget.trailingActions,
          ...?ChatThreadScreen.headerActionsHook?.call(context, _conv),
          ..._backend.headerActions(context),
          // Kiểu Zalo: nút danh sách mở màn Tuỳ chọn (thông tin hội thoại), các mục menu nằm trong màn đó.
          if (_compact && (_backend.hasInfoScreen || _backend.onHeaderTap != null))
            IconButton(
              key: const Key('chatThreadOptions'),
              tooltip: 'Tuỳ chọn',
              constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
              icon: BrandSlotIcon.lucide(_slot(ChatThreadLookSlot.options, MobileIconSlots.chatThreadMore), LucideIcons.menu, size: 23, color: barFg ?? WebPalette.neutral600),
              onPressed: _backend.hasInfoScreen ? () => _openGroupInfo(myUserId) : () => _backend.onHeaderTap!(context),
            )
          else if (allMenu.isNotEmpty || _backend.hasInfoScreen || _backend.supportsSearch || _backend.supportsReminders)
            PopupMenuButton<String>(
              key: const Key('chatToolsMenu'),
              tooltip: 'Thêm',
              padding: EdgeInsets.zero,
              style: IconButton.styleFrom(minimumSize: const Size(40, 44), padding: EdgeInsets.zero),
              constraints: const BoxConstraints(minWidth: 200),
              icon: BrandSlotIcon.lucide(MobileIconSlots.chatThreadMore, LucideIcons.ellipsis, size: 24, color: barFg ?? WebPalette.neutral600),
              onSelected: (v) async {
                if (v == '_search') {
                  final hitId = await _backend.openSearch(context);
                  if (hitId != null && mounted) unawaited(_scrollToMessageById(hitId));
                } else if (v == '_reminders' && mounted) {
                  await _backend.openReminders(context);
                } else if (v == '_info' && mounted) {
                  _openGroupInfo(myUserId);
                } else {
                  for (final a in allMenu) {
                    if (a.id != v) continue;
                    final jump = await a.run(context);
                    if (jump != null && mounted) unawaited(_scrollToMessageById(jump));
                  }
                }
              },
              itemBuilder: (_) => [
                if (_backend.hasInfoScreen)
                  PopupMenuItem(
                    key: const Key('chatToolsInfo'),
                    value: '_info',
                    child: ListTile(dense: true, contentPadding: EdgeInsets.zero, leading: BrandSlotIcon.lucide(MobileIconSlots.chatThreadInfo, LucideIcons.info), title: Text(_conv.kind == 'group' ? 'Thông tin nhóm' : 'Thông tin hội thoại')),
                  ),
                for (final a in allMenu)
                  PopupMenuItem(
                    key: Key('chatTools-${a.id}'),
                    value: a.id,
                    child: ListTile(dense: true, contentPadding: EdgeInsets.zero, leading: BrandSlotIcon.lucide(a.slot, a.icon), title: Text(a.label)),
                  ),
                if (_backend.supportsSearch)
                  PopupMenuItem(
                    key: Key('chatToolsSearch'),
                    value: '_search',
                    child: ListTile(dense: true, contentPadding: EdgeInsets.zero, leading: BrandSlotIcon.lucide(MobileIconSlots.chatThreadSearch, LucideIcons.search), title: Text('Tìm tin nhắn')),
                  ),
                if (_backend.supportsReminders)
                  PopupMenuItem(
                    key: Key('chatToolsReminders'),
                    value: '_reminders',
                    child: ListTile(dense: true, contentPadding: EdgeInsets.zero, leading: BrandSlotIcon.lucide(MobileIconSlots.chatReminderList, LucideIcons.alarmClock), title: Text('Nhắc hẹn')),
                  ),
              ],
            ),
        ],
        title: InkWell(
          key: const Key('chatThreadHeader'),
          onTap: _backend.hasInfoScreen
              ? () => _openGroupInfo(myUserId)
              : (_backend.onHeaderTap == null ? null : () => _backend.onHeaderTap!(context)),
          borderRadius: BorderRadius.circular(10),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                _backend.headerAvatar(context, displayName: displayTitle, size: 34) ??
                    ChatConversationAvatar(
                      conversation: _conv,
                      displayName: displayTitle,
                      size: 34,
                      isOnline: widget.conversation.kind == 'direct' && isPeerOnline,
                    ),
                const SizedBox(width: 8),
                Expanded(
                  // Chữ to vẫn to lên nhưng có trần ở thanh đầu: tên 2 dòng / tên + dòng phụ 2 dòng vừa thanh, không cắt mất tên.
                  child: MediaQuery.withClampedTextScaling(
                    maxScaleFactor: _headerMaxTextScale,
                    child: ChatThreadHeaderTitle(
                      title: displayTitle,
                      subtitle: displaySubtitle,
                      titleStyle: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: barFg ?? WebPalette.neutral900),
                      subtitleStyle: TextStyle(
                        fontSize: 11.5,
                        color: look?.barSubtle ??
                            (isSubtitleOnline
                                ? WebPalette.success500X10b981
                                : (headerOpensTarget ? WebPalette.info600X1d4ed8 : WebPalette.neutral500)),
                        fontWeight: isSubtitleOnline || headerOpensTarget ? FontWeight.w600 : FontWeight.w500,
                      ),
                    ),
                  ),
                ),
                // Chat công việc: bấm tiêu đề để nhảy sang dự án; mũi tên báo là bấm được.
                if (showHeaderChevron)
                  Icon(LucideIcons.chevronRight, key: const Key('chatThreadHeaderChevron'), size: 18, color: look?.barSubtle ?? WebPalette.neutral500),
              ],
            ),
          ),
        ),
      ),
      body: Column(
        children: [
          ?widget.topBanner,
          if (_error != null)
            ChatInlineErrorLine(
              text: _error!,
              onClose: () => setState(() => _error = null),
              actionLabel: _errorIsLoad ? 'Thử lại' : null,
              onAction: _errorIsLoad ? () => _loadMessages(silent: _messages.isNotEmpty) : null,
            ),
          // Nhóm: ghi chú đang ghim / bình chọn đang mở (như web `BoardBar`), trên thanh tin đã ghim.
          if (_board != null) ChatGroupBoardBar(notes: _boardNotes, polls: _boardPolls, onOpenNotes: () => _openBoard(polls: false), onOpenPolls: () => _openBoard(polls: true)),
          if (_pins.isNotEmpty)
            ChatPinnedMessagesBar(
              pins: _pins,
              onTapMessage: _scrollToMessageById,
              onUnpin: _unpinById,
              pinSlot: _slot(ChatThreadLookSlot.pin, MobileIconSlots.chatPinPinnedMessage),
              unpinSlot: widget.look?.slots[ChatThreadLookSlot.unpin],
            ),
          if (_unreadSummary case final unread?)
            ChatUnreadSummaryCard(
              key: ValueKey('unreadSummary_${unread.messages.last.id}'),
              count: unread.count,
              subject: widget.title,
              notes: [
                for (final m in unread.messages)
                  AssistantSummaryNote(at: DateTime.tryParse(m.createdAt) ?? DateTime.now(), by: chatSenderName(m.senderId, people), text: chatMaskLongNumbers(m.body)),
              ],
              onOpenNote: (i) {
                if (i >= 0 && i < unread.messages.length) unawaited(_scrollToMessageById(unread.messages[i].id));
              },
            ),
          // Message List
          Expanded(
            child: Stack(
              children: [
                Positioned.fill(
                  child: _isLoading
                      ? const Center(child: CircularProgressIndicator(color: AppColors.emerald, strokeWidth: 2))
                      : _messages.isEmpty && _outbox.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(LucideIcons.messageCircle, size: 48, color: AppColors.slate400),
                              const SizedBox(height: 10),
                              Text(
                                'Chưa có tin nhắn nào',
                                style: TextStyle(color: AppColors.slate500, fontSize: 14, fontWeight: FontWeight.w500),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Hãy gửi lời chào đến mọi người!',
                                style: TextStyle(color: AppColors.slate400, fontSize: 12),
                              ),
                            ],
                          ),
                        )
                      : NotificationListener<ScrollMetricsNotification>(
                          onNotification: _onListMetrics,
                          child: NotificationListener<ScrollNotification>(
                          onNotification: _onListScroll,
                          child: ListView.builder(
                          controller: _scrollController,
                          physics: const BouncingScrollPhysics(),
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
                          itemCount: _messages.length + (_isLoadingMore ? 1 : 0) + shownOutbox.length,
                          itemBuilder: (context, index) {
                            if (_isLoadingMore && index == 0) {
                              return const Padding(
                                padding: EdgeInsets.only(bottom: 12),
                                child: Center(
                                  child: SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(strokeWidth: 2),
                                  ),
                                ),
                              );
                            }
                            final msgIndex = _isLoadingMore ? index - 1 : index;
                            // Tin đang gửi / gửi lỗi nằm cuối dải tin cho tới khi máy chủ trả về đúng tin đó.
                            if (msgIndex >= _messages.length) {
                              final p = shownOutbox[msgIndex - _messages.length];
                              return _buildMessageItem(
                                msg: p.view(widget.conversation.id, myUserId),
                                isMe: true,
                                isLastOwnMessage: msgIndex - _messages.length == shownOutbox.length - 1,
                                members: _members,
                                showSenderHeader: false,
                                senderName: '',
                                avatarColor: Colors.transparent,
                                myUserId: myUserId,
                                people: people,
                                pending: p,
                              );
                            }
                            final msg = _messages[msgIndex];
                            final isMe = msg.senderId.toLowerCase() == myUserId.toLowerCase();
                            final prevMsg = msgIndex > 0 ? _messages[msgIndex - 1] : null;
                            final nextMsg = msgIndex + 1 < _messages.length ? _messages[msgIndex + 1] : null;
                            // Còn tin đang gửi ở cuối: dòng trạng thái thuộc tin đó.
                            final isLastOwnMessage = isMe &&
                                shownOutbox.isEmpty &&
                                (lastOwnMsg != null && lastOwnMsg.id.isNotEmpty && msg.id == lastOwnMsg.id);

                            return _buildMessageRowWithDivider(
                              msg: msg,
                              prevMsg: prevMsg,
                              nextMsg: nextMsg,
                              isMe: isMe,
                              isLastOwnMessage: isLastOwnMessage,
                              members: _members,
                              people: people,
                              myUserId: myUserId,
                            );
                          },
                        ),
                        ),
                        ),
                ),
                // Nút "xuống tin mới nhất" khi đang đọc tin cũ; có tin mới tới thì ghi "Tin mới" (web `unseenBelow`).
                if (!_atBottom && !_isLoading && _messages.isNotEmpty)
                  Positioned(
                    right: 14,
                    bottom: 12,
                    child: ChatJumpLatestButton(
                      hasNew: _unseenBelow,
                      slot: _slot(ChatThreadLookSlot.jumpLatest, MobileIconSlots.chatThreadJumpLatest),
                      onTap: () {
                        setState(() => _unseenBelow = false);
                        _scrollToBottom();
                      },
                    ),
                  ),
              ],
            ),
          ),

          // Typing indicator
          ChatTypingIndicatorBar(
            typingNames: _typingTimers.keys.map((uid) {
              final named = _backend.typingNameOf(uid);
              if (named != null) return named;
              final p = people.where((x) => x.id.toLowerCase() == uid.toLowerCase()).firstOrNull;
              if (p != null && p.fullName.isNotEmpty) return p.fullName;
              final resolved = UserResolver.resolveName(uid, fallback: '');
              return (resolved.isNotEmpty && !UserResolver.isUuid(resolved)) ? resolved : 'Ai đó';
            }).toList(),
          ),

          // @mention autocomplete suggestions (hỗ trợ @all ở nhóm & cuộc chung)
          if (_mentionQuery != null)
            ChatMentionSuggestionsBar(
              suggestions: [
                if (_supportsMentionAll && (_mentionQuery!.isEmpty || 'all'.startsWith(_mentionQuery!.toLowerCase())))
                  ChatPerson(
                    id: kChatMentionAllId,
                    fullName: 'all · Nhắc tất cả mọi người',
                    email: 'Thông báo đến toàn bộ thành viên',
                  ),
                ...mentionPeople
                    .where(
                      (p) =>
                          p.id.toLowerCase() != myUserId.toLowerCase() &&
                          (_mentionQuery!.isEmpty ||
                              p.fullName.toLowerCase().contains(_mentionQuery!.toLowerCase()) ||
                              p.email.toLowerCase().contains(_mentionQuery!.toLowerCase())),
                    )
                    .take(6),
              ],
              onSelect: _insertMention,
            ),

          // Bảng chọn theo ký tự gợi mở ("/" mẫu trả lời nhanh, "#" chứng từ) của nguồn chat.
          if (_trigger != null && _editingMessage == null && _backend.composerLockedReason == null)
            for (final t in _backend.composerTriggers)
              if (t.char == _trigger!.char)
                t.builder(context, ChatComposerTriggerArgs(query: _trigger!.query, insert: _insertFromTrigger, close: _closeComposerTrigger)),

          // Composer
          _buildComposer(),
        ],
      ),
    );
  }

  Widget _buildMessageRowWithDivider({
    required ChatMessage msg,
    required ChatMessage? prevMsg,
    ChatMessage? nextMsg,
    required bool isMe,
    required bool isLastOwnMessage,
    required List<ChatMember> members,
    required List<ChatPerson> people,
    required String myUserId,
  }) {
    DateTime? currentDate;
    DateTime? prevDate;
    try {
      final parsed = DateTime.parse(msg.createdAt);
      currentDate = (parsed.isUtc || msg.createdAt.endsWith('Z')) ? parsed.toLocal() : parsed;
    } catch (_) {}
    if (prevMsg != null) {
      try {
        final parsed = DateTime.parse(prevMsg.createdAt);
        prevDate = (parsed.isUtc || prevMsg.createdAt.endsWith('Z')) ? parsed.toLocal() : parsed;
      } catch (_) {}
    }

    // 1. Kiểm tra ngày hoặc khoảng gián đoạn >= 30 phút
    bool showDateDivider = false;
    String dividerLabel = '';

    if (currentDate != null) {
      if (prevDate == null) {
        showDateDivider = true;
        dividerLabel = chatDateDividerLabel(currentDate);
      } else {
        final sameDay =
            currentDate.year == prevDate.year && currentDate.month == prevDate.month && currentDate.day == prevDate.day;
        final minuteDiff = currentDate.difference(prevDate).inMinutes.abs();

        if (!sameDay) {
          showDateDivider = true;
          dividerLabel = chatDateDividerLabel(currentDate);
        } else if (minuteDiff >= 30) {
          showDateDivider = true;
          // Hiển thị mốc giờ phút gián đoạn 30p như Web ERP (ví dụ: 14:38)
          dividerLabel = chatFormatTime(msg.createdAt);
        }
      }
    }

    // 2. Kiểm tra xem có hiển thị tên người gửi & avatar không
    // Bắt buộc hiển thị tên nếu không phải tôi AND (sau mốc ngày/30p, hoặc tin đầu, hoặc đổi người gửi, hoặc cách xa >= 5 phút)
    bool showSenderHeader = false;
    if (!isMe) {
      if (showDateDivider ||
          prevMsg == null ||
          prevMsg.senderId.toLowerCase() != msg.senderId.toLowerCase() ||
          (prevDate != null && currentDate != null && currentDate.difference(prevDate).inMinutes.abs() >= 5)) {
        showSenderHeader = true;
      }
    }

    final senderName = chatSenderName(msg.senderId, people);
    final avatarColor = chatSenderColor(msg.senderId);
    // Kiểu Zalo: giờ chỉ ở tin CUỐI của cụm (tin sau đổi người, cách >= 5 phút, sang mốc ngày / 30 phút, hoặc là tin hệ thống).
    var showTime = true;
    if (_compact && nextMsg != null && currentDate != null) {
      DateTime? nextDate;
      try {
        final parsed = DateTime.parse(nextMsg.createdAt);
        nextDate = (parsed.isUtc || nextMsg.createdAt.endsWith('Z')) ? parsed.toLocal() : parsed;
      } catch (_) {}
      final sameSender = nextMsg.senderId.toLowerCase() == msg.senderId.toLowerCase();
      final nextSystem = nextMsg.kind == 'system';
      final close = nextDate != null &&
          nextDate.year == currentDate.year &&
          nextDate.month == currentDate.month &&
          nextDate.day == currentDate.day &&
          nextDate.difference(currentDate).inMinutes.abs() < 5;
      showTime = !(sameSender && !nextSystem && close);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showDateDivider) ChatDateDividerPill(label: dividerLabel),
        _buildMessageItem(
          msg: msg,
          isMe: isMe,
          isLastOwnMessage: isLastOwnMessage,
          members: members,
          showSenderHeader: showSenderHeader,
          senderName: senderName,
          avatarColor: avatarColor,
          myUserId: myUserId,
          people: people,
          showTime: showTime,
        ),
      ],
    );
  }

  Widget _buildMessageItem({
    required ChatMessage msg,
    required bool isMe,
    required bool isLastOwnMessage,
    required List<ChatMember> members,
    required bool showSenderHeader,
    required String senderName,
    required Color avatarColor,
    required String myUserId,
    required List<ChatPerson> people,
    _PendingSend? pending,
    bool showTime = true,
  }) {
    // Thẻ nghiệp vụ ERP (kênh khách ERP Connect): nguồn chat tự vẽ (nút trên thẻ, mở chi tiết); nguồn không cài → bong bóng chữ.
    final cardHooks = _cardHooks;
    if (msg.erpCard != null && !msg.isDeleted && cardHooks != null) {
      final card = cardHooks.buildMessageCard(context, msg, isMe: isMe, refresh: _scheduleReload);
      if (card != null) return Padding(padding: EdgeInsets.only(top: showSenderHeader ? 8 : 4, bottom: 4), child: card);
    }

    // Thẻ cuộc gọi (máy chủ tạo khi cuộc gọi kết thúc): không có menu sửa/thu hồi/trả lời. Khối `call` thiếu → bong bóng chữ.
    if (msg.call != null && !msg.isDeleted) {
      final card = ChatCallHooks.cardBuilder?.call(
        context,
        msg,
        _conv,
        isMe: isMe,
        myUserId: myUserId,
        time: chatFormatTime(msg.createdAt),
      );
      if (card != null) return Padding(padding: EdgeInsets.only(top: showSenderHeader ? 8 : 4, bottom: 4), child: card);
    }

    // Tin hệ thống có thẻ riêng của nguồn (thẻ sự kiện nhóm, thẻ cuộc họp online của kênh khách...).
    if (msg.kind == 'system' && !msg.isDeleted) {
      final card = _backend.systemCard(context, msg);
      if (card != null) return Padding(padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 12), child: card);
    }

    // Tin nhắn hệ thống (tạo nhóm, đổi tên, đổi/gỡ ảnh, thêm/xóa/rời nhóm) — khớp 1:1 Web `systemText`
    if (msg.kind == 'system' || (msg.body.trim().isEmpty && msg.attachments.isEmpty && msg.sticker == null && msg.location == null && !msg.isDeleted)) {
      String resolveMemberName(String uid) {
        if (uid.toLowerCase() == myUserId.toLowerCase()) return 'Bạn';
        final p = people.where((x) => x.id.toLowerCase() == uid.toLowerCase()).firstOrNull;
        if (p != null && p.fullName.isNotEmpty) return p.fullName;
        final r = UserResolver.resolveName(uid, fallback: '');
        return (r.isNotEmpty && !UserResolver.isUuid(r)) ? r : 'Thành viên';
      }

      final actor = isMe ? 'Bạn' : senderName;
      final formattedEvent = formatChatSystemEvent(msg.systemEvent, actor, resolveMemberName);
      final groupName = _groupTitle.trim();
      final systemText =
          formattedEvent ?? (msg.body.trim().isNotEmpty ? msg.body.trim() : '$actor đã tạo nhóm "$groupName"');
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
        child: Center(
          child: Text(
            systemText,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12.5, color: WebPalette.neutral500, fontWeight: FontWeight.w500),
          ),
        ),
      );
    }

    if (msg.isDeleted) {
      // Tin đã thu hồi / tự xoá / bị gỡ: menu chỉ còn "Xoá chỉ ở phía tôi" (nơi có), mở bằng nhấn giữ hoặc "⋯" như mọi tin.
      final canMenu = _backend.supportsHideForMe;
      void openRecalledMenu() => unawaited(_openMessageMenu(msg, isMe: isMe, myUserId: myUserId));
      final cs = Theme.of(context).colorScheme;
      final more = canMenu && !_compact ? _MessageMoreButton(key: Key('msgMore-${msg.id}'), onTap: openRecalledMenu) : null;
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Align(
          alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (isMe) ?more,
              Flexible(
                child: GestureDetector(
                  onLongPress: canMenu ? openRecalledMenu : null,
                  child: Container(
                    key: Key('recalled-${msg.id}'),
                    margin: EdgeInsets.only(left: isMe ? 0 : 36),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                    decoration: BoxDecoration(
                      color: Colors.grey.shade100,
                      borderRadius: BorderRadius.circular(12),
                      border: _menuMessageId == msg.id
                          ? Border.all(color: WebPalette.primary500Xfbbf24, width: 3)
                          : Border.all(color: Colors.grey.shade300, width: 0.8),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(LucideIcons.ban, size: 13, color: Colors.grey.shade500),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            chatRecalledText(msg, isMe: isMe),
                            style: TextStyle(fontSize: 12, fontStyle: FontStyle.italic, color: Colors.grey.shade500),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(chatFormatTime(msg.createdAt), style: TextStyle(fontSize: 10, color: cs.onSurfaceVariant.withValues(alpha: 0.7))),
                      ],
                    ),
                  ),
                ),
              ),
              if (!isMe) ?more,
            ],
          ),
        ),
      );
    }

    // Thẻ trong bong bóng của nguồn (chia sẻ bài Nhật ký của vùng Cá nhân): thay chữ dự phòng "Bài viết của …".
    final inlineCard = msg.kind == kChatSocialPostKind && msg.socialPost != null ? cardHooks?.buildInlineCard(context, msg, isMe: isMe) : null;

    // Nguồn có chỗ cắm cho từng tin (kênh khách phía nhân viên: "⚡ Biến thành…", viền gợi ý, chip bản ghi).
    final msgHooks = _backend is ChatThreadMessageHooks ? _backend as ChatThreadMessageHooks : null;
    final highlighted = msgHooks?.highlightMessage(msg) ?? false;
    final footer = msgHooks?.buildMessageFooter(context, msg, isMe: isMe);
    final canOpenSender = !isMe && _backend.canOpenSenderDirect(msg.senderId);

    // Tin đang gửi / gửi lỗi: chưa có mã tin của máy chủ nên không có menu, trả lời, chuyển tiếp.
    final interactive = pending == null;

    // [focus]: ảnh/tệp đang được nhấn giữ trong tin (album): "Trả lời" trả lời đúng ảnh đó.
    void openActions([ChatAttachment? focus]) {
      if (interactive) unawaited(_openMessageMenu(msg, isMe: isMe, myUserId: myUserId, focus: focus));
    }

    return Padding(
      padding: EdgeInsets.only(top: showSenderHeader ? 8 : 2, bottom: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: isMe ? MainAxisAlignment.end : MainAxisAlignment.start,
        children: [
          // Avatar for other senders
          if (!isMe) ...[
            if (showSenderHeader)
              GestureDetector(
                key: Key('senderAvatar-${msg.id}'),
                onTap: canOpenSender ? () => _openDirectChat(msg.senderId, senderName) : null,
                child: UserAvatar(
                  userId: msg.senderId,
                  name: senderName,
                  size: 28,
                  background: avatarColor,
                  foreground: Colors.white,
                  fontSize: 10,
                ),
              )
            else
              const SizedBox(width: 28), // Spacing alignment if same sender
            const SizedBox(width: 8),
          ],

          // Bubble & Sender Name & Reactions
          Flexible(
            child: Column(
              crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
              children: [
                if (!isMe && showSenderHeader && (!_compact || _backend.isGroupThread))
                  GestureDetector(
                    key: Key('senderName-${msg.id}'),
                    onTap: canOpenSender ? () => _openDirectChat(msg.senderId, senderName) : null,
                    child: Padding(
                      padding: const EdgeInsets.only(left: 2, bottom: 3),
                      child: Text(
                        senderName,
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: WebPalette.neutral600),
                      ),
                    ),
                  ),

                // Nút "⋯" cạnh bong bóng (như Zalo): bấm là ra cùng menu với nhấn giữ (trả lời, chuyển tiếp, chia sẻ...).
                Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    if (isMe && interactive && !_compact) _MessageMoreButton(key: Key('msgMore-${msg.id}'), onTap: openActions),
                    Flexible(
                      child: GestureDetector(
                  onLongPress: interactive ? openActions : null,
                  child: Opacity(
                    opacity: pending != null && !pending.failed ? 0.7 : 1,
                    child: msg.sticker != null
                      ? DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            border: _menuMessageId == msg.id ? Border.all(color: WebPalette.primary500Xfbbf24, width: 3) : null,
                          ),
                          child: _buildStickerBody(msg, isMe: isMe, people: people),
                        )
                      : Container(
                    constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.74),
                    padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
                    decoration: BoxDecoration(
                      color: isMe ? ChatMine.bg(context) : (widget.look?.otherBubble ?? Colors.white),
                      borderRadius: widget.look?.bubbleRadius != null
                          ? BorderRadius.circular(widget.look!.bubbleRadius!)
                          : BorderRadius.only(
                              topLeft: const Radius.circular(16),
                              topRight: const Radius.circular(16),
                              bottomLeft: Radius.circular(isMe ? 16 : 4),
                              bottomRight: Radius.circular(isMe ? 4 : 16),
                            ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.04),
                          blurRadius: 6,
                          offset: const Offset(0, 2),
                        ),
                      ],
                      // Viền vàng: tin đang mở menu nhấn giữ (mẫu màn 12, 3px) hoặc tin của khách có từ khoá gợi ý "Biến thành…"
                      // (mẫu màn 15, 2.5px); nếu không thì theo "look" của khung.
                      border: _menuMessageId == msg.id
                          ? Border.all(color: WebPalette.primary500Xfbbf24, width: 3)
                          : highlighted
                          ? Border.all(color: WebPalette.primary500Xfbbf24, width: 2.5)
                          : (isMe || widget.look?.otherBubbleBorder == false ? null : Border.all(color: WebPalette.neutral200)),
                    ),
                    child: Column(
                      crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                      children: [
                        // Trích dẫn tin gốc (ảnh thu nhỏ đúng ảnh được trả lời + "Ảnh 3/6"); bấm cuộn tới và làm nổi ảnh đó.
                        if (msg.replyTo != null) _quoteBox(msg.replyTo!, isMe: isMe, people: people),

                        if (msg.attachments.isNotEmpty) ...[
                          ChatAttachmentBubbleList(
                            attachments: msg.attachments,
                            isMe: isMe,
                            isGroup: interactive && _canSetGroupAvatar,
                            onSetGroupAvatar: interactive && _canSetGroupAvatar ? _setGroupAvatarFromMessage : null,
                            urlLoader: _backend.attachmentUrl,
                            downloadUrlLoader: _backend.attachmentDownloadUrl,
                            pdfLoader: _backend.attachmentPdfPreview,
                            onReply: interactive ? () => _startReply(msg) : null,
                            onReplyAttachment: interactive && _backend.supportsReply ? (a) => _startReply(msg, attachment: a) : null,
                            onLongPressAttachment: interactive ? (a) => openActions(a) : null,
                            highlightAttachmentId: _flashMessageId == msg.id ? _flashAttachmentId : null,
                            onForward: interactive ? () => _backend.forward(context, msg) : null,
                            messageId: msg.id,
                            senderId: msg.senderId,
                            createdAt: msg.createdAt,
                            gallerySource: (seed) => _gallerySource(seed, people),
                            onOpenOriginal: _openOriginal,
                            originalAvailable: _originalAvailable,
                          ),
                          if (msg.body.trim().isNotEmpty) const SizedBox(height: 6),
                        ],
                        if (msg.location != null) ...[
                          if (typedTextOfLocationMessage(msg.body).isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: ChatMessageBody(text: typedTextOfLocationMessage(msg.body), isMe: isMe, mentionNames: [for (final p in people) p.fullName]),
                            ),
                          ChatLocationCard(message: msg, isMe: isMe, source: _backend.locationSource),
                        ]
                        else if (inlineCard != null)
                          inlineCard
                        else if (msg.body.trim().isNotEmpty && ChatContactCard.tryParse(msg.body) != null)
                          ChatContactCardView(card: ChatContactCard.tryParse(msg.body)!, isMe: isMe)
                        else if (msg.body.trim().isNotEmpty)
                          ChatMessageBody(
                            text: msg.body,
                            isMe: isMe,
                            mentionNames: [for (final p in people) p.fullName],
                          ),
                        if (showTime || msg.isEdited) ...[
                        const SizedBox(height: 3),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (msg.isEdited) ...[
                              Text(
                                '(đã sửa) ',
                                style: TextStyle(
                                  color: isMe ? ChatMine.faint(context) : WebPalette.neutral400,
                                  fontSize: 9.5,
                                  fontStyle: FontStyle.italic,
                                ),
                              ),
                            ],
                            // Giờ gửi trong bong bóng (kiểu Zalo: chỉ tin cuối của cụm); trạng thái ở dòng dưới tin cuối, không có ✔.
                            if (showTime)
                              Text(
                                chatFormatTime(msg.createdAt),
                                key: Key('msgTime-${msg.id}'),
                                style: TextStyle(color: isMe ? ChatMine.sub(context) : WebPalette.neutral400, fontSize: 10),
                              ),
                          ],
                        ),
                        ],
                      ],
                    ),
                  ),
                  ),
                ),
                    ),
                    if (!isMe && !_compact) _MessageMoreButton(key: Key('msgMore-${msg.id}'), onTap: openActions),
                  ],
                ),
                // Tin gửi lỗi: "Gửi lỗi · Gửi lại · Bỏ" ngay dưới tin (tin nào lỗi cũng gửi lại được).
                if (pending != null && pending.failed)
                  ChatOwnStatusLine(
                    status: ChatOwnStatus.failed,
                    textKey: Key('pendingStatus-${pending.clientId}'),
                    retryKey: Key('pendingRetry-${pending.clientId}'),
                    discardKey: Key('pendingDiscard-${pending.clientId}'),
                    onRetry: () => _retryPending(pending),
                    onDiscard: () => _discardPending(pending),
                  ),
                ?footer,

                // Reactions display capsule under the bubble
                ChatReactionsDisplay(
                  msg: msg,
                  isMe: isMe,
                  myUserId: myUserId,
                  people: people,
                  onToggle: (r) => _toggleReaction(msg, r, myUserId),
                ),

                // Dòng trạng thái chỉ dưới TIN CUỐI của mình: "Đang gửi" / "Đã gửi" / "Đã nhận" / "Đã xem" + ảnh đại diện.
                if (isLastOwnMessage && pending != null && !pending.failed)
                  ChatOwnStatusLine(status: ChatOwnStatus.sending, textKey: Key('pendingStatus-${pending.clientId}'))
                else if (isLastOwnMessage && pending == null)
                  ChatSeenStatusLine(msg: msg, members: members, myUserId: myUserId, people: people, showsReadReceipt: _backend.showsReadReceiptOf),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Tin nhãn dán: lớn, không bong bóng; trả lời (nếu có) ở trên, giờ ở dưới.
  Widget _buildStickerBody(ChatMessage msg, {required bool isMe, required List<ChatPerson> people}) {
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: math.min(MediaQuery.sizeOf(context).width * 0.62, 180)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          if (msg.replyTo != null) _quoteBox(msg.replyTo!, isMe: false, people: people),
          ChatStickerMessage(id: msg.sticker!),
          Padding(
            padding: const EdgeInsets.only(top: 2, left: 4, right: 4),
            child: Text(chatFormatTime(msg.createdAt), key: Key('msgTime-${msg.id}'), style: const TextStyle(color: WebPalette.neutral400, fontSize: 10)),
          ),
        ],
      ),
    );
  }

  /// Menu ba chấm của ô soạn tin: ảnh, tệp, danh thiếp (mục theo [composerMenuActions]).
  Future<void> _openComposerMenu() async {
    final actions = composerMenuActions(
      hasImageButton: _backend.hasImageButton,
      editing: _editingMessage != null,
      hasLocation: _backend.supportsLocation,
      hasProjectDocuments: _backend.supportsProjectDocuments,
    );
    if (actions.isEmpty) return;
    final picked = await showAppModalBottomSheet<ChatComposerAction>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => ChatComposerMenuSheet(
        actions: actions,
        // Kiểu Zalo (vỏ khách): ảnh / tệp / vị trí của khay công cụ theo vị trí icon của khung.
        slots: {
          for (final (action, key) in const [
            (ChatComposerAction.image, ChatThreadLookSlot.image),
            (ChatComposerAction.file, ChatThreadLookSlot.file),
            (ChatComposerAction.location, ChatThreadLookSlot.location),
          ])
            action: ?widget.look?.slots[key],
        },
      ),
    );
    if (!mounted || picked == null) return;
    switch (picked) {
      case ChatComposerAction.camera:
        await _captureAndUploadPhoto();
      case ChatComposerAction.image:
        await _pickAndUploadAttachments(imagesOnly: true);
      case ChatComposerAction.file:
        await _pickAndUploadAttachments();
      case ChatComposerAction.contact:
        if (!_isUploadingAttachments && !_isSendingMessage) await _sendContactCard();
      case ChatComposerAction.location:
        if (!_isUploadingAttachments && !_isSendingMessage) await _shareLocation();
      case ChatComposerAction.projectDocument:
        final picked = await _backend.pickProjectDocuments(context);
        if (!mounted || picked.isEmpty) return;
        setState(() {
          for (final a in picked) {
            if (!_pendingAttachments.any((x) => x.id == a.id)) _pendingAttachments.add(a);
          }
        });
    }
  }

  /// Ô soạn kiểu Zalo: cảm xúc bên trái, ô "Tin nhắn"; bên phải khi trống: "⋯" (ảnh, tệp, vị trí…), mic, ảnh; có chữ / có tệp chờ gửi / đang
  /// sửa: nút gửi. Mọi icon qua vị trí icon của khung ([ChatThreadLook.slots]).
  Widget _compactInputRow({required bool hasEdit, required bool recording, required VoiceRecorderController? voice}) {
    Widget icon(String key, String? slotKey, String? fallback, IconData data, VoidCallback? onTap, {String? tooltip, Color? color}) => IconButton(
      key: Key(key),
      tooltip: tooltip,
      visualDensity: VisualDensity.compact,
      constraints: const BoxConstraints(minWidth: 40, minHeight: 44),
      padding: EdgeInsets.zero,
      onPressed: onTap,
      icon: BrandSlotIcon.lucide(slotKey == null ? fallback : _slot(slotKey, fallback), data, size: 24, color: color ?? WebPalette.neutral600),
    );
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: _textController,
      builder: (context, value, _) {
        final canSend = hasEdit || value.text.trim().isNotEmpty || _pendingAttachments.isNotEmpty;
        return Row(
          children: [
            if (!recording)
              icon(
                'chatComposerEmoji',
                // Đang mở bảng cảm xúc: nút thành "bàn phím".
                _showEmoji ? ChatThreadLookSlot.keyboard : ChatThreadLookSlot.emoji,
                _showEmoji ? null : MobileIconSlots.chatComposerEmoji,
                _showEmoji ? LucideIcons.keyboard : LucideIcons.smile,
                _toggleEmoji,
                tooltip: _showEmoji ? 'Bàn phím' : 'Biểu tượng cảm xúc',
                color: _showEmoji ? WebPalette.info500 : null,
              ),
            if (recording)
              Expanded(child: _voiceRecordingBar(voice!))
            else
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: widget.look?.composerField ?? WebPalette.neutral100,
                    borderRadius: BorderRadius.circular(widget.look?.composerRadius ?? 24),
                    border: widget.look?.composerBorder == null ? null : Border.all(color: widget.look!.composerBorder!),
                  ),
                  child: TextField(
                    key: const Key('chatComposerField'),
                    controller: _textController,
                    focusNode: _focusNode,
                    minLines: 1,
                    maxLines: 6,
                    textInputAction: TextInputAction.newline,
                    onSubmitted: (_) => _sendMessage(),
                    onTap: () {
                      if (_showEmoji) setState(() => _showEmoji = false);
                    },
                    contentInsertionConfiguration: (_backend.pasteImageTypes.isEmpty || hasEdit)
                        ? null
                        : ContentInsertionConfiguration(allowedMimeTypes: _backend.pasteImageTypes.toList(), onContentInserted: _onContentInserted),
                    decoration: InputDecoration(
                      hintText: hasEdit ? chatComposerHint('', editing: true) : 'Tin nhắn',
                      hintMaxLines: 1,
                      hintStyle: const TextStyle(fontSize: 15, color: WebPalette.neutral400),
                      border: InputBorder.none,
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(vertical: 11),
                    ),
                  ),
                ),
              ),
            const SizedBox(width: 4),
            if (canSend && !recording)
              Container(
                key: const Key('chatComposerSend'),
                decoration: BoxDecoration(
                  shape: widget.look?.sendRadius == null ? BoxShape.circle : BoxShape.rectangle,
                  borderRadius: widget.look?.sendRadius == null ? null : BorderRadius.circular(widget.look!.sendRadius!),
                  color: hasEdit ? WebPalette.warning600Xd97706 : ChatMine.bg(context),
                ),
                child: IconButton(
                  tooltip: 'Gửi',
                  icon: BrandSlotIcon.lucide(_slot(ChatThreadLookSlot.send, MobileIconSlots.chatComposerSend), hasEdit ? LucideIcons.check : LucideIcons.send, color: hasEdit ? Colors.white : ChatMine.fg(context), size: 18),
                  onPressed: _sendMessage,
                ),
              )
            else ...[
              if (!recording)
                icon(
                  'chatComposerMore',
                  ChatThreadLookSlot.more,
                  MobileIconSlots.chatComposerMore,
                  LucideIcons.ellipsis,
                  _isUploadingAttachments ? null : _openComposerMenu,
                  tooltip: 'Thêm',
                ),
              if (voice != null && !hasEdit) _voiceMicButton(voice),
              if (!recording && _backend.hasImageButton)
                icon(
                  'chatComposerImage',
                  ChatThreadLookSlot.image,
                  null,
                  LucideIcons.image,
                  _isUploadingAttachments ? null : () => unawaited(_pickAndUploadAttachments(imagesOnly: true)),
                  tooltip: 'Ảnh',
                ),
            ],
          ],
        );
      },
    );
  }

  /// Nhóm đã tắt quyền gửi tin của thành viên: thành viên thường không soạn được tin (trưởng/phó nhóm vẫn gửi).
  bool get _postLocked => _conv.kind == 'group' && !chatMayPost(_conv.myRole, _conv.groupSettings);

  /// Nút 🎤 nhấn giữ để ghi âm (giữ nguyên element qua Key để cử chỉ nhấn-giữ không đứt khi ô soạn đổi thành dải ghi âm).
  Widget _voiceMicButton(VoiceRecorderController v) {
    final recording = v.isRecording;
    final cancel = _voiceWillCancel;
    final bg = recording ? (cancel ? WebPalette.danger400Xef4444 : ChatMine.bg(context)) : Colors.transparent;
    return GestureDetector(
      key: const Key('chatVoiceMic'),
      behavior: HitTestBehavior.opaque,
      onLongPressStart: (_) => unawaited(_startVoice()),
      onLongPressMoveUpdate: (d) => _updateVoiceDrag(d.localOffsetFromOrigin.dy),
      onLongPressEnd: (_) => unawaited(_endVoice()),
      onLongPressCancel: () => unawaited(_cancelVoice()),
      child: Semantics(
        button: true,
        label: 'Nhấn giữ để ghi âm',
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          width: 44,
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(shape: BoxShape.circle, color: bg),
          child: BrandSlotIcon.lucide(cancel ? MobileIconSlots.chatComposerVoice : _slot(ChatThreadLookSlot.mic, MobileIconSlots.chatComposerVoice),
            cancel ? LucideIcons.trash2 : LucideIcons.mic,
            size: 22,
            color: recording ? Colors.white : WebPalette.neutral600,
          ),
        ),
      ),
    );
  }

  /// Dải hiện lúc đang ghi âm (chấm đỏ nhấp nháy · mm:ss · gợi ý thả/huỷ · nút bỏ).
  Widget _voiceRecordingBar(VoiceRecorderController v) {
    final cancel = _voiceWillCancel;
    final secs = v.elapsed.inSeconds;
    final time = '${(secs ~/ 60).toString().padLeft(2, '0')}:${(secs % 60).toString().padLeft(2, '0')}';
    return Container(
      key: const Key('chatVoiceRecordingBar'),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      decoration: BoxDecoration(
        color: cancel ? WebPalette.danger50Xfef2f2 : WebPalette.neutral100,
        borderRadius: BorderRadius.circular(24),
        border: cancel ? Border.all(color: WebPalette.danger400Xef4444) : null,
      ),
      child: Row(
        children: [
          Container(width: 10, height: 10, decoration: const BoxDecoration(shape: BoxShape.circle, color: WebPalette.danger400Xef4444)),
          const SizedBox(width: 10),
          Text(time, key: const Key('chatVoiceTimer'), style: const TextStyle(fontWeight: FontWeight.w700, color: WebPalette.neutral900, fontSize: 14)),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              cancel ? 'Thả để huỷ' : 'Thả để gửi · vuốt lên để huỷ',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12.5, color: cancel ? WebPalette.danger600Xb91c1c : WebPalette.neutral500),
            ),
          ),
          InkWell(
            key: const Key('chatVoiceCancel'),
            onTap: () => unawaited(_cancelVoice()),
            borderRadius: BorderRadius.circular(16),
            child: Padding(padding: EdgeInsets.all(4), child: BrandSlotIcon.lucide(MobileIconSlots.chatComposerVoiceCancel, LucideIcons.trash2, size: 18, color: WebPalette.neutral500)),
          ),
        ],
      ),
    );
  }

  Widget _buildComposer() {
    final lockedReason = _backend.composerLockedReason;
    if (lockedReason != null) {
      return Container(
        key: const Key('chatComposerLocked'),
        width: double.infinity,
        padding: EdgeInsets.fromLTRB(16, 14, 16, 14 + MediaQuery.of(context).padding.bottom),
        decoration: BoxDecoration(color: Colors.white, border: Border(top: BorderSide(color: Colors.grey.shade200))),
        child: Text(lockedReason, textAlign: TextAlign.center, style: const TextStyle(fontSize: 13.5, color: WebPalette.neutral500)),
      );
    }
    if (_postLocked) {
      return Container(
        key: const Key('chatPostLocked'),
        width: double.infinity,
        padding: EdgeInsets.fromLTRB(16, 14, 16, 14 + MediaQuery.of(context).padding.bottom),
        decoration: BoxDecoration(color: Colors.white, border: Border(top: BorderSide(color: Colors.grey.shade200))),
        child: const Text(
          'Chỉ trưởng nhóm và phó nhóm được gửi tin',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 13.5, color: WebPalette.neutral500),
        ),
      );
    }
    final hasReply = _replyTo != null;
    final hasEdit = _editingMessage != null;
    // Tin nhắn thoại: nút 🎤 (nhấn giữ) hiện khi nguồn hỗ trợ và không ở chế độ sửa; đang ghi thì ô soạn đổi thành dải ghi âm.
    final voice = _voice;
    final recording = voice != null && voice.isActive;
    final cardHooks = _cardHooks;
    final hashRefs = cardHooks != null && cardHooks.supportsHashRefs;
    final staffPeople = context.watch<ChatProvider>().people;
    final people = _backend.participantDirectory ?? staffPeople;
    // Khung "Đang trả lời": ảnh thu nhỏ đúng ảnh đã chọn (tệp: biểu tượng) + "Ảnh 2/5" / tên tệp / chữ kèm; không bao giờ trống.
    final replyPreview = hasReply ? chatReplyPreviewOfMessage(_replyTo!, attachmentId: _replyAttachmentId) : null;
    final replyAttachment = replyPreview?.attachment;

    // Khung soạn tin tính là "trong ô nhập": bấm Gửi/đính kèm không làm ẩn bàn phím (bố cục chat).
    return TextFieldTapRegion(child: Container(
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: Colors.grey.shade200)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (hasReply)
            ChatComposerBanner(
              color: WebPalette.neutral100,
              accent: WebPalette.info500,
              slot: MobileIconSlots.chatMessageReply,
              icon: LucideIcons.reply,
              title: 'Trả lời ${chatSenderName(_replyTo!.senderId, people)}',
              snippet: chatReplySnippet(replyPreview!),
              snippetColor: WebPalette.neutral500,
              leading: replyAttachment == null
                  ? null
                  : ChatReplyThumb(key: const Key('composerReplyThumb'), attachment: replyAttachment, urlLoader: _backend.attachmentUrl, size: 36),
              onClose: () {
                setState(() {
                  _replyTo = null;
                  _replyAttachmentId = null;
                  _pendingReplyId = null;
                  _pendingReplyAttachmentId = null;
                });
                _scheduleDraftSave();
              },
            ),
          if (hasEdit)
            ChatComposerBanner(
              color: WebPalette.primary50,
              accent: WebPalette.warning600Xd97706,
              slot: MobileIconSlots.chatMessageEdit,
              icon: LucideIcons.pencil,
              title: 'Đang sửa tin',
              snippet: _editingMessage!.body,
              snippetColor: WebPalette.warning800X78350f,
              onClose: _leaveEditMode,
            ),

          if (!hasEdit && _suggestions.isNotEmpty) ChatStickerSuggestionBar(stickers: _suggestions, onPick: (id) => _sendSticker(id, fromSuggestion: true)),

          // Pending attachments preview
          ChatPendingAttachmentsBar(
            attachments: _pendingAttachments,
            isUploading: _isUploadingAttachments,
            onRemove: _removePendingAttachment,
          ),

          // Input Row
          Padding(
            padding: EdgeInsets.only(
              left: 8,
              right: 12,
              top: 10,
              bottom: (_showEmoji ? 0 : MediaQuery.of(context).padding.bottom) + 10,
            ),
            child: _compact
                ? _compactInputRow(hasEdit: hasEdit, recording: recording, voice: voice)
                : Row(
              children: [
                // Ảnh / tệp / danh thiếp gom vào MỘT nút ba chấm (như Zalo): bấm mới hiện các chức năng, ô soạn tin gọn.
                if (!hasEdit && !recording)
                  IconButton(
                    icon: _isUploadingAttachments
                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                        : BrandSlotIcon.lucide(MobileIconSlots.chatComposerMore, LucideIcons.ellipsis, color: WebPalette.neutral600, size: 24),
                    tooltip: 'Thêm',
                    visualDensity: VisualDensity.compact,
                    onPressed: _isUploadingAttachments ? null : _openComposerMenu,
                  ),
                // Gắn đơn hàng / chứng từ ERP (#) ở nguồn có thẻ nghiệp vụ.
                if (!hasEdit && !recording && hashRefs)
                  IconButton(
                    key: const Key('chatHashRefButton'),
                    tooltip: 'Gắn đơn hàng, chứng từ (#)',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => _openHashPicker(),
                    icon: const Text('#', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: WebPalette.neutral600)),
                  ),
                if (recording)
                  Expanded(child: _voiceRecordingBar(voice))
                else
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      decoration: BoxDecoration(
                        color: widget.look?.composerField ?? WebPalette.neutral100,
                        borderRadius: BorderRadius.circular(widget.look?.composerRadius ?? 24),
                        border: widget.look?.composerBorder == null ? null : Border.all(color: widget.look!.composerBorder!),
                      ),
                      child: TextField(
                        controller: _textController,
                        focusNode: _focusNode,
                        minLines: 1,
                        maxLines: 6,
                        textInputAction: TextInputAction.newline,
                        onSubmitted: (_) => _sendMessage(),
                        onTap: () {
                          if (_showEmoji) setState(() => _showEmoji = false);
                        },
                        contentInsertionConfiguration: (_backend.pasteImageTypes.isEmpty || hasEdit)
                            ? null
                            : ContentInsertionConfiguration(
                                allowedMimeTypes: _backend.pasteImageTypes.toList(),
                                onContentInserted: _onContentInserted,
                              ),
                        decoration: InputDecoration(
                          suffixIcon: IconButton(
                            tooltip: _showEmoji ? 'Bàn phím' : 'Biểu tượng cảm xúc',
                            visualDensity: VisualDensity.compact,
                            onPressed: _toggleEmoji,
                            icon: BrandSlotIcon.lucide(MobileIconSlots.chatComposerEmoji,
                              _showEmoji ? LucideIcons.keyboard : LucideIcons.smile,
                              size: 21,
                              color: _showEmoji ? WebPalette.info500 : WebPalette.neutral500,
                            ),
                          ),
                          // Mọi khung chat cùng một gợi ý (docs/chat-thao-tac-chuan.md §5).
                          hintText: chatComposerHint(_groupTitle, editing: hasEdit),
                          hintMaxLines: 1,
                          hintStyle: const TextStyle(fontSize: 13.5, color: WebPalette.neutral400),
                          border: InputBorder.none,
                          contentPadding: const EdgeInsets.symmetric(vertical: 10),
                        ),
                      ),
                    ),
                  ),
                const SizedBox(width: 8),
                // 🎤 nhấn giữ để ghi (giữ nguyên element qua Key để cử chỉ nhấn-giữ không đứt khi ô soạn đổi thành dải ghi âm).
                if (voice != null && !hasEdit) _voiceMicButton(voice),
                if (!recording) ...[
                  if (voice != null && !hasEdit) const SizedBox(width: 8),
                  Container(
                    decoration: BoxDecoration(
                      shape: widget.look?.sendRadius == null ? BoxShape.circle : BoxShape.rectangle,
                      borderRadius: widget.look?.sendRadius == null ? null : BorderRadius.circular(widget.look!.sendRadius!),
                      // Nút gửi như web: nền màu chủ đạo của công ty, icon màu tương phản.
                      color: hasEdit ? WebPalette.warning600Xd97706 : ChatMine.bg(context),
                    ),
                    child: IconButton(
                      icon: BrandSlotIcon.lucide(MobileIconSlots.chatComposerSend, hasEdit ? LucideIcons.check : LucideIcons.send, color: hasEdit ? Colors.white : ChatMine.fg(context), size: 18),
                      onPressed: _sendMessage,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (_showEmoji)
            Padding(
              padding: EdgeInsets.only(bottom: MediaQuery.of(context).padding.bottom),
              child: ChatEmojiPicker(onPick: _insertEmoji, onSticker: _backend.supportsStickers ? _sendSticker : null),
            ),
        ],
      ),
    ));
  }
}

/// Nút "⋯" nhỏ cạnh bong bóng tin: mở menu thao tác của tin (như nhấn giữ).
class _MessageMoreButton extends StatelessWidget {
  const _MessageMoreButton({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Thêm thao tác với tin nhắn',
      child: InkResponse(
        onTap: onTap,
        radius: 18,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 4, vertical: 6),
          child: BrandSlotIcon.lucide(MobileIconSlots.chatMessageMore, LucideIcons.ellipsis, size: 18, color: WebPalette.neutral400),
        ),
      ),
    );
  }
}

/// Gợi ý ô soạn tin của MỌI khung chat: "Nhập tin nhắn tới {tên hội thoại}"; đang sửa: "Sửa tin nhắn…".
String chatComposerHint(String conversationTitle, {bool editing = false}) {
  if (editing) return 'Sửa tin nhắn…';
  final name = conversationTitle.trim();
  return name.isEmpty ? 'Nhập tin nhắn' : 'Nhập tin nhắn tới $name';
}

/// Người có thể nhắc tên (@) trong một cuộc chat: nhóm chỉ gồm THÀNH VIÊN nhóm (không gợi ý người ngoài nhóm), chat 1-1 chỉ người kia,
/// kênh chung công ty thì mọi người. Chưa tải được danh sách thành viên thì dùng danh sách mã thành viên của hội thoại.
List<ChatPerson> chatMentionCandidates(ChatConversation conv, List<ChatMember> members, List<ChatPerson> people) {
  if (conv.kind == 'company') return people;
  final ids = <String>{
    for (final m in members) m.userId.toLowerCase(),
    for (final id in conv.memberIds) id.toLowerCase(),
    if (conv.kind == 'direct' && (conv.peerUserId ?? '').isNotEmpty) conv.peerUserId!.toLowerCase(),
  };
  if (ids.isEmpty) return const [];
  return [for (final p in people) if (ids.contains(p.id.toLowerCase())) p];
}

/// Tên + dòng phụ trên thanh đầu khung chat. Tên LUÔN ưu tiên chỗ: không có dòng phụ thì tên 2 dòng; có dòng phụ thì tên vừa 1 dòng
/// → dòng phụ (công ty / trạng thái) được 2 dòng, tên dài hơn 1 dòng → tên 2 dòng, dòng phụ 1 dòng. Chỉ cắt "…" khi thật quá dài.
class ChatThreadHeaderTitle extends StatelessWidget {
  const ChatThreadHeaderTitle({super.key, required this.title, required this.subtitle, required this.titleStyle, required this.subtitleStyle});

  final String title;
  final String subtitle;
  final TextStyle titleStyle;
  final TextStyle subtitleStyle;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        var titleLines = 2;
        var subtitleLines = 2;
        if (subtitle.isNotEmpty) {
          final painter = TextPainter(
            text: TextSpan(text: title, style: DefaultTextStyle.of(context).style.merge(titleStyle)),
            maxLines: 1,
            textDirection: Directionality.of(context),
            textScaler: MediaQuery.textScalerOf(context),
          )..layout(maxWidth: c.maxWidth.isFinite ? c.maxWidth : double.infinity);
          final long = painter.didExceedMaxLines;
          painter.dispose();
          titleLines = long ? 2 : 1;
          subtitleLines = long ? 1 : 2;
        }
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, key: const Key('chatThreadTitle'), maxLines: titleLines, overflow: TextOverflow.ellipsis, style: titleStyle),
            if (subtitle.isNotEmpty)
              Text(subtitle, key: const Key('chatThreadSubtitle'), maxLines: subtitleLines, overflow: TextOverflow.ellipsis, style: subtitleStyle),
          ],
        );
      },
    );
  }
}

/// Một tin đang gửi / gửi lỗi trong hàng đợi của khung chat (như web `PendingSend`): giữ đủ nội dung để "Gửi lại" cùng [clientId].
class _PendingSend {
  _PendingSend({
    required this.clientId,
    required this.body,
    required this.createdAt,
    this.mentions = const [],
    this.attachments = const [],
    this.replyTo,
    this.replyAttachmentId,
    this.sticker,
  });

  final String clientId;
  final String body;
  final String createdAt;
  final List<String> mentions;
  final List<ChatAttachment> attachments;
  final ChatMessage? replyTo;
  final String? replyAttachmentId;
  final String? sticker;

  /// Gửi lỗi (chờ "Gửi lại" / bỏ).
  bool failed = false;

  /// Tin để vẽ ở cuối dải tin (mã `pending:<clientId>`).
  ChatMessage view(String conversationId, String me) => ChatMessage(
    id: 'pending:$clientId',
    conversationId: conversationId,
    senderId: me,
    body: sticker != null ? '[Nhãn dán]' : body,
    mentions: mentions,
    sticker: sticker,
    replyTo: replyTo == null ? null : chatReplyPreviewOfMessage(replyTo!, attachmentId: replyAttachmentId),
    attachments: attachments,
    createdAt: createdAt,
    updatedAt: createdAt,
    clientId: clientId,
  );
}
