import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../shared/widgets/user_avatar.dart';
import '../../../chat/data/models/chat_models.dart';
import '../../../chat/presentation/providers/chat_provider.dart';
import '../../../chat/presentation/thread/chat_names.dart';
import '../../../chat/presentation/thread/chat_search_rank.dart';
import '../../../chat/presentation/widgets/components/chat_search_clear_button.dart';
import '../../../connect/call/connect_add_people_sheet.dart';
import '../../domain/call_controller.dart';
import '../../domain/call_models.dart';
import '../../domain/call_room.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

const Map<String, String> _statusLabels = {
  'joined': 'Trong cuộc gọi',
  'invited': 'Đang gọi...',
  'declined': 'Đã từ chối',
  'missed': 'Không bắt máy',
  'left': 'Đã rời',
  'busy': 'Đang bận',
};

/// Danh sách người tham gia (giống web): trạng thái từng người, ai là chủ phòng, mic tắt. Chủ phòng có thêm: tắt mic, mời ra
/// khỏi phòng, chuyển quyền chủ phòng, mời thêm người.
Future<void> showCallParticipantsSheet(BuildContext context, CallController controller) {
  return showAppModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
    builder: (sheetContext) => FractionallySizedBox(
      heightFactor: 0.7,
      child: ListenableBuilder(
        listenable: controller,
        builder: (context, _) => _ParticipantsPanel(controller: controller),
      ),
    ),
  );
}

class _ParticipantsPanel extends StatelessWidget {
  const _ParticipantsPanel({required this.controller});

  final CallController controller;

  @override
  Widget build(BuildContext context) {
    final call = controller.call;
    if (call == null) return const SizedBox.shrink();
    final views = {for (final v in controller.participants) v.identity.toLowerCase(): v};
    final order = {'joined': 0, 'invited': 1, 'busy': 2, 'declined': 3, 'missed': 4, 'left': 5};
    final people = [...call.participants]..sort((a, b) => (order[a.status] ?? 9).compareTo(order[b.status] ?? 9));
    final joinedOrInvited = call.participants.where((p) => p.status == 'joined' || p.status == 'invited').length;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 6, 6),
          child: Row(
            children: [
              Expanded(
                child: Text('Người tham gia ($joinedOrInvited)', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              ),
              if (controller.phase == CallPhase.inCall && (controller.isHost || (controller.call?.isConnect == true && !controller.isMeeting)))
                TextButton.icon(
                  onPressed: () => controller.call?.isConnect == true && !controller.isMeeting
                      ? showConnectAddPeopleSheet(context, controller)
                      : showCallAddPeopleSheet(context, controller),
                  icon: BrandSlotIcon.lucide(MobileIconSlots.callControlAddPeople, LucideIcons.userPlus, size: 18),
                  label: const Text('Mời thêm người'),
                ),
              IconButton(tooltip: 'Đóng', onPressed: () => Navigator.of(context).maybePop(), icon: const Icon(LucideIcons.x)),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: ListView.builder(
            itemCount: people.length,
            itemBuilder: (context, index) {
              final p = people[index];
              final me = p.userId.toLowerCase() == controller.me.toLowerCase();
              final host = p.userId.toLowerCase() == call.hostId.toLowerCase();
              final view = views[p.userId.toLowerCase()];
              final name = controller.nameOf(p.userId);
              final subtitle = [
                if (host) 'Chủ phòng',
                _statusLabels[p.status] ?? p.status,
              ].join(' · ');
              return ListTile(
                leading: UserAvatar(userId: p.userId, name: name, size: 38),
                title: Text(me ? '$name (Bạn)' : name),
                subtitle: Text(subtitle, style: const TextStyle(fontSize: 12.5)),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (p.status == 'joined' && view != null)
                      Tooltip(
                        message: view.micOn ? 'Đang bật micro' : 'Đã tắt micro',
                        child: BrandSlotIcon.lucide(MobileIconSlots.callPeopleMicStatus, view.micOn ? LucideIcons.mic : LucideIcons.micOff,
                            size: 20, color: view.micOn ? WebPalette.neutral500 : WebPalette.danger400Xef4444),
                      ),
                    if (controller.isHost && !me && p.status == 'joined') _HostMenu(controller: controller, userId: p.userId, name: name, view: view),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _HostMenu extends StatelessWidget {
  const _HostMenu({required this.controller, required this.userId, required this.name, required this.view});

  final CallController controller;
  final String userId;
  final String name;
  final CallParticipantView? view;

  Future<bool> _confirm(BuildContext context, String title, String body, String action) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Huỷ')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(action)),
        ],
      ),
    );
    return ok == true;
  }

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      tooltip: 'Quyền chủ phòng',
      icon: BrandSlotIcon.lucide(MobileIconSlots.callPeopleMenu, LucideIcons.ellipsisVertical),
      onSelected: (action) async {
        if (action == 'kick' &&
            !await _confirm(context, 'Mời ra khỏi phòng?', '$name sẽ bị đưa ra khỏi cuộc gọi.', 'Mời ra')) {
          return;
        }
        if (action == 'make-host' &&
            !(context.mounted &&
                await _confirm(context, 'Chuyển quyền chủ phòng?', '$name sẽ trở thành chủ phòng, bạn không còn quyền chủ phòng.', 'Chuyển quyền'))) {
          return;
        }
        unawaited(controller.moderate(userId, action));
      },
      itemBuilder: (_) => [
        if (view?.micOn ?? true) const PopupMenuItem(value: 'mute', child: Text('Tắt micro')),
        const PopupMenuItem(value: 'kick', child: Text('Mời ra khỏi phòng')),
        const PopupMenuItem(value: 'make-host', child: Text('Chuyển quyền chủ phòng')),
      ],
    );
  }
}

/// Chủ phòng mời thêm người (cùng công ty) vào cuộc gọi đang diễn ra (`call.add`).
Future<void> showCallAddPeopleSheet(BuildContext context, CallController controller) {
  final chat = context.read<ChatProvider>();
  if (chat.people.isEmpty) unawaited(chat.loadPeople());
  return showAppModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
    builder: (_) => FractionallySizedBox(heightFactor: 0.85, child: _AddPeoplePanel(controller: controller)),
  );
}

class _AddPeoplePanel extends StatefulWidget {
  const _AddPeoplePanel({required this.controller});

  final CallController controller;

  @override
  State<_AddPeoplePanel> createState() => _AddPeoplePanelState();
}

class _AddPeoplePanelState extends State<_AddPeoplePanel> {
  final Set<String> _selected = {};
  String _query = '';
  bool _sending = false;
  final TextEditingController _searchCtrl = TextEditingController();
  final FocusNode _searchFocus = FocusNode();

  @override
  void dispose() {
    _searchCtrl.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final call = c.call;
    final people = context.select<ChatProvider, List<ChatPerson>>((p) => p.people);
    if (call == null) return const SizedBox.shrink();
    final active = {
      for (final p in call.participants)
        if (p.status == 'joined' || p.status == 'invited') p.userId.toLowerCase(),
    };
    final room = (call.maxParticipants > 0 ? call.maxParticipants : kCallDefaultMaxParticipants) - active.length;
    final candidates = rankedSearch<ChatPerson>(
      people.where((p) => p.id.isNotEmpty && !active.contains(p.id.toLowerCase()) && p.id.toLowerCase() != c.me.toLowerCase()),
      _query,
      names: (p) => [ChatNames.searchText(p.id, p.fullName), p.email],
    );
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 6, 4),
          child: Row(
            children: [
              const Expanded(child: Text('Mời thêm người vào cuộc gọi', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700))),
              IconButton(tooltip: 'Đóng', onPressed: () => Navigator.of(context).maybePop(), icon: const Icon(LucideIcons.x)),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: TextField(
            controller: _searchCtrl,
            focusNode: _searchFocus,
            onChanged: (v) => setState(() => _query = v),
            decoration: InputDecoration(
              hintText: 'Tìm theo tên',
              suffixIcon: _query.isNotEmpty
                  ? ChatSearchClearButton(
                      controller: _searchCtrl,
                      focusNode: _searchFocus,
                      onCleared: () => setState(() => _query = ''),
                    )
                  : null,
              prefixIcon: const Icon(LucideIcons.search),
              isDense: true,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text('Còn mời được ${room < 0 ? 0 : room} người.', style: const TextStyle(fontSize: 12, color: WebPalette.neutral500)),
          ),
        ),
        Expanded(
          child: candidates.isEmpty
              ? const Center(child: Text('Không có ai để mời.', style: TextStyle(color: WebPalette.neutral400)))
              : ListView.builder(
                  itemCount: candidates.length,
                  itemBuilder: (context, index) {
                    final p = candidates[index];
                    final checked = _selected.contains(p.id);
                    final full = !checked && _selected.length >= room;
                    return CheckboxListTile(
                      value: checked,
                      onChanged: full ? null : (v) => setState(() => v == true ? _selected.add(p.id) : _selected.remove(p.id)),
                      secondary: UserAvatar(userId: p.id, name: p.fullName, size: 36),
                      title: Text(p.fullName),
                    );
                  },
                ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _selected.isEmpty || _sending
                    ? null
                    : () async {
                        setState(() => _sending = true);
                        final navigator = Navigator.of(context);
                        final ok = await c.addPeople(_selected.toList());
                        if (!mounted) return;
                        setState(() => _sending = false);
                        if (ok) unawaited(navigator.maybePop());
                      },
                icon: BrandSlotIcon.lucide(MobileIconSlots.callPeopleSendInvite, LucideIcons.phone),
                label: Text(_selected.isEmpty ? 'Chọn người để mời' : 'Mời ${_selected.length} người'),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
