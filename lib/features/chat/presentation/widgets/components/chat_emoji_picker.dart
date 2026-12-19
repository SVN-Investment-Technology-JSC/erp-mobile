import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart' show FrameRate;

import '../../../data/services/chat_sticker_store.dart';
import '../../../domain/chat_emoji_logic.dart';
import '../../../domain/chat_sticker_logic.dart';
import 'chat_sticker_widgets.dart';

export '../../../domain/chat_emoji_logic.dart' show kChatEmojiRecentLimit, rememberEmojiIn;
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';

/// Chèn [insert] vào [value] tại vị trí con trỏ (thay vùng đang chọn), con trỏ đứng sau phần vừa chèn.
TextEditingValue insertAtCursor(TextEditingValue value, String insert) {
  final text = value.text;
  final sel = value.selection;
  final start = sel.isValid ? sel.start.clamp(0, text.length) : text.length;
  final end = sel.isValid ? sel.end.clamp(0, text.length) : text.length;
  final next = text.replaceRange(start, end, insert);
  return TextEditingValue(text: next, selection: TextSelection.collapsed(offset: start + insert.length));
}

const Color _ink = WebPalette.neutral900;
const Color _muted = WebPalette.neutral500;
const Color _accent = WebPalette.info500;
const Color _line = WebPalette.neutral200;

/// Tông da: 0 = mặc định (vàng), 1–5 nhạt → đậm.
const List<String> _toneSwatch = ['\u{1F44B}', '\u{1F44B}\u{1F3FB}', '\u{1F44B}\u{1F3FC}', '\u{1F44B}\u{1F3FD}', '\u{1F44B}\u{1F3FE}', '\u{1F44B}\u{1F3FF}'];

/// Chiều cao mặc định của bảng theo màn hình: thấp hơn khi máy nằm ngang hoặc bàn phím đang mở.
double chatPickerHeight(BuildContext context) {
  final mq = MediaQuery.of(context);
  var h = (mq.size.height * 0.38).clamp(170.0, 340.0);
  if (mq.viewInsets.bottom > 0) h = math.max(150.0, h * 0.62);
  return h;
}

/// Bảng Nhãn dán | Emoji đặt dưới khung soạn (thay bàn phím khi mở), như Zalo. Không truyền [onSticker] thì chỉ có emoji
/// (chat công việc). Nhãn dán: bấm là gửi ngay; nhấn giữ để xem to và đánh dấu sao.
class ChatEmojiPicker extends StatefulWidget {
  const ChatEmojiPicker({
    super.key,
    required this.onPick,
    this.onSticker,
    this.height,
    this.emojiCatalog,
    this.stickerCatalog,
    this.store,
    this.initialTab,
  });

  final ValueChanged<String> onPick;
  final ValueChanged<String>? onSticker;
  final double? height;

  /// Dữ liệu dựng sẵn (kiểm thử); không truyền thì đọc từ asset.
  final ChatEmojiCatalog? emojiCatalog;
  final ChatStickerCatalog? stickerCatalog;
  final ChatStickerStore? store;

  /// 0 = Nhãn dán, 1 = Emoji. Mặc định nhớ lần mở trước.
  final int? initialTab;

  /// Tab đang dùng lần trước (cho lần mở sau trong phiên).
  static int lastTab = 0;

  @override
  State<ChatEmojiPicker> createState() => _ChatEmojiPickerState();
}

class _ChatEmojiPickerState extends State<ChatEmojiPicker> {
  ChatEmojiCatalog? _emoji;
  ChatStickerCatalog? _stickers;
  late int _tab;
  bool _searching = false;
  final TextEditingController _query = TextEditingController();
  final FocusNode _searchFocus = FocusNode();

  List<String> _recentEmoji = const [];
  List<String> _recentStickers = const [];
  List<String> _favoriteStickers = const [];
  int _tone = 0;
  String _pack = 'recent';

  bool get _hasStickers => widget.onSticker != null;

  @override
  void initState() {
    super.initState();
    _tab = !_hasStickers ? 1 : (widget.initialTab ?? ChatEmojiPicker.lastTab).clamp(0, 1);
    _emoji = widget.emojiCatalog;
    _stickers = widget.stickerCatalog;
    _query.addListener(() => setState(() {}));
    _loadAll();
  }

  Future<void> _loadAll() async {
    if (_emoji == null) {
      try {
        final c = await ChatEmojiCatalog.load();
        if (mounted) setState(() => _emoji = c);
      } catch (_) {}
    }
    if (_hasStickers && _stickers == null) {
      try {
        final c = await ChatStickerCatalog.load();
        if (mounted) setState(() => _stickers = c);
      } catch (_) {}
    }
    final results = await Future.wait([
      ChatStickerPrefs.recentEmoji(),
      ChatStickerPrefs.recentStickers(),
      ChatStickerPrefs.favoriteStickers(),
      ChatStickerPrefs.emojiTone(),
    ]);
    if (!mounted) return;
    setState(() {
      _recentEmoji = results[0] as List<String>;
      _recentStickers = results[1] as List<String>;
      _favoriteStickers = results[2] as List<String>;
      _tone = results[3] as int;
      if (_recentStickers.isEmpty && _pack == 'recent') _pack = _favoriteStickers.isNotEmpty ? 'fav' : (_stickers?.packs.first.id ?? 'recent');
    });
  }

  @override
  void dispose() {
    _query.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _setTab(int tab) {
    if (tab == _tab) return;
    ChatEmojiPicker.lastTab = tab;
    setState(() {
      _tab = tab;
      _closeSearch();
    });
  }

  void _openSearch() {
    setState(() => _searching = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _searchFocus.requestFocus();
    });
  }

  void _closeSearch() {
    _searching = false;
    _query.clear();
    _searchFocus.unfocus();
  }

  void _pickEmoji(String emoji) {
    widget.onPick(emoji);
    final next = rememberEmojiIn(_recentEmoji, emoji);
    setState(() => _recentEmoji = next);
    ChatStickerPrefs.saveRecentEmoji(next);
  }

  void _pickSticker(String id) {
    widget.onSticker?.call(id);
    final next = rememberStickerIn(_recentStickers, id);
    setState(() => _recentStickers = next);
    ChatStickerPrefs.saveRecentStickers(next);
  }

  void _toggleFavorite(String id) {
    final next = toggleFavoriteIn(_favoriteStickers, id);
    setState(() => _favoriteStickers = next);
    ChatStickerPrefs.saveFavoriteStickers(next);
  }

  Future<void> _previewSticker(String id) async {
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => _StickerPreviewDialog(id: id, favorite: _favoriteStickers.contains(id), store: widget.store),
    );
    if (!mounted || choice == null) return;
    if (choice == 'fav') {
      _toggleFavorite(id);
    } else if (choice == 'send') {
      _pickSticker(id);
    }
  }

  void _setTone(int tone) {
    setState(() => _tone = tone);
    ChatStickerPrefs.saveEmojiTone(tone);
  }

  @override
  Widget build(BuildContext context) {
    final height = widget.height ?? chatPickerHeight(context);
    // Bảng dày đặc: chữ hệ thống phóng to quá 1,2 lần thì tab và thanh nhóm vỡ, nên chặn ở 1,2.
    return MediaQuery.withClampedTextScaling(
      minScaleFactor: 1,
      maxScaleFactor: 1.2,
      child: Container(
        height: height,
        color: Colors.white,
        child: Column(
          children: [
            _header(),
            const Divider(height: 1, color: _line),
            Expanded(child: _tab == 0 && _hasStickers ? _stickerBody() : _emojiBody()),
          ],
        ),
      ),
    );
  }

  Widget _header() {
    if (_searching) {
      return SizedBox(
        height: 46,
        child: Row(
          children: [
            const SizedBox(width: 12),
            const Icon(Icons.search_rounded, size: 20, color: _muted),
            const SizedBox(width: 6),
            Expanded(
              child: TextField(
                key: const Key('pickerSearch'),
                controller: _query,
                focusNode: _searchFocus,
                textInputAction: TextInputAction.search,
                style: const TextStyle(fontSize: 14, color: _ink),
                decoration: const InputDecoration(hintText: 'Tìm', border: InputBorder.none, isDense: true),
              ),
            ),
            IconButton(
              tooltip: 'Đóng',
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.close_rounded, size: 20, color: _muted),
              onPressed: () => setState(_closeSearch),
            ),
          ],
        ),
      );
    }
    return SizedBox(
      height: 46,
      child: Row(
        children: [
          const SizedBox(width: 8),
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_hasStickers) Flexible(child: _tabButton(0, 'Nhãn dán')),
                  Flexible(child: _tabButton(1, 'Emoji')),
                ],
              ),
            ),
          ),
          if (_tab == 0 && _hasStickers)
            IconButton(
              key: const Key('pickerCredit'),
              tooltip: 'Nguồn',
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.info_outline_rounded, size: 20, color: _muted),
              onPressed: () => showDialog<void>(
                context: context,
                builder: (ctx) => AlertDialog(
                  content: const Text(kStickerCredit),
                  actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Đóng'))],
                ),
              ),
            ),
          if (_tab == 1 && (_emoji?.all.any((e) => e.hasTones) ?? false)) _toneButton(),
          IconButton(
            key: const Key('pickerSearchButton'),
            tooltip: 'Tìm',
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.search_rounded, size: 22, color: _muted),
            onPressed: _openSearch,
          ),
          const SizedBox(width: 2),
        ],
      ),
    );
  }

  Widget _tabButton(int index, String label) {
    final active = _tab == index;
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: InkWell(
        key: Key('pickerTab$index'),
        borderRadius: BorderRadius.circular(18),
        onTap: () => _setTab(index),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: BoxDecoration(color: active ? WebPalette.neutral100Xeff6ff : Colors.transparent, borderRadius: BorderRadius.circular(18)),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 13.5, fontWeight: active ? FontWeight.w700 : FontWeight.w500, color: active ? _accent : _muted),
          ),
        ),
      ),
    );
  }

  Widget _toneButton() {
    return PopupMenuButton<int>(
      key: const Key('pickerTone'),
      tooltip: 'Màu da',
      padding: EdgeInsets.zero,
      onSelected: _setTone,
      itemBuilder: (_) => [
        for (var i = 0; i < _toneSwatch.length; i++)
          PopupMenuItem<int>(
            value: i,
            height: 44,
            child: Row(
              children: [
                Text(_toneSwatch[i], style: const TextStyle(fontSize: 24)),
                if (i == _tone) ...[const SizedBox(width: 10), const Icon(Icons.check_rounded, size: 18, color: _accent)],
              ],
            ),
          ),
      ],
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Text(_toneSwatch[_tone], style: const TextStyle(fontSize: 22)),
      ),
    );
  }

  // ---------------------------------------------------------------- Emoji

  Widget _emojiBody() {
    final catalog = _emoji;
    if (catalog == null) return const Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2)));
    if (_searching && _query.text.trim().isNotEmpty) {
      final found = searchEmoji(catalog, _query.text);
      if (found.isEmpty) return const _EmptyNote(icon: Icons.search_off_rounded, text: 'Không có kết quả');
      return _EmojiGrid(emoji: [for (final e in found) e.withTone(_tone)], onPick: _pickEmoji);
    }
    return _EmojiBrowser(catalog: catalog, recent: _recentEmoji, tone: _tone, onPick: _pickEmoji);
  }

  // ---------------------------------------------------------------- Nhãn dán

  Widget _stickerBody() {
    final catalog = _stickers;
    if (catalog == null) return const Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2)));
    if (_searching && _query.text.trim().isNotEmpty) {
      final found = _searchStickers(catalog, _query.text);
      if (found.isEmpty) return const _EmptyNote(icon: Icons.search_off_rounded, text: 'Không có kết quả');
      return _StickerGrid(ids: found, favorites: _favoriteStickers, onPick: _pickSticker, onHold: _previewSticker, store: widget.store);
    }
    final ids = _pack == 'recent'
        ? _recentStickers
        : _pack == 'fav'
        ? _favoriteStickers
        : [for (final s in (catalog.packs.where((p) => p.id == _pack).firstOrNull ?? catalog.packs.first).stickers) s.id];
    return Column(
      children: [
        SizedBox(
          height: 46,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            children: [
              _packButton('recent', icon: Icons.history_rounded, label: 'Gần đây'),
              _packButton('fav', icon: Icons.star_rounded, label: 'Yêu thích'),
              for (final p in catalog.packs) _packButton(p.id, emoji: stickerEmoji(p.iconId), label: p.name),
            ],
          ),
        ),
        const Divider(height: 1, color: _line),
        Expanded(
          child: ids.isEmpty
              ? _EmptyNote(icon: _pack == 'fav' ? Icons.star_border_rounded : Icons.history_rounded, text: _pack == 'fav' ? 'Chưa có nhãn dán yêu thích' : 'Chưa dùng nhãn dán nào')
              : _StickerGrid(key: ValueKey(_pack), ids: ids, favorites: _favoriteStickers, onPick: _pickSticker, onHold: _previewSticker, store: widget.store),
        ),
      ],
    );
  }

  List<String> _searchStickers(ChatStickerCatalog catalog, String query) {
    final tokens = foldVietnamese(query).split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();
    if (tokens.isEmpty) return const [];
    return [
      for (final s in catalog.all)
        if (tokens.every((t) => s.foldedKeywords.any((k) => k.contains(t)))) s.id,
    ];
  }

  Widget _packButton(String id, {IconData? icon, String? emoji, required String label}) {
    final active = _pack == id;
    return Tooltip(
      message: label,
      child: InkWell(
        key: Key('pack-$id'),
        borderRadius: BorderRadius.circular(10),
        onTap: () => setState(() => _pack = id),
        child: Container(
          width: 42,
          margin: const EdgeInsets.symmetric(vertical: 5, horizontal: 2),
          alignment: Alignment.center,
          decoration: BoxDecoration(color: active ? WebPalette.neutral100Xeff6ff : Colors.transparent, borderRadius: BorderRadius.circular(10)),
          child: icon != null
              ? Icon(icon, size: 22, color: active ? _accent : _muted)
              : Text(emoji ?? '', style: const TextStyle(fontSize: 22, height: 1.1), textScaler: TextScaler.noScaling),
        ),
      ),
    );
  }
}

class _EmptyNote extends StatelessWidget {
  const _EmptyNote({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 26, color: WebPalette.neutral300),
          const SizedBox(height: 6),
          Text(text, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12.5, color: WebPalette.neutral400)),
        ],
      ),
    );
  }
}

// -------------------------------------------------------------- Lưới emoji

const double _emojiCell = 44;
const double _sectionHeader = 30;
const EdgeInsets _gridPadding = EdgeInsets.symmetric(horizontal: 6);

class _EmojiGrid extends StatelessWidget {
  const _EmojiGrid({required this.emoji, required this.onPick});

  final List<String> emoji;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      padding: const EdgeInsets.all(6),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: _emojiCell),
      itemCount: emoji.length,
      itemBuilder: (_, i) => _EmojiCell(emoji: emoji[i], onPick: onPick),
    );
  }
}

class _EmojiCell extends StatelessWidget {
  const _EmojiCell({required this.emoji, required this.onPick});

  final String emoji;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () => onPick(emoji),
      child: Center(child: Text(emoji, style: const TextStyle(fontSize: 26, height: 1.15), textScaler: TextScaler.noScaling)),
    );
  }
}

/// Toàn bộ emoji theo nhóm, cuộn liền một mạch (mỗi nhóm một lưới lười dựng), thanh biểu tượng nhóm để nhảy nhanh.
class _EmojiBrowser extends StatefulWidget {
  const _EmojiBrowser({required this.catalog, required this.recent, required this.tone, required this.onPick});

  final ChatEmojiCatalog catalog;
  final List<String> recent;
  final int tone;
  final ValueChanged<String> onPick;

  @override
  State<_EmojiBrowser> createState() => _EmojiBrowserState();
}

class _Section {
  const _Section(this.id, this.label, this.icon, this.items);

  final String id;
  final String label;
  final IconData icon;
  final List<String> items;
}

const Map<String, IconData> _groupIcons = {
  'smileys': Icons.emoji_emotions_outlined,
  'people': Icons.waving_hand_outlined,
  'nature': Icons.eco_outlined,
  'food': Icons.local_cafe_outlined,
  'travel': Icons.directions_car_outlined,
  'activity': Icons.sports_soccer_outlined,
  'objects': Icons.lightbulb_outline_rounded,
  'symbols': Icons.favorite_border_rounded,
  'flags': Icons.flag_outlined,
};

class _EmojiBrowserState extends State<_EmojiBrowser> {
  final ScrollController _scroll = ScrollController();
  String _active = 'recent';
  List<double> _offsets = const [];
  List<_Section> _sections = const [];
  double _cachedWidth = -1;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  List<_Section> _buildSections() => [
    if (widget.recent.isNotEmpty) _Section('recent', 'Gần đây', Icons.history_rounded, widget.recent),
    for (final g in widget.catalog.groups) _Section(g.id, g.label, _groupIcons[g.id] ?? Icons.category_outlined, [for (final e in g.emoji) e.withTone(widget.tone)]),
  ];

  /// Số cột và cạnh ô, đúng như lưới `MaxCrossAxisExtent` tính, để tính vị trí nhảy tới nhóm.
  ({int cols, double cell}) _metrics(double width) {
    final inner = math.max(1.0, width - _gridPadding.horizontal);
    final cols = math.max(1, (inner / _emojiCell).ceil());
    return (cols: cols, cell: inner / cols);
  }

  void _layout(double width) {
    if (width == _cachedWidth && _sections.isNotEmpty) return;
    _cachedWidth = width;
    final m = _metrics(width);
    var y = 0.0;
    final offsets = <double>[];
    for (final s in _sections) {
      offsets.add(y);
      y += _sectionHeader + (s.items.length / m.cols).ceil() * m.cell;
    }
    _offsets = offsets;
  }

  void _onScroll() {
    if (_offsets.isEmpty || !_scroll.hasClients) return;
    var idx = 0;
    for (var i = 0; i < _offsets.length; i++) {
      if (_offsets[i] <= _scroll.offset + 8) idx = i;
    }
    final id = _sections[idx].id;
    if (id != _active) setState(() => _active = id);
  }

  void _jump(int index) {
    if (index >= _offsets.length || !_scroll.hasClients) return;
    final target = math.min(_offsets[index], _scroll.position.maxScrollExtent);
    _scroll.animateTo(target, duration: const Duration(milliseconds: 220), curve: Curves.easeOut);
  }

  @override
  Widget build(BuildContext context) {
    _sections = _buildSections();
    if (!_sections.any((s) => s.id == _active)) _active = _sections.first.id;
    return LayoutBuilder(
      builder: (context, constraints) {
        _layout(constraints.maxWidth);
        return Column(
          children: [
            SizedBox(
              height: 40,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 6),
                children: [
                  for (var i = 0; i < _sections.length; i++) _catButton(_sections[i], i),
                ],
              ),
            ),
            const Divider(height: 1, color: _line),
            Expanded(
              child: CustomScrollView(
                controller: _scroll,
                slivers: [
                  for (final s in _sections) ...[
                    SliverToBoxAdapter(
                      child: SizedBox(
                        height: _sectionHeader,
                        child: Padding(
                          padding: const EdgeInsets.only(left: 10, top: 8),
                          child: Text(s.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: _muted)),
                        ),
                      ),
                    ),
                    SliverPadding(
                      padding: _gridPadding,
                      sliver: SliverGrid(
                        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: _emojiCell),
                        delegate: SliverChildBuilderDelegate((_, i) => _EmojiCell(emoji: s.items[i], onPick: widget.onPick), childCount: s.items.length),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _catButton(_Section s, int index) {
    final active = _active == s.id;
    return Tooltip(
      message: s.label,
      child: InkWell(
        key: Key('cat-${s.id}'),
        borderRadius: BorderRadius.circular(8),
        onTap: () => _jump(index),
        child: Container(
          width: 40,
          margin: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
          decoration: BoxDecoration(color: active ? WebPalette.neutral100Xeff6ff : Colors.transparent, borderRadius: BorderRadius.circular(8)),
          child: Icon(s.icon, size: 20, color: active ? _accent : _muted),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------ Lưới nhãn dán

class _StickerGrid extends StatelessWidget {
  const _StickerGrid({super.key, required this.ids, required this.favorites, required this.onPick, required this.onHold, this.store});

  final List<String> ids;
  final List<String> favorites;
  final ValueChanged<String> onPick;
  final ValueChanged<String> onHold;
  final ChatStickerStore? store;

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      padding: const EdgeInsets.all(8),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 88, mainAxisSpacing: 4, crossAxisSpacing: 4),
      itemCount: ids.length,
      itemBuilder: (_, i) {
        final id = ids[i];
        return InkWell(
          key: Key('sticker-$id'),
          borderRadius: BorderRadius.circular(10),
          onTap: () => onPick(id),
          onLongPress: () => onHold(id),
          child: Stack(
            children: [
              Positioned.fill(
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: LayoutBuilder(
                    builder: (_, c) => Center(
                      child: ChatStickerView(id: id, size: math.min(c.maxWidth, c.maxHeight), frameRate: FrameRate(12), store: store),
                    ),
                  ),
                ),
              ),
              if (favorites.contains(id)) const Positioned(right: 2, top: 2, child: Icon(Icons.star_rounded, size: 14, color: WebPalette.warning500)),
            ],
          ),
        );
      },
    );
  }
}

class _StickerPreviewDialog extends StatelessWidget {
  const _StickerPreviewDialog({required this.id, required this.favorite, this.store});

  final String id;
  final bool favorite;
  final ChatStickerStore? store;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            LayoutBuilder(
              builder: (context, c) {
                final size = math.min(180.0, math.max(96.0, MediaQuery.sizeOf(context).shortestSide - 120));
                return ChatStickerView(id: id, size: size, store: store);
              },
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                IconButton(
                  key: const Key('previewFav'),
                  tooltip: favorite ? 'Bỏ yêu thích' : 'Yêu thích',
                  icon: Icon(favorite ? Icons.star_rounded : Icons.star_border_rounded, size: 28, color: WebPalette.warning500),
                  onPressed: () => Navigator.pop(context, 'fav'),
                ),
                FilledButton(key: const Key('previewSend'), onPressed: () => Navigator.pop(context, 'send'), child: const Text('Gửi')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
