import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';
import 'package:flutter/material.dart';
import '../../../../../core/i18n/app_i18n.dart';
import '../../../domain/models/correspondence_models.dart';
import '../../../../../shared/widgets/user_avatar.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Modal BottomSheet tìm kiếm và chọn nhân sự xử lý trong phòng ban (Rule 5.2)
class UnitMemberPickerSheet extends StatefulWidget {
  final OrgUnitModel unit;
  final String currentHandlerUserId;

  const UnitMemberPickerSheet({
    super.key,
    required this.unit,
    required this.currentHandlerUserId,
  });

  static Future<String?> show(
    BuildContext context, {
    required OrgUnitModel unit,
    required String currentHandlerUserId,
  }) {
    return showAppModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (_) => UnitMemberPickerSheet(
        unit: unit,
        currentHandlerUserId: currentHandlerUserId,
      ),
    );
  }

  @override
  State<UnitMemberPickerSheet> createState() => _UnitMemberPickerSheetState();
}

class _UnitMemberPickerSheetState extends State<UnitMemberPickerSheet> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final members = widget.unit.members;
    final filtered = members.where((m) {
      if (_query.trim().isEmpty) return true;
      final q = _query.trim().toLowerCase();
      return m.name.toLowerCase().contains(q) ||
          (m.positionName?.toLowerCase().contains(q) ?? false);
    }).toList();

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.72,
      ),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Handle bar
          Center(
            child: Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: WebPalette.neutral300,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 12),

          // Tiêu đề
          Text(
            'correspondence.picker.member_title'.tr(args: {'unit': widget.unit.name}),
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: WebPalette.neutral900),
          ),
          const SizedBox(height: 10),

          // Ô tìm kiếm nhân sự tức thì (Rule 5.2)
          TextField(
            autofocus: false,
            style: const TextStyle(fontSize: 13),
            decoration: InputDecoration(
              prefixIcon: const Icon(LucideIcons.search, size: 18, color: WebPalette.neutral500),
              hintText: 'correspondence.picker.member_search_hint'.tr(),
              hintStyle: const TextStyle(fontSize: 12.5, color: WebPalette.neutral400),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            ),
            onChanged: (val) => setState(() => _query = val),
          ),
          const SizedBox(height: 10),

          // Tuỳ chọn mặc định: Cả phòng cùng nhận
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: WebPalette.neutral100Xeff6ff,
                borderRadius: BorderRadius.circular(16),
              ),
              child: const Icon(LucideIcons.users, size: 18, color: WebPalette.info500),
            ),
            title: Text(
              'correspondence.picker.whole_unit_default'.tr(),
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: WebPalette.info500),
            ),
            subtitle: Text(
              'correspondence.picker.whole_unit_desc'.tr(),
              style: const TextStyle(fontSize: 11, color: WebPalette.neutral500),
            ),
            trailing: widget.currentHandlerUserId.isEmpty
                ? const Icon(LucideIcons.circleCheck, color: WebPalette.info500, size: 18)
                : null,
            onTap: () => Navigator.pop(context, ''),
          ),
          const Divider(height: 1),

          // Danh sách nhân sự trong phòng
          if (members.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Center(
                child: Text(
                  'correspondence.picker.no_members'.tr(),
                  style: const TextStyle(fontSize: 12.5, color: WebPalette.neutral500),
                ),
              ),
            )
          else if (filtered.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Center(
                child: Text(
                  'correspondence.picker.no_match'.tr(),
                  style: const TextStyle(fontSize: 12.5, color: WebPalette.neutral500),
                ),
              ),
            )
          else
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: filtered.length,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (itemCtx, i) {
                  final m = filtered[i];
                  final isCurrent = m.userId == widget.currentHandlerUserId;
                  return ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: UserAvatar(
                      userId: m.userId,
                      name: m.name,
                      size: 32,
                      background: WebPalette.neutral100,
                      foreground: WebPalette.neutral600,
                      fontSize: 12,
                    ),
                    title: Row(
                      children: [
                        Flexible(
                          child: Text(
                            m.name,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: isCurrent ? FontWeight.w700 : FontWeight.w500,
                              color: isCurrent ? WebPalette.info500 : WebPalette.neutral900,
                            ),
                          ),
                        ),
                        if (m.isHead) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                            decoration: BoxDecoration(
                              color: WebPalette.primary100Xfef3c7,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              'correspondence.picker.head'.tr(),
                              style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w600, color: WebPalette.warning700Xb45309),
                            ),
                          ),
                        ],
                      ],
                    ),
                    subtitle: m.positionName != null
                        ? Text(m.positionName!, style: const TextStyle(fontSize: 11, color: WebPalette.neutral500))
                        : null,
                    trailing: isCurrent
                        ? const Icon(LucideIcons.circleCheck, color: WebPalette.info500, size: 18)
                        : null,
                    onTap: () => Navigator.pop(context, m.userId),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}
