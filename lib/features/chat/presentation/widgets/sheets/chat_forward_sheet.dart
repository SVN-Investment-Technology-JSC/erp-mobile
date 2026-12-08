import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';
import '../../thread/chat_names.dart';
import '../../thread/chat_search_rank.dart';
import '../components/chat_search_clear_button.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../data/models/chat_models.dart';
import '../../providers/chat_provider.dart';
import '../../../../../core/utils/user_resolver.dart';

/// BottomSheet chuyển tiếp 1 tin nhắn sang tối đa 5 hội thoại khác (`POST /messages/:id/forward`).
/// [forward] thực hiện việc chuyển tiếp (chat nội bộ gọi API chuyển tiếp, chat công việc gửi lại phần chữ).
Future<bool> showChatForwardSheet(
  BuildContext context, {
  required ChatMessage message,
  required String currentConversationId,
  required Future<({bool ok, String? error})> Function(List<String> conversationIds) forward,
}) async {
  final res = await showAppModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _ChatForwardSheet(message: message, currentConversationId: currentConversationId, forward: forward),
  );
  return res == true;
}

class _ChatForwardSheet extends StatefulWidget {
  final ChatMessage message;
  final String currentConversationId;
  final Future<({bool ok, String? error})> Function(List<String> conversationIds) forward;

  const _ChatForwardSheet({required this.message, required this.currentConversationId, required this.forward});

  @override
  State<_ChatForwardSheet> createState() => _ChatForwardSheetState();
}

class _ChatForwardSheetState extends State<_ChatForwardSheet> {
  final TextEditingController _searchCtrl = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  final Set<String> _selectedIds = {};
  String _query = '';
  bool _sending = false;

  @override
  void dispose() {
    _searchCtrl.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  String _titleOf(ChatConversation conv, ChatProvider chat) {
    if (conv.kind == 'company') return conv.title?.isNotEmpty == true ? conv.title! : 'Tất cả nội bộ';
    if (conv.kind == 'group') return conv.title?.isNotEmpty == true ? conv.title! : 'Nhóm thảo luận';
    final peerId = conv.peerUserId;
    final alias = chat.aliasOf(peerId);
    if (alias != null && alias.isNotEmpty) return alias;
    if ((conv.title ?? '').trim().isNotEmpty) return conv.title!.trim();
    if (peerId != null && peerId.isNotEmpty) {
      final p = chat.personById(peerId);
      if (p != null && p.fullName.isNotEmpty) return p.fullName;
      return UserResolver.resolveName(peerId);
    }
    return 'Hội thoại';
  }

  Future<void> _submit() async {
    if (_selectedIds.isEmpty || _sending) return;
    setState(() => _sending = true);
    final res = await widget.forward(_selectedIds.toList());
    if (!mounted) return;
    setState(() => _sending = false);
    if (res.ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Đã chuyển tiếp tin nhắn tới ${_selectedIds.length} hội thoại.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      Navigator.pop(context, true);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res.error ?? 'Không thể chuyển tiếp tin nhắn.'),
          backgroundColor: const Color(0xFFDC2626),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final chat = context.watch<ChatProvider>();
    final targets = rankedSearch<ChatConversation>(
      chat.conversations.where((c) => c.id != widget.currentConversationId),
      _query,
      names: (c) => [_titleOf(c, chat), ChatNames.searchText(c.peerUserId, c.title)],
    );

    return Container(
      height: MediaQuery.of(context).size.height * 0.75,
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
              decoration: BoxDecoration(color: const Color(0xFFCBD5E1), borderRadius: BorderRadius.circular(2)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 12, 8),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Chuyển tiếp tin nhắn (tối đa 5)',
                      style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, size: 20, color: Color(0xFF64748B)),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: TextField(
                controller: _searchCtrl,
                focusNode: _searchFocus,
                onChanged: (v) => setState(() => _query = v),
                decoration: InputDecoration(
                  hintText: 'Tìm hội thoại đích...',
                  suffixIcon: _query.isNotEmpty
                      ? ChatSearchClearButton(
                          controller: _searchCtrl,
                          focusNode: _searchFocus,
                          onCleared: () => setState(() => _query = ''),
                        )
                      : null,
                  prefixIcon: const Icon(Icons.search_rounded, size: 18, color: Color(0xFF94A3B8)),
                  isDense: true,
                  filled: true,
                  fillColor: const Color(0xFFF1F5F9),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                ),
              ),
            ),
            const Divider(height: 1, color: Color(0xFFE2E8F0)),
            Expanded(
              child: targets.isEmpty
                  ? const Center(
                      child: Text(
                        'Không có hội thoại phù hợp.',
                        style: TextStyle(fontSize: 13, color: Color(0xFF94A3B8)),
                      ),
                    )
                  : ListView.builder(
                      itemCount: targets.length,
                      itemBuilder: (_, i) {
                        final conv = targets[i];
                        final title = _titleOf(conv, chat);
                        final checked = _selectedIds.contains(conv.id);
                        return CheckboxListTile(
                          dense: true,
                          value: checked,
                          title: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500),
                          ),
                          subtitle: Text(
                            conv.kind == 'group'
                                ? 'Nhóm · ${conv.memberCount} thành viên'
                                : (conv.kind == 'company' ? 'Kênh toàn công ty' : 'Trò chuyện 1-1'),
                            style: const TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
                          ),
                          onChanged: (v) {
                            setState(() {
                              if (v == true) {
                                if (_selectedIds.length < 5) _selectedIds.add(conv.id);
                              } else {
                                _selectedIds.remove(conv.id);
                              }
                            });
                          },
                        );
                      },
                    ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(top: BorderSide(color: Color(0xFFE2E8F0))),
              ),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: (_selectedIds.isEmpty || _sending) ? null : _submit,
                  icon: _sending
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(Icons.forward_rounded, size: 18),
                  label: Text(
                    _selectedIds.isEmpty ? 'Chọn hội thoại để chuyển tiếp' : 'Chuyển tiếp (${_selectedIds.length})',
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
