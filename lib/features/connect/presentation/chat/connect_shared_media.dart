import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../../chat/presentation/screens/chat_shared_media_screen.dart';
import '../../../chat/presentation/widgets/components/chat_info_kit.dart';
import '../../data/connect_chat_mapper.dart';
import '../../domain/connect_models.dart';
import '../../domain/connect_repositories.dart';

/// Mở màn "Ảnh/Video, File, Link" của chat nội bộ cho hội thoại kênh khách: nạp trang mục chia sẻ và URL tệp qua API Connect, ảnh mở
/// bằng màn xem ảnh của chat nội bộ (vừa khung, chụm/chạm đúp để phóng). [tab]: 0 Ảnh/Video, 1 Tệp, 2 Liên kết.
Future<void> openConnectSharedMedia(
  BuildContext context, {
  required ConnectChatRepository repository,
  required String conversationId,
  required int tab,
  bool isGroup = false,
  List<ConnectParticipant> people = const [],
}) {
  final names = {for (final p in people) p.id: p.displayName};
  return Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => ChatSharedMediaScreen(
        conversationId: conversationId,
        isGroup: isGroup,
        initialTab: tab,
        pageLoader: (kind, {before, after, required limit}) async => connectSharedPageToChat(
          await repository.listShared(conversationId, ConnectSharedKind.values.byName(kind), before: before, after: after, limit: limit),
        ),
        urlLoader: (a) => repository.attachmentUrl(a.id),
        downloadUrlLoader: (a) => repository.attachmentUrl(a.id, download: true),
        nameOf: (id) => names[id] ?? '',
      ),
    ),
  );
}

/// Thẻ "Ảnh/Video, Tệp, Liên kết" như màn thông tin hội thoại của chat nội bộ (dùng ở thông tin khách và thông tin nhóm khách).
class ConnectSharedMediaCard extends StatelessWidget {
  const ConnectSharedMediaCard({super.key, required this.repository, required this.conversationId, this.isGroup = false, this.people = const []});

  final ConnectChatRepository repository;
  final String conversationId;
  final bool isGroup;
  final List<ConnectParticipant> people;

  @override
  Widget build(BuildContext context) {
    void open(int tab) => openConnectSharedMedia(context, repository: repository, conversationId: conversationId, tab: tab, isGroup: isGroup, people: people);
    return ChatInfoCard(
      children: [
        ChatInfoTile(key: const Key('infoMedia'), icon: LucideIcons.images, title: 'connect.chat.shared_media'.tr(), onTap: () => open(0)),
        ChatInfoTile(key: const Key('infoFiles'), icon: LucideIcons.file, title: 'connect.chat.shared_files'.tr(), onTap: () => open(1)),
        ChatInfoTile(key: const Key('infoLinks'), icon: LucideIcons.link2, title: 'connect.chat.shared_links'.tr(), onTap: () => open(2)),
      ],
    );
  }
}
