import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';
import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';

/// MENU TIN NHẮN DÙNG CHUNG của mọi khung chat (chat nội bộ, chat công việc, kênh khách ERP Connect cả hai phía), theo
/// `docs/chat-thao-tac-chuan.md` §2: nhấn giữ bong bóng / ảnh / tệp, hoặc nút "⋯" cạnh bong bóng, đều mở CÙNG menu này. Nơi gọi chỉ truyền
/// khả năng + hàm xử lý ([ChatMessageMenuItems]); mục nào không có hàm thì ẨN, thứ tự và chữ các mục còn lại giữ nguyên.

/// "Thu hồi trong 15 phút sau khi gửi" / "... 2 giờ ..." / "... 1 ngày ..." / "Thu hồi không giới hạn thời gian" (web `recallWindowText`).
String chatRecallWindowText(int windowMinutes) {
  if (windowMinutes <= 0) return 'Thu hồi không giới hạn thời gian';
  if (windowMinutes % 1440 == 0) return 'Thu hồi trong ${windowMinutes ~/ 1440} ngày sau khi gửi';
  if (windowMinutes % 60 == 0) return 'Thu hồi trong ${windowMinutes ~/ 60} giờ sau khi gửi';
  return 'Thu hồi trong $windowMinutes phút sau khi gửi';
}

/// Hàng 6 cảm xúc ở đầu menu (thích, tim, haha, wow, buồn, giận), như spec.
const List<(String, String)> kChatMenuReactions = [('like', '👍'), ('love', '❤️'), ('haha', '😆'), ('wow', '😮'), ('sad', '😢'), ('angry', '😡')];

/// Một mục riêng của phân hệ (Tạo việc, Biến thành…, Gỡ tin): đứng sau "Đặt làm ảnh nhóm", trước vạch ngăn.
class ChatMenuExtraItem {
  const ChatMenuExtraItem({required this.key, required this.icon, required this.label, required this.onTap, this.widgetKey, this.danger = false, this.lucide});
  final String key;

  /// Biểu tượng chữ (emoji) khi không có [lucide].
  final String icon;
  final String label;
  final VoidCallback onTap;

  /// Khoá widget riêng của mục (vd. mục "Biến thành…" của M5 cần `Key('workMenuItem')`); null thì dùng `Key('msgMenu-$key')`.
  final Key? widgetKey;

  /// Chữ đỏ (mục nguy hiểm).
  final bool danger;

  /// Icon Lucide theo vị trí icon (`slot`, mặc định); có thì thay cho [icon] chữ.
  final (String?, IconData)? lucide;
}

/// Khả năng + hàm xử lý của menu một tin. Hàm null = mục ẩn.
class ChatMessageMenuItems {
  const ChatMessageMenuItems({
    this.onReact,
    this.myReaction,
    this.onReply,
    this.replyLabel = 'Trả lời',
    this.onForward,
    this.onCopy,
    this.onDownload,
    this.downloadLabel = 'Tải xuống',
    this.onShare,
    this.pinned = false,
    this.onTogglePin,
    this.saved = false,
    this.onToggleSave,
    this.onRemind,
    this.onMarkUnread,
    this.onEdit,
    this.onSetGroupAvatar,
    this.extras = const [],
    this.onRecall,
    this.recallable = true,
    this.recallNote,
    this.onHide,
    this.slots = const {},
  });

  /// Vị trí icon thay vị trí chung theo mã mục (`reply`, `forward`; vỏ khách: `connect.portal.message.*`).
  final Map<String, String> slots;

  /// Thả cảm xúc (`love`, `haha`...); bấm lại cảm xúc đang chọn là bỏ.
  final void Function(String reaction)? onReact;
  final String? myReaction;
  final VoidCallback? onReply;

  /// "Trả lời", hoặc "Trả lời ảnh này" / "Trả lời tệp này" khi menu mở trên một ảnh/tệp của album (như web).
  final String replyLabel;
  final VoidCallback? onForward;
  final VoidCallback? onCopy;
  final VoidCallback? onDownload;

  /// "Tải xuống" (một tệp) / "Tải xuống tất cả (n tệp)".
  final String downloadLabel;

  /// "Chia sẻ tệp": đưa tệp ra ứng dụng khác qua bảng chia sẻ của điện thoại.
  final VoidCallback? onShare;
  final bool pinned;
  final VoidCallback? onTogglePin;
  final bool saved;
  final VoidCallback? onToggleSave;
  final VoidCallback? onRemind;
  final VoidCallback? onMarkUnread;
  final VoidCallback? onEdit;
  final VoidCallback? onSetGroupAvatar;
  final List<ChatMenuExtraItem> extras;

  /// Thu hồi (chỉ tin của mình). [recallable] false: mục mờ kèm "Quá hạn" và dòng [recallNote].
  final VoidCallback? onRecall;
  final bool recallable;
  final String? recallNote;

  /// Xoá chỉ ở phía tôi.
  final VoidCallback? onHide;
}

/// Một dòng của menu (dữ liệu thuần, test được không cần vẽ).
class ChatMessageMenuRow {
  const ChatMessageMenuRow({
    required this.id,
    required this.label,
    required this.icon,
    this.slot,
    this.emoji,
    this.onTap,
    this.danger = false,
    this.disabled = false,
    this.note,
    this.widgetKey,
  });

  /// Mã mục: `reply`, `forward`, `copy`, `download`, `share`, `pin`, `save`, `remind`, `unread`, `edit`, `groupAvatar`, mục riêng, `recall`,
  /// `hide`. Khoá widget mặc định `Key('msgMenu-$id')`.
  final String id;
  final String label;
  final IconData icon;
  final String? slot;

  /// Biểu tượng chữ của mục riêng (khi không có icon Lucide).
  final String? emoji;
  final VoidCallback? onTap;
  final bool danger;
  final bool disabled;

  /// Chữ nhỏ bên phải ("Quá hạn").
  final String? note;
  final Key? widgetKey;
}

/// Các dòng của menu theo ĐÚNG thứ tự spec §2, chia hai nhóm: nhóm thường và nhóm đỏ (sau vạch ngăn).
({List<ChatMessageMenuRow> main, List<ChatMessageMenuRow> danger}) chatMessageMenuRows(ChatMessageMenuItems items) {
  final main = <ChatMessageMenuRow>[
    if (items.onReply != null)
      ChatMessageMenuRow(id: 'reply', label: items.replyLabel, icon: LucideIcons.reply, slot: items.slots['reply'] ?? MobileIconSlots.chatMessageReply, onTap: items.onReply),
    if (items.onForward != null)
      ChatMessageMenuRow(id: 'forward', label: 'Chuyển tiếp', icon: LucideIcons.forward, slot: items.slots['forward'] ?? MobileIconSlots.chatMessageForward, onTap: items.onForward),
    if (items.onCopy != null) ChatMessageMenuRow(id: 'copy', label: 'Sao chép', icon: LucideIcons.copy, slot: MobileIconSlots.chatMessageCopy, onTap: items.onCopy),
    if (items.onDownload != null)
      ChatMessageMenuRow(id: 'download', label: items.downloadLabel, icon: LucideIcons.download, slot: MobileIconSlots.chatMessageDownload, onTap: items.onDownload),
    if (items.onShare != null)
      ChatMessageMenuRow(id: 'share', label: 'Chia sẻ tệp', icon: LucideIcons.share, slot: MobileIconSlots.chatMessageShare, onTap: items.onShare),
    if (items.onTogglePin != null)
      ChatMessageMenuRow(
        id: 'pin',
        label: items.pinned ? 'Bỏ ghim tin nhắn' : 'Ghim tin nhắn',
        icon: items.pinned ? LucideIcons.pinOff : LucideIcons.pin,
        slot: MobileIconSlots.chatMessagePin,
        onTap: items.onTogglePin,
      ),
    if (items.onToggleSave != null)
      ChatMessageMenuRow(
        id: 'save',
        label: items.saved ? 'Bỏ lưu tin nhắn' : 'Lưu tin nhắn',
        icon: items.saved ? LucideIcons.bookmarkX : LucideIcons.bookmark,
        slot: MobileIconSlots.connectToolsSavedMessages,
        onTap: items.onToggleSave,
      ),
    if (items.onRemind != null)
      ChatMessageMenuRow(id: 'remind', label: 'Nhắc hẹn', icon: LucideIcons.alarmClockPlus, slot: MobileIconSlots.chatMessageRemind, onTap: items.onRemind),
    if (items.onMarkUnread != null)
      ChatMessageMenuRow(id: 'unread', label: 'Đánh dấu chưa đọc', icon: LucideIcons.messageSquareDot, onTap: items.onMarkUnread),
    if (items.onEdit != null) ChatMessageMenuRow(id: 'edit', label: 'Sửa tin', icon: LucideIcons.pencil, slot: MobileIconSlots.chatMessageEdit, onTap: items.onEdit),
    if (items.onSetGroupAvatar != null)
      ChatMessageMenuRow(id: 'groupAvatar', label: 'Đặt làm ảnh nhóm', icon: LucideIcons.image, slot: MobileIconSlots.chatMediaSetGroupAvatar, onTap: items.onSetGroupAvatar),
    for (final e in items.extras)
      ChatMessageMenuRow(
        id: e.key,
        label: e.label,
        icon: e.lucide?.$2 ?? LucideIcons.zap,
        slot: e.lucide?.$1,
        emoji: e.lucide == null ? e.icon : null,
        onTap: e.onTap,
        danger: e.danger,
        widgetKey: e.widgetKey,
      ),
  ];
  final danger = <ChatMessageMenuRow>[
    if (items.onRecall != null)
      ChatMessageMenuRow(
        id: 'recall',
        label: 'Thu hồi',
        icon: LucideIcons.undo2,
        slot: MobileIconSlots.chatMessageDelete,
        onTap: items.onRecall,
        danger: true,
        disabled: !items.recallable,
        note: items.recallable ? null : 'Quá hạn',
      ),
    if (items.onHide != null) ChatMessageMenuRow(id: 'hide', label: 'Xoá chỉ ở phía tôi', icon: LucideIcons.trash2, onTap: items.onHide, danger: true),
  ];
  return (main: main, danger: danger);
}

/// Chữ các mục theo thứ tự (để so menu giữa các khung chat).
List<String> chatMessageMenuLabels(ChatMessageMenuItems items) {
  final rows = chatMessageMenuRows(items);
  return [for (final r in [...rows.main, ...rows.danger]) r.label];
}

/// Có mục nào để mở menu không (tin thu hồi ở nơi không có "Xoá chỉ ở phía tôi" thì không mở).
bool chatMessageMenuHasContent(ChatMessageMenuItems items) {
  final rows = chatMessageMenuRows(items);
  return items.onReact != null || rows.main.isNotEmpty || rows.danger.isNotEmpty;
}

/// Mở menu tin nhắn dùng chung (bảng dưới màn, theo màu sáng/tối của ứng dụng): hàng cảm xúc ở đầu, rồi các mục; nhóm đỏ sau vạch ngăn.
/// Bấm ngoài / kéo xuống: đóng.
Future<void> showChatMessageMenu(BuildContext context, ChatMessageMenuItems items) {
  final rows = chatMessageMenuRows(items);
  return showAppModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (ctx) {
      final theme = Theme.of(ctx);
      final cs = theme.colorScheme;
      final surface = cs.surface;
      final ink = cs.onSurface;
      final sub = cs.onSurfaceVariant;
      final dangerColor = cs.error;
      final shadow = Colors.black.withValues(alpha: theme.brightness == Brightness.dark ? 0.5 : 0.16);

      void choose(VoidCallback work) {
        Navigator.pop(ctx);
        work();
      }

      Widget row(ChatMessageMenuRow r) {
        final color = r.danger ? dangerColor : ink;
        final onTap = r.onTap;
        return InkWell(
          key: r.widgetKey ?? Key('msgMenu-${r.id}'),
          onTap: r.disabled || onTap == null ? null : () => choose(onTap),
          child: Opacity(
            opacity: r.disabled ? 0.45 : 1,
            child: Container(
              constraints: const BoxConstraints(minHeight: 46),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                children: [
                  SizedBox(
                    width: 24,
                    child: r.emoji != null
                        ? Text(r.emoji!, textAlign: TextAlign.center, style: TextStyle(fontSize: 16, color: color))
                        : Align(alignment: Alignment.centerLeft, child: BrandSlotIcon.lucide(r.slot, r.icon, size: 19, color: color)),
                  ),
                  const SizedBox(width: 12),
                  // Màn hẹp / chữ to: nhãn dài xuống dòng thay vì tràn.
                  Expanded(
                    child: Text(r.label, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: color)),
                  ),
                  if (r.note != null) ...[
                    const SizedBox(width: 8),
                    Text(r.note!, style: TextStyle(fontSize: 12.5, color: sub)),
                  ],
                ],
              ),
            ),
          ),
        );
      }

      final recallRow = rows.danger.where((r) => r.id == 'recall').firstOrNull;
      final children = <Widget>[
        for (final r in rows.main) row(r),
        if (rows.main.isNotEmpty && rows.danger.isNotEmpty) Divider(height: 9, thickness: 1, color: cs.outlineVariant.withValues(alpha: 0.6)),
        for (final r in rows.danger) ...[
          row(r),
          if (r.id == 'recall' && recallRow != null && recallRow.disabled && (items.recallNote ?? '').isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(52, 0, 16, 8),
              child: Text('${items.recallNote}.', key: const Key('msgMenu-recallNote'), style: TextStyle(fontSize: 12.5, color: sub)),
            ),
        ],
      ];

      return SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (items.onReact != null) ...[
                Center(
                  child: Container(
                    key: const Key('msgMenu-reactions'),
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: surface,
                      borderRadius: BorderRadius.circular(36),
                      boxShadow: [BoxShadow(color: shadow, blurRadius: 18, offset: const Offset(0, 6))],
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (final (key, emoji) in kChatMenuReactions)
                            GestureDetector(
                              key: Key('msgMenu-react-$key'),
                              onTap: () => choose(() => items.onReact!(key)),
                              child: Container(
                                margin: const EdgeInsets.symmetric(horizontal: 2),
                                padding: const EdgeInsets.all(6),
                                decoration: BoxDecoration(
                                  color: items.myReaction == key ? cs.primary.withValues(alpha: 0.22) : Colors.transparent,
                                  shape: BoxShape.circle,
                                ),
                                child: Text(emoji, style: const TextStyle(fontSize: 30, height: 1.15)),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
              ],
              if (children.isNotEmpty)
                Container(
                  key: const Key('msgMenu'),
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  decoration: BoxDecoration(
                    color: surface,
                    borderRadius: BorderRadius.circular(14),
                    boxShadow: [BoxShadow(color: shadow, blurRadius: 14, offset: const Offset(0, 4))],
                  ),
                  constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.72),
                  child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: children)),
                ),
            ],
          ),
        ),
      );
    },
  );
}
