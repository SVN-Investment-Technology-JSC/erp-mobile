import 'dart:io';

import '../../features/chat/data/models/chat_models.dart';
import '../../features/chat/data/services/chat_service.dart';
import '../../features/chat/data/services/chat_upload_source.dart';
import 'incoming_share_models.dart';

/// Người/nhóm nhận trong màn chia sẻ: một cuộc trò chuyện có sẵn, hoặc một người chưa từng nhắn (mở cuộc 1-1 khi gửi).
class ShareChatTarget {
  final String? conversationId;
  final String? userId;
  final String label;

  const ShareChatTarget.conversation(String this.conversationId, {required this.label}) : userId = null;
  const ShareChatTarget.person(String this.userId, {required this.label}) : conversationId = null;

  String get key => conversationId != null ? 'c:$conversationId' : 'u:$userId';
}

/// Các lời gọi máy chủ mà [sendShareToChats] cần (thay được trong test).
abstract class ShareChatApi {
  Future<String?> openDirect(String userId);
  Future<({String? attachmentId, String? error})> upload(String conversationId, IncomingSharedFile file, void Function(int sent, int total) onProgress);
  Future<({String? messageId, String? error})> send(String conversationId, String caption, List<String> attachmentIds);
  Future<({bool ok, String? error})> forward(String messageId, List<String> conversationIds);
}

class ShareChatOutcome {
  final int sent;
  final int failed;
  final List<String> errors;
  const ShareChatOutcome({required this.sent, required this.failed, required this.errors});
}

/// Số cuộc tối đa mỗi lần chuyển tiếp (web `CHAT_MAX_FORWARD_TARGETS`).
const int kShareForwardBatch = 5;

/// Gửi gói chia sẻ tới nhiều người/nhóm, TIẾT KIỆM ĐƯỜNG TRUYỀN để không ảnh hưởng cuộc gọi:
/// 1. Tải tệp lên MỘT lần (cuộc đầu tiên), lần lượt từng tệp, đọc theo luồng (tải chậm lại khi đang có cuộc gọi — trong [ShareChatApi.upload]).
/// 2. Các cuộc còn lại nhận bằng "chuyển tiếp" tin vừa gửi: máy chủ tự sao tệp trong kho, máy không tải lại lần nào nữa.
/// 3. Cuộc nào chuyển tiếp lỗi thì mới tải lại riêng cho cuộc đó.
/// Tệp lỗi riêng lẻ không chặn các tệp khác; không tệp nào lên được thì không gửi tin chỉ có chữ (người dùng tưởng đã gửi tệp).
Future<ShareChatOutcome> sendShareToChats({
  required List<ShareChatTarget> targets,
  required List<IncomingSharedFile> files,
  required String caption,
  required ShareChatApi api,
  void Function(int sentBytes, int totalBytes)? onProgress,
}) async {
  final errors = <String>[];
  var failed = 0;
  final conversationIds = <String>[];
  for (final target in targets) {
    final id = target.conversationId ?? await api.openDirect(target.userId!);
    if (id == null || id.isEmpty) {
      failed++;
      errors.add('${target.label}: không mở được cuộc trò chuyện.');
    } else if (!conversationIds.contains(id)) {
      conversationIds.add(id);
    }
  }
  if (conversationIds.isEmpty) return ShareChatOutcome(sent: 0, failed: failed, errors: errors);

  final text = caption.trim();
  if (files.isEmpty) {
    var sent = 0;
    if (text.isEmpty) return ShareChatOutcome(sent: 0, failed: failed, errors: errors);
    for (final id in conversationIds) {
      final r = await api.send(id, text, const []);
      if (r.messageId != null) {
        sent++;
      } else {
        failed++;
        if (r.error != null) errors.add(r.error!);
      }
    }
    return ShareChatOutcome(sent: sent, failed: failed, errors: errors);
  }

  final totalBytes = files.fold<int>(0, (sum, f) => sum + f.sizeBytes);
  var doneBytes = 0;
  Future<({String? messageId, List<String> fileErrors})> uploadAndSend(String conversationId, {bool report = true}) async {
    final ids = <String>[];
    final fileErrors = <String>[];
    for (final file in files) {
      final base = doneBytes;
      final r = await api.upload(conversationId, file, (sent, _) {
        if (report) onProgress?.call(base + sent, totalBytes);
      });
      if (report) {
        doneBytes = base + file.sizeBytes;
        onProgress?.call(doneBytes, totalBytes);
      }
      if (r.attachmentId != null) {
        ids.add(r.attachmentId!);
      } else {
        fileErrors.add(r.error ?? '${file.name}: không tải lên được.');
      }
    }
    if (ids.isEmpty) return (messageId: null, fileErrors: fileErrors);
    final sent = await api.send(conversationId, text, ids);
    return (messageId: sent.messageId, fileErrors: [...fileErrors, if (sent.messageId == null) sent.error ?? 'Không gửi được tin.']);
  }

  // Cuộc đầu tiên: tải tệp và gửi.
  final first = conversationIds.first;
  final head = await uploadAndSend(first);
  errors.addAll(head.fileErrors);
  final messageId = head.messageId;
  if (messageId == null) {
    return ShareChatOutcome(sent: 0, failed: failed + conversationIds.length, errors: errors);
  }
  var sent = 1;

  // Các cuộc còn lại: chuyển tiếp theo lô; lô lỗi thì tải lại riêng từng cuộc trong lô đó.
  final rest = conversationIds.skip(1).toList();
  for (var i = 0; i < rest.length; i += kShareForwardBatch) {
    final batch = rest.sublist(i, i + kShareForwardBatch > rest.length ? rest.length : i + kShareForwardBatch);
    final r = await api.forward(messageId, batch);
    if (r.ok) {
      sent += batch.length;
      continue;
    }
    for (final id in batch) {
      final again = await uploadAndSend(id, report: false);
      if (again.messageId != null) {
        sent++;
      } else {
        failed++;
        errors.addAll(again.fileErrors);
      }
    }
  }
  return ShareChatOutcome(sent: sent, failed: failed, errors: errors);
}

/// [ShareChatApi] thật, qua [ChatService].
class ChatServiceShareApi implements ShareChatApi {
  final ChatService service;
  ChatServiceShareApi([ChatService? service]) : service = service ?? ChatService();

  @override
  Future<String?> openDirect(String userId) async => (await service.createDirectChat(userId))?.id;

  @override
  Future<({String? attachmentId, String? error})> upload(
    String conversationId,
    IncomingSharedFile file,
    void Function(int sent, int total) onProgress,
  ) async {
    final local = File(file.path);
    if (!await local.exists()) return (attachmentId: null, error: '${file.name}: không còn tệp trên máy.');
    final result = await service.uploadAttachmentFrom(
      conversationId: conversationId,
      source: ChatUploadSource.file(local, fileName: file.name, contentType: file.uploadContentType),
      onProgress: onProgress,
    );
    return (attachmentId: result.attachment?.id, error: result.error);
  }

  @override
  Future<({String? messageId, String? error})> send(String conversationId, String caption, List<String> attachmentIds) async {
    final ChatSendResult result = await service.sendMessageWithStatus(
      conversationId,
      caption,
      attachmentIds: attachmentIds,
      clientId: 'mob-share-${DateTime.now().microsecondsSinceEpoch}-${conversationId.hashCode.abs()}',
    );
    return (messageId: result.message?.id, error: result.message == null ? (result.errorMessage ?? 'Không gửi được tin.') : null);
  }

  @override
  Future<({bool ok, String? error})> forward(String messageId, List<String> conversationIds) =>
      service.forwardMessage(messageId, conversationIds);
}
