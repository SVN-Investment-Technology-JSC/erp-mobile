import '../thread/chat_thread_control.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../data/models/chat_models.dart';
import '../../data/services/chat_service.dart';
import 'package:provider/provider.dart';
import '../providers/chat_provider.dart';
import '../thread/chat_thread_parts.dart' show chatSenderName;
import '../widgets/components/chat_attachment_widgets.dart';
import '../widgets/components/chat_image_gallery_source.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

/// Nạp một trang mục chia sẻ theo loại (`media`, `file`, `link`); `null` là lỗi. Bỏ trống thì dùng API chat nội bộ.
typedef ChatSharedPageLoader = Future<ChatSharedPage?> Function(String kind, {String? before, String? after, required int limit});

/// Màn hình Kho lưu trữ chung phong cách Messenger:
/// - Thanh tab đáy 3 mục: File phương tiện | File | Liên kết
/// - Lưới 4 cột tràn viền cho ảnh/video + xem toàn màn hình + đặt ảnh nhóm
class ChatSharedMediaScreen extends StatefulWidget {
  final String conversationId;
  final bool isGroup;
  final ValueChanged<String>? onSetGroupAvatar;

  /// Thẻ mở đầu: 0 Ảnh/Video, 1 File, 2 Link.
  final int initialTab;

  /// Nguồn khác chat nội bộ (chat khách ERP Connect): nạp trang, xin URL xem/tải tệp và tên người gửi qua API của nguồn đó.
  final ChatSharedPageLoader? pageLoader;

  /// Nguồn chỉ nạp LÙI (mới → cũ, mốc `before` do máy chủ trả, không có `after`: kênh khách): màn xem ảnh bắt đầu từ các ảnh kho đã nạp
  /// rồi nạp lùi.
  final bool backwardOnly;
  final ChatAttachmentUrlLoader? urlLoader;
  final ChatAttachmentUrlLoader? downloadUrlLoader;
  final String Function(String userId)? nameOf;

  /// "Xem tin nhắn gốc" (nhấn giữ một mục, nút ở màn xem ảnh / tệp): nhảy tới tin trong khung chat. Vắng thì tìm khung chat đang mở của hội thoại
  /// ([ChatThreadControl.of]); không có khung chat nào thì không hiện mục này.
  final ChatOpenOriginal? onOpenOriginal;

  const ChatSharedMediaScreen({
    super.key,
    required this.conversationId,
    this.isGroup = false,
    this.onSetGroupAvatar,
    this.initialTab = 0,
    this.pageLoader,
    this.backwardOnly = false,
    this.urlLoader,
    this.downloadUrlLoader,
    this.nameOf,
    this.onOpenOriginal,
  });

  @override
  State<ChatSharedMediaScreen> createState() => _ChatSharedMediaScreenState();
}

class _ChatSharedMediaScreenState extends State<ChatSharedMediaScreen> {
  /// Nhảy tới tin chứa mục (khung chat đang mở của hội thoại); null khi không có khung chat.
  ChatOpenOriginal? get _openOriginal {
    final given = widget.onOpenOriginal;
    if (given != null) return given;
    final control = ChatThreadControl.of(widget.conversationId);
    return control?.jumpTo;
  }

  /// Nhấn giữ một ảnh / tệp / liên kết: "Xem tin nhắn gốc" (như Zalo; web chuột phải).
  Future<void> _itemMenu(ChatSharedItem item) async {
    final open = _openOriginal;
    if (open == null || item.messageId.isEmpty) return;
    final picked = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      builder: (ctx) => SafeArea(
        child: ListTile(
          key: const Key('sharedOriginalMenu'),
          leading: const Icon(LucideIcons.messageSquareText),
          title: const Text(kChatOpenOriginalLabel),
          onTap: () => Navigator.of(ctx).pop('original'),
        ),
      ),
    );
    if (picked == 'original') await open(item.messageId);
  }

  VoidCallback? _originalOf(ChatSharedItem item) {
    final open = _openOriginal;
    if (open == null || item.messageId.isEmpty) return null;
    return () => open(item.messageId);
  }

  final ChatService _chatService = ChatService();
  final ScrollController _scrollController = ScrollController();

  int _tabIndex = 0; // 0: media, 1: file, 2: link
  static const _kinds = ['media', 'file', 'link'];
  static const _titles = ['File phương tiện', 'File', 'Liên kết'];

  final Map<String, List<ChatSharedItem>> _itemsByKind = {};
  final Map<String, String?> _nextBeforeByKind = {};
  final Map<String, bool> _hasMoreByKind = {};
  final Set<String> _loadingKinds = {};

  String get _currentKind => _kinds[_tabIndex];

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _tabIndex = widget.initialTab.clamp(0, 2);
    _loadKind(_kinds[_tabIndex]);
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    if (_scrollController.position.pixels >= _scrollController.position.maxScrollExtent - 200) {
      if (_hasMoreByKind[_currentKind] == true && !_loadingKinds.contains(_currentKind)) {
        _loadKind(_currentKind, loadMore: true);
      }
    }
  }

  Future<void> _loadKind(String kind, {bool loadMore = false}) async {
    if (_loadingKinds.contains(kind)) return;
    if (!loadMore && _itemsByKind.containsKey(kind)) return;
    setState(() => _loadingKinds.add(kind));
    final before = loadMore ? _nextBeforeByKind[kind] : null;
    final loader = widget.pageLoader;
    ChatSharedPage? page;
    try {
      page = loader != null
          ? await loader(kind, before: before, limit: 32)
          : await _chatService.getShared(widget.conversationId, kind, before: before, limit: 32);
    } catch (_) {
      page = null;
    }
    page ??= ChatSharedPage(items: const [], hasMore: false);
    if (!mounted) return;
    setState(() {
      _loadingKinds.remove(kind);
      final list = loadMore ? List<ChatSharedItem>.from(_itemsByKind[kind] ?? const []) : <ChatSharedItem>[];
      list.addAll(page!.items);
      _itemsByKind[kind] = list;
      _nextBeforeByKind[kind] = page.nextBefore;
      _hasMoreByKind[kind] = page.hasMore;
    });
  }

  @override
  Widget build(BuildContext context) {
    final items = _itemsByKind[_currentKind] ?? const <ChatSharedItem>[];
    final isLoading = _loadingKinds.contains(_currentKind);

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: WebPalette.neutral900,
        elevation: 0,
        scrolledUnderElevation: 0.5,
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(LucideIcons.chevronLeft, size: 19),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          _titles[_tabIndex],
          style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700, color: WebPalette.neutral900),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: WebPalette.neutral100),
        ),
      ),
      body: isLoading && items.isEmpty
          ? const Center(child: CircularProgressIndicator(strokeWidth: 2.2))
          : items.isEmpty
          ? _buildEmptyState()
          : _tabIndex == 0
          ? _buildMediaGrid(items, isLoading)
          : _tabIndex == 1
          ? _buildFileList(items, isLoading)
          : _buildLinkList(items, isLoading),
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(top: BorderSide(color: WebPalette.neutral200)),
        ),
        child: BottomNavigationBar(
          currentIndex: _tabIndex,
          onTap: (idx) {
            setState(() => _tabIndex = idx);
            _loadKind(_kinds[idx]);
          },
          backgroundColor: Colors.white,
          elevation: 0,
          selectedItemColor: WebPalette.info500,
          unselectedItemColor: WebPalette.neutral500,
          selectedFontSize: 11.5,
          unselectedFontSize: 11.5,
          selectedLabelStyle: const TextStyle(fontWeight: FontWeight.w600),
          items: [
            BottomNavigationBarItem(
              icon: BrandSlotIcon.lucide(MobileIconSlots.chatMediaPhotos, LucideIcons.images),
              activeIcon: BrandSlotIcon.lucide(MobileIconSlots.chatMediaPhotos, LucideIcons.images),
              label: 'File phương tiện',
            ),
            BottomNavigationBarItem(
              icon: BrandSlotIcon.lucide(MobileIconSlots.chatMediaFiles, LucideIcons.fileText),
              activeIcon: BrandSlotIcon.lucide(MobileIconSlots.chatMediaFiles, LucideIcons.fileText),
              label: 'File',
            ),
            BottomNavigationBarItem(
              icon: BrandSlotIcon.lucide(MobileIconSlots.chatMediaLinks, LucideIcons.link2),
              activeIcon: BrandSlotIcon.lucide(MobileIconSlots.chatMediaLinks, LucideIcons.link2),
              label: 'Liên kết',
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    final icon = _tabIndex == 0
        ? LucideIcons.images
        : (_tabIndex == 1 ? LucideIcons.folderOpen : LucideIcons.unlink);
    final label = _tabIndex == 0
        ? 'Chưa có ảnh hoặc video nào được chia sẻ'
        : (_tabIndex == 1 ? 'Chưa có tệp nào được chia sẻ' : 'Chưa có liên kết nào được chia sẻ');
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: const BoxDecoration(color: WebPalette.neutral100, shape: BoxShape.circle),
            child: Icon(icon, size: 28, color: WebPalette.neutral400),
          ),
          const SizedBox(height: 12),
          Text(label, style: const TextStyle(fontSize: 13.5, color: WebPalette.neutral500)),
        ],
      ),
    );
  }

  Widget _buildMediaGrid(List<ChatSharedItem> items, bool isLoadingMore) {
    final mediaItems = items.where((it) => it.attachment != null).toList();
    return CustomScrollView(
      controller: _scrollController,
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.all(2),
          sliver: SliverGrid(
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 4,
              crossAxisSpacing: 2,
              mainAxisSpacing: 2,
              childAspectRatio: 1,
            ),
            delegate: SliverChildBuilderDelegate((context, index) {
              final it = mediaItems[index];
              return _SharedMediaGridTile(
                key: Key('sharedMedia_${it.key}'),
                attachment: it.attachment!,
                isVideo: it.isVideo,
                urlLoader: widget.urlLoader,
                onLongPress: _openOriginal == null ? null : () => _itemMenu(it),
                onTap: () {
                  if (it.isVideo) {
                    // Phát ngay trong app (trước đây đá ra trình duyệt ngoài).
                    previewChatAttachment(context, it.attachment!, urlLoader: widget.urlLoader, downloadUrlLoader: widget.downloadUrlLoader, onOpenOriginal: _originalOf(it));
                  } else {
                    // Ảnh trước/sau của cả cuộc trò chuyện: xuất phát từ ảnh vừa bấm, nạp thêm hai phía khi tới biên. Nguồn khác chat
                    // nội bộ nạp ảnh bằng chính trang mục chia sẻ của nguồn đó.
                    final loader = widget.pageLoader;
                    final nameOf = widget.nameOf ?? _providerNameOf(context);
                    showChatImageGallery(
                      context,
                      source: widget.backwardOnly && loader != null
                          ? ChatOlderPagedGallery(
                              seed: chatGalleryImagesOf(mediaItems),
                              olderCursor: (_hasMoreByKind['media'] ?? false) ? _nextBeforeByKind['media'] : null,
                              loader: ({String? before, required int limit}) => loader('media', before: before, limit: limit),
                              nameOf: nameOf,
                            )
                          : ChatConversationGallery(
                              conversationId: widget.conversationId,
                              seed: chatGalleryImagesOf([it]),
                              loader: loader == null ? null : ({String? before, String? after, required int limit}) => loader('media', before: before, after: after, limit: limit),
                              nameOf: nameOf,
                            ),
                      initialId: it.attachment!.id,
                      isGroup: widget.isGroup,
                      onSetGroupAvatar: widget.onSetGroupAvatar,
                      urlLoader: widget.urlLoader,
                      downloadUrlLoader: widget.downloadUrlLoader,
                      onOpenOriginal: _openOriginal,
                    );
                  }
                },
              );
            }, childCount: mediaItems.length),
          ),
        ),
        if (isLoadingMore)
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))),
            ),
          ),
      ],
    );
  }

  /// Tên người gửi theo danh bạ chat nội bộ (không có `ChatProvider`, vd. app khách, thì chỉ hiện giờ gửi).
  static String Function(String userId)? _providerNameOf(BuildContext context) {
    final provider = Provider.of<ChatProvider?>(context, listen: false);
    if (provider == null) return null;
    final people = provider.people;
    return (id) => chatSenderName(id, people);
  }

  Widget _buildFileList(List<ChatSharedItem> items, bool isLoadingMore) {
    final fileItems = items.where((it) => it.attachment != null).toList();
    return ListView.separated(
      controller: _scrollController,
      padding: const EdgeInsets.symmetric(vertical: 8),
      itemCount: fileItems.length + (isLoadingMore ? 1 : 0),
      separatorBuilder: (_, _) => const Divider(height: 1, indent: 64, color: WebPalette.neutral100),
      itemBuilder: (context, index) {
        if (index == fileItems.length) {
          return const Padding(
            padding: EdgeInsets.all(16),
            child: Center(child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))),
          );
        }
        final item = fileItems[index];
        final att = item.attachment!;
        return ListTile(
          key: Key('sharedFile_${item.key}'),
          onLongPress: _openOriginal == null ? null : () => _itemMenu(item),
          leading: Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(color: WebPalette.neutral100Xeff6ff, borderRadius: BorderRadius.circular(10)),
            child: const Icon(LucideIcons.file, color: WebPalette.info500, size: 22),
          ),
          title: Text(
            att.fileName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: WebPalette.neutral900),
          ),
          subtitle: Text(
            formatChatFileSize(att.sizeBytes),
            style: const TextStyle(fontSize: 12, color: WebPalette.neutral500),
          ),
          trailing: IconButton(
            icon: BrandSlotIcon.lucide(MobileIconSlots.chatMessageDownload, LucideIcons.download, size: 20, color: WebPalette.neutral500),
            tooltip: 'Tải về',
            onPressed: () => downloadAndShareChatAttachment(context, att, urlLoader: widget.urlLoader, downloadUrlLoader: widget.downloadUrlLoader),
          ),
          onTap: () => previewChatAttachment(context, att, urlLoader: widget.urlLoader, downloadUrlLoader: widget.downloadUrlLoader, onOpenOriginal: _originalOf(item)),
        );
      },
    );
  }

  Widget _buildLinkList(List<ChatSharedItem> items, bool isLoadingMore) {
    final linkItems = items.where((it) => it.url != null && it.url!.isNotEmpty).toList();
    return ListView.separated(
      controller: _scrollController,
      padding: const EdgeInsets.symmetric(vertical: 8),
      itemCount: linkItems.length + (isLoadingMore ? 1 : 0),
      separatorBuilder: (_, _) => const Divider(height: 1, indent: 64, color: WebPalette.neutral100),
      itemBuilder: (context, index) {
        if (index == linkItems.length) {
          return const Padding(
            padding: EdgeInsets.all(16),
            child: Center(child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))),
          );
        }
        final item = linkItems[index];
        final url = item.url!;
        return ListTile(
          key: Key('sharedLink_${item.key}'),
          onLongPress: _openOriginal == null ? null : () => _itemMenu(item),
          leading: Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(color: WebPalette.neutral100, borderRadius: BorderRadius.circular(10)),
            child: BrandSlotIcon.lucide(MobileIconSlots.chatMediaLinks, LucideIcons.link2, color: WebPalette.info500, size: 22),
          ),
          title: Text(
            url,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500, color: WebPalette.info500),
          ),
          trailing: BrandSlotIcon.lucide(MobileIconSlots.chatMediaOpenLink, LucideIcons.externalLink, size: 18, color: WebPalette.neutral400),
          onTap: () => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication),
        );
      },
    );
  }
}

class _SharedMediaGridTile extends StatefulWidget {
  final ChatAttachment attachment;
  final bool isVideo;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final ChatAttachmentUrlLoader? urlLoader;

  const _SharedMediaGridTile({super.key, required this.attachment, required this.isVideo, required this.onTap, this.onLongPress, this.urlLoader});

  @override
  State<_SharedMediaGridTile> createState() => _SharedMediaGridTileState();
}

class _SharedMediaGridTileState extends State<_SharedMediaGridTile> {
  String? _url;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    String? url;
    try {
      url = widget.urlLoader != null ? await widget.urlLoader!(widget.attachment) : await ChatService().getAttachmentUrl(widget.attachment.id);
    } catch (_) {
      url = null;
    }
    if (mounted) setState(() => _url = url);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: widget.onTap,
      onLongPress: widget.onLongPress,
      child: Container(
        color: WebPalette.neutral100,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (_url != null && _url!.isNotEmpty && !widget.isVideo)
              Image.network(
                _url!,
                fit: BoxFit.cover,
                cacheWidth: 320,
                errorBuilder: (_, _, _) => const Icon(LucideIcons.imageOff, color: WebPalette.neutral400),
              )
            else if (widget.isVideo)
              const Center(child: Icon(LucideIcons.circlePlay, size: 32, color: WebPalette.neutral600))
            else
              const SizedBox.shrink(),
          ],
        ),
      ),
    );
  }
}
