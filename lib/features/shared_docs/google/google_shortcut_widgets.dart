import 'package:flutter/material.dart';

import '../../../core/i18n/app_i18n.dart';
import '../../../core/theme/colors.dart';
import 'google_drive_models.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Biểu tượng Google Drive đơn sắc (dùng chung cho mục lối vào và lối tắt).
const IconData kGoogleDriveIcon = LucideIcons.hardDriveUpload;

IconData googleFileIcon(String mime, {bool folder = false}) {
  if (folder) return LucideIcons.folder;
  if (mime.contains('spreadsheet') || mime.contains('excel') || mime.contains('csv')) return LucideIcons.table2;
  if (mime.contains('presentation') || mime.contains('powerpoint')) return LucideIcons.presentation;
  if (mime.contains('pdf')) return LucideIcons.fileText;
  if (mime.startsWith('image/')) return LucideIcons.image;
  if (mime.startsWith('video/')) return LucideIcons.video;
  if (mime.startsWith('audio/')) return LucideIcons.music;
  return LucideIcons.fileText;
}

/// Nhãn nhỏ "Google Drive" (khác tệp ERP).
class GoogleDriveBadge extends StatelessWidget {
  const GoogleDriveBadge({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('gdriveBadge'),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(color: WebPalette.info50Xe8f0fe, borderRadius: BorderRadius.circular(6)),
      child: Text('gdrive.label'.tr(), style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: WebPalette.info600X1a56c4)),
    );
  }
}

/// Một lối tắt trong danh sách Tài liệu: biểu tượng riêng + nhãn nhỏ "Google Drive"; bấm để xem ngay trong app.
class GoogleShortcutTile extends StatelessWidget {
  const GoogleShortcutTile({super.key, required this.shortcut, required this.onTap, this.onMenu, this.menuItems = const []});
  final GoogleDriveShortcut shortcut;
  final VoidCallback onTap;
  final void Function(String action)? onMenu;
  final List<PopupMenuEntry<String>> menuItems;

  @override
  Widget build(BuildContext context) {
    final s = shortcut;
    final bad = s.status == GoogleShortcutStatus.noAccess || s.status == GoogleShortcutStatus.missing;
    return Card(
      key: Key('gshortcut_${s.id}'),
      margin: const EdgeInsets.only(bottom: 6),
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: const BorderSide(color: AppColors.slate200)),
      child: ListTile(
        minTileHeight: 56,
        leading: Icon(googleFileIcon(s.mimeType, folder: s.isFolder), color: WebPalette.info600X1a56c4, size: 28),
        title: Text(s.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
        subtitle: Wrap(spacing: 6, runSpacing: 2, crossAxisAlignment: WrapCrossAlignment.center, children: [
          const GoogleDriveBadge(),
          if (bad) Text(s.status == GoogleShortcutStatus.missing ? 'gdrive.missing'.tr() : 'gdrive.no_access'.tr(), key: const Key('gshortcutBad'), style: const TextStyle(fontSize: 11.5, color: WebPalette.warning700Xb45309)),
          if (!s.mine && s.ownerName.isNotEmpty) Text(s.ownerName, style: const TextStyle(fontSize: 11.5, color: AppColors.slate500)),
        ]),
        trailing: menuItems.isEmpty ? null : PopupMenuButton<String>(key: Key('gshortcutMenu_${s.id}'), onSelected: onMenu, itemBuilder: (_) => menuItems),
        onTap: onTap,
      ),
    );
  }
}
