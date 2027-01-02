import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../presentation/customer/cx_theme.dart';
import '../data/personal_space_controller.dart';
import '../domain/personal_models.dart';
import 'personal_thread.dart';

/// Câu chúc soạn sẵn khi bấm "Gửi lời chúc".
String personalBirthdayWish(String name) => 'Chúc mừng sinh nhật ${name.trim()}!';

/// "Gửi lời chúc": mở chat 1-1 với bạn (có sẵn thì theo `conversationId`, chưa có thì mở bằng mã bạn) với câu chúc soạn sẵn trong ô soạn.
Future<void> sendPersonalBirthdayWish(BuildContext context, PersonalSpaceController controller, PersonalBirthday b) {
  final text = personalBirthdayWish(b.displayName);
  final conv = b.conversationId;
  if (conv != null && conv.isNotEmpty) {
    return openPersonalConversation(context, controller, conv, fallbackTitle: b.displayName, initialText: text);
  }
  return openPersonalFriendChat(context, controller, b.id, displayName: b.displayName, initialText: text);
}

/// Danh bạ › Bạn bè › "Sinh nhật" (như Zalo): Hôm nay (có "Gửi lời chúc"), Sắp tới (30 ngày).
class PersonalBirthdaysPage extends StatefulWidget {
  const PersonalBirthdaysPage({super.key, required this.controller});
  final PersonalSpaceController controller;

  @override
  State<PersonalBirthdaysPage> createState() => _PersonalBirthdaysPageState();
}

class _PersonalBirthdaysPageState extends State<PersonalBirthdaysPage> {
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_changed);
    unawaited(widget.controller.loadBirthdays().whenComplete(() {
      if (mounted) setState(() => _loading = false);
    }));
  }

  @override
  void dispose() {
    widget.controller.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.controller.birthdays;
    final today = b?.today ?? const <PersonalBirthday>[];
    final upcoming = b?.upcoming ?? const <PersonalBirthday>[];
    return Scaffold(
      backgroundColor: Cx.surface,
      appBar: const CxTopBar(key: Key('personalBirthdaysBar'), title: 'Sinh nhật'),
      body: _loading && b == null
          ? const Center(child: CircularProgressIndicator(color: Cx.accentStrong))
          : RefreshIndicator(
              color: Cx.accentStrong,
              onRefresh: widget.controller.loadBirthdays,
              child: ListView(
                key: const Key('personalBirthdays'),
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  if (today.isEmpty && upcoming.isEmpty)
                    const Padding(
                      key: Key('birthdaysEmpty'),
                      padding: EdgeInsets.only(top: 80),
                      child: Center(child: Text('Chưa có sinh nhật sắp tới', style: TextStyle(fontSize: 14.5, color: Cx.textSub))),
                    ),
                  if (today.isNotEmpty) ...[
                    const Padding(padding: EdgeInsets.symmetric(horizontal: 16), child: CxSectionTitle('Hôm nay')),
                    for (final x in today) _row(x, today: true),
                  ],
                  if (upcoming.isNotEmpty) ...[
                    const Padding(padding: EdgeInsets.symmetric(horizontal: 16), child: CxSectionTitle('Sắp tới')),
                    for (final x in upcoming) _row(x, today: false),
                  ],
                ],
              ),
            ),
    );
  }

  Widget _row(PersonalBirthday b, {required bool today}) => Container(
    key: Key('birthday_${b.id}'),
    constraints: const BoxConstraints(minHeight: 60),
    padding: const EdgeInsets.fromLTRB(16, 6, 12, 6),
    decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Cx.border))),
    child: Row(
      children: [
        CxAvatar(seed: b.id, name: b.displayName, imageUrl: b.avatarUrl, size: 44),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(b.displayName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: Cx.text)),
              Text(today ? 'Hôm nay · ${b.label}' : b.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, color: Cx.muted)),
            ],
          ),
        ),
        if (today) ...[
          const SizedBox(width: 8),
          // Nút gọn (cao 34, bo tròn) như nút ở dải Kết bạn.
          FilledButton(
            key: Key('birthdayWish_${b.id}'),
            style: FilledButton.styleFrom(
              backgroundColor: Cx.accent,
              foregroundColor: Cx.onAccent,
              minimumSize: const Size(0, 34),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(17)),
              textStyle: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, fontFamily: Theme.of(context).textTheme.labelLarge?.fontFamily),
            ),
            onPressed: () => unawaited(sendPersonalBirthdayWish(context, widget.controller, b)),
            child: const Text('Gửi lời chúc', maxLines: 1),
          ),
        ],
      ],
    ),
  );
}

/// Dòng "Sinh nhật" đầu Danh bạ › Bạn bè: ai sinh nhật hôm nay / số bạn sắp sinh nhật; bấm mở [PersonalBirthdaysPage].
class PersonalBirthdayRow extends StatelessWidget {
  const PersonalBirthdayRow({super.key, required this.controller});
  final PersonalSpaceController controller;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final b = controller.birthdays;
      final today = b?.today ?? const <PersonalBirthday>[];
      final upcoming = b?.upcoming ?? const <PersonalBirthday>[];
      final hint = today.isNotEmpty
          ? 'Hôm nay: ${today.first.displayName}${today.length > 1 ? ' và ${today.length - 1} bạn khác' : ''}'
          : (upcoming.isNotEmpty ? '${upcoming.length} bạn sắp sinh nhật' : null);
      return CxRow(
        key: const Key('contactsBirthdays'),
        iconData: LucideIcons.cake,
        slot: MobileIconSlots.connectPortalBirthday,
        label: 'Sinh nhật',
        hint: hint,
        onTap: () => Navigator.of(context).push<void>(cxRoute((_) => PersonalBirthdaysPage(controller: controller))),
      );
    },
  );
}

/// Dải nhắc ở đầu danh sách Chat khi hôm nay có sinh nhật bạn bè: "Hôm nay là sinh nhật của (tên)" · Gửi lời chúc · đóng (ẩn tới hết ngày).
class PersonalBirthdayBanner extends StatefulWidget {
  const PersonalBirthdayBanner({super.key, required this.controller});
  final PersonalSpaceController controller;

  /// Khoá lưu ngày đã đóng dải (`YYYY-MM-DD`).
  static const String dismissedKey = 'connect.birthday_banner.dismissed';

  @override
  State<PersonalBirthdayBanner> createState() => _PersonalBirthdayBannerState();
}

class _PersonalBirthdayBannerState extends State<PersonalBirthdayBanner> {
  String? _dismissed;

  static String _today() {
    final n = DateTime.now();
    return '${n.year}-${n.month.toString().padLeft(2, '0')}-${n.day.toString().padLeft(2, '0')}';
  }

  @override
  void initState() {
    super.initState();
    unawaited(() async {
      try {
        final p = await SharedPreferences.getInstance();
        final v = p.getString(PersonalBirthdayBanner.dismissedKey);
        if (mounted && v != null) setState(() => _dismissed = v);
      } catch (_) {}
    }());
  }

  Future<void> _close() async {
    final day = _today();
    setState(() => _dismissed = day);
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(PersonalBirthdayBanner.dismissedKey, day);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controller,
    builder: (context, _) {
      final today = widget.controller.birthdays?.today ?? const <PersonalBirthday>[];
      if (today.isEmpty || _dismissed == _today()) return const SizedBox.shrink();
      final first = today.first;
      final text = today.length == 1 ? 'Hôm nay là sinh nhật của ${first.displayName}' : 'Hôm nay là sinh nhật của ${first.displayName} và ${today.length - 1} bạn khác';
      return Container(
        key: const Key('birthdayBanner'),
        margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
        padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
        decoration: BoxDecoration(color: Cx.tileBg, borderRadius: BorderRadius.circular(12)),
        child: Row(
          children: [
            BrandSlotIcon.lucide(MobileIconSlots.connectPortalBirthday, LucideIcons.cake, size: 20, color: Cx.tileInk),
            const SizedBox(width: 10),
            Expanded(child: Text(text, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: Cx.tileInk))),
            TextButton(
              key: const Key('birthdayBannerWish'),
              style: TextButton.styleFrom(foregroundColor: Cx.tileInk, minimumSize: const Size(48, 40), padding: const EdgeInsets.symmetric(horizontal: 8)),
              onPressed: () => today.length == 1
                  ? unawaited(sendPersonalBirthdayWish(context, widget.controller, first))
                  : Navigator.of(context).push<void>(cxRoute((_) => PersonalBirthdaysPage(controller: widget.controller))),
              child: const Text('Gửi lời chúc', style: TextStyle(fontWeight: FontWeight.w700)),
            ),
            IconButton(
              key: const Key('birthdayBannerClose'),
              tooltip: 'Đóng',
              constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
              icon: BrandSlotIcon.lucide(MobileIconSlots.connectPortalCommonClose, LucideIcons.x, size: 18, color: Cx.tileInk),
              onPressed: () => unawaited(_close()),
            ),
          ],
        ),
      );
    },
  );
}
