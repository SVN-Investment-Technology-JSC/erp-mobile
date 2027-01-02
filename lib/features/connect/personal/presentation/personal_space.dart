import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

import '../../presentation/connect_style.dart';
import '../data/personal_space_controller.dart';
import '../domain/personal_models.dart';
import 'friends_section.dart';
import 'personal_calendar.dart';
import 'personal_diary.dart';
import 'personal_sheets.dart';
import 'personal_thread.dart';

/// Câu cam kết đúng chữ mẫu (màn 19).
const String kPersonalPrivacyNote = 'Nhóm cá nhân tách biệt hoàn toàn với dữ liệu công ty: không ai trong ERP xem được, không bị gắn nghiệp vụ.';

/// Khe `personalSpace` của vỏ W1 (dưới "Công việc | Cá nhân"): danh sách nhóm cá nhân + chat bạn bè, lối vào Bạn bè / Lịch (Nhật ký chỉ khi máy
/// chủ bật `diaryEnabled`).
///
/// Màn 19 của mẫu. [query] lọc theo ô tìm của cổng/vỏ.
class PersonalSpace extends StatefulWidget {
  const PersonalSpace({super.key, required this.controller, this.query = '', this.initialConversationId});
  final PersonalSpaceController controller;
  final String query;

  /// Mở sẵn một hội thoại (đích đẩy `/ca-nhan/chat/<id>`).
  final String? initialConversationId;

  @override
  State<PersonalSpace> createState() => _PersonalSpaceState();
}

class _PersonalSpaceState extends State<PersonalSpace> {
  PersonalSpaceController get _c => widget.controller;

  @override
  void initState() {
    super.initState();
    _c.addListener(_onChange);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _c.loadHome();
      _c.startPolling();
      final id = widget.initialConversationId;
      if (id != null && mounted) openPersonalConversation(context, _c, id);
    });
  }

  void _onChange() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _c.removeListener(_onChange);
    _c.stopPolling();
    super.dispose();
  }

  List<PersonalHomeItem> get _visible {
    final items = _c.home?.items ?? const <PersonalHomeItem>[];
    final q = widget.query.trim().toLowerCase();
    if (q.isEmpty) return items;
    return items.where((i) => i.title.toLowerCase().contains(q) || (i.lastText ?? '').toLowerCase().contains(q)).toList();
  }

  Future<void> _openChips(Widget page) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));

  @override
  Widget build(BuildContext context) {
    final p = ConnectPalette.of(context);
    switch (_c.state) {
      case PersonalSpaceState.notReady:
        return _message(p, LucideIcons.clock, 'Chưa bật', 'Vùng Cá nhân chưa được bật trên máy chủ.');
      case PersonalSpaceState.disabled:
        return _message(p, LucideIcons.lock, 'Đã tắt', 'Vùng Cá nhân đang tắt.');
      case PersonalSpaceState.error:
        return _message(p, LucideIcons.triangleAlert, 'Lỗi', _c.errorMessage ?? 'Không mở được vùng Cá nhân.', retry: true);
      case PersonalSpaceState.idle:
      case PersonalSpaceState.loading:
        if (_c.home == null) return const Center(child: CircularProgressIndicator());
      case PersonalSpaceState.ready:
        break;
    }

    final items = _visible;
    return RefreshIndicator(
      onRefresh: () => _c.loadHome(),
      child: ListView(
        key: const Key('personalSpaceList'),
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 24),
        children: [
          _chips(p),
          const SizedBox(height: 10),
          if (items.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 28),
              child: Text('Chưa có nhóm hay bạn bè nào.', textAlign: TextAlign.center, style: TextStyle(color: p.muted)),
            )
          else
            for (final i in items) _row(p, i),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              key: const Key('personalCreateOrInvite'),
              style: p.primary(),
              onPressed: _createOrInvite,
              icon: BrandSlotIcon.lucide(MobileIconSlots.connectPortalPersonalCreate, LucideIcons.plus),
              label: const Text('Tạo nhóm / Mời bạn bè'),
            ),
          ),
          const SizedBox(height: 12),
          Text(kPersonalPrivacyNote, key: const Key('personalPrivacyNote'), style: TextStyle(fontSize: 12.5, color: p.muted, height: 1.4)),
        ],
      ),
    );
  }

  Widget _chips(ConnectPalette p) {
    Widget chip(Key key, IconData icon, String label, VoidCallback onTap, {int badge = 0, String? slot}) => Expanded(
          child: InkWell(
            key: key,
            onTap: onTap,
            borderRadius: BorderRadius.circular(12),
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 3),
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(color: p.card, borderRadius: BorderRadius.circular(12), border: Border.all(color: p.line)),
              child: Column(
                children: [
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      BrandSlotIcon.lucide(slot, icon, size: 20, color: p.brand),
                      if (badge > 0) Positioned(right: -10, top: -6, child: ConnectCountBadge(badge)),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(label, style: TextStyle(fontSize: 12.5, color: p.ink, fontWeight: FontWeight.w600)),
                ],
              ),
            ),
          ),
        );
    return Row(
      children: [
        chip(const Key('chipFriends'), LucideIcons.users, 'Bạn bè', () => _openChips(FriendsSection(controller: _c)), badge: _c.incomingCount, slot: MobileIconSlots.connectPortalPersonalFriends),
        chip(const Key('chipCalendar'), LucideIcons.calendar, 'Lịch', () => _openChips(PersonalCalendar(controller: _c)), slot: MobileIconSlots.connectPortalPersonalCalendar),
        // Nhật ký đã bỏ (02/01/2027, thay bằng To do): chỉ hiện khi máy chủ bật lại `diaryEnabled`.
        if (_c.diaryEnabled) chip(const Key('chipDiary'), LucideIcons.notebook, 'Nhật ký', () => _openChips(PersonalDiary(controller: _c)), slot: MobileIconSlots.connectPortalPersonalDiary),
      ],
    );
  }

  Widget _row(ConnectPalette p, PersonalHomeItem i) {
    final subtitle = i.upcomingEvent != null
        ? '🎉 Sự kiện: ${i.upcomingEvent}'
        : (i.lastSenderName != null && i.lastText != null ? '${i.lastSenderName}: ${i.lastText}' : (i.lastText ?? ''));
    return InkWell(
      key: Key('personalRow_${i.conversationId}'),
      onTap: () => openPersonalConversation(context, _c, i.conversationId, fallbackTitle: i.title),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        child: Row(
          children: [
            ConnectAvatar(name: i.title, group: i.isGroup, size: 46),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(child: Text(i.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w700, color: p.ink, fontSize: 15))),
                      if (i.isGroup && i.memberCount > 0) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(color: p.brandSoft, borderRadius: BorderRadius.circular(8)),
                          child: Text('${i.memberCount} người', style: TextStyle(fontSize: 11, color: p.brand, fontWeight: FontWeight.w600)),
                        ),
                      ],
                    ],
                  ),
                  if (subtitle.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: p.muted)),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(connectShortTime(i.lastAt), style: TextStyle(fontSize: 11, color: p.muted)),
                const SizedBox(height: 4),
                ConnectCountBadge(i.unreadCount),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _createOrInvite() async {
    final p = ConnectPalette.of(context);
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: p.bg,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              key: const Key('actionCreateGroup'),
              leading: BrandSlotIcon.lucide(MobileIconSlots.connectPortalPersonalCreateGroup, LucideIcons.usersRound, color: p.brand),
              title: const Text('Tạo nhóm'),
              onTap: () {
                Navigator.of(ctx).pop();
                CreatePersonalGroupSheet.show(context, _c, _c.friends?.friends ?? const [], onCreated: (id) {
                  _c.loadHome();
                  if (mounted) openPersonalConversation(context, _c, id);
                });
              },
            ),
            ListTile(
              key: const Key('actionInviteFriend'),
              leading: BrandSlotIcon.lucide(MobileIconSlots.connectPortalPersonalAddFriend, LucideIcons.userPlus, color: p.brand),
              title: const Text('Mời bạn bè'),
              onTap: () {
                Navigator.of(ctx).pop();
                AddFriendSheet.show(context, _c, onChanged: _c.loadFriends);
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _message(ConnectPalette p, IconData icon, String title, String body, {bool retry = false}) => Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 40, color: p.muted),
              const SizedBox(height: 12),
              Text(title, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: p.ink)),
              const SizedBox(height: 6),
              Text(body, textAlign: TextAlign.center, style: TextStyle(color: p.muted)),
              if (retry) ...[
                const SizedBox(height: 14),
                OutlinedButton(onPressed: () => _c.loadHome(), style: p.secondary(), child: const Text('Thử lại')),
              ],
            ],
          ),
        ),
      );
}
