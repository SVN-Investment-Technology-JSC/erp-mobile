import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/i18n/app_i18n.dart';
import '../../core/utils/app_toast.dart';
import '../../features/auth/presentation/providers/auth_provider.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

/// Link chia sẻ đơn từ / hồ sơ quy trình: link web tuyệt đối, GIỐNG web (`ShareLinkButton`), để người nhận mở bằng app hoặc trình duyệt.
/// Người nhận phải đăng nhập và có quyền xem như bình thường; link không cấp thêm quyền nào. App đã nhận các link này qua
/// `DeepLinkService` / `NotificationRouter` (đơn: `/modules/hrm/approvals?request=`; hồ sơ: `/modules/procedure#workspace/`).
class ErpShareLink {
  ErpShareLink._();

  static String _base(String? baseUrl) {
    final raw = (baseUrl ?? AuthProvider.authBaseUrl).trim();
    return raw.endsWith('/') ? raw.substring(0, raw.length - 1) : raw;
  }

  /// Link đơn từ (web dùng chung đường `approvals?request=` cho cả người làm đơn lẫn người duyệt; người không phải người duyệt được
  /// web chuyển về đơn trong `requests`).
  static String hrmRequest(String requestId, {String? baseUrl}) =>
      '${_base(baseUrl)}/modules/hrm/approvals?request=${Uri.encodeQueryComponent(requestId.trim())}';

  /// Link hồ sơ quy trình.
  static String procedureInstance(String instanceId, {String? baseUrl}) =>
      '${_base(baseUrl)}/modules/procedure#workspace/${Uri.encodeComponent(instanceId.trim())}';
}

/// Một đường chia sẻ: nhãn hiện trong menu ("đơn", "hồ sơ quy trình") và link.
class ErpShareTarget {
  final String label;
  final String url;
  const ErpShareTarget({required this.label, required this.url});
}

/// Mở bảng chia sẻ của hệ điều hành với [url]; máy không mở được thì sao chép link để người dùng dán đi.
Future<void> shareErpLink(BuildContext context, ErpShareTarget target) async {
  try {
    await SharePlus.instance.share(ShareParams(text: target.url, subject: target.label));
  } catch (_) {
    if (context.mounted) await copyErpLink(context, target);
  }
}

Future<void> copyErpLink(BuildContext context, ErpShareTarget target) async {
  await Clipboard.setData(ClipboardData(text: target.url));
  if (context.mounted) AppToast.show(context, 'share_link.copied'.tr());
}

enum _ShareAction { share, copy }

/// Nút chia sẻ ở đầu chi tiết đơn / hồ sơ: một link thì chỉ biểu tượng, bấm mở thẳng bảng chia sẻ của điện thoại (máy không mở được thì
/// sao chép link); nhiều link thì có menu chọn.
class ErpShareButton extends StatelessWidget {
  final List<ErpShareTarget> targets;
  const ErpShareButton({super.key, required this.targets});

  @override
  Widget build(BuildContext context) {
    if (targets.isEmpty) return const SizedBox.shrink();
    // Một link (thường là link đơn): chỉ biểu tượng chia sẻ, bấm là mở thẳng bảng chia sẻ của điện thoại (không menu).
    if (targets.length == 1) {
      return IconButton(
        tooltip: 'share_link.tooltip'.tr(),
        padding: EdgeInsets.zero,
        visualDensity: VisualDensity.compact,
        icon: BrandSlotIcon.lucide(MobileIconSlots.shareLink, LucideIcons.share2, size: 20, color: WebPalette.neutral500),
        onPressed: () => shareErpLink(context, targets.first),
      );
    }
    return PopupMenuButton<(_ShareAction, int)>(
      tooltip: 'share_link.tooltip'.tr(),
      padding: EdgeInsets.zero,
      icon: BrandSlotIcon.lucide(MobileIconSlots.shareLink, LucideIcons.share2, size: 20, color: WebPalette.neutral500),
      onSelected: (value) {
        final target = targets[value.$2];
        if (value.$1 == _ShareAction.share) {
          shareErpLink(context, target);
        } else {
          copyErpLink(context, target);
        }
      },
      itemBuilder: (_) => [
        for (var i = 0; i < targets.length; i++) ...[
          PopupMenuItem(
            value: (_ShareAction.share, i),
            child: Text(targets.length == 1 ? 'share_link.share'.tr() : 'share_link.share_item'.tr(args: {'name': targets[i].label})),
          ),
          PopupMenuItem(
            value: (_ShareAction.copy, i),
            child: Text(targets.length == 1 ? 'share_link.copy'.tr() : 'share_link.copy_item'.tr(args: {'name': targets[i].label})),
          ),
        ],
      ],
    );
  }
}
