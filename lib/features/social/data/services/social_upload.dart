import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../models/social_models.dart';
import 'social_service.dart';

/// Kiểu tệp theo đuôi (ảnh/video chọn từ máy không phải lúc nào cũng có `mimeType`).
String socialContentTypeOf(String fileName, {String? mimeType}) {
  if (mimeType != null && mimeType.contains('/')) return mimeType;
  final ext = fileName.contains('.') ? fileName.split('.').last.toLowerCase() : '';
  return switch (ext) {
    'jpg' || 'jpeg' => 'image/jpeg',
    'png' => 'image/png',
    'gif' => 'image/gif',
    'webp' => 'image/webp',
    'heic' => 'image/heic',
    'heif' => 'image/heif',
    'mp4' || 'm4v' => 'video/mp4',
    'mov' => 'video/quicktime',
    'webm' => 'video/webm',
    _ => 'application/octet-stream',
  };
}

/// Tải một tệp của bài / bình luận như web `attachment-upload.ts`: xin URL ký sẵn (`attachments/uploads`) → PUT thẳng lên kho (một lệnh,
/// hoặc từng phần 8 MB khi máy chủ cấp `multipart`, mỗi phần thử lại một lần bằng URL mới) → `attachments/:id/complete`. Video chờ chuyển mã
/// tới `ready` (chỉ `ready` mới gắn vào bài được). Lỗi giữa chừng thì bỏ tệp (`discard`) rồi ném lại.
Future<SocialAttachment> uploadSocialFile(
  SocialService service, {
  required String path,
  required String fileName,
  String? mimeType,
  String purpose = 'post',
  void Function(double progress)? onProgress,
  Duration pollEvery = const Duration(seconds: 3),
  Duration pollFor = const Duration(minutes: 5),
}) async {
  final file = File(path);
  final size = await file.length();
  final contentType = socialContentTypeOf(fileName, mimeType: mimeType);
  final ticket = await service.initiateUpload(fileName: fileName, contentType: contentType, sizeBytes: size, purpose: purpose);
  final id = ticket['attachmentId']?.toString() ?? '';
  final multipart = ticket['multipart'];
  final uploadId = multipart is Map ? multipart['uploadId']?.toString() : null;
  try {
    if (multipart is Map) {
      final parts = [for (final p in (multipart['parts'] as List? ?? const []).whereType<Map>()) Map<String, dynamic>.from(p)]
        ..sort((a, b) => ((a['partNumber'] as num?) ?? 0).compareTo((b['partNumber'] as num?) ?? 0));
      final raf = await file.open();
      try {
        var sent = 0;
        for (final part in parts) {
          final n = (part['sizeBytes'] as num).toInt();
          final bytes = await raf.read(n);
          final number = (part['partNumber'] as num).toInt();
          try {
            await service.putSigned(part['url'].toString(), bytes, contentType);
          } catch (_) {
            // URL phần sống ngắn: xin URL mới rồi thử lại một lần.
            final fresh = await service.refreshUploadParts(id, uploadId!, [number]);
            final url = fresh.where((p) => (p['partNumber'] as num?)?.toInt() == number).map((p) => p['url'].toString()).firstOrNull;
            if (url == null) rethrow;
            await service.putSigned(url, bytes, contentType);
          }
          sent += n;
          onProgress?.call(size == 0 ? 1 : sent / size);
        }
      } finally {
        await raf.close();
      }
    } else {
      await service.putSigned(ticket['uploadUrl'].toString(), await file.readAsBytes(), contentType);
      onProgress?.call(1);
    }
    var attachment = await service.completeUpload(id, uploadId: uploadId);
    final deadline = DateTime.now().add(pollFor);
    while (!attachment.isReady && attachment.processingStatus != 'failed' && DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(pollEvery);
      final items = await service.attachmentStatus([id]);
      attachment = items.where((a) => a.id == id).firstOrNull ?? attachment;
    }
    if (attachment.processingStatus == 'failed') {
      throw StateError(attachment.processingError ?? 'Không xử lý được video.');
    }
    if (!attachment.isReady) throw StateError('Video xử lý quá lâu, thử lại sau.');
    return attachment;
  } catch (e) {
    debugPrint('[SocialUpload] $fileName: $e');
    if (id.isNotEmpty) unawaited(service.discardAttachment(id, uploadId: uploadId));
    rethrow;
  }
}
