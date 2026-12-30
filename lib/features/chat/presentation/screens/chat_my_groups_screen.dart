import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:provider/provider.dart';

import '../../../../core/theme/colors.dart';
import '../../../../shared/utils/search_highlight.dart';
import '../../data/models/chat_models.dart';
import '../../data/services/chat_service.dart';
import '../providers/chat_provider.dart';
import '../thread/chat_saved_internal.dart' show internalConversationTitle;
import '../widgets/components/chat_attachment_widgets.dart' show ChatConversationAvatar;
import '../widgets/components/chat_global_search_view.dart' show kChatSearchHighlight;
import '../widgets/components/chat_search_clear_button.dart';
import 'chat_thread_screen.dart';

/// Mở khung chat của một nhóm từ "Nhóm của tôi".
typedef ChatGroupOpener = Future<void> Function(BuildContext context, ChatConversation group, String title);

/// "Nhóm của tôi (N)": mọi nhóm mình đang là thành viên (`GET chat/groups`), kể cả nhóm đã "Ẩn trò chuyện" (nhãn "Đã ẩn"); ô tìm không dấu.
class ChatMyGroupsScreen extends StatefulWidget {
  const ChatMyGroupsScreen({super.key, this.api, this.onLoaded, this.open});

  /// Vắng: `ChatService().search`.
  final ChatSearchApi? api;

  /// Báo danh sách vừa tải (menu ⋯ cập nhật số nhóm).
  final ValueChanged<ChatMyGroups>? onLoaded;

  /// Vắng: mở `ChatThreadScreen`.
  final ChatGroupOpener? open;

  @override
  State<ChatMyGroupsScreen> createState() => _ChatMyGroupsScreenState();
}

class _ChatMyGroupsScreenState extends State<ChatMyGroupsScreen> {
  final TextEditingController _search = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  String _q = '';
  ChatMyGroups? _data;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load(initial: true);
  }

  @override
  void dispose() {
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  Future<void> _load({bool initial = false}) async {
    if (!initial) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final data = await (widget.api ?? ChatService().search).groups();
      if (!mounted) return;
      setState(() {
        _data = data;
        _loading = false;
      });
      widget.onLoaded?.call(data);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e is ChatActionException ? e.message : 'Không tải được danh sách nhóm.';
      });
    }
  }

  Future<void> _open(ChatConversation group, String title) async {
    final open = widget.open;
    if (open != null) return open(context, group, title);
    await Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => ChatThreadScreen(conversation: group, title: title)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final chat = context.watch<ChatProvider>();
    final data = _data;
    final all = data?.groups ?? const <ChatConversation>[];
    final rows = [
      for (final g in all) (group: g, title: internalConversationTitle(g, chat)),
    ].where((r) => containsFolded(r.title, _q)).toList();

    final Widget body;
    if (data == null && _loading) {
      body = const Center(child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.emerald));
    } else if (data == null && _error != null) {
      body = _message(LucideIcons.wifiOff, _error!, retry: true);
    } else if (all.isEmpty) {
      body = _message(LucideIcons.usersRound, 'Chưa có nhóm nào');
    } else if (rows.isEmpty) {
      body = _message(LucideIcons.searchX, 'Không tìm thấy nhóm');
    } else {
      body = ListView.builder(
        key: const Key('myGroupsList'),
        physics: const AlwaysScrollableScrollPhysics(),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.only(bottom: 24),
        itemCount: rows.length,
        itemBuilder: (_, i) => _row(rows[i].group, rows[i].title, data!.hiddenIds.contains(rows[i].group.id)),
      );
    }

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0.5,
        title: Text(
          data == null ? 'Nhóm của tôi' : 'Nhóm của tôi (${all.length})',
          key: const Key('myGroupsTitle'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: WebPalette.neutral900),
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
            child: Container(
              constraints: const BoxConstraints(minHeight: 40),
              decoration: BoxDecoration(color: WebPalette.neutral100, borderRadius: BorderRadius.circular(12)),
              child: TextField(
                key: const Key('myGroupsSearch'),
                controller: _search,
                focusNode: _searchFocus,
                onChanged: (v) => setState(() => _q = v.trim()),
                decoration: InputDecoration(
                  prefixIcon: const Icon(LucideIcons.search, size: 20, color: WebPalette.neutral400),
                  suffixIcon: _q.isEmpty
                      ? null
                      : ChatSearchClearButton(controller: _search, focusNode: _searchFocus, onCleared: () => setState(() => _q = '')),
                  hintText: 'Tìm nhóm',
                  hintStyle: const TextStyle(fontSize: 13, color: WebPalette.neutral400),
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(vertical: 9),
                ),
              ),
            ),
          ),
          if (_loading && data != null) const LinearProgressIndicator(minHeight: 2, color: AppColors.emerald, backgroundColor: Colors.transparent),
          Expanded(child: RefreshIndicator(onRefresh: () => _load(), color: AppColors.emerald, child: body)),
        ],
      ),
    );
  }

  Widget _message(IconData icon, String text, {bool retry = false}) => ListView(
    physics: const AlwaysScrollableScrollPhysics(),
    children: [
      Padding(
        key: const Key('myGroupsMessage'),
        padding: const EdgeInsets.fromLTRB(32, 48, 32, 24),
        child: Column(
          children: [
            Icon(icon, size: 30, color: WebPalette.neutral400),
            const SizedBox(height: 10),
            Text(text, textAlign: TextAlign.center, style: const TextStyle(fontSize: 13.5, color: WebPalette.neutral500)),
            if (retry)
              TextButton(
                key: const Key('myGroupsRetry'),
                onPressed: () => _load(),
                style: TextButton.styleFrom(foregroundColor: AppColors.emerald),
                child: const Text('Thử lại', style: TextStyle(fontWeight: FontWeight.w700)),
              ),
          ],
        ),
      ),
    ],
  );

  Widget _row(ChatConversation g, String title, bool hidden) => InkWell(
    key: Key('myGroup_${g.id}'),
    onTap: () => _open(g, title),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          ChatConversationAvatar(conversation: g, displayName: title, size: 44),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text.rich(
                  TextSpan(children: highlightSearchSpans(title, _q, highlight: kChatSearchHighlight)),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: WebPalette.neutral900),
                ),
                const SizedBox(height: 2),
                Text('${g.memberCount} thành viên', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, color: WebPalette.neutral500)),
              ],
            ),
          ),
          if (hidden) ...[
            const SizedBox(width: 8),
            Container(
              key: Key('myGroupHidden_${g.id}'),
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(color: WebPalette.neutral100, borderRadius: BorderRadius.circular(6)),
              child: const Text('Đã ẩn', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: WebPalette.neutral500)),
            ),
          ],
        ],
      ),
    ),
  );
}
