import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';
import 'package:flutter/material.dart';
import '../../../data/models/chat_models.dart';
import '../../../data/services/chat_service.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

/// BottomSheet quản lý nhắc hẹn của hội thoại (GET/POST/PATCH/DELETE `/reminders/...` — 1:1 Web).
Future<void> showChatRemindersSheet(
  BuildContext context, {
  required String conversationId,
  String? initialMessageId,
  String? initialTitle,
}) {
  return showAppModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _ChatRemindersSheet(
      conversationId: conversationId,
      initialMessageId: initialMessageId,
      initialTitle: initialTitle,
    ),
  );
}

class _ChatRemindersSheet extends StatefulWidget {
  final String conversationId;
  final String? initialMessageId;
  final String? initialTitle;

  const _ChatRemindersSheet({required this.conversationId, this.initialMessageId, this.initialTitle});

  @override
  State<_ChatRemindersSheet> createState() => _ChatRemindersSheetState();
}

class _ChatRemindersSheetState extends State<_ChatRemindersSheet> {
  bool _loading = true;
  List<ChatReminder> _reminders = [];

  @override
  void initState() {
    super.initState();
    _load();
    if (widget.initialMessageId != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _openEditor(initialMessageId: widget.initialMessageId, initialTitle: widget.initialTitle);
        }
      });
    }
  }

  Future<void> _load() async {
    if (mounted) setState(() => _loading = true);
    final list = await ChatService().getReminders(widget.conversationId);
    if (!mounted) return;
    setState(() {
      _reminders = list;
      _loading = false;
    });
  }

  Future<void> _openEditor({ChatReminder? existing, String? initialMessageId, String? initialTitle}) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _ChatReminderEditorDialog(
        conversationId: widget.conversationId,
        existing: existing,
        initialMessageId: initialMessageId,
        initialTitle: initialTitle,
      ),
    );
    if (saved == true && mounted) {
      await _load();
    }
  }

  Future<void> _toggleDone(ChatReminder r) async {
    final res = await ChatService().updateReminder(r.id, done: !r.done);
    if (!mounted) return;
    if (res.reminder != null) {
      await _load();
    } else if (res.error != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res.error!),
          backgroundColor: WebPalette.danger500,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _delete(ChatReminder r) async {
    final ok = await ChatService().deleteReminder(r.id);
    if (!mounted) return;
    if (ok) {
      await _load();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Không thể xoá nhắc hẹn.'),
          backgroundColor: WebPalette.danger500,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  String _fmtAt(String iso) {
    final dt = DateTime.tryParse(iso)?.toLocal();
    if (dt == null) return iso;
    return '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')} · ${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year}';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: MediaQuery.of(context).size.height * 0.76,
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
                  BrandSlotIcon.lucide(MobileIconSlots.chatReminderList, LucideIcons.alarmClock, size: 19, color: WebPalette.info500),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Nhắc hẹn trong hội thoại',
                      style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
                    ),
                  ),
                  FilledButton.icon(
                    onPressed: () => _openEditor(),
                    icon: BrandSlotIcon.lucide(MobileIconSlots.chatReminderCreate, LucideIcons.plus, size: 16),
                    label: const Text('Tạo nhắc', style: TextStyle(fontSize: 12)),
                    style: FilledButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: WebPalette.neutral200),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
                  : _reminders.isEmpty
                  ? const Center(
                      child: Text(
                        'Chưa có nhắc hẹn nào trong hội thoại này.',
                        style: TextStyle(fontSize: 13, color: WebPalette.neutral400),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.all(14),
                      itemCount: _reminders.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (_, i) {
                        final r = _reminders[i];
                        return Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: r.done ? WebPalette.neutral50 : Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: r.done ? WebPalette.neutral200 : WebPalette.info200Xbfdbfe),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Checkbox(
                                value: r.done,
                                visualDensity: VisualDensity.compact,
                                onChanged: (_) => _toggleDone(r),
                              ),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      r.title,
                                      style: TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w700,
                                        color: r.done ? WebPalette.neutral400 : WebPalette.neutral900,
                                        decoration: r.done ? TextDecoration.lineThrough : null,
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      '${_fmtAt(r.remindAt)} · ${ChatReminder.repeatLabel(r.repeat)}',
                                      style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral600),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '${r.audience == 'ALL' ? 'Báo cả hội thoại' : 'Chỉ báo mình tôi'}${r.createdByName.isNotEmpty ? ' · Tạo bởi ${r.createdByName}' : ''}',
                                      style: const TextStyle(fontSize: 11, color: WebPalette.neutral500),
                                    ),
                                  ],
                                ),
                              ),
                              if (r.canManage) ...[
                                IconButton(
                                  icon: BrandSlotIcon.lucide(MobileIconSlots.chatReminderEdit, LucideIcons.pencil, size: 18, color: WebPalette.neutral500),
                                  visualDensity: VisualDensity.compact,
                                  onPressed: () => _openEditor(existing: r),
                                ),
                                IconButton(
                                  icon: BrandSlotIcon.lucide(MobileIconSlots.chatReminderDelete, LucideIcons.trash2, size: 18, color: WebPalette.danger500),
                                  visualDensity: VisualDensity.compact,
                                  onPressed: () => _delete(r),
                                ),
                              ],
                            ],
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

class _ChatReminderEditorDialog extends StatefulWidget {
  final String conversationId;
  final ChatReminder? existing;
  final String? initialMessageId;
  final String? initialTitle;

  const _ChatReminderEditorDialog({
    required this.conversationId,
    this.existing,
    this.initialMessageId,
    this.initialTitle,
  });

  @override
  State<_ChatReminderEditorDialog> createState() => _ChatReminderEditorDialogState();
}

class _ChatReminderEditorDialogState extends State<_ChatReminderEditorDialog> {
  late final TextEditingController _titleCtrl;
  late DateTime _remindAt;
  late String _repeat;
  late String _audience;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _titleCtrl = TextEditingController(text: e?.title ?? widget.initialTitle ?? '');
    _remindAt =
        (e != null ? DateTime.tryParse(e.remindAt)?.toLocal() : null) ?? DateTime.now().add(const Duration(hours: 1));
    _repeat = e?.repeat ?? 'NONE';
    _audience = e?.audience ?? 'SELF';
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDateTime() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: _remindAt.isBefore(now) ? now : _remindAt,
      firstDate: now,
      lastDate: DateTime(now.year + 5, now.month, now.day),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(_remindAt));
    if (time == null || !mounted) return;
    setState(() {
      _remindAt = DateTime(date.year, date.month, date.day, time.hour, time.minute);
    });
  }

  Future<void> _submit() async {
    final title = _titleCtrl.text.trim();
    if (title.isEmpty) {
      setState(() => _error = 'Nhập nội dung nhắc hẹn.');
      return;
    }
    if (!_remindAt.isAfter(DateTime.now())) {
      setState(() => _error = 'Giờ hẹn phải ở tương lai.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final isoUtc = _remindAt.toUtc().toIso8601String();
    final e = widget.existing;
    final res = e == null
        ? await ChatService().createReminder(
            widget.conversationId,
            title: title,
            remindAt: isoUtc,
            repeat: _repeat,
            audience: _audience,
            messageId: widget.initialMessageId,
          )
        : await ChatService().updateReminder(
            e.id,
            title: title,
            remindAt: isoUtc,
            repeat: _repeat,
            audience: _audience,
          );
    if (!mounted) return;
    if (res.reminder != null) {
      Navigator.pop(context, true);
    } else {
      setState(() {
        _saving = false;
        _error = res.error ?? 'Không thể lưu nhắc hẹn.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final timeText =
        '${_remindAt.hour.toString().padLeft(2, '0')}:${_remindAt.minute.toString().padLeft(2, '0')} · ${_remindAt.day.toString().padLeft(2, '0')}/${_remindAt.month.toString().padLeft(2, '0')}/${_remindAt.year}';
    return AlertDialog(
      title: Text(
        widget.existing == null ? 'Tạo nhắc hẹn' : 'Sửa nhắc hẹn',
        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _titleCtrl,
              maxLength: 200,
              minLines: 1,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Nội dung nhắc hẹn *',
                hintText: 'Ví dụ: Gửi báo cáo tiến độ',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: _pickDateTime,
              icon: BrandSlotIcon.lucide(MobileIconSlots.chatReminderPickTime, LucideIcons.calendar, size: 17),
              label: Text('Giờ hẹn: $timeText', style: const TextStyle(fontSize: 12.5)),
            ),
            const SizedBox(height: 10),
            const Text(
              'Lặp lại',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: WebPalette.neutral600),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: ['NONE', 'DAILY', 'WEEKLY', 'MONTHLY'].map((rep) {
                return ChoiceChip(
                  label: Text(ChatReminder.repeatLabel(rep), style: const TextStyle(fontSize: 11.5)),
                  selected: _repeat == rep,
                  onSelected: (_) => setState(() => _repeat = rep),
                );
              }).toList(),
            ),
            const SizedBox(height: 10),
            const Text(
              'Phạm vi thông báo',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: WebPalette.neutral600),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: ChoiceChip(
                    label: const Center(child: Text('Chỉ mình tôi', style: TextStyle(fontSize: 11.5))),
                    selected: _audience == 'SELF',
                    onSelected: (_) => setState(() => _audience = 'SELF'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ChoiceChip(
                    label: const Center(child: Text('Cả hội thoại', style: TextStyle(fontSize: 11.5))),
                    selected: _audience == 'ALL',
                    onSelected: (_) => setState(() => _audience = 'ALL'),
                  ),
                ),
              ],
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: const TextStyle(fontSize: 12, color: WebPalette.danger500)),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: _saving ? null : () => Navigator.pop(context, false), child: const Text('Huỷ')),
        FilledButton(onPressed: _saving ? null : _submit, child: Text(_saving ? 'Đang lưu...' : 'Lưu nhắc hẹn')),
      ],
    );
  }
}
