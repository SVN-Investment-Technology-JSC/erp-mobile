import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

import '../../../../shared/utils/search_match.dart';
import '../../../chat/data/models/chat_models.dart';
import '../../../social/data/models/social_models.dart';
import '../../../social/presentation/widgets/components/social_user_avatar.dart';
import '../../data/api/connect_http.dart';
import '../../domain/connect_models.dart';
import '../../presentation/connect_style.dart';
import '../../presentation/customer/cx_scope.dart';
import '../../presentation/chat/connect_group_avatar.dart' show ConnectConversationAvatar;
import '../../presentation/customer/cx_theme.dart' show CxAvatar, cxThemed;
import '../data/personal_space_controller.dart';
import 'personal_social.dart';

/// "Chia sẻ" một bài Nhật ký vào một chat của vùng Cá nhân (docs/connect-mang-xa-hoi.md mục 14): chọn chat / nhóm → `POST personal/share-post` → tin
/// `kind: social_post`. Trả true khi đã gửi.
Future<bool> sharePersonalPost(BuildContext context, PersonalSpaceController controller, SocialPost post, {PersonalFeedLook look = PersonalFeedLook.customer}) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final customer = CxScope.of(context);
  final sent = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: ConnectPalette.of(context).card,
    builder: (ctx) {
      final sheet = PersonalShareSheet(controller: controller, postId: post.id);
      return customer ? cxThemed(ctx, sheet) : sheet;
    },
  );
  if (sent == true) messenger?.showSnackBar(const SnackBar(key: Key('shareDone'), content: Text('Đã chia sẻ'), behavior: SnackBarBehavior.floating));
  return sent == true;
}

/// Bảng chọn chat để chia sẻ bài: ô tìm + danh sách chat / nhóm của vùng Cá nhân (chat đã giải tán không có). Bấm một dòng là gửi.
class PersonalShareSheet extends StatefulWidget {
  const PersonalShareSheet({super.key, required this.controller, required this.postId});
  final PersonalSpaceController controller;
  final String postId;

  @override
  State<PersonalShareSheet> createState() => _PersonalShareSheetState();
}

class _PersonalShareSheetState extends State<PersonalShareSheet> {
  List<ConnectConversation>? _items;
  bool _failed = false;
  String? _sending;
  String? _error;
  String _query = '';

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      if (!await widget.controller.ensureSession()) throw StateError('no-session');
      final list = await widget.controller.personalChatRepository.listConversations();
      if (!mounted) return;
      setState(() {
        _items = [for (final c in list) if (!c.isDissolved) c];
        _failed = false;
      });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _send(ConnectConversation c) async {
    if (_sending != null) return;
    setState(() {
      _sending = c.id;
      _error = null;
    });
    try {
      await widget.controller.api.sharePost(widget.postId, c.id, clientId: 'share-${DateTime.now().microsecondsSinceEpoch}');
      if (mounted) Navigator.pop(context, true);
    } on ConnectApiException catch (e) {
      if (mounted) {
        setState(() {
          _sending = null;
          _error = (e.message ?? '').trim().isNotEmpty ? e.message!.trim() : 'Không chia sẻ được';
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _sending = null;
          _error = 'Không chia sẻ được';
        });
      }
    }
  }

  /// Ảnh của một dòng như danh sách chat: nhóm → ảnh nhóm; 1-1 → ảnh người (vỏ khách theo màu công ty).
  Widget _avatar(ConnectConversation c, {required bool customer}) {
    if (c.isGroup) {
      return ConnectConversationAvatar(
        name: c.displayTitle,
        conversationId: c.id,
        group: true,
        avatarVersion: c.avatarVersion,
        repository: c.avatarVersion == null ? null : widget.controller.personalChatRepository,
        size: 40,
      );
    }
    return customer ? CxAvatar(seed: c.peerId ?? c.id, name: c.displayTitle, size: 40) : ConnectAvatar(name: c.displayTitle, size: 40);
  }

  @override
  Widget build(BuildContext context) {
    final p = ConnectPalette.of(context);
    final customer = CxScope.of(context);
    final items = [for (final c in _items ?? const <ConnectConversation>[]) if (matchesSearch(_query, [c.displayTitle, c.title])) c];
    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.72,
      child: Column(
        key: const Key('shareSheet'),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text('Chia sẻ', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: p.ink)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
            child: TextField(
              key: const Key('shareSearch'),
              onChanged: (v) => setState(() => _query = v),
              textInputAction: TextInputAction.search,
              style: TextStyle(color: p.ink, fontSize: 15),
              decoration: p.search('Tìm kiếm'),
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 2, 16, 4),
              child: Text(_error!, key: const Key('shareError'), style: TextStyle(color: p.danger, fontSize: 13)),
            ),
          Expanded(
            child: _items == null
                ? Center(
                    child: _failed
                        ? TextButton(key: const Key('shareRetry'), onPressed: () => unawaited(_load()), child: const Text('Thử lại'))
                        : CircularProgressIndicator(color: p.brand),
                  )
                : items.isEmpty
                    ? Center(child: Text('Chưa có cuộc trò chuyện', style: TextStyle(color: p.muted, fontSize: 14)))
                    : ListView.builder(
                        itemCount: items.length,
                        itemBuilder: (_, i) {
                          final c = items[i];
                          return ListTile(
                            key: Key('share_${c.id}'),
                            minTileHeight: 56,
                            leading: _avatar(c, customer: customer),
                            title: Text(c.displayTitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: p.ink, fontSize: 15, fontWeight: FontWeight.w500)),
                            trailing: _sending == c.id
                                ? SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: p.brand))
                                : BrandSlotIcon.lucide(MobileIconSlots.connectPortalMessageForward, LucideIcons.forward, size: 18, color: p.muted),
                            onTap: _sending == null ? () => unawaited(_send(c)) : null,
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}

/// Thẻ bài Nhật ký trong bong bóng chat (tin `kind: social_post`): ảnh + tên tác giả, đoạn trích (hoặc `Bài viết của <tên>` khi bị giới hạn), dấu có
/// ảnh / video, nhãn "Nhật ký". Bấm mở bài (`GET personal/social/posts/:id`, máy chủ kiểm lại quyền xem; không thấy → "Bài viết không còn xem được").
class PersonalSharedPostCard extends StatelessWidget {
  const PersonalSharedPostCard({super.key, required this.controller, required this.card, required this.isMe, this.look = PersonalFeedLook.customer});

  final PersonalSpaceController controller;
  final ConnectSocialPostCard card;
  final bool isMe;
  final PersonalFeedLook look;

  /// Thẻ cho tin [m] (null = tin không mang thẻ hợp lệ: vẽ chữ dự phòng).
  static Widget? maybe(BuildContext context, PersonalSpaceController controller, ChatMessage m, {required bool isMe, PersonalFeedLook look = PersonalFeedLook.customer}) {
    final card = ConnectSocialPostCard.tryParse(m.socialPost);
    if (card == null) return null;
    return PersonalSharedPostCard(key: Key('sharedPost-${m.id}'), controller: controller, card: card, isMe: isMe, look: look);
  }

  @override
  Widget build(BuildContext context) {
    final p = ConnectPalette.of(context);
    final excerpt = card.excerpt;
    final restricted = card.restricted || excerpt == null || excerpt.isEmpty;
    return look.scope(
      controller.social,
      ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 180, maxWidth: 260),
        child: Material(
          color: p.card,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            key: const Key('sharedPostOpen'),
            borderRadius: BorderRadius.circular(12),
            onTap: () => unawaited(openPersonalSocialPost(context, controller, card.postId, look: look)),
            child: Container(
              padding: const EdgeInsets.fromLTRB(10, 9, 10, 8),
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: p.line)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      SocialUserAvatar(user: SocialUserRef(id: card.authorId, name: card.authorName, avatarUrl: card.authorAvatarUrl), radius: 13),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          // Bị giới hạn: một dòng "Bài viết của <tên>", không đoạn trích.
                          restricted || card.authorName.trim().isEmpty ? card.title : card.authorName.trim(),
                          key: restricted ? const Key('sharedPostText') : null,
                          maxLines: restricted ? 2 : 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: p.ink),
                        ),
                      ),
                      if (card.hasMedia) ...[
                        const SizedBox(width: 6),
                        BrandSlotIcon.lucide(MobileIconSlots.connectPortalFeedImage, LucideIcons.image, size: 16, color: p.muted),
                      ],
                    ],
                  ),
                  if (!restricted) ...[
                    const SizedBox(height: 6),
                    Text(excerpt, key: const Key('sharedPostText'), maxLines: 4, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, height: 1.35, color: p.ink)),
                  ],
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      BrandSlotIcon.lucide(MobileIconSlots.connectPortalTabFeed, LucideIcons.clock3, size: 13, color: p.muted),
                      const SizedBox(width: 4),
                      Text('Nhật ký', style: TextStyle(fontSize: 12, color: p.muted)),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
