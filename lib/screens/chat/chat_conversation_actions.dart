import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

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
                    color: const Color(0xFFEF4444),
                    borderRadius: BorderRadius.circular(14),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: widget.onDeleteTap,
                      child: const Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.delete_outline_rounded, color: Colors.white, size: 22),
                          SizedBox(height: 2),
                          Text(
                            'Xóa',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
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

enum ConversationMenuAction {
  toggleRead,
  togglePin,
  toggleMute,
  delete,
}

/// Hiển thị menu nổi kiểu Meta Messenger khi nhấn giữ một đoạn chat.
Future<ConversationMenuAction?> showMessengerConversationMenu({
  required BuildContext context,
  required String title,
  required bool isUnread,
  required bool isPinned,
  required bool isMuted,
}) {
  return showModalBottomSheet<ConversationMenuAction>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.12),
                blurRadius: 20,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF0F172A),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1, color: Color(0xFFF1F5F9)),
              _MenuActionTile(
                icon: isUnread
                    ? Icons.mark_chat_read_outlined
                    : Icons.mark_chat_unread_outlined,
                label: isUnread ? 'Đánh dấu đã đọc' : 'Đánh dấu chưa đọc',
                onTap: () => Navigator.pop(ctx, ConversationMenuAction.toggleRead),
              ),
              _MenuActionTile(
                icon: isPinned ? Icons.push_pin_rounded : Icons.push_pin_outlined,
                label: isPinned ? 'Bỏ ghim' : 'Ghim',
                onTap: () => Navigator.pop(ctx, ConversationMenuAction.togglePin),
              ),
              _MenuActionTile(
                icon: isMuted
                    ? Icons.notifications_active_outlined
                    : Icons.notifications_off_outlined,
                label: isMuted ? 'Bật thông báo' : 'Tắt thông báo',
                onTap: () => Navigator.pop(ctx, ConversationMenuAction.toggleMute),
              ),
              const Divider(height: 1, color: Color(0xFFF1F5F9)),
              _MenuActionTile(
                icon: Icons.delete_outline_rounded,
                label: 'Xóa',
                color: const Color(0xFFEF4444),
                onTap: () => Navigator.pop(ctx, ConversationMenuAction.delete),
              ),
              const SizedBox(height: 6),
            ],
          ),
        ),
      ),
    ),
  );
}

class _MenuActionTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _MenuActionTile({
    required this.icon,
    required this.label,
    this.color = const Color(0xFF0F172A),
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        child: Row(
          children: [
            Icon(icon, size: 21, color: color),
            const SizedBox(width: 14),
            Text(
              label,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w500,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
