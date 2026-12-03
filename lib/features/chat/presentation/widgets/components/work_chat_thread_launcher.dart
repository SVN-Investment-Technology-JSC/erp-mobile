import 'package:flutter/material.dart';
import '../../../../workspace/data/services/workspace_service.dart';
import '../../screens/chat_thread_screen.dart';
import '../../thread/work_chat_thread_backend.dart';

/// Mở luồng chat công việc / Trao đổi chung của dự án bằng khung chat dùng chung ([ChatThreadScreen]).
/// [title] là tên gợi nhớ của mình (nếu có) hoặc "MÃ · Tên công việc"; [subtitle] là dự án (web `WorkThreadView`).
Future<void> openWorkChatThread(
  BuildContext context, {
  required WorkChatChannel channel,
  required WorkspaceService workspace,
  required String title,
  String subtitle = '',
}) {
  final backend = WorkChatThreadBackend(channel: channel, workspace: workspace);
  return Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) =>
          ChatThreadScreen(conversation: backend.conversation, title: title, subtitle: subtitle, backend: backend),
    ),
  );
}
