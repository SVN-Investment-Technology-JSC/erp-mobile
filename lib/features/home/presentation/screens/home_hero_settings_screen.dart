import 'package:flutter/material.dart';
import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';
import '../../../../core/i18n/app_i18n.dart';
import '../../data/models/home_hero_settings.dart';
import '../../data/services/home_hero_service.dart';
import '../providers/home_hero_controller.dart';
import '../widgets/home_hero_decoration.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

const _swatches = <String>[
  '#ffffff', '#e6eef8', '#0f172a', '#18181b', '#072144', '#0a5a96', '#0b2a55', '#052e16',
  '#166534', '#4c1d95', '#9a3412', '#4a0d1c', '#9f1239', '#334155', '#eef4fb', '#8be1ff',
  '#bbf7d0', '#fde68a', '#fcd34d', '#fecdd3', '#1d4ed8', '#f97316',
];

/// Cài đặt giao diện khối chào Trang chủ: cùng tuỳ chọn và cùng API với web (lưu theo người dùng).
class HomeHeroSettingsScreen extends StatefulWidget {
  const HomeHeroSettingsScreen({super.key});

  @override
  State<HomeHeroSettingsScreen> createState() => _HomeHeroSettingsScreenState();
}

class _HomeHeroSettingsScreenState extends State<HomeHeroSettingsScreen> {
  final _controller = HomeHeroController.instance;
  late HomeHeroSettings _saved;
  late HomeHeroSettings _draft;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _saved = _controller.prefs.effective;
    _draft = _saved;
    _controller.load().then((_) {
      if (!mounted) return;
      // Chỉ nạp lại khi người dùng chưa đổi gì.
      if (_draft == _saved) setState(() => _saved = _draft = _controller.prefs.effective);
    });
  }

  bool get _dirty => _draft != _saved;
  Map<String, double> get _issues => _draft.contrastIssues();

  void _set(HomeHeroSettings next) => setState(() => _draft = next);

  void _snack(String message, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(message),
      backgroundColor: error ? WebPalette.danger500 : null,
      behavior: SnackBarBehavior.floating,
    ));
  }

  Future<void> _run(Future<void> Function() action, String done) async {
    setState(() => _busy = true);
    try {
      await action();
      if (!mounted) return;
      _saved = _draft = _controller.prefs.effective;
      _snack(done);
    } on HomeHeroSaveException catch (e) {
      if (mounted) _snack(e.serverMessage ?? 'home_hero.save_failed'.tr(), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickColor(String title, String current, ValueChanged<String> onPicked) async {
    final picked = await showAppModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => _ColorSheet(title: title, current: current),
    );
    if (picked != null) onPicked(picked);
  }

  Future<void> _pickFont() async {
    final picked = await showAppModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text('home_hero.font'.tr(), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
            ),
            for (final (id, key) in homeHeroFontChoices)
              ListTile(
                title: Text(key.tr(), style: TextStyle(fontFamily: HomeHeroSettings.fontFamilyFor(id))),
                trailing: id == _draft.fontFamily ||
                        (HomeHeroSettings.fontFamilyFor(id) != null &&
                            HomeHeroSettings.fontFamilyFor(id) == _draft.platformFontFamily)
                    ? const Icon(LucideIcons.check, color: WebPalette.info500)
                    : null,
                onTap: () => Navigator.pop(sheetContext, id),
              ),
          ],
        ),
      ),
    );
    if (picked != null) _set(_draft.copyWith(fontFamily: picked));
  }

  String _fontLabel() {
    final family = _draft.platformFontFamily;
    for (final (id, key) in homeHeroFontChoices) {
      if (HomeHeroSettings.fontFamilyFor(id) == family) return key.tr();
    }
    return 'home_hero.font.default'.tr();
  }

  @override
  Widget build(BuildContext context) {
    final issues = _issues;
    final stops = _draft.backgroundStops;
    Widget colorTile(String label, String value, ValueChanged<String> onPicked, {bool contrast = false}) {
      final ratio = stops.map((s) => contrastRatio(value, s)).reduce((a, b) => a < b ? a : b);
      final ok = ratio >= HomeHeroSettings.minContrast;
      return ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(label, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
        subtitle: contrast
            ? Text(
                '${ratio.toStringAsFixed(1)}:1 ${ok ? 'home_hero.contrast_ok'.tr() : 'home_hero.contrast_bad'.tr()}',
                style: TextStyle(fontSize: 12, color: ok ? WebPalette.success700X047857 : WebPalette.danger600Xb91c1c),
              )
            : null,
        trailing: Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: colorFromHex(value),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: WebPalette.neutral300),
          ),
        ),
        onTap: () => _pickColor(label, value, onPicked),
      );
    }

    Widget slider(String label, int value, ({int min, int max}) range, ValueChanged<int> onChanged, {int step = 1}) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('$label: $value', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
          Slider(
            value: value.toDouble().clamp(range.min.toDouble(), range.max.toDouble()),
            min: range.min.toDouble(),
            max: range.max.toDouble(),
            divisions: (range.max - range.min) ~/ step,
            onChanged: (v) => onChanged(v.round()),
          ),
        ],
      );
    }

    return Scaffold(
      appBar: AppBar(title: Text('home_hero.title'.tr())),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text('home_hero.subtitle'.tr(), style: const TextStyle(fontSize: 12.5, color: WebPalette.neutral500, height: 1.4)),
            const SizedBox(height: 12),
            _Preview(hero: _draft),
            if (issues.isNotEmpty) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: WebPalette.danger50Xfef2f2,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: WebPalette.danger100Xfecaca),
                ),
                child: Text('home_hero.contrast_warning'.tr(), style: const TextStyle(fontSize: 13, color: WebPalette.danger700X991b1b)),
              ),
            ],
            const SizedBox(height: 16),
            Text('home_hero.presets'.tr(), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final preset in homeHeroPresets)
                  ActionChip(
                    avatar: CircleAvatar(backgroundColor: colorFromHex(preset.values.bgFrom)),
                    label: Text(preset.labelKey.tr(), style: const TextStyle(fontSize: 12)),
                    onPressed: () => _set(_draft.copyWith(
                      gradient: preset.values.gradient,
                      bgFrom: preset.values.bgFrom,
                      bgTo: preset.values.bgTo,
                      bgAngle: preset.values.bgAngle,
                      textPrimary: preset.values.textPrimary,
                      textSecondary: preset.values.textSecondary,
                      accent: preset.values.accent,
                    )),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            Text('home_hero.bg_section'.tr(), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            SegmentedButton<bool>(
              segments: [
                ButtonSegment(value: false, label: Text('home_hero.bg_solid'.tr())),
                ButtonSegment(value: true, label: Text('home_hero.bg_gradient'.tr())),
              ],
              selected: {_draft.gradient},
              onSelectionChanged: (v) => _set(_draft.copyWith(gradient: v.first)),
            ),
            colorTile(_draft.gradient ? 'home_hero.bg_from'.tr() : 'home_hero.bg_color'.tr(), _draft.bgFrom, (v) => _set(_draft.copyWith(bgFrom: v))),
            if (_draft.gradient) ...[
              colorTile('home_hero.bg_to'.tr(), _draft.bgTo, (v) => _set(_draft.copyWith(bgTo: v))),
              slider('home_hero.bg_angle'.tr(), _draft.bgAngle, (min: 0, max: 360), (v) => _set(_draft.copyWith(bgAngle: v)), step: 15),
            ],
            const SizedBox(height: 8),
            Text('home_hero.text_section'.tr(), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
            colorTile('home_hero.text_primary'.tr(), _draft.textPrimary, (v) => _set(_draft.copyWith(textPrimary: v)), contrast: true),
            colorTile('home_hero.text_secondary'.tr(), _draft.textSecondary, (v) => _set(_draft.copyWith(textSecondary: v)), contrast: true),
            colorTile('home_hero.accent'.tr(), _draft.accent, (v) => _set(_draft.copyWith(accent: v)), contrast: true),
            const SizedBox(height: 8),
            Text('home_hero.size_section'.tr(), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
            slider('home_hero.title_size'.tr(), _draft.titleSize, HomeHeroSettings.titleRange, (v) => _set(_draft.copyWith(titleSize: v))),
            slider('home_hero.body_size'.tr(), _draft.bodySize, HomeHeroSettings.bodyRange, (v) => _set(_draft.copyWith(bodySize: v))),
            slider('home_hero.button_size'.tr(), _draft.buttonSize, HomeHeroSettings.buttonRange, (v) => _set(_draft.copyWith(buttonSize: v))),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('home_hero.font'.tr(), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
              subtitle: Text('${_fontLabel()} · ${'home_hero.font_note'.tr()}', style: const TextStyle(fontSize: 12)),
              trailing: const Icon(LucideIcons.chevronRight),
              onTap: _pickFont,
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _busy || !_dirty || issues.isNotEmpty
                  ? null
                  : () => _run(() => _controller.save(_draft), 'home_hero.saved'.tr()),
              child: Text('common.save'.tr()),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: _busy
                  ? null
                  : () => _run(() async {
                        _draft = HomeHeroSettings.defaults;
                        await _controller.reset();
                      }, 'home_hero.reset_done'.tr()),
              child: Text('home_hero.reset'.tr()),
            ),
          ],
        ),
      ),
    );
  }
}

class _Preview extends StatelessWidget {
  final HomeHeroSettings hero;
  const _Preview({required this.hero});

  @override
  Widget build(BuildContext context) {
    final family = hero.platformFontFamily;
    final primary = colorFromHex(hero.textPrimary);
    final button = (hero.buttonSize - 2).toDouble();
    return Container(
      key: const Key('home_hero_preview'),
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: homeHeroDecoration(hero),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('home.mobile.hello'.tr(), style: TextStyle(fontSize: 12, color: colorFromHex(hero.textSecondary), fontFamily: family)),
          const SizedBox(height: 4),
          Text('home_hero.preview_name'.tr(), style: TextStyle(fontSize: hero.titleSize * 0.75, fontWeight: FontWeight.bold, color: colorFromHex(hero.accent), fontFamily: family)),
          const SizedBox(height: 2),
          Text('home.mobile.welcome_wish'.tr(), style: TextStyle(fontSize: hero.bodySize - 1.5, color: colorFromHex(hero.textSecondary), fontFamily: family)),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: primary.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: primary.withValues(alpha: 0.28)),
            ),
            child: Text('home_hero.preview_button'.tr(), style: TextStyle(fontSize: button, fontWeight: FontWeight.w600, color: primary, fontFamily: family)),
          ),
        ],
      ),
    );
  }
}

class _ColorSheet extends StatefulWidget {
  final String title;
  final String current;
  const _ColorSheet({required this.title, required this.current});

  @override
  State<_ColorSheet> createState() => _ColorSheetState();
}

class _ColorSheetState extends State<_ColorSheet> {
  late final TextEditingController _hex = TextEditingController(text: widget.current);
  final _pattern = RegExp(r'^#[0-9a-fA-F]{6}$');

  @override
  void dispose() {
    _hex.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final valid = _pattern.hasMatch(_hex.text);
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 20, 20, 16 + MediaQuery.of(context).viewInsets.bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final hex in _swatches)
                  InkWell(
                    onTap: () => Navigator.pop(context, hex),
                    child: Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: colorFromHex(hex),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: hex == widget.current ? WebPalette.info500 : WebPalette.neutral300, width: hex == widget.current ? 2 : 1),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _hex,
              autocorrect: false,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: 'home_hero.hex_label'.tr(),
                errorText: valid ? null : 'home_hero.hex_invalid'.tr(),
                isDense: true,
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: valid ? () => Navigator.pop(context, _hex.text.toLowerCase()) : null,
                child: Text('common.save'.tr()),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
