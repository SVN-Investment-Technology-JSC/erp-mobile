import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../data/call_test_ring_client.dart';
import '../../domain/call_incoming_logic.dart';
import '../../domain/call_oem_guide_logic.dart';
import '../../domain/call_test_ring_logic.dart';
import '../call_native.dart';
import '../call_ring_native.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

/// Hướng dẫn để **nhận cuộc gọi khi tắt app / máy khoá** (chỉ Android; iOS không có CallKit nên chỉ hiện thông báo thường).
/// Có hai phần: một lời nhắc MỘT LẦN khi Android 14+ chưa cấp "Thông báo toàn màn hình" ([maybePromptFullScreen]), và thẻ
/// hướng dẫn thu gọn ở Cài đặt thông báo ([CallPushGuideCard]).
class CallPushGuide {
  CallPushGuide._();

  static const String _promptedKey = 'ep_call_fsi_prompted_v1';
  static const String _issuesKey = 'ep_call_setup_prompted_v2';
  static const String _oemShownKey = 'ep_call_oem_guide_shown_v1';

  static bool get supported => !kIsWeb && Platform.isAndroid;

  /// Đọc những việc người dùng cần bật (thông báo / toàn màn hình / pin / quyền riêng của hãng máy).
  static Future<List<CallSetupIssue>> readIssues() async {
    final status = await CallRingNative.status();
    return callSetupIssues(
      notificationsEnabled: status?['notificationsEnabled'] as bool? ?? true,
      channelImportance: (status?['channelImportance'] as num?)?.toInt() ?? -1,
      canUseFullScreenIntent: await CallNative.canUseFullScreenIntent(),
      ignoringBatteryOptimizations: await CallNative.isIgnoringBatteryOptimizations(),
      manufacturer: status?['manufacturer']?.toString() ?? '',
      canDrawOverlays: await CallNative.canDrawOverlays(),
    );
  }

  /// Hãng máy hiện tại (nhận diện từ `Build.MANUFACTURER`/`Build.BRAND` do plugin báo).
  static Future<CallOemBrand> readBrand() async {
    final status = await CallRingNative.status();
    return callOemBrandOf(status?['manufacturer']?.toString() ?? '', brand: status?['brand']?.toString() ?? '');
  }

  /// Hỏi MỘT LẦN (cho mỗi việc mới phát sinh) NGAY SAU LẦN ĐĂNG NHẬP ĐẦU: còn thiếu quyền để cuộc gọi đến đổ chuông/hiện toàn
  /// màn hình khi app tắt thì giải thích và đưa người dùng tới đúng trang Cài đặt, kèm hướng dẫn theo hãng máy. Không chặn app:
  /// chọn "Để sau" thì thôi (vẫn xem lại được ở Cài đặt thông báo).
  static Future<void> maybePromptFullScreen(BuildContext context) async {
    if (!supported) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final issues = await readIssues();
      final brand = await readBrand();
      final prompted = <String>{
        ...?prefs.getStringList(_issuesKey),
        if (prefs.getBool(_promptedKey) == true) CallSetupIssue.fullScreen.name,
      };
      final oemFirst = shouldShowOemGuideOnFirstLogin(brand: brand, alreadyShown: prefs.getBool(_oemShownKey) == true);
      if (!shouldPromptCallSetup(issues, prompted) && !oemFirst) return;
      await prefs.setStringList(_issuesKey, {...prompted, ...issues.map((issue) => issue.name)}.toList());
      await prefs.setBool(_oemShownKey, true);
      if (!context.mounted) return;
      await showGuideDialog(context, issues: issues, brand: brand);
    } catch (e) {
      debugPrint('[CallPushGuide] prompt failed: $e');
    }
  }

  /// Hộp hướng dẫn đầy đủ: câu giải thích, các bước theo hãng máy, các quyền còn thiếu, nút mở đúng màn hình cài đặt.
  static Future<void> showGuideDialog(BuildContext context, {List<CallSetupIssue>? issues, CallOemBrand? brand}) async {
    final shownIssues = issues ?? await readIssues();
    final shownBrand = brand ?? await readBrand();
    if (!context.mounted) return;
    final guide = callOemGuideFor(shownBrand);
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('call.guide.dialog_title'.tr()),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(guide.explainKey.tr(), style: const TextStyle(fontSize: 13, height: 1.4, fontWeight: FontWeight.w600)),
              const SizedBox(height: 12),
              Text(guide.titleKey.tr(), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              for (var i = 0; i < guide.stepKeys.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text('${i + 1}. ${guide.stepKeys[i].tr()}', style: const TextStyle(fontSize: 12.5, height: 1.4)),
                ),
              if (shownIssues.where((issue) => issue != CallSetupIssue.oemRestrictions).isNotEmpty) ...[
                const SizedBox(height: 12),
                for (final issue in shownIssues.where((issue) => issue != CallSetupIssue.oemRestrictions)) _issueRow(issue, ok: false),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text('call.guide.later'.tr())),
          TextButton(onPressed: () => unawaited(CallNative.openAppDetails()), child: Text('call.guide.open_app_info'.tr())),
          FilledButton(onPressed: () => unawaited(CallNative.openOemCallSettings()), child: Text('call.guide.open_settings'.tr())),
        ],
      ),
    );
  }
}

/// Một dòng hướng dẫn cho [issue] (dùng ở hộp nhắc một lần và thẻ trong Cài đặt thông báo).
Widget _issueRow(CallSetupIssue issue, {required bool ok}) {
  switch (issue) {
    case CallSetupIssue.notifications:
      return _GuideRow(
        ok: ok,
        title: 'Thông báo và kênh "Cuộc gọi đến"',
        hint: 'Bật thông báo của SVN ERP; kênh "Cuộc gọi đến" để mức Khẩn cấp/Hiện nổi, có âm thanh (không để im lặng).',
        action: 'Mở cài đặt thông báo',
        onTap: () => unawaited(CallNative.openAppNotificationSettings()),
      );
    case CallSetupIssue.fullScreen:
      return _GuideRow(
        ok: ok,
        title: 'Thông báo toàn màn hình',
        hint: 'Hiện cuộc gọi trên màn hình khoá (Android 14 trở lên có thể cần bật tay).',
        action: 'Mở cài đặt',
        onTap: () => unawaited(CallNative.openFullScreenIntentSettings()),
      );
    case CallSetupIssue.overlay:
      return _GuideRow(
        ok: ok,
        title: 'Hiển thị trên ứng dụng khác',
        hint: 'Bật để cuộc gọi đến hiện ngay lên màn hình khi đang dùng app khác (không bật thì có máy chỉ rung mà không hiện).',
        action: 'Mở cài đặt',
        onTap: () => unawaited(CallNative.openOverlaySettings()),
      );
    case CallSetupIssue.battery:
      return _GuideRow(
        ok: ok,
        title: 'Không tối ưu pin cho SVN ERP',
        hint: 'Chọn "Không tối ưu" / "Không hạn chế" để máy không chặn cuộc gọi đến khi app tắt.',
        action: 'Mở cài đặt pin',
        onTap: () => unawaited(CallNative.openBatterySettings()),
      );
    case CallSetupIssue.oemRestrictions:
      return _GuideRow(
        ok: ok,
        title: 'Quyền riêng của máy Xiaomi, Oppo, Vivo...',
        hint: 'Bật "Hiển thị trên màn hình khoá", "Hiển thị cửa sổ bật lên khi chạy nền", "Thông báo nổi" và "Tự khởi động" '
            'cho SVN ERP. Không vuốt tắt app trong đa nhiệm (có thể khoá app bằng biểu tượng ổ khoá).',
        action: 'Mở quyền của app',
        onTap: () => unawaited(CallNative.openOemCallSettings()),
      );
  }
}

/// Thẻ thu gọn "Nhận cuộc gọi khi tắt app" trong Cài đặt thông báo.
class CallPushGuideCard extends StatefulWidget {
  const CallPushGuideCard({super.key});

  @override
  State<CallPushGuideCard> createState() => _CallPushGuideCardState();
}

class _CallPushGuideCardState extends State<CallPushGuideCard> with WidgetsBindingObserver {
  bool _fullScreenOk = true;
  bool _batteryOk = true;
  bool _testing = false;
  List<CallSetupIssue> _issues = const [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_refresh());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Quay lại từ trang Cài đặt hệ thống: kiểm tra lại.
    if (state == AppLifecycleState.resumed) unawaited(_refresh());
  }

  Future<void> _refresh() async {
    final issues = await CallPushGuide.readIssues();
    if (!mounted) return;
    setState(() {
      _issues = issues;
      _fullScreenOk = !issues.contains(CallSetupIssue.fullScreen);
      _batteryOk = !issues.contains(CallSetupIssue.battery);
    });
  }

  /// Nhờ máy chủ gửi một cuộc gọi thử sau 10 giây; người dùng vuốt tắt app trong lúc chờ để kiểm nghiệm.
  Future<void> _runTest() async {
    setState(() => _testing = true);
    final result = await requestCallTestRing();
    if (!mounted) return;
    setState(() => _testing = false);
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(callTestRingMessageKey(result).tr())));
  }

  @override
  Widget build(BuildContext context) {
    if (!CallPushGuide.supported) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(top: 12),
      decoration: BoxDecoration(
        color: WebPalette.neutral50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: WebPalette.neutral200),
      ),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: const EdgeInsets.symmetric(horizontal: 12),
          childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          leading: BrandSlotIcon.lucide(MobileIconSlots.callPushGuide, LucideIcons.phoneCall, color: WebPalette.info500, size: 20),
          title: const Text('Nhận cuộc gọi khi tắt app',
              style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: WebPalette.neutral900)),
          subtitle: Text(
            _issues.isEmpty ? 'Đã sẵn sàng' : 'Cần bật thêm một số quyền',
            style: TextStyle(fontSize: 11.5, color: _issues.isEmpty ? WebPalette.success500 : WebPalette.warning600Xd97706),
          ),
          children: [
            const Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Cuộc gọi đến vẫn đổ chuông khi bạn đã tắt app hoặc khoá máy, nếu điện thoại cho phép ứng dụng chạy nền.',
                style: TextStyle(fontSize: 12, color: WebPalette.neutral600, height: 1.4),
              ),
            ),
            const SizedBox(height: 10),
            _issueRow(CallSetupIssue.fullScreen, ok: _fullScreenOk),
            _issueRow(CallSetupIssue.battery, ok: _batteryOk),
            _issueRow(CallSetupIssue.notifications, ok: !_issues.contains(CallSetupIssue.notifications)),
            if (_issues.contains(CallSetupIssue.oemRestrictions)) _issueRow(CallSetupIssue.oemRestrictions, ok: false),
            const SizedBox(height: 4),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => unawaited(CallPushGuide.showGuideDialog(context, issues: _issues)),
                icon: BrandSlotIcon.lucide(MobileIconSlots.callPushGuideShow, LucideIcons.bookOpen, size: 16),
                label: Text('call.guide.show_again'.tr(), style: const TextStyle(fontSize: 12.5)),
              ),
            ),
            const SizedBox(height: 4),
            Text('call.guide.test_hint'.tr(), style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral500, height: 1.35)),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: _testing ? null : () => unawaited(_runTest()),
                icon: BrandSlotIcon.lucide(MobileIconSlots.callPushGuideTest, LucideIcons.phoneIncoming, size: 16),
                label: Text('call.guide.test_button'.tr(), style: const TextStyle(fontSize: 12.5)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GuideRow extends StatelessWidget {
  const _GuideRow({required this.ok, required this.title, required this.hint, required this.action, required this.onTap});

  final bool ok;
  final String title;
  final String hint;
  final String action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(ok ? LucideIcons.circleCheck : LucideIcons.circleAlert,
              size: 18, color: ok ? WebPalette.success500 : WebPalette.warning600Xd97706),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: WebPalette.neutral800)),
                const SizedBox(height: 2),
                Text(hint, style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral500, height: 1.35)),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(0, 28), tapTargetSize: MaterialTapTargetSize.shrinkWrap),
                    onPressed: onTap,
                    child: Text(action, style: const TextStyle(fontSize: 12)),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
