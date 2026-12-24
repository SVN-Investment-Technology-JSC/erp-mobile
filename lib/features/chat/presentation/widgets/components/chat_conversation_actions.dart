import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

/// Hàng hội thoại hỗ trợ vuốt sang trái kiểu iPhone để lộ nút Xóa ở bên phải,
/// và nhấn giữ (long-press) để mở menu tùy chọn kiểu Messenger.
class SwipeableConversationRow extends StatefulWidget {
  final String conversationId;
  final bool isOpen;
  final VoidCallback onOpenChanged;
  final VoidCallback onDeleteTap;
  final VoidCallback onLongPress;
  final Widget child;

  const SwipeableConversationRow({
    super.key,
    required this.conversationId,
    required this.isOpen,
    required this.onOpenChanged,
    required this.onDeleteTap,
    required this.onLongPress,
    required this.child,
  });

  @override
  State<SwipeableConversationRow> createState() => _SwipeableConversationRowState();
}

class _SwipeableConversationRowState extends State<SwipeableConversationRow> {
  static const double _actionWidth = 76.0;
  double _dragOffset = 0.0;
  bool _isDragging = false;

  @override
  void didUpdateWidget(covariant SwipeableConversationRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.isOpen && _dragOffset != 0.0 && !_isDragging) {
      _dragOffset = 0.0;
    } else if (widget.isOpen && _dragOffset == 0.0 && !_isDragging) {
      _dragOffset = -_actionWidth;
    }
  }

  void _handleDragUpdate(DragUpdateDetails details) {
    setState(() {
      _isDragging = true;
      _dragOffset = (_dragOffset + details.delta.dx).clamp(-_actionWidth, 0.0);
    });
  }

  void _handleDragEnd(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0.0;
    final shouldOpen = velocity < -250 || _dragOffset < -_actionWidth * 0.45;
    setState(() {
      _isDragging = false;
      _dragOffset = shouldOpen ? -_actionWidth : 0.0;
    });
    if (shouldOpen && !widget.isOpen) {
      HapticFeedback.lightImpact();
      widget.onOpenChanged();
    }
  }

  @override
  Widget build(BuildContext context) {
    final showAction = _dragOffset < -2.0;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Stack(
        children: [
          if (showAction)
            Positioned.fill(
              child: Align(
                alignment: Alignment.centerRight,
                child: SizedBox(
                  width: _actionWidth - 6,
                  height: double.infinity,
                  child: Material(
                    color: WebPalette.danger400Xef4444,
                    borderRadius: BorderRadius.circular(14),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: widget.onDeleteTap,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          BrandSlotIcon.lucide(MobileIconSlots.chatConversationDelete, LucideIcons.trash2, color: Colors.white, size: 22),
                          SizedBox(height: 2),
                          Text(
                            'Xóa',
                            style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          GestureDetector(
            onHorizontalDragUpdate: _handleDragUpdate,
            onHorizontalDragEnd: _handleDragEnd,
            onLongPress: () {
              HapticFeedback.mediumImpact();
              widget.onLongPress();
            },
            child: AnimatedContainer(
              duration: _isDragging ? Duration.zero : const Duration(milliseconds: 200),
              curve: Curves.easeOutCubic,
              transform: Matrix4.translationValues(_dragOffset, 0, 0),
              child: widget.child,
            ),
          ),
        ],
      ),
    );
  }
}

enum ConversationMenuAction { viewDetail, toggleRead, togglePin, toggleMute, setAlias, renameGroup, addToGroup, hide, delete }

/// Mục thêm của nguồn khác (vd. thao tác CHỈ nhân viên với hội thoại khách) gộp chung một menu nhấn giữ với các mục của chat nội bộ.
class ConversationMenuExtra<T> {
  const ConversationMenuExtra({required this.value, required this.icon, required this.label, this.key, this.slot});
  final T value;
  final IconData icon;

  /// Vị trí icon web gán được (`MobileIconSlots`); chưa gán thì vẽ [icon].
  final String? slot;
  final String label;
  final Key? key;
}

/// Hiển thị menu nổi kiểu Meta Messenger khi nhấn giữ một đoạn chat.
Future<ConversationMenuAction?> showMessengerConversationMenu({
  required BuildContext context,
  required String title,
  required bool isUnread,
  required bool isPinned,
  required bool isMuted,
  bool canSetAlias = false,
  bool hasAlias = false,
  bool canRenameGroup = false,
  bool canAddToGroup = false,
  String? muteNote,

  /// Có thì thêm mục đầu menu "Xem chi tiết …" (chat công việc: chi tiết công việc/dự án).
  String? detailLabel,
}) async {
  final picked = await showMessengerConversationMenuWith<Never>(
    context: context,
    title: title,
    isUnread: isUnread,
    isPinned: isPinned,
    isMuted: isMuted,
    canSetAlias: canSetAlias,
    hasAlias: hasAlias,
    canRenameGroup: canRenameGroup,
    canAddToGroup: canAddToGroup,
    muteNote: muteNote,
    detailLabel: detailLabel,
  );
  return picked?.action;
}

/// Như [showMessengerConversationMenu] (cùng mục, thứ tự, chữ) cộng nhóm mục [extras] của nguồn khác, đặt ngay dưới tên (có
/// [extrasTitle] làm tiêu đề nhóm). Trả mục đã chọn: [ConversationMenuAction] hoặc giá trị của mục thêm; null là đóng menu.
/// [subtitle] vẽ dưới tên (vd. người phụ trách khách). [canHide] / [canDelete] = false thì ẩn mục ẩn / xoá hội thoại.
Future<({ConversationMenuAction? action, T? extra})?> showMessengerConversationMenuWith<T>({
  required BuildContext context,
  required String title,
  required bool isUnread,
  required bool isPinned,
  required bool isMuted,
  bool canSetAlias = false,
  bool hasAlias = false,
  bool canRenameGroup = false,
  bool canAddToGroup = false,
  bool canHide = true,
  bool canDelete = true,
  String? muteNote,
  String? detailLabel,
  Widget? subtitle,
  List<ConversationMenuExtra<T>> extras = const [],
  String? extrasTitle,
  Key? sheetKey,
}) {
  ({ConversationMenuAction? action, T? extra}) act(ConversationMenuAction a) => (action: a, extra: null);
  return showAppModalBottomSheet<({ConversationMenuAction? action, T? extra})>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
        child: Container(
          key: sheetKey,
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.85),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(color: Colors.black.withValues(alpha: 0.12), blurRadius: 20, offset: const Offset(0, 6)),
            ],
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 14, 18, 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              title,
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: WebPalette.neutral900),
                            ),
                            if (subtitle != null) ...[const SizedBox(height: 2), subtitle],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1, color: WebPalette.neutral100),
                if (extras.isNotEmpty) ...[
                  if (extrasTitle != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 10, 18, 2),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(extrasTitle, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: WebPalette.neutral500)),
                      ),
                    ),
                  for (final e in extras)
                    _MenuActionTile(
                      key: e.key,
                      icon: e.icon,
                      slot: e.slot,
                      label: e.label,
                      onTap: () => Navigator.pop(ctx, (action: null, extra: e.value)),
                    ),
                  const Divider(height: 1, color: WebPalette.neutral100),
                ],
                if (detailLabel != null)
                  _MenuActionTile(
                    slot: MobileIconSlots.chatWorkOpenDetail,
                    icon: LucideIcons.externalLink,
                    label: detailLabel,
                    onTap: () => Navigator.pop(ctx, act(ConversationMenuAction.viewDetail)),
                  ),
                _MenuActionTile(
                  key: const Key('convMenu_toggleRead'),
                  slot: MobileIconSlots.chatConversationMarkRead,
                  icon: isUnread ? LucideIcons.messageSquareText : LucideIcons.messageSquareDot,
                  label: isUnread ? 'Đánh dấu đã đọc' : 'Đánh dấu chưa đọc',
                  onTap: () => Navigator.pop(ctx, act(ConversationMenuAction.toggleRead)),
                ),
                _MenuActionTile(
                  key: const Key('convMenu_togglePin'),
                  slot: MobileIconSlots.chatConversationPin,
                  icon: isPinned ? LucideIcons.pin : LucideIcons.pin,
                  label: isPinned ? 'Bỏ ghim' : 'Ghim hội thoại',
                  onTap: () => Navigator.pop(ctx, act(ConversationMenuAction.togglePin)),
                ),
                _MenuActionTile(
                  key: const Key('convMenu_toggleMute'),
                  slot: MobileIconSlots.chatConversationMute,
                  icon: isMuted ? LucideIcons.bellRing : LucideIcons.bellOff,
                  label: isMuted ? (muteNote == null ? 'Bật thông báo' : 'Bật thông báo ($muteNote)') : 'Tắt thông báo',
                  onTap: () => Navigator.pop(ctx, act(ConversationMenuAction.toggleMute)),
                ),
                if (canSetAlias)
                  _MenuActionTile(
                    key: const Key('convMenu_setAlias'),
                    slot: MobileIconSlots.chatConversationAlias,
                    icon: LucideIcons.idCard,
                    label: hasAlias ? 'Đổi / xoá tên gợi nhớ' : 'Đặt tên gợi nhớ',
                    onTap: () => Navigator.pop(ctx, act(ConversationMenuAction.setAlias)),
                  ),
                if (canRenameGroup)
                  _MenuActionTile(
                    key: const Key('convMenu_renameGroup'),
                    slot: MobileIconSlots.chatGroupRename,
                    icon: LucideIcons.pencilLine,
                    label: 'Đổi tên nhóm',
                    onTap: () => Navigator.pop(ctx, act(ConversationMenuAction.renameGroup)),
                  ),
                if (canAddToGroup)
                  _MenuActionTile(
                    key: const Key('convMenu_addToGroup'),
                    slot: MobileIconSlots.chatConversationAddToGroup,
                    icon: LucideIcons.userPlus,
                    label: 'Thêm vào nhóm',
                    onTap: () => Navigator.pop(ctx, act(ConversationMenuAction.addToGroup)),
                  ),
                if (canHide)
                  _MenuActionTile(
                    key: const Key('convMenu_hide'),
                    slot: MobileIconSlots.chatConversationHide,
                    icon: LucideIcons.eyeOff,
                    label: 'Ẩn hội thoại',
                    onTap: () => Navigator.pop(ctx, act(ConversationMenuAction.hide)),
                  ),
                if (canDelete) ...[
                  const Divider(height: 1, color: WebPalette.neutral100),
                  _MenuActionTile(
                    key: const Key('convMenu_delete'),
                    slot: MobileIconSlots.chatConversationDelete,
                    icon: LucideIcons.trash2,
                    label: 'Xóa hội thoại phía mình',
                    color: WebPalette.danger400Xef4444,
                    onTap: () => Navigator.pop(ctx, act(ConversationMenuAction.delete)),
                  ),
                ],
                const SizedBox(height: 6),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

/// Lựa chọn thời hạn tắt thông báo, khớp web `MUTE_CHOICES`.
enum ChatMuteChoice { hour1, hours4, tomorrow, forever }

/// Thời điểm hết tắt thông báo (ISO, UTC) của một lựa chọn; `null` là vô thời hạn (web `muteUntil`).
String? chatMuteUntil(ChatMuteChoice choice, {DateTime? now}) {
  final at = now ?? DateTime.now();
  switch (choice) {
    case ChatMuteChoice.forever:
      return null;
    case ChatMuteChoice.hour1:
      return at.add(const Duration(hours: 1)).toUtc().toIso8601String();
    case ChatMuteChoice.hours4:
      return at.add(const Duration(hours: 4)).toUtc().toIso8601String();
    case ChatMuteChoice.tomorrow:
      return DateTime(at.year, at.month, at.day + 1, 8).toUtc().toIso8601String();
  }
}

/// Chú thích hạn tắt thông báo: "đến 14:30", "đến 03/12 08:00" (khác ngày) hoặc "vô thời hạn" (web `muteNote`).
String chatMuteNote(String? mutedUntil, {DateTime? now}) {
  final until = (mutedUntil ?? '').isEmpty ? null : DateTime.tryParse(mutedUntil!)?.toLocal();
  if (until == null) return 'vô thời hạn';
  final at = now ?? DateTime.now();
  String two(int v) => v.toString().padLeft(2, '0');
  final clock = '${two(until.hour)}:${two(until.minute)}';
  final sameDay = until.year == at.year && until.month == at.month && until.day == at.day;
  return sameDay ? 'đến $clock' : 'đến ${two(until.day)}/${two(until.month)} $clock';
}

/// Chọn thời hạn tắt thông báo (1 giờ, 4 giờ, đến 8:00 sáng mai, đến khi mở lại) — khớp web.
Future<({bool selected, String? mutedUntil})> showMuteDurationSheet(BuildContext context) async {
  final choice = await showAppModalBottomSheet<ChatMuteChoice>(
    context: context,
    backgroundColor: Colors.transparent,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
        child: Container(
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(18, 14, 18, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Tắt thông báo trong bao lâu?',
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: WebPalette.neutral900),
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1, color: WebPalette.neutral100),
              _MenuActionTile(
                slot: MobileIconSlots.chatConversationMute1h,
                icon: LucideIcons.clock,
                label: 'Trong 1 giờ',
                onTap: () => Navigator.pop(ctx, ChatMuteChoice.hour1),
              ),
              _MenuActionTile(
                slot: MobileIconSlots.chatConversationMute4h,
                icon: LucideIcons.clock,
                label: 'Trong 4 giờ',
                onTap: () => Navigator.pop(ctx, ChatMuteChoice.hours4),
              ),
              _MenuActionTile(
                slot: MobileIconSlots.chatConversationMuteUntilMorning,
                icon: LucideIcons.calendarCheck,
                label: 'Cho đến 8:00 sáng mai',
                onTap: () => Navigator.pop(ctx, ChatMuteChoice.tomorrow),
              ),
              _MenuActionTile(
                slot: MobileIconSlots.chatConversationMuteForever,
                icon: LucideIcons.bellOff,
                label: 'Cho đến khi mở lại',
                onTap: () => Navigator.pop(ctx, ChatMuteChoice.forever),
              ),
              const SizedBox(height: 6),
            ],
          ),
        ),
      ),
    ),
  );
  if (choice == null) return (selected: false, mutedUntil: null);
  return (selected: true, mutedUntil: chatMuteUntil(choice));
}

/// Hộp thoại đổi tên nhóm (mọi thành viên đều thấy tên mới); trả tên mới hoặc null nếu huỷ.
Future<String?> showChatGroupRenameDialog(BuildContext context, {required String currentTitle}) {
  return showDialog<String>(
    context: context,
    builder: (_) => _ChatGroupRenameDialog(currentTitle: currentTitle),
  );
}

class _ChatGroupRenameDialog extends StatefulWidget {
  final String currentTitle;
  const _ChatGroupRenameDialog({required this.currentTitle});

  @override
  State<_ChatGroupRenameDialog> createState() => _ChatGroupRenameDialogState();
}

class _ChatGroupRenameDialogState extends State<_ChatGroupRenameDialog> {
  late final TextEditingController _ctrl = TextEditingController(text: widget.currentTitle);

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Đổi tên nhóm', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Mọi thành viên trong nhóm đều thấy tên mới.',
            style: TextStyle(fontSize: 12.5, color: WebPalette.neutral500),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _ctrl,
            autofocus: true,
            maxLength: 120,
            textInputAction: TextInputAction.done,
            onSubmitted: (v) => Navigator.pop(context, v.trim()),
            decoration: InputDecoration(
              labelText: 'Tên nhóm',
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
              isDense: true,
            ),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Hủy')),
        ElevatedButton(
          onPressed: () => Navigator.pop(context, _ctrl.text.trim()),
          child: const Text('Lưu'),
        ),
      ],
    );
  }
}

/// Hộp thoại đặt/xoá tên gợi nhớ cho một người (chỉ người đặt thấy, tối đa 60 ký tự).
Future<({bool saved, String? alias})> showChatAliasDialog(
  BuildContext context, {
  required String personName,
  String? currentAlias,
}) async {
  final res = await showDialog<({bool saved, String? alias})>(
    context: context,
    builder: (_) => _ChatAliasDialog(personName: personName, currentAlias: currentAlias),
  );
  return res ?? (saved: false, alias: null);
}

class _ChatAliasDialog extends StatefulWidget {
  final String personName;
  final String? currentAlias;

  const _ChatAliasDialog({required this.personName, this.currentAlias});

  @override
  State<_ChatAliasDialog> createState() => _ChatAliasDialogState();
}

class _ChatAliasDialogState extends State<_ChatAliasDialog> {
  late final TextEditingController _ctrl = TextEditingController(text: widget.currentAlias ?? '');

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Tên gợi nhớ', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Chỉ riêng bạn thấy tên gợi nhớ này cho ${widget.personName}. Để trống để xoá tên gợi nhớ.',
            style: const TextStyle(fontSize: 12.5, color: WebPalette.neutral600),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _ctrl,
            autofocus: true,
            maxLength: 60,
            decoration: const InputDecoration(
              labelText: 'Tên gợi nhớ',
              hintText: 'Ví dụ: Anh Minh (Kỹ thuật)',
              border: OutlineInputBorder(),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Huỷ')),
        FilledButton(
          onPressed: () {
            final v = _ctrl.text.trim();
            Navigator.pop(context, (saved: true, alias: v.isEmpty ? null : v));
          },
          child: const Text('Lưu'),
        ),
      ],
    );
  }
}

class _MenuActionTile extends StatelessWidget {
  final IconData icon;
  final String? slot;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _MenuActionTile({
    super.key,
    required this.icon,
    required this.label,
    this.color = WebPalette.neutral900,
    required this.onTap,
    this.slot,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        child: Row(
          children: [
            BrandSlotIcon.lucide(slot, icon, size: 21, color: color),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                label,
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: color),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
