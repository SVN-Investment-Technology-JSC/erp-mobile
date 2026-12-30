import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../../core/realtime/realtime_service.dart';
import '../../../data/models/workspace_models.dart';
import '../../../../auth/presentation/providers/auth_provider.dart';
import '../../../data/services/workspace_service.dart';
import '../../../../../core/utils/user_resolver.dart';
import '../../../../chat/presentation/thread/work_chat_thread_backend.dart' show WorkChatChannel;
import '../../../../chat/presentation/widgets/components/work_chat_thread_launcher.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Mở trao đổi của công việc hoặc dự án (`entityType`: `'work_item'` | `'project'`) bằng khung chat kiểu Messenger
/// dùng chung với chat nội bộ (trả lời, biểu cảm, ghim, tìm tin, chuyển tiếp, đã xem, đang nhập...), giống web.
Future<void> showWorkspaceTaskChatSheet(
  BuildContext context, {
  required StandaloneTaskItem task,
  required WorkspaceService service,
  String entityType = 'work_item',
}) {
  final isProject = entityType == 'project';
  final title = isProject
      ? 'Trao đổi chung'
      : (task.code.isNotEmpty ? '${task.code} · ${task.title}' : task.title);
  final projectLabel = [task.projectCode ?? '', task.projectName ?? ''].where((e) => e.isNotEmpty).join(' · ');
  return openWorkChatThread(
    context,
    channel: WorkChatChannel(
      entityType: entityType,
      entityId: task.id,
      projectId: isProject ? task.id : (task.projectId ?? ''),
      code: isProject ? '' : task.code,
      title: isProject ? 'Trao đổi chung' : task.title,
      projectLabel: projectLabel,
    ),
    workspace: service,
    title: title,
    subtitle: projectLabel,
  );
}

/// Lối vào trao đổi của công việc ngay trong màn chi tiết (đặt trên "Lịch sử hoạt động"): tin mới nhất + số tin, bấm là mở
/// khung chat dùng chung ([ChatThreadScreen]) như mọi khung chat (menu tin nhấn giữ, thả cảm xúc, trả lời, ghim, "✓ Đã gửi / Đã xem",
/// ô soạn). Không tự vẽ bong bóng / menu / ô soạn riêng nữa (chuẩn thao tác chat, docs/chat-thao-tac-chuan.md).
class WorkspaceTaskChatPanel extends StatefulWidget {
  final StandaloneTaskItem task;
  final WorkspaceService service;
  const WorkspaceTaskChatPanel({super.key, required this.task, required this.service});

  @override
  State<WorkspaceTaskChatPanel> createState() => _WorkspaceTaskChatPanelState();
}

class _WorkspaceTaskChatPanelState extends State<WorkspaceTaskChatPanel> {
  bool _loading = true;
  ProjectChatMessage? _last;
  int _count = 0;
  bool _hasMore = false;
  VoidCallback? _offRealtime;
  Timer? _realtimeTimer;

  @override
  void initState() {
    super.initState();
    _load();
    _offRealtime = RealtimeService.instance.listen(
      'workspace.chat.changed',
      (data) {
        final change = data['change']?.toString() ?? '';
        if (change == 'read' || change == 'prefs') return;
        if (data['entityType'] != 'work_item' || data['entityId'] != widget.task.id) return;
        _realtimeTimer?.cancel();
        _realtimeTimer = Timer(const Duration(milliseconds: 400), () {
          if (mounted) _load();
        });
      },
      onReconnected: () {
        if (mounted) _load();
      },
    );
  }

  @override
  void dispose() {
    _offRealtime?.call();
    _realtimeTimer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final thread = await widget.service.getChatThread('work_item', widget.task.id);
      if (!mounted) return;
      final visible = thread.messages.where((m) => !m.isDeleted).toList();
      setState(() {
        _last = visible.isEmpty ? null : visible.last;
        _count = visible.length;
        _hasMore = thread.hasMore;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _open() async {
    await showWorkspaceTaskChatSheet(context, task: widget.task, service: widget.service);
    if (mounted) _load();
  }

  String _preview(ProjectChatMessage m) {
    final me = AuthProvider.instance?.userId;
    final who = me != null && m.createdBy == me ? 'Bạn' : UserResolver.resolveName(m.createdBy);
    final body = m.body.trim().isNotEmpty
        ? m.body.trim().replaceAll(RegExp(r'\s+'), ' ')
        : ({...m.attachmentDocumentIds, ?m.attachmentDocumentId}.isNotEmpty ? '[Tệp đính kèm]' : '');
    return '$who: $body';
  }

  String _time(ProjectChatMessage m) {
    final at = DateTime.tryParse(m.createdAt)?.toLocal();
    if (at == null) return '';
    final now = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    final clock = '${two(at.hour)}:${two(at.minute)}';
    return at.year == now.year && at.month == now.month && at.day == now.day ? clock : '${two(at.day)}/${two(at.month)} $clock';
  }

  @override
  Widget build(BuildContext context) {
    final last = _last;
    final count = _count == 0 ? '' : (_hasMore ? '$_count+' : '$_count');
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: _open,
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: WebPalette.neutral200),
          ),
          child: Row(
            children: [
              const Icon(LucideIcons.messageCircle, size: 20, color: WebPalette.info500),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        const Text('Trao đổi', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: WebPalette.neutral900)),
                        if (count.isNotEmpty) ...[
                          const SizedBox(width: 6),
                          Text(count, style: const TextStyle(fontSize: 12, color: WebPalette.neutral500)),
                        ],
                        const Spacer(),
                        if (last != null) Text(_time(last), style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral400)),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      _loading ? 'Đang tải…' : (last == null ? 'Chưa có tin nhắn' : _preview(last)),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12.5, color: WebPalette.neutral600, height: 1.35),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 4),
              const Icon(LucideIcons.chevronRight, size: 18, color: WebPalette.neutral400),
            ],
          ),
        ),
      ),
    );
  }
}
