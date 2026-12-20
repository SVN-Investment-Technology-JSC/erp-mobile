import 'package:flutter/material.dart';

import '../../../core/permissions/hrm_permissions.dart';
import '../../../shared/utils/search_match.dart';
import '../../../shared/widgets/search_pick_sheet.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Tên đơn vị/phòng ban có trong dữ liệu đã tải (bỏ trống, bỏ trùng), xếp theo chữ cái không dấu.
List<String> hrmUnitOptions(Iterable<String?> names) {
  final set = <String>{};
  for (final n in names) {
    final t = n?.trim() ?? '';
    if (t.isNotEmpty) set.add(t);
  }
  final list = set.toList()..sort((a, b) => foldSearchText(a).compareTo(foldSearchText(b)));
  return list;
}

/// Dòng có thuộc đơn vị đang lọc không ([selected] null: không lọc).
bool hrmMatchesUnit(String? name, String? selected) => selected == null || (name?.trim() ?? '') == selected;

/// Ô lọc "Đơn vị" chỉ hiện khi người dùng có quyền xem rộng [wideActions] hoặc có phạm vi xem theo nhánh, và dữ liệu có
/// ít nhất một đơn vị. Máy chủ đã giới hạn dữ liệu đúng nhánh; ô này chỉ lọc tiếp phía máy.
bool hrmShowsUnitFilter(List<String> units, List<String> wideActions, {HrmCapabilities? caps}) =>
    units.isNotEmpty && (caps ?? HrmCapabilities.instance).showsUnitFilter(wideActions);

/// Nút lọc "Đơn vị" gọn: chạm mở danh sách đơn vị có ô tìm.
class HrmUnitFilterButton extends StatelessWidget {
  final List<String> units;
  final String? selected;
  final ValueChanged<String?> onChanged;
  final double height;

  const HrmUnitFilterButton({
    super.key,
    required this.units,
    required this.selected,
    required this.onChanged,
    this.height = 38,
  });

  Future<void> _pick(BuildContext context) async {
    final res = await showSearchPickSheet(
      context,
      title: 'Lọc theo đơn vị',
      items: [for (final u in units) SearchPickItem(value: u, label: u)],
      selected: selected,
      allLabel: 'Tất cả đơn vị',
      searchHint: 'Tìm đơn vị...',
    );
    if (res != null) onChanged(res.value);
  }

  @override
  Widget build(BuildContext context) {
    final active = selected != null;
    return InkWell(
      onTap: () => _pick(context),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        height: height,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: active ? WebPalette.neutral100Xeff6ff : Colors.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: active ? WebPalette.info300X93c5fd : WebPalette.neutral300),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              LucideIcons.network,
              size: 15,
              color: active ? WebPalette.info600X1d4ed8 : WebPalette.neutral500,
            ),
            const SizedBox(width: 6),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 180),
              child: Text(
                active ? selected! : 'Đơn vị: Tất cả',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: active ? WebPalette.info600X1d4ed8 : WebPalette.neutral700,
                ),
              ),
            ),
            const SizedBox(width: 2),
            Icon(
              LucideIcons.chevronDown,
              size: 18,
              color: active ? WebPalette.info600X1d4ed8 : WebPalette.neutral500,
            ),
          ],
        ),
      ),
    );
  }
}
