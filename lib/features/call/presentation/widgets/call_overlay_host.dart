import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../../../shared/widgets/user_avatar.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../chat/presentation/providers/chat_provider.dart';
import '../../domain/call_controller.dart';
import '../../domain/call_models.dart';
import '../../domain/call_room.dart';
import '../call_service.dart';
import 'call_record_button.dart';

/// Lớp nổi của cuộc gọi, bọc quanh toàn bộ app (`MaterialApp.builder`): hộp **cuộc gọi đến** (Nhận / Từ chối / Xem trước
/// rồi nhận) và **thanh nổi** khi cuộc gọi đang thu nhỏ. Cũng gắn [CallService] với phiên đăng nhập hiện tại.
class CallOverlayHost extends StatefulWidget {
  const CallOverlayHost({super.key, required this.navigatorKey, required this.child});

  final GlobalKey<NavigatorState> navigatorKey;
  final Widget child;

  @override
  State<CallOverlayHost> createState() => _CallOverlayHostState();
}

class _CallOverlayHostState extends State<CallOverlayHost> {
  String? _attachedKey;

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final key = '${auth.isLoggedIn}|${auth.userId}|${auth.tenantId ?? auth.tenantSlug ?? ''}';
    if (key != _attachedKey) {
      _attachedKey = key;
      final chat = context.read<ChatProvider>();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        CallService.instance.attach(
          loggedIn: auth.isLoggedIn,
          userId: auth.userId,
          tenant: auth.tenantId ?? auth.tenantSlug,
          navigatorKey: widget.navigatorKey,
          chat: chat,
        );
      });
    }
    return Stack(
      children: [
        widget.child,
        ValueListenableBuilder<CallController?>(
          valueListenable: CallService.instance.controller,
          builder: (context, controller, _) {
            if (controller == null) return const SizedBox.shrink();
            return ListenableBuilder(
              listenable: Listenable.merge([controller, CallService.instance.minimized]),
              builder: (context, _) {
                final incoming = controller.incoming;
                final showBar = CallService.instance.minimized.value &&
                    (controller.phase == CallPhase.inCall || controller.phase == CallPhase.joining);
                return Stack(
                  children: [
                    if (showBar) _MinimizedCallBar(controller: controller),
                    if (incoming != null) Positioned.fill(child: _IncomingCallCard(controller: controller, incoming: incoming)),
                  ],
                );
              },
            );
          },
        ),
      ],
    );
  }
}

class _IncomingCallCard extends StatelessWidget {
  const _IncomingCallCard({required this.controller, required this.incoming});

  final CallController controller;
  final CallIncomingView incoming;

  @override
  Widget build(BuildContext context) {
    final call = incoming.call;
    final caller = controller.nameOf(call.initiatorId);
    final video = call.media == CallMedia.video;
    final others = call.participants.where((p) => p.userId.toLowerCase() != controller.me.toLowerCase()).length;
    final subtitle = call.isMeeting
        ? 'meeting.invite.subtitle'.tr(args: {'title': call.meetingTitle ?? ''})
        : (video ? 'Cuộc gọi video đến' : 'Cuộc gọi thoại đến');
    return Material(
      color: Colors.black.withValues(alpha: 0.55),
      child: SafeArea(
        child: Center(
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 20),
            padding: const EdgeInsets.fromLTRB(20, 28, 20, 20),
            constraints: const BoxConstraints(maxWidth: 420),
            decoration: BoxDecoration(
              color: const Color(0xFF0F172A),
              borderRadius: BorderRadius.circular(24),
              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.35), blurRadius: 30)],
            ),
            child: Semantics(
              label: call.isMeeting ? '$caller mời bạn vào cuộc họp. $subtitle' : '$caller đang gọi. $subtitle',
              liveRegion: true,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _PulsingAvatar(userId: call.initiatorId, name: caller),
                  const SizedBox(height: 16),
                  Text(
                    caller,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    !call.isMeeting && others > 1 ? '$subtitle · nhóm $others người' : subtitle,
                    style: const TextStyle(color: Color(0xFFCBD5E1), fontSize: 14),
                  ),
                  const SizedBox(height: 26),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      _RoundAction(
                        icon: Icons.call_end_rounded,
                        label: 'Từ chối',
                        color: const Color(0xFFEF4444),
                        onTap: () => unawaited(controller.decline()),
                      ),
                      _RoundAction(
                        icon: video ? Icons.videocam_rounded : Icons.call_rounded,
                        label: 'Nhận',
                        color: const Color(0xFF10B981),
                        onTap: () => unawaited(controller.beginAccept()),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  TextButton.icon(
                    onPressed: () => unawaited(controller.beginAccept(withPreview: true)),
                    icon: const Icon(Icons.tune_rounded, size: 18, color: Color(0xFF93C5FD)),
                    label: const Text(
                      'Xem trước micro/camera rồi nhận',
                      style: TextStyle(color: Color(0xFF93C5FD), fontWeight: FontWeight.w600),
                    ),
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

class _PulsingAvatar extends StatefulWidget {
  const _PulsingAvatar({required this.userId, required this.name});

  final String userId;
  final String name;

  @override
  State<_PulsingAvatar> createState() => _PulsingAvatarState();
}

class _PulsingAvatarState extends State<_PulsingAvatar> with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))
    ..repeat();

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 120,
      height: 120,
      child: AnimatedBuilder(
        animation: _pulse,
        builder: (context, child) {
          final t = _pulse.value;
          return Stack(
            alignment: Alignment.center,
            children: [
              Container(
                width: 84 + 36 * t,
                height: 84 + 36 * t,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFF10B981).withValues(alpha: 0.35 * (1 - t)),
                ),
              ),
              child!,
            ],
          );
        },
        child: UserAvatar(userId: widget.userId, name: widget.name, size: 84),
      ),
    );
  }
}

class _RoundAction extends StatelessWidget {
  const _RoundAction({required this.icon, required this.label, required this.color, required this.onTap});

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Material(
            color: color,
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onTap,
              child: SizedBox(width: 64, height: 64, child: Icon(icon, color: Colors.white, size: 30)),
            ),
          ),
          const SizedBox(height: 8),
          ExcludeSemantics(
            child: Text(label, style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }
}

/// Thanh nổi khi cuộc gọi đang thu nhỏ: tên, đồng hồ, tắt/bật mic, quay lại, rời.
class _MinimizedCallBar extends StatefulWidget {
  const _MinimizedCallBar({required this.controller});

  final CallController controller;

  @override
  State<_MinimizedCallBar> createState() => _MinimizedCallBarState();
}

class _MinimizedCallBarState extends State<_MinimizedCallBar> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final answered = c.call?.answeredAt != null ? DateTime.tryParse(c.call!.answeredAt!) : null;
    final status = c.phase == CallPhase.joining
        ? 'Đang kết nối...'
        : c.connection == CallConnection.reconnecting
            ? 'Đang nối lại...'
            : answered != null
                ? formatCallDuration(DateTime.now().difference(answered))
                : 'Đang gọi...';
    final media = MediaQuery.of(context);
    return Positioned(
      left: 12,
      right: 12,
      bottom: media.padding.bottom + media.viewInsets.bottom + 76,
      child: Material(
        color: const Color(0xFF065F46),
        elevation: 8,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: CallService.instance.openCallScreen,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
            child: Row(
              children: [
                const Icon(Icons.call_rounded, color: Colors.white, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        CallService.instance.titleFor(c),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 14),
                      ),
                      Text('$status · chạm để quay lại cuộc gọi',
                          maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Color(0xFFD1FAE5), fontSize: 12)),
                    ],
                  ),
                ),
                const CallRecordingBadge(),
                Semantics(
                  button: true,
                  label: c.micOn ? 'Tắt micro' : 'Bật micro',
                  child: IconButton(
                    onPressed: c.phase == CallPhase.inCall ? () => unawaited(c.toggleMic()) : null,
                    icon: Icon(c.micOn ? Icons.mic_rounded : Icons.mic_off_rounded, color: Colors.white),
                  ),
                ),
                Semantics(
                  button: true,
                  label: 'Rời cuộc gọi',
                  child: IconButton(
                    style: IconButton.styleFrom(backgroundColor: const Color(0xFFEF4444)),
                    onPressed: () => unawaited(c.hangup()),
                    icon: const Icon(Icons.call_end_rounded, color: Colors.white),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
