import 'package:flutter/material.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../domain/connect_models.dart';
import '../../domain/connect_repositories.dart';
import '../connect_style.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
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

/// Nhắc hẹn của hội thoại (đặt cho cả một tin): danh sách, thêm nhanh theo mốc giờ, xoá.
Future<void> showConnectRemindersSheet(
  BuildContext context, {
  required ConnectChatRepository repository,
  required String conversationId,
  String? messageId,
  String? initialTitle,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.white,
    builder: (_) => _RemindersSheet(repository: repository, conversationId: conversationId, messageId: messageId, initialTitle: initialTitle),
  );
}

class _RemindersSheet extends StatefulWidget {
  const _RemindersSheet({required this.repository, required this.conversationId, this.messageId, this.initialTitle});
  final ConnectChatRepository repository;
  final String conversationId;
  final String? messageId;
  final String? initialTitle;

  @override
  State<_RemindersSheet> createState() => _RemindersSheetState();
}

class _RemindersSheetState extends State<_RemindersSheet> {
  List<ConnectReminder> _items = const [];
  late final TextEditingController _title = TextEditingController(text: widget.initialTitle ?? '');
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final l = await widget.repository.listReminders(widget.conversationId);
      if (mounted) setState(() => _items = l);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _add(Duration after) async {
    final title = _title.text.trim().isEmpty ? 'connect.remind.default_title'.tr() : _title.text.trim();
    try {
      await widget.repository.createReminder(widget.conversationId, title: title, remindAt: DateTime.now().add(after), messageId: widget.messageId);
      _title.clear();
      await _load();
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.all(16),
        children: [
          Text('connect.remind.title'.tr(), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: ConnectStyle.ink)),
          const SizedBox(height: 10),
          TextField(key: const Key('remindTitle'), controller: _title, decoration: ConnectStyle.field('connect.remind.what'.tr())),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              ActionChip(key: const Key('remind1h'), label: Text('connect.remind.in_1h'.tr()), materialTapTargetSize: MaterialTapTargetSize.padded, onPressed: () => _add(const Duration(hours: 1))),
              ActionChip(key: const Key('remind3h'), label: Text('connect.remind.in_3h'.tr()), materialTapTargetSize: MaterialTapTargetSize.padded, onPressed: () => _add(const Duration(hours: 3))),
              ActionChip(key: const Key('remindTomorrow'), label: Text('connect.remind.tomorrow'.tr()), materialTapTargetSize: MaterialTapTargetSize.padded, onPressed: () => _add(const Duration(days: 1))),
            ],
          ),
          const Divider(height: 24),
          if (_items.isEmpty) Text('connect.remind.empty'.tr(), style: const TextStyle(color: ConnectStyle.muted)),
          for (final r in _items)
            ListTile(
              key: Key('reminder_${r.id}'),
              contentPadding: EdgeInsets.zero,
              title: Text(r.title, maxLines: 2, overflow: TextOverflow.ellipsis),
              subtitle: Text(connectShortTime(r.remindAt)),
              trailing: IconButton(
                tooltip: 'connect.common.cancel'.tr(),
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                icon: BrandSlotIcon.lucide(MobileIconSlots.connectReminderDelete, LucideIcons.trash2),
                onPressed: () async {
                  await widget.repository.deleteReminder(r.id);
                  await _load();
                },
              ),
            ),
          if (_failed) Text('connect.inbox.error'.tr(), style: const TextStyle(color: ConnectStyle.danger, fontSize: 13)),
        ],
      ),
    );
  }
}
