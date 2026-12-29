import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../data/models/chat_models.dart';
import '../../../data/services/chat_service.dart';

/// Số ảnh mỗi lần nạp thêm từ máy chủ.
const int kChatGalleryPageSize = 30;

/// Còn chừng này ảnh nữa tới đầu/cuối danh sách đã có thì nạp trước.
const int kChatGalleryPrefetch = 3;

/// Một ảnh của thư viện ảnh trong cuộc trò chuyện. [key] duy nhất: `<mã tin>:<chỉ số tệp trong tin>`.
class ChatGalleryImage {
  final String key;
  final ChatAttachment attachment;
  final String? messageId;
  final String? senderId;
  final String? createdAt;

  const ChatGalleryImage({required this.key, required this.attachment, this.messageId, this.senderId, this.createdAt});
}

/// Mục chia sẻ thành ảnh của thư viện; video và tệp khác bị bỏ.
List<ChatGalleryImage> chatGalleryImagesOf(Iterable<ChatSharedItem> items) => [
  for (final item in items)
    if (item.attachment != null && item.attachment!.isImage && !item.isVideo)
      ChatGalleryImage(
        key: item.key,
        attachment: item.attachment!,
        messageId: item.messageId,
        senderId: item.senderId,
        createdAt: item.createdAt,
      ),
];

/// Ảnh của các tin đã tải (chat công việc): mỗi tin theo thứ tự tệp, bỏ tin đã xoá.
List<ChatGalleryImage> chatGalleryImagesOfMessages(Iterable<ChatMessage> messages) => [
  for (final m in messages)
    if (!m.isDeleted)
      for (var i = 0; i < m.attachments.length; i++)
        if (m.attachments[i].isImage)
          ChatGalleryImage(
            key: '${m.id}:$i',
            attachment: m.attachments[i],
            messageId: m.id,
            senderId: m.senderId,
            createdAt: m.createdAt,
          ),
];

({String messageId, int index}) _keyParts(String key) {
  final cut = key.lastIndexOf(':');
  if (cut < 0) return (messageId: key, index: 0);
  return (messageId: key.substring(0, cut), index: int.tryParse(key.substring(cut + 1)) ?? 0);
}

/// Thứ tự thời gian (cũ đến mới): giờ gửi, rồi mã tin (như máy chủ), rồi chỉ số tệp trong tin.
int chatGalleryCompare(ChatGalleryImage a, ChatGalleryImage b) {
  final at = DateTime.tryParse(a.createdAt ?? '')?.millisecondsSinceEpoch ?? 0;
  final bt = DateTime.tryParse(b.createdAt ?? '')?.millisecondsSinceEpoch ?? 0;
  if (at != bt) return at.compareTo(bt);
  final pa = _keyParts(a.key), pb = _keyParts(b.key);
  if (pa.messageId != pb.messageId) return pa.messageId.compareTo(pb.messageId);
  return pa.index.compareTo(pb.index);
}

/// Gộp ảnh mới nạp vào danh sách: bỏ trùng theo tệp, sắp lại theo thời gian. Không có gì mới thì trả lại đúng danh sách cũ.
List<ChatGalleryImage> chatGalleryMerge(List<ChatGalleryImage> current, List<ChatGalleryImage> incoming) {
  final known = {for (final i in current) i.attachment.id};
  final fresh = <ChatGalleryImage>[];
  for (final i in incoming) {
    if (known.add(i.attachment.id)) fresh.add(i);
  }
  if (fresh.isEmpty) return current;
  return [...current, ...fresh]..sort(chatGalleryCompare);
}

/// Bước tiếp theo của một trang: trang đầy thì bỏ phần tin cuối (có thể bị cắt giữa chừng) và quay lại đầu tin đó (`<mã tin>:-1`),
/// để mỗi tin được nạp trọn và thứ tự không bị xen kẽ. `cursor` null là đã hết.
({List<ChatSharedItem> items, String? cursor}) chatGalleryPageStep(ChatSharedPage page, {required bool forward}) {
  if (!page.hasMore) return (items: page.items, cursor: null);
  final last = page.items.isEmpty ? null : page.items.last;
  if (last != null) {
    final kept = page.items.where((i) => i.messageId != last.messageId).toList();
    if (kept.isNotEmpty) return (items: kept, cursor: '${last.messageId}:-1');
  }
  return (items: page.items, cursor: forward ? page.nextAfter : page.nextBefore);
}

/// Nạp một trang ảnh/video của cuộc trò chuyện (`GET .../shared?kind=media`); `null` là lỗi.
typedef ChatGalleryPageLoader = Future<ChatSharedPage?> Function({String? before, String? after, required int limit});

/// Nguồn ảnh của màn xem ảnh: các ảnh theo thứ tự thời gian (cũ đến mới), nạp thêm khi tới đầu/cuối. Ảnh "trước" là ảnh cũ hơn.
abstract class ChatImageGallerySource extends ChangeNotifier {
  ChatImageGallerySource({this.nameOf});

  /// Tên người gửi hiện ở màn xem ảnh (bỏ trống thì chỉ hiện giờ gửi).
  final String Function(String userId)? nameOf;

  List<ChatGalleryImage> get items;
  bool get hasOlder;
  bool get hasNewer;
  bool get loadingOlder;
  bool get loadingNewer;
  void loadOlder();
  void loadNewer();
}

/// Ảnh của cả cuộc trò chuyện chat nội bộ: bắt đầu từ [seed] (ảnh đang mở và ảnh cùng tin) rồi nạp dần hai phía bằng mục Ảnh/Video
/// của hội thoại. Lỗi nạp thì dừng ở phần đã có (mở lại màn xem để thử lại).
class ChatConversationGallery extends ChatImageGallerySource {
  ChatConversationGallery({required this.conversationId, required List<ChatGalleryImage> seed, ChatGalleryPageLoader? loader, super.nameOf})
    : _loader = loader ?? _defaultLoader(conversationId),
      _items = ([...seed]..sort(chatGalleryCompare)) {
    final first = _items.isEmpty ? null : _keyParts(_items.first.key).messageId;
    // Mốc theo CẢ TIN (`-1` = trước mục đầu của tin) để không sót ảnh cùng tin ở phía còn lại.
    _olderCursor = first == null ? null : '$first:-1';
    _newerCursor = _items.isEmpty ? null : _items.last.key;
  }

  final String conversationId;
  final ChatGalleryPageLoader _loader;
  List<ChatGalleryImage> _items;
  String? _olderCursor;
  String? _newerCursor;
  bool _loadingOlder = false;
  bool _loadingNewer = false;
  bool _disposed = false;

  static ChatGalleryPageLoader _defaultLoader(String conversationId) =>
      ({String? before, String? after, required int limit}) => ChatService().getShared(conversationId, 'media', before: before, after: after, limit: limit);

  @override
  List<ChatGalleryImage> get items => _items;
  @override
  bool get hasOlder => _olderCursor != null;
  @override
  bool get hasNewer => _newerCursor != null;
  @override
  bool get loadingOlder => _loadingOlder;
  @override
  bool get loadingNewer => _loadingNewer;
  @override
  void loadOlder() => _load(forward: false);
  @override
  void loadNewer() => _load(forward: true);

  Future<void> _load({required bool forward}) async {
    final cursor = forward ? _newerCursor : _olderCursor;
    if (cursor == null || (forward ? _loadingNewer : _loadingOlder)) return;
    if (forward) {
      _loadingNewer = true;
    } else {
      _loadingOlder = true;
    }
    notifyListeners();
    ChatSharedPage? page;
    try {
      page = await _loader(before: forward ? null : cursor, after: forward ? cursor : null, limit: kChatGalleryPageSize);
    } catch (_) {
      page = null;
    }
    if (_disposed) return;
    if (page == null) {
      // Dừng ở phần đã có: không tự thử lại vô hạn khi máy chủ lỗi.
      if (forward) {
        _newerCursor = null;
        _loadingNewer = false;
      } else {
        _olderCursor = null;
        _loadingOlder = false;
      }
    } else {
      final step = chatGalleryPageStep(page, forward: forward);
      _items = chatGalleryMerge(_items, chatGalleryImagesOf(step.items));
      // Mốc không tiến thêm (máy chủ trả lặp): dừng, không quay vòng mãi.
      final next = step.cursor == cursor ? null : step.cursor;
      if (forward) {
        _newerCursor = next;
        _loadingNewer = false;
      } else {
        _olderCursor = next;
        _loadingOlder = false;
      }
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// Ảnh có sẵn trong danh sách (chat công việc: ảnh của các tin đã tải; hoặc một tin): không gọi máy chủ. [olderLoader] (nếu có)
/// tải thêm tin cũ rồi trả danh sách ảnh đầy đủ mới và còn tin cũ nữa không (null là lỗi, màn xem dừng ở phần đã có);
/// không truyền là không có tin cũ hơn.
class ChatLoadedGallery extends ChatImageGallerySource {
  ChatLoadedGallery({
    required List<ChatGalleryImage> images,
    Future<({List<ChatGalleryImage> images, bool hasMore})?> Function()? olderLoader,
    bool keepOrder = false,
    super.nameOf,
  })
    : _items = keepOrder ? [...images] : ([...images]..sort(chatGalleryCompare)),
      _olderLoader = olderLoader;

  List<ChatGalleryImage> _items;
  final Future<({List<ChatGalleryImage> images, bool hasMore})?> Function()? _olderLoader;
  bool _hasOlder = true;
  bool _loadingOlder = false;
  bool _disposed = false;

  @override
  List<ChatGalleryImage> get items => _items;
  @override
  bool get hasOlder => _olderLoader != null && _hasOlder;
  @override
  bool get hasNewer => false;
  @override
  bool get loadingOlder => _loadingOlder;
  @override
  bool get loadingNewer => false;
  @override
  void loadNewer() {}

  @override
  void loadOlder() => unawaited(_loadOlder());

  Future<void> _loadOlder() async {
    final loader = _olderLoader;
    if (loader == null || !_hasOlder || _loadingOlder) return;
    _loadingOlder = true;
    notifyListeners();
    ({List<ChatGalleryImage> images, bool hasMore})? result;
    try {
      result = await loader();
    } catch (_) {
      result = null;
    }
    if (_disposed) return;
    if (result == null) {
      _hasOlder = false;
    } else {
      _items = chatGalleryMerge(_items, result.images);
      _hasOlder = result.hasMore;
    }
    _loadingOlder = false;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// Như [chatGalleryCompare] rồi theo mã tệp: thứ tự luôn xác định (ảnh nạp từ máy chủ không có chỉ số tệp trong tin).
int chatGalleryCompareStable(ChatGalleryImage a, ChatGalleryImage b) {
  final c = chatGalleryCompare(a, b);
  return c != 0 ? c : a.attachment.id.compareTo(b.attachment.id);
}

/// Khoá theo mã tin (`<mã tin>:<mã tệp>`) cho ảnh có khoá riêng của máy chủ (vd. khoá = mã tệp), để xếp đúng tin.
ChatGalleryImage _keyedByMessage(ChatGalleryImage i) {
  final mid = i.messageId;
  if (mid == null || mid.isEmpty || i.key.startsWith('$mid:')) return i;
  return ChatGalleryImage(key: '$mid:${i.attachment.id}', attachment: i.attachment, messageId: mid, senderId: i.senderId, createdAt: i.createdAt);
}

/// Gộp [incoming] vào [current] (bỏ trùng theo tệp), xếp theo [chatGalleryCompareStable]. Không có gì mới thì trả lại đúng danh sách cũ.
List<ChatGalleryImage> chatGalleryMergeStable(List<ChatGalleryImage> current, Iterable<ChatGalleryImage> incoming) {
  final known = {for (final i in current) i.attachment.id};
  final fresh = <ChatGalleryImage>[];
  for (final i in incoming) {
    if (known.add(i.attachment.id)) fresh.add(_keyedByMessage(i));
  }
  if (fresh.isEmpty) return current;
  return [...current, ...fresh]..sort(chatGalleryCompareStable);
}

/// Nạp một trang ảnh/video cũ hơn mốc [before] (mới → cũ); `null` là lỗi.
typedef ChatOlderGalleryPageLoader = Future<ChatSharedPage?> Function({String? before, required int limit});

/// Ảnh của cả cuộc khi máy chủ chỉ nạp LÙI (mới → cũ, mốc `before` do máy chủ trả, không có `after`), như mục Ảnh/Video của kênh khách
/// ERP Connect: bắt đầu từ [seed] — phần ảnh MỚI NHẤT đã có (ảnh của các tin đã tải, hoặc ảnh kho lưu trữ đã nạp) — rồi nạp lùi từ
/// [olderCursor] (null = không còn ảnh cũ hơn). Lỗi nạp thì dừng ở phần đã có.
class ChatOlderPagedGallery extends ChatImageGallerySource {
  ChatOlderPagedGallery({required List<ChatGalleryImage> seed, required this.loader, String? olderCursor, super.nameOf})
    : _items = chatGalleryMergeStable(const [], seed),
      _cursor = olderCursor;

  final ChatOlderGalleryPageLoader loader;
  List<ChatGalleryImage> _items;
  String? _cursor;
  bool _loading = false;
  bool _disposed = false;

  @override
  List<ChatGalleryImage> get items => _items;
  @override
  bool get hasOlder => _cursor != null;
  @override
  bool get hasNewer => false;
  @override
  bool get loadingOlder => _loading;
  @override
  bool get loadingNewer => false;
  @override
  void loadNewer() {}
  @override
  void loadOlder() => unawaited(_loadOlder());

  Future<void> _loadOlder() async {
    final cursor = _cursor;
    if (cursor == null || _loading) return;
    _loading = true;
    notifyListeners();
    ChatSharedPage? page;
    try {
      page = await loader(before: cursor, limit: kChatGalleryPageSize);
    } catch (_) {
      page = null;
    }
    if (_disposed) return;
    if (page == null) {
      _cursor = null;
    } else {
      _items = chatGalleryMergeStable(_items, chatGalleryImagesOf(page.items));
      final next = page.hasMore ? page.nextBefore : null;
      // Mốc không tiến thêm (máy chủ trả lặp): dừng, không quay vòng mãi.
      _cursor = next == cursor ? null : next;
    }
    _loading = false;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
