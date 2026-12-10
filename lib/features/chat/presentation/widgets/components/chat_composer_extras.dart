import 'package:flutter/material.dart';
import '../../../data/models/chat_models.dart';
import '../../thread/chat_composer_menu_logic.dart';
import '../../../../../shared/widgets/user_avatar.dart';

/// Thanh hiển thị trạng thái "Đang nhập..." phía trên ô soạn tin nhắn.
class ChatTypingIndicatorBar extends StatelessWidget {
  final List<String> typingNames;

  const ChatTypingIndicatorBar({super.key, required this.typingNames});

  @override
  Widget build(BuildContext context) {
    if (typingNames.isEmpty) return const SizedBox.shrink();
    final label = typingNames.length == 1
        ? '${typingNames.first} đang nhập...'
        : (typingNames.length == 2
              ? '${typingNames[0]} và ${typingNames[1]} đang nhập...'
              : '${typingNames.first} và ${typingNames.length - 1} người khác đang nhập...');

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      color: const Color(0xFFF8FAFC),
      child: Row(
        children: [
          const SizedBox(
            width: 12,
            height: 12,
            child: CircularProgressIndicator(strokeWidth: 1.8, color: Color(0xFF2563EB)),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11.5, fontStyle: FontStyle.italic, color: Color(0xFF64748B)),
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
        border: Border(top: BorderSide(color: Color(0xFFE2E8F0))),
      ),
      child: ListView.separated(
        shrinkWrap: true,
        padding: const EdgeInsets.symmetric(vertical: 4),
        itemCount: suggestions.length,
        separatorBuilder: (_, _) => const Divider(height: 1, color: Color(0xFFF1F5F9)),
        itemBuilder: (context, index) {
          final person = suggestions[index];
          return ListTile(
            dense: true,
            visualDensity: VisualDensity.compact,
            leading: UserAvatar(userId: person.id, name: person.fullName, size: 28, fontSize: 11),
            title: Text(
              person.fullName,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF0F172A)),
            ),
            subtitle: person.email.isNotEmpty
                ? Text(
                    person.email,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                  )
                : null,
            onTap: () => onSelect(person),
          );
        },
      ),
    );
  }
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
        color: Color(0xFFF8FAFC),
        border: Border(bottom: BorderSide(color: Color(0xFFE2E8F0))),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            ...attachments.map(
              (att) => Container(
                margin: const EdgeInsets.only(right: 8),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFCBD5E1)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      att.isImage ? Icons.image_outlined : Icons.attach_file_rounded,
                      size: 16,
                      color: const Color(0xFF2563EB),
                    ),
                    const SizedBox(width: 6),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 140),
                      child: Text(
                        att.fileName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF1E293B)),
                      ),
                    ),
                    const SizedBox(width: 4),
                    GestureDetector(
                      onTap: () => onRemove(att.id),
                      child: const Icon(Icons.close_rounded, size: 16, color: Color(0xFF64748B)),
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
                    Text('Đang tải tệp...', style: TextStyle(fontSize: 12, color: Color(0xFF64748B))),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Bảng chọn của nút ba chấm ở ô soạn tin: ảnh, tệp, danh thiếp. Trả [ChatComposerAction] đã chọn.
class ChatComposerMenuSheet extends StatelessWidget {
  final List<ChatComposerAction> actions;

  const ChatComposerMenuSheet({super.key, required this.actions});

  static const _meta = {
    ChatComposerAction.image: (Icons.image_outlined, 'Hình ảnh'),
    ChatComposerAction.file: (Icons.attach_file_rounded, 'Tệp'),
    ChatComposerAction.contact: (Icons.contact_phone_outlined, 'Danh thiếp'),
    ChatComposerAction.location: (Icons.location_on_outlined, 'Vị trí'),
  };

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: EdgeInsets.fromLTRB(16, 0, 16, MediaQuery.of(context).padding.bottom + 16),
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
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
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CircleAvatar(
                        radius: 24,
                        backgroundColor: const Color(0xFFEFF6FF),
                        child: Icon(_meta[action]!.$1, color: const Color(0xFF2563EB)),
                      ),
                      const SizedBox(height: 6),
                      Text(_meta[action]!.$2, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Color(0xFF334155))),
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
