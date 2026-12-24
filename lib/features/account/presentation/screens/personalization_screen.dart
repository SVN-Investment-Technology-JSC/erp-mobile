import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../../../core/theme/personalization.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

/// Cá nhân hoá: mỗi người tự chọn cỡ chữ và font chữ. Đổi là áp dụng ngay toàn app; lưu trên thiết bị theo tài khoản.
class PersonalizationScreen extends StatelessWidget {
  const PersonalizationScreen({super.key});

  static const _ink = WebPalette.neutral900;
  static const _muted = WebPalette.neutral500;
  static const _line = WebPalette.neutral200;
  static const _blue = WebPalette.info500;

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<PersonalizationController>();
    final s = controller.settings;

    return Scaffold(
      backgroundColor: WebPalette.neutral50,
      appBar: AppBar(
        title: Text('personal.title'.tr(), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: _ink)),
        backgroundColor: Colors.white,
        elevation: 0,
        centerTitle: false,
        actions: [
          Tooltip(
            message: 'personal.help'.tr(),
            triggerMode: TooltipTriggerMode.tap,
            showDuration: const Duration(seconds: 4),
            child: const Padding(
              padding: EdgeInsets.all(12),
              child: Icon(LucideIcons.circleHelp, size: 22, color: _muted),
            ),
          ),
          const SizedBox(width: 4),
        ],
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: _line),
        ),
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              children: [
                _Card(
                  title: 'personal.preview'.tr(),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'personal.preview_title'.tr(),
                        key: const Key('personal.preview.title'),
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: _ink),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'personal.preview_body'.tr(),
                        key: const Key('personal.preview.body'),
                        style: const TextStyle(fontSize: 14, height: 1.4, color: WebPalette.neutral700),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                _Card(
                  title: 'personal.size'.tr(),
                  trailing: Text(
                    TextSizeLevel.labelKeys[s.sizeLevel].tr(),
                    key: const Key('personal.size.current'),
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: _blue),
                  ),
                  child: Row(
                    children: [
                      const Text('A', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: _muted)),
                      Expanded(
                        child: Slider(
                          key: const Key('personal.size.slider'),
                          value: s.sizeLevel.toDouble(),
                          min: 0,
                          max: (TextSizeLevel.factors.length - 1).toDouble(),
                          divisions: TextSizeLevel.factors.length - 1,
                          onChanged: (v) => controller.setSizeLevel(v.round()),
                        ),
                      ),
                      const Text('A', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600, color: _muted)),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                _Card(
                  title: 'personal.font'.tr(),
                  child: Column(
                    children: [
                      for (final f in AppFont.values)
                        _FontRow(
                          font: f,
                          selected: f == s.font,
                          onTap: () => controller.setFont(f),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  key: const Key('personal.reset'),
                  onPressed: s.isDefault ? null : controller.reset,
                  icon: BrandSlotIcon.lucide(MobileIconSlots.personalReset, LucideIcons.rotateCcw, size: 20),
                  label: Text('personal.reset'.tr()),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                    foregroundColor: _ink,
                    side: const BorderSide(color: _line),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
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

class _Card extends StatelessWidget {
  const _Card({required this.title, required this.child, this.trailing});

  final String title;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: PersonalizationScreen._line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(title,
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 0.4, color: PersonalizationScreen._muted)),
              ),
              ?trailing,
            ],
          ),
          const SizedBox(height: 8),
          child,
        ],
      ),
    );
  }
}

class _FontRow extends StatelessWidget {
  const _FontRow({required this.font, required this.selected, required this.onTap});

  final AppFont font;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      key: Key('personal.font.${font.id}'),
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 12),
        child: Row(
          children: [
            Text('Aa',
                style: TextStyle(fontFamily: font.family, fontSize: 20, fontWeight: FontWeight.w600, color: PersonalizationScreen._blue)),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                font.labelKey.tr(),
                style: TextStyle(
                  fontFamily: font.family,
                  fontSize: 15,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: PersonalizationScreen._ink,
                ),
              ),
            ),
            Icon(
              selected ? LucideIcons.circleDot : LucideIcons.circle,
              size: 22,
              color: selected ? PersonalizationScreen._blue : WebPalette.neutral300,
            ),
          ],
        ),
      ),
    );
  }
}
