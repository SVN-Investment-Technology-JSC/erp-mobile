import 'package:flutter/material.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../domain/connect_models.dart';
import '../../domain/connect_repositories.dart';
import '../connect_style.dart';
import 'connect_inbox_view.dart' show connectStatusLabel;

/// Bảng thông tin hội thoại khách cho NHÂN VIÊN: thông tin khách, trạng thái, người phụ trách, nhãn, ghi chú nội bộ.
/// Ghi chú nội bộ CHỈ có ở màn này (không bao giờ nằm trong DTO tin nhắn của khách).
Future<void> showConnectInboxDetailSheet(
  BuildContext context, {
  required ConnectInboxItem item,
  required ConnectInboxRepository inbox,
  required bool canManage,
  VoidCallback? onChanged,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (ctx) => ConnectInboxDetail(item: item, inbox: inbox, canManage: canManage, onChanged: onChanged),
  );
}

class ConnectInboxDetail extends StatefulWidget {
  const ConnectInboxDetail({super.key, required this.item, required this.inbox, required this.canManage, this.onChanged});
  final ConnectInboxItem item;
  final ConnectInboxRepository inbox;
  final bool canManage;
  final VoidCallback? onChanged;

  @override
  State<ConnectInboxDetail> createState() => _ConnectInboxDetailState();
}

class _ConnectInboxDetailState extends State<ConnectInboxDetail> {
  late ConnectInboxItem _item = widget.item;
  List<ConnectStaffMember> _staff = const [];
  List<String> _labels = const [];
  List<ConnectInternalNote> _notes = const [];
  final _noteCtl = TextEditingController();
  bool _busy = false;
  String? _error;

  String get _id => _item.conversation.id;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _noteCtl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = await Future.wait([widget.inbox.listAssignableStaff(), widget.inbox.listLabels(), widget.inbox.listNotes(_id)]);
      if (!mounted) return;
      setState(() {
        _staff = r[0] as List<ConnectStaffMember>;
        _labels = r[1] as List<String>;
        _notes = r[2] as List<ConnectInternalNote>;
      });
    } catch (_) {
      if (mounted) setState(() => _error = 'connect.inbox.error'.tr());
    }
  }

  Future<void> _run(Future<void> Function() action, ConnectInboxItem Function() next) async {
    if (_busy) return;
    setState(() { _busy = true; _error = null; });
    try {
      await action();
      if (!mounted) return;
      setState(() => _item = next());
      widget.onChanged?.call();
    } catch (_) {
      if (mounted) setState(() => _error = 'connect.inbox.error'.tr());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _addNote() async {
    final text = _noteCtl.text.trim();
    if (text.isEmpty || _busy) return;
    setState(() { _busy = true; _error = null; });
    try {
      final n = await widget.inbox.addNote(_id, text);
      if (!mounted) return;
      _noteCtl.clear();
      setState(() => _notes = [..._notes, n]);
    } catch (_) {
      if (mounted) setState(() => _error = 'connect.inbox.error'.tr());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final customer = _item.customer;
    final enabled = widget.canManage && !_busy;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          Text(_item.conversation.title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: ConnectStyle.ink)),
          const SizedBox(height: 10),
          if (customer != null) ...[
            _kv('connect.inbox.customer.phone'.tr(), customer.phone ?? '-'),
            _kv('connect.inbox.customer.email'.tr(), customer.email ?? '-'),
            if (customer.groupTitles.isNotEmpty) _kv('connect.inbox.customer.groups'.tr(), customer.groupTitles.join(', ')),
          ] else
            _kv('connect.inbox.members'.tr(), _item.conversation.participants.map((p) => p.displayName).join(', ')),
          const Divider(height: 24),
          Text('connect.inbox.status.title'.tr(), style: _label),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final s in ConnectInboxStatus.values)
                ChoiceChip(
                  key: Key('status_${s.name}'),
                  label: Text(connectStatusLabel(s)),
                  selected: _item.status == s,
                  selectedColor: const Color(0xFFCCFBF1),
                  materialTapTargetSize: MaterialTapTargetSize.padded,
                  onSelected: enabled && _item.status != s ? (_) => _run(() => widget.inbox.setStatus(_id, s), () => _item.copyWith(status: s)) : null,
                ),
            ],
          ),
          const SizedBox(height: 16),
          Text('connect.inbox.assignee'.tr(), style: _label),
          const SizedBox(height: 8),
          DropdownButtonFormField<String?>(
            key: const Key('assigneeDropdown'),
            initialValue: _staff.any((s) => s.id == _item.assigneeId) ? _item.assigneeId : null,
            isExpanded: true,
            decoration: ConnectStyle.field('connect.inbox.assignee'.tr()),
            items: [
              DropdownMenuItem<String?>(value: null, child: Text('connect.inbox.unassigned'.tr())),
              for (final s in _staff) DropdownMenuItem<String?>(value: s.id, child: Text(s.name, overflow: TextOverflow.ellipsis)),
            ],
            onChanged: enabled
                ? (v) => _run(
                    () => widget.inbox.assign(_id, v),
                    () => v == null ? _item.copyWith(clearAssignee: true) : _item.copyWith(assigneeId: v, assigneeName: _staff.firstWhere((s) => s.id == v).name),
                  )
                : null,
          ),
          const SizedBox(height: 16),
          Text('connect.inbox.labels'.tr(), style: _label),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final l in _labels)
                FilterChip(
                  label: Text(l),
                  selected: _item.labels.contains(l),
                  selectedColor: const Color(0xFFCCFBF1),
                  materialTapTargetSize: MaterialTapTargetSize.padded,
                  onSelected: enabled
                      ? (on) {
                          final next = [..._item.labels.where((x) => x != l), if (on) l];
                          _run(() => widget.inbox.setLabels(_id, next), () => _item.copyWith(labels: next));
                        }
                      : null,
                ),
            ],
          ),
          const Divider(height: 28),
          Row(
            children: [
              const Icon(Icons.lock_outline_rounded, size: 16, color: ConnectStyle.muted),
              const SizedBox(width: 6),
              Expanded(child: Text('connect.inbox.notes'.tr(), style: _label)),
            ],
          ),
          const SizedBox(height: 2),
          Text('connect.inbox.notes_hint'.tr(), style: const TextStyle(fontSize: 12, color: ConnectStyle.muted)),
          const SizedBox(height: 8),
          for (final n in _notes)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: const Color(0xFFFEFCE8), borderRadius: BorderRadius.circular(10), border: Border.all(color: const Color(0xFFFDE68A))),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(n.authorName, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: ConnectStyle.muted)),
                  const SizedBox(height: 2),
                  Text(n.body, style: const TextStyle(fontSize: 13.5, color: ConnectStyle.ink)),
                ],
              ),
            ),
          if (widget.canManage)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextField(
                    key: const Key('noteField'),
                    controller: _noteCtl,
                    minLines: 1,
                    maxLines: 4,
                    decoration: ConnectStyle.field('connect.inbox.note_hint'.tr()),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  key: const Key('noteAdd'),
                  style: IconButton.styleFrom(backgroundColor: ConnectStyle.brand, minimumSize: const Size(52, 52)),
                  tooltip: 'connect.inbox.note_add'.tr(),
                  onPressed: _busy ? null : _addNote,
                  icon: const Icon(Icons.add_rounded),
                ),
              ],
            ),
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(_error!, style: const TextStyle(color: ConnectStyle.danger, fontSize: 13)),
          ],
        ],
      ),
    );
  }

  static const TextStyle _label = TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: ConnectStyle.ink);

  Widget _kv(String k, String v) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(width: 96, child: Text(k, style: const TextStyle(fontSize: 13, color: ConnectStyle.muted))),
        Expanded(child: Text(v, style: const TextStyle(fontSize: 13.5, color: ConnectStyle.ink))),
      ],
    ),
  );
}
