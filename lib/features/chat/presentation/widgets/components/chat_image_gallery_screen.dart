import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../../core/theme/text_scale.dart';
import '../../../../../shared/widgets/zoomable_image.dart';
import '../../../data/models/chat_models.dart';
import '../../../data/services/chat_service.dart';
import 'chat_attachment_widgets.dart';
import 'chat_image_gallery_source.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

/// Trình xem ảnh toàn màn hình của chat: vuốt ngang hoặc bấm mũi tên để xem ảnh trước (cũ hơn) / sau (mới hơn) trong CẢ cuộc trò chuyện,
/// "3 / 12", người gửi + giờ gửi, nạp thêm ảnh khi tới đầu/cuối, nạp trước ảnh kề; có đặt ảnh nhóm, tải xuống, chia sẻ.
///
/// [source] là nguồn ảnh (cả cuộc: [ChatConversationGallery]; các tin đã tải: [ChatLoadedGallery]); bỏ trống thì dùng [attachments] như một
/// danh sách cố định. [actionsMessageId] là tin mà "Trả lời"/"Chuyển tiếp" áp vào (chỉ hiện với ảnh của tin đó).
Future<void> showChatImageGallery(
  BuildContext context, {
  List<ChatAttachment> attachments = const [],
  int initialIndex = 0,
  ChatImageGallerySource? source,
  String? initialId,
  String? actionsMessageId,
  bool isGroup = false,
  ValueChanged<String>? onSetGroupAvatar,
  ChatAttachmentUrlLoader? urlLoader,
  ChatAttachmentUrlLoader? downloadUrlLoader,
  VoidCallback? onReply,
  ValueChanged<ChatAttachment>? onReplyImage,
  VoidCallback? onForward,
  Future<void> Function(String messageId)? onOpenOriginal,
  bool Function(String messageId)? originalAvailable,
}) {
  final fixed = source == null;
  if (fixed && attachments.isEmpty) return Future.value();
  final gallery =
      source ??
      ChatLoadedGallery(
        images: [for (var i = 0; i < attachments.length; i++) ChatGalleryImage(key: '$i', attachment: attachments[i])],
        keepOrder: true,
      );
  final startId = initialId ?? (attachments.isEmpty ? null : attachments[initialIndex.clamp(0, attachments.length - 1)].id);
  return Navigator.of(context)
      .push<void>(
        MaterialPageRoute(
          fullscreenDialog: true,
          builder: (_) => ChatImageGalleryScreen(
            source: gallery,
            fixedOrder: fixed,
            initialId: startId,
            actionsMessageId: actionsMessageId,
            isGroup: isGroup,
            onSetGroupAvatar: onSetGroupAvatar,
            urlLoader: urlLoader,
            downloadUrlLoader: downloadUrlLoader,
            onReply: onReply,
            onReplyImage: onReplyImage,
            onForward: onForward,
            onOpenOriginal: onOpenOriginal,
            originalAvailable: originalAvailable,
          ),
        ),
      )
      .whenComplete(gallery.dispose);
}

class ChatImageGalleryScreen extends StatefulWidget {
  final ChatImageGallerySource source;

  /// Danh sách cố định theo thứ tự đưa vào (không sắp theo thời gian, không nạp thêm): dùng khi chỉ có [attachments].
  final bool fixedOrder;
  final String? initialId;
  final String? actionsMessageId;
  final bool isGroup;
  final ValueChanged<String>? onSetGroupAvatar;
  final ChatAttachmentUrlLoader? urlLoader;
  final ChatAttachmentUrlLoader? downloadUrlLoader;
  final VoidCallback? onReply;

  /// Trả lời ĐÚNG ảnh đang xem (như Zalo); có thì nút "Trả lời" dùng nó thay cho [onReply] (trả lời cả tin).
  final ValueChanged<ChatAttachment>? onReplyImage;
  final VoidCallback? onForward;

  /// "Xem tin nhắn gốc" (nút trên thanh đầu + nhấn giữ ảnh, như Zalo / web chuột phải): đóng màn xem rồi nhảy tới tin chứa ảnh đang xem.
  /// [originalAvailable] ẩn mục với tin đã thu hồi / tự xoá.
  final Future<void> Function(String messageId)? onOpenOriginal;
  final bool Function(String messageId)? originalAvailable;

  const ChatImageGalleryScreen({
    super.key,
    required this.source,
    this.fixedOrder = false,
    this.initialId,
    this.actionsMessageId,
    this.isGroup = false,
    this.onSetGroupAvatar,
    this.urlLoader,
    this.downloadUrlLoader,
    this.onReply,
    this.onReplyImage,
    this.onForward,
    this.onOpenOriginal,
    this.originalAvailable,
  });

  @override
  State<ChatImageGalleryScreen> createState() => _ChatImageGalleryScreenState();
}

class _ChatImageGalleryScreenState extends State<ChatImageGalleryScreen> {
  late final PageController _page;
  late String _currentId;
  late int _index;
  final Map<String, String> _urls = {};
  final Set<String> _requested = {};
  final Set<String> _retried = {};
  bool _downloading = false;

  /// Ảnh đang được phóng to: lúc này vuốt ngang phải KÉO ẢNH chứ không chuyển trang (PageView giành cử chỉ nếu không khoá).
  bool _zoomed = false;

  /// Dải ảnh nhỏ ở đáy: luôn cuộn để ảnh đang xem nằm giữa.
  final ScrollController _thumbs = ScrollController();

  ChatImageGallerySource get _source => widget.source;
  List<ChatGalleryImage> get _items => _source.items;

  int _indexOf(String id) => _items.indexWhere((i) => i.attachment.id == id);

  Future<String?> _loadUrl(ChatAttachment attachment) =>
      (widget.urlLoader ?? (a) => ChatService().getAttachmentUrl(a.id))(attachment);

  @override
  void initState() {
    super.initState();
    final items = _items;
    _currentId = widget.initialId ?? (items.isEmpty ? '' : items.first.attachment.id);
    _index = _indexOf(_currentId).clamp(0, items.isEmpty ? 0 : items.length - 1);
    _page = PageController(initialPage: _index);
    _source.addListener(_onSourceChanged);
    _afterMove();
    WidgetsBinding.instance.addPostFrameCallback((_) => _centerThumb(animate: false));
  }

  @override
  void dispose() {
    _source.removeListener(_onSourceChanged);
    _page.dispose();
    _thumbs.dispose();
    super.dispose();
  }

  static const double _thumbSize = 44;
  static const double _thumbGap = 6;

  /// Cuộn dải ảnh nhỏ để ảnh đang xem nằm giữa.
  void _centerThumb({bool animate = true}) {
    if (!mounted || !_thumbs.hasClients) return;
    final pos = _thumbs.position;
    final target = (_index * (_thumbSize + _thumbGap) - (pos.viewportDimension - _thumbSize) / 2).clamp(0.0, pos.maxScrollExtent);
    if ((pos.pixels - target).abs() < 1) return;
    if (animate) {
      unawaited(_thumbs.animateTo(target, duration: const Duration(milliseconds: 200), curve: Curves.easeOut));
    } else {
      _thumbs.jumpTo(target);
    }
  }

  /// Bấm ảnh nhỏ: tới đúng ảnh đó.
  void _jumpTo(int index) {
    if (index == _index || index < 0 || index >= _items.length || !_page.hasClients) return;
    _page.jumpToPage(index);
  }

  /// Dải ảnh nhỏ của cả cuộc (như web): ảnh đang xem viền trắng; ảnh chưa có URL thì xin khi hiện ra (chỉ các ô đang thấy).
  Widget _thumbStrip() {
    final items = _items;
    return SizedBox(
      key: const Key('galleryThumbs'),
      height: _thumbSize + 8,
      child: ListView.builder(
        controller: _thumbs,
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        itemCount: items.length,
        itemExtent: _thumbSize + _thumbGap,
        itemBuilder: (_, i) {
          final att = items[i].attachment;
          final url = _urls[att.id];
          if (url == null && _requested.add(att.id)) unawaited(_resolve(att));
          final active = i == _index;
          return Padding(
            padding: const EdgeInsets.only(right: _thumbGap),
            child: Semantics(
              button: true,
              selected: active,
              label: 'Ảnh ${i + 1}',
              child: GestureDetector(
                key: Key('galleryThumb-${att.id}'),
                onTap: () => _jumpTo(i),
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: active ? Colors.white : Colors.transparent, width: 2),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: Opacity(
                      opacity: active ? 1 : 0.6,
                      child: url == null || url.isEmpty
                          ? const ColoredBox(color: Colors.white12)
                          : Image(
                              image: ResizeImage.resizeIfNeeded(120, null, NetworkImage(url)),
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) => const ColoredBox(color: Colors.white12, child: Icon(LucideIcons.imageOff, size: 16, color: Colors.white38)),
                            ),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  /// Ảnh được nạp thêm ở phía trước làm ảnh đang xem đổi chỉ số: nhảy theo để vẫn ở đúng ảnh.
  void _onSourceChanged() {
    if (!mounted) return;
    final now = _indexOf(_currentId);
    if (now >= 0 && now != _index) {
      _index = now;
      if (_page.hasClients) _page.jumpToPage(now);
    }
    setState(() {});
    _afterMove();
    WidgetsBinding.instance.addPostFrameCallback((_) => _centerThumb(animate: false));
  }

  void _onPageChanged(int index) {
    final items = _items;
    if (index < 0 || index >= items.length) return;
    setState(() {
      _index = index;
      _currentId = items[index].attachment.id;
      _zoomed = false;
    });
    _afterMove();
    _centerThumb();
  }

  void _onZoomChanged(bool zoomed) {
    if (!mounted || zoomed == _zoomed) return;
    setState(() => _zoomed = zoomed);
  }

  /// Xin URL của ảnh đang xem và 2 ảnh mỗi phía (nạp sẵn cho chuyển mượt), nạp thêm ảnh khi gần đầu/cuối danh sách.
  void _afterMove() {
    final items = _items;
    if (items.isEmpty) return;
    final at = _index.clamp(0, items.length - 1);
    for (var i = at - 2; i <= at + 2; i++) {
      if (i < 0 || i >= items.length) continue;
      final att = items[i].attachment;
      if (!_requested.add(att.id)) continue;
      unawaited(_resolve(att));
    }
    if (!widget.fixedOrder) {
      if (at <= kChatGalleryPrefetch && _source.hasOlder && !_source.loadingOlder) _source.loadOlder();
      if (items.length - 1 - at <= kChatGalleryPrefetch && _source.hasNewer && !_source.loadingNewer) _source.loadNewer();
    }
  }

  Future<void> _resolve(ChatAttachment att) async {
    String? url;
    try {
      url = await _loadUrl(att);
    } catch (_) {
      url = null;
    }
    if (!mounted) return;
    if (url == null || url.isEmpty) {
      _requested.remove(att.id);
      return;
    }
    setState(() => _urls[att.id] = url!);
    // Nạp sẵn vào bộ nhớ đệm ảnh của ảnh kề; lỗi mạng ở đây không phải lỗi của người dùng.
    unawaited(precacheImage(NetworkImage(url), context, onError: (_, _) {}));
  }

  /// URL ký sẵn có hạn: ảnh lỗi tải thì xin lại (nút "Thử lại").
  void _retry(ChatAttachment att) {
    _retried.add(att.id);
    _requested.remove(att.id);
    setState(() => _urls.remove(att.id));
    _afterMove();
  }

  void _go(int delta) {
    final target = _index + delta;
    if (target < 0 || target >= _items.length || !_page.hasClients) return;
    unawaited(_page.animateToPage(target, duration: const Duration(milliseconds: 220), curve: Curves.easeOut));
  }

  ChatGalleryImage? get _currentImage => (_index >= 0 && _index < _items.length) ? _items[_index] : null;

  /// Nút Chia sẻ: tải ảnh rồi mở bảng chia sẻ của điện thoại.
  Future<void> _shareCurrentImage() async {
    final att = _currentImage?.attachment;
    if (_downloading || att == null) return;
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
    final att = _currentImage?.attachment;
    if (_downloading || att == null) return;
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

  /// "3 / 12", thêm "+" khi còn ảnh chưa nạp (tổng chưa biết hết).
  String get _position => chatGalleryPosition(_index, _items.length, _source.hasOlder || _source.hasNewer);

  String _subtitle(ChatGalleryImage image) {
    final when = chatGalleryTimeLabel(image.createdAt);
    final many = _items.length > 1 || _source.hasOlder || _source.hasNewer;
    return [if (many) _position, if (when.isNotEmpty) when].join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final current = _currentImage;
    if (current == null) {
      return const Scaffold(backgroundColor: Colors.black, body: Center(child: CircularProgressIndicator(color: Colors.white)));
    }
    final currentAtt = current.attachment;
    final sender = (current.senderId != null && _source.nameOf != null) ? _source.nameOf!(current.senderId!) : '';
    final subtitle = _subtitle(current);
    final ownsMessage = widget.actionsMessageId == null || current.messageId == widget.actionsMessageId;
    // Tin chứa ảnh đang xem: ảnh của cả cuộc có mã tin; danh sách cố định (ảnh của một tin) lấy tin [actionsMessageId].
    final originalId = current.messageId ?? (widget.fixedOrder ? widget.actionsMessageId : null);
    final openOriginal = widget.onOpenOriginal;
    final canOpenOriginal = openOriginal != null && originalId != null && originalId.isNotEmpty && (widget.originalAvailable?.call(originalId) ?? true);
    void goOriginal() {
      Navigator.of(context).pop();
      unawaited(openOriginal!(originalId!));
    }

    Future<void> imageMenu() async {
      if (!canOpenOriginal) return;
      final picked = await showModalBottomSheet<String>(
        context: context,
        useSafeArea: true,
        builder: (ctx) => SafeArea(
          child: ListTile(
            key: const Key('galleryOriginalMenu'),
            leading: const Icon(LucideIcons.messageSquareText),
            title: const Text(kChatOpenOriginalLabel),
            onTap: () => Navigator.of(ctx).pop('original'),
          ),
        ),
      );
      if (picked == 'original' && mounted) goOriginal();
    }

    final hasPrevious = _index > 0;
    final hasNext = _index < _items.length - 1;
    final wideActions = MediaQuery.sizeOf(context).width >= 400 && MediaQuery.textScalerOf(context).scale(14) <= 14 * 1.3;
    void setAvatar() {
      Navigator.of(context).pop();
      widget.onSetGroupAvatar!(currentAtt.id);
    }
    // Đang phóng to thì ẩn mũi tên cho ảnh rộng chỗ kéo.
    final showPrevious = !_zoomed && (hasPrevious || (!widget.fixedOrder && _source.hasOlder));
    final showNext = !_zoomed && (hasNext || (!widget.fixedOrder && _source.hasNewer));
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () => _go(-1),
        const SingleActivator(LogicalKeyboardKey.arrowRight): () => _go(1),
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          backgroundColor: Colors.black,
          appBar: AppBar(
            toolbarHeight: scaledExtent(context, kToolbarHeight),
            backgroundColor: Colors.black.withValues(alpha: 0.7),
            foregroundColor: Colors.white,
            elevation: 0,
            leading: IconButton(
              icon: const Icon(LucideIcons.x, color: Colors.white),
              onPressed: () => Navigator.of(context).pop(),
            ),
            title: (sender.isEmpty && subtitle.isEmpty)
                ? null
                : Column(
                    key: const Key('galleryTitle'),
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (sender.isNotEmpty)
                        Text(
                          sender,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: Colors.white),
                        ),
                      if (subtitle.isNotEmpty)
                        Text(
                          subtitle,
                          key: const Key('galleryPosition'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12, color: Colors.white70),
                        ),
                    ],
                  ),
            centerTitle: true,
            actions: [
              if (canOpenOriginal)
                IconButton(
                  key: const Key('galleryOriginal'),
                  tooltip: kChatOpenOriginalLabel,
                  onPressed: goOriginal,
                  icon: const Icon(LucideIcons.messageSquareText, color: Colors.white),
                ),
              if (widget.isGroup && widget.onSetGroupAvatar != null)
                // Màn hẹp / chữ to: chỉ biểu tượng (có chú thích) để tên người gửi và vị trí còn chỗ.
                (wideActions
                    ? TextButton.icon(
                        key: const Key('galleryGroupAvatar'),
                        onPressed: setAvatar,
                        style: TextButton.styleFrom(foregroundColor: Colors.white),
                        icon: BrandSlotIcon.lucide(MobileIconSlots.chatMediaSetGroupAvatar, LucideIcons.circleUser, size: 18),
                        label: const Text('Đặt ảnh nhóm', style: TextStyle(fontSize: 12.5)),
                      )
                    : IconButton(
                        key: const Key('galleryGroupAvatar'),
                        tooltip: 'Đặt ảnh nhóm',
                        onPressed: setAvatar,
                        icon: BrandSlotIcon.lucide(MobileIconSlots.chatMediaSetGroupAvatar, LucideIcons.circleUser, color: Colors.white),
                      )),
              IconButton(
                key: const Key('galleryDownloadTop'),
                tooltip: 'Tải ảnh xuống điện thoại',
                onPressed: _downloading ? null : _saveCurrentImage,
                icon: _downloading
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : BrandSlotIcon.lucide(MobileIconSlots.chatMessageDownload, LucideIcons.download, color: Colors.white),
              ),
            ],
          ),
          // Dải ảnh nhỏ của cả cuộc (bấm để tới ảnh) + thanh thao tác (như Zalo): trả lời, chuyển tiếp tin chứa ảnh, tải, chia sẻ.
          bottomNavigationBar: SafeArea(
            top: false,
            child: Container(
              color: Colors.black.withValues(alpha: 0.7),
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_items.length > 1) _thumbStrip(),
                  // Mỗi nút chia đều bề ngang, chữ cắt "…" khi hẹp / chữ to (320 px, cỡ chữ lớn không tràn).
                  MediaQuery.withClampedTextScaling(
                    maxScaleFactor: 1.3,
                    child: Row(
                      children: [
                        if ((widget.onReplyImage != null || widget.onReply != null) && ownsMessage)
                          Expanded(
                            child: GalleryAction(
                              key: const Key('galleryReply'),
                              slot: MobileIconSlots.chatMessageReply,
                              icon: LucideIcons.reply,
                              label: 'Trả lời',
                              onTap: () {
                                Navigator.of(context).pop();
                                final replyImage = widget.onReplyImage;
                                if (replyImage != null) {
                                  replyImage(currentAtt);
                                } else {
                                  widget.onReply!();
                                }
                              },
                            ),
                          ),
                        if (widget.onForward != null && ownsMessage)
                          Expanded(
                            child: GalleryAction(
                              key: const Key('galleryForward'),
                              slot: MobileIconSlots.chatMessageForward,
                              icon: LucideIcons.forward,
                              label: 'Chuyển tiếp',
                              onTap: () {
                                Navigator.of(context).pop();
                                widget.onForward!();
                              },
                            ),
                          ),
                        Expanded(
                          child: GalleryAction(
                            key: const Key('galleryDownload'),
                            slot: MobileIconSlots.chatMessageDownload,
                            icon: LucideIcons.download,
                            label: 'Tải xuống',
                            onTap: _downloading ? null : _saveCurrentImage,
                          ),
                        ),
                        Expanded(
                          child: GalleryAction(
                            key: const Key('galleryShare'),
                            slot: MobileIconSlots.chatShareOut,
                            icon: LucideIcons.share,
                            label: 'Chia sẻ',
                            onTap: _downloading ? null : _shareCurrentImage,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          body: Stack(
            children: [
              PageView.builder(
                controller: _page,
                physics: _zoomed ? const NeverScrollableScrollPhysics() : const PageScrollPhysics(),
                itemCount: _items.length,
                onPageChanged: _onPageChanged,
                itemBuilder: (_, index) {
                  final att = _items[index].attachment;
                  final url = _urls[att.id];
                  if (url == null || url.isEmpty) {
                    return const Center(child: CircularProgressIndicator(color: Colors.white));
                  }
                  // Nhấn giữ ảnh: "Xem tin nhắn gốc" (như Zalo).
                  return GestureDetector(
                    key: ValueKey('galleryPress-${att.id}'),
                    onLongPress: canOpenOriginal && index == _index ? imageMenu : null,
                    child: GalleryZoomableImage(
                      key: ValueKey('gallery-${att.id}'),
                      url: url,
                      onZoomChanged: index == _index ? _onZoomChanged : null,
                      errorBuilder: (_, _, _) => _BrokenImage(canRetry: !_retried.contains(att.id), onRetry: () => _retry(att)),
                    ),
                  );
                },
              ),
              if (showPrevious)
                Positioned(
                  left: 6,
                  top: 0,
                  bottom: 0,
                  child: Center(
                    child: _GalleryArrow(
                      key: const Key('galleryPrevious'),
                      icon: LucideIcons.chevronLeft,
                      tooltip: 'Ảnh trước',
                      loading: !hasPrevious && _source.loadingOlder,
                      onTap: hasPrevious ? () => _go(-1) : null,
                    ),
                  ),
                ),
              if (showNext)
                Positioned(
                  right: 6,
                  top: 0,
                  bottom: 0,
                  child: Center(
                    child: _GalleryArrow(
                      key: const Key('galleryNext'),
                      icon: LucideIcons.chevronRight,
                      tooltip: 'Ảnh sau',
                      loading: !hasNext && _source.loadingNewer,
                      onTap: hasNext ? () => _go(1) : null,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "3 / 12", thêm "+" khi còn ảnh chưa nạp (tổng chưa biết hết).
String chatGalleryPosition(int index, int count, bool more) => '${index + 1} / $count${more ? '+' : ''}';

/// Ngày giờ gửi gọn: `15/12/2026 11:15` (giờ máy); rỗng khi không đọc được.
String chatGalleryTimeLabel(String? iso) {
  final date = DateTime.tryParse(iso ?? '')?.toLocal();
  if (date == null) return '';
  String two(int v) => v.toString().padLeft(2, '0');
  return '${two(date.day)}/${two(date.month)}/${date.year} ${two(date.hour)}:${two(date.minute)}';
}

/// Mũi tên Ảnh trước/sau: nút tròn mờ hai bên ảnh; cỡ theo cỡ chữ của người dùng; đang nạp thêm ảnh thì hiện vòng quay.
class _GalleryArrow extends StatelessWidget {
  const _GalleryArrow({super.key, required this.icon, required this.tooltip, required this.onTap, this.loading = false});

  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final size = scaledExtent(context, 44);
    return Semantics(
      button: true,
      label: tooltip,
      child: Material(
        color: Colors.black.withValues(alpha: 0.45),
        shape: const CircleBorder(side: BorderSide(color: Colors.white30)),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: size,
            height: size,
            child: Center(
              child: loading
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : Icon(icon, color: onTap == null ? Colors.white38 : Colors.white, size: scaledExtent(context, 28)),
            ),
          ),
        ),
      ),
    );
  }
}

class _BrokenImage extends StatelessWidget {
  const _BrokenImage({required this.canRetry, required this.onRetry});

  final bool canRetry;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(LucideIcons.imageOff, color: Colors.white54, size: 48),
        if (canRetry)
          TextButton(
            key: const Key('galleryRetry'),
            onPressed: onRetry,
            style: TextButton.styleFrom(foregroundColor: Colors.white),
            child: const Text('Thử lại'),
          ),
      ],
    );
  }
}

/// Nút có chữ ở thanh dưới của màn xem ảnh.
class GalleryAction extends StatelessWidget {
  const GalleryAction({super.key, required this.icon, required this.label, required this.onTap, this.slot});

  final IconData icon;

  /// Vị trí icon (MobileIconSlots) của nút; web gán icon thì vẽ icon web thay [icon].
  final String? slot;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            BrandSlotIcon.lucide(slot, icon, color: onTap == null ? Colors.white38 : Colors.white, size: 22),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(color: onTap == null ? Colors.white38 : Colors.white, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}


/// Hệ số phóng tối đa của ảnh trong trình xem.
const double kGalleryMaxZoom = kZoomableImageMaxScale;

/// Hệ số phóng khi bấm đúp để phóng.
const double kGalleryDoubleTapZoom = kZoomableImageDoubleTapScale;

/// Coi là "đang phóng to" khi hệ số vượt ngưỡng này (tránh nhấp nháy do sai số khi thu về 1x).
const double kGalleryZoomedThreshold = kZoomableImageZoomedThreshold;

/// Ma trận phóng [scale] lần quanh điểm [focal] (toạ độ trong khung xem): giữ điểm đó đứng yên. Chỉ gồm phóng + tịnh tiến.
Matrix4 galleryZoomMatrix(double scale, Offset focal) => zoomableImageMatrix(scale, focal);

/// Hệ số phóng hiện tại của một ma trận (phóng đều).
double galleryScaleOf(Matrix4 m) => zoomableImageScaleOf(m);

/// Một ảnh trong trình xem: chụm hai ngón để phóng, KÉO để xem phần khác khi đã phóng, bấm đúp để phóng/thu. Báo [onZoomChanged] để màn cha
/// khoá vuốt chuyển trang khi đang phóng (nếu không, kéo ngang sẽ chuyển sang ảnh khác thay vì kéo ảnh).
class GalleryZoomableImage extends StatelessWidget {
  const GalleryZoomableImage({super.key, required this.url, required this.errorBuilder, this.onZoomChanged});

  final String url;
  final ImageErrorWidgetBuilder errorBuilder;
  final ValueChanged<bool>? onZoomChanged;

  @override
  Widget build(BuildContext context) {
    return ZoomableImage(
      onZoomChanged: onZoomChanged,
      child: Image.network(url, fit: BoxFit.contain, errorBuilder: errorBuilder),
    );
  }
}
