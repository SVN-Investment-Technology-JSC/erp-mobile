import '../../../domain/chat_sticker_logic.dart' show chatStickerSafeText;
import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import '../components/chat_search_clear_button.dart';
import '../../../data/models/chat_models.dart';
import '../../thread/chat_thread_backend.dart';
import '../../../../../core/utils/user_resolver.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

/// BottomSheet tìm tin nhắn trong một hội thoại (`GET /conversations/:id/messages/search?q=`).
/// Trả về `messageId` nếu người dùng chọn 1 kết quả để cuộn tới.
/// [search] là nguồn tìm (chat nội bộ hoặc chat công việc); trang kế dùng `before` = id tin cuối danh sách.
Future<String?> showChatThreadSearchSheet(
  BuildContext context, {
  required Future<ChatSearchPage> Function(String query, {String? before}) search,
}) {
  return showAppModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _ChatThreadSearchSheet(search: search),
  );
}

class _ChatThreadSearchSheet extends StatefulWidget {
  final Future<ChatSearchPage> Function(String query, {String? before}) search;
  const _ChatThreadSearchSheet({required this.search});

  @override
  State<_ChatThreadSearchSheet> createState() => _ChatThreadSearchSheetState();
}

class _ChatThreadSearchSheetState extends State<_ChatThreadSearchSheet> {
  final TextEditingController _queryCtrl = TextEditingController();
  final FocusNode _queryFocus = FocusNode();
  Timer? _debounce;
  bool _loading = false;
  bool _loadingMore = false;
  bool _hasMore = false;
  String _lastQuery = '';
  List<ChatMessage> _results = [];

  @override
  void dispose() {
    _debounce?.cancel();
    _queryCtrl.dispose();
    _queryFocus.dispose();
    super.dispose();
  }

  void _onQueryChanged(String val) {
    _debounce?.cancel();
    final q = val.trim();
    if (q.isEmpty) {
      setState(() {
        _lastQuery = '';
        _results = [];
        _hasMore = false;
        _loading = false;
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 300), () => _search(q));
  }

  Future<void> _search(String q) async {
    setState(() {
      _loading = true;
      _lastQuery = q;
    });
    final page = await widget.search(q);
    if (!mounted || _lastQuery != q) return;
    setState(() {
      _results = page.messages;
      _hasMore = page.hasMore;
      _loading = false;
    });
  }

  Future<void> _loadMore() async {
    if (_loadingMore || !_hasMore || _results.isEmpty || _lastQuery.isEmpty) return;
    setState(() => _loadingMore = true);
    final page = await widget.search(_lastQuery, before: _results.last.id);
    if (!mounted) return;
    setState(() {
      _results = [..._results, ...page.messages];
      _hasMore = page.hasMore;
      _loadingMore = false;
    });
  }

  String _fmtDateTime(String iso) {
    final dt = DateTime.tryParse(iso)?.toLocal();
    if (dt == null) return '';
    return '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')} · ${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: MediaQuery.of(context).size.height * 0.78,
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 38,
              height: 4,
              decoration: BoxDecoration(color: WebPalette.neutral300, borderRadius: BorderRadius.circular(2)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 12, 8),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Tìm tin nhắn trong hội thoại',
                      style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(LucideIcons.x, size: 20, color: WebPalette.neutral500),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: TextField(
                controller: _queryCtrl,
                focusNode: _queryFocus,
                autofocus: true,
                maxLength: 100,
                onChanged: _onQueryChanged,
                decoration: InputDecoration(
                  counterText: '',
                  hintText: 'Nhập từ khoá cần tìm...',
                  prefixIcon: BrandSlotIcon.lucide(MobileIconSlots.chatThreadSearch, LucideIcons.search, size: 18, color: WebPalette.neutral400),
                  suffixIcon: _queryCtrl.text.isNotEmpty
                      ? ChatSearchClearButton(
                          controller: _queryCtrl,
                          focusNode: _queryFocus,
                          onCleared: () => _onQueryChanged(''),
                        )
                      : null,
                  isDense: true,
                  filled: true,
                  fillColor: WebPalette.neutral100,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                ),
              ),
            ),
            const Divider(height: 1, color: WebPalette.neutral200),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
                  : _lastQuery.isEmpty
                  ? const Center(
                      child: Text(
                        'Nhập từ khoá để tìm tin nhắn cũ trong cuộc trò chuyện.',
                        style: TextStyle(fontSize: 13, color: WebPalette.neutral400),
                      ),
                    )
                  : _results.isEmpty
                  ? const Center(
                      child: Text(
                        'Không tìm thấy tin nhắn nào phù hợp.',
                        style: TextStyle(fontSize: 13, color: WebPalette.neutral400),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.all(14),
                      itemCount: _results.length + (_hasMore ? 1 : 0),
                      separatorBuilder: (_, _) => const Divider(height: 14, color: WebPalette.neutral100),
                      itemBuilder: (_, i) {
                        if (i == _results.length) {
                          return Center(
                            child: TextButton(
                              onPressed: _loadingMore ? null : _loadMore,
                              child: _loadingMore
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(strokeWidth: 2),
                                    )
                                  : const Text('Tải thêm kết quả'),
                            ),
                          );
                        }
                        final msg = _results[i];
                        final sender = UserResolver.resolveName(msg.senderId);
                        return InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: () => Navigator.pop(context, msg.id),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        sender,
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w700,
                                          color: WebPalette.neutral900,
                                        ),
                                      ),
                                    ),
                                    Text(
                                      _fmtDateTime(msg.createdAt),
                                      style: const TextStyle(fontSize: 11, color: WebPalette.neutral400),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  msg.body.isNotEmpty ? chatStickerSafeText(msg.body, sticker: msg.sticker) : '[Tệp đính kèm]',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 12.5, color: WebPalette.neutral700, height: 1.35),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
