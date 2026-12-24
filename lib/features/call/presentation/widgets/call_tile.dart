import 'package:flutter/material.dart';
import 'package:livekit_client/livekit_client.dart';

import '../../../../shared/widgets/user_avatar.dart';
import '../../domain/call_room.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

/// Ô của một người trong cuộc gọi: hình camera / màn hình chia sẻ, hoặc ảnh đại diện; viền xanh khi đang nói; biểu tượng mic tắt.
class CallTile extends StatelessWidget {
  const CallTile({
    super.key,
    required this.participant,
    required this.name,
    this.preferScreen = true,
    this.pinned = false,
    this.compact = false,
    this.mirrorLocal = true,
    this.onTap,
    this.onLongPress,
  });

  final CallParticipantView participant;
  final String name;
  final bool preferScreen;
  final bool pinned;
  final bool compact;

  /// Soi gương hình của chính mình: chỉ đúng với camera TRƯỚC (như soi gương); camera SAU phải hiện đúng hướng nhìn thực tế, không lật.
  final bool mirrorLocal;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final screen = participant.screenTrack;
    final camera = participant.cameraTrack;
    final track = preferScreen && screen is VideoTrack ? screen : (camera is VideoTrack ? camera : null);
    final isScreen = track != null && identical(track, screen);
    final label = participant.isLocal ? '$name (Bạn)' : name;
    return Semantics(
      label: '$label${participant.micOn ? '' : ', đã tắt micro'}${pinned ? ', đang ghim' : ''}',
      child: GestureDetector(
        onTap: onTap,
        onLongPress: onLongPress,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          decoration: BoxDecoration(
            color: WebPalette.neutral800,
            borderRadius: BorderRadius.circular(compact ? 10 : 14),
            border: Border.all(
              color: participant.speaking ? WebPalette.success400X22c55e : Colors.transparent,
              width: 2.5,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (track != null)
                VideoTrackRenderer(
                  track,
                  fit: isScreen ? VideoViewFit.contain : VideoViewFit.cover,
                  mirrorMode: participant.isLocal && !isScreen && mirrorLocal ? VideoViewMirrorMode.mirror : VideoViewMirrorMode.off,
                )
              else
                Center(
                  child: LayoutBuilder(
                    builder: (context, box) {
                      final size = (box.biggest.shortestSide * 0.42).clamp(28.0, 96.0);
                      return UserAvatar(userId: participant.identity, name: name, size: size);
                    },
                  ),
                ),
              Positioned(
                left: 6,
                bottom: 6,
                right: 6,
                child: Row(
                  children: [
                    Flexible(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                        decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(8)),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (!participant.micOn) ...[
                              BrandSlotIcon.lucide(MobileIconSlots.callPeopleMicStatus, LucideIcons.micOff, size: 13, color: WebPalette.danger200Xfca5a5),
                              const SizedBox(width: 3),
                            ],
                            if (pinned) ...[
                              BrandSlotIcon.lucide(MobileIconSlots.callPeoplePin, LucideIcons.pin, size: 12, color: Colors.white),
                              const SizedBox(width: 3),
                            ],
                            if (isScreen) ...[
                              BrandSlotIcon.lucide(MobileIconSlots.callPeopleScreenShare, LucideIcons.screenShare, size: 12, color: Colors.white),
                              const SizedBox(width: 3),
                            ],
                            Flexible(
                              child: Text(
                                label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(color: Colors.white, fontSize: compact ? 10.5 : 12, fontWeight: FontWeight.w600),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
