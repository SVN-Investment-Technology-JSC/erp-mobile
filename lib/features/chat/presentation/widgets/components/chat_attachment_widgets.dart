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
import 'chat_image_gallery_screen.dart';
import 'chat_image_gallery_source.dart';
import 'chat_voice_bubble.dart';

export 'chat_image_gallery_screen.dart' show showChatImageGallery;
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import '../../thread/chat_mine_colors.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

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
  VoidCallback? onOpenOriginal,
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
      if (onReply != null) InAppFileAction(label: 'Trả lời', slot: MobileIconSlots.chatMessageReply, icon: LucideIcons.reply, onSelected: onReply),
      if (onForward != null) InAppFileAction(label: 'Chuyển tiếp', slot: MobileIconSlots.chatMessageForward, icon: LucideIcons.forward, onSelected: onForward),
      // "Xem tin nhắn gốc" (như Zalo): đóng màn xem rồi nhảy tới tin chứa tệp trong khung chat.
      if (onOpenOriginal != null) InAppFileAction(label: kChatOpenOriginalLabel, icon: LucideIcons.messageSquareText, onSelected: onOpenOriginal),
    ],
  );
}

/// Nhãn "Xem tin nhắn gốc" ở màn xem ảnh / tệp / kho ảnh-tệp-link (web: chuột phải).
const String kChatOpenOriginalLabel = 'Xem tin nhắn gốc';

/// Nhảy tới tin [messageId] trong khung chat (đóng các màn đang đè lên trước).
typedef ChatOpenOriginal = Future<void> Function(String messageId);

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
      SnackBar(content: Text(text), behavior: SnackBarBehavior.floating, backgroundColor: error ? WebPalette.danger600Xb91c1c : null),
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
    SnackBar(content: Text(text), behavior: SnackBarBehavior.floating, backgroundColor: error ? WebPalette.danger600Xb91c1c : null),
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
      return LucideIcons.image;
    case InAppFileKind.video:
      return LucideIcons.film;
    case InAppFileKind.audio:
      return LucideIcons.music;
    case InAppFileKind.pdf:
      return LucideIcons.fileText;
    case InAppFileKind.excel:
      return LucideIcons.table2;
    case InAppFileKind.docx:
    case InAppFileKind.text:
      return LucideIcons.fileText;
    case InAppFileKind.officeLegacy:
      return LucideIcons.fileText;
    case InAppFileKind.zip:
    case InAppFileKind.archive:
      return LucideIcons.folderArchive;
    case InAppFileKind.other:
      return LucideIcons.file;
  }
}

/// Ảnh thu nhỏ (vuông, bo góc) của ảnh được trả lời trong trích dẫn và trong khung "Đang trả lời"; tệp không phải ảnh là biểu tượng
/// theo loại tệp. URL ảnh lấy bằng đúng đường xem ảnh đính kèm của khung chat ([urlLoader]; vắng là API tệp chat nội bộ), nên kiểm
/// quyền như xem ảnh trong hội thoại. Chưa tải được / lỗi thì là ô xám có biểu tượng ảnh, không để trống.
class ChatReplyThumb extends StatefulWidget {
  const ChatReplyThumb({super.key, required this.attachment, this.urlLoader, this.size = 40, this.background, this.foreground});

  final ChatReplyAttachment attachment;
  final ChatAttachmentUrlLoader? urlLoader;
  final double size;
  final Color? background;
  final Color? foreground;

  @override
  State<ChatReplyThumb> createState() => _ChatReplyThumbState();
}

class _ChatReplyThumbState extends State<ChatReplyThumb> {
  String? _url;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _loading = widget.attachment.isImage;
    _load();
  }

  @override
  void didUpdateWidget(covariant ChatReplyThumb oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.attachment.id != widget.attachment.id) {
      _url = null;
      _loading = widget.attachment.isImage;
      _load();
    }
  }

  Future<void> _load() async {
    if (!widget.attachment.isImage) return;
    final id = widget.attachment.id;
    String? url;
    try {
      url = await (widget.urlLoader ?? _defaultAttachmentUrl)(widget.attachment.toAttachment());
    } catch (_) {
      url = null;
    }
    if (!mounted || widget.attachment.id != id) return;
    setState(() {
      _url = url;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final size = widget.size;
    final fg = widget.foreground ?? WebPalette.neutral500;
    Widget icon(IconData data) => Center(child: Icon(data, size: size * 0.5, color: fg));
    final url = _url;
    final Widget child;
    if (!widget.attachment.isImage) {
      child = icon(chatAttachmentIcon(widget.attachment.toAttachment()));
    } else if (url != null && url.isNotEmpty) {
      child = Image(
        image: ResizeImage.resizeIfNeeded(160, null, NetworkImage(url)),
        fit: BoxFit.cover,
        width: size,
        height: size,
        errorBuilder: (_, _, _) => icon(LucideIcons.imageOff),
      );
    } else {
      child = icon(_loading ? LucideIcons.image : LucideIcons.imageOff);
    }
    return Semantics(
      label: widget.attachment.isImage ? 'Ảnh được trả lời' : 'Tệp được trả lời: ${widget.attachment.fileName}',
      child: ClipRRect(
        key: Key('replyThumb-${widget.attachment.id}'),
        borderRadius: BorderRadius.circular(6),
        child: Container(width: size, height: size, color: widget.background ?? WebPalette.neutral200, child: child),
      ),
    );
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
                  color: WebPalette.success500X10b981,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2),
                ),
              ),
            ),
        ],
      );
    }

    // Cuộc chung cũ hoặc nhóm chung công ty chưa có ảnh: biểu tượng toà nhà.
    if (conv.isCompanyWide) {
      return Container(
        width: widget.size,
        height: widget.size,
        decoration: BoxDecoration(
          color: WebPalette.warning500,
          borderRadius: BorderRadius.circular(widget.size * 0.28),
        ),
        alignment: Alignment.center,
        child: BrandSlotIcon.lucide(MobileIconSlots.connectGroupCompany, LucideIcons.building2, color: Colors.white, size: widget.size * 0.52),
      );
    }

    // Kênh khách (ERP Connect): chữ viết tắt trên nền tĩnh, không tải ảnh đại diện nào từ ERP.
    if (conv.kind == 'connect') {
      return Container(
        width: widget.size,
        height: widget.size,
        decoration: const BoxDecoration(color: WebPalette.info800X0d9488, shape: BoxShape.circle),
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
          color: WebPalette.info500,
          borderRadius: BorderRadius.circular(widget.size * 0.28),
        ),
        alignment: Alignment.center,
        child: BrandSlotIcon.lucide(MobileIconSlots.chatWorkAvatar, LucideIcons.clipboardList, color: Colors.white, size: widget.size * 0.52),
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
      decoration: const BoxDecoration(color: WebPalette.info400X6366f1, shape: BoxShape.circle),
      alignment: Alignment.center,
      child: Icon(LucideIcons.users, color: Colors.white, size: widget.size * 0.5),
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

  /// Trả lời ĐÚNG một ảnh/tệp của tin (nút "Trả lời" ở màn xem ảnh trả lời ảnh đang xem; ở màn xem tệp trả lời tệp đó). Vắng: [onReply].
  final ValueChanged<ChatAttachment>? onReplyAttachment;

  /// Nhấn giữ đúng một ảnh/tệp trong tin: mở menu của tin với ảnh/tệp đó (để "Trả lời" trả lời đúng ảnh trong album). Vắng: nhấn giữ
  /// rơi về bong bóng như cũ.
  final ValueChanged<ChatAttachment>? onLongPressAttachment;

  /// Ảnh/tệp đang được làm nổi (viền nháy) sau khi bấm trích dẫn của một tin trả lời nó.
  final String? highlightAttachmentId;

  /// Tạo nguồn ảnh cho màn xem ảnh khi bấm một ảnh: cả cuộc trò chuyện (ảnh trước/sau theo thời gian). Nhận ảnh của tin này (đã gắn mã
  /// tin) làm điểm xuất phát. Bỏ trống thì chỉ lướt các ảnh của chính tin.
  final ChatImageGallerySource Function(List<ChatGalleryImage> seed)? gallerySource;

  /// Mã tin chứa các tệp này: "Trả lời"/"Chuyển tiếp" trong màn xem ảnh chỉ hiện với ảnh của tin này.
  final String? messageId;
  final String? senderId;
  final String? createdAt;

  /// "Xem tin nhắn gốc" ở màn xem ảnh / tệp: nhảy tới tin trong khung chat; [originalAvailable] ẩn mục với tin đã thu hồi / tự xoá.
  final ChatOpenOriginal? onOpenOriginal;
  final bool Function(String messageId)? originalAvailable;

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
    this.onReplyAttachment,
    this.onLongPressAttachment,
    this.highlightAttachmentId,
    this.gallerySource,
    this.messageId,
    this.senderId,
    this.createdAt,
    this.onOpenOriginal,
    this.originalAvailable,
  });

  /// "Xem tin nhắn gốc" của tin này (màn xem tệp / video).
  VoidCallback? get _openOriginal {
    final id = messageId;
    final open = onOpenOriginal;
    if (id == null || id.isEmpty || open == null || !(originalAvailable?.call(id) ?? true)) return null;
    return () => open(id);
  }

  VoidCallback? _replyTo(ChatAttachment attachment) =>
      onReplyAttachment != null ? () => onReplyAttachment!(attachment) : onReply;

  VoidCallback? _longPress(ChatAttachment attachment) =>
      onLongPressAttachment != null ? () => onLongPressAttachment!(attachment) : null;

  /// Ảnh của tin này, gắn mã tin/người gửi/giờ gửi để màn xem ảnh xếp đúng chỗ trong cả cuộc.
  List<ChatGalleryImage> _seed() => [
    for (var i = 0; i < attachments.length; i++)
      if (attachments[i].isImage)
        ChatGalleryImage(key: '${messageId ?? ''}:$i', attachment: attachments[i], messageId: messageId, senderId: senderId, createdAt: createdAt),
  ];

  @override
  Widget build(BuildContext context) {
    if (attachments.isEmpty) return const SizedBox.shrink();
    final images = attachments.where((a) => a.isImage).toList();
    final videos = attachments.where((a) => !a.isImage && chatAttachmentKind(a) == InAppFileKind.video).toList();
    // Tin nhắn thoại (và mọi tệp âm thanh): bong bóng có nút Phát + thời lượng thay cho dòng tệp chung (mẫu composer 🎤).
    final audios = attachments.where((a) => !a.isImage && chatAttachmentKind(a) == InAppFileKind.audio).toList();
    final files = attachments
        .where((a) => !a.isImage && chatAttachmentKind(a) != InAppFileKind.video && chatAttachmentKind(a) != InAppFileKind.audio)
        .toList();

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
                  key: Key('msgImage-${images[i].id}'),
                  attachment: images[i],
                  size: images.length == 1 ? 200 : 108,
                  single: images.length == 1,
                  urlLoader: urlLoader,
                  highlighted: images[i].id == highlightAttachmentId,
                  onLongPress: _longPress(images[i]),
                  onTap: () => showChatImageGallery(
                    context,
                    attachments: images,
                    initialIndex: i,
                    source: (gallerySource != null && messageId != null) ? gallerySource!(_seed()) : null,
                    initialId: images[i].id,
                    actionsMessageId: messageId,
                    isGroup: isGroup,
                    onSetGroupAvatar: onSetGroupAvatar,
                    urlLoader: urlLoader,
                    downloadUrlLoader: downloadUrlLoader,
                    onReply: onReply,
                    onReplyImage: onReplyAttachment,
                    onForward: onForward,
                    onOpenOriginal: onOpenOriginal,
                    originalAvailable: originalAvailable,
                  ),
                ),
            ],
          ),
        for (final video in videos)
          Padding(
            padding: EdgeInsets.only(top: images.isNotEmpty || video != videos.first ? 6 : 0),
            child: _ChatAttachmentFlash(
              highlighted: video.id == highlightAttachmentId,
              attachmentId: video.id,
              radius: 12,
              child: ChatVideoTile(
                attachment: video,
                urlLoader: urlLoader,
                downloadUrlLoader: downloadUrlLoader,
                onReply: _replyTo(video),
                onForward: onForward,
                onLongPress: _longPress(video),
                onOpenOriginal: _openOriginal,
              ),
            ),
          ),
        for (final audio in audios)
          Padding(
            padding: EdgeInsets.only(top: images.isNotEmpty || videos.isNotEmpty || audio != audios.first ? 6 : 0),
            child: _ChatAttachmentFlash(
              highlighted: audio.id == highlightAttachmentId,
              attachmentId: audio.id,
              radius: 10,
              child: ChatVoiceBubble(attachment: audio, isMe: isMe, urlLoader: urlLoader),
            ),
          ),
        if ((images.isNotEmpty || videos.isNotEmpty || audios.isNotEmpty) && files.isNotEmpty) const SizedBox(height: 6),
        ...files.map(
          (att) => _ChatAttachmentFlash(
            highlighted: att.id == highlightAttachmentId,
            attachmentId: att.id,
            radius: 10,
            child: _ChatFileCard(
              attachment: att,
              isMe: isMe,
              urlLoader: urlLoader,
              downloadUrlLoader: downloadUrlLoader,
              pdfLoader: pdfLoader,
              onReply: _replyTo(att),
              onForward: onForward,
              onLongPress: _longPress(att),
              onOpenOriginal: _openOriginal,
            ),
          ),
        ),
      ],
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

/// Viền nháy quanh một ảnh/tệp trong tin khi bấm trích dẫn của tin trả lời nó: làm nổi ĐÚNG ảnh trong album. Khoá `attFlash-<mã tệp>`
/// cố định (không đổi theo trạng thái nháy, để ảnh/tệp bên trong không bị dựng lại).
class ChatAttachmentFlash extends StatelessWidget {
  const ChatAttachmentFlash({super.key, required this.highlighted, required this.radius, required this.child});

  final bool highlighted;
  final double radius;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      foregroundDecoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: highlighted ? WebPalette.warning500 : Colors.transparent, width: 3),
      ),
      child: child,
    );
  }
}

class _ChatAttachmentFlash extends StatelessWidget {
  const _ChatAttachmentFlash({required this.highlighted, required this.attachmentId, required this.radius, required this.child});

  final bool highlighted;
  final String attachmentId;
  final double radius;
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      ChatAttachmentFlash(key: Key('attFlash-$attachmentId'), highlighted: highlighted, radius: radius, child: child);
}

class _ChatImageThumbnail extends StatefulWidget {
  final ChatAttachment attachment;
  final double size;
  final bool single;
  final VoidCallback? onTap;
  final ChatAttachmentUrlLoader? urlLoader;

  /// Nhấn giữ đúng ảnh này (menu của tin với ảnh này); vắng thì nhấn giữ rơi về bong bóng.
  final VoidCallback? onLongPress;

  /// Đang làm nổi (viền nháy) sau khi bấm trích dẫn.
  final bool highlighted;

  const _ChatImageThumbnail({
    super.key,
    required this.attachment,
    required this.size,
    this.single = false,
    this.onTap,
    this.urlLoader,
    this.onLongPress,
    this.highlighted = false,
  });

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
      onLongPress: widget.onLongPress,
      child: _ChatAttachmentFlash(
        highlighted: widget.highlighted,
        attachmentId: widget.attachment.id,
        radius: 10,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: box.width),
            child: AspectRatio(
              aspectRatio: box.width / box.height,
              child: Container(
                key: widget.single ? const Key('chatSingleImage') : null,
                width: box.width,
                color: WebPalette.neutral200,
                child: _loading
                    ? const Center(child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)))
                    : provider != null
                    ? Image(
                        image: provider,
                        fit: widget.single ? BoxFit.contain : BoxFit.cover,
                        errorBuilder: (_, _, _) =>
                            const Center(child: Icon(LucideIcons.imageOff, color: WebPalette.neutral400)),
                      )
                    : const Center(child: Icon(LucideIcons.imageOff, color: WebPalette.neutral400)),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Ô video trong tin (như Zalo): khung 16:9 tối có nút phát và dung lượng. KHÔNG giải mã khung hình nào khi cuộn danh sách
/// (không tốn CPU/pin, không đụng âm thanh của cuộc gọi); bấm mới mở trình phát trong app.
class ChatVideoTile extends StatefulWidget {
  final ChatAttachment attachment;
  final ChatAttachmentUrlLoader? urlLoader;
  final ChatAttachmentUrlLoader? downloadUrlLoader;
  final VoidCallback? onReply;
  final VoidCallback? onForward;

  /// Nhấn giữ đúng video này (menu của tin với video này); vắng thì nhấn giữ rơi về bong bóng.
  final VoidCallback? onLongPress;

  /// "Xem tin nhắn gốc" ở màn phát video.
  final VoidCallback? onOpenOriginal;

  const ChatVideoTile({super.key, required this.attachment, this.urlLoader, this.downloadUrlLoader, this.onReply, this.onForward, this.onLongPress, this.onOpenOriginal});

  @override
  State<ChatVideoTile> createState() => _ChatVideoTileState();
}

class _ChatVideoTileState extends State<ChatVideoTile> {
  bool _opening = false;

  Future<void> _open() async {
    if (_opening) return;
    setState(() => _opening = true);
    await previewChatAttachment(
      context,
      widget.attachment,
      urlLoader: widget.urlLoader,
      downloadUrlLoader: widget.downloadUrlLoader,
      onReply: widget.onReply,
      onForward: widget.onForward,
      onOpenOriginal: widget.onOpenOriginal,
    );
    if (mounted) setState(() => _opening = false);
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Phát video ${widget.attachment.fileName}',
      child: GestureDetector(
        onTap: _open,
        onLongPress: widget.onLongPress,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Container(
            width: 220,
            height: 124,
            color: const Color(0xFF18181B),
            child: Stack(
              children: [
                const Positioned.fill(child: Icon(LucideIcons.film, size: 56, color: Color(0xFF3F3F46))),
                Center(
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: const BoxDecoration(color: Color(0x8C000000), shape: BoxShape.circle),
                    child: _opening
                        ? const Padding(
                            padding: EdgeInsets.all(12),
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : const Icon(LucideIcons.play, size: 30, color: Colors.white),
                  ),
                ),
                if (widget.attachment.sizeBytes > 0)
                  Positioned(
                    right: 6,
                    bottom: 6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                      decoration: BoxDecoration(color: const Color(0x8C000000), borderRadius: BorderRadius.circular(6)),
                      child: Text(
                        formatChatFileSize(widget.attachment.sizeBytes),
                        style: const TextStyle(fontSize: 10.5, color: Colors.white),
                      ),
                    ),
                  ),
              ],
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
  final VoidCallback? onLongPress;
  final VoidCallback? onOpenOriginal;

  const _ChatFileCard({
    required this.attachment,
    required this.isMe,
    this.urlLoader,
    this.downloadUrlLoader,
    this.pdfLoader,
    this.onReply,
    this.onForward,
    this.onLongPress,
    this.onOpenOriginal,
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
      onOpenOriginal: widget.onOpenOriginal,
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
    final fg = widget.isMe ? ChatMine.fg(context) : WebPalette.neutral900;
    final sub = widget.isMe ? ChatMine.sub(context) : WebPalette.neutral500;
    final actionBg = widget.isMe ? Colors.white.withValues(alpha: 0.16) : Colors.white;
    return InkWell(
      onTap: _openFile,
      onLongPress: widget.onLongPress,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        margin: const EdgeInsets.only(top: 4),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: widget.isMe ? Colors.white.withValues(alpha: 0.14) : WebPalette.neutral100,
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
                    : BrandSlotIcon.lucide(MobileIconSlots.chatMessageViewFile, LucideIcons.eye, size: 16, color: fg),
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
                    : BrandSlotIcon.lucide(MobileIconSlots.chatMessageDownload, LucideIcons.download, size: 16, color: widget.isMe ? ChatMine.fg(context) : WebPalette.info500),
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
          style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: WebPalette.neutral900),
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(color: WebPalette.neutral100, borderRadius: BorderRadius.circular(10)),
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
              child: Text('Chưa có mục nào được chia sẻ', style: TextStyle(fontSize: 12.5, color: WebPalette.neutral400)),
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
                    leading: BrandSlotIcon.lucide(MobileIconSlots.chatMediaLinks, LucideIcons.link2, size: 18, color: WebPalette.info500),
                    title: Text(
                      it.url!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12.5, color: WebPalette.info500),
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
              color: active ? AppColors.emerald : WebPalette.neutral500,
            ),
          ),
        ),
      ),
    );
  }
}
