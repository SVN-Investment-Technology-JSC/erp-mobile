import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';

/// Một tin đã lưu, đã dựng sẵn chữ để hiện (nguồn tự đổi từ dữ liệu của mình: chat nội bộ, kênh khách).
class ChatSavedEntry {
  const ChatSavedEntry({
    required this.messageId,
    required this.conversationId,
    required this.conversationTitle,
    required this.senderLabel,
    required this.createdAt,
    required this.excerpt,
    required this.savedAt,
  });

  final String messageId;
  final String conversationId;
  final String conversationTitle;

  /// "Bạn" / tên người gửi.
  final String senderLabel;
  final DateTime createdAt;
  final String excerpt;
  final DateTime savedAt;
}

class ChatSavedPage {
  const ChatSavedPage({this.items = const [], this.hasMore = false, this.nextBefore});
  final List<ChatSavedEntry> items;
  final bool hasMore;

  /// Truyền vào `before` để lấy trang kế; null = hết.
  final String? nextBefore;
}

/// Một nguồn tin đã lưu (chat nội bộ của công ty; kênh khách: mỗi doanh nghiệp một nguồn).
abstract class ChatSavedSource {
  const ChatSavedSource();

  /// Khoá nguồn (khách: mã doanh nghiệp).
  String get key;

  /// Tên nguồn hiện cạnh tên hội thoại khi có nhiều nguồn; null = không hiện.
  String? get label => null;

  Future<ChatSavedPage> load({String? conversationId, String? before});

  Future<void> unsave(String messageId);

  /// Câu lỗi để hiện cho [error]; mặc định [fallback].
  String errorText(Object error, String fallback) => fallback;
}

/// Tin được chọn "Xem trong cuộc trò chuyện" (màn trả về khi đóng).
class ChatSavedPick {
  const ChatSavedPick({required this.sourceKey, required this.conversationId, required this.messageId});
  final String sourceKey;
  final String conversationId;
  final String messageId;
}

/// Màu của màn (phía khách theo màu kênh khách; mặc định màu ERP).
class ChatSavedLook {
  const ChatSavedLook({
    this.brand = WebPalette.info600X1d4ed8,
    this.ink = WebPalette.neutral900,
    this.muted = WebPalette.neutral500,
    this.card = Colors.white,
    this.line = WebPalette.neutral200,
    this.background = WebPalette.neutral50,
    this.danger = WebPalette.danger500,
  });

  final Color brand;
  final Color ink;
  final Color muted;
  final Color card;
  final Color line;
  final Color background;
  final Color danger;
}

class _Item {
  const _Item(this.source, this.entry);
  final ChatSavedSource source;
  final ChatSavedEntry entry;
}

String _clock(DateTime at) {
  final t = at.toLocal();
  final now = DateTime.now();
  final hm = '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
  if (t.year == now.year && t.month == now.month && t.day == now.day) return hm;
  return '${t.day.toString().padLeft(2, '0')}/${t.month.toString().padLeft(2, '0')} $hm';
}

/// Màn "Tin nhắn đã lưu" DÙNG CHUNG (chat nội bộ, kênh khách cả hai phía; docs/chat-thao-tac-chuan.md §6, web `SavedMessagesList`): mới lưu
/// trước, kèm hội thoại, người gửi, giờ, nội dung; bấm một tin (hoặc "Xem trong cuộc trò chuyện") đóng màn và trả [ChatSavedPick] để nơi
/// mở cuộn tới tin; "Bỏ lưu"; "Xem thêm". Mở từ trong một hội thoại ([conversationId]) thì có bộ lọc "Cuộc này | Tất cả".
class ChatSavedMessagesScreen extends StatefulWidget {
  const ChatSavedMessagesScreen({super.key, required this.sources, this.conversationId, this.conversationTitle, this.look = const ChatSavedLook()});

  final List<ChatSavedSource> sources;
  final String? conversationId;
  final String? conversationTitle;
  final ChatSavedLook look;

  @override
  State<ChatSavedMessagesScreen> createState() => _ChatSavedMessagesScreenState();
}

class _ChatSavedMessagesScreenState extends State<ChatSavedMessagesScreen> {
  late bool _thisOnly = widget.conversationId != null;
  final List<_Item> _items = [];
  final Map<String, String?> _next = {};
  bool _loading = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool more = false}) async {
    setState(() {
      _busy = true;
      if (!more) {
        _loading = true;
        _items.clear();
        _next.clear();
      }
    });
    String? failed;
    for (final s in widget.sources) {
      if (more && _next[s.key] == null) continue;
      try {
        final page = await s.load(conversationId: _thisOnly ? widget.conversationId : null, before: more ? _next[s.key] : null);
        _items.addAll([for (final it in page.items) _Item(s, it)]);
        _next[s.key] = page.hasMore ? page.nextBefore : null;
      } catch (e) {
        failed = s.errorText(e, 'Không tải được tin nhắn đã lưu.');
      }
    }
    _items.sort((a, b) => b.entry.savedAt.compareTo(a.entry.savedAt));
    if (!mounted) return;
    setState(() {
      _error = failed;
      _loading = false;
      _busy = false;
    });
  }

  Future<void> _unsave(_Item item) async {
    try {
      await item.source.unsave(item.entry.messageId);
      if (mounted) setState(() => _items.remove(item));
    } catch (e) {
      if (mounted) setState(() => _error = item.source.errorText(e, 'Không bỏ lưu được.'));
    }
  }

  void _open(_Item item) =>
      Navigator.of(context).pop(ChatSavedPick(sourceKey: item.source.key, conversationId: item.entry.conversationId, messageId: item.entry.messageId));

  @override
  Widget build(BuildContext context) {
    final l = widget.look;
    final multi = widget.sources.length > 1;
    final hasMore = _next.values.any((v) => v != null);
    return Scaffold(
      backgroundColor: l.background,
      appBar: AppBar(
        backgroundColor: l.card,
        surfaceTintColor: Colors.transparent,
        elevation: 0.5,
        title: Text('Tin nhắn đã lưu', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: l.ink)),
      ),
      body: RefreshIndicator(
        onRefresh: () => _load(),
        child: ListView(
          key: const Key('savedMessagesList'),
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          children: [
            if (widget.conversationId != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    ChoiceChip(
                      key: const Key('savedScopeThis'),
                      label: Text((widget.conversationTitle ?? '').trim().isEmpty ? 'Cuộc này' : 'Cuộc này: ${widget.conversationTitle}', overflow: TextOverflow.ellipsis),
                      selected: _thisOnly,
                      onSelected: (_) {
                        setState(() => _thisOnly = true);
                        _load();
                      },
                    ),
                    ChoiceChip(
                      key: const Key('savedScopeAll'),
                      label: const Text('Tất cả'),
                      selected: !_thisOnly,
                      onSelected: (_) {
                        setState(() => _thisOnly = false);
                        _load();
                      },
                    ),
                  ],
                ),
              ),
            if (_error != null) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(_error!, key: const Key('savedError'), style: TextStyle(color: l.danger))),
            if (_loading) Padding(padding: const EdgeInsets.all(24), child: Center(child: CircularProgressIndicator(strokeWidth: 2, color: l.brand))),
            if (!_loading && _items.isEmpty && _error == null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 40),
                child: Column(
                  children: [
                    Icon(LucideIcons.bookmark, size: 44, color: l.muted),
                    const SizedBox(height: 10),
                    Text('Chưa có tin nhắn đã lưu.', textAlign: TextAlign.center, style: TextStyle(fontSize: 15, color: l.ink, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 4),
                    Text('Nhấn giữ một tin rồi chọn Lưu tin nhắn.', textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: l.muted)),
                  ],
                ),
              ),
            for (final item in _items)
              Material(
                key: Key('saved-${item.entry.messageId}'),
                color: Colors.transparent,
                child: Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  decoration: BoxDecoration(color: l.card, borderRadius: BorderRadius.circular(14), border: Border.all(color: l.line)),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => _open(item),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text.rich(
                            TextSpan(children: [
                              TextSpan(text: item.entry.conversationTitle, style: TextStyle(fontWeight: FontWeight.w700, color: l.ink)),
                              if (multi && (item.source.label ?? '').isNotEmpty) TextSpan(text: ' (${item.source.label})', style: TextStyle(color: l.muted)),
                              TextSpan(text: ' · ${item.entry.senderLabel} · ${_clock(item.entry.createdAt)}', style: TextStyle(color: l.muted, fontSize: 12.5)),
                            ]),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 4),
                          Text(item.entry.excerpt, maxLines: 4, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, color: l.ink, height: 1.35)),
                          Wrap(
                            alignment: WrapAlignment.end,
                            children: [
                              TextButton(key: Key('unsave-${item.entry.messageId}'), onPressed: () => _unsave(item), child: Text('Bỏ lưu', style: TextStyle(color: l.muted))),
                              TextButton(
                                key: Key('openSaved-${item.entry.messageId}'),
                                onPressed: () => _open(item),
                                child: Text('Xem trong cuộc trò chuyện', style: TextStyle(color: l.brand, fontWeight: FontWeight.w700)),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            if (hasMore && !_loading)
              Center(
                child: OutlinedButton(key: const Key('savedMore'), onPressed: _busy ? null : () => _load(more: true), child: Text(_busy ? 'Đang tải…' : 'Xem thêm')),
              ),
          ],
        ),
      ),
    );
  }
}
