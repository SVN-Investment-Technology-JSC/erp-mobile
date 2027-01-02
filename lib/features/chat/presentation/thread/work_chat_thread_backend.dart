import 'dart:async';
import 'package:flutter/material.dart';
import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';
import '../../../../core/realtime/realtime_service.dart';
import '../../../workspace/data/datasources/workspace_chat_inbox_api.dart';
import '../../../workspace/data/datasources/workspace_chat_thread_api.dart';
import '../../../workspace/data/datasources/workspace_chat_timeline_api.dart';
import '../../../workspace/data/datasources/workspace_documents_api.dart';
import '../../../workspace/data/datasources/workspace_remote_datasource.dart';
import '../../data/models/chat_models.dart';
import '../../../workspace/data/models/workspace_models.dart';
import '../../data/services/chat_service.dart';
import '../../data/services/work_attachment_api.dart';
import '../../../workspace/data/datasources/workspace_task_detail_api.dart';
import '../../../workspace/data/services/workspace_service.dart';
import '../../../workspace/presentation/widgets/sheets/workspace_standalone_task_detail_sheet.dart';
import '../../../../core/utils/user_resolver.dart';
import '../widgets/sheets/work_chat_reminders_sheet.dart';
import '../../../../core/utils/app_toast.dart';
import '../../../workspace/presentation/widgets/sheets/workspace_sheets.dart';
import '../../../workspace/presentation/widgets/sheets/workspace_sheet_registry.dart';
import '../../../workspace/presentation/widgets/dialogs/workspace_upload_document_dialog.dart';
import '../widgets/sheets/chat_forward_sheet.dart';
import '../widgets/sheets/chat_thread_search_sheet.dart';
import 'chat_attachment_mime.dart';
import 'chat_thread_backend.dart';
import 'work_chat_mapper.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

/// Thông tin kênh chat công việc / Trao đổi chung của dự án mà màn thread hiển thị.
class WorkChatChannel {
  /// `work_item` hoặc `project`.
  final String entityType;

  /// Id công việc, hoặc id dự án khi [entityType] là `project`.
  final String entityId;
  final String projectId;

  /// Mã công việc (rỗng với kênh dự án).
  final String code;
  final String title;
  final String projectLabel;

  const WorkChatChannel({
    required this.entityType,
    required this.entityId,
    required this.projectId,
    this.code = '',
    required this.title,
    this.projectLabel = '',
  });

  bool get isProject => entityType == 'project';
}

/// Mở màn chi tiết dự án [projectId] (và công việc [taskId] nếu có) từ khung chat công việc (thay được khi kiểm thử).
typedef WorkChatProjectOpener = Future<void> Function(BuildContext context, String projectId, String? taskId);

/// Mở sheet dự án từ khung trao đổi; [taskId] là công việc của luồng thì mở luôn chi tiết công việc đó trong sheet.
/// Nếu sheet của chính dự án này đang mở bên dưới (khung trao đổi mở từ sheet dự án → chi tiết công việc → Trao đổi)
/// thì quay về sheet đó (hoặc về chi tiết công việc đang mở), không chồng thêm sheet dự án. Không tải được dự án
/// (không có quyền xem, đã xoá, lỗi mạng) thì báo gọn bằng toast, không văng lỗi.
Future<void> openWorkChatProjectDetail(
  BuildContext context, {
  required String projectId,
  required WorkspaceService workspace,
  String? taskId,
}) async {
  if (projectId.isEmpty) return;
  final navigator = Navigator.maybeOf(context);
  if (navigator != null && WorkspaceSheetRegistry.returnTo(navigator, projectId: projectId, taskId: taskId)) return;
  ProjectItem? project;
  try {
    project = await workspace.getProjectDetail(projectId);
  } catch (_) {
    project = null;
  }
  if (!context.mounted) return;
  if (project == null) {
    AppToast.error(context, 'Không mở được dự án (không có quyền xem hoặc dự án đã bị xoá).');
    return;
  }
  showWorkspaceProjectDetailSheet(context, project: project, service: workspace, initialTaskId: taskId);
}

/// Nguồn dữ liệu chat công việc / dự án (`/api/workspace/v1/chat`), đồng bộ 1:1 với web `WorkThreadView`.
/// Tệp đính kèm là TÀI LIỆU của dự án: tin chỉ giữ id, tên/loại tra từ kho tài liệu.
class WorkChatThreadBackend extends ChatThreadBackend {
  final WorkChatChannel _c;
  final WorkspaceService _workspace;
  final WorkspaceChatThreadApi _api;
  final WorkspaceChatInboxApi _inboxApi;
  final WorkspaceChatTimelineApi _docsApi;
  final WorkspaceDocumentsApi _documentsApi;
  final WorkChatProjectOpener? _projectOpener;

  final Map<String, ChatAttachment> _documents = {};
  List<WorkspaceFolderItem> _folders = [];

  /// Tài liệu của dự án (mục "Tài liệu dự án" của ô soạn: đính kèm tài liệu có sẵn), theo thứ tự máy chủ trả.
  List<ChatAttachment> _projectDocuments = const [];
  List<ChatPerson> _members = [];
  final Set<String> _sessionUploadedIds = {};
  bool _docsLoaded = false;

  WorkChatThreadBackend({
    required WorkChatChannel channel,
    required WorkspaceService workspace,
    WorkspaceChatThreadApi? api,
    WorkspaceChatInboxApi? inboxApi,
    WorkspaceChatTimelineApi? docsApi,
    WorkspaceDocumentsApi? documentsApi,
    WorkChatProjectOpener? projectOpener,
  }) : _c = channel,
       _projectOpener = projectOpener,
       _workspace = workspace,
       _api = api ?? WorkspaceChatThreadApi(),
       _inboxApi = inboxApi ?? WorkspaceChatInboxApi(),
       _docsApi = docsApi ?? WorkspaceChatTimelineApi(),
       _documentsApi = documentsApi ?? WorkspaceDocumentsApi();

  @override
  late final ChatConversation conversation = ChatConversation(
    id: _c.entityId,
    kind: 'work',
    title: _c.title,
    createdAt: '',
  );

  @override
  bool get tombstoneOnRecall => false;

  @override
  bool get supportsMentionAll => true;

  @override
  bool get hasImageButton => false;

  @override
  bool get hasMessageReminder => false;

  @override
  List<ChatPerson>? get mentionPeople => _members;

  Future<void> _ensureSupport() async {
    if (_docsLoaded) return;
    _docsLoaded = true;
    final projectId = _c.projectId;
    if (projectId.isEmpty) return;
    final docsRes = await _docsApi.loadDocuments(projectId);
    final foldersRes = await _docsApi.loadFolders(projectId);
    List<ProjectMemberItem> members = const [];
    try {
      members = await _workspace.getProjectMembers(projectId);
    } catch (_) {}
    final docs = docsRes.data;
    if (docs != null) {
      for (final d in docs) {
        _documents[d.id] = workChatAttachmentOf(d);
      }
      _projectDocuments = [for (final d in docs) _documents[d.id]!];
    }
    _folders = foldersRes.data ?? _folders;
    _members = [
      for (final m in members)
        ChatPerson(
          id: m.userId,
          fullName: (m.fullName ?? '').isNotEmpty ? m.fullName! : UserResolver.resolveName(m.userId),
          email: m.email ?? '',
        ),
    ];
  }

  ChatMessage _map(ProjectChatMessage m) => workChatToMessage(m, channelId: _c.entityId, documents: _documents);

  ChatMessagePageData _page(ProjectChatThread t) => ChatMessagePageData(
    messages: [
      for (final m in t.messages)
        if (!m.isDeleted) _map(m),
    ],
    members: workChatReadersToMembers(t.readers, t.messages),
    pins: workChatPinsToPinned(t.pins, channelId: _c.entityId, documents: _documents),
    hasMore: t.hasMore,
  );

  Future<ChatMessagePageData?> _load({String? before, String? until}) async {
    await _ensureSupport();
    final res = await _api.loadThread(_c.entityType, _c.entityId, before: before, until: until);
    final thread = res.data;
    if (thread == null) return null;
    if (until != null && !thread.focusFound) return null;
    await _resolveUnknownDocuments(thread);
    return _page(thread);
  }

  /// Tài liệu đính kèm không có trong danh sách tài liệu của dự án (dự án khác, đã lưu trữ...): tra từng id như web
  /// `workAttachmentInfo` để có tên và loại tệp (xem trước đúng kiểu); id không tra được vẫn hiện "Tài liệu đính kèm".
  Future<void> _resolveUnknownDocuments(ProjectChatThread thread) async {
    final missing = <String>{
      for (final m in [...thread.messages, for (final p in thread.pins) p.message])
        for (final id in workChatAttachmentIds(m))
          if (!_documents.containsKey(id)) id,
    };
    if (missing.isEmpty) return;
    final api = WorkAttachmentApi();
    final found = await Future.wait(missing.take(20).map(api.info));
    for (final a in found) {
      if (a != null) _documents[a.id] = a;
    }
  }

  @override
  Future<ChatMessagePageData?> loadLatest() => _load();

  @override
  Future<ChatMessagePageData?> loadOlder(String beforeId) => _load(before: beforeId);

  /// Máy chủ trả một lượt "từ tin đó tới mới nhất" (`until`, tối đa 300 tin); xa hơn (`focusFound: false`) thì tải lùi từng trang như web.
  @override
  Future<ChatMessagePageData?> loadAround(String messageId, {String? oldestLoadedId}) async {
    final jump = await _load(until: messageId);
    if (jump != null) return jump;
    return chatPageBackTo(messageId, oldestLoadedId: oldestLoadedId, fetch: (before) => _load(before: before));
  }

  /// Máy chủ trao đổi công việc chưa nhận ảnh được trả lời: [replyToAttachmentId] bị bỏ qua (trả lời cả tin).
  @override
  Future<ChatSendResult> send({
    required String body,
    required List<String> mentions,
    String? replyToId,
    String? replyToAttachmentId,
    required List<String> attachmentIds,
    required String clientId,
  }) async {
    final res = await _api.sendMessage(
      entityType: _c.entityType,
      entityId: _c.entityId,
      body: body,
      mentions: mentions,
      attachmentDocumentIds: attachmentIds,
      replyToId: replyToId,
    );
    final sent = res.data;
    if (sent == null) {
      return ChatSendResult(
        errorMessage: res.error,
        rateLimited: (res.error ?? '').toLowerCase().contains('quá nhanh'),
      );
    }
    _sessionUploadedIds.removeAll(attachmentIds);
    return ChatSendResult(message: _map(sent.message), droppedMentions: sent.droppedMentions);
  }

  @override
  Future<ChatEditResult> edit(String messageId, String body, List<String> mentions) async {
    final res = await _api.editMessage(messageId, body, mentions);
    final m = res.data;
    return (message: m == null ? null : _map(m), error: res.error);
  }

  @override
  Future<bool> remove(String messageId) async => (await _api.removeMessage(messageId)).ok;

  @override
  Future<ChatMessage?> react(String messageId, String? reaction) async {
    final m = (await _api.react(messageId, reaction)).data;
    return m == null ? null : _map(m);
  }

  @override
  Future<ChatPinResult> setPinned(String messageId, {required bool pinned}) async {
    final res = await _api.setPinned(messageId, pinned: pinned);
    final pins = res.data;
    return (
      pins: pins == null ? null : workChatPinsToPinned(pins, channelId: _c.entityId, documents: _documents),
      error: res.error ?? (pinned ? 'Không ghim được tin nhắn.' : 'Không bỏ ghim được tin nhắn.'),
    );
  }

  /// Web: tải tệp mới lên kho tài liệu của dự án (tự xếp thư mục theo công việc) rồi đính kèm id tài liệu.
  @override
  Future<List<ChatAttachment>> pickAndUpload(BuildContext context, {required bool imagesOnly}) async {
    if (_c.projectId.isEmpty) return const [];
    final ids = await showUploadWorkspaceDocumentsDialog(
      context,
      remote: WorkspaceRemoteDataSource(),
      folders: _folders,
      linkedTo: _c.isProject
          ? (entityType: 'project', entityId: _c.projectId)
          : (entityType: 'work_item', entityId: _c.entityId),
      autoPath: (projectId: _c.projectId, workItemId: _c.isProject ? null : _c.entityId),
    );
    if (ids == null || ids.isEmpty) return const [];
    // Nạp lại danh sách tài liệu để có tên/loại của các tệp vừa tải.
    final docs = (await _docsApi.loadDocuments(_c.projectId)).data;
    if (docs != null) {
      for (final d in docs) {
        _documents[d.id] = workChatAttachmentOf(d);
      }
    }
    _sessionUploadedIds.addAll(ids);
    return [
      for (final id in ids)
        _documents[id] ?? ChatAttachment(id: id, fileName: kWorkChatUnknownAttachmentName, contentType: ''),
    ];
  }

  @override
  bool get supportsProjectDocuments => _c.projectId.isNotEmpty;

  /// Web: nút "Tài liệu dự án" của ô soạn trong phân hệ Dự án & Công việc — chọn tài liệu có sẵn, đính kèm theo tham chiếu (không tải lại,
  /// không bị dọn khi bỏ khỏi ô soạn vì không phải tệp mình vừa tải lên).
  @override
  Future<List<ChatAttachment>> pickProjectDocuments(BuildContext context) async {
    await _ensureSupport();
    if (!context.mounted) return const [];
    final docs = _projectDocuments;
    if (docs.isEmpty) {
      AppToast.error(context, 'Dự án chưa có tài liệu nào.');
      return const [];
    }
    final picked = await showAppModalBottomSheet<ChatAttachment>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 14, 16, 8),
                child: Text('Tài liệu dự án', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final d in docs)
                      ListTile(
                        dense: true,
                        leading: const Icon(LucideIcons.fileText, size: 20),
                        title: Text(d.fileName, style: const TextStyle(fontSize: 13.5)),
                        onTap: () => Navigator.pop(ctx, d),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return picked == null ? const [] : [picked];
  }

  @override
  Set<String> get pasteImageTypes => kWorkChatPasteImageTypes;

  @override
  Future<({ChatAttachment? attachment, String? error})> uploadPasted(List<int> bytes, String mimeType) async {
    final res = await WorkAttachmentApi().uploadBytes(
      projectId: _c.projectId,
      workItemId: _c.isProject ? null : _c.entityId,
      bytes: bytes,
      fileName: pastedImageFileName(mimeType),
      contentType: mimeType,
    );
    final a = res.attachment;
    if (a != null) {
      _documents[a.id] = a;
      _sessionUploadedIds.add(a.id);
    }
    return res;
  }

  @override
  Future<void> discardAttachment(ChatAttachment attachment) async {
    // Bỏ tệp vừa tải lên mà chưa gửi (`POST /documents/:id/discard-chat-upload`).
    if (_sessionUploadedIds.remove(attachment.id)) {
      await _inboxApi.discardChatUpload(attachment.id);
    }
  }

  /// Mở luồng (trang mới nhất) là server đã ghi mốc đọc: không cần gọi thêm.
  @override
  void markRead(String lastMessageId) {}

  @override
  VoidCallback subscribe(ChatThreadListener listener) {
    final offChanged = RealtimeService.instance.listen('workspace.chat.changed', (data) {
      final parsed = parseWorkChatSignal(data, entityType: _c.entityType, entityId: _c.entityId);
      // Người vừa gửi/sửa/xoá tin thì chắc chắn không còn đang gõ nữa.
      final actor = parsed.stoppedTypingUserId;
      if (actor != null) listener.onTyping(actor, false);
      for (final signal in parsed.signals) {
        listener.onChanged(signal);
      }
    }, onReconnected: listener.onReconnected);
    final offTyping = RealtimeService.instance.listen('workspace.chat.typing', (data) {
      if (data['entityType']?.toString() != _c.entityType || data['entityId']?.toString() != _c.entityId) return;
      final uid = data['userId']?.toString() ?? '';
      if (uid.isEmpty) return;
      listener.onTyping(uid, data['typing'] == true);
    });
    return () {
      offChanged();
      offTyping();
    };
  }

  @override
  void emitTyping(bool typing) {
    RealtimeService.instance.emit('chat.typing', {
      'entityType': _c.entityType,
      'entityId': _c.entityId,
      'typing': typing,
    });
  }

  @override
  List<ChatMember> applyRead(List<ChatMember> members, List<ChatMessage> messages, ChatThreadSignal signal) {
    final actor = signal.actorUserId;
    final id = signal.messageId;
    if (actor == null || actor.isEmpty || id == null || id.isEmpty) return members;
    return workChatWithReader(members, messages, actor, id);
  }

  @override
  Future<String?> openSearch(BuildContext context) => showChatThreadSearchSheet(
    context,
    search: (q, {before}) async {
      await _ensureSupport();
      final res = await _api.search(_c.entityType, _c.entityId, q, before: before);
      final page = res.data;
      return (
        messages: page == null ? <ChatMessage>[] : [for (final m in page.messages) _map(m)],
        hasMore: page?.hasMore ?? false,
      );
    },
  );

  /// Web: chuyển tiếp sang chat nội bộ chỉ có phần chữ (tệp là tài liệu dự án, không chuyển được).
  @override
  Future<void> forward(BuildContext context, ChatMessage message) {
    final base = _c.code.isNotEmpty ? '${_c.code} · ${_c.title}' : _c.title;
    // Kênh chung của dự án: thêm tên dự án để người nhận biết tin đến từ dự án nào.
    final source = _c.entityType == 'project' && _c.projectLabel.isNotEmpty ? '$base · ${_c.projectLabel}' : base;
    final text = message.body.trim().isNotEmpty ? message.body.trim() : '(Tin có tệp đính kèm trong $source)';
    final chat = ChatService();
    return showChatForwardSheet(
      context,
      message: message,
      currentConversationId: '',
      forward: (ids) async {
        for (final id in ids) {
          final res = await chat.sendMessageWithStatus(
            id,
            text,
            mentions: const [],
            attachmentIds: const [],
            clientId: 'mob-fwd-${DateTime.now().microsecondsSinceEpoch}-${id.hashCode.abs()}',
          );
          if (!res.ok) return (ok: false, error: res.errorMessage ?? 'Không thể chuyển tiếp tin nhắn.');
        }
        return (ok: true, error: null);
      },
    ).then((_) {});
  }

  @override
  Future<void> openReminders(BuildContext context, {ChatMessage? message}) =>
      showWorkspaceChatRemindersSheet(context, entityType: _c.entityType, entityId: _c.entityId);

  /// Xem: URL `mode=preview` (máy chủ ký theo đuôi tệp kể cả tệp lưu octet-stream) như web `workAttachmentUrl(id, 'preview')`.
  @override
  Future<String?> attachmentUrl(ChatAttachment attachment) async {
    final res = await _documentsApi.downloadUrl(attachment.id, preview: true);
    final url = res.data ?? '';
    return res.ok && url.isNotEmpty ? url : null;
  }

  @override
  Future<String?> attachmentDownloadUrl(ChatAttachment attachment) async {
    final res = await _documentsApi.downloadUrl(attachment.id);
    final url = res.data ?? '';
    return res.ok && url.isNotEmpty ? url : null;
  }

  @override
  Future<({String? url, String? error})> attachmentPdfPreview(ChatAttachment attachment) =>
      WorkAttachmentApi().ticket(attachment.id, mode: 'pdf');

  /// Bấm tiêu đề: nhảy sang chi tiết dự án của cuộc trao đổi (kênh chung của dự án và công việc đều có `projectId`),
  /// luồng của công việc thì mở luôn công việc đó; công việc lẻ không thuộc dự án nào thì tiêu đề không bấm được.
  @override
  Future<void> Function(BuildContext context)? get onHeaderTap => _c.projectId.isEmpty ? null : openProject;

  /// Mở chi tiết dự án (và công việc) của luồng đang xem.
  Future<void> openProject(BuildContext context) {
    final opener = _projectOpener;
    final taskId = _c.isProject ? null : _c.entityId;
    return opener != null
        ? opener(context, _c.projectId, taskId)
        : openWorkChatProjectDetail(context, projectId: _c.projectId, workspace: _workspace, taskId: taskId);
  }

  /// Web: "Chi tiết" của một công việc (kênh chung của dự án không có) — nằm trong menu "⋯" của thanh đầu.
  @override
  List<ChatThreadMenuAction> threadMenuActions(BuildContext context) => [
    if (!_c.isProject)
      ChatThreadMenuAction(
        id: 'workDetail',
        label: 'Chi tiết công việc',
        slot: MobileIconSlots.chatWorkOpenDetail,
        icon: LucideIcons.clipboardList,
        run: (ctx) async {
          await openWorkItemDetail(ctx);
          return null;
        },
      ),
  ];

  /// Mở hộp chi tiết công việc của luồng đang xem.
  Future<void> openWorkItemDetail(BuildContext context) async {
    final res = await WorkspaceTaskDetailApi().getWorkItem(_c.entityId);
    if (!context.mounted) return;
    final data = res.data;
    if (!res.ok || data == null || data.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res.error ?? 'Không mở được chi tiết công việc.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    var task = StandaloneTaskItem.fromJson(data);
    if ((task.projectId ?? '').isEmpty && _c.projectId.isNotEmpty) task = task.copyWith(projectId: _c.projectId);
    showWorkspaceStandaloneTaskDetailSheet(context, task: task, service: _workspace, onRefresh: () {});
  }
}

/// Việc cần làm khi nhận tín hiệu `workspace.chat.changed` của một luồng (web `WorkThreadView`).
typedef WorkChatSignalPlan = ({List<ChatThreadSignal> signals, String? stoppedTypingUserId});

/// Dịch tín hiệu realtime của chat công việc: bỏ qua luồng khác và `prefs` (tải lại luồng bị tính là đã đọc);
/// `read` cập nhật "Đã xem" tại chỗ; `deleted` bỏ tin ngay rồi vẫn tải lại; còn lại tải lại trang mới nhất.
WorkChatSignalPlan parseWorkChatSignal(
  Map<String, dynamic> data, {
  required String entityType,
  required String entityId,
}) {
  const none = (signals: <ChatThreadSignal>[], stoppedTypingUserId: null);
  if (data['entityType']?.toString() != entityType || data['entityId']?.toString() != entityId) return none;
  final change = data['change']?.toString() ?? '';
  if (change == 'prefs') return none;
  final actorRaw = data['actorUserId']?.toString();
  final actor = (actorRaw ?? '').isEmpty ? null : actorRaw;
  final messageId = data['messageId']?.toString();
  if (change == 'read') {
    return (
      signals: [ChatThreadSignal(ChatThreadChange.read, messageId: messageId, actorUserId: actor)],
      stoppedTypingUserId: actor,
    );
  }
  return (
    signals: [
      if (change == 'deleted' && (messageId ?? '').isNotEmpty)
        ChatThreadSignal(ChatThreadChange.deleted, messageId: messageId, actorUserId: actor),
      ChatThreadSignal(ChatThreadChange.reload, messageId: messageId, actorUserId: actor),
    ],
    stoppedTypingUserId: actor,
  );
}
