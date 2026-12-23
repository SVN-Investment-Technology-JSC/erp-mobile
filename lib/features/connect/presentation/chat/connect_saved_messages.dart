import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';

import '../../data/api/connect_http.dart' show ConnectApiException;
import '../../domain/connect_message_actions.dart';
import '../connect_style.dart';

/// Một nguồn tin đã lưu: thao tác tin của MỘT doanh nghiệp (khách có thể có nhiều doanh nghiệp trong ví) + mã của chính mình ở đó.
class ConnectSavedSource {
  const ConnectSavedSource({required this.key, required this.actions, required this.meId, this.label});

  /// Khoá nguồn (khách: mã doanh nghiệp).
  final String key;
  final ConnectMessageActions actions;
  final String meId;

  /// Tên doanh nghiệp hiện cạnh tên hội thoại khi có nhiều nguồn; null = không hiện.
  final String? label;
}

/// Tin được chọn "Xem trong cuộc trò chuyện" (màn trả về khi đóng).
class ConnectSavedPick {
  const ConnectSavedPick({required this.sourceKey, required this.conversationId, required this.messageId});
  final String sourceKey;
  final String conversationId;
  final String messageId;
}

class _Item {
  const _Item(this.source, this.saved);
  final ConnectSavedSource source;
  final ConnectSavedMessage saved;
}

String _clock(DateTime at) {
  final t = at.toLocal();
  final now = DateTime.now();
  final hm = '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
  if (t.year == now.year && t.month == now.month && t.day == now.day) return hm;
  return '${t.day.toString().padLeft(2, '0')}/${t.month.toString().padLeft(2, '0')} $hm';
}

/// Màn "Tin nhắn đã lưu" (cả hai phía, web `SavedMessagesList`): mới lưu trước, kèm hội thoại, người gửi, giờ, nội dung; "Xem trong cuộc
/// trò chuyện" đóng màn và trả [ConnectSavedPick]; "Bỏ lưu"; "Xem thêm". Mở từ trong một hội thoại ([conversationId]) thì có bộ lọc
/// "Cuộc này | Tất cả". Phía khách dùng màu kênh khách ([customerSide]), phía nhân viên giữ màu ERP.
class ConnectSavedMessagesScreen extends StatefulWidget {
  const ConnectSavedMessagesScreen({super.key, required this.sources, this.conversationId, this.conversationTitle, this.customerSide = true});

  final List<ConnectSavedSource> sources;
  final String? conversationId;
  final String? conversationTitle;
  final bool customerSide;

  @override
  State<ConnectSavedMessagesScreen> createState() => _ConnectSavedMessagesScreenState();
}

class _ConnectSavedMessagesScreenState extends State<ConnectSavedMessagesScreen> {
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
        final page = await s.actions.savedMessages(conversationId: _thisOnly ? widget.conversationId : null, before: more ? _next[s.key] : null);
        _items.addAll([for (final it in page.items) _Item(s, it)]);
        _next[s.key] = page.hasMore ? page.nextBefore : null;
      } catch (e) {
        failed = e is ConnectApiException && (e.message ?? '').isNotEmpty ? e.message : 'Không tải được tin nhắn đã lưu.';
      }
    }
    _items.sort((a, b) => b.saved.savedAt.compareTo(a.saved.savedAt));
    if (!mounted) return;
    setState(() {
      _error = failed;
      _loading = false;
      _busy = false;
    });
  }

  Future<void> _unsave(_Item item) async {
    try {
      await item.source.actions.setMessageSaved(item.saved.message.id, false);
      if (mounted) setState(() => _items.remove(item));
    } catch (e) {
      if (mounted) setState(() => _error = e is ConnectApiException && (e.message ?? '').isNotEmpty ? e.message : 'Không bỏ lưu được.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = ConnectPalette.of(context);
    final brand = widget.customerSide ? p.brand : WebPalette.info600X1d4ed8;
    final ink = widget.customerSide ? p.ink : WebPalette.neutral900;
    final muted = widget.customerSide ? p.muted : WebPalette.neutral500;
    final card = widget.customerSide ? p.card : Colors.white;
    final line = widget.customerSide ? p.line : WebPalette.neutral200;
    final bg = widget.customerSide ? p.bg : WebPalette.neutral50;
    final multi = widget.sources.length > 1;
    final hasMore = _next.values.any((v) => v != null);
    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: card,
        surfaceTintColor: Colors.transparent,
        elevation: 0.5,
        title: Text('Tin nhắn đã lưu', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: ink)),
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
            if (_error != null) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(_error!, style: TextStyle(color: p.danger))),
            if (_loading) Padding(padding: const EdgeInsets.all(24), child: Center(child: CircularProgressIndicator(strokeWidth: 2, color: brand))),
            if (!_loading && _items.isEmpty && _error == null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 40),
                child: Column(
                  children: [
                    Icon(LucideIcons.star, size: 44, color: muted),
                    const SizedBox(height: 10),
                    Text('Chưa có tin nhắn đã lưu.', style: TextStyle(fontSize: 15, color: ink, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 4),
                    Text('Nhấn giữ một tin rồi chọn ⭐ Lưu tin nhắn.', textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: muted)),
                  ],
                ),
              ),
            for (final item in _items)
              Container(
                key: Key('saved-${item.saved.message.id}'),
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
                decoration: BoxDecoration(color: card, borderRadius: BorderRadius.circular(14), border: Border.all(color: line)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text.rich(
                      TextSpan(children: [
                        TextSpan(text: item.saved.conversation.title, style: TextStyle(fontWeight: FontWeight.w700, color: ink)),
                        if (multi && (item.source.label ?? '').isNotEmpty) TextSpan(text: ' (${item.source.label})', style: TextStyle(color: muted)),
                        TextSpan(
                          text: ' · ${item.saved.message.senderId.toLowerCase() == item.source.meId.toLowerCase() ? 'Bạn' : ((item.saved.message.senderName ?? '').isEmpty ? 'Người dùng' : item.saved.message.senderName)} · ${_clock(item.saved.message.createdAt)}',
                          style: TextStyle(color: muted, fontSize: 12.5),
                        ),
                      ]),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Text(connectMessageExcerpt(item.saved.message), maxLines: 4, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, color: ink, height: 1.35)),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        TextButton(key: Key('unsave-${item.saved.message.id}'), onPressed: () => _unsave(item), child: Text('Bỏ lưu', style: TextStyle(color: muted))),
                        TextButton(
                          key: Key('openSaved-${item.saved.message.id}'),
                          onPressed: () => Navigator.of(context).pop(ConnectSavedPick(sourceKey: item.source.key, conversationId: item.saved.conversation.id, messageId: item.saved.message.id)),
                          child: Text('Xem trong cuộc trò chuyện', style: TextStyle(color: brand, fontWeight: FontWeight.w700)),
                        ),
                      ],
                    ),
                  ],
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
