import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../data/api/connect_http.dart';
import '../../domain/connect_models.dart';
import '../../presentation/chat/connect_chat_thread_backend.dart';
import '../../presentation/connect_style.dart';
import '../data/personal_space_controller.dart';
import '../domain/personal_models.dart';

/// Dải quan hệ ở đầu chat 1-1 cá nhân như Zalo (docs connect-chat-nhu-zalo.md mục 11): người lạ (`none`) → "Kết bạn"; mình đã mời (`outgoing`)
/// → "Đã gửi lời mời · Huỷ"; họ mời mình (`incoming`) → "(tên) muốn kết bạn · Từ chối / Đồng ý"; bạn bè → không có dải. Vẽ lại theo hội thoại mới
/// nhất của khung chat ([backend], sự kiện `conversation` đổi); thao tác xong cập nhật ngay tại chỗ rồi tải lại Danh bạ.
class PersonalFriendshipBar extends StatefulWidget {
  const PersonalFriendshipBar({super.key, required this.controller, required this.backend, required this.name});

  final PersonalSpaceController controller;
  final ConnectChatThreadBackend backend;

  /// Tên người kia (tên gợi nhớ nếu có).
  final String name;

  @override
  State<PersonalFriendshipBar> createState() => _PersonalFriendshipBarState();
}

class _PersonalFriendshipBarState extends State<PersonalFriendshipBar> {
  bool _busy = false;

  ConnectConversation? get _c => widget.backend.state;

  void _apply(ConnectFriendship f, {String? requestId}) {
    final c = _c;
    if (c == null) return;
    widget.backend.applyConversation(c.copyWith(friendship: f, friendRequestId: requestId, clearFriendRequest: requestId == null));
    unawaited(widget.controller.loadFriends());
  }

  Future<void> _run(Future<void> Function() work) async {
    if (_busy) return;
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      await work();
    } on ConnectApiException catch (e) {
      // Câu của máy chủ (403 `friend_requests_off`, 409 `blocked_by_me`…), gọn.
      messenger?.showSnackBar(SnackBar(content: Text((e.message ?? '').trim().isNotEmpty ? e.message!.trim() : 'Không thực hiện được.'), behavior: SnackBarBehavior.floating));
    } catch (_) {
      messenger?.showSnackBar(const SnackBar(content: Text('Không thực hiện được.'), behavior: SnackBarBehavior.floating));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _add() => _run(() async {
    final peer = _c?.peerId;
    if (peer == null || peer.isEmpty) return;
    final r = await widget.controller.api.requestFriend(peer);
    if (r.status == AddFriendStatus.sent) {
      _apply(ConnectFriendship.outgoing, requestId: r.requestId);
    } else {
      _apply(ConnectFriendship.friend);
    }
  });

  Future<void> _cancel(String id) => _run(() async {
    await widget.controller.api.cancelRequest(id);
    _apply(ConnectFriendship.none);
  });

  Future<void> _accept(String id) => _run(() async {
    await widget.controller.api.acceptRequest(id);
    _apply(ConnectFriendship.friend);
  });

  Future<void> _decline(String id) => _run(() async {
    await widget.controller.api.declineRequest(id);
    _apply(ConnectFriendship.none);
  });

  @override
  Widget build(BuildContext context) {
    final ui = widget.backend.uiChanges;
    return ui == null ? _bar(context) : ListenableBuilder(listenable: ui, builder: (context, _) => _bar(context));
  }

  Widget _bar(BuildContext context) {
    final c = _c;
    final f = c?.friendship;
    if (c == null || c.isGroup || c.isDissolved || f == null || f == ConnectFriendship.friend) return const SizedBox.shrink();
    final p = ConnectPalette.of(context);
    final id = c.friendRequestId;
    final (String slot, IconData icon, String text, List<Widget> actions) = switch (f) {
      ConnectFriendship.outgoing => (
        MobileIconSlots.connectPortalFriendPending,
        LucideIcons.userCheck,
        'Đã gửi lời mời kết bạn',
        [if (id != null) _button(p, 'friendCancel', 'Huỷ', primary: false, onTap: () => unawaited(_cancel(id)))],
      ),
      ConnectFriendship.incoming => (
        MobileIconSlots.connectPortalFriendIncoming,
        LucideIcons.userPlus,
        '${widget.name} muốn kết bạn',
        [
          if (id != null) ...[
            _button(p, 'friendDecline', 'Từ chối', primary: false, slot: MobileIconSlots.connectPortalFriendDecline, icon: LucideIcons.x, onTap: () => unawaited(_decline(id))),
            const SizedBox(width: 6),
            _button(p, 'friendAccept', 'Đồng ý', primary: true, slot: MobileIconSlots.connectPortalFriendAccept, icon: LucideIcons.check, onTap: () => unawaited(_accept(id))),
          ],
        ],
      ),
      _ => (
        MobileIconSlots.connectPortalFriendAdd,
        LucideIcons.userPlus,
        'Chưa là bạn bè',
        [_button(p, 'friendAdd', 'Kết bạn', primary: true, onTap: () => unawaited(_add()))],
      ),
    };
    return Container(
      key: Key('friendshipBar_${f.name}'),
      padding: const EdgeInsets.fromLTRB(14, 6, 10, 6),
      decoration: BoxDecoration(color: p.card, border: Border(bottom: BorderSide(color: p.line))),
      child: Row(
        children: [
          BrandSlotIcon.lucide(slot, icon, size: 18, color: p.muted),
          const SizedBox(width: 8),
          Expanded(child: Text(text, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13.5, color: p.ink, fontWeight: FontWeight.w500))),
          const SizedBox(width: 8),
          ...actions,
        ],
      ),
    );
  }

  /// Nút gọn của dải (cao 34): chính = nền màu chủ đạo, phụ = nền xám nhạt.
  Widget _button(ConnectPalette p, String key, String label, {required bool primary, required VoidCallback onTap, String? slot, IconData? icon}) => FilledButton(
    key: Key(key),
    onPressed: _busy ? null : onTap,
    style: FilledButton.styleFrom(
      backgroundColor: primary ? p.brand : p.field,
      foregroundColor: primary ? p.onBrand : p.ink,
      disabledBackgroundColor: (primary ? p.brand : p.field).withValues(alpha: 0.5),
      minimumSize: const Size(0, 34),
      padding: const EdgeInsets.symmetric(horizontal: 14),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(17)),
      textStyle: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, fontFamily: p.family),
    ),
    child: icon == null
        ? Text(label, maxLines: 1)
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [BrandSlotIcon.lucide(slot, icon, size: 15), const SizedBox(width: 4), Text(label, maxLines: 1)],
          ),
  );
}
