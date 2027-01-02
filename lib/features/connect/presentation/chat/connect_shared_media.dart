import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../../chat/data/models/chat_models.dart';
import '../../../chat/presentation/screens/chat_shared_media_screen.dart';
import '../../../chat/presentation/widgets/components/chat_info_kit.dart';
import '../../data/connect_chat_mapper.dart';
import '../../domain/connect_models.dart';
import '../../domain/connect_repositories.dart';
import 'connect_group_avatar.dart';
import '../connect_style.dart' show connectCachePx;

/// Mở màn "Ảnh/Video, File, Link" của chat nội bộ cho hội thoại kênh khách: nạp trang mục chia sẻ và URL tệp qua API Connect, ảnh mở
/// bằng màn xem ảnh của chat nội bộ (vừa khung, chụm/chạm đúp để phóng). [tab]: 0 Ảnh/Video, 1 Tệp, 2 Liên kết.
/// [canSetGroupAvatar]: nhóm cho mình đổi ảnh thì màn xem ảnh có "Đặt ảnh nhóm" (ảnh của mình đặt thẳng, ảnh người khác tải lại);
/// đặt xong gọi [onAvatarChanged].
Future<void> openConnectSharedMedia(
  BuildContext context, {
  required ConnectChatRepository repository,
  required String conversationId,
  required int tab,
  bool isGroup = false,
  List<ConnectParticipant> people = const [],
  bool canSetGroupAvatar = false,
  String? selfId,
  VoidCallback? onAvatarChanged,
}) {
  final names = {for (final p in people) p.id: p.displayName};
  // Ảnh đã nạp ở các trang (tên tệp, loại, người gửi) để "Đặt ảnh nhóm" biết ảnh của ai và tải lại đúng loại.
  final seen = <String, ChatSharedItem>{};
  Future<void> setAvatar(BuildContext ctx, String attachmentId) async {
    final messenger = ScaffoldMessenger.maybeOf(ctx);
    final item = seen[attachmentId];
    final a = item?.attachment;
    try {
      await setConnectGroupAvatarFromAttachment(
        repository: repository,
        conversationId: conversationId,
        attachmentId: attachmentId,
        fileName: a?.fileName ?? 'group-avatar.jpg',
        contentType: a?.contentType ?? 'image/jpeg',
        mine: item == null || selfId == null ? null : item.senderId.toLowerCase() == selfId.toLowerCase(),
      );
      messenger?.showSnackBar(SnackBar(content: Text('connect.group.avatar_updated'.tr()), behavior: SnackBarBehavior.floating));
      onAvatarChanged?.call();
    } catch (e) {
      messenger?.showSnackBar(SnackBar(content: Text(connectAvatarErrorText(e)), backgroundColor: Colors.redAccent, behavior: SnackBarBehavior.floating));
    }
  }

  return Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (ctx) => ChatSharedMediaScreen(
        conversationId: conversationId,
        isGroup: isGroup && canSetGroupAvatar,
        onSetGroupAvatar: isGroup && canSetGroupAvatar ? (id) => setAvatar(ctx, id) : null,
        initialTab: tab,
        // Máy chủ Connect chỉ nạp LÙI (mới → cũ, mốc là mã tệp): màn xem ảnh bắt đầu từ các ảnh đã nạp rồi nạp lùi.
        backwardOnly: true,
        pageLoader: (kind, {before, after, required limit}) async {
          final page = connectSharedPageToChat(
            await repository.listShared(conversationId, ConnectSharedKind.values.byName(kind), before: before, after: after, limit: limit),
          );
          for (final it in page.items) {
            if (it.attachment != null) seen[it.attachment!.id] = it;
          }
          return page;
        },
        urlLoader: (a) => repository.attachmentUrl(a.id),
        downloadUrlLoader: (a) => repository.attachmentUrl(a.id, download: true),
        nameOf: (id) => names[id] ?? '',
      ),
    ),
  );
}

/// Thẻ "Ảnh/Video, Tệp, Liên kết" như màn thông tin hội thoại của chat nội bộ (dùng ở thông tin khách và thông tin nhóm khách).
class ConnectSharedMediaCard extends StatelessWidget {
  const ConnectSharedMediaCard({
    super.key,
    required this.repository,
    required this.conversationId,
    this.isGroup = false,
    this.people = const [],
    this.canSetGroupAvatar = false,
    this.selfId,
    this.onAvatarChanged,
  });

  final ConnectChatRepository repository;
  final String conversationId;
  final bool isGroup;
  final List<ConnectParticipant> people;

  /// Nhóm cho mình đổi ảnh: màn xem ảnh của kho có "Đặt ảnh nhóm".
  final bool canSetGroupAvatar;
  final String? selfId;
  final VoidCallback? onAvatarChanged;

  @override
  Widget build(BuildContext context) {
    void open(int tab) => openConnectSharedMedia(
      context,
      repository: repository,
      conversationId: conversationId,
      tab: tab,
      isGroup: isGroup,
      people: people,
      canSetGroupAvatar: canSetGroupAvatar,
      selfId: selfId,
      onAvatarChanged: onAvatarChanged,
    );
    return ChatInfoCard(
      children: [
        ChatInfoTile(key: const Key('infoMedia'), slot: MobileIconSlots.connectConversationMedia, icon: LucideIcons.images, title: 'connect.chat.shared_media'.tr(), onTap: () => open(0)),
        ChatInfoTile(key: const Key('infoFiles'), slot: MobileIconSlots.connectConversationFiles, icon: LucideIcons.file, title: 'connect.chat.shared_files'.tr(), onTap: () => open(1)),
        ChatInfoTile(key: const Key('infoLinks'), slot: MobileIconSlots.connectConversationLinks, icon: LucideIcons.link2, title: 'connect.chat.shared_links'.tr(), onTap: () => open(2)),
      ],
    );
  }
}

/// Kiểu Zalo (màn Tuỳ chọn của khách): MỘT dòng "Ảnh, file, link" + dải ảnh nhỏ (tối đa 4 ảnh mới nhất); bấm mở màn Ảnh/Video - Tệp - Liên kết.
class ConnectSharedMediaStrip extends StatefulWidget {
  const ConnectSharedMediaStrip({
    super.key,
    required this.repository,
    required this.conversationId,
    this.isGroup = false,
    this.people = const [],
    this.canSetGroupAvatar = false,
    this.selfId,
    this.onAvatarChanged,
  });

  final ConnectChatRepository repository;
  final String conversationId;
  final bool isGroup;
  final List<ConnectParticipant> people;
  final bool canSetGroupAvatar;
  final String? selfId;
  final VoidCallback? onAvatarChanged;

  @override
  State<ConnectSharedMediaStrip> createState() => _ConnectSharedMediaStripState();
}

class _ConnectSharedMediaStripState extends State<ConnectSharedMediaStrip> {
  List<String> _urls = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final page = await widget.repository.listShared(widget.conversationId, ConnectSharedKind.media, limit: 4);
      final urls = <String>[];
      for (final it in page.items.take(4)) {
        final a = it.attachment;
        final url = a == null ? it.url : await widget.repository.attachmentUrl(a.id);
        if ((url ?? '').isNotEmpty) urls.add(url!);
      }
      if (mounted) setState(() => _urls = urls);
    } catch (_) {}
  }

  void _open() => openConnectSharedMedia(
    context,
    repository: widget.repository,
    conversationId: widget.conversationId,
    tab: 0,
    isGroup: widget.isGroup,
    people: widget.people,
    canSetGroupAvatar: widget.canSetGroupAvatar,
    selfId: widget.selfId,
    onAvatarChanged: widget.onAvatarChanged,
  );

  @override
  Widget build(BuildContext context) {
    return ChatInfoCard(
      children: [
        ChatInfoTile(key: const Key('infoMedia'), slot: MobileIconSlots.connectPortalInfoMedia, icon: LucideIcons.images, title: 'Ảnh, file, link', onTap: _open),
        if (_urls.isNotEmpty)
          Padding(
            key: const Key('infoMediaStrip'),
            padding: const EdgeInsets.fromLTRB(50, 0, 14, 12),
            child: Row(
              children: [
                for (final (i, u) in _urls.indexed) ...[
                  if (i > 0) const SizedBox(width: 6),
                  Expanded(
                    child: AspectRatio(
                      aspectRatio: 1,
                      child: InkWell(
                        onTap: _open,
                        borderRadius: BorderRadius.circular(8),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: LayoutBuilder(
                            builder: (context, c) => Image.network(
                              u,
                              fit: BoxFit.cover,
                              cacheWidth: connectCachePx(context, c.maxWidth.isFinite ? c.maxWidth : 120, max: 512),
                              errorBuilder: (_, _, _) => const ColoredBox(color: WebPalette.neutral100),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
                for (var i = _urls.length; i < 4; i++) ...[const SizedBox(width: 6), const Expanded(child: SizedBox())],
              ],
            ),
          ),
      ],
    );
  }
}
