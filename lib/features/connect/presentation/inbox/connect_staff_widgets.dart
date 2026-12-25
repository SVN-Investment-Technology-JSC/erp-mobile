import 'package:flutter/material.dart';
import '../../../chat/presentation/thread/chat_search_rank.dart' show foldVietnamese;

import '../../../../core/i18n/app_i18n.dart';
import '../../domain/connect_models.dart';
import '../../domain/connect_repositories.dart';
import '../connect_style.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

/// Các widget CHỈ dành cho NHÂN VIÊN: người phụ trách, mức chia sẻ, khả năng liên lạc của khách. Không dùng ở bất kỳ màn nào của khách.

IconData shareLevelIcon(ConnectShareLevel l) => switch (l) {
  ConnectShareLevel.private => LucideIcons.lock,
  ConnectShareLevel.unit => LucideIcons.users,
  ConnectShareLevel.company => LucideIcons.building2,
};

/// Vị trí icon (MobileIconSlots) của từng mức chia sẻ.
String shareLevelSlot(ConnectShareLevel l) => switch (l) {
  ConnectShareLevel.private => MobileIconSlots.connectProfileSharePrivate,
  ConnectShareLevel.unit => MobileIconSlots.connectProfileShareUnit,
  ConnectShareLevel.company => MobileIconSlots.connectProfileShareCompany,
};

String shareLevelLabel(ConnectShareLevel l) => switch (l) {
  ConnectShareLevel.private => 'connect.share.private'.tr(),
  ConnectShareLevel.unit => 'connect.share.unit'.tr(),
  ConnectShareLevel.company => 'connect.share.company'.tr(),
};

/// "Phụ trách: <tên>" + biểu tượng Riêng tư / Phòng ban / Toàn công ty.
class ConnectOwnerLabel extends StatelessWidget {
  const ConnectOwnerLabel({super.key, this.ownerName, required this.level});
  final String? ownerName;
  final ConnectShareLevel level;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Tooltip(message: shareLevelLabel(level), child: BrandSlotIcon.lucide(shareLevelSlot(level), shareLevelIcon(level), key: Key('shareIcon_${level.name}'), size: 14, color: ConnectStyle.muted)),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            (ownerName ?? '').isEmpty ? 'connect.owner.none'.tr() : 'connect.owner.label'.tr(args: {'name': ownerName}),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12, color: ConnectStyle.muted),
          ),
        ),
      ],
    );
  }
}

/// Khả năng liên lạc: kênh còn báo được tin mới cho khách + lần hoạt động gần nhất; cảnh báo khi không kênh nào.
class ConnectReachRow extends StatelessWidget {
  const ConnectReachRow({super.key, required this.reach, this.pending = false, this.onResend});
  final ConnectReach reach;
  final bool pending;

  /// Có thì hiện "Gửi lại link" khi khách có thể không thấy tin.
  final VoidCallback? onResend;

  @override
  Widget build(BuildContext context) {
    Widget chip(IconData icon, String label, bool on, {String? slot}) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: on ? WebPalette.success100Xccfbf1 : WebPalette.neutral100, borderRadius: BorderRadius.circular(10)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        BrandSlotIcon.lucide(slot, icon, size: 13, color: on ? ConnectStyle.brandDark : ConnectStyle.muted),
        const SizedBox(width: 4),
        Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: on ? ConnectStyle.brandDark : ConnectStyle.muted))),
      ]),
    );
    final warn = !reach.canNotify;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(spacing: 6, runSpacing: 4, children: [
          if (pending) chip(LucideIcons.hourglass, 'connect.reach.pending'.tr(), false, slot: MobileIconSlots.connectProfileReachPending),
          chip(LucideIcons.smartphone, 'connect.reach.app'.tr(), reach.app, slot: MobileIconSlots.connectProfileReachApp),
          chip(LucideIcons.bell, 'connect.reach.browser'.tr(), reach.browser, slot: MobileIconSlots.connectProfileReachBrowser),
          chip(LucideIcons.messageCircle, 'connect.reach.zalo'.tr(), reach.zalo, slot: MobileIconSlots.connectProfileReachZalo),
          if (reach.lastSeenAt != null) Text(connectShortTime(reach.lastSeenAt), key: const Key('reachLastSeen'), style: const TextStyle(fontSize: 11.5, color: ConnectStyle.muted)),
        ]),
        if (warn)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(padding: EdgeInsets.only(top: 1), child: Icon(LucideIcons.triangleAlert, size: 16, color: WebPalette.warning600Xd97706)),
                    const SizedBox(width: 6),
                    Expanded(child: Text('connect.reach.warn'.tr(), key: const Key('reachWarn'), style: const TextStyle(fontSize: 12.5, color: WebPalette.warning700Xb45309))),
                  ],
                ),
                if (onResend != null)
                  TextButton(key: const Key('resendLink'), style: TextButton.styleFrom(minimumSize: const Size(48, 44), padding: const EdgeInsets.symmetric(horizontal: 4)), onPressed: onResend, child: Text('connect.reach.resend'.tr())),
              ],
            ),
          ),
      ],
    );
  }
}

/// Chọn đồng nghiệp (một hoặc nhiều) từ danh sách có thể phân công, có ô tìm tên (không dấu cũng được) như web. Trả mã đã chọn; null nếu huỷ.
/// [exclude]: người đã có (đang phụ trách, đã cùng xem) không hiện lại. [note] (chỉ khi chọn nhiều): thêm ô "Lời nhắn" trên nút tiếp tục,
/// người gọi đọc chữ trong đó.
Future<List<String>?> pickColleagues(BuildContext context, ConnectInboxRepository inbox, {bool multiple = true, String? title, Set<String> exclude = const {}, TextEditingController? note}) async {
  List<ConnectStaffMember> staff;
  try {
    staff = [for (final m in await inbox.listAssignableStaff()) if (!exclude.contains(m.id)) m];
  } catch (_) {
    staff = const [];
  }
  if (!context.mounted) return null;
  final picked = <String>{};
  return showModalBottomSheet<List<String>>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.white,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
        child: FractionallySizedBox(
          heightFactor: 0.85,
          child: Column(
            children: [
              Padding(padding: const EdgeInsets.fromLTRB(16, 16, 16, 8), child: Align(alignment: Alignment.centerLeft, child: Text(title ?? 'connect.pick.title'.tr(), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: ConnectStyle.ink)))),
              Expanded(
                child: ConnectStaffPickList(
                  staff: staff,
                  picked: picked,
                  multiple: multiple,
                  keyPrefix: 'pick_',
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  onChanged: () => setS(() {}),
                  onPickOne: (id) => Navigator.pop(ctx, [id]),
                ),
              ),
              if (multiple && note != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: TextField(
                    key: const Key('pickNote'),
                    controller: note,
                    minLines: 1,
                    maxLines: 3,
                    maxLength: 500,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: ConnectStyle.field('connect.actions.note'.tr()),
                  ),
                ),
              if (multiple)
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      key: const Key('pickOk'),
                      style: ConnectStyle.primaryButton(),
                      onPressed: picked.isEmpty ? null : () => Navigator.pop(ctx, picked.toList()),
                      child: Text(picked.isEmpty ? 'connect.common.continue'.tr() : '${'connect.common.continue'.tr()} (${picked.length})'),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Danh sách chọn nhân viên dùng chung (Giao trao đổi, Chuyển phụ trách, Tạo nhóm…): ô tìm tên (bỏ dấu), người đã chọn hiện thành
/// chip phía trên (bấm × để bỏ, vẫn giữ khi đang lọc), chọn nhiều bằng ô tích; [multiple] = false thì bấm một người là xong ([onPickOne]).
class ConnectStaffPickList extends StatefulWidget {
  const ConnectStaffPickList({
    super.key,
    required this.staff,
    required this.picked,
    required this.onChanged,
    this.multiple = true,
    this.onPickOne,
    this.keyPrefix = 'pick_',
    this.padding = EdgeInsets.zero,
    this.shrinkWrap = false,
  });

  final List<ConnectStaffMember> staff;

  /// Tập đã chọn (của người gọi, sửa trực tiếp); [onChanged] báo dựng lại.
  final Set<String> picked;
  final VoidCallback onChanged;
  final bool multiple;
  final ValueChanged<String>? onPickOne;
  final String keyPrefix;
  final EdgeInsets padding;
  final bool shrinkWrap;

  @override
  State<ConnectStaffPickList> createState() => _ConnectStaffPickListState();
}

class _ConnectStaffPickListState extends State<ConnectStaffPickList> {
  final _q = TextEditingController();

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  void _toggle(String id, bool on) {
    on ? widget.picked.add(id) : widget.picked.remove(id);
    widget.onChanged();
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final needle = foldVietnamese(_q.text.trim());
    final list = needle.isEmpty ? widget.staff : [for (final m in widget.staff) if (foldVietnamese(m.name).contains(needle)) m];
    final chosen = [for (final m in widget.staff) if (widget.picked.contains(m.id)) m];
    return Column(
      mainAxisSize: widget.shrinkWrap ? MainAxisSize.min : MainAxisSize.max,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: widget.padding,
          child: TextField(
            key: const Key('pickSearch'),
            controller: _q,
            onChanged: (_) => setState(() {}),
            textInputAction: TextInputAction.search,
            style: const TextStyle(fontSize: 15, color: ConnectStyle.ink),
            decoration: ConnectStyle.field('connect.pick.search'.tr()).copyWith(
              prefixIcon: const Icon(LucideIcons.search, size: 18),
              isDense: true,
              suffixIcon: _q.text.isEmpty
                  ? null
                  : IconButton(key: const Key('pickSearchClear'), icon: const Icon(LucideIcons.x, size: 16), onPressed: () => setState(_q.clear)),
            ),
          ),
        ),
        if (widget.multiple && chosen.isNotEmpty)
          Padding(
            padding: widget.padding.add(const EdgeInsets.only(top: 8)),
            child: SizedBox(
              height: 36,
              child: ListView(
                key: const Key('pickChosen'),
                scrollDirection: Axis.horizontal,
                children: [
                  for (final m in chosen)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: InputChip(
                        key: Key('pickChip_${m.id}'),
                        label: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 160), child: Text(m.name, maxLines: 1, overflow: TextOverflow.ellipsis)),
                        visualDensity: VisualDensity.compact,
                        onDeleted: () => _toggle(m.id, false),
                      ),
                    ),
                ],
              ),
            ),
          ),
        const SizedBox(height: 4),
        Flexible(
          child: ListView(
            shrinkWrap: widget.shrinkWrap,
            padding: widget.padding,
            children: [
              if (widget.staff.isEmpty)
                Padding(padding: const EdgeInsets.all(24), child: Text('connect.pick.empty'.tr(), textAlign: TextAlign.center, style: const TextStyle(color: ConnectStyle.muted)))
              else if (list.isEmpty)
                Padding(key: const Key('pickNoMatch'), padding: const EdgeInsets.all(24), child: Text('connect.pick.no_match'.tr(), textAlign: TextAlign.center, style: const TextStyle(color: ConnectStyle.muted))),
              for (final m in list)
                widget.multiple
                    ? CheckboxListTile(
                        key: Key('${widget.keyPrefix}${m.id}'),
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        value: widget.picked.contains(m.id),
                        title: Text(m.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                        onChanged: (v) => _toggle(m.id, v == true),
                      )
                    : ListTile(
                        key: Key('${widget.keyPrefix}${m.id}'),
                        contentPadding: EdgeInsets.zero,
                        minTileHeight: 52,
                        title: Text(m.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                        onTap: () => widget.onPickOne?.call(m.id),
                      ),
            ],
          ),
        ),
      ],
    );
  }
}
