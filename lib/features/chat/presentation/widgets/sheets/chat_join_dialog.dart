import 'package:flutter/material.dart';
import '../../../data/models/chat_group_models.dart';
import '../../../data/models/chat_models.dart';
import '../../../data/services/chat_group_service.dart';
import '../../../data/services/chat_service.dart';
import '../../screens/chat_thread_screen.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';

/// Hộp "Tham gia nhóm" khi mở liên kết mời `/dashboard#chat/join/<mã>`: xem trước nhóm rồi vào ngay hoặc gửi yêu cầu chờ duyệt.
Future<void> showChatJoinDialog(BuildContext context, String token) {
  return showDialog<void>(
    context: context,
    builder: (_) => ChatJoinDialog(token: token),
  );
}

class ChatJoinDialog extends StatefulWidget {
  final String token;
  const ChatJoinDialog({super.key, required this.token});

  @override
  State<ChatJoinDialog> createState() => _ChatJoinDialogState();
}

class _ChatJoinDialogState extends State<ChatJoinDialog> {
  final _service = ChatGroupService.instance;
  ChatJoinPreview? _preview;
  String? _error;
  bool _busy = false;
  bool _requested = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final res = await _service.joinPreview(widget.token);
    if (!mounted) return;
    setState(() {
      _preview = res.data;
      _error = res.error;
    });
  }

  Future<void> _openGroup(ChatConversation? conv, String title) async {
    final target = conv ?? await ChatService().getConversation(_preview!.conversationId);
    if (!mounted || target == null) return;
    final navigator = Navigator.of(context);
    navigator.pop();
    await navigator.push<void>(
      MaterialPageRoute(
        builder: (_) => ChatThreadScreen(conversation: target, title: target.title ?? title),
      ),
    );
  }

  Future<void> _join() async {
    setState(() => _busy = true);
    final res = await _service.join(widget.token);
    if (!mounted) return;
    setState(() => _busy = false);
    if (!res.ok) {
      setState(() => _error = res.error);
      return;
    }
    if (res.data!.status == 'pending') {
      setState(() => _requested = true);
      return;
    }
    await _openGroup(res.data!.conversation, _preview?.title ?? 'Nhóm');
  }

  @override
  Widget build(BuildContext context) {
    final p = _preview;
    final pending = _requested || (p?.pending ?? false);
    return AlertDialog(
      title: const Text('Tham gia nhóm', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
      content: p == null
          ? (_error != null
                ? Text(_error!, key: const Key('joinError'))
                : const SizedBox(height: 48, child: Center(child: CircularProgressIndicator(strokeWidth: 2))))
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(p.title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text('${p.memberCount} thành viên', style: const TextStyle(color: WebPalette.neutral500)),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(_error!, style: const TextStyle(color: Colors.redAccent)),
                  ),
                if (pending) const Padding(padding: EdgeInsets.only(top: 8), child: Text('Đã gửi yêu cầu, chờ trưởng/phó nhóm duyệt.')),
              ],
            ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Đóng')),
        if (p != null && p.joined)
          ElevatedButton(key: const Key('joinOpen'), onPressed: () => _openGroup(null, p.title), child: const Text('Mở nhóm'))
        else if (p != null && !pending)
          ElevatedButton(
            key: const Key('joinConfirm'),
            onPressed: _busy ? null : _join,
            child: Text(p.requiresApproval ? 'Gửi yêu cầu' : 'Tham gia'),
          ),
      ],
    );
  }
}
