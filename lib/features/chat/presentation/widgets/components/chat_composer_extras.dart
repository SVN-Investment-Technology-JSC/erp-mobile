import 'package:flutter/material.dart';
import '../../../../../core/i18n/app_i18n.dart';
import '../../../data/models/chat_models.dart';
import '../../thread/chat_composer_menu_logic.dart';
import '../../../../../shared/widgets/user_avatar.dart';
import 'chat_thread_status_widgets.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

/// Thanh hiển thị trạng thái "Đang nhập..." phía trên ô soạn tin nhắn.
class ChatTypingIndicatorBar extends StatelessWidget {
  final List<String> typingNames;

  const ChatTypingIndicatorBar({super.key, required this.typingNames});

  @override
  Widget build(BuildContext context) {
    if (typingNames.isEmpty) return const SizedBox.shrink();
    // Tên rỗng = người gõ không được lộ (kênh khách: nhân viên khách chưa biết): chỉ báo "Đang soạn tin...".
    final named = [for (final n in typingNames) if (n.trim().isNotEmpty) n];
    final label = named.isEmpty
        ? 'Đang soạn tin...'
        : (typingNames.length == 1
              ? '${named.first} đang nhập...'
              : (typingNames.length == 2 && named.length == 2
                    ? '${named[0]} và ${named[1]} đang nhập...'
                    : '${named.first} và ${typingNames.length - 1} người khác đang nhập...'));

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      color: WebPalette.neutral50,
      child: Row(
        children: [
          // Ba chấm nhấp nhô như web (thay vòng quay).
          const ChatTypingDots(),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11.5, fontStyle: FontStyle.italic, color: WebPalette.neutral500),
            ),
          ),
        ],
      ),
    );
  }
}

/// Danh sách gợi ý @mention khi đang gõ trong ô soạn tin nhắn.
class ChatMentionSuggestionsBar extends StatelessWidget {
  final List<ChatPerson> suggestions;
  final ValueChanged<ChatPerson> onSelect;

  const ChatMentionSuggestionsBar({super.key, required this.suggestions, required this.onSelect});

  @override
  Widget build(BuildContext context) {
    if (suggestions.isEmpty) return const SizedBox.shrink();
    return Container(
      constraints: const BoxConstraints(maxHeight: 160),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: WebPalette.neutral200)),
      ),
      child: ListView.separated(
        shrinkWrap: true,
        padding: const EdgeInsets.symmetric(vertical: 4),
        itemCount: suggestions.length,
        separatorBuilder: (_, _) => const Divider(height: 1, color: WebPalette.neutral100),
        itemBuilder: (context, index) {
          final person = suggestions[index];
          return ListTile(
            dense: true,
            visualDensity: VisualDensity.compact,
            leading: UserAvatar(userId: person.id, name: person.fullName, size: 28, fontSize: 11),
            title: Text(
              person.fullName,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: WebPalette.neutral900),
            ),
            onTap: () => onSelect(person),
          );
        },
      ),
    );
  }
}

/// Dung lượng tệp chờ gửi dạng ngắn: 35 KB, 1,2 MB.
String chatPendingFileSize(int bytes) {
  if (bytes < 1024) return '$bytes B';
  final kb = bytes / 1024;
  if (kb < 1024) return '${kb < 10 ? kb.toStringAsFixed(1).replaceAll('.', ',') : kb.round()} KB';
  final mb = kb / 1024;
  return '${mb.toStringAsFixed(1).replaceAll('.', ',')} MB';
}

/// Thanh xem trước các tệp/ảnh đã tải lên và đang chờ gửi cùng tin nhắn.
class ChatPendingAttachmentsBar extends StatelessWidget {
  final List<ChatAttachment> attachments;
  final bool isUploading;
  final ValueChanged<String> onRemove;

  const ChatPendingAttachmentsBar({
    super.key,
    required this.attachments,
    required this.isUploading,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    if (attachments.isEmpty && !isUploading) return const SizedBox.shrink();
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: const BoxDecoration(
        color: WebPalette.neutral50,
        border: Border(bottom: BorderSide(color: WebPalette.neutral200)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            ...attachments.map(
              (att) => Container(
                margin: const EdgeInsets.only(right: 8),
                padding: const EdgeInsets.fromLTRB(6, 6, 2, 6),
                constraints: const BoxConstraints(minWidth: 150, maxWidth: 240),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: WebPalette.neutral300),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(color: WebPalette.neutral100Xeff6ff, borderRadius: BorderRadius.circular(8)),
                      child: Icon(
                        att.isImage ? LucideIcons.image : LucideIcons.paperclip,
                        size: 18,
                        color: WebPalette.info500,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            att.fileName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: WebPalette.neutral800),
                          ),
                          if (att.sizeBytes > 0)
                            Text(
                              chatPendingFileSize(att.sizeBytes),
                              style: const TextStyle(fontSize: 11, color: WebPalette.neutral500),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 2),
                    // Vùng bấm đủ lớn (32x32) cho ngón tay, không đè lên tên tệp.
                    InkResponse(
                      key: ValueKey('pendingRemove-${att.id}'),
                      onTap: () => onRemove(att.id),
                      radius: 18,
                      child: const SizedBox(
                        width: 32,
                        height: 32,
                        child: Icon(LucideIcons.x, size: 18, color: WebPalette.neutral500),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (isUploading)
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 8),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
                    SizedBox(width: 6),
                    Text('Đang tải tệp...', style: TextStyle(fontSize: 12, color: WebPalette.neutral500)),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Bảng chọn của nút ba chấm ở ô soạn tin: chụp ảnh, ảnh, tệp, danh thiếp, vị trí. Trả [ChatComposerAction] đã chọn.
class ChatComposerMenuSheet extends StatelessWidget {
  final List<ChatComposerAction> actions;

  /// Vị trí icon thay vị trí chung của từng mục (vỏ khách: `connect.portal.composer.*`).
  final Map<ChatComposerAction, String> slots;

  const ChatComposerMenuSheet({super.key, required this.actions, this.slots = const {}});

  static IconData _iconOf(ChatComposerAction action) => switch (action) {
    ChatComposerAction.camera => LucideIcons.camera,
    ChatComposerAction.image => LucideIcons.images,
    ChatComposerAction.file => LucideIcons.paperclip,
    ChatComposerAction.contact => LucideIcons.contact,
    ChatComposerAction.location => LucideIcons.mapPin,
    ChatComposerAction.projectDocument => LucideIcons.folderOpen,
  };

  static String _slotOf(ChatComposerAction action) => switch (action) {
    ChatComposerAction.camera => MobileIconSlots.chatComposerCamera,
    ChatComposerAction.image => MobileIconSlots.chatComposerImage,
    ChatComposerAction.file => MobileIconSlots.chatComposerFile,
    ChatComposerAction.contact => MobileIconSlots.chatComposerContactCard,
    ChatComposerAction.location => MobileIconSlots.chatComposerLocation,
    ChatComposerAction.projectDocument => MobileIconSlots.sidebarWorkspaceDocuments,
  };

  static String _labelOf(ChatComposerAction action) => switch (action) {
    ChatComposerAction.camera => 'chat.composer.camera'.tr(),
    ChatComposerAction.image => 'Ảnh, video',
    ChatComposerAction.file => 'Tệp',
    ChatComposerAction.contact => 'Danh thiếp',
    ChatComposerAction.location => 'Vị trí',
    ChatComposerAction.projectDocument => 'Tài liệu dự án',
  };

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: EdgeInsets.fromLTRB(16, 0, 16, MediaQuery.of(context).padding.bottom + 16),
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          for (final action in actions)
            Expanded(
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => Navigator.pop(context, action),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CircleAvatar(
                        radius: 22,
                        backgroundColor: WebPalette.neutral100Xeff6ff,
                        child: BrandSlotIcon.lucide(slots[action] ?? _slotOf(action), _iconOf(action), color: WebPalette.info500, size: 22),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _labelOf(action),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: WebPalette.neutral700),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
