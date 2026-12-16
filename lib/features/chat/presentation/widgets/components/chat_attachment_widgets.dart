import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:gal/gal.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../data/models/chat_models.dart';
import '../../../../auth/presentation/providers/auth_provider.dart';
import '../../../data/services/chat_service.dart';
import '../../../../../shared/widgets/in_app_file_viewer_screen.dart';
import '../../../../../core/theme/colors.dart';
import '../../../../../shared/widgets/user_avatar.dart';

/// Lấy đường dẫn tải/xem của một tệp đính kèm (chat nội bộ: `/attachments/:id/url`; chat công việc: tài liệu dự án).
typedef ChatAttachmentUrlLoader = Future<String?> Function(ChatAttachment attachment);

/// Xin bản PDF xem trước của tệp Office đời cũ (chat nội bộ: `/attachments/:id/preview`; công việc: `documents/:id/download?mode=pdf`).
typedef ChatAttachmentPdfLoader = Future<({String? url, String? error})> Function(ChatAttachment attachment);

Future<String?> _defaultAttachmentUrl(ChatAttachment attachment) => ChatService().getAttachmentUrl(attachment.id);
Future<String?> _defaultDownloadAttachmentUrl(ChatAttachment attachment) =>
    ChatService().getAttachmentUrl(attachment.id, download: true);
Future<({String? url, String? error})> _defaultPdfPreview(ChatAttachment attachment) =>
    ChatService().getAttachmentPdfPreview(attachment.id);

/// Loại tệp để chọn biểu tượng / cách mở (quyết theo đuôi khi tệp lưu `octet-stream`).
InAppFileKind chatAttachmentKind(ChatAttachment attachment) =>
    InAppFileViewerScreen.detectKind(fileName: attachment.fileName, contentType: attachment.contentType);

/// Bấm một tệp trong chat là XEM ngay trong app (ảnh, PDF, video, âm thanh, docx, xlsx, csv, chữ; Office đời cũ qua PDF
/// của máy chủ), không tự tải về; chỉ tệp nén mới tải thẳng như web. Màn xem luôn có nút Tải về / Chia sẻ.
Future<void> previewChatAttachment(
  BuildContext context,
  ChatAttachment attachment, {
  String? prefetchedUrl,
  ChatAttachmentUrlLoader? urlLoader,
  ChatAttachmentUrlLoader? downloadUrlLoader,
  ChatAttachmentPdfLoader? pdfLoader,
  VoidCallback? onReply,
  VoidCallback? onForward,
}) async {
  final kind = chatAttachmentKind(attachment);
  if (kind == InAppFileKind.archive) {
    await downloadAndShareChatAttachment(context, attachment, urlLoader: urlLoader, downloadUrlLoader: downloadUrlLoader);
    return;
  }
  final url = (prefetchedUrl != null && prefetchedUrl.isNotEmpty)
      ? prefetchedUrl
      : await (urlLoader ?? _defaultAttachmentUrl)(attachment);
  if (!context.mounted) return;
  if (url == null || url.isEmpty) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Không lấy được đường dẫn tệp'), behavior: SnackBarBehavior.floating));
    return;
  }
  final loadPdf = pdfLoader ?? (urlLoader == null ? _defaultPdfPreview : null);
  await InAppFileViewerScreen.open(
    context,
    fileName: attachment.fileName,
    url: url,
    contentType: attachment.contentType,
    officePdfLoader: loadPdf == null ? null : () => loadPdf(attachment),
    actions: [
      if (onReply != null) InAppFileAction(label: 'Trả lời', icon: Icons.reply_rounded, onSelected: onReply),
      if (onForward != null) InAppFileAction(label: 'Chuyển tiếp', icon: Icons.forward_rounded, onSelected: onForward),
    ],
  );
}

/// Tải tệp/ảnh đính kèm bằng URL tải về (`?download=1` cho chat nội bộ) và mở bảng chia sẻ/lưu gốc của iOS/Android.
Future<void> downloadAndShareChatAttachment(
  BuildContext context,
  ChatAttachment attachment, {
  String? prefetchedUrl,
  ChatAttachmentUrlLoader? urlLoader,
  ChatAttachmentUrlLoader? downloadUrlLoader,
}) async {
  // Mục 1.2: nút "Tải về" của chat nội bộ luôn xin URL mới có `?download=1` (Content-Disposition: attachment).
  final url = downloadUrlLoader != null
      ? await downloadUrlLoader(attachment)
      : (urlLoader != null)
      ? ((prefetchedUrl != null && prefetchedUrl.isNotEmpty) ? prefetchedUrl : await urlLoader(attachment))
      : await _defaultDownloadAttachmentUrl(attachment);
  if (!context.mounted) return;
  if (url == null || url.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Không lấy được đường dẫn tệp'), behavior: SnackBarBehavior.floating),
    );
    return;
  }
  await InAppFileViewerScreen.downloadAndShare(
    context,
    fileName: attachment.fileName,
    url: url,
  );
}

/// Lưu VỀ MÁY các tệp của một tin (menu giữ-lâu tin: "Tải xuống" / "Tải xuống tất cả"), lần lượt từng tệp, đúng đường của nút Tải xuống ở màn xem
/// tệp ([InAppFileViewerScreen.saveToDevice]): ảnh, video vào thư viện; tệp khác qua hộp "Lưu vào...". Tệp lỗi không chặn tệp sau. Trả số tệp đã lưu.
Future<int> downloadChatAttachmentsToDevice(
  BuildContext context,
  List<ChatAttachment> attachments, {
  ChatAttachmentUrlLoader? urlLoader,
  ChatAttachmentUrlLoader? downloadUrlLoader,
  Future<bool> Function(BuildContext context, {required String fileName, required String url, required InAppFileKind kind})? save,
}) async {
  if (attachments.isEmpty) return 0;
  final messenger = ScaffoldMessenger.of(context);
  void say(String text, {bool error = false}) {
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(content: Text(text), behavior: SnackBarBehavior.floating, backgroundColor: error ? const Color(0xFFB91C1C) : null),
    );
  }

  say(attachments.length == 1 ? 'Đang tải xuống…' : 'Đang tải xuống ${attachments.length} tệp…');
  var saved = 0;
  for (final attachment in attachments) {
    if (!context.mounted) break;
    String? url;
    try {
      url = downloadUrlLoader != null
          ? await downloadUrlLoader(attachment)
          : (urlLoader != null)
          ? await urlLoader(attachment)
          : await _defaultDownloadAttachmentUrl(attachment);
    } catch (error) {
      debugPrint('[chat] xin đường dẫn tải lỗi: $error');
    }
    if (!context.mounted) break;
    if (url == null || url.isEmpty) {
      say('Không tải được "${attachment.fileName}". Hãy kiểm tra mạng rồi thử lại.', error: true);
      continue;
    }
    final kind = chatAttachmentKind(attachment);
    if (!context.mounted) break;
    final bool ok;
    if (save != null) {
      ok = await save(context, fileName: attachment.fileName, url: url, kind: kind);
    } else {
      ok = await InAppFileViewerScreen.saveToDevice(context, fileName: attachment.fileName, url: url, kind: kind);
    }
    if (ok) saved += 1;
  }
  if (attachments.length > 1 && context.mounted) {
    say(saved == attachments.length ? 'Đã lưu ${attachments.length} tệp' : 'Đã lưu $saved/${attachments.length} tệp', error: saved == 0);
  }
  return saved;
}

/// Tên tệp ảnh có đuôi ảnh hợp lệ (Android 10+ đòi đuôi ảnh đã biết khi lưu vào thư viện); thiếu đuôi thì thêm theo tên gốc hoặc `.jpg`.
String chatImageSaveName(String fileName) {
  final clean = fileName.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_').trim();
  final base = clean.isEmpty ? 'anh_${DateTime.now().millisecondsSinceEpoch}' : clean;
  return RegExp(r'\.(jpe?g|png|gif|webp|heic|heif|bmp)$', caseSensitive: false).hasMatch(base) ? base : '$base.jpg';
}

/// Lý do (tiếng Việt) khi lưu ảnh vào thư viện thất bại.
String chatImageSaveError(GalException error) {
  switch (error.type) {
    case GalExceptionType.permissionDenied:
      return 'Chưa có quyền lưu ảnh. Hãy cấp quyền Ảnh cho ứng dụng trong Cài đặt của điện thoại.';
    case GalExceptionType.notEnoughSpace:
      return 'Điện thoại không đủ dung lượng để lưu ảnh.';
    case GalExceptionType.notSupportedFormat:
      return 'Định dạng ảnh này điện thoại không lưu được. Dùng Chia sẻ để lưu bằng ứng dụng khác.';
    default:
      return 'Không lưu được ảnh vào thư viện.';
  }
}

/// Lưu ảnh đính kèm THẲNG vào thư viện ảnh của điện thoại (album "SVN ERP"), không qua bảng chia sẻ. Trả `true` khi đã lưu.
Future<bool> saveChatImageToGallery(
  BuildContext context,
  ChatAttachment attachment, {
  String? prefetchedUrl,
  ChatAttachmentUrlLoader? urlLoader,
  ChatAttachmentUrlLoader? downloadUrlLoader,
  Future<void> Function(String path, {String? album})? putImage,
  Future<Uint8List?> Function(String url)? fetchBytes,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  void say(String text, {bool error = false}) => messenger.showSnackBar(
    SnackBar(content: Text(text), behavior: SnackBarBehavior.floating, backgroundColor: error ? const Color(0xFFB91C1C) : null),
  );
  try {
    final url = downloadUrlLoader != null
        ? await downloadUrlLoader(attachment)
        : (urlLoader != null)
        ? ((prefetchedUrl != null && prefetchedUrl.isNotEmpty) ? prefetchedUrl : await urlLoader(attachment))
        : await _defaultDownloadAttachmentUrl(attachment);
    if (url == null || url.isEmpty) {
      say('Không lấy được đường dẫn ảnh', error: true);
      return false;
    }
    final bytes = await (fetchBytes ?? InAppFileViewerScreen.fetchFileBytes)(url);
    if (bytes == null || bytes.isEmpty) {
      say('Không tải được ảnh', error: true);
      return false;
    }
    Directory dir;
    try {
      dir = await getTemporaryDirectory();
    } catch (_) {
      dir = Directory.systemTemp;
    }
    final file = File('${dir.path}/${chatImageSaveName(attachment.fileName)}');
    await file.writeAsBytes(bytes, flush: true);
    try {
      await (putImage ?? Gal.putImage)(file.path, album: 'SVN ERP');
    } finally {
      try {
        await file.delete();
      } catch (_) {}
    }
    say('Đã lưu ảnh vào thư viện');
    return true;
  } on GalException catch (error) {
    debugPrint('[chat] lưu ảnh vào thư viện lỗi: ${error.type}');
    say(chatImageSaveError(error), error: true);
    return false;
  } catch (error) {
    debugPrint('[chat] lưu ảnh vào thư viện lỗi: $error');
    say('Không lưu được ảnh vào thư viện', error: true);
    return false;
  }
}

/// Biểu tượng theo loại tệp (video, âm thanh, PDF, bảng tính, văn bản, tệp nén...).
IconData chatAttachmentIcon(ChatAttachment attachment) {
  switch (chatAttachmentKind(attachment)) {
    case InAppFileKind.image:
      return Icons.image_outlined;
    case InAppFileKind.video:
      return Icons.movie_outlined;
    case InAppFileKind.audio:
      return Icons.audiotrack_outlined;
    case InAppFileKind.pdf:
      return Icons.picture_as_pdf_outlined;
    case InAppFileKind.excel:
      return Icons.table_chart_outlined;
    case InAppFileKind.docx:
    case InAppFileKind.text:
      return Icons.description_outlined;
    case InAppFileKind.officeLegacy:
      return Icons.article_outlined;
    case InAppFileKind.zip:
    case InAppFileKind.archive:
      return Icons.folder_zip_outlined;
    case InAppFileKind.other:
      return Icons.insert_drive_file_outlined;
  }
}

/// Format kích thước tệp dễ đọc (B, KB, MB).
String formatChatFileSize(int bytes) {
  if (bytes <= 0) return '';
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

/// Avatar thống nhất cho cuộc trò chuyện (1-1, Nhóm có/chưa có ảnh, Kênh công ty).
class ChatConversationAvatar extends StatefulWidget {
  final ChatConversation conversation;
  final String displayName;
  final double size;
  final bool isOnline;

  const ChatConversationAvatar({
    super.key,
    required this.conversation,
    required this.displayName,
    this.size = 42,
    this.isOnline = false,
  });

  @override
  State<ChatConversationAvatar> createState() => _ChatConversationAvatarState();
}

class _ChatConversationAvatarState extends State<ChatConversationAvatar> {
  String? _cookie;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _loadCookieIfNeeded();
  }

  @override
  void didUpdateWidget(covariant ChatConversationAvatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.conversation.id != widget.conversation.id ||
        oldWidget.conversation.avatarVersion != widget.conversation.avatarVersion) {
      _failed = false;
      _loadCookieIfNeeded();
    }
  }

  Future<void> _loadCookieIfNeeded() async {
    if (widget.conversation.kind != 'group' || widget.conversation.avatarVersion == null) return;
    final c = await AuthProvider.getStoredCookies();
    if (mounted) setState(() => _cookie = c);
  }

  @override
  Widget build(BuildContext context) {
    final conv = widget.conversation;
    if (conv.kind == 'direct') {
      return Stack(
        clipBehavior: Clip.none,
        children: [
          UserAvatar(
            userId: conv.peerUserId,
            name: widget.displayName,
            size: widget.size,
            fontSize: widget.size * 0.34,
          ),
          if (widget.isOnline)
            Positioned(
              right: -1,
              bottom: -1,
              child: Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  color: const Color(0xFF10B981),
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2),
                ),
              ),
            ),
        ],
      );
    }

    if (conv.kind == 'company') {
      return Container(
        width: widget.size,
        height: widget.size,
        decoration: BoxDecoration(
          color: const Color(0xFFF59E0B),
          borderRadius: BorderRadius.circular(widget.size * 0.28),
        ),
        alignment: Alignment.center,
        child: Icon(Icons.apartment_rounded, color: Colors.white, size: widget.size * 0.52),
      );
    }

    // Kênh khách (SVN Connect): chữ viết tắt trên nền tĩnh, không tải ảnh đại diện nào từ ERP.
    if (conv.kind == 'connect') {
      return Container(
        width: widget.size,
        height: widget.size,
        decoration: const BoxDecoration(color: Color(0xFF0D9488), shape: BoxShape.circle),
        alignment: Alignment.center,
        child: Text(
          userInitials(widget.displayName),
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: widget.size * 0.34),
        ),
      );
    }

    // Kênh chat công việc / Trao đổi chung của dự án
    if (conv.kind == 'work') {
      return Container(
        width: widget.size,
        height: widget.size,
        decoration: BoxDecoration(
          color: const Color(0xFF2563EB),
          borderRadius: BorderRadius.circular(widget.size * 0.28),
        ),
        alignment: Alignment.center,
        child: Icon(Icons.assignment_outlined, color: Colors.white, size: widget.size * 0.52),
      );
    }

    // Group chat: chỉ tải ảnh khi đã có Cookie phiên để tránh 401 khi headers: null
    if (conv.avatarVersion != null && !_failed && _cookie != null && _cookie!.isNotEmpty) {
      final url = ChatService.groupAvatarUrl(conv.id, conv.avatarVersion!);
      return ClipOval(
        child: Image.network(
          url,
          width: widget.size,
          height: widget.size,
          fit: BoxFit.cover,
          headers: {'Cookie': _cookie!},
          errorBuilder: (_, _, _) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted && !_failed) setState(() => _failed = true);
            });
            return _groupFallbackIcon();
          },
        ),
      );
    }

    return _groupFallbackIcon();
  }

  Widget _groupFallbackIcon() {
    return Container(
      width: widget.size,
      height: widget.size,
      decoration: const BoxDecoration(color: Color(0xFF6366F1), shape: BoxShape.circle),
      alignment: Alignment.center,
      child: Icon(Icons.groups_rounded, color: Colors.white, size: widget.size * 0.5),
    );
  }
}

/// Hiển thị danh sách đính kèm (ảnh + tệp) bên trong bong bóng tin nhắn.
class ChatAttachmentBubbleList extends StatelessWidget {
  final List<ChatAttachment> attachments;
  final bool isMe;
  final bool isGroup;
  final ValueChanged<String>? onSetGroupAvatar;
  final ChatAttachmentUrlLoader? urlLoader;
  final ChatAttachmentUrlLoader? downloadUrlLoader;
  final ChatAttachmentPdfLoader? pdfLoader;

  /// Trả lời / chuyển tiếp TIN chứa ảnh, ngay từ màn xem ảnh toàn màn hình (như Zalo).
  final VoidCallback? onReply;
  final VoidCallback? onForward;

  const ChatAttachmentBubbleList({
    super.key,
    required this.attachments,
    required this.isMe,
    this.isGroup = false,
    this.onSetGroupAvatar,
    this.urlLoader,
    this.downloadUrlLoader,
    this.pdfLoader,
    this.onReply,
    this.onForward,
  });

  @override
  Widget build(BuildContext context) {
    if (attachments.isEmpty) return const SizedBox.shrink();
    final images = attachments.where((a) => a.isImage).toList();
    final files = attachments.where((a) => !a.isImage).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (images.isNotEmpty)
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (int i = 0; i < images.length; i++)
                _ChatImageThumbnail(
                  attachment: images[i],
                  size: images.length == 1 ? 200 : 108,
                  single: images.length == 1,
                  urlLoader: urlLoader,
                  onTap: () => showChatImageGallery(
                    context,
                    attachments: images,
                    initialIndex: i,
                    isGroup: isGroup,
                    onSetGroupAvatar: onSetGroupAvatar,
                    urlLoader: urlLoader,
                    downloadUrlLoader: downloadUrlLoader,
                    onReply: onReply,
                    onForward: onForward,
                  ),
                ),
            ],
          ),
        if (images.isNotEmpty && files.isNotEmpty) const SizedBox(height: 6),
        ...files.map(
          (att) => _ChatFileCard(
            attachment: att,
            isMe: isMe,
            urlLoader: urlLoader,
            downloadUrlLoader: downloadUrlLoader,
            pdfLoader: pdfLoader,
            onReply: onReply,
            onForward: onForward,
          ),
        ),
      ],
    );
  }
}

/// Trình xem ảnh toàn màn hình hỗ trợ vuốt trái/phải qua lại nhiều ảnh, đặt ảnh nhóm và tải ảnh xuống điện thoại.
Future<void> showChatImageGallery(
  BuildContext context, {
  required List<ChatAttachment> attachments,
  int initialIndex = 0,
  bool isGroup = false,
  ValueChanged<String>? onSetGroupAvatar,
  ChatAttachmentUrlLoader? urlLoader,
  ChatAttachmentUrlLoader? downloadUrlLoader,
  VoidCallback? onReply,
  VoidCallback? onForward,
}) {
  if (attachments.isEmpty) return Future.value();
  return Navigator.of(context).push<void>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => _ChatImageGalleryScreen(
        attachments: attachments,
        initialIndex: initialIndex.clamp(0, attachments.length - 1),
        isGroup: isGroup,
        onSetGroupAvatar: onSetGroupAvatar,
        urlLoader: urlLoader,
        downloadUrlLoader: downloadUrlLoader,
        onReply: onReply,
        onForward: onForward,
      ),
    ),
  );
}

class _ChatImageGalleryScreen extends StatefulWidget {
  final List<ChatAttachment> attachments;
  final int initialIndex;
  final bool isGroup;
  final ValueChanged<String>? onSetGroupAvatar;
  final ChatAttachmentUrlLoader? urlLoader;
  final ChatAttachmentUrlLoader? downloadUrlLoader;
  final VoidCallback? onReply;
  final VoidCallback? onForward;

  const _ChatImageGalleryScreen({
    required this.attachments,
    required this.initialIndex,
    required this.isGroup,
    this.onSetGroupAvatar,
    this.urlLoader,
    this.downloadUrlLoader,
    this.onReply,
    this.onForward,
  });

  @override
  State<_ChatImageGalleryScreen> createState() => _ChatImageGalleryScreenState();
}

class _ChatImageGalleryScreenState extends State<_ChatImageGalleryScreen> {
  late final PageController _pageController;
  late int _currentIndex;
  final Map<String, String> _urls = {};
  bool _downloading = false;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex;
    _pageController = PageController(initialPage: widget.initialIndex);
    for (final att in widget.attachments) {
      _loadUrl(att);
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _loadUrl(ChatAttachment attachment) async {
    final url = await (widget.urlLoader ?? _defaultAttachmentUrl)(attachment);
    if (mounted && url != null && url.isNotEmpty) {
      setState(() => _urls[attachment.id] = url);
    }
  }

  /// Nút Chia sẻ: tải ảnh rồi mở bảng chia sẻ của điện thoại.
  Future<void> _shareCurrentImage() async {
    if (_downloading) return;
    final att = widget.attachments[_currentIndex];
    setState(() => _downloading = true);
    await downloadAndShareChatAttachment(
      context,
      att,
      prefetchedUrl: _urls[att.id],
      urlLoader: widget.urlLoader,
      downloadUrlLoader: widget.downloadUrlLoader,
    );
    if (mounted) setState(() => _downloading = false);
  }

  /// Nút Tải xuống (mũi tên xuống ở góc trên và ở thanh dưới): lưu ảnh thẳng vào thư viện ảnh của điện thoại.
  Future<void> _saveCurrentImage() async {
    if (_downloading) return;
    final att = widget.attachments[_currentIndex];
    setState(() => _downloading = true);
    await saveChatImageToGallery(
      context,
      att,
      prefetchedUrl: _urls[att.id],
      urlLoader: widget.urlLoader,
      downloadUrlLoader: widget.downloadUrlLoader,
    );
    if (mounted) setState(() => _downloading = false);
  }

  @override
  Widget build(BuildContext context) {
    final currentAtt = widget.attachments[_currentIndex];
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black.withValues(alpha: 0.7),
        foregroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.close_rounded, color: Colors.white),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: widget.attachments.length > 1
            ? Text(
                '${_currentIndex + 1} / ${widget.attachments.length}',
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: Colors.white),
              )
            : null,
        centerTitle: true,
        actions: [
          if (widget.isGroup && widget.onSetGroupAvatar != null)
            TextButton.icon(
              onPressed: () {
                Navigator.of(context).pop();
                widget.onSetGroupAvatar!(currentAtt.id);
              },
              style: TextButton.styleFrom(foregroundColor: Colors.white),
              icon: const Icon(Icons.account_circle_outlined, size: 18),
              label: const Text('Đặt ảnh nhóm', style: TextStyle(fontSize: 12.5)),
            ),
          IconButton(
            key: const Key('galleryDownloadTop'),
            tooltip: 'Tải ảnh xuống điện thoại',
            onPressed: _downloading ? null : _saveCurrentImage,
            icon: _downloading
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : const Icon(Icons.download_rounded, color: Colors.white),
          ),
        ],
      ),
      // Thanh thao tác ngay trong màn xem ảnh (như Zalo): trả lời, chuyển tiếp tin chứa ảnh, chia sẻ ảnh ra ứng dụng khác.
      bottomNavigationBar: SafeArea(
        top: false,
        child: Container(
          color: Colors.black.withValues(alpha: 0.7),
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              if (widget.onReply != null)
                _GalleryAction(
                  key: const Key('galleryReply'),
                  icon: Icons.reply_rounded,
                  label: 'Trả lời',
                  onTap: () {
                    Navigator.of(context).pop();
                    widget.onReply!();
                  },
                ),
              if (widget.onForward != null)
                _GalleryAction(
                  key: const Key('galleryForward'),
                  icon: Icons.forward_rounded,
                  label: 'Chuyển tiếp',
                  onTap: () {
                    Navigator.of(context).pop();
                    widget.onForward!();
                  },
                ),
              _GalleryAction(
                key: const Key('galleryDownload'),
                icon: Icons.download_rounded,
                label: 'Tải xuống',
                onTap: _downloading ? null : _saveCurrentImage,
              ),
              _GalleryAction(
                key: const Key('galleryShare'),
                icon: Icons.ios_share_rounded,
                label: 'Chia sẻ',
                onTap: _downloading ? null : _shareCurrentImage,
              ),
            ],
          ),
        ),
      ),
      body: PageView.builder(
        controller: _pageController,
        itemCount: widget.attachments.length,
        onPageChanged: (idx) => setState(() => _currentIndex = idx),
        itemBuilder: (_, index) {
          final att = widget.attachments[index];
          final url = _urls[att.id];
          if (url == null || url.isEmpty) {
            return const Center(child: CircularProgressIndicator(color: Colors.white));
          }
          return InteractiveViewer(
            minScale: 0.8,
            maxScale: 4.0,
            child: Center(
              child: Image.network(
                url,
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) => const Icon(Icons.broken_image_outlined, color: Colors.white54, size: 48),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Khung ảnh ĐƠN lớn nhất trong tin: ảnh hiện trọn theo tỉ lệ thật, không cắt (như Zalo). Nhiều ảnh vẫn xếp ô vuông vức.
const double kChatSingleImageMaxWidth = 240;
const double kChatSingleImageMaxHeight = 320;

/// Tỉ lệ rộng/cao của ảnh đã tải, theo id tệp: cuộn lại không bị nhảy khung.
final Map<String, double> _chatImageRatios = <String, double>{};

/// Kích thước khung cho ảnh đơn theo tỉ lệ thật, vừa trong [maxWidth] x [maxHeight].
Size chatSingleImageBox(double? ratio, {double maxWidth = kChatSingleImageMaxWidth, double maxHeight = kChatSingleImageMaxHeight}) {
  final r = (ratio == null || !ratio.isFinite || ratio <= 0) ? 4 / 3 : ratio.clamp(0.2, 5.0);
  final width = (maxHeight * r) < maxWidth ? maxHeight * r : maxWidth;
  return Size(width, width / r);
}

class _ChatImageThumbnail extends StatefulWidget {
  final ChatAttachment attachment;
  final double size;
  final bool single;
  final VoidCallback? onTap;
  final ChatAttachmentUrlLoader? urlLoader;

  const _ChatImageThumbnail({required this.attachment, required this.size, this.single = false, this.onTap, this.urlLoader});

  @override
  State<_ChatImageThumbnail> createState() => _ChatImageThumbnailState();
}

class _ChatImageThumbnailState extends State<_ChatImageThumbnail> {
  String? _url;
  bool _loading = true;
  late double? _ratio = _chatImageRatios[widget.attachment.id];
  ImageStream? _stream;
  ImageStreamListener? _listener;

  /// Ảnh đơn: đo kích thước thật khi ảnh tải xong để vẽ khung đúng tỉ lệ (không cắt).
  void _watchSize(ImageProvider provider) {
    if (!widget.single || _ratio != null || _stream != null) return;
    final stream = provider.resolve(const ImageConfiguration());
    final listener = ImageStreamListener((info, _) {
      final w = info.image.width, h = info.image.height;
      if (w > 0 && h > 0) {
        final ratio = w / h;
        _chatImageRatios[widget.attachment.id] = ratio;
        if (mounted) setState(() => _ratio = ratio);
      }
      _unwatch();
    }, onError: (_, _) => _unwatch());
    _stream = stream;
    _listener = listener;
    stream.addListener(listener);
  }

  void _unwatch() {
    final listener = _listener;
    if (listener != null) _stream?.removeListener(listener);
    _listener = null;
  }

  @override
  void dispose() {
    _unwatch();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _loadUrl();
  }

  Future<void> _loadUrl() async {
    final url = await (widget.urlLoader ?? _defaultAttachmentUrl)(widget.attachment);
    if (mounted) {
      setState(() {
        _url = url;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final url = _url;
    final provider = (url != null && url.isNotEmpty) ? ResizeImage.resizeIfNeeded(widget.single ? 720 : 480, null, NetworkImage(url)) : null;
    if (provider != null) _watchSize(provider);
    // Ảnh đơn: khung theo tỉ lệ thật, co theo bề rộng bong bóng; nhiều ảnh: ô cố định, cắt gọn như cũ.
    final box = widget.single ? chatSingleImageBox(_ratio) : Size(widget.size, widget.size * 0.85);
    return GestureDetector(
      onTap: widget.onTap,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: box.width),
          child: AspectRatio(
            aspectRatio: box.width / box.height,
            child: Container(
              key: widget.single ? const Key('chatSingleImage') : null,
              width: box.width,
              color: const Color(0xFFE2E8F0),
              child: _loading
                  ? const Center(child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)))
                  : provider != null
                  ? Image(
                      image: provider,
                      fit: widget.single ? BoxFit.contain : BoxFit.cover,
                      errorBuilder: (_, _, _) =>
                          const Center(child: Icon(Icons.broken_image_outlined, color: Color(0xFF94A3B8))),
                    )
                  : const Center(child: Icon(Icons.image_not_supported_outlined, color: Color(0xFF94A3B8))),
            ),
          ),
        ),
      ),
    );
  }
}

class _ChatFileCard extends StatefulWidget {
  final ChatAttachment attachment;
  final bool isMe;
  final ChatAttachmentUrlLoader? urlLoader;
  final ChatAttachmentUrlLoader? downloadUrlLoader;
  final ChatAttachmentPdfLoader? pdfLoader;
  final VoidCallback? onReply;
  final VoidCallback? onForward;

  const _ChatFileCard({
    required this.attachment,
    required this.isMe,
    this.urlLoader,
    this.downloadUrlLoader,
    this.pdfLoader,
    this.onReply,
    this.onForward,
  });

  @override
  State<_ChatFileCard> createState() => _ChatFileCardState();
}

class _ChatFileCardState extends State<_ChatFileCard> {
  bool _opening = false;
  bool _downloading = false;

  Future<void> _openFile() async {
    if (_opening) return;
    setState(() => _opening = true);
    await previewChatAttachment(
      context,
      widget.attachment,
      urlLoader: widget.urlLoader,
      downloadUrlLoader: widget.downloadUrlLoader,
      pdfLoader: widget.pdfLoader,
      onReply: widget.onReply,
      onForward: widget.onForward,
    );
    if (mounted) setState(() => _opening = false);
  }

  Future<void> _downloadFile() async {
    if (_downloading) return;
    setState(() => _downloading = true);
    await downloadAndShareChatAttachment(
      context,
      widget.attachment,
      urlLoader: widget.urlLoader,
      downloadUrlLoader: widget.downloadUrlLoader,
    );
    if (mounted) setState(() => _downloading = false);
  }

  @override
  Widget build(BuildContext context) {
    final fg = widget.isMe ? Colors.white : const Color(0xFF0F172A);
    final sub = widget.isMe ? Colors.white70 : const Color(0xFF64748B);
    final actionBg = widget.isMe ? Colors.white.withValues(alpha: 0.16) : Colors.white;
    return InkWell(
      onTap: _openFile,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        margin: const EdgeInsets.only(top: 4),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: widget.isMe ? Colors.white.withValues(alpha: 0.14) : const Color(0xFFF1F5F9),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(chatAttachmentIcon(widget.attachment), size: 20, color: fg),
            const SizedBox(width: 8),
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    widget.attachment.fileName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: fg),
                  ),
                  if (widget.attachment.sizeBytes > 0)
                    Text(formatChatFileSize(widget.attachment.sizeBytes), style: TextStyle(fontSize: 10.5, color: sub)),
                ],
              ),
            ),
            const SizedBox(width: 8),
            InkWell(
              onTap: _opening ? null : _openFile,
              borderRadius: BorderRadius.circular(8),
              child: Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(color: actionBg, borderRadius: BorderRadius.circular(8)),
                child: _opening
                    ? SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 1.8, color: fg))
                    : Icon(Icons.visibility_outlined, size: 16, color: fg),
              ),
            ),
            const SizedBox(width: 5),
            InkWell(
              onTap: _downloading ? null : _downloadFile,
              borderRadius: BorderRadius.circular(8),
              child: Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(color: actionBg, borderRadius: BorderRadius.circular(8)),
                child: _downloading
                    ? SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 1.8, color: fg))
                    : Icon(Icons.download_rounded, size: 16, color: widget.isMe ? Colors.white : const Color(0xFF2563EB)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Kho lưu trữ Ảnh/Video, Tệp, Liên kết đã chia sẻ trong cuộc trò chuyện (đồng bộ Web GET /shared).
class ChatSharedMediaSection extends StatefulWidget {
  final String conversationId;
  final bool isGroup;
  final ValueChanged<String>? onSetGroupAvatar;

  const ChatSharedMediaSection({super.key, required this.conversationId, this.isGroup = false, this.onSetGroupAvatar});

  @override
  State<ChatSharedMediaSection> createState() => _ChatSharedMediaSectionState();
}

class _ChatSharedMediaSectionState extends State<ChatSharedMediaSection> {
  final ChatService _chatService = ChatService();
  String _activeKind = 'media'; // 'media' | 'file' | 'link'

  final Map<String, List<ChatSharedItem>> _itemsByKind = {};
  final Map<String, String?> _nextBeforeByKind = {};
  final Map<String, bool> _hasMoreByKind = {};
  final Set<String> _loadingKinds = {};

  @override
  void initState() {
    super.initState();
    _loadKind('media');
  }

  Future<void> _loadKind(String kind, {bool loadMore = false}) async {
    if (_loadingKinds.contains(kind)) return;
    if (!loadMore && _itemsByKind.containsKey(kind)) return;
    setState(() => _loadingKinds.add(kind));
    final page = await _chatService.getShared(
      widget.conversationId,
      kind,
      before: loadMore ? _nextBeforeByKind[kind] : null,
    );
    if (!mounted) return;
    setState(() {
      _loadingKinds.remove(kind);
      final current = loadMore ? List<ChatSharedItem>.from(_itemsByKind[kind] ?? const []) : <ChatSharedItem>[];
      current.addAll(page.items);
      _itemsByKind[kind] = current;
      _nextBeforeByKind[kind] = page.nextBefore;
      _hasMoreByKind[kind] = page.hasMore;
    });
  }

  @override
  Widget build(BuildContext context) {
    final items = _itemsByKind[_activeKind] ?? const <ChatSharedItem>[];
    final isLoading = _loadingKinds.contains(_activeKind);
    final hasMore = _hasMoreByKind[_activeKind] == true;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Kho lưu trữ chung',
          style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: Color(0xFF0F172A)),
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(color: const Color(0xFFF1F5F9), borderRadius: BorderRadius.circular(10)),
          child: Row(children: [_kindTab('media', 'Ảnh/Video'), _kindTab('file', 'Tệp'), _kindTab('link', 'Liên kết')]),
        ),
        const SizedBox(height: 10),
        if (isLoading && items.isEmpty)
          const Center(
            child: Padding(padding: EdgeInsets.all(16), child: CircularProgressIndicator(strokeWidth: 2)),
          )
        else if (items.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 14),
            child: Center(
              child: Text('Chưa có mục nào được chia sẻ', style: TextStyle(fontSize: 12.5, color: Color(0xFF94A3B8))),
            ),
          )
        else if (_activeKind == 'media')
          () {
            // Video mở bằng trình phát trong app, ảnh mở bằng hộp xem ảnh.
            final mediaAtts = items
                .where((it) => it.attachment != null && !it.isVideo)
                .map((it) => it.attachment!)
                .toList();
            final videoAtts = items
                .where((it) => it.attachment != null && it.isVideo)
                .map((it) => it.attachment!)
                .toList();
            return Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final v in videoAtts) _ChatFileCard(attachment: v, isMe: false),
                for (int i = 0; i < mediaAtts.length; i++)
                  _ChatImageThumbnail(
                    attachment: mediaAtts[i],
                    size: 92,
                    onTap: () => showChatImageGallery(
                      context,
                      attachments: mediaAtts,
                      initialIndex: i,
                      isGroup: widget.isGroup,
                      onSetGroupAvatar: widget.onSetGroupAvatar,
                    ),
                  ),
              ],
            );
          }()
        else if (_activeKind == 'file')
          Column(
            children: items
                .where((it) => it.attachment != null)
                .map((it) => _ChatFileCard(attachment: it.attachment!, isMe: false))
                .toList(),
          )
        else
          Column(
            children: items
                .where((it) => it.url != null && it.url!.isNotEmpty)
                .map(
                  (it) => ListTile(
                    dense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 6),
                    leading: const Icon(Icons.link_rounded, size: 18, color: Color(0xFF2563EB)),
                    title: Text(
                      it.url!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12.5, color: Color(0xFF2563EB)),
                    ),
                    onTap: () => launchUrl(Uri.parse(it.url!), mode: LaunchMode.externalApplication),
                  ),
                )
                .toList(),
          ),
        if (hasMore)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Center(
              child: TextButton(
                onPressed: isLoading ? null : () => _loadKind(_activeKind, loadMore: true),
                child: isLoading
                    ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Text('Tải thêm', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
              ),
            ),
          ),
      ],
    );
  }

  Widget _kindTab(String kind, String label) {
    final active = _activeKind == kind;
    return Expanded(
      child: GestureDetector(
        onTap: () {
          setState(() => _activeKind = kind);
          _loadKind(kind);
        },
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 7),
          decoration: BoxDecoration(
            color: active ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
            boxShadow: active
                ? [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 4, offset: const Offset(0, 1))]
                : null,
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: active ? FontWeight.w700 : FontWeight.w500,
              color: active ? AppColors.emerald : const Color(0xFF64748B),
            ),
          ),
        ),
      ),
    );
  }
}

/// Một nút trong thanh thao tác của màn xem ảnh.
class _GalleryAction extends StatelessWidget {
  const _GalleryAction({super.key, required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: onTap == null ? Colors.white38 : Colors.white, size: 22),
            const SizedBox(height: 2),
            Text(label, style: TextStyle(color: onTap == null ? Colors.white38 : Colors.white, fontSize: 12)),
          ],
        ),
      ),
    );
  }
}
