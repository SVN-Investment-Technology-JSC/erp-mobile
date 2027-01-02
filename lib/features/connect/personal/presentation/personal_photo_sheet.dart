import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../presentation/connect_style.dart';
import '../../presentation/customer/cx_scope.dart';
import '../../presentation/customer/cx_theme.dart' show cxThemed;

/// Lựa chọn ở bảng đổi ảnh (ảnh đại diện / ảnh bìa).
enum PersonalPhotoAction { camera, library, remove }

/// Kết quả bảng đổi ảnh: [postToFeed] = ô "Đăng lên Nhật ký" (chỉ có nghĩa khi chụp / chọn ảnh).
typedef PersonalPhotoChoice = ({PersonalPhotoAction action, bool postToFeed});

/// Bảng đổi ảnh: Chụp ảnh · Chọn từ thư viện · Xoá ([removeLabel], khi [canRemove]); [offerPostToFeed] thêm ô "Đăng lên Nhật ký" (mặc định bật, ảnh mới
/// tự thành bài "Đã cập nhật ảnh…", docs/connect-mang-xa-hoi.md mục 14). Trong vỏ khách dùng màu của doanh nghiệp. Null = bỏ.
Future<PersonalPhotoChoice?> showPersonalPhotoSheet(
  BuildContext context, {
  required bool canRemove,
  String? removeLabel,
  String removeSlot = MobileIconSlots.connectPortalInfoDelete,
  bool offerPostToFeed = false,
}) {
  final customer = CxScope.of(context);
  return showModalBottomSheet<PersonalPhotoChoice>(
    context: context,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: ConnectPalette.of(context).card,
    builder: (ctx) {
      final sheet = _PhotoSheet(canRemove: canRemove, removeLabel: removeLabel ?? 'connect.account.profile.remove_photo'.tr(), removeSlot: removeSlot, offerPostToFeed: offerPostToFeed);
      return customer ? cxThemed(ctx, sheet) : sheet;
    },
  );
}

class _PhotoSheet extends StatefulWidget {
  const _PhotoSheet({required this.canRemove, required this.removeLabel, required this.removeSlot, required this.offerPostToFeed});
  final bool canRemove;
  final String removeLabel;
  final String removeSlot;
  final bool offerPostToFeed;

  @override
  State<_PhotoSheet> createState() => _PhotoSheetState();
}

class _PhotoSheetState extends State<_PhotoSheet> {
  bool _post = true;

  void _pick(PersonalPhotoAction a) => Navigator.pop<PersonalPhotoChoice>(context, (action: a, postToFeed: widget.offerPostToFeed && _post));

  @override
  Widget build(BuildContext context) {
    final p = ConnectPalette.of(context);
    Widget tile(String key, String slot, IconData icon, String label, PersonalPhotoAction a, {bool danger = false}) => ListTile(
      key: Key(key),
      minTileHeight: 52,
      leading: BrandSlotIcon.lucide(slot, icon, size: 21, color: danger ? p.danger : p.ink),
      title: Text(label, style: TextStyle(color: danger ? p.danger : p.ink, fontSize: 15)),
      onTap: () => _pick(a),
    );
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.offerPostToFeed)
            SwitchListTile(
              key: const Key('photoPostToFeed'),
              value: _post,
              onChanged: (v) => setState(() => _post = v),
              activeThumbColor: p.onBrand,
              activeTrackColor: p.brand,
              secondary: BrandSlotIcon.lucide(MobileIconSlots.connectPortalTabFeed, LucideIcons.clock3, size: 21, color: p.ink),
              title: Text('connect.account.profile.post_to_feed'.tr(), style: TextStyle(color: p.ink, fontSize: 15)),
            ),
          if (widget.offerPostToFeed) Divider(height: 1, color: p.line),
          tile('cxPhotoCamera', MobileIconSlots.connectPortalSettingsAvatarCamera, LucideIcons.camera, 'connect.account.profile.take_photo'.tr(), PersonalPhotoAction.camera),
          tile('cxPhotoLibrary', MobileIconSlots.connectPortalComposerImage, LucideIcons.image, 'connect.account.profile.pick_photo'.tr(), PersonalPhotoAction.library),
          if (widget.canRemove) tile('cxPhotoRemove', widget.removeSlot, LucideIcons.trash2, widget.removeLabel, PersonalPhotoAction.remove, danger: true),
        ],
      ),
    );
  }
}
