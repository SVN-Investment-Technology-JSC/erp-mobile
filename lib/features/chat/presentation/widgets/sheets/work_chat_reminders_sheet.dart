import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';
import 'package:flutter/material.dart';

import '../../../../workspace/data/datasources/workspace_chat_inbox_api.dart';
import '../../../../../core/utils/app_toast.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

/// Bảng nhắc hẹn của kênh chat công việc / dự án (`entityType`: `work_item` | `project`).
Future<void> showWorkspaceChatRemindersSheet(
  BuildContext context, {
  required String entityType,
  required String entityId,
}) {
  return showAppModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
    builder: (_) => WorkspaceChatRemindersSheet(entityType: entityType, entityId: entityId),
  );
}

class WorkspaceChatRemindersSheet extends StatefulWidget {
  final String entityType;
  final String entityId;

  const WorkspaceChatRemindersSheet({super.key, required this.entityType, required this.entityId});

  @override
  State<WorkspaceChatRemindersSheet> createState() => WorkspaceChatRemindersSheetState();
}

class WorkspaceChatRemindersSheetState extends State<WorkspaceChatRemindersSheet> {
  final WorkspaceChatInboxApi _api = WorkspaceChatInboxApi();
  final TextEditingController _titleCtrl = TextEditingController();
  List<WorkspaceChatReminder> _items = [];
  bool _loading = true;
  bool _saving = false;
  DateTime _remindAt = DateTime.now().add(const Duration(hours: 1));
  String _scope = 'self';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final res = await _api.listReminders(widget.entityType, widget.entityId);
    if (!mounted) return;
    setState(() {
      _items = res.data ?? [];
      _loading = false;
    });
  }

  Future<void> _pickDateTime() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _remindAt,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 365 * 5)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(_remindAt));
    if (time == null || !mounted) return;
    setState(() {
      _remindAt = DateTime(date.year, date.month, date.day, time.hour, time.minute);
    });
  }

  Future<void> _create() async {
    final title = _titleCtrl.text.trim();
    if (title.isEmpty) return;
    setState(() => _saving = true);
    final res = await _api.createReminder(
      widget.entityType,
      widget.entityId,
      title: title,
      remindAtIso: _remindAt.toUtc().toIso8601String(),
      scope: _scope,
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (res.ok) {
      _titleCtrl.clear();
      await _load();
    } else {
      AppToast.error(context, res.error ?? 'Không thể tạo nhắc hẹn.');
    }
  }

  String _fmtDateTime(DateTime dt) =>
      '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year} ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 14, 16, MediaQuery.viewInsetsOf(context).bottom + 16),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.65,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text('Nhắc hẹn trao đổi', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                ),
                IconButton(icon: const Icon(LucideIcons.x, size: 20), onPressed: () => Navigator.pop(context)),
              ],
            ),
            TextField(
              controller: _titleCtrl,
              decoration: InputDecoration(
                hintText: 'Nội dung nhắc hẹn...',
                isDense: true,
                filled: true,
                fillColor: WebPalette.neutral100,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                OutlinedButton.icon(
                  onPressed: _pickDateTime,
                  icon: BrandSlotIcon.lucide(MobileIconSlots.chatReminderPickTime, LucideIcons.clock, size: 15),
                  label: Text(_fmtDateTime(_remindAt), style: const TextStyle(fontSize: 12)),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ChoiceChip(
                      label: const Text('Chỉ mình', style: TextStyle(fontSize: 11.5)),
                      selected: _scope == 'self',
                      onSelected: (_) => setState(() => _scope = 'self'),
                      visualDensity: VisualDensity.compact,
                    ),
                    const SizedBox(width: 6),
                    ChoiceChip(
                      label: const Text('Cả kênh', style: TextStyle(fontSize: 11.5)),
                      selected: _scope != 'self',
                      onSelected: (_) => setState(() => _scope = 'channel'),
                      visualDensity: VisualDensity.compact,
                    ),
                  ],
                ),
                FilledButton(
                  onPressed: _saving ? null : _create,
                  child: _saving
                      ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Text('Tạo'),
                ),
              ],
            ),
            const Divider(height: 20),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
                  : _items.isEmpty
                  ? const Center(
                      child: Text('Chưa có nhắc hẹn nào.', style: TextStyle(color: WebPalette.neutral400, fontSize: 13)),
                    )
                  : ListView.separated(
                      itemCount: _items.length,
                      separatorBuilder: (_, _) => const Divider(height: 10),
                      itemBuilder: (_, i) {
                        final r = _items[i];
                        final dt = DateTime.tryParse(r.remindAt)?.toLocal();
                        return ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: BrandSlotIcon.lucide(MobileIconSlots.chatReminderList, LucideIcons.alarmClock, color: WebPalette.info500, size: 20),
                          title: Text(r.title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                          subtitle: Text(
                            '${dt != null ? _fmtDateTime(dt) : r.remindAt} · ${r.scope == 'self' ? 'Chỉ mình tôi' : 'Cả kênh'}',
                            style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral500),
                          ),
                          trailing: IconButton(
                            icon: BrandSlotIcon.lucide(MobileIconSlots.chatReminderDelete, LucideIcons.trash2, size: 18, color: WebPalette.danger500),
                            onPressed: () async {
                              await _api.deleteReminder(r.id);
                              await _load();
                            },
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
