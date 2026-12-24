import 'dart:async';

import 'package:flutter/material.dart';

import '../../data/api/connect_http.dart' show ConnectApiException;
import '../../domain/connect_message_actions.dart';
import '../connect_style.dart';

/// Một nguồn tìm tin: thao tác tin của MỘT doanh nghiệp trong ví của khách.
class ConnectSearchSource {
  const ConnectSearchSource({required this.key, required this.actions, required this.meId, this.label});
  final String key;
  final ConnectMessageActions actions;
  final String meId;
  final String? label;
}

/// Một kết quả của mục tìm thêm (vd. "Đơn hàng" của phần M4).
class ConnectSearchItem {
  const ConnectSearchItem({required this.id, required this.title, this.subtitle, this.meta, required this.onOpen});
  final String id;
  final String title;
  final String? subtitle;
  final String? meta;
  final VoidCallback onOpen;
}

/// Mục tìm thêm ở ô "Tìm kiếm hội thoại, đơn hàng..." của khách: tiêu đề nhóm + hàm tìm.
class ConnectSearchSection {
  const ConnectSearchSection({required this.key, required this.title, required this.search});
  final String key;
  final String title;
  final Future<List<ConnectSearchItem>> Function(BuildContext context, String query) search;
}

/// CHỖ CẮM của ô tìm danh sách phía khách (web `registerConnectSearchSection`): phần khác (M4 "Đơn hàng") đăng ký thêm một mục kết quả.
/// Trả hàm gỡ.
class ConnectSearchSections {
  ConnectSearchSections._();

  static final ValueNotifier<List<ConnectSearchSection>> sections = ValueNotifier(const []);

  static VoidCallback register(ConnectSearchSection section) {
    sections.value = [...sections.value.where((s) => s.key != section.key), section];
    return () => sections.value = [...sections.value.where((s) => !identical(s, section))];
  }
}

class _Hit {
  const _Hit(this.source, this.hit);
  final ConnectSearchSource source;
  final ConnectMessageSearchHit hit;
}

String _when(DateTime at) {
  final t = at.toLocal();
  final now = DateTime.now();
  final hm = '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
  if (t.year == now.year && t.month == now.month && t.day == now.day) return hm;
  return '${t.day.toString().padLeft(2, '0')}/${t.month.toString().padLeft(2, '0')}';
}

/// Kết quả tìm của ô tìm danh sách phía khách (mẫu màn 3, web `ConnectMessageSearchResults`): mục "Tin nhắn" (tin chữ trên mọi hội thoại
/// của khách, không phân biệt dấu, chữ khớp tô đậm) và các mục đăng ký thêm. Chỉ tìm khi gõ từ 2 ký tự, chờ 0,3 giây sau phím cuối.
class ConnectMessageSearchResults extends StatefulWidget {
  const ConnectMessageSearchResults({super.key, required this.sources, required this.query, required this.onOpen, this.debounce = const Duration(milliseconds: 300)});

  final List<ConnectSearchSource> sources;
  final String query;
  final void Function(ConnectSearchSource source, String conversationId, String messageId) onOpen;
  final Duration debounce;

  @override
  State<ConnectMessageSearchResults> createState() => _ConnectMessageSearchResultsState();
}

class _ConnectMessageSearchResultsState extends State<ConnectMessageSearchResults> {
  List<_Hit>? _hits;
  Map<String, List<ConnectSearchItem>> _more = const {};
  String? _error;
  Timer? _timer;
  int _run = 0;

  @override
  void initState() {
    super.initState();
    ConnectSearchSections.sections.addListener(_schedule);
    _schedule();
  }

  @override
  void didUpdateWidget(covariant ConnectMessageSearchResults old) {
    super.didUpdateWidget(old);
    if (old.query.trim() != widget.query.trim()) _schedule();
  }

  @override
  void dispose() {
    _timer?.cancel();
    ConnectSearchSections.sections.removeListener(_schedule);
    super.dispose();
  }

  void _schedule() {
    _timer?.cancel();
    final text = widget.query.trim();
    final run = ++_run;
    if (text.length < kConnectSearchMinLength) {
      if (_hits != null || _more.isNotEmpty) {
        setState(() {
          _hits = null;
          _more = const {};
        });
      }
      return;
    }
    _timer = Timer(widget.debounce, () => _search(text, run));
  }

  Future<void> _search(String text, int run) async {
    if (!mounted) return;
    setState(() {
      _hits = null;
      _error = null;
    });
    for (final section in ConnectSearchSections.sections.value) {
      unawaited(section.search(context, text).then((items) {
        if (mounted && run == _run) setState(() => _more = {..._more, section.key: items});
      }).catchError((Object _) {}));
    }
    final out = <_Hit>[];
    String? failed;
    await Future.wait([
      for (final s in widget.sources)
        s.actions.searchAllMessages(text).then((page) => out.addAll([for (final h in page.hits) _Hit(s, h)])).catchError((Object e) {
          failed = e is ConnectApiException && (e.message ?? '').isNotEmpty ? e.message : 'Không tìm được tin nhắn.';
        }),
    ]);
    if (!mounted || run != _run) return;
    out.sort((a, b) => b.hit.message.createdAt.compareTo(a.hit.message.createdAt));
    setState(() {
      _hits = out;
      _error = out.isEmpty ? failed : null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final text = widget.query.trim();
    if (text.length < kConnectSearchMinLength) return const SizedBox.shrink();
    final p = ConnectPalette.of(context);
    final multi = widget.sources.length > 1;
    Widget title(String t) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
      child: Text(t, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: p.muted, letterSpacing: 0.2)),
    );
    Widget note(String t) => Padding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 8), child: Text(t, style: TextStyle(fontSize: 13.5, color: p.muted)));
    final hits = _hits;
    return Column(
      key: const Key('messageSearchResults'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final section in ConnectSearchSections.sections.value)
          if ((_more[section.key] ?? const []).isNotEmpty) ...[
            title(section.title),
            for (final item in _more[section.key]!)
              ListTile(
                key: Key('searchItem-${section.key}-${item.id}'),
                minTileHeight: 52,
                title: Text(item.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w700, color: p.ink)),
                subtitle: item.subtitle == null ? null : Text(item.subtitle!, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: p.muted)),
                trailing: item.meta == null ? null : Text(item.meta!, style: TextStyle(fontSize: 12, color: p.muted)),
                onTap: item.onOpen,
              ),
          ],
        title('Tin nhắn'),
        if (_error != null) note(_error!),
        if (hits == null && _error == null) note('Đang tìm…'),
        if (hits != null && hits.isEmpty && _error == null) note('Không có tin nhắn nào khớp “$text”.'),
        for (final h in hits ?? const <_Hit>[])
          InkWell(
            key: Key('searchHit-${h.hit.message.id}'),
            onTap: () => widget.onOpen(h.source, h.hit.conversation.id, h.hit.message.id),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          multi && (h.source.label ?? '').isNotEmpty ? '${h.hit.conversation.title} · ${h.source.label}' : h.hit.conversation.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: p.ink),
                        ),
                      ),
                      Text(_when(h.hit.message.createdAt), style: TextStyle(fontSize: 12, color: p.muted)),
                    ],
                  ),
                  const SizedBox(height: 2),
                  _excerpt(h, text, p),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _excerpt(_Hit h, String query, ConnectPalette p) {
    final m = h.hit.message;
    final who = m.senderId.toLowerCase() == h.source.meId.toLowerCase() ? 'Bạn: ' : ((m.senderName ?? '').isNotEmpty ? '${m.senderName}: ' : '');
    final parts = connectHighlightExcerpt(connectMessageExcerpt(m), query);
    final base = TextStyle(fontSize: 13.5, color: p.muted);
    return Text.rich(
      TextSpan(style: base, children: [
        TextSpan(text: who),
        TextSpan(text: parts.before),
        if (parts.match.isNotEmpty) TextSpan(text: parts.match, style: TextStyle(fontWeight: FontWeight.w800, color: p.ink, backgroundColor: p.brandSoft)),
        TextSpan(text: parts.after),
      ]),
      key: Key('searchHitText-${m.id}'),
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
    );
  }
}
