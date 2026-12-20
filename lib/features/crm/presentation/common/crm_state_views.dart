import 'package:flutter/material.dart';
import '../../../../core/i18n/app_i18n.dart';
import 'crm_ui.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Trạng thái tải / lỗi (kèm "Thử lại") / rỗng, đặt giữa vùng nội dung.
class CrmStateView extends StatelessWidget {
  final bool loading;
  final String? error;
  final String? emptyText;
  final IconData emptyIcon;
  final VoidCallback? onRetry;

  const CrmStateView({
    super.key,
    this.loading = false,
    this.error,
    this.emptyText,
    this.emptyIcon = LucideIcons.inbox,
    this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: CircularProgressIndicator(strokeWidth: 2.5, color: CrmColors.primary),
        ),
      );
    }
    final isError = error != null;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isError ? LucideIcons.circleAlert : emptyIcon,
              size: 44,
              color: isError ? WebPalette.danger300Xf87171 : CrmColors.faint,
            ),
            const SizedBox(height: 10),
            Text(
              error ?? emptyText ?? '',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13.5, color: CrmColors.muted, height: 1.4),
            ),
            if (isError && onRetry != null) ...[
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: onRetry,
                icon: const Icon(LucideIcons.refreshCw, size: 18),
                label: Text('common.retry'.tr()),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Kiểu hộp thông báo trong trang.
enum CrmBannerKind { error, warning, info, success }

/// Hộp báo lỗi / lưu ý trong trang (web `<p role="alert" className={styles.alert}>` / `notice`).
class CrmBanner extends StatelessWidget {
  final String message;
  final CrmBannerKind kind;
  final Widget? action;
  final EdgeInsetsGeometry margin;

  const CrmBanner({
    super.key,
    required this.message,
    this.kind = CrmBannerKind.error,
    this.action,
    this.margin = const EdgeInsets.only(bottom: 12),
  });

  @override
  Widget build(BuildContext context) {
    final (bg, border, fg) = switch (kind) {
      CrmBannerKind.error => (WebPalette.danger50Xfef2f2, WebPalette.danger100Xfecaca, WebPalette.danger600Xb91c1c),
      CrmBannerKind.warning => (WebPalette.primary50, WebPalette.primary300Xfde68a, WebPalette.warning800X92400e),
      CrmBannerKind.info => (WebPalette.neutral100Xeff6ff, WebPalette.info200Xbfdbfe, WebPalette.info700X1e40af),
      CrmBannerKind.success => (WebPalette.success50Xecfdf5, WebPalette.success200Xa7f3d0, WebPalette.success800X065f46),
    };
    return Container(
      width: double.infinity,
      margin: margin,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: border),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(message, style: TextStyle(fontSize: 13, color: fg, height: 1.4)),
          ),
          if (action != null) ...[const SizedBox(width: 8), action!],
        ],
      ),
    );
  }
}

/// Khung thông báo toàn trang có tiêu đề: vàng (chặn quyền / đang khởi tạo) hoặc đỏ ([danger], lỗi tải).
class CrmNoticeView extends StatelessWidget {
  final String title;
  final String message;
  final bool danger;
  final VoidCallback? onRetry;

  const CrmNoticeView({super.key, required this.title, required this.message, this.danger = false, this.onRetry});

  @override
  Widget build(BuildContext context) {
    final bg = danger ? WebPalette.danger50Xfef2f2 : WebPalette.primary50;
    final border = danger ? WebPalette.danger100Xfecaca : WebPalette.primary300Xfde68a;
    final fg = danger ? WebPalette.danger600Xb91c1c : WebPalette.warning800X92400e;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: fg),
              ),
              if (message.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(message, style: TextStyle(fontSize: 13.5, color: fg, height: 1.45)),
              ],
            ],
          ),
        ),
        if (onRetry != null) ...[
          const SizedBox(height: 12),
          Center(
            child: OutlinedButton.icon(
              onPressed: onRetry,
              icon: const Icon(LucideIcons.refreshCw, size: 18),
              label: Text('common.retry'.tr()),
            ),
          ),
        ],
      ],
    );
  }
}
