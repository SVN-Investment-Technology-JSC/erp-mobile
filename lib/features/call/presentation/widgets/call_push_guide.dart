import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../call_native.dart';

/// Hướng dẫn để **nhận cuộc gọi khi tắt app / máy khoá** (chỉ Android; iOS không có CallKit nên chỉ hiện thông báo thường).
/// Có hai phần: một lời nhắc MỘT LẦN khi Android 14+ chưa cấp "Thông báo toàn màn hình" ([maybePromptFullScreen]), và thẻ
/// hướng dẫn thu gọn ở Cài đặt thông báo ([CallPushGuideCard]).
class CallPushGuide {
  CallPushGuide._();

  static const String _promptedKey = 'ep_call_fsi_prompted_v1';

  static bool get supported => !kIsWeb && Platform.isAndroid;

  /// Hỏi một lần: chưa được dùng thông báo toàn màn hình thì giải thích và đưa người dùng tới Cài đặt. Không chặn app:
  /// chọn "Để sau" thì thôi (cuộc gọi vẫn đổ chuông bằng thông báo nổi).
  static Future<void> maybePromptFullScreen(BuildContext context) async {
    if (!supported) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(_promptedKey) == true) return;
      if (await CallNative.canUseFullScreenIntent()) return;
      await prefs.setBool(_promptedKey, true);
      if (!context.mounted) return;
      final open = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Hiện cuộc gọi đến trên màn hình khoá'),
          content: const Text(
            'Để cuộc gọi đến hiện toàn màn hình khi điện thoại đang khoá hoặc tắt màn hình, hãy bật '
            '"Thông báo toàn màn hình" cho SVN ERP trong Cài đặt. Nếu không bật, cuộc gọi vẫn đổ chuông bằng thông báo '
            'nổi phía trên màn hình.',
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Để sau')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Mở cài đặt')),
          ],
        ),
      );
      if (open == true) await CallNative.openFullScreenIntentSettings();
    } catch (e) {
      debugPrint('[CallPushGuide] prompt failed: $e');
    }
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
    final fullScreen = await CallNative.canUseFullScreenIntent();
    final battery = await CallNative.isIgnoringBatteryOptimizations();
    if (!mounted) return;
    setState(() {
      _fullScreenOk = fullScreen;
      _batteryOk = battery;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!CallPushGuide.supported) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(top: 12),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: const EdgeInsets.symmetric(horizontal: 12),
          childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          leading: const Icon(Icons.phone_in_talk_rounded, color: Color(0xFF2563EB), size: 20),
          title: const Text('Nhận cuộc gọi khi tắt app',
              style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: Color(0xFF0F172A))),
          subtitle: Text(
            _fullScreenOk && _batteryOk ? 'Đã sẵn sàng' : 'Cần bật thêm một số quyền',
            style: TextStyle(fontSize: 11.5, color: _fullScreenOk && _batteryOk ? const Color(0xFF16A34A) : const Color(0xFFD97706)),
          ),
          children: [
            const Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Cuộc gọi đến vẫn đổ chuông khi bạn đã tắt app hoặc khoá máy, nếu điện thoại cho phép ứng dụng chạy nền.',
                style: TextStyle(fontSize: 12, color: Color(0xFF475569), height: 1.4),
              ),
            ),
            const SizedBox(height: 10),
            _GuideRow(
              ok: _fullScreenOk,
              title: 'Thông báo toàn màn hình',
              hint: 'Hiện cuộc gọi trên màn hình khoá (Android 14 trở lên có thể cần bật tay).',
              action: 'Mở cài đặt',
              onTap: () => unawaited(CallNative.openFullScreenIntentSettings()),
            ),
            _GuideRow(
              ok: _batteryOk,
              title: 'Không tối ưu pin cho SVN ERP',
              hint: 'Máy Xiaomi, Oppo, Vivo, Samsung... có thể chặn app chạy nền. Chọn "Không tối ưu" / "Không hạn chế" '
                  'và bật "Tự khởi động" cho SVN ERP nếu máy có mục này.',
              action: 'Mở cài đặt pin',
              onTap: () => unawaited(CallNative.openBatterySettings()),
            ),
            _GuideRow(
              ok: true,
              title: 'Thông báo của ứng dụng',
              hint: 'Phải bật thông báo và kênh "Cuộc gọi đến" (không để im lặng).',
              action: 'Mở cài đặt thông báo',
              onTap: () => unawaited(CallNative.openAppNotificationSettings()),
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
          Icon(ok ? Icons.check_circle_rounded : Icons.error_outline_rounded,
              size: 18, color: ok ? const Color(0xFF16A34A) : const Color(0xFFD97706)),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Color(0xFF1E293B))),
                const SizedBox(height: 2),
                Text(hint, style: const TextStyle(fontSize: 11.5, color: Color(0xFF64748B), height: 1.35)),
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
