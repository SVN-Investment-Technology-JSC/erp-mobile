import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

import '../../data/api/connect_http.dart';
import '../../presentation/connect_style.dart';
import '../data/personal_space_controller.dart';
import '../domain/personal_models.dart';
import 'personal_sheets.dart';
import 'personal_thread.dart';

/// Khe `friendsSection` của Danh bạ › Bạn bè (vỏ W1), cũng mở được như một màn riêng từ chip "Bạn bè" của [PersonalSpace].
///
/// Lời mời đến (POLL, không có đẩy) với Đồng ý / Từ chối; danh sách bạn (mở chat 1-1); thêm bạn bè; huỷ kết bạn / chặn khi giữ lâu.
class FriendsSection extends StatefulWidget {
  const FriendsSection({super.key, required this.controller, this.onOpenChat, this.embedded = false});
  final PersonalSpaceController controller;

  /// Vỏ W1 truyền để chuyển sang Chat › Cá nhân và mở hội thoại. Null thì mở khung chat ngay tại đây.
  final void Function(String conversationId)? onOpenChat;

  /// Nhúng trong tab Danh bạ (không có AppBar riêng).
  final bool embedded;

  @override
  State<FriendsSection> createState() => _FriendsSectionState();
}

class _FriendsSectionState extends State<FriendsSection> {
  PersonalSpaceController get _c => widget.controller;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _c.addListener(_onChange);
    WidgetsBinding.instance.addPostFrameCallback((_) => _c.loadFriends());
  }

  void _onChange() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _c.removeListener(_onChange);
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
    } on ConnectApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message ?? 'Thao tác thất bại.')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openChat(PersonalFriend f) async {
    if (widget.onOpenChat != null) {
      if (f.conversationId != null) {
        widget.onOpenChat!(f.conversationId!);
      } else {
        final id = await _c.api.friendChat(f.id);
        widget.onOpenChat!(id);
      }
      return;
    }
    await openPersonalFriendChat(context, _c, f.id, displayName: f.displayName);
  }

  Future<void> _friendMenu(PersonalFriend f) async {
    final p = ConnectPalette.of(context);
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: p.bg,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: BrandSlotIcon.lucide(MobileIconSlots.connectPortalPersonalUnfriend, LucideIcons.userMinus, color: p.danger),
              title: const Text('Huỷ kết bạn'),
              onTap: () {
                Navigator.of(ctx).pop();
                _run(() => _c.api.unfriend(f.id).then((_) => _c.loadFriends()));
              },
            ),
            ListTile(
              leading: BrandSlotIcon.lucide(MobileIconSlots.connectPortalPersonalBlock, LucideIcons.ban, color: p.danger),
              title: const Text('Chặn'),
              onTap: () {
                Navigator.of(ctx).pop();
                _run(() => _c.api.block(f.id).then((_) => _c.loadFriends()));
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = ConnectPalette.of(context);
    final f = _c.friends;
    final body = f == null
        ? const Center(child: Padding(padding: EdgeInsets.all(28), child: CircularProgressIndicator()))
        : RefreshIndicator(
            onRefresh: () => _c.loadFriends(),
            child: ListView(
              key: const Key('friendsList'),
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 24),
              children: [
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    key: const Key('friendsAdd'),
                    style: p.primary(),
                    onPressed: () => AddFriendSheet.show(context, _c, onChanged: _c.loadFriends),
                    icon: BrandSlotIcon.lucide(MobileIconSlots.connectPortalPersonalAddFriend, LucideIcons.userPlus),
                    label: const Text('Thêm bạn bè'),
                  ),
                ),
                if (f.incoming.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  _header(p, 'Lời mời kết bạn (${f.incoming.length})'),
                  for (final r in f.incoming) _requestRow(p, r),
                ],
                const SizedBox(height: 16),
                _header(p, 'Bạn bè (${f.friends.length})'),
                if (f.friends.isEmpty)
                  Padding(padding: const EdgeInsets.symmetric(vertical: 16), child: Text('Chưa có bạn bè.', style: TextStyle(color: p.muted)))
                else
                  for (final fr in f.friends) _friendRow(p, fr),
                if (f.outgoing.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  _header(p, 'Đã gửi (${f.outgoing.length})'),
                  for (final r in f.outgoing) _outgoingRow(p, r),
                ],
                if (f.blocked.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  _header(p, 'Đã chặn (${f.blocked.length})'),
                  for (final b in f.blocked) _blockedRow(p, b),
                ],
              ],
            ),
          );
    if (widget.embedded) return body;
    return Scaffold(
      backgroundColor: p.bg,
      appBar: AppBar(title: Text('Bạn bè', style: TextStyle(color: p.ink)), backgroundColor: p.card, foregroundColor: p.ink, elevation: 0),
      body: body,
    );
  }

  Widget _header(ConnectPalette p, String text) =>
      Padding(padding: const EdgeInsets.only(bottom: 6), child: Text(text, style: TextStyle(fontWeight: FontWeight.w700, color: p.ink, fontSize: 14)));

  Widget _requestRow(ConnectPalette p, PersonalFriendRequest r) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            ConnectAvatar(name: r.displayName, size: 42),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(r.displayName, style: TextStyle(fontWeight: FontWeight.w600, color: p.ink)),
                  if ((r.message ?? '').isNotEmpty) Text(r.message!, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: p.muted, fontSize: 12.5)),
                ],
              ),
            ),
            IconButton(
              key: Key('acceptRequest_${r.id}'),
              onPressed: _busy ? null : () => _run(() => _c.api.acceptRequest(r.id).then((_) => _c.loadFriends())),
              icon: BrandSlotIcon.lucide(MobileIconSlots.connectPortalPersonalAcceptRequest, LucideIcons.check, color: p.ok),
              tooltip: 'Đồng ý',
            ),
            IconButton(
              key: Key('declineRequest_${r.id}'),
              onPressed: _busy ? null : () => _run(() => _c.api.declineRequest(r.id).then((_) => _c.loadFriends())),
              icon: BrandSlotIcon.lucide(MobileIconSlots.connectPortalPersonalDeclineRequest, LucideIcons.x, color: p.danger),
              tooltip: 'Từ chối',
            ),
          ],
        ),
      );

  Widget _friendRow(ConnectPalette p, PersonalFriend f) => InkWell(
        key: Key('friendRow_${f.id}'),
        onTap: () => _openChat(f),
        onLongPress: () => _friendMenu(f),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              ConnectAvatar(name: f.displayName, size: 44, online: f.online),
              const SizedBox(width: 12),
              Expanded(child: Text(f.displayName, style: TextStyle(fontWeight: FontWeight.w600, color: p.ink, fontSize: 15))),
              if (f.unreadCount > 0) ConnectCountBadge(f.unreadCount),
              Icon(LucideIcons.chevronRight, size: 18, color: p.muted),
            ],
          ),
        ),
      );

  Widget _outgoingRow(ConnectPalette p, PersonalFriendRequest r) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            ConnectAvatar(name: r.displayName, size: 40),
            const SizedBox(width: 10),
            Expanded(child: Text(r.displayName, style: TextStyle(color: p.ink))),
            TextButton(
              key: Key('cancelRequest_${r.id}'),
              onPressed: _busy ? null : () => _run(() => _c.api.cancelRequest(r.id).then((_) => _c.loadFriends())),
              child: const Text('Thu hồi'),
            ),
          ],
        ),
      );

  Widget _blockedRow(ConnectPalette p, PersonalFriend b) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            ConnectAvatar(name: b.displayName, size: 40),
            const SizedBox(width: 10),
            Expanded(child: Text(b.displayName, style: TextStyle(color: p.muted))),
            TextButton(
              key: Key('unblock_${b.id}'),
              onPressed: _busy ? null : () => _run(() => _c.api.unblock(b.id).then((_) => _c.loadFriends())),
              child: const Text('Bỏ chặn'),
            ),
          ],
        ),
      );
}
