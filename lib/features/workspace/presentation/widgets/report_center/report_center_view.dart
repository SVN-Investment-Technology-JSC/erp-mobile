import 'package:flutter/material.dart';

import '../../../../../core/i18n/app_i18n.dart';
import '../../../../auth/presentation/providers/auth_provider.dart';
import '../../../data/datasources/workspace_report_center_api.dart';
import '../../../data/models/workspace_models.dart';
import '../../../data/services/workspace_service.dart';
import '../../../domain/models/report_center_models.dart';
import 'report_center_settings_sheet.dart';
import 'report_runner_screen.dart';
import 'report_tone_colors.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Thư viện báo cáo của Trung tâm báo cáo: nhóm theo đối tượng (Nhân viên, Quản lý, Lãnh đạo), chỉ những báo cáo
/// người dùng được xem (máy chủ đã lọc trong `catalog`). Bấm một thẻ để mở báo cáo.
class ReportCenterView extends StatelessWidget {
  final ReportCenterCatalog? catalog;

  /// Lỗi tải danh mục (mạng, 5xx); có thì hiện kèm nút thử lại.
  final String? error;
  final WorkspaceReportCenterApi api;
  final List<ProjectItem> projects;
  final WorkspaceService? service;
  final Future<void> Function()? onReload;

  /// Hiện nút Cài đặt; mặc định theo quyền quản trị của người đăng nhập.
  final bool? showSettings;

  const ReportCenterView({
    super.key,
    required this.catalog,
    required this.api,
    required this.projects,
    this.error,
    this.service,
    this.onReload,
    this.showSettings,
  });

  bool get _canSettings =>
      showSettings ??
      canOpenReportCenterSettings(
        isAdmin: AuthProvider.instance?.isAdmin ?? false,
        hasManagePermission: AuthProvider.instance?.hasPermission('workspace.manage') ?? false,
      );

  void _open(BuildContext context, ReportCenterCatalogItem item) {
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => ReportRunnerScreen(
        item: item,
        api: api,
        projects: projects,
        service: service,
        canSeeMoney: catalog?.canSeeMoney ?? false,
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final cat = catalog;
    if (cat == null) {
      return _message(
        error ?? 'workspace.report_center.err.catalog'.tr(),
        retry: onReload,
        isError: true,
      );
    }
    final groups = cat.groups();
    return RefreshIndicator(
      onRefresh: onReload ?? () async {},
      child: ListView(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 28),
        children: [
          if (_canSettings)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: () async {
                  final changed = await showReportCenterSettingsSheet(context, api);
                  if (changed) await onReload?.call();
                },
                icon: const Icon(LucideIcons.settings, size: 16),
                label: Text('workspace.report_center.settings.open'.tr(), style: const TextStyle(fontSize: 12.5)),
              ),
            ),
          if (groups.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 30),
              child: Center(
                child: Text(
                  'workspace.report_center.empty'.tr(),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 13, color: ReportToneColors.muted),
                ),
              ),
            ),
          for (final group in groups) ...[
            Padding(
              padding: const EdgeInsets.only(top: 8, bottom: 6),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(group.audience.label,
                    style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: ReportToneColors.ink)),
                Text(group.audience.hint, style: const TextStyle(fontSize: 12, color: ReportToneColors.muted)),
              ]),
            ),
            for (final item in group.items) _card(context, item, cat.canSeeMoney),
          ],
        ],
      ),
    );
  }

  Widget _card(BuildContext context, ReportCenterCatalogItem item, bool canSeeMoney) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => _open(context, item),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              border: Border.all(color: ReportToneColors.border),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(item.name, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: ReportToneColors.ink)),
                  if (item.description.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Text(item.description, style: const TextStyle(fontSize: 12.5, color: ReportToneColors.muted)),
                    ),
                  if (item.hasMoney && !canSeeMoney)
                    Padding(
                      padding: const EdgeInsets.only(top: 5),
                      child: Text('workspace.report_center.no_money_tag'.tr(),
                          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: WebPalette.warning700Xb45309)),
                    ),
                ]),
              ),
              const Icon(LucideIcons.chevronRight, color: ReportToneColors.muted),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _message(String text, {Future<void> Function()? retry, bool isError = false}) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(isError ? LucideIcons.circleAlert : LucideIcons.info, size: 36, color: WebPalette.danger500),
            const SizedBox(height: 8),
            Text(text, textAlign: TextAlign.center, style: const TextStyle(color: WebPalette.danger600Xb91c1c)),
            if (retry != null) TextButton(onPressed: retry, child: Text('workspace.report_center.retry'.tr())),
          ]),
        ),
      );
}
