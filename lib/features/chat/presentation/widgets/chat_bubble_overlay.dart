import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../call/domain/call_controller.dart';
import '../../../call/presentation/call_service.dart';
import '../providers/chat_provider.dart';
import '../screens/communication_hub_screen.dart';
import 'chat_bubble_logic.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';
import '../../../connect/presentation/chat_list/connect_chat_list.dart';

/// Bong bóng chat nổi toàn cục: hiện trên mọi màn hình sau khi đăng nhập, kéo thả tự do, hít vào mép, nhớ vị trí.
/// Đặt trong `MaterialApp.builder` (nằm ngoài Navigator nên mở màn hình bằng [navigatorKey]).
class ChatBubbleOverlay extends StatefulWidget {
  const ChatBubbleOverlay({super.key, required this.navigatorKey, required this.child});

  final GlobalKey<NavigatorState> navigatorKey;
  final Widget child;

  static const String prefsSideKey = 'chat_bubble_on_right';
  static const String prefsYKey = 'chat_bubble_y_ratio';

  @override
  State<ChatBubbleOverlay> createState() => _ChatBubbleOverlayState();
}

class _ChatBubbleOverlayState extends State<ChatBubbleOverlay> {
  ChatBubblePlacement _placement = ChatBubblePlacement.initial;
  Offset? _drag; // toạ độ đang kéo; null khi không kéo
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    unawaited(_restore());
  }

  Future<void> _restore() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final right = prefs.getBool(ChatBubbleOverlay.prefsSideKey);
      final y = prefs.getDouble(ChatBubbleOverlay.prefsYKey);
      if (!mounted) return;
      setState(() {
        _placement = ChatBubblePlacement(
          onRight: right ?? ChatBubblePlacement.initial.onRight,
          yRatio: (y ?? ChatBubblePlacement.initial.yRatio).clamp(0.0, 1.0),
        );
        _loaded = true;
      });
    } catch (_) {
      if (mounted) setState(() => _loaded = true);
    }
  }

  Future<void> _persist(ChatBubblePlacement p) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(ChatBubbleOverlay.prefsSideKey, p.onRight);
      await prefs.setDouble(ChatBubbleOverlay.prefsYKey, p.yRatio);
    } catch (_) {}
  }

  void _open() {
    widget.navigatorKey.currentState?.push(
      MaterialPageRoute<void>(builder: (_) => const CommunicationHubScreen(initialIndex: 0)),
    );
  }

  bool _inFullScreenCall(CallController? c, bool minimized) {
    if (c == null || minimized) return false;
    return c.incoming != null || c.phase != CallPhase.idle && c.phase != CallPhase.ended;
  }

  @override
  Widget build(BuildContext context) {
    final loggedIn = context.select<AuthProvider, bool>((a) => a.isLoggedIn);
    final mq = MediaQuery.of(context);
    final keyboardOpen = mq.viewInsets.bottom > 0;

    return Stack(
      children: [
        widget.child,
        if (loggedIn && _loaded && !keyboardOpen)
          ValueListenableBuilder<int>(
            valueListenable: ChatBubbleVisibility.chatScreens,
            builder: (context, chatScreens, _) {
              if (chatScreens > 0) return const SizedBox.shrink();
              return ValueListenableBuilder<CallController?>(
                valueListenable: CallService.instance.controller,
                builder: (context, controller, _) {
                  final listenable = controller == null
                      ? CallService.instance.minimized
                      : Listenable.merge([controller, CallService.instance.minimized]);
                  return ListenableBuilder(
                    listenable: listenable,
                    builder: (context, _) {
                      if (_inFullScreenCall(controller, CallService.instance.minimized.value)) {
                        return const SizedBox.shrink();
                      }
                      return _buildBubble(mq);
                    },
                  );
                },
              );
            },
          ),
      ],
    );
  }

  Widget _buildBubble(MediaQueryData mq) {
    final bounds = chatBubbleBounds(mq.size, mq.padding);
    final target = chatBubbleOffsetFor(_placement, bounds);
    final pos = _drag != null ? clampChatBubbleOffset(_drag!, bounds) : target;
    final dragging = _drag != null;

    return AnimatedPositioned(
      duration: dragging ? Duration.zero : const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      left: pos.dx,
      top: pos.dy,
      width: kChatBubbleSize,
      height: kChatBubbleSize,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _open,
        onPanStart: (_) => setState(() => _drag = target),
        onPanUpdate: (d) => setState(() => _drag = clampChatBubbleOffset((_drag ?? target) + d.delta, bounds)),
        onPanEnd: (_) => _finishDrag(bounds),
        onPanCancel: () => _finishDrag(bounds),
        child: Consumer<ChatProvider>(
          // Gồm cả tin chưa đọc của khách (Connect) hiện trong danh sách chat, như huy hiệu tab Nội bộ.
          builder: (context, chat, _) => ValueListenableBuilder<int>(
            valueListenable: ConnectChatListController.unread,
            builder: (_, customers, _) => ChatBubbleView(unread: chat.unreadTotal + customers, scaled: dragging),
          ),
        ),
      ),
    );
  }

  void _finishDrag(Rect bounds) {
    final d = _drag;
    if (d == null) return;
    final next = chatBubbleSnap(d, bounds);
    setState(() {
      _placement = next;
      _drag = null;
    });
    unawaited(_persist(next));
  }
}

/// Giao diện bong bóng: nền vàng, icon chat, huy hiệu đỏ số chưa đọc (99+).
class ChatBubbleView extends StatelessWidget {
  const ChatBubbleView({super.key, required this.unread, this.scaled = false});

  final int unread;
  final bool scaled;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: unread > 0 ? 'Tin nhắn, $unread chưa đọc' : 'Tin nhắn',
      child: AnimatedScale(
        scale: scaled ? 1.08 : 1,
        duration: const Duration(milliseconds: 120),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              key: const ValueKey('chat-bubble-body'),
              width: kChatBubbleSize,
              height: kChatBubbleSize,
              decoration: BoxDecoration(
                color: WebPalette.primary500Xfbbf24,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(color: Colors.black.withValues(alpha: 0.25), blurRadius: 10, offset: const Offset(0, 4)),
                ],
              ),
              child: BrandSlotIcon.lucide(MobileIconSlots.moduleChat, LucideIcons.messageCircle, size: 26, color: WebPalette.neutral800),
            ),
            if (unread > 0)
              Positioned(
                top: -2,
                right: -2,
                child: Container(
                  key: const ValueKey('chat-bubble-badge'),
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: WebPalette.danger500,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.white, width: 2),
                  ),
                  constraints: const BoxConstraints(minWidth: 20, minHeight: 20),
                  child: Text(
                    unread > 99 ? '99+' : '$unread',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10.5,
                      fontWeight: FontWeight.bold,
                      decoration: TextDecoration.none,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
