import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../../chat/data/models/chat_models.dart';
import '../../../chat/presentation/thread/chat_attachment_mime.dart';
import '../../../chat/presentation/thread/chat_thread_backend.dart';
import '../../../chat/presentation/thread/core_chat_thread_backend.dart' show ChatUploadFailure;
import '../../data/connect_chat_mapper.dart';
import '../../domain/connect_models.dart';
import '../../domain/connect_repositories.dart';

/// Chọn tệp để đính kèm (thay được khi test). Trả (tên, nội dung).
typedef ConnectFilePicker = Future<List<({String name, List<int> bytes})>> Function({required bool imagesOnly});

Future<List<({String name, List<int> bytes})>> _defaultPicker({required bool imagesOnly}) async {
  final files = await FilePicker.pickFiles(type: imagesOnly ? FileType.image : FileType.any);
  final out = <({String name, List<int> bytes})>[];
  for (final f in files) {
    out.add((name: f.name, bytes: await f.readAsBytes()));
  }
  return out;
}

/// Nguồn thứ ba của `ChatThreadBackend` (cạnh chat nội bộ và chat công việc): hội thoại kênh khách SVN Connect.
/// Dùng chung cho hai phía: KHÁCH (`selfId` = mã tài khoản khách) và NHÂN VIÊN trong tab "Khách hàng" (`selfId` = mã nhân viên).
/// Không gọi API ERP nào: mọi thứ qua [ConnectChatRepository]. Không có ghi chú nội bộ (không nằm trong DTO tin nhắn).
class ConnectChatThreadBackend extends ChatThreadBackend {
  ConnectChatThreadBackend({
    required this.repository,
    required this.conversationId,
    required String title,
    required this.selfId,
    List<ConnectParticipant> participants = const [],
    this.maxUploadBytes = 25 * 1024 * 1024,
    ConnectFilePicker? picker,
    this.canLeaveGroup = false,
  }) : _picker = picker ?? _defaultPicker,
       _participants = List.of(participants),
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
  final bool canLeaveGroup;
  final ConnectFilePicker _picker;
  List<ConnectParticipant> _participants;
  ChatMessagePageData? _cache;

  @override
  final ChatConversation conversation;

  @override
  bool get tombstoneOnRecall => false;
  @override
  bool get supportsMentionAll => false;
  @override
  bool get hasMessageReminder => false;
  @override
  bool get usesStaffDirectory => false;
  @override
  String? get selfParticipantId => selfId;
  @override
  List<ChatPerson>? get participantDirectory => [for (final p in _participants) connectParticipantToPerson(p)];
  @override
  List<ChatPerson>? get mentionPeople => const [];
  @override
  bool get supportsReactions => false;
  @override
  bool get supportsReply => false;
  @override
  bool get supportsPins => false;
  @override
  bool get supportsForward => false;
  @override
  bool get supportsEditAndRemove => false;
  @override
  bool get supportsSearch => false;
  @override
  bool get supportsReminders => false;

  @override
  ChatMessagePageData? cachedPage() => _cache;

  ChatMessagePageData _map(ConnectMessagePage page) {
    if (page.participants.isNotEmpty) _participants = List.of(page.participants);
    final data = connectPageToChat(page, conversation);
    return data;
  }

  @override
  Future<ChatMessagePageData?> loadLatest() async {
    try {
      final page = await repository.loadMessages(conversationId);
      return _cache = _map(page);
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

  @override
  Future<ChatSendResult> send({
    required String body,
    required List<String> mentions,
    String? replyToId,
    required List<String> attachmentIds,
    required String clientId,
  }) async {
    try {
      final m = await repository.sendMessage(
        conversationId: conversationId,
        body: body,
        attachmentIds: attachmentIds,
        clientId: clientId,
      );
      return ChatSendResult(message: connectMessageToChat(m));
    } catch (_) {
      return const ChatSendResult(errorMessage: 'Không gửi được tin nhắn. Vui lòng thử lại.');
    }
  }

  @override
  Future<ChatEditResult> edit(String messageId, String body, List<String> mentions) async =>
      (message: null, error: 'Kênh này không hỗ trợ sửa tin.');

  @override
  Future<bool> remove(String messageId) async => false;

  @override
  Future<ChatMessage?> react(String messageId, String? reaction) async => null;

  @override
  Future<ChatPinResult> setPinned(String messageId, {required bool pinned}) async =>
      (pins: null, error: 'Kênh này không hỗ trợ ghim tin.');

  @override
  Future<List<ChatAttachment>> pickAndUpload(BuildContext context, {required bool imagesOnly}) async {
    final files = await _picker(imagesOnly: imagesOnly);
    if (files.isEmpty) return const [];
    final uploaded = <ChatAttachment>[];
    var failed = 0;
    for (final f in files) {
      if (f.bytes.isEmpty || f.bytes.length > maxUploadBytes) {
        failed++;
        continue;
      }
      try {
        final a = await repository.uploadAttachment(
          conversationId: conversationId,
          bytes: f.bytes,
          fileName: f.name,
          contentType: guessChatMimeType(f.name),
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
  void markRead(String lastMessageId) {
    unawaited(repository.markRead(conversationId, lastMessageId).catchError((_) {}));
  }

  @override
  VoidCallback subscribe(ChatThreadListener listener) {
    final sub = repository.events().where((e) => e.conversationId == conversationId).listen((e) {
      switch (e.kind) {
        case ConnectEventKind.message:
        case ConnectEventKind.conversation:
          listener.onChanged(ChatThreadSignal(ChatThreadChange.reload, messageId: e.messageId, actorUserId: e.participantId));
        case ConnectEventKind.read:
          listener.onChanged(ChatThreadSignal(ChatThreadChange.read, actorUserId: e.participantId));
        case ConnectEventKind.typing:
          final who = e.participantId;
          if (who != null && who != selfId) listener.onTyping(who, e.typing);
      }
    });
    return () => unawaited(sub.cancel());
  }

  @override
  void emitTyping(bool typing) {
    unawaited(repository.sendTyping(conversationId, typing).catchError((_) {}));
  }

  @override
  List<ChatMember> applyRead(List<ChatMember> members, List<ChatMessage> messages, ChatThreadSignal signal) {
    final who = signal.actorUserId;
    if (who == null) return members;
    final now = DateTime.now().toUtc().toIso8601String();
    return [
      for (final m in members)
        if (m.userId == who) ChatMember(userId: m.userId, role: m.role, lastReadAt: now, lastDeliveredAt: m.lastDeliveredAt) else m,
    ];
  }

  @override
  Future<String?> openSearch(BuildContext context) async => null;

  @override
  Future<void> forward(BuildContext context, ChatMessage message) async {}

  @override
  Future<void> openReminders(BuildContext context, {ChatMessage? message}) async {}

  @override
  Future<String?> attachmentUrl(ChatAttachment attachment) => repository.attachmentUrl(attachment.id);

  /// Khách rời nhóm (MVP: khách không tự tạo nhóm, không tự thêm người).
  @override
  List<Widget> headerActions(BuildContext context) => !canLeaveGroup
      ? const []
      : [
          IconButton(
            key: const Key('leaveGroupButton'),
            tooltip: 'connect.chat.leave'.tr(),
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            icon: const Icon(Icons.logout_rounded, size: 21, color: Color(0xFF475569)),
            onPressed: () => _confirmLeave(context),
          ),
        ];

  Future<void> _confirmLeave(BuildContext context) async {
    final navigator = Navigator.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('connect.chat.leave_title'.tr()),
        content: Text('connect.chat.leave_body'.tr()),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('connect.common.cancel'.tr())),
          TextButton(key: const Key('confirmLeave'), onPressed: () => Navigator.pop(ctx, true), child: Text('connect.chat.leave'.tr())),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await repository.leaveGroup(conversationId);
      navigator.pop();
    } catch (_) {}
  }

  /// Bấm tên/avatar người gửi: kênh khách không mở chat riêng với người khác.
  @override
  Future<ChatConversation?> openDirect(String userId) async => null;
}
