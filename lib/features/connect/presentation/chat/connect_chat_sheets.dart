import 'package:flutter/material.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../../chat/data/models/chat_models.dart' show ChatReminder;
import '../../../chat/presentation/widgets/components/chat_info_kit.dart';
import '../../../chat/presentation/widgets/sheets/chat_reminders_sheet.dart';
import '../../data/api/connect_http.dart' show ConnectApiException;
import '../../domain/connect_models.dart';
import '../../domain/connect_repositories.dart';
import '../connect_style.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

/// Chuyển tiếp một tin sang tối đa 5 hội thoại KHÁC CỦA KÊNH KHÁCH (cùng doanh nghiệp). Không có đường sang chat nội bộ ERP.
Future<bool> showConnectForwardSheet(
  BuildContext context, {
  required ConnectChatRepository repository,
  required String messageId,
  required String currentConversationId,
}) async {
  final res = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.white,
    builder: (_) => _ForwardSheet(repository: repository, messageId: messageId, currentConversationId: currentConversationId),
  );
  return res == true;
}

class _ForwardSheet extends StatefulWidget {
  const _ForwardSheet({required this.repository, required this.messageId, required this.currentConversationId});
  final ConnectChatRepository repository;
  final String messageId;
  final String currentConversationId;

  @override
  State<_ForwardSheet> createState() => _ForwardSheetState();
}

class _ForwardSheetState extends State<_ForwardSheet> {
  List<ConnectConversation> _items = const [];
  final Set<String> _picked = {};
  bool _busy = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    widget.repository.listConversations().then((l) {
      if (mounted) setState(() => _items = [for (final c in l) if (c.id != widget.currentConversationId) c]);
    }).catchError((_) {
      if (mounted) setState(() => _failed = true);
    });
  }

  Future<void> _send() async {
    if (_picked.isEmpty || _busy) return;
    setState(() { _busy = true; _failed = false; });
    try {
      await widget.repository.forwardMessage(widget.messageId, _picked.toList());
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (mounted) setState(() { _busy = false; _failed = true; });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Row(children: [Expanded(child: Text('connect.forward.title'.tr(), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: ConnectStyle.ink)))]),
        ),
        Flexible(
          child: ListView(
            shrinkWrap: true,
            children: [
              if (_items.isEmpty) Padding(padding: const EdgeInsets.all(24), child: Text('connect.forward.empty'.tr(), textAlign: TextAlign.center, style: const TextStyle(color: ConnectStyle.muted))),
              for (final c in _items)
                CheckboxListTile(
                  key: Key('forward_${c.id}'),
                  value: _picked.contains(c.id),
                  onChanged: (v) => setState(() {
                    if (v == true && _picked.length < 5) _picked.add(c.id);
                    if (v != true) _picked.remove(c.id);
                  }),
                  secondary: ConnectAvatar(name: c.title, group: c.isGroup, size: 40),
                  title: Text(c.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                  controlAffinity: ListTileControlAffinity.trailing,
                ),
            ],
          ),
        ),
        if (_failed) Padding(padding: const EdgeInsets.all(8), child: Text('connect.inbox.error'.tr(), style: const TextStyle(color: ConnectStyle.danger, fontSize: 13))),
        Padding(
          padding: const EdgeInsets.all(16),
          child: FilledButton(key: const Key('forwardSend'), style: ConnectStyle.primaryButton(), onPressed: _picked.isEmpty || _busy ? null : _send, child: Text('connect.forward.send'.tr(args: {'n': _picked.length}))),
        ),
      ],
    );
  }
}

/// Nhắc hẹn của kênh khách qua [ConnectChatRepository] (nhân viên, khách, tài khoản ERP làm khách): lỗi máy chủ thành lời nhắn tiếng Việt.
class ConnectRemindersApi implements ChatRemindersApi {
  const ConnectRemindersApi(this.repository);
  final ConnectChatRepository repository;

  static String _error(Object e, String fallback) {
    if (e is ConnectApiException) {
      if (e.status == 503) return 'Nhắc hẹn chưa sẵn sàng, thử lại sau.';
      final m = e.message?.trim() ?? '';
      if (m.isNotEmpty) return m;
    }
    return fallback;
  }

  @override
  Future<List<ChatReminder>> list(String conversationId) async {
    try {
      return await repository.listReminders(conversationId);
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<ChatReminderResult> create(String conversationId, {required String title, required String remindAt, String repeat = 'NONE', String audience = 'SELF', String? messageId}) async {
    final at = DateTime.tryParse(remindAt);
    if (at == null) return (reminder: null, error: 'Giờ hẹn không hợp lệ.');
    try {
      final r = await repository.createReminder(conversationId, title: title, remindAt: at, repeat: repeat, audience: audience, messageId: messageId);
      return (reminder: r, error: null);
    } catch (e) {
      return (reminder: null, error: _error(e, 'Không thể tạo nhắc hẹn.'));
    }
  }

  @override
  Future<ChatReminderResult> update(String reminderId, {String? title, String? remindAt, String? repeat, String? audience, bool? done}) async {
    try {
      final r = await repository.updateReminder(
        reminderId,
        title: title,
        remindAt: remindAt == null ? null : DateTime.tryParse(remindAt),
        repeat: repeat,
        audience: audience,
        done: done,
      );
      return (reminder: r, error: null);
    } catch (e) {
      return (reminder: null, error: _error(e, 'Không thể cập nhật nhắc hẹn.'));
    }
  }

  @override
  Future<bool> delete(String reminderId) async {
    try {
      await repository.deleteReminder(reminderId);
      return true;
    } catch (_) {
      return false;
    }
  }
}

/// Nhắc hẹn của hội thoại kênh khách: cùng hộp nhắc hẹn với chat nội bộ (danh sách, tạo / sửa / xong / xoá, lặp lại). "Nhắc tôi" cho mọi người,
/// "Cả cuộc" chỉ nhân viên ([ConnectChatCapabilities.reminderAll]). [messageId]: "Nhắc về tin này".
Future<void> showConnectRemindersSheet(
  BuildContext context, {
  required ConnectChatRepository repository,
  required String conversationId,
  String? messageId,
  String? initialTitle,
}) => showChatRemindersSheet(
  context,
  conversationId: conversationId,
  initialMessageId: messageId,
  initialTitle: initialTitle,
  api: ConnectRemindersApi(repository),
  look: ChatRemindersLook.connect(staff: repository.capabilities.reminderAll),
);

/// Mục "Nhắc hẹn" ở màn thông tin hội thoại kênh khách (nhóm, 1-1 phía khách, Thông tin khách phía nhân viên); ẩn khi nguồn chưa có nhắc hẹn.
class ConnectRemindersInfoCard extends StatelessWidget {
  const ConnectRemindersInfoCard({super.key, required this.repository, required this.conversationId});
  final ConnectChatRepository repository;
  final String conversationId;

  @override
  Widget build(BuildContext context) {
    if (!repository.capabilities.reminders) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: ChatInfoCard(
        children: [
          ChatInfoTile(
            key: const Key('infoReminders'),
            slot: MobileIconSlots.chatReminderList,
            icon: LucideIcons.alarmClock,
            title: 'Nhắc hẹn',
            onTap: () => showConnectRemindersSheet(context, repository: repository, conversationId: conversationId),
          ),
        ],
      ),
    );
  }
}
