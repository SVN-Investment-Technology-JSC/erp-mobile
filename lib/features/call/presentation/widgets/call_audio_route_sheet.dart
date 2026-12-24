import '../../../../core/i18n/app_i18n.dart';
import 'package:flutter/material.dart';
import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';

import '../../domain/call_audio_logic.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

/// Biểu tượng của một đường âm thanh (dùng cho nút Loa và menu).
IconData callAudioRouteIcon(CallAudioRoute route) => switch (route) {
  CallAudioRoute.speaker => LucideIcons.volume2,
  CallAudioRoute.earpiece => LucideIcons.phoneCall,
  CallAudioRoute.wiredHeadset => LucideIcons.headphones,
  CallAudioRoute.bluetooth => LucideIcons.bluetooth,
  CallAudioRoute.off => LucideIcons.volumeX,
};

/// Vị trí icon (MobileIconSlots) của từng đường âm thanh trong menu Loa.
String callAudioRouteSlot(CallAudioRoute route) => switch (route) {
  CallAudioRoute.speaker => MobileIconSlots.callAudioSpeaker,
  CallAudioRoute.earpiece => MobileIconSlots.callAudioEarpiece,
  CallAudioRoute.wiredHeadset => MobileIconSlots.callAudioWired,
  CallAudioRoute.bluetooth => MobileIconSlots.callAudioBluetooth,
  CallAudioRoute.off => MobileIconSlots.callAudioOff,
};

String _hintKey(CallAudioRoute route) => switch (route) {
  CallAudioRoute.earpiece => 'call.audio.hint.earpiece',
  CallAudioRoute.speaker => 'call.audio.hint.speaker',
  CallAudioRoute.wiredHeadset => 'call.audio.hint.wired',
  CallAudioRoute.bluetooth => 'call.audio.hint.bluetooth',
  CallAudioRoute.off => 'call.audio.hint.off',
};

/// Chạm vào nút Loa mở NGAY menu này: Loa trong, Loa ngoài, (tai nghe có dây / Bluetooth nếu đang cắm), Tắt loa.
/// Mục đang dùng có dấu tích. Chọn xong đóng menu và gọi [onSelect].
Future<void> showCallAudioRouteSheet(
  BuildContext context, {
  required CallHeadsetKind headset,
  required CallAudioRoute current,
  required ValueChanged<CallAudioRoute> onSelect,
}) {
  return showAppModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) => CallAudioRouteSheet(
      options: callAudioOptions(headset: headset),
      current: current,
      onSelect: (route) {
        Navigator.of(ctx).pop();
        onSelect(route);
      },
    ),
  );
}

class CallAudioRouteSheet extends StatelessWidget {
  const CallAudioRouteSheet({
    super.key,
    required this.options,
    required this.current,
    required this.onSelect,
  });

  final List<CallAudioRoute> options;
  final CallAudioRoute current;
  final ValueChanged<CallAudioRoute> onSelect;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
              child: Text(
                'call.audio.title'.tr(),
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            for (final route in options)
              ListTile(
                key: ValueKey('call-audio-${route.name}'),
                leading: BrandSlotIcon.lucide(
                  callAudioRouteSlot(route),
                  callAudioRouteIcon(route),
                  color: route == current ? WebPalette.info500 : null,
                ),
                title: Text(
                  callAudioRouteLabelKey(route).tr(),
                  style: TextStyle(
                    fontWeight: route == current
                        ? FontWeight.w700
                        : FontWeight.w500,
                  ),
                ),
                subtitle: Text(
                  _hintKey(route).tr(),
                  style: const TextStyle(fontSize: 12),
                ),
                trailing: route == current
                    ? const Icon(LucideIcons.check, color: WebPalette.info500)
                    : null,
                selected: route == current,
                onTap: () => onSelect(route),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}
